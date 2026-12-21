{ config, pkgs, ... }:
let
  # The app adopts the opencode user service and never starts, replaces or stops one of its own,
  # and Nix pins its build, so it never checks for updates.
  desktop = pkgs.symlinkJoin {
    name = "opencode-av-desktop-configured";
    paths = [ pkgs.opencode-av-desktop ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram "$out/bin/opencode-desktop" --set OPENCODE_DESKTOP_EXTERNAL_SERVICE 1 \
        --set OPENCODE_DISABLE_AUTOUPDATE 1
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
