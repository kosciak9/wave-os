{
  config,
  lib,
  pkgs,
  ...
}:

let
  recordingDirectory = "${config.xdg.dataHome}/whisper/recordings";
  modelPath = "${pkgs.cohere-transcribe-model}/share/cohere-transcribe/cohere-transcribe-2-q5_0.gguf";
  recordingPython = pkgs.python3.withPackages (ps: [ ps.aiohttp ]);
  recordingProxy = pkgs.writeScriptBin "whisper-recording-proxy" (
    "#!${lib.getExe recordingPython}\n" + builtins.readFile ./recording-proxy.py
  );
  service = description: execStart: {
    Unit.Description = description;
    Service = {
      ExecStart = lib.escapeShellArgs execStart;
      Restart = "always";
      RestartSec = 10;
      UMask = "0077";
    };
    Install.WantedBy = [ "default.target" ];
  };
in
{
  options.services.whisper-recording-proxy.tailnetInterface = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    description = ''
      Also listen on the IPv4 address of this interface, resolved at every
      bind attempt and retried every 10s until it binds, besides loopback.
      The firewall must admit the port on that interface only.
    '';
  };

  config = {
    home.activation.whisperDirectories =
      lib.hm.dag.entryBetween [ "reloadSystemd" ] [ "writeBoundary" ]
        ''
          run install -d -m 0700 -- ${lib.escapeShellArg recordingDirectory}
        '';

    systemd.user.services = {
      # On the GPU through Vulkan. Clean mode leaves out fillers and repetitions for every client,
      # close to how Whisper wrote. ffmpeg decodes what CrispASR cannot itself, such as M4A and AAC.
      transcription-server = lib.recursiveUpdate (service "CrispASR transcription server" [
        (lib.getExe pkgs.crispasr)
        "--server"
        "--model"
        modelPath
        "--host"
        "127.0.0.1"
        "--port"
        "18081"
        "--language"
        "auto"
        "--transcript-mode"
        "clean"
      ]) { Service.Environment = [ "PATH=${lib.makeBinPath [ pkgs.ffmpeg ]}" ]; };

      whisper-recording-proxy = service "transcription recording proxy" (
        [
          (lib.getExe recordingProxy)
          "--archive-dir"
          recordingDirectory
          "--backend-model"
          modelPath
          "--backend-runtime"
          "crispasr"
          "--backend-version"
          pkgs.crispasr.version
        ]
        ++ lib.optional (
          config.services.whisper-recording-proxy.tailnetInterface != null
        ) "--interface=${config.services.whisper-recording-proxy.tailnetInterface}"
      );
    };
  };
}
