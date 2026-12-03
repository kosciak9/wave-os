# The personal half of the opencode settings, the same on every machine that runs opencode for
# kosciak: wave-os hosts and AV coordinators. The machine adds its half, the providers and MCP
# servers, as ~/.config/opencode/opencode.json; opencode reads that first and this
# opencode.jsonc over it. Hosts select model defaults without requiring the same providers on AV.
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
in
{
  options.programs.agents.opencode = {
    defaultModel = lib.mkOption {
      type = lib.types.str;
      default = "cliproxy/morph/kimik31";
      description = "Default provider/model for new OpenCode sessions.";
    };
    providerConfig = lib.mkOption {
      type = lib.types.attrs;
      default = {
        cliproxy.models."morph/kimik31".settings.reasoningEffort = "medium";
      };
      description = "Provider and per-model defaults; explicit session variants override these settings.";
    };
  };

  config.xdg.configFile = {
    "opencode/opencode.jsonc" = {
      text =
        lib.replaceStrings
          [ "@defaultModel@" "@providerConfig@" ]
          [
            cfg.defaultModel
            (builtins.toJSON cfg.providerConfig)
          ]
          (builtins.readFile ./config/opencode.jsonc);
      force = true;
    };
    "opencode/commands" = {
      source = ./config/commands;
      force = true;
      recursive = true;
    };
    # Package resolution from the wrapper finds this pinned dependency without an npm install.
    "opencode/plugins/safety-net" = {
      source = safetyNetPlugin;
      force = true;
    };
    # Safety Net requires interactive policy apply; keep the active policy user-owned.
    "cc-safety-net/policy-proposal.json".source = ./config/safety-net-policy.json;
  };
}
