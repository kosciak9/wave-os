{
  config,
  lib,
  pkgs,
  ...
}:
let
  earshot = pkgs.callPackage ../../../packages/earshot.nix { };
  earshotSkills = pkgs.callPackage ../../../packages/earshot-skills.nix { inherit earshot; };
  skills = {
    source = ./skills;
    force = true;
    recursive = true;
  };
  # Clauses the instructions must contain, so the UI rules survive edits and rewraps.
  uiRules = [
    "# UI changes"
    "pass on the `UI changes` rules"
    "finish it by showing the change in the running app"
    "embed screenshots of the running app"
    "Add a short video when the change is about interaction"
    "Only screenshots and videos of the current code count"
    "If you cannot run or capture the UI, say so and fix that first."
  ];
  normalize =
    text:
    lib.concatStringsSep " " (
      lib.filter (s: lib.isString s && s != "") (builtins.split "[[:space:]]+" text)
    );
  instructionsText = import ./instructions [
    "managed"
    "communication"
    "execution"
    "delegation"
    "model-routing"
    "opencode"
    "ui-changes"
    "ui-previews"
    "evidence"
    "transcribed-messages"
    "worktrees"
  ];
  instructions = config.xdg.configFile."opencode/AGENTS.md".text;
in
{
  imports = [
    ./cua.nix
    ./mcp.nix
    ../worktrunk.nix
  ];

  assertions =
    let
      missing = lib.filter (rule: !lib.hasInfix rule (normalize instructions)) uiRules;
    in
    [
      {
        assertion = missing == [ ];
        message = "OpenCode agent instructions lack UI rules: ${lib.concatStringsSep "; " missing}";
      }
    ];

  programs.agents = {
    # Headless previews of local pages, with the window sizes, color schemes and videos that
    # camofox and the desktop app's browser lack. Outputs stay out of the repositories.
    mcpServers.playwright = [
      (lib.getExe pkgs.playwright-mcp)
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
    ];
  };

  home.packages = [
    earshot
    pkgs.ffmpeg
    pkgs.bash
    pkgs.fzf
    pkgs.jq
    pkgs.python3
  ];

  home.file = {
    ".agents/skills" = skills;
    ".agents/skills/earshot".source = "${earshotSkills}/earshot";
    ".agents/skills/real-sound".source = "${earshotSkills}/real-sound";
  };
  xdg.configFile."opencode/AGENTS.md" = {
    text = instructionsText;
    force = true;
  };
}
