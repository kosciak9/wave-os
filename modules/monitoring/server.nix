{
  config,
  lib,
  pkgs,
  ...
}:

let
  # Hosts whose node_exporter is scraped over Tailscale MagicDNS.
  nodeHosts = [
    "ahri"
    "jayce"
    "zilean"
  ];
  # Linux agent hosts (opencode) with process-exporter.
  processHosts = [
    "jayce"
    "zilean"
  ];
  # OpenWrt devices from modre-kalhotky, resolved by the router's dnsmasq on the home LAN.
  openwrtHosts = [
    "jezek"
    "krtek"
    "myska"
    "zajic"
  ];
  staticTargets =
    domain: port:
    map (host: {
      targets = [ "${host}${domain}:${port}" ];
      labels = { inherit host; };
    });
in
{
  services = {
    victoriametrics = {
      enable = true;
      listenAddress = ":8428";
      retentionPeriod = "12M";
      prometheusConfig = {
        global.scrape_interval = "30s";
        scrape_configs = [
          {
            job_name = "node";
            static_configs = staticTargets "" "9100" nodeHosts;
          }
          {
            job_name = "process";
            static_configs = staticTargets "" "9256" processHosts;
          }
          {
            job_name = "openwrt";
            static_configs = staticTargets ".lan" "9100" openwrtHosts;
          }
          {
            # The ucode exporter repeats the Lua exporter's node_* metrics; keep only its own.
            job_name = "openwrt-dnsmasq";
            static_configs = staticTargets ".lan" "9101" [ "krtek" ];
            metric_relabel_configs = [
              {
                source_labels = [ "__name__" ];
                regex = "dnsmasq_.+|dhcp_host_info";
                action = "keep";
              }
            ];
          }
        ];
      };
      extraOptions = [
        "-vmui.customDashboardsPath=${./dashboards}"
        # Serves the vmalert UI at /vmalert/.
        "-vmalert.proxyURL=http://127.0.0.1:8880"
      ];
    };
    vmalert.instances."" = {
      enable = true;
      settings = {
        "datasource.url" = "http://127.0.0.1:8428";
        "httpListenAddr" = "127.0.0.1:8880";
        # Alerts are only viewed in VictoriaMetrics for now; nothing is notified.
        "notifier.blackhole" = true;
        # Stores the ALERTS series, so an alert that fired unseen stays queryable.
        "remoteWrite.url" = "http://127.0.0.1:8428";
      };
      rules.groups = [
        {
          name = "openwrt";
          rules = [
            {
              # Only zajic's 88E6141 switch exports per-port counters. Healthy, its CPU port
              # stays below 3 PAUSE/s over 6 h; before the switch ran out of buffers on
              # 2026-11-07 the rate grew for days and crossed 5/s three days earlier.
              alert = "SwitchPauseFramesRising";
              expr = ''rate(node_ethtool_p05_out_pause{job="openwrt"}[6h]) > 5'';
              for = "1h";
              annotations.summary = "{{ $labels.host }}: switch sends {{ $value | printf \"%.1f\" }} PAUSE frames/s to the CPU; reboot it before large frames stop passing";
            }
          ];
        }
      ];
    };
    victorialogs = {
      enable = true;
      listenAddress = ":9428";
      extraOptions = [
        "-retentionPeriod=90d"
        # OpenWrt's logd forwards syslog over UDP; 514 would need a privileged port.
        "-syslog.listenAddr.udp=:5140"
        # RFC 3164 timestamps carry no zone or year, and the devices log in UTC.
        "-syslog.useLocalTimestamp.udp"
      ];
    };
  };

  # A switch that restarts both starts the uploader before VictoriaLogs listens; its failed first
  # upload fails the switch, and deploy-rs rolls the host back. It waits for VictoriaLogs instead;
  # the wait (at most 82 s) stays within the uploader's own start timeout.
  systemd.services.systemd-journal-upload = lib.mkIf config.services.journald.upload.enable {
    after = [ "victorialogs.service" ];
    serviceConfig.TimeoutStartSec = "90s";
    serviceConfig.ExecStartPre =
      let
        inherit (config.services.victorialogs) listenAddress;
        address = lib.optionalString (lib.hasPrefix ":" listenAddress) "127.0.0.1" + listenAddress;
      in
      "${lib.getExe pkgs.curl} --silent --show-error --fail --output /dev/null --max-time 2 --retry 80 --retry-delay 1 --retry-max-time 80 --retry-connrefused http://${address}/health";
  };

  networking.firewall.interfaces = {
    tailscale0.allowedTCPPorts = [
      8428
      9428
    ];
    enp4s0.allowedUDPPorts = [ 5140 ];
  };
}
