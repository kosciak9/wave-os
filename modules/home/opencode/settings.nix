# The personal half of the opencode settings, the same on every machine that runs opencode for
# kosciak: wave-os hosts and AV coordinators. The machine adds its half, the providers and MCP
# servers, as ~/.config/opencode/opencode.json; opencode reads that first and this
# opencode.jsonc over it. Hosts may still override the model defaults below.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.agents.opencode;
  ccSafetyNet = pkgs.fetchzip {
    url = "https://registry.npmjs.org/cc-safety-net/-/cc-safety-net-2.6.15.tgz";
    hash = "sha256-s+WPxuYJePAM1BcFTlnfv8La5qMBN6x9+ukCVURqiug=";
  };
  # Copy the entrypoint instead of linking it: after module realpath resolution its
  # own directory still contains the dependency.
  safetyNetPlugin = pkgs.runCommand "opencode-safety-net" { } ''
    mkdir -p $out/node_modules
    cp ${./plugins/safety-net.ts} $out/index.ts
    ln -s ${ccSafetyNet} $out/node_modules/cc-safety-net
  '';
  # The picker keeps the current Claude models: the haiku, sonnet and opus aliases and Fable 5.2.
  claudeModels =
    lib.genAttrs
      [
        "claude-3-5-haiku-20241022"
        "claude-3-7-sonnet-20250219"
        "claude-fable-5"
        "claude-fable-5-1"
        "claude-haiku-4-5-20251001"
        "claude-opus-4-5-20251101"
        "claude-opus-4-6"
        "claude-opus-4-7"
        "claude-opus-4-8"
        "claude-opus-5"
        "claude-sonnet-4-20250514"
        "claude-sonnet-4-5-20250929"
        "claude-sonnet-4-6"
        "claude-sonnet-5"
      ]
      (_: {
        disabled = true;
      })
    # Claude reports a 1M window, which would put auto compaction at 800k; this input limit puts it at 400k.
    // lib.genAttrs [ "haiku" "sonnet" "opus" "claude-fable-5-2" ] (_: {
      limit.input = 600000;
    });
  # Asks the user for a secret in a desktop dialog that hides it, keeps it in the server's memory
  # and redacts it from everything sent to the model. Opencode itself provides @opencode/plugin.
  # The patch adds options.ots.url: when no dialog client answers, the get tool's error tells the
  # agent to ask the owner for a one-time link on that Onetime Secret server, and get accepts the
  # link as "link", reveals it anonymously (which burns it) and stores the value like a dialog
  # answer. The phone app runs no plugin GUI, so this is its way to hand over a secret. The shell
  # hook also names each secret on event.secretEnv, so a newer core redacts it from a command's
  # on-disk output file.
  # Observed on onetimesecret/onetimesecret:v0.26.21: a secret link is <origin>/secret/<key> with a
  # 62-character base36 key; POST <origin>/api/v2/guest/secret/<key>/reveal with {"continue":"true"}
  # needs no auth and answers 200 {"record":{"secret_value":...}} once, then 404
  # {"error_type":"RecordNotFound"} for a used, expired or unknown key. A plain GET of the
  # /secret/<key> page only serves the web app and does not burn the key, and the sender's receipt is
  # a different key on /receipt/<key>; the form's labels are "Expires in", "Passphrase" and
  # "Create a secret link", and the created link sits in a box beside a copy button.
  blindfold = pkgs.applyPatches {
    name = "opencode-blindfold-0.5.1-ots-link";
    src = pkgs.fetchzip {
      url = "https://registry.npmjs.org/opencode-blindfold/-/opencode-blindfold-0.5.1.tgz";
      hash = "sha256-1mwW7p3Y4ddyQUDRSDsTH492Q/CX745Rtb5cXU8eZxY=";
    };
    patches = [ ./blindfold/ots-link.patch ];
  };
  plugins = [
    {
      package = "${blindfold}";
      options = {
        # Without Code Mode the get tool only stores the secret and never returns it, so it
        # reaches only shell commands that name it, each approved by the user.
        codemode.enabled = false;
        ots.url = "https://one.d.alergeek.me";
      };
    }
  ];
in
{
  options.programs.agents.opencode = {
    # Main sessions spend the Claude subscription, on wave-os and AV alike; AV coordinators
    # connect the Claude Agent provider themselves.
    defaultModel = lib.mkOption {
      type = lib.types.str;
      default = "claude-agent/opus";
      description = "Default provider/model for new OpenCode sessions.";
    };
    providerConfig = lib.mkOption {
      type = lib.types.attrs;
      default = {
        claude-agent.models.opus.settings.effort = "high";
      };
      description = "Provider and per-model defaults; explicit session variants override these settings.";
    };
    # Needs the fork's plugin API (experimental.generate.text, session.synthetic) and the
    # claude-agent provider the judge runs on, so hosts opt in.
    stopGate.enable = lib.mkEnableOption "the stop-gate plugin, which judges every finished turn of a thread and logs whether the agent stopped too early; it only observes unless its dryRun option is turned off";
  };

  config.xdg.configFile = {
    "opencode/opencode.jsonc" = {
      text =
        lib.replaceStrings
          [ "@defaultModel@" "@providerConfig@" "@plugins@" ]
          [
            cfg.defaultModel
            (builtins.toJSON (lib.recursiveUpdate { claude-agent.models = claudeModels; } cfg.providerConfig))
            (builtins.toJSON plugins)
          ]
          (builtins.readFile ./config/opencode.jsonc);
      force = true;
    };
    "opencode/commands" = {
      source = ./config/commands;
      force = true;
      recursive = true;
    };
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
    # Wakes a thread when the provider limit that stopped it has lifted.
    "opencode/plugins/limit-wake.ts" = {
      source = ./plugins/limit-wake.ts;
      force = true;
    };
    # Answers opencode-blindfold secret requests from servers added to OpenCode Desktop; its own
    # GUI only listens to the desktop's built-in server. Desktop loads plugin GUIs only from its
    # own server, so on a server it merely connects to, such as an AV coordinator, this stays idle.
    # See the plugin's package.json.
    "opencode/plugins/blindfold-desktop" = {
      source = ./plugins/blindfold-desktop;
      force = true;
    };
    # Package resolution from the plugin finds this pinned dependency without an npm install.
    "opencode/plugins/safety-net" = {
      source = safetyNetPlugin;
      force = true;
    };
  }
  // lib.optionalAttrs cfg.stopGate.enable {
    # Judges whether a thread's agent stopped too early; observes and logs only (dryRun defaults to true).
    "opencode/plugins/stop-gate.ts" = {
      source = ./plugins/stop-gate.ts;
      force = true;
    };
  };
}
