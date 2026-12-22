// Shortens the instructions of MCP servers whose own text is too long for every session's prompt.
// Tela sends its whole page-block reference (about 9,000 characters) on connect; the same text is
// its `tela://authoring-guide` resource, so the prompt only says when to read it.
//
// The `<server name="…">` blocks come from opencode's MCP instructions. claude-agent copies the
// instructions into a request option before this hook runs, and other providers send the system
// parts, so both are rewritten, as are the notices about servers that connect later. If opencode
// changes the block format, the server's full text goes through unchanged.
import { Plugin } from "@opencode/plugin"

const INSTRUCTIONS: Record<string, string> = {
  "gw-tela": `Tela is the team wiki; pages are markdown with extra blocks.
- Find: \`search\` for a known title, term or error string; \`research\` for a question by meaning, when the server has an embedder. Then \`get_page\` (\`format:"map"\` for the outline, \`section\` for one part of a long page).
- Edit: \`patch_page\` with only the change; \`update_page\` with \`body\` replaces the whole page.
- Before you write or restructure a page, read the block syntax (callouts, tabs, charts, timelines, diagrams): \`tools.opencode.read_mcp_resource({ server: "gw-tela", uri: "tela://authoring-guide" })\`. Decks, sheets and imports of existing files have their own guide tools: \`deck_authoring_guide\`, \`sheet_authoring_guide\`, \`import_guide\`.
- After an edit run \`lint_page\`: the reader silently drops unknown blocks, raw HTML and links to missing pages. \`preview_page\` shows the rendered page.`,
}

// Notices in the session history have their angle brackets escaped.
const BLOCK = /^( *(?:<|&lt;)server name="([^"]+)"(?:>|&gt;)\n(?: *Use tools from this server through `execute`[^\n]*\n)?)[\s\S]*?^( *(?:<|&lt;)\/server(?:>|&gt;))$/gm

function shorten(text: string) {
  return text.replace(BLOCK, (block, head: string, server: string, end: string) => {
    const instructions = INSTRUCTIONS[server]
    if (instructions === undefined) return block
    return `${head}${instructions.replace(/^/gm, "    ")}\n${end}`
  })
}

export default Plugin.define({
  id: "mcp-instructions",
  async setup(ctx) {
    for (const kind of ["context", "generate", "compaction"] as const) {
      await ctx.session.hook(kind, (event) => {
        event.system = event.system.map((part) => ({ ...part, text: shorten(part.text) }))
        for (const [key, value] of Object.entries(event.options))
          if (typeof value === "string") event.options[key] = shorten(value)
        // A server that connects or changes during the session is announced in the history instead.
        event.messages = event.messages.map((message) =>
          message.role === "system"
            ? {
                ...message,
                content: message.content.map((part) =>
                  part.type === "text" ? { ...part, text: shorten(part.text) } : part,
                ),
              }
            : message,
        )
      })
    }
  },
})
