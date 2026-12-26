{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  # Mirror the AUR package's core dependencies so optional database drivers stay optional.
  sqlit =
    (inputs.sqlit.lib.${pkgs.stdenv.hostPlatform.system}.makeSqlit {
      extras = [ "postgres" ];
    }).overridePythonAttrs
      (old: {
        # nixpkgs looks the metadata up by pname, and the project is named sqlit-tui.
        pname = "sqlit-tui";
        # Structured attrs export only `env`, so upstream's plain SETUPTOOLS_SCM_PRETEND_VERSION
        # never reaches hatch-vcs; `env` cannot repeat that name, so export it here.
        preBuild = (old.preBuild or "") + ''
          export SETUPTOOLS_SCM_PRETEND_VERSION="$version"
        '';
      });
  weave = pkgs.callPackage ../../../packages/weave.nix { };
  # btop 1.4.8 segfaults at start while an amdgpu card is runtime-suspended (zilean's idle Polaris card):
  # aristocratos/btop#1973. Drop the patch once a release contains aristocratos/btop#1978.
  btop = pkgs.btop.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ../../../packages/patches/btop-suspended-amdgpu.patch ];
  });
in
{
  # System GC skips Home Manager generations in ~/.local/state/nix/profiles.
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
    persistent = true;
  };
  # Home Manager passes the options string as one launchd argument on darwin.
  launchd.agents.nix-gc.config.ProgramArguments = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (
    lib.mkForce [
      "/nix/var/nix/profiles/default/bin/nix-collect-garbage"
      "--delete-older-than"
      "14d"
    ]
  );

  # The passphrase-protected admin age key edits ~/.config/secrets until a YubiKey replaces it.
  home.sessionVariables.SOPS_AGE_KEY_CMD = "age -d ${config.home.homeDirectory}/.config/secrets/keys/admin.age";

  home.packages = with pkgs; [
    age
    age-plugin-yubikey
    bat
    btop
    httpie
    infisical
    sops
    sqlit
    ssh-to-age
    tmux
    weave
  ];

  programs.zsh.generatedCompletions.infisical = "${lib.getExe pkgs.infisical} completion zsh";
}
