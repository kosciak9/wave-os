{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Hex has no copy-only dictation mode on Linux (labs.copy_only is
  # macOS/Windows only), so the toggle stops with --print and copies the
  # transcript to the clipboard instead of pasting it.
  toggleCopy = pkgs.writeShellApplication {
    name = "wave-hex-toggle-copy";
    runtimeInputs = with pkgs; [
      jq
      wl-clipboard
    ];
    text = ''
      hex_bin=${lib.getExe config.programs.hex.package}
      recording=$($hex_bin status --json | ${lib.getExe pkgs.jq} -r '.capture.recording == "dictation"')
      if [ "$recording" = "true" ]; then
        text="$($hex_bin dictation stop --print)" || exit 0
        # wl-clipboard 2.3 has no --selection flag (clipboard is the
        # default); passing one made wl-copy fail and copy nothing.
        [ -n "$text" ] && printf '%s' "$text" | ${lib.getExe' pkgs.wl-clipboard "wl-copy"}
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
      indicator_position = "bottom";
      # Terminals paste on Ctrl+Shift+V, not the Ctrl+V Hex sends by default.
      paste_with_shift = true;
      # dictation_hotkey is a required setting in 3.9.1: `none` is refused
      # ("add a modifier, such as option+none"), so Alt+Space cannot be
      # cleared. Move it to an unused combo instead; SUPER+D (the clipboard
      # toggle above) is the only dictation entry point in practice.
      dictation_hotkey = "control+option+shift+f12";
    };
  };

  home.packages = [
    toggleCopy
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
