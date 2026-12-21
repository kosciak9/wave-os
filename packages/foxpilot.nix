{
  applyPatches,
  buildNpmPackage,
  fetchFromGitHub,
  fetchpatch,
  jq,
  lib,
  makeWrapper,
  nodejs,
  zip,
}:

let
  version = "1.0.39";
  # Zen installs a policy's file:// add-on only when its version is higher than the installed
  # one, so raise the last part whenever the patches change. Going back a generation keeps the
  # newer add-on.
  extensionVersion = "${version}.1";
in
buildNpmPackage (finalAttrs: {
  pname = "foxpilot";
  inherit version;

  src = applyPatches {
    name = "foxpilot-${version}-source";
    src = fetchFromGitHub {
      owner = "balakumardev";
      repo = "foxpilot";
      tag = "v${version}";
      hash = "sha256-2a61b9k4abU6LXS88ox062p7TTEhj+cq5KrBtvG4vUQ=";
    };
    patches = [
      # open-browser-tab opens a tab in a given Firefox container (cookie store).
      (fetchpatch {
        url = "https://github.com/balakumardev/foxpilot/pull/7/commits/5b55cc2ad6be742741888b2e5b01ed8a332ab77c.patch";
        hash = "sha256-YOlPV9MTlBTHJ1jX4ZQKUibyWn6ID5R2+hY1dVTZxcE=";
      })
      # A call that names no container gets FOXPILOT_COOKIE_STORE_ID.
      ./foxpilot-default-container-env.patch
    ];
  };
  sourceRoot = "${finalAttrs.src.name}/mcp-server";
  npmDepsHash = "sha256-dgz7xiAAV4zPzcczSpJ5mzJ34YRDJUcXDBtHlxoIOdQ=";

  nativeBuildInputs = [
    jq
    makeWrapper
    zip
  ];

  # The Firefox extension needs nothing from npm but the shared sources in common/, so the
  # server's esbuild bundles it the way firefox-extension/package.json does.
  # Unpacking leaves only sourceRoot writable.
  postUnpack = ''
    chmod -R u+w "$sourceRoot/../firefox-extension"
  '';

  postBuild = ''
    pushd ../firefox-extension
    mkdir -p node_modules/@foxpilot
    ln -s ../../../common node_modules/@foxpilot/common
    for entry in background options popup; do
      ../mcp-server/node_modules/.bin/esbuild "$entry.ts" --bundle --outfile="dist/$entry.js"
    done
    jq --arg version ${extensionVersion} '.version = $version' manifest.json > manifest.json.new
    mv manifest.json.new manifest.json
    zip -r -X foxpilot.xpi manifest.json options.html popup.html dist assets
    popd
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/libexec/foxpilot-mcp" "$out/share/foxpilot"
    cp -R dist package.json "$out/libexec/foxpilot-mcp/"
    cp ../firefox-extension/foxpilot.xpi "$out/share/foxpilot/"
    makeWrapper ${lib.getExe nodejs} "$out/bin/foxpilot-mcp" \
      --add-flags "$out/libexec/foxpilot-mcp/dist/server.js"
    runHook postInstall
  '';

  meta = {
    description = "MCP server driving Firefox through the FoxPilot extension, and the extension";
    homepage = "https://github.com/balakumardev/foxpilot";
    license = lib.licenses.mit;
    mainProgram = "foxpilot-mcp";
    platforms = lib.platforms.unix;
  };
})
