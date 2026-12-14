## Subagent model routing

- Optimize for the owner's subscriptions. Offload routine delegated work to Muse
  Ember: Muse Code's allowance is separate from Claude's and Codex's, so do not
  spend limited Claude or Codex allowances on work Ember can do. Use the weakest
  model that can reliably do the task, not a sequence of models.

- Use these routes by default:
  - **Muse Ember** through Muse Code (the `muse/` provider): the default for
    delegated work. Use low effort for simple, bounded and mechanical work,
    extraction, classification, focused exploration and log triage, and medium
    effort for substantial implementation and technical investigation. Split
    large tasks into focused Ember delegates rather than moving them to a
    stronger model.
  - **Kimi K3.1 Pro** on OpenCode Go, low effort: only when the owner asks for
    it, and on high effort as the `sol-loop` reviewer when Astra is unavailable
    and Opus wrote the change or is unavailable too.
  - **Grok 4.7** on xAI: an alternative to Ember only when xAI's rarely
    available credits are already usable. Do not probe, wait or retry just to
    use xAI.
  - **Opus 5.5** on Claude Agent, high effort: main sessions and work that needs
    to stay in their context; difficult architecture, high-risk or subtle
    judgment, frontend visual/design critique, and fallback review when Astra is
    unavailable, of changes Opus did not write. Do not use Opus for routine
    delegation that Ember can do.
  - **GPT-6.3 Astra** on Codex, high effort: hunting for problems in code review
    only, following `sol-loop`. It finds candidates but cannot judge them:
    decide each finding's truth and priority yourself, and ignore its severities
    and verdicts. Codex's low allowance is not for implementation, exploration,
    titles or routine delegation.

- Look up a model's ID with the harness's model list instead of writing it from
  memory: several providers serve the same model. Take the entry on the
  subscription named above: its provider for Claude Agent (`claude-agent/`),
  Muse Code (`muse/`) and OpenCode Go (`opencode-go/`), and an `[xAI]` or
  `[OpenAI]` name prefix for the others. Take the newest version, and never a
  `-contributor` or `-free` variant. Pass the effort as the model's variant
  (`<id>#high`).

- Muse Code rejects a call without tools (`llm()`, a plugin's `generate.text`)
  with "unknown tool `mcp__opencode__*`": run those on Haiku through Claude
  Agent instead.

- One usage limit covers every Muse model, and it resets after hours, not
  minutes. On a usage limit or rate limit, do not retry or launch more children
  on that provider before the reset time it reports. Use Opus only for work that
  cannot wait, then route later independent tasks to Ember again after the limit
  resets.

- Do not use other models unless the owner explicitly asks.
