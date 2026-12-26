{
  config,
  lib,
  pkgs,
  ...
}:

let
  server = "http://zilean:9428";
in
{
  services = {
    prometheus.exporters.node.enable = true;
    journald.upload = {
      enable = true;
      settings.Upload.URL = "${server}/insert/journald";
    };
  };

  systemd.services.systemd-journal-upload.serviceConfig = {
    # A switch that restarts the uploader together with the network or VictoriaLogs starts it before
    # it can reach the server. A failed first upload would leave it in auto-restart, which fails the
    # switch, so it waits instead. The wait runs in the main process, so an unreachable server does
    # not hold up the switch either, and it feeds the unit's watchdog.
    ExecStart = [
      ""
      (pkgs.writeShellScript "journal-upload" ''
        until ${lib.getExe pkgs.curl} --silent --fail --output /dev/null --max-time 5 ${server}/health; do
          ${config.systemd.package}/bin/systemd-notify WATCHDOG=1
          ${pkgs.coreutils}/bin/sleep 2
        done
        exec ${config.systemd.package}/lib/systemd/systemd-journal-upload --save-state
      '')
    ];
    NotifyAccess = "all";
    # A network drop mid-upload leaves the uploader blocked in curl until the
    # unit's watchdog fires; the default SIGABRT then leaves a core dump each
    # time. It cannot exit cleanly there (SIGTERM is ignored while blocked), and
    # NetworkTimeoutSec would cap whole requests, so a long catch-up would
    # retry forever without saving its cursor.
    WatchdogSignal = "SIGKILL";
  };

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 9100 ];
}
