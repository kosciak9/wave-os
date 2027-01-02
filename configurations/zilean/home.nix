{ pkgs, ... }:

let
  # ssh-add without a terminal: agents get the passphrase from opencode-blindfold. ssh-add asks
  # again after a wrong passphrase, so the helper answers only the first prompt.
  askpass = pkgs.writeShellScript "ssh-unlock-askpass" ''
    case $1 in
      "Bad passphrase"*)
        echo "ssh-unlock: wrong passphrase" >&2
        exit 1
        ;;
    esac
    printf '%s\n' "$SSH_KEY_PASSPHRASE"
  '';
  sshUnlock = pkgs.writeShellApplication {
    name = "ssh-unlock";
    runtimeInputs = [ pkgs.openssh ];
    text = ''
      if [[ -z ''${SSH_KEY_PASSPHRASE-} ]]; then
        echo "ssh-unlock: set SSH_KEY_PASSPHRASE to the SSH key's passphrase" >&2
        exit 2
      fi
      SSH_ASKPASS=${askpass} SSH_ASKPASS_REQUIRE=force exec ssh-add "$@" </dev/null
    '';
  };
in
{
  imports = [
    ../../modules/home/agents
    ../../modules/home/camofox/linux.nix
    ../../modules/home/cli
    ../../modules/home/devenv
    ../../modules/home/git.nix
    ../../modules/home/neovim
    ../../modules/home/obsidian
    ../../modules/home/opencode
    ../../modules/home/starship
    ../../modules/home/whisper/linux.nix
    ../../modules/home/zoxide
    ../../modules/home/zsh
    ../../modules/home/zsh/linux.nix
  ];

  home = {
    username = "kosciak";
    homeDirectory = "/home/kosciak";
    stateVersion = "26.11";
    sessionPath = [
      "$HOME/.cargo/bin"
      "$HOME/.local/bin"
    ];
    packages = with pkgs; [
      fd
      jq
      nodejs
      ripgrep
      tesseract
      trash-cli
      sshUnlock
    ];
  };

  services.whisper-recording-proxy.tailnetInterface = "tailscale0";

  programs = {
    home-manager.enable = true;
    zsh.generatedCompletions.ssh-unlock = "printf '%s\\n' '#compdef ssh-unlock' '_files'";
    password-store.enable = true;
    agents = {
      cua.enable = false;
      # Reached at zilean.wave.exposed:14096.
      opencode = {
        package = pkgs.opencode-av;
        server.enable = true;
        commandScope.enable = true;
      };
    };
  };

  xdg.enable = true;
}
