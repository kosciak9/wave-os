{ config, ... }:

# Solves Cloudflare challenges for Prowlarr on the Home Assistant host, through FlareSolverr's API.
# It is third-party code driving a browser, so its rootless container gets its own user.
let
  name = "cloudflare-solver";
  user = config.users.users.${name};
  port = 8191;
in
{
  users = {
    groups.${name} = { };
    users.${name} = {
      isSystemUser = true;
      uid = 991;
      group = name;
      home = "/var/lib/${name}";
      createHome = true;
      linger = true;
      autoSubUidGidRange = true;
    };
  };

  virtualisation.oci-containers.containers.${name} = {
    # goandbypasscloudflare 3.0.9
    image = "ghcr.io/athuld/goandbypasscloudflare@sha256:6a4c7b93f47908c9fbf6ebf6bb173d21b59ecef0dedc39161df0f2d54554d070";
    podman.user = name;
    # The API has no authentication. Tailscale accepts tailnet traffic before the NixOS firewall sees
    # it, so listen on the LAN interface only.
    networks = [ "pasta:-t,%enp4s0/${toString port}:8191" ];
    environment.CF_BROWSERS = "1";
    # Dropping all capabilities breaks Camoufox's sandbox.
    extraOptions = [
      "--security-opt=no-new-privileges"
      "--memory=2g"
      "--shm-size=1g"
    ];
  };

  # Rootless Podman needs the user's runtime directory and systemd instance.
  systemd.services."podman-${name}" = {
    wants = [ "user@${toString user.uid}.service" ];
    after = [ "user@${toString user.uid}.service" ];
  };

  networking.firewall.interfaces.enp4s0.allowedTCPPorts = [ port ];
}
