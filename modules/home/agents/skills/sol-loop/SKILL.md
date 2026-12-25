---
name: sol-loop
description:
  Review a change in a loop with GPT-6.3 Astra as a bug hunter, judging every
  finding yourself, bounding rounds and scope. Use when the user says "sol
  loop", as the review step of full-send and full-stop, before filing a PR, or
  after a non-trivial fix - 'sol loop', 'niech Sol to sprawdzi', 'zrób review'.
---

# sol-loop

Make the change more correct before (or after) filing a PR by having a second
model hunt for problems in it, round after round. Make the smallest possible
change that answers a real finding.

## The reviewer hunts, you judge

The reviewer is a miner: it digs up candidates but cannot tell a rock from a
diamond. Use it to find things, never to rank them. Its severity labels,
priorities, confidence, tone, and any verdict carry no weight: do not let them
raise or lower a finding, and do not stop or continue the loop because of them.
Decide every finding's truth and severity yourself from the code. You alone
decide whether the change is ready.

Do not let the review cause scope creep. The intent set before round 1 is the
scope: a finding outside it is a follow-up, however real, and a fix inside it
stays the smallest one that removes the bug.

## Budget

- Three rounds by default. Round 1 is a full hunt; later rounds look only at
  changed code and at whether fixes hold.
- Extend to five only for security, permissions, auth, data loss, or
  state/concurrency, while a blocker or should you confirmed stays open or its
  fix has not been reviewed yet, or when the user asks.
- Stop early when a round turns up nothing you rate above a nit. Declined nits
  and comment, doc, or format-only fixes need no new round.
- One reviewer only. The reviewer must not start subagents.
- Keep a ledger: id, your severity, repro result before fixing it (`fails`,
  `passes`, `read-only`, or `not run` for nits, out-of-scope findings and claims
  shown false by reading), outcome, and usage when the harness returns it. Never
  invent usage numbers.

## 1. Scope

Run `git status --short`. Do not stash, discard, or include unrelated changes.
Limit review to this change's paths when they separate cleanly; otherwise stop
and ask.

Establish the base after fetching:

- PR: `gh pr view <n> --json baseRefName,headRefOid`, check out the branch only
  when the worktree is clean, confirm `HEAD` is the PR head, then use
  `git merge-base HEAD origin/<baseRefName>`.
- Local: `git merge-base HEAD origin/<default-branch>`, or a base the user
  names, or `HEAD` for uncommitted changes only. Read the default branch from
  `git symbolic-ref refs/remotes/origin/HEAD` instead of assuming `main`.

The change is base to working tree in those paths, including untracked files.
Use the same diff command in every round. State the intent and out-of-scope in
one or two sentences. Run the covering checks first; do not send code that this
change breaks, and note missing or pre-failing checks in the brief.

## 2. Start the reviewer

Pick the reviewer once, in this order, unless the user named a model; the
skill's name in 'sol loop' or 'niech Sol to sprawdzi' is not a model choice:

1. GPT-6.3 Astra on high effort, the owner's choice.
2. Opus on high effort, unless Opus wrote the change.
3. Muse Ember through Muse Code (the `muse/` provider) on high effort, unless
   Ember wrote the change.
4. Sonnet on high effort, unless Sonnet wrote the change.

Take each model's ID from the harness's model list, on the provider the routing
rules name.

Skip the session or delegate that wrote the change, and the model that wrote it:
a reviewer on the author's model shares its blind spots. Keep the same reviewer
for every round, and note it in the ledger.

Start the reviewer with `subagent` and the model above (the brief keeps it
read-only), and end your turn until its result wakes you. Continue later rounds
by passing its `sessionID`, so it keeps the earlier rounds in context.

Elsewhere, use a native subagent running the first of these models the harness
offers, and keep its ID.

When the reviewer does not run (a refusal, a usage limit, a `429`), continue
with the next model in the order without asking the user or waiting for a limit
to reset, and say so in the ledger. If none of them runs, report the blocker.

Do not edit the scoped files while the review runs, and do not start a second
reviewer. A timeout, error, or silence ends nothing; cancel, confirm it stopped,
and restart with the ledger if needed.

The brief asks for evidence instead of a severity or verdict, so every finding
arrives ready to check:

```
Review only. Do not edit, commit, push, comment on PRs, or start subagents.
Do not run tests, checks or builds: the parent ran them in this shared
checkout and its databases.
Repo: <abs path> Base: <sha> Intent: <intent> Out of scope: <scope>
Checks: <results>
See: git diff <base> [-- <paths>]; git status --short (read untracked).
Read surrounding code. Hunt for bugs, broken callers, mismatch with intent,
and code, tests or guards the intent does not need. Skip style unless it
hides a bug. Report every candidate you find; the parent judges them, so do
not rate severity, rank, or give a verdict.
For each finding, write a repro in your reply, not in a file: a command, or a
test with the command that runs it, that should fail on the current tree and
pass once fixed. Do not run it; the parent does. For instruction or doc
text, the repro is a concrete scenario and the step an agent would take
wrongly. Write "Repro: none - <why>" only when neither can show it.
Reply, one line per finding, with stable ids:
S1 <file>:<line> <what goes wrong>. Trigger: <input or sequence that hits it>.
Evidence: <the lines or callers that show it>.
Repro: <command, test or scenario>. Fix: <smallest change>
Reply NONE if you find nothing.
```

## 3. Judge findings

Check each claim against the code before acting on it: follow the trigger
through the lines it cites and read the callers. A finding you would rate a
blocker or should counts only after its repro fails when you run it before
fixing it. Read a repro before running it, and run nothing that resets or
deletes shared state. Fix a repro that does not hit the trigger, does not check
the claimed effect, or would reset or delete shared state, or write your own;
delete it once it passes after the fix or shows the finding false, unless the
intent needs a test. A repro that hits the trigger, checks the effect and passes
makes the finding false. When no command can show the bug, or only one far
heavier than the checks (a race, a live service, a deploy-only path, a full host
build, instruction or doc text), reading the code is enough to confirm it; for
text, walk its scenario through the lines it cites. Mark it `read-only` in the
ledger. Rate it yourself:

- blocker: the intended case is wrong.
- should: a real bug that callers will hit, within the intent.
- nit: everything else, including other paths, rare cases, small costs, and
  extra compatibility.

Then act on your rating:

- Real blocker or should: make the smallest fix. Prefer deleting or narrowing
  code over adding a lock, cache, helper, or option. Fix the case that happened,
  and add one focused test that fails without the fix when the intent needs it.
  Run its repro again, when it has one; it must pass.
- False: record why, with evidence (`file:line`, a test, command output).
- Out of scope or a nit: decline in one line and list it as a follow-up.

Update the ledger, re-run the checks, and compare `git diff --shortstat`. If the
review grew the diff, cut first.

## 4. Next round

Start one only when budget remains and either you fixed a blocker or should, or
behavior code changed since the last round. Send the same base diff, the ledger
(`fixed:` / `false:` / `declined:` with your one-line reason), and the change
since the last round. Tell the reviewer to hunt in the changed code and in
whether each fix holds, and not to report a `false` or `declined` item again
without new evidence.

## 5. Stop and ship

Done means the last round over the current behavior diff turned up no blocker or
should that you confirmed, and you have no concern of your own. A finding you
cannot settle either way, or the budget ending with a confirmed blocker or
should open or its fix unreviewed, goes to the user: state the claim, what you
checked, and what is left. The reviewer insisting on a finding you showed to be
false is not a dispute; keep it false.

Do not push during the loop. Push after you are done only when the user asked to
push, ship, or update the PR. When you push to a PR, add a line to the PR
description in the PR's language:

- English: `Reviewed with sol-loop: <N> rounds with <model>.`
- Polish: `Przejrzane przez sol-loop: <N> rund z <model>.`

Add `on <effort>` only when it is verified.

Report the rounds, the model, what the review changed, diff size before and
after, the fixed, false and declined findings with your reasons, usage if
exposed, and whether you pushed.
