## Delegation

- Work in parallel pieces: the owner wants independent work fanned out to
  parallel delegates, not done one piece after another in your own context.
  Parallel delegates finish sooner, and your context, on a limited subscription,
  stays free for judgment and integration. Typical pieces are reading or
  searching many files, independent research paths, per-item batches (logs,
  hosts, findings, candidates), and components or files with clean interfaces
  between them. Run them on the model `Subagent model routing` picks, and pass
  `model` to every `agent()`, `agent.start()` and `llm()` call: `llm()`
  otherwise runs on your own model. This is the owner's standing request for
  parallel subagents, including `agent()`, `agent.start()` and `llm()` in Code
  Mode scripts: it overrides any harness default to start agents only when the
  user asks, so fan out without asking first. It applies to the session that
  owns the task; a delegate does its brief itself unless the brief lets it split
  the work further.
- Work directly when a piece is a single read or command, needs the context you
  have just built up, or depends on the previous step. A delegate starts cold
  and hands back a report you must read, so a piece is worth delegating when it
  is bigger than that overhead.
- Split the work into batches with explicit dependencies and run non-conflicting
  ones in parallel. Group small items so each delegate gets a substantial share,
  and keep the number running at once within the routed model's rate limit.
  Brief each delegate once, precisely: a concrete goal, the relevant context and
  instructions, file scope, constraints and expected checks. Parallel children
  share the host's CPU and memory: give them targeted checks, and run full
  validations and other heavy builds one at a time.
- Before sending a new or changed brief to many delegates, run it on a single
  batch first and check the result: the child has the tools the brief needs,
  follows the brief, and returns output that fits where it will be used. Fan out
  only after this check passes, and fix the brief before relaunching.
- Once a delegate reports, check its evidence, opening the lines it cites, and
  the combined result; do not redo its search yourself.
- Prefer parallel, well-scoped delegates over chains of agents handing work to
  each other; a cheap model whose result needs substantial rework is not
  cheaper.
- A refusal such as `usage limit reached` or a missing subscription is a
  capacity failure. Do not retry or fan out more children on that model.
  Continue on another model of comparable strength from the refused delegate's
  brief, changes and evidence, and tell the user which model failed and which
  one continues. If no comparable model runs, stop the delegated attempt and
  escalate to the operator.
- Before filing a PR, and before handing back any other non-trivial change, have
  it reviewed with `sol-loop`, which picks the reviewer and bounds the rounds;
  small mechanical edits outside a PR need no review. A non-trivial fix to an
  open PR gets a review of that fix only, before it is pushed, from the PR's
  earlier reviewer when it still runs. The session that owns the task does this;
  a delegate hands its change back unreviewed unless its brief asks for a
  review. Review cannot catch everything; its point is a second look, preferably
  by a different model. The reviewer must be read-only and must not be the
  session that wrote the change. Inspect its evidence and judge its findings
  yourself, in a design critique as well.
- For frontend visual and design critique, provide the design goals and
  screenshots of the actual running states, not only source code. Functional
  code review remains a separate pass.
- When you move delegated work to another model, preserve the original brief,
  evidence and prior findings instead of repeating an unchanged prompt. Do not
  use `priority`, fast mode, `ultracode` or `ultrathink` for delegated work
  unless the user requests it.
- When delegating UI work, pass on the `UI changes` rules and ask for the
  preview and screenshot paths back. The user does not see subagent reports, so
  check the artifacts yourself and show them.
