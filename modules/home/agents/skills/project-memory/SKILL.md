---
name: project-memory
description:
  Where each project's notes from earlier Claude Code sessions live and how to
  read them: decisions, gotchas, owner preferences, deployment state. Use when
  starting work in a project whose MEMORY.md is not already in your context
  (OpenCode, Codex, or Claude models under OpenCode's Claude Agent, which turns
  Claude Code's memory off), and before repeating an investigation that may
  have been done before. Also when the user says 'pamiętasz', 'ustaliliśmy' or
  'jak ostatnio'.
---

# Project memory

Claude Code saves notes per project in
`${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/<slug>/memory/`. Plain Claude Code
loads them on its own; every other setup sees them only when it reads them.

## Find the folder

`<slug>` is the absolute path of the project's main checkout with every
character other than a letter or a digit replaced by `-`. A linked worktree
shares the folder of its main checkout. Outside a Git repository the slug comes
from the working directory.

```sh
root=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && root=${root%/.git} || root=$PWD
memory="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/$(printf %s "$root" | sed 's/[^A-Za-z0-9]/-/g')/memory"
cat "$memory/MEMORY.md"
```

`/home/me/src/shop` becomes `-home-me-src-shop`; `/home/me/.t3/scratch` becomes
`-home-me--t3-scratch`. Claude Code shortens slugs longer than 200 characters
with a hash suffix and may treat non-ASCII letters differently; if the folder is
missing, look in `projects/` for a near match. No folder or no `MEMORY.md` means
no notes for that project on this host: memory stays on the host where the
session ran.

## Read it

- `MEMORY.md` is the index: one line per note with a link and a short hook. Read
  it first, then only the notes that match the task.
- Each note holds one fact with frontmatter (`name`, `description`,
  `metadata.type`: user, feedback, project or reference). Feedback and project
  notes end with **Why:** and **How to apply:**. `[[name]]` links to the note
  with that `name`.
- Notes reflect the time they were written. Check that a file, flag or
  deployment a note names still exists before acting on it, and prefer the
  repository and live state when they disagree.
- Notes can mention private infrastructure: do not copy them into public
  repositories, PRs or issues.

## Do not update it

The notes are read-only: the owner will delete them once nothing needs them.
Keep what a project must remember in its repository, where its instructions say,
and leave these files unchanged.
