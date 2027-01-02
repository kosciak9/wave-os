{
  pkgs,
  lib,
  osConfig,
  config,
  ...
}:

let
  gateway =
    args:
    import ../../../packages/agent-gateway.nix (
      {
        inherit lib pkgs;
        mcpApiKeyFile = osConfig.sops.secrets."mcp-gateway/api-key".path;
        apiKeyFile = osConfig.sops.secrets."cliproxyapi/api-key".path;
        baseUrlFile = osConfig.sops.secrets."cliproxyapi/base-url".path;
      }
      // args
    );
  gatewayProvider = {
    env = [ "CLIPROXYAPI_API_KEY" ];
    package = "@opencode/ai/providers/openai-compatible/responses";
    settings = {
      baseURL = "{env:CLIPROXYAPI_BASE_URL}/v1";
      apiKey = "{env:CLIPROXYAPI_API_KEY}";
      # canonical = "openai" inherits OpenCode's WebSocket default; over it,
      # requests after an auto compaction fail with "No tool output found for
      # function call", apparently from CLIProxyAPI's socket history merging.
      transport = "http";
    };
  };
  cfg = config.programs.agents.opencode;
  # Shell wrapper named "zsh" (the fork then passes "+o nomatch -c" and reports zsh). Every -c
  # command runs in its own systemd-run scope in agent-commands.slice, with arguments unchanged;
  # SHELL inside points at the real zsh so nested shells do not nest scopes. Without -c (PTY, login)
  # the real zsh runs directly. If systemd-run cannot create the scope the command is refused.
  # systemd-run needs XDG_RUNTIME_DIR to reach the user manager; the command's environment may
  # come from a client without it, so default it to /run/user/$UID and keep an existing value.
  agentShell = pkgs.writeShellScriptBin "zsh" ''
    real_shell=${lib.getExe pkgs.zsh}
    export XDG_RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/run/user/$UID}"
    for arg in "$@"; do
      if [ "$arg" = "-c" ]; then
        SHELL=$real_shell exec ${pkgs.systemd}/bin/systemd-run --user --scope --quiet --collect --expand-environment=no --description='OpenCode shell command' \
          -p Slice=agent-commands.slice -p TimeoutStopSec=10s -- "$real_shell" "$@"
      fi
    done
    SHELL=$real_shell exec "$real_shell" "$@"
  '';
  # The binary behind opencode's claude-agent provider; it reads no Claude Code settings or hooks.
  claude = gateway { } pkgs.claude-code "claude";
  # Muse Code, Meta's `muse`, pinned to the x86_64 Linux build and checksum the muse-stable channel
  # (https://api.meta.ai/muse-code/channels/muse-stable) names. The Muse plugin's
  # docs/compatibility.md lists the versions it supports (1.7.2: 1.4.14 and later in the 1.x line).
  muse = pkgs.fetchurl {
    name = "muse";
    url = "https://lookaside.facebook.com/lookaside/muse/download/?channel=muse&version=1.4.28-R10562.1&file=muse-x86-linux";
    hash = "sha256-6mlghc+Y+chC02PVi3Xvnb02KiCs7PLaxDMPHcEkrM8=";
    executable = true;
  };
  # The muse the Muse plugin starts (MUSE_BIN): every model request goes to CLIProxy with the
  # gateway key the launcher exports, so muse uses the Meta login there and needs no
  # `muse login`. The plugin hands muse a private settings.json (XDG_CONFIG_HOME); Muse sends its
  # bearer only to a base_url pinned in settings, not to one given with -c or --base-url.
  museCliproxy = pkgs.writeShellScript "muse-cliproxy" ''
    set -eu
    umask 077
    dir="''${XDG_CONFIG_HOME:-$HOME/.config}/muse"
    mkdir -p "$dir"
    [ -s "$dir/settings.json" ] || printf '{"schema_version":1}\n' > "$dir/settings.json"
    ${lib.getExe pkgs.jq} --arg url "$CLIPROXYAPI_BASE_URL/v1" \
      '.endpoint_transport = {base_url: $url, auth: "bearer"} | .contributor_mode_enabled = false' \
      "$dir/settings.json" > "$dir/settings.json.new"
    mv -f "$dir/settings.json.new" "$dir/settings.json"
    META_API_KEY="$CLIPROXYAPI_API_KEY" exec ${muse} "$@"
  '';
  # The launcher sets OPENCODE_CLAUDE_PATH and MUSE_BIN, so a server a CLI starts finds both.
  opencode = gateway {
    claudePath = lib.getExe claude;
    musePath = museCliproxy;
  } cfg.package "opencode";
  cliConfig = lib.importJSON ./config/cli.json;
  mcpServers =
    lib.mapAttrs (_: command: {
      type = "local";
      inherit command;
    }) config.programs.agents.mcpServers
    // lib.listToAttrs (
      map (name: {
        name = "gw-${name}";
        value = {
          type = "remote";
          url = "${config.programs.agents.mcpGatewayURL}/${name}";
          headers.Authorization = "Bearer {env:MCP_GATEWAY_TOKEN}";
          oauth = false;
        };
      }) config.programs.agents.mcpGatewayServers
    );
  providers = {
    cliproxy = gatewayProvider // {
      name = "CLIProxy";
      canonical = "openai";
      package = "@opencode/ai/providers/openai/responses";
      # Filled at launch from the gateway; see packages/agent-gateway.nix.
      models = {
        # Sol's delegation briefs degrade with longer context; with the 15% buffer in opencode.jsonc
        # this input limit compacts it at 300k.
        "gpt-6.2-sol".limit = {
          context = 500000;
          input = 352941;
          output = 128000;
        };
      };
    };
    # Compacts at 400k like Claude; Muse's own 1M window would compact at 891k.
    muse.models = lib.genAttrs [ "muse-ember-1.1" "muse-wonder-1.0" "muse-wonder-full-1.0" ] (_: {
      limit.input = 470588;
    });
  };
in

{
  imports = [ ./settings.nix ];

  options.programs.agents.opencode = {
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.opencode;
      description = "The opencode build behind the `opencode` command and the local server.";
    };
    # The CLI and the desktop find the server through its registration in ~/.local/state/opencode; a
    # client of another version replaces it, so the unit runs the same build as the `opencode` command.
    server.enable = lib.mkEnableOption "the local opencode server (`opencode serve --service`) as a user service";
    # Run every agent shell command in its own scope inside the memory-capped agent-commands.slice
    # (see agentShell above), instead of in the server service's cgroup.
    commandScope.enable = lib.mkEnableOption "agent shell commands in memory-capped systemd-run scopes";
  };

  config = {
    home.packages = [
      opencode
      pkgs.opencode-rescue
      pkgs.camofox-browser-cli
    ];

    programs.zsh.generatedCompletions.opencode = "${cfg.package}/bin/opencode --completions zsh";

    xdg.configFile = {
      # This host's half of the settings; settings.nix writes the personal half over it.
      "opencode/opencode.json" = {
        text = builtins.toJSON {
          inherit providers;
          # Muse models (muse/) through Muse Code, the way Claude comes through Claude Code: opencode
          # runs the tools.
          plugins = [
            { package = "${pkgs.opencode-plugin-muse}/lib/node_modules/@jonathand34/opencode-plugin-muse"; }
          ];
          mcp.servers = mcpServers;
          # The server browser opens this machine's own addresses only under these names: previews
          # served through `wave dashboard` resolve here. opencode reads each experimental key from the
          # last file that sets it, so the personal half's `experimental` block does not hide this one.
          experimental.browser_server_host_own_hosts = [ ".wave.exposed" ];
        };
        force = true;
      };
      "opencode/cli.json" = {
        text = builtins.toJSON cliConfig;
        force = true;
      };
      # Only on wave-os hosts: AV coordinators install their own copies of these three, with the same
      # ids, from av.coordinator (/opt/av-plugins), and opencode would drop one of each as a duplicate.
      # PR watch, which babysit-pr and full-send rely on; opencode loads every file in plugins/.
      "opencode/plugins/pr-watch.ts" = {
        source = ./plugins/pr-watch.ts;
        force = true;
      };
      # Compacts idle sessions, except archived ones.
      "opencode/plugins/idle-compaction.ts" = {
        source = ./plugins/idle-compaction.ts;
        force = true;
      };
      # Shortens Tela's MCP instructions, which every session would otherwise carry in full.
      "opencode/plugins/mcp-instructions.ts" = {
        source = ./plugins/mcp-instructions.ts;
        force = true;
      };
      # Wakes a thread when the provider limit that stopped it has lifted.
      "opencode/plugins/limit-wake.ts" = {
        source = ./plugins/limit-wake.ts;
        force = true;
      };
      # NixOS's enableUserSlices drop-in sets ManagedOOMMemoryPressureLimit=80% for every user slice
      # in overrides.conf; the same file name here replaces that drop-in instead of merging with it. The
      # threshold and duration are lower than /user.slice's (60%, 30s), where oomd may pick the server.
      "systemd/user/agent-commands.slice.d/overrides.conf" = lib.mkIf cfg.commandScope.enable {
        text = ''
          [Slice]
          ManagedOOMMemoryPressure=kill
          ManagedOOMMemoryPressureLimit=50%
          ManagedOOMMemoryPressureDurationSec=20s
        '';
      };
    };

    systemd.user = lib.mkIf cfg.server.enable {
      slices = lib.mkIf cfg.commandScope.enable {
        agent-commands = {
          Unit.Description = "opencode agent shell commands";
          Slice = {
            MemoryHigh = "8G";
            MemoryMax = "10G";
            MemorySwapMax = "4G";
            # The oomd settings are in the overrides.conf drop-in above; set here, they would be overridden.
          };
        };
      };
      services.opencode = {
        Unit = {
          Description = "opencode server";
          After = [ "network-online.target" ];
          Wants = [ "network-online.target" ];
        };
        Service = {
          # Port and password come from ~/.config/opencode/service.json; the CLI writes the password there once.
          ExecStart = "${lib.getExe opencode} serve --service";
          # Agent shells keep this PATH, so it leads with the setuid wrappers (sudo, newuidmap).
          Environment = [
            "PATH=/run/wrappers/bin:${config.home.profileDirectory}/bin:/run/current-system/sw/bin:/usr/bin:/bin"
            # artifacts: charts and pages shown in the conversation. full_codemode: read, edit, write
            # and shell run inside Code Mode (glob and grep are hidden).
            # codemode_agents: agent() and llm() in scripts. sqlite_fts: opencode.session.search/read.
            # browser_server_host: without the desktop app the browser tools drive a headless Chromium
            # here instead of reporting `[browser.not_attached]`. browser_agent_cursor and
            # browser_comment_capture: the desktop pane draws the agent's pointer and attaches the element
            # a comment is about. todo: the todowrite tool and the plan pill above the composer (opt-in
            # only: the wildcards skip it).
            # The variable wins over a repository's own `experimental` settings.
            "OPENCODE_FLAGS=artifacts,full_codemode,codemode_agents,sqlite_fts,browser_server_host,browser_agent_cursor,browser_comment_capture,todo,standing_questions"
            # The server browser's Chromium; without it browser_server_host stays off. Pages may open popups,
            # which become tabs. Not playwright-driver's: that one lags behind security releases.
            "OPENCODE_BROWSER_EXECUTABLE=${
              lib.getExe (pkgs.chromium.override { commandLineArgs = "--disable-popup-blocking"; })
            }"
          ]
          ++ lib.optional cfg.commandScope.enable "SHELL=${lib.getExe agentShell}";
          WorkingDirectory = config.home.homeDirectory;
          # `serve --service` exits 0 while another registered service holds the port (such as one a CLI
          # started while this unit restarted); restarting anyway takes over once that one ends. The
          # gateway key is read at start: after rotating it, restart the unit.
          Restart = "always";
          RestartSec = 10;
          # Command scopes live in agent-commands.slice, outside this cgroup, so KillMode cannot
          # reach them; stop the slice with the service (also after a failure). The "-" keeps an
          # absent or already-stopped slice from failing the service.
          ExecStopPost = lib.mkIf cfg.commandScope.enable "-${pkgs.systemd}/bin/systemctl --user stop agent-commands.slice";
          KillMode = "mixed";
          TimeoutStopSec = 30;
          UMask = "0077";
        };
        Install.WantedBy = [ "default.target" ];
      };

      # Plugins run only inside a loaded Location: opencode unloads idle ones after an hour, and
      # after a restart none is loaded until a client opens one. A request without a directory
      # loads the home Location (the unit's working directory) and with it pr-watch's poller and
      # limit-wake's wakes; the other Locations still unload and free their MCP servers.
      services.opencode-keepalive = {
        Unit = {
          Description = "Keep a Location of the opencode server loaded";
          After = [ "opencode.service" ];
          Requisite = [ "opencode.service" ];
        };
        Service = {
          Type = "oneshot";
          ExecStart = toString (
            pkgs.writeShellScript "opencode-keepalive" ''
              password=$(${lib.getExe pkgs.jq} -r .password "$HOME/.config/opencode/service.json")
              # The password goes through stdin, not the process list.
              printf 'user = "opencode:%s"\n' "$password" |
                ${lib.getExe pkgs.curl} --silent --show-error --fail --max-time 60 --config - \
                  --output /dev/null http://127.0.0.1:49374/api/plugin
            ''
          );
        };
      };
      timers.opencode-keepalive = {
        Unit.Description = "Keep a Location of the opencode server loaded";
        Timer = {
          OnActiveSec = "2min";
          OnUnitActiveSec = "5min";
        };
        Install.WantedBy = [ "timers.target" ];
      };
    };
  };
}
