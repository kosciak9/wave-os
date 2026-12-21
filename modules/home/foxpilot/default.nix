{ lib, pkgs, ... }:
let
  foxpilot = pkgs.callPackage ../../../packages/foxpilot.nix { };
in
{
  # Agents' new tabs open in the Alergeek container, where the owner is signed in
  # (userContextId 6 in the wave profile's containers.json).
  programs.agents.mcpServers.foxpilot = [
    "${pkgs.coreutils}/bin/env"
    "FOXPILOT_COOKIE_STORE_ID=firefox-container-6"
    (lib.getExe foxpilot)
  ];

  # The add-on is the patched build from the package, so it is unsigned and AMO must not
  # replace it. It pairs with the server over loopback.
  programs.zen-browser = {
    settings."xpinstall.signatures.required" = false;
    policies.ExtensionSettings."foxpilot@balakumar.dev" = {
      installation_mode = "normal_installed";
      install_url = "file://${foxpilot}/share/foxpilot/foxpilot.xpi";
      updates_disabled = true;
    };
  };
}
