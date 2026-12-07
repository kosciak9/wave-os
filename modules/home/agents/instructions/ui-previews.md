# Previews on wave-os hosts

- Always give a web page's link as its `*.wave.exposed` URL, never `localhost`:
  it is how the owner reaches pages on remote hosts. Serve the page beyond
  loopback and give the URL that
  `wave dashboard add <project> <branch> --port <port>` prints. Running it again
  is harmless.
- In OpenCode, the `browser` tools come first. With the session open in the
  desktop app they drive its preview pane, which the user sees; without it they
  drive a headless Chromium on this host, which the user can watch and take over
  from the session's Browser panel. Load the `browser` skill before the first
  call.
- The `playwright` MCP server covers the rest: window sizes, light and dark
  color schemes and videos, which the `browser` tools refuse on a server tab
  with `[browser.unsupported]`, and PDFs, which they lack. Use it as well when
  they answer `[browser.not_attached]` or `[browser.host_unavailable]`. Leave
  out `filename`: screenshots and videos land in `/tmp/playwright-mcp`, and a
  named file must stay inside the working directory. Camofox is for the public
  web; it blocks localhost and private addresses except
  `https://*.wave.exposed`.
