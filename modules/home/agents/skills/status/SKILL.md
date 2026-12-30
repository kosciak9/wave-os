---
name: status
description:
  Short recap of where this thread stands - what is done, what is running or
  stuck and why, what comes next, and what is needed from the user. Use whenever
  the user asks how the work is going instead of giving new work - 'status',
  'status?', 'status short', 'status full', 'na czym stoimy', 'co dalej', 'co
  zostało', 'jak idzie', 'daj update', "what's left", "what's going on". Not for
  the status of something else, such as a service, an invoice or a field in the
  UI.
---

# Status

The user has many threads open and often reads this on a phone, after a break.
They want to know in seconds whether the work moves, and if not, why.

## Pick the level

A word after "status" sets the detail, in English or Polish.

- **short** ("krótko", "tldr"): one or two sentences: the state, and what you
  need from the user or that you need nothing.
- **no word**: at most about eight short lines: the state first, then only the
  lines that apply of done, running, next, from you.
- **full** ("pełny", "dokładnie", or a complaint that they do not understand
  what is going on): the full picture for someone who forgot the thread: the
  goal, what was done and how it was checked, every open piece with its state,
  what went wrong or takes long and why, decisions made on the way, the
  remaining steps in order, and what is needed from the user.

## Check before you write

Do not answer from memory about anything that changes on its own. Look once, in
parallel, at what this thread owns: running delegates and background commands,
its PRs and their checks, a deployment. Do not start tests, builds or new
research for a status, and do not wait for anything to finish. For short, check
only what the answer depends on.

## Write it

- Start with one plain word for the state: done, working, waiting, or stuck, and
  on what.
- Separate what is finished and checked from what is only written, and merged
  from deployed. Give counts when the work has them: "4 z 7".
- For anything running, say what it is, since when, and what it blocks. When it
  takes longer than it should, or nothing has moved, say so, give the cause or
  say that you do not know it, and what you are doing about it.
- Say whether anything is needed from the user, even when the answer is nothing.
  A question they already have open gets one line.
- Give a remaining time only when something measured supports it.
- When the user repeats a question at the same level and nothing changed, say
  that in one line instead of repeating the recap. A request for more detail
  always gets it.
- Name things by what they do, not by labels from this session, and leave out
  tool names and steps they did not ask about.

## Then go on

A status question does not pause or end the work. When something can move
without the user, write the status first and continue in the same turn. When you
found a stuck piece, unblock it. End the turn only when the work is done, waits
for a delegate, command or PR that will wake you, or needs the user.
