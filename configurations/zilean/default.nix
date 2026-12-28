{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ./hardware.nix
    ./alfred.nix
    ./av-backup.nix
    ./cloudflare-solver.nix
    ../../modules/wave/nixos.nix
    ../../modules/sops.nix
    ../../modules/caddy/opencode.nix
    ../../modules/monitoring/nixos.nix
    ../../modules/monitoring/processes.nix
    ../../modules/monitoring/server.nix
  ];

  boot = {
    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 10;
        # Headless: a generation that does not boot to remote access falls back to the previous one.
        bootCounting = {
          enable = true;
          tries = 2;
        };
      };
      efi.canTouchEfiVariables = true;
      timeout = 3;
    };
    # Without a console, emergency mode would hang the boot; reboot so boot counting can fall back.
    initrd.systemd.services.emergency = {
      overrideStrategy = "asDropin";
      serviceConfig.ExecStart = [
        ""
        "${config.boot.initrd.systemd.package}/bin/systemctl --no-block reboot"
      ];
    };
  };

  networking = {
    hostName = "zilean";
    useDHCP = false;
    useNetworkd = true;
    firewall.interfaces = {
      enp4s0 = {
        allowedTCPPorts = [ 22 ];
        allowedUDPPortRanges = [
          {
            from = 60000;
            to = 61000;
          }
        ];
      };
      tailscale0 = {
        allowedTCPPorts = [
          22
          8443
          18080
          22000
        ];
        allowedUDPPorts = [ 22000 ];
        allowedUDPPortRanges = [
          {
            from = 60000;
            to = 61000;
          }
        ];
      };
    };
  };
  systemd = {
    network.networks."10-ethernet" = {
      matchConfig.Name = "enp4s0";
      networkConfig.DHCP = "yes";
      linkConfig.RequiredForOnline = "routable";
    };
    # A boot counts as good only once the host is reachable again.
    targets.boot-complete = {
      requires = [
        "sshd.service"
        "tailscaled.service"
      ];
      after = [
        "sshd.service"
        "tailscaled.service"
      ];
    };
    services.emergency = {
      overrideStrategy = "asDropin";
      serviceConfig.ExecStart = [
        ""
        "${config.systemd.package}/bin/systemctl --no-block reboot"
      ];
    };
    tmpfiles.rules = [
      "f /var/lib/wave-os/ssh/kosciak 0644 root root - -"
      # The headless host cannot reach its BIOS, which overclocks the CPU to 4.3 GHz all-core;
      # uncorrected L1 machine checks reset it, so cap it at the 3.5 GHz base clock.
      "w /sys/devices/system/cpu/intel_pstate/no_turbo - - - - 1"
    ];
    # Builds, agents and containers may exhaust memory; they get throttled or killed, not the host.
    services = {
      nix-daemon.serviceConfig = {
        MemoryHigh = "9G";
        MemoryMax = "11G";
      };
      # Worktrees on the scratch disk hold GC roots (devenv shells); while it is unmounted the
      # collector would drop them as stale links.
      nix-gc.unitConfig.RequiresMountsFor = [
        "/home/kosciak/Developer"
        "/srv/scratch"
      ];
      sshd.serviceConfig = {
        MemoryMin = "64M";
        ManagedOOMPreference = "omit";
      };
      tailscaled.serviceConfig = {
        MemoryMin = "64M";
        ManagedOOMPreference = "omit";
      };
      # Bless only a boot that still awaits it. A switch restarts sshd and tailscaled and, through
      # boot-complete.target, systemd-bless-boot; once the installer has replaced the booted
      # entry, marking it good again fails the switch and deploy-rs rolls it back.
      systemd-bless-boot.serviceConfig.ExecCondition =
        let
          bless = "${config.systemd.package}/lib/systemd/systemd-bless-boot";
        in
        pkgs.writeShellScript "bless-boot-pending" ''
          case "$(${bless} status)" in
            indeterminate | dirty) ;;
            *) exit 1 ;;
          esac
        '';
      # Quieter Smart Fan IV curves on the CPU (PECI) temperature; the chip keeps applying them
      # if the OS hangs. Lowest points stay above the measured stall PWM: 35 for fans 1-2, 70 for fan 4.
      fan-curves = {
        description = "Quiet motherboard fan curves";
        wantedBy = [ "multi-user.target" ];
        after = [ "systemd-modules-load.service" ];
        serviceConfig.Type = "oneshot";
        script = ''
          hwmon=$(echo /sys/devices/platform/nct6775.*/hwmon/hwmon*)
          curve() {
            fan=$1 start=$2
            shift 2
            point=1
            for spec in "$@"; do
              echo $((''${spec%/*} * 1000)) >"$hwmon/pwm''${fan}_auto_point''${point}_temp"
              echo "''${spec#*/}" >"$hwmon/pwm''${fan}_auto_point''${point}_pwm"
              point=$((point + 1))
            done
            echo "$start" >"$hwmon/pwm''${fan}_start"
            echo 7 >"$hwmon/pwm''${fan}_temp_sel"
            echo 5 >"$hwmon/pwm''${fan}_enable"
          }
          curve 1 80 50/45 60/70 70/127 80/191 90/255
          curve 2 80 50/45 60/70 70/127 80/191 90/255
          curve 4 130 50/95 60/115 70/150 80/200 90/255
        '';
      };
      # Their databases are nofail mounts on the storage disk (hardware.nix): without it they
      # must not start a fresh, empty database on the root SSD.
      victoriametrics.unitConfig.RequiresMountsFor = "/var/lib/private/victoriametrics";
      victorialogs.unitConfig.RequiresMountsFor = "/var/lib/private/victorialogs";
    };
    slices = {
      "-".sliceConfig = {
        ManagedOOMSwap = "kill";
        ManagedOOMMemoryPressureLimit = "60%";
      };
      system.sliceConfig.ManagedOOMMemoryPressureLimit = "60%";
      user.sliceConfig.ManagedOOMMemoryPressureLimit = "60%";
    };
  };
  systemd.oomd = {
    enableRootSlice = true;
    enableSystemSlice = true;
    enableUserSlices = true;
    settings.OOM.DefaultMemoryPressureDurationSec = "30s";
  };

  time.timeZone = "Europe/Warsaw";
  i18n.defaultLocale = "en_US.UTF-8";
  console.keyMap = "pl2";

  users.users = {
    kosciak = {
      isNormalUser = true;
      uid = 1000;
      linger = true;
      shell = pkgs.zsh;
      extraGroups = [ "wheel" ];
      hashedPassword = "!";
    };
    root.hashedPassword = "!";
  };
  security.sudo.wheelNeedsPassword = false;

  # The Home Manager services read these through osConfig; Alfred's are in ./alfred.nix.
  sops.secrets =
    lib.genAttrs
      [
        "mcp-gateway/api-key"
        "cliproxyapi/api-key"
        "cliproxyapi/base-url"
      ]
      (_: {
        owner = "kosciak";
        restartUnits = [ "wave-opencode-user-restart.service" ];
      });

  # sops-nix restarts system units only, and the opencode server is kosciak's user
  # service reading the gateway secrets at start; this oneshot bridges the two. It runs
  # after kosciak's user manager so the restart reaches it, and a failed restart is
  # logged rather than silently dropped.
  systemd.services.wave-opencode-user-restart = {
    description = "Restart kosciak's opencode user service after a gateway secret change";
    wantedBy = [ "multi-user.target" ];
    after = [ "user@${toString config.users.users.kosciak.uid}.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.writeShellScript "wave-opencode-user-restart" ''
        ${pkgs.systemd}/bin/systemctl --machine=kosciak@ --user try-restart opencode.service ||
          printf '%s\n' "could not restart kosciak's opencode user service; it keeps the old secret until restarted" >&2
      ''}";
    };
  };

  virtualisation.podman.enable = true;

  wave.deployTarget.enable = true;

  services = {
    # The tailnet endpoint of the Home Manager whisper services. Only inference is published,
    # not the server's model-loading or browser endpoints.
    caddy.extraConfig = ''
      https://zilean.wave.exposed:8443 {
        tls {
          dns cloudflare {env.CLOUDFLARE_API_TOKEN}
          resolvers 1.1.1.1
        }
        route {
          @outside not remote_ip 127.0.0.1 ::1 100.64.0.0/10 fd7a:115c:a1e0::/48
          respond @outside 403
          handle /v1/audio/transcriptions {
            reverse_proxy 127.0.0.1:18080
          }
          respond 404
        }
      }
    '';
    resolved.enable = true;
    openssh = {
      enable = true;
      openFirewall = false;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
      };
    };
    avahi = {
      enable = true;
      openFirewall = true;
      settings.publish = {
        disable-publishing = false;
        publish-addresses = true;
      };
    };
    tailscale = {
      enable = true;
      extraSetFlags = [ "--operator=kosciak" ];
    };
    # Devices and folders are configured at runtime through `syncthing cli`; peers connect over the tailnet.
    syncthing = {
      enable = true;
      user = "kosciak";
      group = "users";
      dataDir = "/home/kosciak";
      configDir = "/home/kosciak/.config/syncthing";
      overrideDevices = false;
      overrideFolders = false;
    };
    fstrim.enable = true;
    # Daily short and monthly long self-tests; the 4 TB disk needs about 8 hours for the long one,
    # so it starts at 01:00 to finish before the working day.
    smartd = {
      enable = true;
      defaults.monitored = "-a -o on -S on -W 0,50,55 -s (S/../.././02|L/../01/./01)";
    };
    btrfs.autoScrub.enable = true;
  };
  hardware = {
    enableRedistributableFirmware = true;
    graphics.enable = true;
  };
  zramSwap = {
    enable = true;
    memoryPercent = 25;
  };
  # Second tier behind zram: a 16 GiB partition on the NVMe, whose remainder is the bcache cache,
  # so swapping neither waits on nor wears out the SATA root SSD.
  swapDevices = [
    {
      device = "/dev/disk/by-label/ZILEAN_SWAP";
      options = [ "nofail" ];
    }
  ];

  programs = {
    git.enable = true;
    tmux.enable = true;
    zsh = {
      enable = true;
      enableGlobalCompInit = false;
    };
    gnupg.agent = {
      enable = true;
      pinentryPackage = pkgs.pinentry-curses;
    };
    # The SSH key has a passphrase and zilean has no login keyring, so after each boot an agent
    # unlocks it with ssh-unlock (home.nix), or the user with ssh-add, until the next reboot.
    ssh = {
      startAgent = true;
      extraConfig = "AddKeysToAgent yes";
    };
  };
  environment.systemPackages = with pkgs; [
    bubblewrap
    curl
    e2fsprogs
    gnupg
    podman-compose
    vncdotool
    (runCommand "bcache-zsh-completions" { nativeBuildInputs = [ installShellFiles ]; } ''
      installShellCompletion --cmd bcache --zsh ${../../packages/bcache-completions.zsh}
    '')
  ];

  nix = {
    # Weekly collections free ~40 GiB, more than the 120 GB root SSD has to spare in between.
    # Collect daily, and let Nix also collect during builds once free space drops below min-free.
    gc.dates = lib.mkForce "daily";
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      max-jobs = 2;
      min-free = 10 * 1024 * 1024 * 1024;
      max-free = 30 * 1024 * 1024 * 1024;
      extra-substituters = [ "https://wave-os.cachix.org" ];
      extra-trusted-public-keys = [ "wave-os.cachix.org-1:cwQ73uY7ZSe7Rqb8jWzu2/fYWXfe0An7DjsSPXNVgRw=" ];
    };
  };
  system.stateVersion = "26.11";
}
