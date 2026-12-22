{
  lib,
  writeShellApplication,
  runCommand,
  installShellFiles,
  opencode,
}:
# Free OpenCode models with the default configuration, for when the gateway, its secrets or the
# main server are down. --standalone avoids the background service, which keeps the configuration
# it was started with.
#
# Configuration, data (the database with sessions, automations and credentials), state and cache
# live in one directory that goes when opencode exits: on the main server's database, a rescue
# would run its automations without the providers they need.
let
  script = writeShellApplication {
    name = "opencode-rescue";
    text = ''
      sandbox=$(mktemp -d -t opencode-rescue.XXXXXXXX)
      trap 'rm -rf "$sandbox"' EXIT
      # In the background, as bash runs a signal's trap only after a foreground command ends. A
      # background command reads /dev/null unless its stdin is redirected.
      OPENCODE_CONFIG_DIR=$sandbox/config \
        XDG_DATA_HOME=$sandbox/data \
        XDG_STATE_HOME=$sandbox/state \
        XDG_CACHE_HOME=$sandbox/cache \
        ${lib.getExe opencode} --standalone "$@" <&0 &
      opencode=$!
      trap 'kill -HUP "$opencode" 2>/dev/null || true' HUP
      trap 'kill -TERM "$opencode" 2>/dev/null || true' TERM
      # The terminal sends Ctrl+C to opencode as well, which on a second one skips its cleanup.
      trap : INT
      status=0
      wait "$opencode" || status=$?
      # A trapped signal ends wait before opencode exits.
      while kill -0 "$opencode" 2>/dev/null; do
        status=0
        wait "$opencode" || status=$?
      done
      exit "$status"
    '';
  };
in
runCommand "opencode-rescue"
  {
    nativeBuildInputs = [ installShellFiles ];
    meta.mainProgram = "opencode-rescue";
  }
  ''
    install -Dm755 ${lib.getExe script} $out/bin/opencode-rescue
    installShellCompletion --zsh --name _opencode-rescue ${./opencode-rescue.zsh}
  ''
