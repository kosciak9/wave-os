# Previews on wave-os hosts

- Always give a web page's link as its `*.wave.exposed` URL, never `localhost`:
  it is how the owner reaches pages on remote hosts. Serve the page beyond
  loopback and give the URL that
  `wave dashboard add <project> <branch> --port <port>` prints. Running it again
  is harmless.
- In OpenCode, the `browser` tools come first. With the session open in the
  desktop app they drive its preview pane, which the user sees; without it they
  drive a headless Chromium on this host, which the user can watch and click in
  from the session's Browser panel. They take screenshots, set window sizes and
  color schemes, and record a tab as a video. Load the `browser` skill before
  the first call.
- The `playwright` MCP server covers what the `browser` tools lack, such as
  PDFs, and what a server tab refuses with `[browser.unsupported]`, such as file
  uploads and downloads. Use it as well when they answer
  `[browser.not_attached]` or `[browser.host_unavailable]`. Leave out
  `filename`: screenshots and videos land in `/tmp/playwright-mcp`, and a named
  file must stay inside the working directory. Camofox is for the public web; it
  blocks localhost and private addresses except `https://*.wave.exposed`.
