{
  fetchurl,
  lib,
  makeWrapper,
  nodejs,
  stdenvNoCC,
}:

stdenvNoCC.mkDerivation {
  pname = "anytype-mcp";
  version = "2.0.3";

  src = fetchurl {
    url = "https://registry.npmjs.org/@anyproto/anytype-mcp/-/anytype-mcp-2.0.3.tgz";
    hash = "sha256-Ee5EZ3i/0D33sK/aGWsP75In5vvhaFndt37mlOtbPtg=";
  };

  sourceRoot = "package";
  dontBuild = true;
  dontConfigure = true;

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall
    cli="$out/libexec/anytype-mcp/bin/cli.mjs"
    install -Dm755 bin/cli.mjs "$cli"
    install -Dm644 LICENSE.md "$out/share/licenses/anytype-mcp/LICENSE.md"
    mkdir -p "$out/bin"
    makeWrapper "${nodejs}/bin/node" "$out/bin/anytype-mcp" \
      --add-flags "$cli"
    runHook postInstall
  '';

  passthru.gitHead = "6317c4cd8cf6bb7d76e1bc2a2a98fba59506fb20";

  meta = {
    description = "Anytype Model Context Protocol server";
    homepage = "https://github.com/anyproto/anytype-mcp";
    license = lib.licenses.mit;
    mainProgram = "anytype-mcp";
    platforms = lib.platforms.unix;
  };
}
