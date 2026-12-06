# Agent instructions, skills and the personal opencode settings for AV sandboxes (as `dev`)
# and their coordinator (as `coordinator`) on Ubuntu with multi-user Nix. The coordinator
# activates this for whichever user runs it, so the identity comes from the environment
# (evaluate with --impure). AV owns the other half of the opencode settings (opencode.json:
# CLIProxy and the config panel's MCP servers) and the Git identity there, and there is no
# user session.
{ pkgs, ... }:
{
  # The same as on the wave-os hosts, less what needs their services: the MCP servers,
  # Camofox and *.wave.exposed previews. Sandboxes serve previews at their own URLs.
  imports = [ ../../modules/home/agents/shared.nix ];
  programs.agents.hostInstructions = [ "sandbox-previews" ];

  home = {
    username = builtins.getEnv "USER";
    homeDirectory = builtins.getEnv "HOME";
    stateVersion = "26.11";
  };

  # Every sandbox activates this, so leave out what Home Manager adds by default but nothing
  # here uses: systemd (there is no user session), man-db, MIME data and every glibc locale.
  systemd.user.enable = false;
  programs.man.enable = false;
  xdg.mime.enable = false;
  manual.manpages.enable = false;
  i18n.glibcLocales = pkgs.glibcLocales.override {
    allLocales = false;
    locales = [ "en_US.UTF-8/UTF-8" ];
  };
  news.display = "silent";
}
