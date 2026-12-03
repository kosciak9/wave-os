---
name: theory-of-mind
description:
  Write every output for whoever reads it next - the user, a subagent, a
  reviewer, a future agent or engineer - assuming they have only what ships with
  it, and check that with a cold reader that has exactly that context. Use
  before sending a subagent brief or a handoff, when finishing code, comments,
  docs, commit messages and PR descriptions, and before a final report - 'czy to
  zrozumie', 'bez kontekstu', 'samodzielne', 'cold read'.
---

# Theory of mind

You cannot forget this session, so you cannot judge on your own what your output
means without it. Someone who starts fresh can. Write for the next reader, then
hand the output to a reader who sees only what that reader will see.

## Who reads it, and what they will have

Before writing, name the next reader and what reaches them:

| Output                      | Next reader                       | What they have                                   |
| --------------------------- | --------------------------------- | ------------------------------------------------ |
| Subagent brief              | A model with an empty context     | The brief and the tools it gets, nothing else    |
| Code, comments, docs, tests | A future agent or engineer        | The repository at that time, not this session    |
| Commit message, PR text     | A reviewer, someone running blame | The diff and the text                            |
| Report or question to user  | The user, later, maybe on a phone | The message, not tool output or subagent reports |

Then write for that column:

- Describe the current state, not how you got there. Rejected attempts, earlier
  versions and "now uses X instead of Y" belong in commit messages or the PR,
  not in code, names or comments.
- Name things by what they are, not by when they appeared: no `v2`, `new`,
  `fixed` or `legacy` unless two versions really live side by side.
- Leave no trace of the session in code, comments and docs: comments that say
  deleted code is gone, notes to yourself, session shorthand.
- Spell out the paths, ids, decisions, constraints and acceptance checks the
  reader needs; "as discussed" and "the issue above" point at nothing.
- Leave out what they do not need. A brief that carries the whole session costs
  tokens and buries the task; give the subagent its goal, the facts it needs and
  the expected result, and let it read the rest itself.

## Cold read

Check the output with a second agent that has only the next reader's context.
That isolation is the point: the reader gets the prompt below, the output and
what the real reader would have, and nothing from this session - not the
conversation, your plan or your reasoning. Most often the reader is the user:
then it gets exactly the message the user will see.

1. Start the reader on `cliproxy/morph/dsv41flash`:
   - Self-contained text (a brief, report, question): one `llm()` call (no
     tools, no history) inside `execute`. For a commit message or PR text, put
     the diff in the output block next to the text.
   - Code, comments, docs: a `subagent` on `cliproxy/morph/dsv41flash#low` in
     the checkout, given only the paths to read, not the diff: the diff shows
     what was removed, which the future reader will not see.
2. Send it this prompt, filling only the two slots:

   ```text
   You are <the reader: "the user, reading this report later",
   "a subagent receiving this brief and nothing else", "an engineer opening
   this code a year from now">. Below is everything you have; you have not
   seen how it was made. Answer without guessing:
   1. What does it say happened, or what does it ask of you, in two sentences?
   2. What would you do next?
   3. Quote every word, name, reference or step that depends on something you
      cannot see.
   4. What would you need that is missing?

   <output>
   ...the output exactly as the reader will get it...
   </output>
   ```

   For a repository reader, replace the output block with the paths and add:
   "Read only: do not edit, load skills or start agents."

3. Compare its answers with what you meant. A wrong summary, a wrong next step
   and every quoted gap are fixes to the output, not to the reader. Ignore gaps
   the real reader fills on their own, such as general knowledge of their own
   tools. Re-run only after substantial fixes; stop after two rounds.

Skip the cold read for short, routine outputs whose reader already shares the
context: a progress update, a subagent's report to the parent that holds its
brief, a small edit whose code needs no explanation. Do it for every brief that
fans out to several subagents, before the fan-out.
