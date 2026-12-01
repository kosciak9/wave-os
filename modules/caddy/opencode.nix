# The Home Manager opencode server (unit `opencode`, `programs.agents.opencode.server.enable`) for
# the desktop and mobile apps, at <host>.wave.exposed:14096 and opencode.<host>.wave.exposed.
# The server asks for its own password; Caddy adds TLS and keeps it to the tailnet.
{ config, ... }:

let
  name = "${config.networking.hostName}.wave.exposed";
in
{
  imports = [ ./nixos.nix ];

  services.caddy.extraConfig = ''
    https://${name}:14096, https://opencode.${name} {
      tls {
        dns cloudflare {env.CLOUDFLARE_API_TOKEN}
        resolvers 1.1.1.1
      }
      @outside not remote_ip 127.0.0.1 ::1 100.64.0.0/10 fd7a:115c:a1e0::/48
      respond @outside 403
      # Cookies ignore ports: a session cookie set here would reach this name's other sites.
      # The apps send the password with every request instead.
      @shared host ${name}
      header @shared -Set-Cookie
      # The default port of the server's channel.
      reverse_proxy 127.0.0.1:49374
    }
  '';

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 14096 ];
}
