{ config, pkgs, ... }:
let
  # The fork's Nix package keeps OpenCode's desktop entry and icon name, but the app runs as AVCode:
  # its window's app id and its notifications' desktop entry are me.alergeek.avcode.
  entry = pkgs.makeDesktopItem {
    name = "me.alergeek.avcode";
    desktopName = "AVCode";
    exec = "opencode-desktop %u";
    icon = "avcode";
    startupWMClass = "me.alergeek.avcode";
    categories = [ "Development" ];
    mimeTypes = [ "x-scheme-handler/opencode" ];
  };
  # The app adopts the opencode user service and never starts, replaces or stops one of its own,
  # and Nix pins its build, so it never checks for updates.
  desktop = pkgs.symlinkJoin {
    name = "opencode-av-desktop-configured";
    paths = [
      pkgs.opencode-av-desktop
      entry
    ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram "$out/bin/opencode-desktop" --set OPENCODE_DESKTOP_EXTERNAL_SERVICE 1 \
        --set OPENCODE_DISABLE_AUTOUPDATE 1
      rm "$out/share/applications/ai.opencode.desktop.desktop"
      for icon in "$out"/share/icons/hicolor/*/apps/ai.opencode.desktop.png; do
        mv "$icon" "$(dirname "$icon")/avcode.png"
      done
    '';
    inherit (pkgs.opencode-av-desktop) meta;
  };
in
{
  assertions = [
    {
      assertion = config.programs.agents.opencode.server.enable;
      message = "the opencode desktop needs programs.agents.opencode.server.enable";
    }
  ];

  home.packages = [ desktop ];
}
