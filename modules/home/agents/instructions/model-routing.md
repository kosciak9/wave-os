## Subagent model routing

- Optimize for the owner's subscriptions. Offload as much work as possible to
  Morph: its total usage is unlimited, so do not conserve its tokens by spending
  limited Claude or Codex allowances. Use the weakest model that can reliably do
  the task, not a sequence of models.

- Use these routes by default:
  - **DeepSeek V4.1 Flash** (`cliproxy/morph/dsv41flash#low`): simple, bounded
    and mechanical work, extraction, classification, focused exploration and log
    triage.
  - **Kimi K3.1 Pro** (`cliproxy/morph/kimik31#medium`): substantial
    implementation and technical investigation that is too hard for DeepSeek.
  - **Grok 4.7** (`cliproxy/grok-4.7`): an alternative to DeepSeek only when
    xAI's rarely available credits are already usable. Do not probe, wait or
    retry just to use xAI.
  - **Opus 5.5** (`claude-agent/opus#high`): main sessions and work that needs
    to stay in their context; difficult architecture, high-risk or subtle
    judgment, frontend visual/design critique, and fallback review when Astra is
    unavailable. Do not use Opus for routine delegation that Morph can do.
  - **GPT-6.2 Astra** (`cliproxy/gpt-6.2-astra#high`): independent code review
    only, following `sol-loop`. Codex's low allowance is not for implementation,
    exploration, titles or routine delegation.

- Morph is limited only per minute. Kimi allows about 24k uncached input tokens
  per minute, so run one Kimi delegate at a time and keep briefs focused. On a
  rate limit, do not retry or launch more children on that model in the same
  window. Use Opus only for work that cannot wait, then route later independent
  tasks to Morph again after the limit resets.

- Do not use other models unless the owner explicitly asks. Outside OpenCode,
  choose the equivalent model from the native catalog.
