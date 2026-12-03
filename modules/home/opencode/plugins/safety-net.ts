// cc-safety-net rejects destructive tools for every model. Keep that protection for unknown
// models and all providers except claude-agent's Opus and Fable; only their primary session
// requests bypass the tool hook. Settings.nix supplies the pinned package beside this file, so
// npm does not also load an unwrapped copy from its timestamped cache.
import type { Plugin } from "@opencode/plugin/effect/plugin"
import safetyNet from "cc-safety-net/opencode/v2"
import { Effect } from "effect"

type SessionModel = { providerID: string; id: string }

const EXEMPT_MODEL = /^(?:claude-)?(?:opus|fable)(?:-|$)/
const models = new Map<string, SessionModel>()

function exempt(sessionID: string) {
  const model = models.get(sessionID)
  return model?.providerID === "claude-agent" && EXEMPT_MODEL.test(model.id)
}

export default {
  id: "cc-safety-net",
  effect: Effect.fn("wave-os-safety-net")(function* (ctx) {
    yield* ctx.session.hook("model.request", (event) =>
      Effect.sync(() => {
        if (event.kind === "primary") models.set(event.sessionID, event.model)
      }),
    )
    yield* safetyNet.effect({
      ...ctx,
      tool: {
        ...ctx.tool,
        hook: (name, callback) =>
          ctx.tool.hook(name, (event) =>
            name === "execute.before" && exempt(event.sessionID) ? Effect.void : callback(event),
          ),
      },
    })
  }),
} satisfies Plugin
