{
  config,
  lib,
  pkgs,
  ...
}:
let
  # SUPER+D: plain dictation toggle with automatic paste (no clipboard
  # detour). While Annotate records it stops the capture instead of
  # starting a dictation over it; `status --json` does not report Annotate,
  # so that check reads `hex annotate status` ("Capturing into …").
  dictate = pkgs.writeShellApplication {
    name = "wave-hex-dictate";
    runtimeInputs = with pkgs; [ jq ];
    text = ''
      hex_bin=${lib.getExe config.programs.hex.package}
      recording=$($hex_bin status --json | ${lib.getExe pkgs.jq} -r '.capture.recording')
      annotate_status=$($hex_bin annotate status)
      if [ "$recording" = "dictation" ]; then
        $hex_bin dictation stop
      elif [ "''${annotate_status#Capturing}" != "$annotate_status" ]; then
        $hex_bin annotate stop
      else
        $hex_bin dictation start
      fi
    '';
  };

  # SUPER+CTRL+D cancels a running dictation; when nothing is being
  # transcribed it toggles Annotate instead, so one bind covers both.
  cancelOrAnnotate = pkgs.writeShellApplication {
    name = "wave-hex-cancel-or-annotate";
    runtimeInputs = with pkgs; [ jq ];
    text = ''
      hex_bin=${lib.getExe config.programs.hex.package}
      recording=$($hex_bin status --json | ${lib.getExe pkgs.jq} -r '.capture.recording')
      if [ "$recording" = "dictation" ]; then
        $hex_bin dictation cancel
      else
        $hex_bin annotate toggle
      fi
    '';
  };
in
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
      # Top, under the Annotate capsule (its edge is hardcoded there), so
      # dictation and Annotate indicators share one spot instead of
      # splitting between the top and bottom edges.
      indicator_position = "top";
      # Terminals paste on Ctrl+Shift+V, not the Ctrl+V Hex sends by default.
      paste_with_shift = true;
      # dictation_hotkey is a required setting in 3.9.1: `none` is refused
      # ("add a modifier, such as option+none"), so Alt+Space cannot be
      # cleared. Move it to an unused combo instead; SUPER+D (the dictate
      # toggle above) is the only dictation entry point in practice.
      dictation_hotkey = "control+option+shift+f12";
    };
  };

  home.packages = [
    dictate
    cancelOrAnnotate
  ];

  # Annotate records through Hyprland's ScreenCast portal, whose picker shows
  # on every capture until a restore token is saved. Pre-check its "Remember
  # this choice" box so one accepted picker persists the token.
  xdg.configFile."hypr/xdph.conf".text = ''
    screencopy {
        allow_token_by_default = true
    }
  '';

  programs.zsh.generatedCompletions.hex = "${lib.getExe config.programs.hex.package} completions zsh";
}
