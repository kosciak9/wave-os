// Stops weaker models' destructive commands: discarding uncommitted work, deleting branches,
// recursive deletes outside the working directory, wiping disks. Sessions whose requests run on
// claude-agent's Opus or Fable are not checked at all.
//
// cc-safety-net's own opencode plugin is not used. Besides destructive commands it hard-stopped
// every tool when the session's directory was missing on this machine, which is always the case
// for Incus workspaces on AV coordinators, blocked commands its parser could not see into, and
// guarded secret reads; agents worked around those blocks with `python3 -` or `bash -lc`. This
// plugin calls its library API on the shell tool's command and keeps only the destructive rules.
// Settings.nix supplies the pinned package beside this file.
import { Plugin } from "@opencode/plugin"
import { checkCommand } from "cc-safety-net/api"
import { accessSync, constants, statSync } from "node:fs"
import { homedir, tmpdir } from "node:os"
import path from "node:path"

const EXEMPT_MODEL = /^(?:claude-)?(?:opus|fable)(?:-|$)/
// Denials that name no destructive command: secret reads, commands built at run time that the
// analyzer cannot see into. Git's ssh-env and alias-config denials stay: they stand in for the
// rules they hide, such as `GIT_SSH_COMMAND=… git push --delete`.
const NOT_DESTRUCTIVE =
  /^(?:secret|analysis)\.|^(?:shell\.dynamic-(?:executable|structure)|xargs\.shell-dynamic|parallel\.(?:shell|command-stream)-dynamic|awk\.system-dynamic)$/

const exempt = new Map<string, boolean>()

function usableDirectory(directory: string) {
  try {
    if (!statSync(directory).isDirectory()) return false
    accessSync(directory, constants.R_OK | constants.X_OK)
    return true
  } catch {
    return false
  }
}

// A workspace's directories may exist only inside its sandbox. Its commands are then checked
// against a stand-in directory: relative targets stay inside it, absolute ones keep their meaning.
function commandDirectory(location: string, workdir: unknown) {
  const requested =
    typeof workdir !== "string" || workdir.trim() === ""
      ? location
      : path.resolve(location, workdir.replace(/^~(?=\/|$)/, homedir()))
  return usableDirectory(requested) ? requested : tmpdir()
}

function shellQuote(value: string) {
  return `'${value.replaceAll("'", `'\\''`)}'`
}

// The destructive command a tool call would run, or undefined for calls that run none. A model can
// call a Code Mode tool by its qualified name, `opencode.worktree_remove`.
function commandOf(tool: string, input: unknown) {
  if (typeof input !== "object" || input === null) return
  if (tool === "shell" && "command" in input && typeof input.command === "string") return input.command
  if (tool.replace(".", "_") === "opencode_worktree_remove" && "force" in input && input.force === true)
    return `git worktree remove --force -- ${shellQuote("directory" in input ? String(input.directory) : "")}`
}

export default Plugin.define({
  id: "cc-safety-net",
  async setup(ctx) {
    // A model's tool calls follow its primary request, so the map is set before them. Calls with no
    // request of their own, such as automation actions after a restart, are checked.
    await ctx.session.hook("model.request", (event) => {
      if (event.kind !== "primary") return
      exempt.set(event.sessionID, event.model.providerID === "claude-agent" && EXEMPT_MODEL.test(event.model.id))
    })
    await ctx.tool.hook("execute.before", (event) => {
      if (exempt.get(event.sessionID)) return
      const command = commandOf(event.tool, event.input)
      if (command === undefined || command.trim() === "") return
      const workdir = typeof event.input === "object" && event.input !== null && "workdir" in event.input
        ? event.input.workdir
        : undefined
      const result = checkCommand({ command, cwd: commandDirectory(ctx.location.directory, workdir) })
      if (result.kind === "allow" || NOT_DESTRUCTIVE.test(result.ruleId)) return
      throw new Error(
        [
          `BLOCKED by CC Safety Net (${result.ruleId}): ${result.reason}`,
          "This command destroys work that cannot be recovered. Do not run it another way, through " +
            "another tool, interpreter or shell. If the task needs it, tell the user or the session " +
            "that started you the exact command and why, and continue with the rest of the task.",
        ].join("\n\n"),
      )
    })
  },
})
