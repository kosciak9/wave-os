{
  lib,
  buildNpmPackage,
  src,
}:

# Muse Code for opencode, from AV's fork of jondlorenzo/opencode-plugin-muse. The fork follows up
# messages sent while a Muse turn ends, which upstream loses or answers in a turn nobody follows.
# `nix flake update opencode-plugin-muse` takes a newer commit.
buildNpmPackage {
  pname = "opencode-plugin-muse";
  inherit (lib.importJSON "${src}/package.json") version;
  inherit src;
  npmDepsHash = "sha256-1/g3BYdG83YhVVW9qzEQ3Y1XW3i3ZMi97lERNTVyfB4=";
}
