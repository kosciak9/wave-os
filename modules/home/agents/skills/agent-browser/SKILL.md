---
name: agent-browser
description:
  "Fallback headless Chromium through the agent-browser CLI. Prefer the OpenCode
  `browser` tools (the desktop app's preview pane) and, on wave-os hosts, the
  `playwright` MCP server; use this when either is missing or cannot do what you
  need, e.g. in AV sandboxes, where the `browser` tools click through pages but
  cannot save screenshots or videos, so captures for the reply come from here."
when_to_use:
  "'zrób zrzut strony', 'kliknij w działającej aplikacji', 'nagraj krótki
  filmik', UI checks when the desktop app or the playwright MCP cannot do them,
  any agent-browser command."
---

# agent-browser

This is the fallback browser. In OpenCode the `browser` tools come first: they
drive the desktop app's preview pane, which the owner sees. On a wave-os host
without the desktop app they drive a headless Chromium on the host, and the
`playwright` MCP server covers the window sizes, color schemes and videos they
refuse there. Reach for `agent-browser` when the preferred tool is missing or
cannot do what you need: in AV sandboxes the `browser` tools click through pages
but cannot save screenshots or videos, so the captures for your reply come from
here even with the desktop app attached. It runs headless Chromium and returns
accessibility snapshots with `@eN` refs, so you act without parsing HTML.

The CLI ships the guide for its own version; read it once instead of guessing
flags: `agent-browser skills get core` (`--full` for the whole command
reference).

## Daily loop

Session names allow only letters, digits, hyphens and underscores: pick a task
id such as the branch name with `/` replaced by `-`, and pass it to every call.
The unnamed default browser is shared with every agent on the machine.

```bash
agent-browser --session my-task open http://127.0.0.1:PORT/
agent-browser --session my-task snapshot -i    # interactive elements with @eN refs
agent-browser --session my-task click @e2      # act by ref, not by a CSS selector
agent-browser --session my-task snapshot -i    # re-snapshot after a page change
agent-browser --session my-task fill @e11 "text"
agent-browser --session my-task press Enter
```

Re-snapshot after navigation, a submit or an unexpected change; refs rarely
survive those. Use `get text @e1` for a single value and `read` for plain page
text instead of dumping the whole snapshot again.

## Outputs

Keep captures in a per-task directory under `/tmp`, never in the repository:
screenshots and videos do not create parent directories.

```bash
mkdir -p /tmp/ui-my-task
```

## Seeing the page

A screenshot prints the file it saved; it is not returned as an image. Read that
PNG with your own file reader, then judge layout, spacing and colors from it:

```bash
agent-browser --session my-task screenshot /tmp/ui-my-task/viewport.png
agent-browser --session my-task screenshot --full /tmp/ui-my-task/full.png
agent-browser --session my-task screenshot --annotate /tmp/ui-my-task/labels.png
agent-browser --session my-task set viewport 390 844
agent-browser --session my-task screenshot /tmp/ui-my-task/narrow.png
agent-browser --session my-task set media dark
agent-browser --session my-task screenshot /tmp/ui-my-task/dark.png
agent-browser --session my-task set media light
```

Capture the narrow viewport and dark mode whenever the change is visual.

## Diagnosing

`errors` and `network request <id>` print something useless in text mode, so
pass `--json` to both.

```bash
agent-browser --session my-task console           # [log]/[warning]/[error] lines
agent-browser --session my-task errors --json     # uncaught exceptions with stacks
agent-browser --session my-task network requests  # id, method, type, status, URL
agent-browser --session my-task network request <id> --json | jq '.data | {status, mimeType}'
```

`network request` includes the body only for text responses. Print headers or
bodies only when the task needs them and only the fields needed, for example
adding `responseBody` to the `jq` object: they can hold cookies and tokens.

## Short videos

`record` writes a WebM from frame changes into the output directory and needs
`ffmpeg`, which is installed:

```bash
agent-browser --session my-task record start /tmp/ui-my-task/demo.webm
# do the interaction
agent-browser --session my-task record stop    # prints the saved path
```

## When done

`agent-browser --session my-task close` ends your session. An idle session exits
after an hour, but close yours so the page and its cookies do not outlive the
task.
