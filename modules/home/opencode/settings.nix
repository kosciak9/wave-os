# The personal half of the opencode settings, the same on every machine that runs opencode for
# kosciak: wave-os hosts and AV coordinators. The machine adds its half, the providers and MCP
# servers, as ~/.config/opencode/opencode.json; opencode reads that first and this
# opencode.jsonc over it.
_: {
  xdg.configFile = {
    "opencode/opencode.jsonc" = {
      source = ./config/opencode.jsonc;
      force = true;
    };
    "opencode/commands" = {
      source = ./config/commands;
      force = true;
      recursive = true;
    };
    # Safety Net requires interactive policy apply; keep the active policy user-owned.
    "cc-safety-net/policy-proposal.json".source = ./config/safety-net-policy.json;
  };
}
