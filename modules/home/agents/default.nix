{
  config,
  lib,
  pkgs,
  ...
}:
let
  earshot = pkgs.callPackage ../../../packages/earshot.nix { };
  earshotSkills = pkgs.callPackage ../../../packages/earshot-skills.nix { inherit earshot; };
  claudeDirectory =
    config.home.sessionVariables.CLAUDE_CONFIG_DIR or "${config.home.homeDirectory}/.claude";
  codexDirectory = config.home.sessionVariables.CODEX_HOME or "${config.home.homeDirectory}/.codex";
  skills = {
    source = ./skills;
    force = true;
    recursive = true;
  };
  # Clauses every harness must receive, so the UI rules survive edits and rewraps.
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
  instructions = {
    Claude = config.home.file."claude-instructions".text;
    Codex = config.home.file."codex-instructions".text;
    OpenCode = config.xdg.configFile."opencode/AGENTS.md".text;
  };
in
{
  imports = [
    ./cua.nix
    ./harnesses.nix
    ./mcp.nix
    ../worktrunk.nix
  ];

  assertions = lib.mapAttrsToList (
    harness: instructions:
    let
      text = normalize instructions;
      missing = lib.filter (rule: !lib.hasInfix rule text) uiRules;
    in
    {
      assertion = missing == [ ];
      message = "${harness} agent instructions lack UI rules: ${lib.concatStringsSep "; " missing}";
    }
  ) instructions;

  programs.agents = {
    # Repositories whose project MCP servers Codex must load like Claude Code and OpenCode do.
    codexTrustedProjects = [
      "Developer/alergeek/firmowid"
      "Developer/alergeek/tcg-cheap"
    ];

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
  ];

  home.file = {
    ".agents/skills" = skills;
    ".agents/skills/earshot".source = "${earshotSkills}/earshot";
    ".agents/skills/real-sound".source = "${earshotSkills}/real-sound";
    "claude-skills" = skills // {
      target = "${claudeDirectory}/skills";
    };
    "claude-earshot-skill" = {
      source = "${earshotSkills}/earshot";
      target = "${claudeDirectory}/skills/earshot";
    };
    "claude-real-sound-skill" = {
      source = "${earshotSkills}/real-sound";
      target = "${claudeDirectory}/skills/real-sound";
    };
    "claude-instructions" = {
      text = instructionsText;
      target = "${claudeDirectory}/CLAUDE.md";
      force = true;
    };
    "codex-instructions" = {
      text = instructionsText;
      target = "${codexDirectory}/AGENTS.md";
      force = true;
    };
  }
  # Codex skips a skill whose SKILL.md is a symlink, as in the recursive
  # .agents/skills tree, but reads a skill directory that is one.
  // lib.mapAttrs' (
    name: _:
    lib.nameValuePair "codex-skill-${name}" {
      source = ./skills + "/${name}";
      target = "${codexDirectory}/skills/${name}";
    }
  ) (builtins.readDir ./skills);
  xdg.configFile."opencode/AGENTS.md" = {
    text = instructionsText;
    force = true;
  };
}
