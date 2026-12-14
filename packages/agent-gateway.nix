{
  lib,
  pkgs,
  apiKeyFile,
  baseUrlFile,
  mcpApiKeyFile,
  # The claude binary for opencode's claude-agent provider; only the opencode launcher sets it.
  claudePath ? null,
  # The muse binary (a wrapper) for the Muse plugin's provider; only the opencode launcher sets it.
  musePath ? null,
}:
package: client:
let
  program = package.meta.mainProgram;
  # Writes an OpenCode config fragment excluding models owned by other clients.
  # Names come from models.dev; OPENCODE_CONFIG merges the cliproxy provider.
  opencodeModels = pkgs.writeShellApplication {
    name = "opencode-gateway-models";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
      pkgs.jq
    ];
    text = ''
      target=$1
      work=$(mktemp -d)
      trap 'rm -rf "$work"' EXIT
      printf 'Authorization: Bearer %s\n' "$CLIPROXYAPI_API_KEY" |
        curl --fail --silent --show-error --max-time 5 --header @- \
          --output "$work/gateway.json" "$CLIPROXYAPI_BASE_URL/v1/models"
      curl --fail --silent --show-error --location --max-time 15 \
        --output "$work/catalog.json" https://models.dev/api.json
      jq --null-input --slurpfile gateway "$work/gateway.json" --slurpfile catalog "$work/catalog.json" '
        $catalog[0] as $catalog |
        def name($providers; $id): first($providers[] | $catalog[.].models[$id].name // empty) // $id;
        {openai: "OpenAI", xai: "xAI", anthropic: "Anthropic", google: "Google"} as $owners |
        # Native OpenCode serves its free models directly, never through this gateway.
        # Subscription models whose terms tie them to their own client stay out: Claude
        # comes through Claude Code (claude-agent) and Muse (Meta) only through Muse Code.
        [$gateway[0].data[] | select((.id | type == "string") and .owned_by != "antigravity"
          and .owned_by != "meta"
          and ((.id | startswith("claude-")) | not) and ((.id | startswith("zen/")) | not))] as $models |
        if ($models | length) == 0 then error("gateway lists no models") else
          {providers: {cliproxy: {models: ($models | map(
            (.id | split("/")) as $parts |
            {key: .id, value: ({capabilities: {tools: true}} + (
              if $parts[0] == "morph" and ($parts | length) == 2 then
                # models.dev lists Morph models but not the abliterated variant.
                ($parts[1] | rtrimstr("-abliterated")) as $base |
                {name: "[Morph] \(name(["morph"]; "morph-\($base)"))\(if $base == $parts[1] then "" else " Abliterated" end)"}
              else
                {name: "[\($owners[.owned_by] // .owned_by // "Gateway")] \(name(["openai", "opencode"]; .id))"}
              end) + (
              # OpenAI subscription models keep the provider default package.
              if .owned_by == "openai" and ($parts | length) == 1 then {}
              else {package: "@opencode/ai/providers/openai-compatible/responses"} end))}
          ) | from_entries)},
          # The plugin lists every model CLIProxy serves Muse Code: -contributor variants let Meta
          # train on the sessions, and the model picker offers only the newest model of a family,
          # so each line (muse-spark, muse-wonder, muse-wonder-full, muse-ember) gets its own.
          muse: {models: ([$gateway[0].data[].id | strings] | map({key: ., value: (
            if test("^muse-") and (test("-contributor$") | not)
            then {family: (capture("^(?<line>muse-[a-z-]+?)-[0-9]").line // .)}
            else {disabled: true} end)}) | from_entries)}}}
        end
      ' > "$work/models.json"
      mkdir -p "$(dirname "$target")"
      mv -f "$work/models.json" "$target"
    '';
  };
  launcher = pkgs.writeShellScript "${program}-gateway" ''
    set -euo pipefail
    ${lib.optionalString (client == "claude") ''
      # Nix owns the binary; opencode's claude-agent provider runs it.
      export DISABLE_AUTOUPDATER=1
    ''}
    case "''${1:-}" in
      --version|-V|-v|--help|-h|--completions|completion|completions)
        exec ${lib.getExe package} "$@"
        ;;
    esac
    unset MCP_GATEWAY_TOKEN
    if [[ -r ${lib.escapeShellArg mcpApiKeyFile} ]]; then
      MCP_GATEWAY_TOKEN=$(< ${lib.escapeShellArg mcpApiKeyFile})
      if [[ -n "$MCP_GATEWAY_TOKEN" ]]; then
        export MCP_GATEWAY_TOKEN
      else
        unset MCP_GATEWAY_TOKEN
      fi
    fi
    CLIPROXYAPI_API_KEY=$(< ${lib.escapeShellArg apiKeyFile})
    CLIPROXYAPI_BASE_URL=$(< ${lib.escapeShellArg baseUrlFile})
    export CLIPROXYAPI_API_KEY CLIPROXYAPI_BASE_URL
    CLIPROXYAPI_BASE_URL="''${CLIPROXYAPI_BASE_URL%/}"
    if [[ -z "$CLIPROXYAPI_API_KEY" || "$CLIPROXYAPI_BASE_URL" != https://* ]]; then
      printf 'Agent gateway requires a client key and HTTPS base URL in SOPS.\n' >&2
      exit 1
    fi
    ${lib.optionalString (client == "claude") ''
      export ANTHROPIC_BASE_URL="$CLIPROXYAPI_BASE_URL"
      export ANTHROPIC_AUTH_TOKEN="$CLIPROXYAPI_API_KEY"
      unset ANTHROPIC_API_KEY
      # The gateway lists only Anthropic's own models to Claude clients.
      export CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY=1
      # With a gateway token Claude Code writes 5-minute cache entries, which
      # expire during ordinary pauses and force full prompt rewrites.
      export ENABLE_PROMPT_CACHING_1H=1
    ''}
    ${lib.optionalString (client == "opencode" && claudePath != null) ''
      export OPENCODE_CLAUDE_PATH=${lib.escapeShellArg claudePath}
    ''}
    ${lib.optionalString (client == "opencode" && musePath != null) ''
      # The Muse plugin starts this muse, with Contributor mode off so Meta does not train on
      # the sessions.
      export MUSE_BIN=${lib.escapeShellArg musePath} MUSE_CONTRIBUTOR_MODE=0
    ''}
    ${lib.optionalString (client == "opencode") ''
      # Inline config is loaded after project config. Keep repo MCP entries for
      # other developers; this owner's remote servers use the gw- prefix.
      # OpenCode requires complete entries here and replaces them by name.
      # Inherited JSONC that jq cannot read is kept as is, without the overrides.
      if inline=$(${lib.getExe pkgs.jq} --compact-output --null-input \
        --argjson inherited "''${OPENCODE_CONFIG_CONTENT:-null}" '
        ($inherited // {}) * {mcp: {servers: {
          sentry: {type: "remote", url: "", disabled: true},
          posthog: {type: "remote", url: "", disabled: true},
          figma: {type: "remote", url: "", disabled: true},
          "anonimized-mcp": {type: "remote", url: "", disabled: true}
        }}}
      ' 2>/dev/null); then
        export OPENCODE_CONFIG_CONTENT="$inline"
      fi
      # The background service reads this when it starts, so newer models
      # appear after the service restarts.
      models="''${XDG_CACHE_HOME:-$HOME/.cache}/opencode/gateway-models-v4.json"
      if [[ ! -s "$models" || -n "$(${pkgs.findutils}/bin/find "$models" -mmin +360)" ]]; then
        ${lib.getExe opencodeModels} "$models" ||
          printf 'Could not refresh gateway models for OpenCode.\n' >&2
      fi
      if [[ -s "$models" ]]; then
        export OPENCODE_CONFIG="$models"
      fi
    ''}
    exec ${lib.getExe package} "$@"
  '';
in
pkgs.runCommand "${package.pname}-${package.version}-gateway"
  {
    inherit (package)
      pname
      version
      passthru
      meta
      ;
  }
  ''
    mkdir -p $out/bin
    ln -s ${package}/bin/* $out/bin/
    rm $out/bin/${program}
    # A copy, not a link.
    cp ${launcher} $out/bin/${program}
    if [ -d ${package}/share ]; then
      ln -s ${package}/share $out/share
    fi
  ''
