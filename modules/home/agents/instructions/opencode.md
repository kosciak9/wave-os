## Working in OpenCode

- Delegate with the `subagent` tool and set `model` from the routing table, with
  the effort as its variant, such as `cliproxy/gpt-6.2-astra#high`. It runs in
  the background and wakes you with its result, so end your turn instead of
  waiting.
- Give independent writers their own worktree: create it
  (`wt switch --create <branch>`) and put its path in the brief.
- Start a `thread` only when the user asks for a new thread.
- To wait on a pull request's CI and reviews, call `tools.pr_watch` in `execute`
  and end your turn; each update wakes the session.
- For anything to run later or repeatedly, create an `automation` instead of
  sleeping or polling.
- To show a chart, table or page in the conversation, publish it with
  `artifact_create` and link its `url` in the reply. The desktop app opens the
  link in its preview pane.
