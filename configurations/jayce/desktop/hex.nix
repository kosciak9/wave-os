{
  config,
  lib,
  ...
}:
{
  programs.hex = {
    enable = true;
    autostart = true;
    systemdTarget = "wayland-session@hyprland.desktop.target";
    # Cohere Transcribe 2 won the local Polish dictation tests over Whisper.
    model = "cohere_transcribe_2";
    language = "pl";
    installModel = true;
    settings = {
      shortcut_mode = "toggle";
      indicator_position = "bottom";
    };
  };

  programs.zsh.generatedCompletions.hex = "${lib.getExe config.programs.hex.package} completions zsh";
}
