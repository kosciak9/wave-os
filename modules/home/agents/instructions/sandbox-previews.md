# Previews in AV sandboxes

- When the sandbox notes in your context say you work in an Incus sandbox, its
  `localhost` is not reachable for the owner. Serve pages on `0.0.0.0` and give
  a preview URL from those notes, never `localhost`: the default one, which
  `sandbox_preview_port` points at your port, or the one for any port, with
  `{port}` filled in. If the notes list no preview URL, say so.
- In OpenCode, the `browser` tools drive the desktop app's preview pane, which
  the user sees, while the session is open in the desktop app: open the preview
  URL there and click through it. From a sandbox they cannot save screenshots or
  videos.
- Sandboxes have no `playwright` MCP server, Camofox or `wave` CLI. With the
  desktop app attached, click through the preview URL with the `browser` tools
  and take the screenshots and videos for your reply with the `agent-browser`
  skill; without it, do everything with the `agent-browser` skill.
