## Subagent model routing

- Optimize for the owner's subscriptions. Offload as much work as possible to
  Morph: its total usage is unlimited, so do not conserve its tokens by spending
  limited Claude or Codex allowances. Use the weakest model that can reliably do
  the task, not a sequence of models.

- Use these routes by default:
  - **DeepSeek V4.1 Flash** on Morph: the default for delegated work. Use low
    effort for simple, bounded and mechanical work, extraction, classification,
    focused exploration and log triage, and medium effort for substantial
    implementation and technical investigation. Split large tasks into focused
    DeepSeek delegates rather than moving them to a stronger model.
  - **Kimi K3.1 Pro** on Morph, medium effort: only when the owner asks for it,
    and on high effort as the `sol-loop` reviewer when Astra is unavailable and
    Opus wrote the change or is unavailable too.
  - **Grok 4.7** on xAI: an alternative to DeepSeek only when xAI's rarely
    available credits are already usable. Do not probe, wait or retry just to
    use xAI.
  - **Opus 5.5** on Claude Agent, high effort: main sessions and work that needs
    to stay in their context; difficult architecture, high-risk or subtle
    judgment, frontend visual/design critique, and fallback review when Astra is
    unavailable, of changes Opus did not write. Do not use Opus for routine
    delegation that Morph can do.
  - **GPT-6.3 Astra** on Codex, high effort: hunting for problems in code review
    only, following `sol-loop`. It finds candidates but cannot judge them:
    decide each finding's truth and priority yourself, and ignore its severities
    and verdicts. Codex's low allowance is not for implementation, exploration,
    titles or routine delegation.

- Look up a model's ID with the harness's model list instead of writing it from
  memory: several providers serve the same model. Take the entry on the
  subscription named above, which is its provider for Claude Agent and a
  `[Morph]`, `[xAI]` or `[OpenAI]` name prefix for the others, and not a
  suffixed variant such as `1017` or `Abliterated`. Pass the effort as the
  model's variant (`<id>#high`).

- Morph is limited only per minute. DeepSeek allows 400k uncached input and 70k
  output tokens per minute, so parallel DeepSeek delegates are fine. Kimi allows
  about 24k uncached input tokens per minute, so run one Kimi delegate at a
  time. On a rate limit, do not retry or launch more children on that model in
  the same window. Use Opus only for work that cannot wait, then route later
  independent tasks to Morph again after the limit resets.

- Do not use other models unless the owner explicitly asks.
