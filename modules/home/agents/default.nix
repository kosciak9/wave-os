# What agents get on wave-os hosts beyond ./shared.nix: the MCP servers, Camofox and the preview
# rules, which need this host's services.
{
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ./shared.nix
    ./cua.nix
    ./mcp.nix
  ];

  programs.agents = {
    hostInstructions = [ "ui-previews" ];

    # Window sizes, color schemes, videos and PDFs of local pages, which camofox and opencode's
    # server browser lack. Outputs stay out of the repositories. It runs as the user, so Chromium
    # isolates its pages (Playwright turns that off by default) and comes from nixpkgs' own package:
    # playwright-driver's lags behind security releases.
    mcpServers.playwright = [
      (lib.getExe pkgs.playwright-mcp)
      "--sandbox"
      "--executable-path"
      (lib.getExe pkgs.chromium)
      "--headless"
      "--caps"
      "devtools,pdf"
      "--output-dir"
      "/tmp/playwright-mcp"
    ];

    mcpGatewayServers = [
      "sentry-coordinator"
      "posthog-coordinator"
      "firmowid-anonymized"
      "tcg-cheap-prod"
      "context7"
      "parallel-search"
      "openseo"
      "kaneo"
      "tela"
    ];
  };

  # NixOS has no system bash or python3 for agents' shells. AV's Ubuntu sandboxes have their own,
  # which a Nix python3 would shadow for project scripts that expect apt's packages.
  home.packages = [
    pkgs.bash
    pkgs.fzf
    pkgs.python3
  ];

  # agent-browser has no completion command; zsh's generic completion reads the flags in --help.
  programs.zsh.generatedCompletions.agent-browser = "printf '#compdef agent-browser\\n_gnu_generic\\n'";

  # Drives the Camofox service of modules/home/camofox.
  home.file.".agents/skills/camofox-browser" = {
    source = ./skills/camofox-browser;
    force = true;
    recursive = true;
  };
}
