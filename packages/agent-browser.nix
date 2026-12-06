{
  lib,
  symlinkJoin,
  makeWrapper,
  agent-browser,
  playwright-driver,
}:
symlinkJoin {
  name = "agent-browser-${agent-browser.version}";
  paths = [ agent-browser ];
  nativeBuildInputs = [ makeWrapper ];

  # agent-browser looks for a Chrome by itself only in npm caches and system paths and cannot
  # install one on Nix, so it starts the Chromium we already have; --set-default lets a project
  # point AGENT_BROWSER_EXECUTABLE_PATH elsewhere. Not the smaller headless shell: that one
  # stalls on HTML pages in a bare container.
  postBuild = ''
    wrapProgram $out/bin/agent-browser \
      --set-default AGENT_BROWSER_EXECUTABLE_PATH \
      ${lib.escapeShellArg "${playwright-driver.components.chromium}/chrome-linux64/chrome"}
  '';

  inherit (agent-browser) meta;
}
