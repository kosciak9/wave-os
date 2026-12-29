# Instructions, skills and opencode settings that agents get wherever they run for kosciak: the
# wave-os hosts (./default.nix) and AV coordinators with their sandboxes (configurations/selenge).
# Keep here everything that works on both; a host adds only what needs its own services.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  agentBrowser = pkgs.callPackage ../../../packages/agent-browser.nix { };
  earshot = pkgs.callPackage ../../../packages/earshot.nix { };
  earshotSkills = pkgs.callPackage ../../../packages/earshot-skills.nix { inherit earshot; };
  securityAuditSkill = pkgs.callPackage ../../../packages/security-audit-skill.nix { };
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
  instructions = config.xdg.configFile."opencode/AGENTS.md".text;
in
{
  imports = [
    ../opencode/settings.nix
    # The instructions create worktrees with `wt`.
    ../worktrunk.nix
  ];

  options.programs.agents.hostInstructions = lib.mkOption {
    type = with lib.types; listOf str;
    default = [ ];
    description = "Pieces of ./instructions that hold only on this host, appended to the shared ones.";
  };

  config = {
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

    # The earshot and real-sound skills run earshot, and the agent-browser skill records video
    # with ffmpeg. The security-audit skill unpacks dependency sources with unzip.
    home.packages = [
      agentBrowser
      earshot
      pkgs.ffmpeg
      pkgs.jq
      pkgs.unzip
    ];

    home.file = {
      # camofox-browser drives the Camofox service, which AV sandboxes lack; ./default.nix adds it.
      ".agents/skills" = {
        source = lib.fileset.toSource {
          root = ./skills;
          fileset = lib.fileset.difference ./skills ./skills/camofox-browser;
        };
        force = true;
        recursive = true;
      };
      ".agents/skills/earshot".source = "${earshotSkills}/earshot";
      ".agents/skills/real-sound".source = "${earshotSkills}/real-sound";
      ".agents/skills/security-audit" = {
        source = "${securityAuditSkill}/security-audit";
        force = true;
        recursive = true;
      };
    };

    xdg.configFile."opencode/AGENTS.md" = {
      text = import ./instructions (
        [
          "managed"
          "communication"
          "execution"
          "delegation"
          "model-routing"
          "opencode"
          "ui-changes"
          "evidence"
          "transcribed-messages"
          "worktrees"
        ]
        ++ config.programs.agents.hostInstructions
      );
      force = true;
    };
  };
}
