# Previews in AV sandboxes

- When the sandbox notes in your context say you work in an Incus sandbox, its
  `localhost` is not reachable for the owner. Serve pages on `0.0.0.0` and give
  a preview URL from those notes, never `localhost`: the default one, which
  `sandbox_preview_port` points at your port, or the one for any port, with
  `{port}` filled in. If the notes list no preview URL, say so.
- In OpenCode, the `browser` tools drive a headless Chromium inside this
  sandbox, also when the desktop app is open: `localhost` there is the sandbox,
  so open your dev server in it as `http://localhost:<port>/`; the links you
  give the owner are still the preview URL. The owner can watch its tabs in the
  session's Browser panel while the session is open, and click and type in them
  at any time, so a page can change under you. Opening a tab does not show it to
  the owner: screenshot what matters for your reply. The tools take screenshots,
  set window sizes and color schemes, and record a tab as a video; captures are
  saved in the sandbox. Load the `browser` skill before the first call.
- Sandboxes have no `playwright` MCP server, Camofox or `wave` CLI. Use the
  `agent-browser` skill only for what the `browser` tools do not offer there,
  such as PDFs, file uploads and downloads, and traces or CPU profiles.
