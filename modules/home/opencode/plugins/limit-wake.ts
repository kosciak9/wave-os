// Wakes a thread when a provider usage or quota limit that stopped its turn has lifted. The
// resumed work goes back to the thread's top-level session, never to a new subagent, and it works
// without the agent's cooperation: the plugin arms a timer when `session.execution.failed` says
// the execution ended, then prompts the thread later. The retry hook is deliberately not the
// trigger: core honours a provider's retry-after for up to 15 minutes, which can outlast the
// two-minute floor below, and once its ten-attempt budget is spent it returns without calling the
// hook, so a limit first seen on the last attempt would arm nothing. The provider's own retry
// decision is left untouched; waiting for hours inside a request would hold it open and lose it on
// a restart. The timer does not need to survive a server restart, but pending wakes are mirrored
// in plugin storage so that an idle Location being unloaded does not drop them: setup re-arms
// whatever is still there. Delivering a wake needs some loaded Location; on wave-os hosts
// opencode-keepalive (../default.nix) keeps one, while on AV coordinators a wake that falls due after
// a server restart, or after every Location has been idle for an hour, waits until a client or
// session loads one again.
import { Plugin } from "@opencode/plugin"

// A known reset that is already near or past is never scheduled closer than two minutes from now,
// so a wake is not admitted while the failed execution's own teardown is still settling.
const MIN_LEAD_MS = 120_000
// Providers can be a little late, so wake just after the instant they named.
const MARGIN_MS = 60_000
const DEFAULT_MAX_WAIT_HOURS = 12
const BACKOFF_START_MS = 30 * 60_000
const BACKOFF_MAX_MS = 4 * 60 * 60_000
// A failure that names no reset time may never fix itself (a billing error, for example), so the
// backoff stops after this many consecutive failures instead of waking the thread forever.
const GIVE_UP_AFTER = 5
// A wake found in storage after its due time is late because a Location was unloaded, so it fires
// soon after load instead of being dropped.
const PAST_DUE_DELAY_MS = 10_000
// Event subscriptions are live-only, so one that ends is retried after this pause rather than at once.
const RESUBSCRIBE_DELAY_MS = 30_000
const PENDING_PREFIX = "limit-wake:pending:"

const LIMIT_TYPES = new Set([
  "provider.rate-limit",
  "provider.quota",
  "provider.free-limit",
  "provider.budget-limit",
  "provider.model-budget-limit",
  "provider.go-limit",
  "provider.chatgpt-limit",
  "provider.chatgpt-workspace-limit",
])

const LIMIT_TEXT = [
  /\busage\s+limit\b/i,
  /\bquota\b/i,
  /\brate[\s_-]?limit\b/i,
  /\btoo\s+many\s+requests\b/i,
  /\blimit\s+(?:reached|exceeded)\b/i,
]

// Errors whose type already says what went wrong. Their message must not be reread as a limit:
// an auth failure that mentions "quota" will not lift when the provider resets a usage window.
const NON_LIMIT_TYPES = new Set([
  "provider.auth",
  "provider.content-filter",
  "provider.invalid-request",
  "provider.unsupported-operation",
  "provider.timeout",
  "provider.transport",
  "provider.no-route",
  "provider.internal",
  "provider.invalid-output",
])

type Failure = {
  readonly type: string
  readonly message: string
  readonly response?: { readonly body: string }
  readonly retryAfterMs?: number
}

const ISO_INSTANT = String.raw`\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:Z|[+-]\d{2}:?\d{2})`
// "Resets at <instant>", plus the `resetsAt`/`resets_at` JSON field names some providers return.
const ABSOLUTE_RESET = new RegExp(
  String.raw`\bresets?(?:[_-]?at)?(?![a-z])[^0-9]{0,40}(${ISO_INSTANT})`,
  "i",
)
// "reset after 4h33m17s", "reset after 16m28s", "resets in 1.5 hours", or the same with spaces
// and word units. The capture stops at a closing parenthesis, a semicolon, a newline or the end of
// the sentence (a dot followed by whitespace or the end), so a decimal point stays inside a
// duration instead of cutting it short.
const RELATIVE_RESET = /\bresets?(?![a-z])[^0-9]{0,20}(?:after|in)\s+([^);\n]+?)(?=[;)]|\.(?=\s|$)|\n|$)/i
const DURATION_PART = /(\d+(?:\.\d+)?)\s*(days?|d|hours?|hrs?|h|minutes?|mins?|m|seconds?|secs?|s)(?![a-z])/gi
const UNIT_MS: Record<string, number> = {
  d: 24 * 60 * 60_000,
  h: 60 * 60_000,
  m: 60_000,
  s: 1_000,
}

/** Whether a failure is a subscription, quota or rate limit rather than an ordinary error. */
export function isLimitFailure(error: Failure): boolean {
  if (LIMIT_TYPES.has(error.type)) return true
  // Only a provider failure can be a limit this plugin can wait out: a tool that reports a full
  // disk as "quota exceeded" cannot fix itself when a usage window resets.
  if (!error.type.startsWith("provider.")) return false
  // A recognised non-limit provider type keeps its meaning: an auth or invalid-request message that
  // happens to mention "quota" is not a limit that a later wake can lift.
  if (NON_LIMIT_TYPES.has(error.type)) return false
  return [error.message, error.response?.body].some((text) => text !== undefined && LIMIT_TEXT.some((pattern) => pattern.test(text)))
}

function absoluteReset(text: string | undefined): number | undefined {
  if (text === undefined) return undefined
  const raw = ABSOLUTE_RESET.exec(text)?.[1]
  if (raw === undefined) return undefined
  const instant = raw.replace(/^(\d{4}-\d{2}-\d{2}) /, "$1T").replace(/([+-]\d{2})(\d{2})$/, "$1:$2")
  const at = Date.parse(instant)
  return Number.isFinite(at) ? at : undefined
}

function relativeReset(text: string | undefined, now: number): number | undefined {
  if (text === undefined) return undefined
  const raw = RELATIVE_RESET.exec(text)?.[1]
  if (raw === undefined) return undefined
  let total = 0
  let found = false
  for (const part of raw.matchAll(DURATION_PART)) {
    found = true
    total += Number(part[1]) * UNIT_MS[part[2]![0]!.toLowerCase()]!
  }
  return found ? now + total : undefined
}

/**
 * The instant a limit lifts, in epoch milliseconds: the provider's absolute reset first, then its
 * relative duration, then the retry-after hint. Undefined means the provider told us no time.
 */
export function parseLimitReset(
  message: string | undefined,
  body: string | undefined,
  retryAfterMs: number | undefined,
  now: number,
): number | undefined {
  for (const text of [message, body]) {
    const at = absoluteReset(text)
    if (at !== undefined) return at
  }
  for (const text of [message, body]) {
    const at = relativeReset(text, now)
    if (at !== undefined) return at
  }
  if (retryAfterMs !== undefined && Number.isFinite(retryAfterMs) && retryAfterMs >= 0) return now + retryAfterMs
  return undefined
}

type Ctx = Parameters<Parameters<typeof Plugin.define>[0]["setup"]>[0]
type FailedEvent = {
  readonly sessionID: string
  readonly error: Failure
}
type Pending = {
  readonly due: number
  readonly model: string
  readonly resetAt?: number
}

const backoffKey = (root: string) => `limit-wake:backoff:${root}`
const pendingKey = (root: string) => `${PENDING_PREFIX}${root}`

// The plugin is set up once per Location, so the locks live on globalThis like pr-watch's poller.
// They keep a hook and a completion from racing on the same thread's wake.
const locks: Map<string, Promise<void>> = ((globalThis as any)[Symbol.for("wave-os.limit-wake")] ??= new Map())

// Timers are one per thread for the whole process, whichever Location loaded the plugin first, and
// the storage mirror brings them back after an unload. A different Location may pick up the prompt.
type Waker = {
  readonly contexts: Set<Ctx>
  readonly wakes: Map<string, { timer: ReturnType<typeof setTimeout>; due: number }>
}
const waker: Waker = ((globalThis as any)[Symbol.for("wave-os.limit-wake:wakes")] ??= {
  contexts: new Set(),
  wakes: new Map(),
})

function exclusive(key: string, fn: () => Promise<void>) {
  const result = (locks.get(key) ?? Promise.resolve()).then(fn)
  const settled = result.then(
    () => {},
    () => {},
  )
  locks.set(key, settled)
  void settled.then(() => locks.get(key) === settled && locks.delete(key))
  return result
}

async function rootOf(ctx: Ctx, sessionID: string) {
  let current = sessionID
  for (let depth = 0; depth < 100; depth++) {
    const session = await ctx.session.get({ sessionID: current })
    if (session.parentID === undefined || session.parentID === null) return session
    current = session.parentID
  }
  throw new Error(`Session ${sessionID} has a parent cycle`)
}

function storedPending(value: unknown): Pending | undefined {
  if (value === null || typeof value !== "object") return undefined
  const record = value as Record<string, unknown>
  if (typeof record.due !== "number" || !Number.isFinite(record.due) || typeof record.model !== "string") return undefined
  return {
    due: record.due,
    model: record.model,
    ...(typeof record.resetAt === "number" && Number.isFinite(record.resetAt) ? { resetAt: record.resetAt } : {}),
  }
}

// A deleted thread can never be prompted, so its wake is dropped instead of retried on every load.
const isMissingSession = (error: unknown) =>
  ["Session.NotFoundError", "SessionNotFoundError"].includes((error as { _tag?: unknown } | null)?._tag as string)

function promptFor(model: string, resetAt: number | undefined) {
  const when =
    resetAt === undefined
      ? "The provider gave no reset time, so this is a timed retry."
      : `The provider said the limit resets at ${new Date(resetAt).toISOString()}.`
  return [
    `An automatic wake-up resumed this thread because its previous turn stopped at a ${model} usage or quota limit. ${when}`,
    "Look at what is still unfinished in this session and continue it from where it stopped.",
    "If nothing is left, reply briefly that the work is already finished.",
  ].join("\n")
}

export default Plugin.define({
  id: "limit-wake",
  setup: async (ctx) => {
    const maxWaitHours = (() => {
      const value = Number(ctx.options?.maxWaitHours)
      return Number.isFinite(value) && value > 0 ? value : DEFAULT_MAX_WAIT_HOURS
    })()
    const maxWaitMs = maxWaitHours * 60 * 60_000

    // Timers are process-wide; this Location joins the set that may deliver a wake.
    waker.contexts.add(ctx)

    async function fire(root: string) {
      // Everything runs under the thread's lock so a success that cancels the wake while the timer
      // is firing wins over the prompt.
      await exclusive(root, async () => {
        // Any loaded Location can deliver the prompt and shares this plugin's storage.
        const host = waker.contexts.values().next().value
        if (host === undefined) {
          // No Location is loaded right now; keep the stored wake so the next setup re-arms it.
          console.log(`limit-wake: no loaded Location to wake ${root}; leaving it stored`)
          return
        }
        // Re-read inside the lock: the entry may have been cancelled since this timer was armed.
        const pending = storedPending(await host.storage.get(pendingKey(root)))
        if (pending === undefined) {
          console.log(`limit-wake: the wake for ${root} is gone; not prompting it`)
          return
        }
        const session = await host.session.get({ sessionID: root }).catch((error) => {
          if (isMissingSession(error)) return undefined
          throw error
        })
        if (session === undefined) {
          await host.storage.remove(pendingKey(root)).catch((error) => {
            console.error(`limit-wake: could not drop the wake for missing ${root}:`, error)
          })
          console.log(`limit-wake: dropped the wake for missing ${root}`)
          return
        }
        if (session.time.archived !== undefined) {
          await host.storage.remove(pendingKey(root)).catch((error) => {
            console.error(`limit-wake: could not drop the wake for archived ${root}:`, error)
          })
          console.log(`limit-wake: dropped the wake for archived ${root}`)
          return
        }
        try {
          await host.session.prompt({ sessionID: root, text: promptFor(pending.model, pending.resetAt) })
        } catch (error) {
          // Keep the stored wake: a later load can try again instead of losing the thread.
          console.error(`limit-wake: could not wake ${root}; keeping its wake:`, error)
          return
        }
        // Remove only after the prompt was admitted, so the prompted turn may store its own wake.
        await host.storage.remove(pendingKey(root)).catch((error) => {
          console.error(`limit-wake: could not clear the wake for ${root}:`, error)
        })
        console.log(`limit-wake: woke ${root} with a prompt for ${pending.model}`)
      })
    }

    function arm(root: string, pending: Pending) {
      const current = waker.wakes.get(root)
      if (current) {
        if (current.due <= pending.due) return false
        clearTimeout(current.timer)
        waker.wakes.delete(root)
      }
      const delay = pending.due > Date.now() ? pending.due - Date.now() : PAST_DUE_DELAY_MS
      const timer = setTimeout(() => {
        waker.wakes.delete(root)
        void fire(root).catch((error) => {
          console.error(`limit-wake: could not deliver the wake for ${root}:`, error)
        })
      }, delay)
      // A wake two hours out must not keep a one-shot `opencode run` process alive.
      ;(timer as unknown as { unref?: () => void }).unref?.()
      waker.wakes.set(root, { timer, due: pending.due })
      return true
    }

    async function cancel(root: string, why: string) {
      const current = waker.wakes.get(root)
      if (current) {
        clearTimeout(current.timer)
        waker.wakes.delete(root)
      }
      await ctx.storage.remove(pendingKey(root)).catch((error) => {
        console.error(`limit-wake: could not clear the wake for ${root}:`, error)
      })
      await ctx.storage.remove(backoffKey(root)).catch((error) => {
        console.error(`limit-wake: could not clear the backoff for ${root}:`, error)
      })
      if (current) console.log(`limit-wake: cancelled the wake for ${root} because it ${why}`)
    }

    async function rearm() {
      let after: string | undefined
      do {
        const page = await ctx.storage.scan({ prefix: PENDING_PREFIX, after })
        for (const entry of page.entries) {
          const root = entry.key.slice(PENDING_PREFIX.length)
          if (root === "") {
            await ctx.storage.remove(entry.key).catch((error) => {
              console.error(`limit-wake: could not drop the invalid wake at ${entry.key}:`, error)
            })
            continue
          }
          await exclusive(root, async () => {
            // Re-read inside the lock: a cancel that raced with the scan must not be undone.
            const value = await ctx.storage.get(entry.key)
            if (value === undefined) return
            const pending = storedPending(value)
            if (pending === undefined) {
              await ctx.storage.remove(entry.key).catch((error) => {
                console.error(`limit-wake: could not drop the invalid wake at ${entry.key}:`, error)
              })
              return
            }
            if (arm(root, pending)) {
              console.log(`limit-wake: re-armed the wake for ${root} at ${new Date(pending.due).toISOString()}`)
            }
          })
        }
        after = page.next
      } while (after !== undefined)
    }

    async function schedule(event: FailedEvent) {
      if (!isLimitFailure(event.error)) return

      let root: string
      let model: string
      try {
        const session = await rootOf(ctx, event.sessionID)
        root = session.id
        model = session.model?.id ?? "provider"
      } catch (error) {
        console.error(`limit-wake: could not resolve the thread of ${event.sessionID}:`, error)
        return
      }

      await exclusive(root, async () => {
        const now = Date.now()
        const resetAt = parseLimitReset(
          event.error.message,
          event.error.response?.body,
          event.error.retryAfterMs,
          now,
        )
        let wait: number
        if (resetAt === undefined) {
          const saved = (await ctx.storage.get(backoffKey(root))) as
            | { level?: number; failures?: number }
            | undefined
          const level = typeof saved?.level === "number" && Number.isInteger(saved.level) && saved.level >= 0 ? saved.level : 0
          const failures =
            typeof saved?.failures === "number" && Number.isInteger(saved.failures) && saved.failures >= 0
              ? saved.failures
              : 0
          // A failure that names no time may need the user to fix it, so stop waking rather than
          // repeating the maximum backoff forever. The counter resets with the backoff level.
          if (failures >= GIVE_UP_AFTER) return
          if (failures + 1 >= GIVE_UP_AFTER) {
            await ctx.storage.set(backoffKey(root), { level: Math.min(level + 1, 8), failures: GIVE_UP_AFTER })
            console.log(
              `limit-wake: giving up on ${root} after ${GIVE_UP_AFTER} failures with no reset time (${event.error.type} on ${model}); not scheduling another wake`,
            )
            return
          }
          wait = Math.min(BACKOFF_START_MS * 2 ** level, BACKOFF_MAX_MS)
          await ctx.storage.set(backoffKey(root), { level: Math.min(level + 1, 8), failures: failures + 1 })
        } else {
          await ctx.storage.set(backoffKey(root), { level: 0, failures: 0 })
          // A reset the provider has already passed still gets a wake, and one that is nearly due
          // waits until the failed turn's own retry budget has surely run out.
          wait = Math.max(resetAt + MARGIN_MS, now + MIN_LEAD_MS) - now
        }
        const floored = resetAt !== undefined && resetAt + MARGIN_MS < now + MIN_LEAD_MS

        if (wait > maxWaitMs) {
          console.log(
            `limit-wake: not waking ${root}: a ${event.error.type} on ${model} lasts ${(wait / 60 / 60_000).toFixed(1)} h, beyond maxWaitHours ${maxWaitHours}`,
          )
          return
        }

        const due = now + wait
        const current = waker.wakes.get(root)
        if (current && current.due <= due) {
          console.log(
            `limit-wake: ${root} already has a wake at ${new Date(current.due).toISOString()}; keeping it over ${new Date(due).toISOString()}`,
          )
          return
        }

        const pending: Pending = { due, model, ...(resetAt === undefined ? {} : { resetAt }) }
        await ctx.storage.set(pendingKey(root), pending)
        arm(root, pending)
        console.log(
          `limit-wake: scheduled a wake for ${root} at ${new Date(due).toISOString()} for ${event.error.type} on ${model}` +
            (resetAt === undefined
              ? " (no reset time, backing off)"
              : floored
                ? " (due floored to 2 min: the reset is already near or past)"
                : ""),
        )
      })
    }

    // Re-arm before accepting failures, so a new wake cannot overwrite a stored earlier one.
    await rearm().catch((error) => console.error("limit-wake: could not restore pending wakes:", error))

    const controller = new AbortController()
    void (async () => {
      while (!controller.signal.aborted) {
        try {
          for await (const event of ctx.event.subscribe({
            types: ["session.execution.failed", "session.execution.succeeded", "session.execution.interrupted"],
            signal: controller.signal,
          })) {
            if (event.type === "session.execution.failed") {
              // Await it so a later success for the same thread is handled after, not before, the
              // wake is stored.
              await schedule(event.data).catch((error) => {
                // A failed wake must never turn a provider failure into a plugin failure.
                console.error("limit-wake: could not schedule a wake:", error)
              })
              continue
            }
            // A shutdown leaves the thread unfinished, so its stored wake stays for the next load.
            if (event.type === "session.execution.interrupted" && event.data.reason !== "user") continue
            try {
              const session = await ctx.session.get({ sessionID: event.data.sessionID })
              // Only the thread itself ending makes a wake pointless; a child finishing is not its end.
              if (session.parentID !== undefined) continue
              const why = event.type === "session.execution.interrupted" ? "was stopped by the user" : "finished successfully"
              await exclusive(event.data.sessionID, () => cancel(event.data.sessionID, why))
            } catch (error) {
              console.error(`limit-wake: could not cancel a wake after ${event.data.sessionID} ended:`, error)
            }
          }
        } catch (error) {
          if (controller.signal.aborted) return
          console.error("limit-wake: event subscription ended; retrying:", error)
        }
        // A stream that ends without an error must not spin either, and an abort ends the wait.
        await new Promise<void>((resolve) => {
          const done = () => {
            clearTimeout(timer)
            controller.signal.removeEventListener("abort", done)
            resolve()
          }
          const timer = setTimeout(done, RESUBSCRIBE_DELAY_MS)
          controller.signal.addEventListener("abort", done, { once: true })
          if (controller.signal.aborted) done()
        })
      }
    })()

    return async () => {
      controller.abort()
      waker.contexts.delete(ctx)
    }
  },
})
