{
  lib,
  tailscale,
  fetchFromGitHub,
}:
# 1.106 adds a hybrid WireGuard + ML-KEM-768 handshake, which only engages when both peers run
# >= 1.106. Remove this override and use the nixpkgs package once it ships tailscale >= 1.106.4.
lib.throwIfNot (lib.versionOlder tailscale.version "1.106.4")
  "nixpkgs ships tailscale ${tailscale.version}: remove packages/tailscale.nix and its use in modules/wave/nixos.nix"
  (
    tailscale.overrideAttrs (_: {
      version = "1.106.4";

      src = fetchFromGitHub {
        owner = "tailscale";
        repo = "tailscale";
        tag = "v1.106.4";
        hash = "sha256-Mgi9NeM+U/Abkz1HCHg0vTrEOS4FJpASmJBGIvIVnPE=";
      };

      # The two 1.104 fixes nixpkgs carries are already upstream in 1.106.4.
      patches = [ ];

      vendorHash = "sha256-NCb6McDN52eo4QAeLyMTg7U7pNPeX91yy85LGv9sNJA=";
    })
  )
