## Previews on wave-os hosts

- Always give a web page's link as its `*.wave.exposed` URL, never `localhost`:
  it is how the owner reaches pages on remote hosts. Serve the page beyond
  loopback and give the URL that
  `wave dashboard add <project> <branch> --port <port>` prints. Running it again
  is harmless.
- In OpenCode, the `browser` tools drive the desktop app's preview pane, which
  the user sees. They work only while the session is open in the desktop app; on
  `[browser.not_attached]`, use Playwright.
- The `playwright` MCP server runs a headless Chromium on every host, for local
  pages without the desktop app: screenshots, window sizes, light and dark color
  schemes, and videos. Leave out `filename`: screenshots and videos land in
  `/tmp/playwright-mcp`, and a named file must stay inside the working
  directory. Camofox is for the public web; it blocks localhost and private
  addresses except `https://*.wave.exposed`.
