{
  config,
  lib,
  options,
  pkgs,
  ...
}:

let
  # Runs in Sunshine before it captures the screen, with the client's size.
  streamConnect = pkgs.writeShellApplication {
    name = "wave-stream-connect";
    runtimeInputs = [ pkgs.wave ];
    text = ''
      case "$SUNSHINE_CLIENT_HEIGHT" in
        720) wave stream on 720p ;;
        *) wave stream on 1080p ;;
      esac
    '';
  };
  # A client may come back in the middle of a game. Starting Heroic again would
  # put its window over the game.
  streamHeroic = pkgs.writeShellApplication {
    name = "wave-stream-heroic";
    runtimeInputs = [
      pkgs.flatpak
      pkgs.procps
      pkgs.wave-hyprland
    ];
    text = ''
      hyprctl dispatch 'hl.dsp.focus({ workspace = "7" })'
      # Out of the way of the gamepad: a cursor over Heroic highlights what it
      # points at. Hyprland clamps this to the bottom right corner.
      hyprctl dispatch 'hl.dsp.cursor.move({ x = 9999, y = 9999 })'
      pgrep -f '^/app/bin/heroic/heroic' > /dev/null \
        || exec flatpak run com.heroicgameslauncher.hgl --fullscreen --console
    '';
  };
in
{
  imports = [
    ../../modules/wave/nixos.nix
    ../../modules/sops.nix
    ../../modules/caddy/opencode.nix
    ../../modules/monitoring/nixos.nix
    ../../modules/monitoring/processes.nix
    ./hardware.nix
    ./user.nix
    ./wifi-watchdog.nix
  ];

  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      extra-substituters = [ "https://wave-os.cachix.org" ];
      extra-trusted-public-keys = [ "wave-os.cachix.org-1:cwQ73uY7ZSe7Rqb8jWzu2/fYWXfe0An7DjsSPXNVgRw=" ];
    };
  };
  nixpkgs.config.allowUnfree = true;

  # The Home Manager services read these through osConfig.
  sops.secrets = {
    "mcp-gateway/api-key" = {
      owner = "kosciak";
      restartUnits = [ "wave-opencode-user-restart.service" ];
    };
    "cliproxyapi/api-key" = {
      owner = "kosciak";
      restartUnits = [ "wave-opencode-user-restart.service" ];
    };
    "cliproxyapi/base-url" = {
      owner = "kosciak";
      restartUnits = [ "wave-opencode-user-restart.service" ];
    };
  };

  # sops-nix restarts system units only, and the opencode server is kosciak's user
  # service reading the gateway secrets at start; this oneshot bridges the two. It runs
  # after kosciak's user manager so the restart reaches it, and a failed restart is
  # logged rather than silently dropped.
  systemd.services.wave-opencode-user-restart = {
    description = "Restart kosciak's opencode user service after a gateway secret change";
    wantedBy = [ "multi-user.target" ];
    after = lib.optional (
      config.users.users.kosciak.uid != null
    ) "user@${toString config.users.users.kosciak.uid}.service";
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.writeShellScript "wave-opencode-user-restart" ''
        ${pkgs.systemd}/bin/systemctl --machine=kosciak@ --user try-restart opencode.service ||
          printf '%s\n' "could not restart kosciak's opencode user service; it keeps the old secret until restarted" >&2
      ''}";
    };
  };

  boot = {
    kernelPackages = pkgs.linuxPackages;
    kernelParams = [ "quiet" ];
    consoleLogLevel = 3;
    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 10;
      };
      efi.canTouchEfiVariables = true;
    };
    plymouth.enable = true;
    kernel.sysctl = {
      "vm.dirty_writeback_centisecs" = 6000;
      "vm.laptop_mode" = 5;
      # Turn silent CPU lockups into panics, which efi-pstore records, and
      # reboot after the dump instead of leaving a frozen machine.
      "kernel.softlockup_panic" = 1;
      "kernel.hardlockup_panic" = 1;
      "kernel.panic" = 10;
    };
  };

  networking = {
    hostName = "jayce";
    # DHCP and DNS from libvirt's default NAT network.
    firewall.interfaces.virbr0 = {
      allowedUDPPorts = [
        53
        67
      ];
      allowedTCPPorts = [ 53 ];
    };
    firewall.interfaces.tailscale0 = {
      allowedTCPPorts = [
        22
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
    networkmanager = {
      enable = true;
      wifi.powersave = false;
      # Moonlight on the home network can wake the sleeping laptop: 8 is NM's
      # flag for the magic packet.
      settings.connection."wifi.wake-on-wlan" = 8;
    };
  };

  time.timeZone = "Europe/Warsaw";
  i18n = {
    defaultLocale = "en_US.UTF-8";
    extraLocaleSettings = {
      LC_ADDRESS = "pl_PL.UTF-8";
      LC_IDENTIFICATION = "pl_PL.UTF-8";
      LC_MEASUREMENT = "pl_PL.UTF-8";
      LC_MONETARY = "pl_PL.UTF-8";
      LC_NAME = "pl_PL.UTF-8";
      LC_NUMERIC = "pl_PL.UTF-8";
      LC_PAPER = "pl_PL.UTF-8";
      LC_TELEPHONE = "pl_PL.UTF-8";
      LC_TIME = "pl_PL.UTF-8";
    };
  };
  console.keyMap = "pl2";

  hardware = {
    bluetooth = {
      enable = true;
      powerOnBoot = true;
    };
    enableRedistributableFirmware = true;
    graphics.enable = true;
  };

  wave.deployer.enable = true;

  services = {
    gnome.at-spi2-core.enable = true;
    gvfs.enable = true;
    openssh = {
      enable = true;
      openFirewall = false;
      settings.KexAlgorithms = [ "+ecdh-sha2-nistp256" ];
      settings.Macs = (options.services.openssh.settings.type.getSubOptions [ ]).Macs.default ++ [
        "hmac-sha2-256"
      ];
    };
    avahi = {
      enable = true;
      nssmdns4 = true;
      openFirewall = true;
    };
    udev.extraRules = ''
      SUBSYSTEM=="hidraw", ATTRS{idVendor}=="32ac", TAG+="uaccess"
    '';
    xserver.xkb.layout = "pl";
    displayManager = {
      defaultSession = "hyprland-uwsm";
      gdm.enable = true;
    };
    flatpak.enable = true;
    geoclue2 = {
      enable = true;
      enableDemoAgent = true;
      enableNmea = false;
      enable3G = false;
      enableCDMA = false;
      enableModemGPS = false;
      enableWifi = true;
      geoProviderUrl = "https://api.beacondb.net/v1/geolocate";
      submitData = true;
      submissionUrl = "https://api.beacondb.net/v2/geosubmit";
      submissionNick = "wave-client";
      appConfig.wave = {
        desktopID = "wave";
        isAllowed = true;
        isSystem = false;
      };
    };
    gnome.gnome-keyring.enable = true;
    logind.settings.Login = {
      HandleLidSwitch = "suspend-then-hibernate";
      HandleLidSwitchDocked = "suspend-then-hibernate";
      HandleLidSwitchExternalPower = "suspend-then-hibernate";
      # Hyprland asks for confirmation through Vicinae instead.
      HandlePowerKey = "ignore";
    };
    # smartd catches up on self-tests that fell due while the laptop slept.
    smartd = {
      enable = true;
      defaults.monitored = "-a -o on -S on -W 0,60,70 -s (S/../.././02|L/../01/./03)";
    };
    btrfs.autoScrub.enable = true;
    power-profiles-daemon.enable = true;
    printing.enable = true;
    upower = {
      enable = true;
      percentageLow = 20;
      percentageCritical = 10;
      percentageAction = 5;
      criticalPowerAction = "Hibernate";
    };
    tailscale = {
      enable = true;
      extraSetFlags = [ "--operator=kosciak" ];
    };
    # Peers connect over the tailnet; the laptop does not accept them from other networks.
    syncthing = {
      enable = true;
      user = "kosciak";
      group = "users";
      dataDir = "/home/kosciak";
      configDir = "/home/kosciak/.config/syncthing";
    };
    pipewire = {
      enable = true;
      audio.enable = true;
      alsa = {
        enable = true;
        support32Bit = true;
      };
      pulse.enable = true;
      # 40% on WirePlumber's cubic scale; higher levels add analog Mic Boost and clip.
      wireplumber.extraConfig.default-source-volume."wireplumber.settings"."device.routes.default-source-volume" =
        0.064;
    };
    sunshine = {
      enable = true;
      capSysAdmin = true;
      openFirewall = true;
      # Managing settings here disables editing them from Sunshine's web UI.
      settings = {
        # Capture the Hyprland output directly instead of probing the portal.
        capture = "wlr";
        encoder = "vaapi";
        output_name = "eDP-1";
        # Leave vaapi_quality unset: with "quality" the 780M corrupts HEVC at
        # 720p in the four slices per frame that Moonlight on the Switch asks
        # for. Garbled text and wrong colours stay until the next keyframe.
        # CBR, the default, keeps the rate steady for the Switch's Wi-Fi; VBR
        # peaks there, and Mesa does not support BLBRC on this GPU.

        # Moonlight on the Switch reports motion sensors, so `auto` emulates a
        # DualSense. KOTOR under Proton mixes up L/R and ZL/ZR on a virtual
        # Switch Pro pad and reads an Xbox 360 one correctly.
        gamepad = "x360";
        # A connecting client turns `wave stream` on. The mode ends by itself
        # once no client is left, so there is nothing to undo here.
        global_prep_cmd = builtins.toJSON [ { do = lib.getExe streamConnect; } ];
        # The control center already shows and switches the stream mode.
        system_tray = false;
      };
      applications.apps = [
        {
          name = "Desktop";
          image-path = "desktop.png";
        }
        {
          name = "Heroic";
          image-path = "desktop.png";
          detached = [ (lib.getExe streamHeroic) ];
        }
      ];
    };
  };

  systemd = {
    sleep.settings.Sleep = {
      HibernateDelaySec = "1h";
      HibernateOnACPower = false;
    };
    # GDM's greeter reaches graphical-session.target too, and its Sunshine would
    # still hold the ports when the one of the logged-in user starts.
    user.services.sunshine.unitConfig.ConditionUser = "kosciak";
    services = {
      # Keep hibernation storage out of root snapshots; prepare this subvolume
      # before activation, rather than silently creating a normal directory.
      mkswap-swap-swapfile.serviceConfig.ExecCondition = "${pkgs.btrfs-progs}/bin/btrfs subvolume show /swap";

      wave-blackout-before-sleep = {
        description = "Trigger Wave OS blackout before sleep";
        wantedBy = [ "sleep.target" ];
        before = [ "sleep.target" ];
        serviceConfig.Type = "oneshot";
        script = ''
          ${pkgs.systemd}/bin/systemctl --user --machine=kosciak@.host start wave-blackout.service || true
          ${pkgs.coreutils}/bin/sleep 0.08
        '';
      };

      wave-power-profile-policy = {
        description = "Select performance on AC, otherwise balanced";
        # The daemon units pull this policy in and restart it after PartOf stops it;
        # keep it out of multi-user.target to avoid an ordering cycle.
        wantedBy = [
          "power-profiles-daemon.service"
          "upower.service"
        ];
        wants = [
          "power-profiles-daemon.service"
          "upower.service"
        ];
        after = [
          "dbus.service"
          "power-profiles-daemon.service"
          "upower.service"
        ];
        partOf = [
          "power-profiles-daemon.service"
          "upower.service"
        ];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${lib.getExe pkgs.wave} power-profile-policy";
          Restart = "on-failure";
          RestartSec = 5;
          User = "root";
          Group = "root";
          NoNewPrivileges = true;
          PrivateTmp = true;
          ProtectHome = true;
          ProtectSystem = "strict";
          RestrictAddressFamilies = [ "AF_UNIX" ];
          CapabilityBoundingSet = "";
        };
      };
    };
  };

  virtualisation = {
    podman.enable = true;
    libvirtd = {
      enable = true;
      # Guests start only on request, also after a host reboot.
      onBoot = "ignore";
      onShutdown = "shutdown";
      qemu = {
        runAsRoot = false;
        swtpm.enable = true;
        vhostUserPackages = [ pkgs.virtiofsd ];
      };
    };
  };

  programs = {
    virt-manager.enable = true;
    obs-studio = {
      enable = true;
      enableVirtualCamera = true;
      plugins = with pkgs.obs-studio-plugins; [
        obs-pipewire-audio-capture
        obs-wayland-hotkeys
      ];
    };
    nix-ld = {
      enable = true;
      # Prebuilt Electron from npm (desktop apps run from source), prebuilt
      # GPU terminals that dlopen Wayland, Vulkan, PulseAudio and PAM, and the
      # browser (CEF) and Office preview engines the opencode desktop downloads.
      libraries =
        pkgs.opencode-av-desktop.passthru.nixLdLibraries
        ++ (with pkgs; [
          alsa-lib
          at-spi2-atk
          at-spi2-core
          atk
          cairo
          cups
          dbus
          expat
          glib
          gtk3
          libdrm
          libgbm
          libglvnd
          libpulseaudio
          libsecret
          libx11
          libxcb
          libxcomposite
          libxdamage
          libxext
          libxfixes
          libxkbcommon
          libxrandr
          linux-pam
          nspr
          nss
          pango
          vulkan-loader
          wayland
        ]);
    };
    fuse.enable = true;
    # Lets scheme handlers registered by AppImages (e.g. scape://) exec them directly.
    appimage = {
      enable = true;
      binfmt = true;
    };
    gnupg.agent = {
      enable = true;
    };
    hyprland = {
      enable = true;
      withUWSM = true;
      xwayland.enable = true;
      package = pkgs.wave-hyprland;
    };
    zsh = {
      enable = true;
      enableGlobalCompInit = false;
    };
  };

  security = {
    polkit.enable = true;
    rtkit.enable = true;
    # Read-only disk health for the scheduled review agent, with exact arguments.
    sudo.extraRules = [
      {
        users = [ "kosciak" ];
        commands =
          map
            (command: {
              inherit command;
              options = [ "NOPASSWD" ];
            })
            [
              "${pkgs.smartmontools}/bin/smartctl -x /dev/nvme0n1"
              "${pkgs.btrfs-progs}/bin/btrfs device stats /"
              "${pkgs.btrfs-progs}/bin/btrfs scrub status /"
            ];
      }
    ];
  };

  xdg.portal = {
    enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    config.common = {
      default = [
        "hyprland"
        "gtk"
      ];
      "org.freedesktop.impl.portal.ScreenCast" = [ "hyprland" ];
      "org.freedesktop.impl.portal.Screenshot" = [ "hyprland" ];
      "org.freedesktop.impl.portal.GlobalShortcuts" = [ "hyprland" ];
      "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ];
      "org.freedesktop.impl.portal.Access" = [ "gtk" ];
      "org.freedesktop.impl.portal.Notification" = [ "gtk" ];
      "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
    };
  };

  zramSwap = {
    enable = true;
    memoryPercent = 25;
  };

  environment = {
    sessionVariables.NIXOS_OZONE_WL = "1";
    # The module exposes only Wi-Fi settings; GeoClue's GeoIP JSON backend also accepts IPWhois.
    etc."geoclue/geoclue.conf".text = lib.mkAfter ''
      [ip]
      enable=true
      method=reallyfreegeoip
      url=https://ipwho.is/?fields=latitude,longitude
    '';
    # virsh defaults to the per-user session; VMs live in the system instance.
    variables.LIBVIRT_DEFAULT_URI = "qemu:///system";
    systemPackages = with pkgs; [
      bubblewrap
      e2fsprogs
      gnupg
      pinentry-gnome3
      podman-compose
      qmk_hid
      virt-viewer
      vncdotool
    ];
  };

  # Install the standard proportional Overpass family system-wide; the
  # Nerd Font variant in Home Manager provides the terminal-focused fonts.
  fonts.packages = [ pkgs.overpass ];

  system.stateVersion = "26.05";
}
