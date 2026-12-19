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
    # The module's model/language options end up in `hex settings apply`, which
    # treats transcription.model as read-only in 3.9.1 and silently keeps the
    # English default. The selection (Cohere Transcribe 2, pl — it won the
    # local Polish dictation tests over Whisper) lives in settings.json via
    # `hex model install cohere_transcribe_2 --language pl`; installModel then
    # only ensures the selected model is downloaded.
    installModel = true;
    settings = {
      shortcut_mode = "toggle";
      indicator_position = "bottom";
    };
  };

  programs.zsh.generatedCompletions.hex = "${lib.getExe config.programs.hex.package} completions zsh";
}
