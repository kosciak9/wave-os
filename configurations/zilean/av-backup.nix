{ config, pkgs, ... }:

# A copy of the company's encrypted backups. Their private keys are on none of the machines that
# keep a copy, this one included. av-backup-pull is the company infrastructure repository's own
# script; change it there first. The rclone.conf secret names the bucket and holds a read-only key.
let
  directory = "/srv/scratch/av-backup";
  days = 60;

  copy = pkgs.writeShellApplication {
    name = "av-backup-copy";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
      pkgs.gawk
      pkgs.gnugrep
      pkgs.gnused
      pkgs.rclone
    ];
    # Every host that has something in the bucket.
    text = ''
      config=$CREDENTIALS_DIRECTORY/rclone.conf
      sources=$(rclone --config "$config" lsf --recursive --max-depth 2 --dirs-only --dir-slash=false backup: |
        sed -n 's,^[^/]*/,,p' | sort -u)
      if [[ -z $sources ]]; then
        echo "the bucket is empty" >&2
        exit 1
      fi
      mapfile -t names <<<"$sources"
      exec ${pkgs.runtimeShell} ${./av-backup-pull} "$config" ${directory} ${toString days} "''${names[@]}"
    '';
  };
in
{
  sops.secrets."av-backup/rclone.conf" = { };

  systemd = {
    services.av-backup-pull = {
      description = "Copy the company's encrypted backups";
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      unitConfig.RequiresMountsFor = "/srv/scratch";
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${copy}/bin/av-backup-copy";
        LoadCredential = "rclone.conf:${config.sops.secrets."av-backup/rclone.conf".path}";
        Nice = 10;
        IOSchedulingClass = "idle";
        ProtectSystem = "strict";
        ReadWritePaths = directory;
        ProtectHome = true;
        PrivateDevices = true;
        PrivateTmp = true;
        NoNewPrivileges = true;
      };
    };
    timers.av-backup-pull = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "*-*-* 05:30:00 UTC";
        Persistent = true;
      };
    };
    tmpfiles.settings.av-backup.${directory}.d = {
      mode = "0700";
      user = "root";
      group = "root";
    };
  };
}
