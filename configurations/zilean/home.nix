{ pkgs, ... }:

{
  imports = [
    ../../modules/home/agents
    ../../modules/home/camofox/linux.nix
    ../../modules/home/cli
    ../../modules/home/devenv
    ../../modules/home/git.nix
    ../../modules/home/mcp-gateway
    ../../modules/home/neovim
    ../../modules/home/opencode
    ../../modules/home/starship
    ../../modules/home/t3code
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
    ];
  };

  programs = {
    home-manager.enable = true;
    password-store.enable = true;
    agents = {
      cua.enable = false;
      # Beside T3 until the move to opencode is done; reached at zilean.wave.exposed:14096.
      opencode = {
        package = pkgs.opencode-av;
        server.enable = true;
      };
    };
  };

  xdg.enable = true;
}
