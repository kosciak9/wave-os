{
  lib,
  symlinkJoin,
  makeWrapper,
  agent-browser,
  chromium,
}:
symlinkJoin {
  name = "agent-browser-${agent-browser.version}";
  paths = [ agent-browser ];
  nativeBuildInputs = [ makeWrapper ];

  # agent-browser looks for a Chrome by itself only in npm caches and system paths and cannot
  # install one on Nix, so it starts the one we have; a project can point
  # AGENT_BROWSER_EXECUTABLE_PATH elsewhere. In an AV sandbox that is the image's headless shell,
  # which the infrastructure repository keeps patched. Elsewhere it is nixpkgs' chromium, not
  # playwright-driver's, which lags behind security releases.
  postBuild = ''
    wrapProgram $out/bin/agent-browser --run ${lib.escapeShellArg ''
      if [ -z "''${AGENT_BROWSER_EXECUTABLE_PATH:-}" ]; then
        AGENT_BROWSER_EXECUTABLE_PATH=/opt/opencode/chromium/chrome-headless-shell-linux64/chrome-headless-shell
        [ -x "$AGENT_BROWSER_EXECUTABLE_PATH" ] || AGENT_BROWSER_EXECUTABLE_PATH=${lib.getExe chromium}
        export AGENT_BROWSER_EXECUTABLE_PATH
      fi
    ''}
  '';

  inherit (agent-browser) meta;
}
