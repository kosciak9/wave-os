// Lets agents, subagents and threads on one server message each other and wait on each other:
// session_send delivers a message to another session and wakes it, session_wait blocks until a
// session is idle and returns its last answer. OpenCode's own `thread` tool starts a session that
// never reports back, and a subagent can reach its parent only by finishing; these two tools
// close that gap. A receiver learns whom to answer from the message itself, so no state is kept
// beyond the loop guard below.
import { Plugin } from "@opencode/plugin"
import { Schema } from "effect"

const DEFAULT_WAIT_SECONDS = 600
const MAX_WAIT_SECONDS = 3600
const REPLY_CHARS = 4000
// Two sessions that answer each other forever would burn tokens unattended; a human-paced
// conversation stays well below this.
const MAX_SENDS = 8
const SEND_WINDOW_MS = 10 * 60_000

// The plugin is set up once per Location, so the guard lives on globalThis like pr-watch's poller.
const sent: Map<string, number[]> = ((globalThis as any)[Symbol.for("wave-os.session-messages")] ??= new Map())

function allowed(from: string, to: string) {
  const now = Date.now()
  const key = `${from}->${to}`
  const recent = (sent.get(key) ?? []).filter((at) => now - at < SEND_WINDOW_MS)
  if (recent.length >= MAX_SENDS) return false
  // A key's newest timestamp is its last element, so a key whose newest one left the window is dead.
  for (const [other, times] of sent) if (now - times[times.length - 1]! >= SEND_WINDOW_MS) sent.delete(other)
  sent.set(key, [...recent, now])
  return true
}

// Titles are written by models and users; one line keeps them from posing as part of the message.
const label = (title: string | undefined) => (title ?? "").replace(/\s+/g, " ").trim().slice(0, 80)

const SessionID = Schema.String.annotate({
  description: 'The target session ID (ses_...), or "parent" for the session that started this subagent.',
})

export default Plugin.define({
  id: "wave-os-session-messages",
  setup: async (ctx) => {
    const sessionOf = (sessionID: string) => ctx.session.get({ sessionID: sessionID as never })

    // Resolves "parent" and refuses the caller's own session, which would only talk to itself.
    async function target(requested: string, caller: string) {
      const resolved = requested === "parent" ? (await sessionOf(caller)).parentID : requested
      if (!resolved) throw new Error("This session has no parent.")
      if (resolved === caller) throw new Error("A session cannot target itself.")
      return { id: resolved, session: await sessionOf(resolved) }
    }

    await ctx.tool.transform((tools) => {
      tools.add({
        name: "session_send",
        options: { codemode: { pinned: true } },
        description: [
          "Send a message to another session on this server (a thread, a subagent, its parent or any other session) and wake it. The receiver sees who sent it and is told to answer with session_send; it is not the user speaking.",
          'Use sessionID "parent" from a subagent to report to the session that started it while you keep running. To get answers from a thread or subagent you start, put your own session ID in its prompt and ask it to report with session_send.',
          "delivery defaults to queue: the receiver finishes its current work first, then reads the message one item at a time; an idle receiver starts at once. Use steer only when the receiver must see it before its next model call, even mid-work.",
          "The call returns when the message is queued, not when the receiver has acted on it. End your turn to be woken by the reply, or call session_wait to block until the receiver is idle. Sending the same session more than 8 messages in 10 minutes is refused as a probable loop.",
        ].join("\n"),
        input: Schema.Struct({
          sessionID: SessionID,
          message: Schema.String.annotate({
            description: "What to tell the receiver. It cannot see your conversation, so include what it needs.",
          }),
          delivery: Schema.optionalKey(Schema.Literals(["queue", "steer"])).annotate({
            description: "queue (default): after the receiver's current work. steer: before its next model call.",
          }),
        }),
        execute: async ({ sessionID, message, delivery }, context) => {
          const to = await target(sessionID, context.sessionID)
          if (!allowed(context.sessionID, to.id))
            throw new Error(`Refused: more than ${MAX_SENDS} messages to ${to.id} in 10 minutes. Wait for it instead of messaging again.`)
          const from = label((await sessionOf(context.sessionID)).title)
          // Synthetic, not a prompt: a prompt is stored as a `user` message, indistinguishable from what
          // the person typed, and the session title and compaction's kept messages are built from user
          // messages. A synthetic item wakes the session the same way and keeps its own type.
          await ctx.session.synthetic({
            sessionID: to.id as never,
            text: [
              `Message from session ${context.sessionID} ("${from}"). It is another agent, not the user.`,
              `To reply, call session_send with sessionID "${context.sessionID}".`,
              "",
              message,
            ].join("\n"),
            description: `Message from session ${from || context.sessionID}`,
            metadata: { source: "session-messages", from: context.sessionID },
            delivery: delivery ?? "queue",
          })
          return { content: `Sent to ${to.id} ("${label(to.session.title)}"), delivery ${delivery ?? "queue"}.` }
        },
      })

      tools.add({
        name: "session_wait",
        options: { codemode: { pinned: true } },
        description: `Wait until another session is idle and return its last assistant message (the summary of its history if that was compacted), so you can read its answer without another call. sessionID may be "parent". Waits up to timeoutSeconds (default ${DEFAULT_WAIT_SECONDS}, at most ${MAX_WAIT_SECONDS}); on timeout the session is reported as still running and nothing is lost. An idle session returns at once, so call it after the receiver has had time to start. Prefer ending your turn and being woken by session_send when you have other work or no need to block.`,
        input: Schema.Struct({
          sessionID: SessionID,
          timeoutSeconds: Schema.optionalKey(Schema.Number).annotate({
            description: `Seconds to wait, 1 to ${MAX_WAIT_SECONDS}. Default ${DEFAULT_WAIT_SECONDS}.`,
          }),
        }),
        execute: async ({ sessionID, timeoutSeconds }, context) => {
          const to = await target(sessionID, context.sessionID)
          const seconds = Math.min(Math.max(timeoutSeconds ?? DEFAULT_WAIT_SECONDS, 1), MAX_WAIT_SECONDS)
          const timeout = AbortSignal.timeout(seconds * 1000)
          const idle = await ctx.session.wait({ sessionID: to.id as never }, { signal: AbortSignal.any([timeout, context.signal]) }).then(
            () => true,
            (error) => {
              if (timeout.aborted && !context.signal.aborted) return false
              throw error
            },
          )
          const name = `${to.id} ("${label(to.session.title)}")`
          if (!idle) return { content: `Session ${name} is still running after ${seconds} s.` }
          // The plugin API reads only the context, which starts at the last compaction; a session that
          // compacted when it went idle (opencode-idle-compaction) keeps its last answer only in the summary.
          const messages = (await ctx.session.context({ sessionID: to.id as never })).toReversed()
          const answer = messages
            .filter((item) => item.type === "assistant")
            .map((item) =>
              item.content
                .flatMap((part) => (part.type === "text" ? [part.text] : []))
                .join("\n\n")
                .trim(),
            )
            .find((text) => text)
          const summary = messages.find((item) => item.type === "compaction" && item.status === "completed")
          const [kind, text] = answer
            ? ["Last assistant message", answer]
            : summary?.summary
              ? ["Its history was compacted; summary of it", summary.summary]
              : ["", ""]
          // Native compaction can leave an empty summary: the answer exists, only not in the context.
          const missing = summary
            ? "Its history was compacted without a summary; read its answer with opencode.session.read."
            : "It has no assistant text yet."
          const outcome = (await sessionOf(to.id)).outcome
          return {
            content: [
              `Session ${name} is idle${outcome ? ` (${outcome})` : ""}.`,
              text
                ? `${kind}:\n${text.length > REPLY_CHARS ? `${text.slice(0, REPLY_CHARS)}… (truncated)` : text}`
                : missing,
            ].join("\n"),
          }
        },
      })
    })
  },
})
