{
  config,
  lib,
  pkgs,
  inputs,
  kanagawa-kvantum,
  ...
}:

let
  wallpaper = "/home/kosciak/.config/secrets/wallpapers/samurai-kanagawa.png";
  sessionTarget = "wayland-session@hyprland.desktop.target";
  zenBrowser = inputs.zen-browser.packages.${pkgs.stdenv.hostPlatform.system}.default;
  quickshellWithMultimedia = pkgs.quickshell.overrideAttrs (old: {
    buildInputs = (old.buildInputs or [ ]) ++ [ pkgs.kdePackages.qtmultimedia ];
    patches = (old.patches or [ ]) ++ [
      ./desktop/quickshell-hyprland-addresses.patch
      ./desktop/quickshell-hyprland-resync.patch
      ./desktop/quickshell-networkmanager-late-start.patch
    ];
  });
  notificationSoundPath = "${pkgs.sound-theme-freedesktop}/share/sounds/freedesktop/stereo/message-new-instant.oga";
  waytator = pkgs.callPackage ../../packages/waytator.nix { };
  wlClipPersist = pkgs.callPackage ../../packages/wl-clip-persist.nix { };
  libreoffice = pkgs.callPackage ../../packages/libreoffice.nix { };
  strata = pkgs.callPackage ../../packages/strata.nix { };
  waveDisplay = "${lib.getExe pkgs.wave} display";
  hyprctl = lib.getExe' pkgs.wave-hyprland "hyprctl";
  # The Moonlight client gets the picture captured 1:1, so the screen takes
  # the instance's mode (wave-stream@1920x1080 or @1280x720).
  streamMode = ''hl.monitor({ output = "eDP-1", mode = "%i@165", position = "auto", scale = 1 })'';
  # Returns, which ends the mode, a minute after the last client left. Sunshine
  # has its video port open only while a client streams.
  streamHold = pkgs.writeShellApplication {
    name = "wave-stream-hold";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.iproute2
      pkgs.systemd
    ];
    text = ''
      idle=0
      while ((idle < 60)); do
        sleep 5
        if [[ -n "$(ss -Huln 'sport = :47998')" ]]; then
          idle=0
        else
          idle=$((idle + 5))
        fi
      done
      # The client that unlocked the session is gone, so lock it again.
      loginctl lock-session || true
      # Sunshine keeps the app running for a client to resume, and only a launch
      # runs the command that turns this mode on. A restart forgets the app.
      systemctl --user reset-failed sunshine.service || true
      systemctl --user restart --no-block sunshine.service
    '';
  };
  lockStatus = pkgs.writeShellApplication {
    name = "wave-lock-status";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      capacity="AC"
      for battery in /sys/class/power_supply/BAT*; do
        if [[ -r "$battery/capacity" ]]; then
          read -r capacity < "$battery/capacity"
          break
        fi
      done

      charging=""
      for supply in /sys/class/power_supply/*; do
        [[ -r "$supply/type" && -r "$supply/online" ]] || continue
        read -r type < "$supply/type"
        case "$type" in
          Mains|USB|USB_C|Wireless)
            read -r online < "$supply/online"
            if [[ $online == 1 ]]; then
              charging=" ⚡"
              break
            fi
            ;;
        esac
      done

      if [[ $capacity =~ ^[0-9]+$ ]]; then
        printf '%s\n%s%%%s\n' "$(hostname)" "$capacity" "$charging"
      else
        printf '%s\n%s%s\n' "$(hostname)" "$capacity" "$charging"
      fi
    '';
  };
in
{
  imports = [
    ./desktop/cua-driver.nix
    ./desktop/watch.nix
    ./desktop/hex.nix
    ../../modules/home/agents
    ../../modules/home/cli
    ../../modules/home/camofox/linux.nix
    ../../modules/home/devenv
    ../../modules/home/ghostty
    ../../modules/home/git.nix
    ../../modules/home/neovim
    ../../modules/home/opencode
    ../../modules/home/opencode/desktop.nix
    ../../modules/home/starship
    ../../modules/home/vicinae
    ../../modules/home/zoxide
    ../../modules/home/foxpilot
    ../../modules/home/zen-browser
    ../../modules/home/zsh
    ../../modules/home/zsh/linux.nix
  ];

  home = {
    username = "kosciak";
    homeDirectory = "/home/kosciak";
    stateVersion = "26.05";
    sessionPath = [
      "$HOME/.local/share/android-sdk/platform-tools"
      "$HOME/.local/share/android-sdk/cmdline-tools/latest/bin"
      "$HOME/.cargo/bin"
      "$HOME/.local/bin"
    ];
    sessionVariables = {
      ANDROID_HOME = "$HOME/.local/share/android-sdk";
      BROWSER = lib.getExe config.programs.zen-browser.finalPackage;
      GTK_USE_PORTAL = "1";
      QT_QPA_PLATFORM = "wayland";
      _JAVA_AWT_WM_NONREPARENTING = "1";
      QT_STYLE_OVERRIDE = "kvantum";
    };
    packages = with pkgs; [
      brightnessctl
      chromium
      fd
      gimp
      hyprsunset
      hyprshot
      (iosevka-bin.override { variant = "SGr-IosevkaTerm"; })
      jq
      kanagawa-kvantum
      karla
      kdePackages.qtstyleplugin-kvantum
      libreoffice
      nerd-fonts.iosevka
      nerd-fonts.overpass
      nerd-fonts.symbols-only
      neovide
      nodejs
      noto-fonts
      noto-fonts-color-emoji
      obsidian
      playerctl
      pulseaudio
      pwvucontrol
      remmina
      ripgrep
      spotifast
      strata
      trash-cli
      tesseract
      waytator
      wl-clipboard
    ];
  };

  fonts.fontconfig.enable = true;

  home.pointerCursor = {
    enable = true;
    package = pkgs.adwaita-icon-theme;
    name = "Adwaita";
    size = 24;
    gtk.enable = true;
    x11.enable = true;
  };

  programs = {
    home-manager.enable = true;
    # AV's opencode fork: the desktop app talks to coordinators and to this local server.
    agents.opencode = {
      package = pkgs.opencode-av;
      server.enable = true;
    };
    zathura.enable = true;
    zen-browser = {
      enable = true;
      package = zenBrowser;
      profileName = "wave";
      settings = (import ../../modules/home/zen-browser/config/settings.nix) // {
        "browser.startup.homepage" = "https://wave.exposed";
        "browser.startup.page" = 1;
      };
    };
    quickshell = {
      enable = true;
      package = quickshellWithMultimedia;
      activeConfig = "wave";
      configs.wave = ./desktop/quickshell;
      systemd = {
        enable = true;
        target = sessionTarget;
      };
    };
    password-store.enable = true;
    hyprlock = {
      enable = true;
      settings = {
        general.hide_cursor = true;
        auth.fingerprint.enabled = true;
        animations = {
          enabled = true;
          bezier = "snappy, 0.16, 1, 0.3, 1";
          animation = "global, 1, 2, snappy";
        };
        background = [
          {
            monitor = "";
            path = "screenshot";
            color = "rgb(22, 22, 29)";
            blur_size = 8;
            blur_passes = 2;
          }
        ];
        input-field = [
          {
            monitor = "";
            size = "250, 50";
            outline_thickness = 2;
            rounding = 2;
            outer_color = "rgb(126, 156, 216)";
            inner_color = "rgb(31, 31, 40)";
            font_color = "rgb(220, 215, 186)";
            font_family = "OverpassM Nerd Font Mono";
            fade_on_empty = true;
            placeholder_text = "";
            fail_color = "rgb(195, 64, 67)";
            fail_text = "";
            position = "0, 30";
            halign = "center";
            valign = "bottom";
          }
        ];
        label = [
          {
            monitor = "";
            text = ''cmd[update:1000] date +"%H"'';
            color = "rgb(220, 215, 186)";
            font_size = 180;
            font_family = "OverpassM Nerd Font Mono Bold";
            position = "38%, 116";
            halign = "left";
            valign = "center";
            shadow_passes = 1;
            shadow_size = 5;
            shadow_color = "rgb(0, 0, 0)";
            shadow_boost = 1.5;
          }
          {
            monitor = "";
            text = ''cmd[update:1000] date +"%M"'';
            color = "rgb(220, 215, 186)";
            font_size = 180;
            font_family = "OverpassM Nerd Font Mono Bold";
            position = "38%, -116";
            halign = "left";
            valign = "center";
            shadow_passes = 1;
            shadow_size = 5;
            shadow_color = "rgb(0, 0, 0)";
            shadow_boost = 1.5;
          }
          {
            monitor = "";
            text = ''cmd[update:60000] printf "%s\n%s" "$(date +%a)" "$(date +'%d %b')"'';
            text_align = "left";
            color = "rgb(149, 127, 184)";
            font_size = 28;
            font_family = "OverpassM Nerd Font Mono";
            position = "52%, 116";
            halign = "left";
            valign = "center";
            shadow_passes = 1;
            shadow_size = 3;
            shadow_color = "rgb(0, 0, 0)";
            shadow_boost = 1.5;
          }
          {
            monitor = "";
            text = "cmd[update:30000] ${lib.getExe lockStatus}";
            text_align = "left";
            color = "rgb(149, 127, 184)";
            font_size = 28;
            font_family = "OverpassM Nerd Font Mono";
            position = "52%, -116";
            halign = "left";
            valign = "center";
            shadow_passes = 1;
            shadow_size = 3;
            shadow_color = "rgb(0, 0, 0)";
            shadow_boost = 1.5;
          }
        ];
      };
    };
  };

  services = {
    flatpak = {
      enable = true;
      remotes = [
        {
          name = "flathub";
          location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
        }
      ];
      packages = [
        "com.heroicgameslauncher.hgl"
        "com.slack.Slack"
        "org.telegram.desktop"
      ];
      overrides = {
        global.Context.filesystems = [
          "~/.themes:ro"
          "~/.icons:ro"
          "xdg-config/gtk-4.0:ro"
        ];
      };
      update.auto = {
        enable = true;
        onCalendar = "daily";
      };
    };
    hypridle = {
      enable = true;
      settings = {
        general = {
          lock_cmd = "pidof hyprlock || hyprlock";
          before_sleep_cmd = "loginctl lock-session";
        };
        listener = [
          {
            timeout = 240;
            on-timeout = "${waveDisplay} notify dim-start";
            on-resume = "${waveDisplay} notify dim-end";
          }
          {
            timeout = 300;
            on-timeout = "loginctl lock-session";
          }
          {
            timeout = 600;
            on-timeout = "hyprctl dispatch 'hl.dsp.dpms({ action = \"disable\" })'";
            on-resume = "${waveDisplay} notify display-on";
          }
          {
            timeout = 900;
            on-timeout = "${waveDisplay} notify idle-start";
            on-resume = "${waveDisplay} notify idle-end";
          }
        ];
      };
    };
    hyprpaper = {
      enable = true;
      settings = {
        ipc = "on";
        splash = false;
        wallpaper = [
          {
            monitor = "*";
            path = "${wallpaper}";
          }
        ];
      };
    };
    mpris-proxy.enable = true;
    wl-clip-persist = {
      enable = true;
      package = wlClipPersist;
      clipboardType = "regular";
      systemdTargets = [ sessionTarget ];
    };
  };

  xdg = {
    enable = true;
    mimeApps = {
      enable = true;
      defaultApplications = {
        "application/pdf" = [ "org.pwmt.zathura.desktop" ];
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document" = [
          "writer.desktop"
        ];
        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" = [ "calc.desktop" ];
        "application/vnd.openxmlformats-officedocument.presentationml.presentation" = [
          "impress.desktop"
        ];
        "application/xhtml+xml" = [ "zen.desktop" ];
        "inode/directory" = [ "io.github.lgse.Strata.desktop" ];
        "text/html" = [ "zen.desktop" ];
        "x-scheme-handler/http" = [ "zen.desktop" ];
        "x-scheme-handler/https" = [ "zen.desktop" ];
      };
    };
    userDirs = {
      enable = true;
      createDirectories = true;
      desktop = "$HOME";
      download = "$HOME/Downloads";
      templates = "$HOME";
      publicShare = "$HOME/Public";
      documents = "$HOME/Documents";
      music = "$HOME/Media";
      pictures = "$HOME/Media";
      videos = "$HOME/Media";
    };
    configFile = {
      "Kvantum/Kanagawa".source = "${kanagawa-kvantum}/share/Kvantum/Kanagawa";
      "Kvantum/kvantum.kvconfig".text = ''
        [General]
        theme=Kanagawa
      '';
      "gtk-4.0/assets".source = "${pkgs.kanagawa-gtk-theme}/share/themes/Kanagawa-Dark/gtk-4.0/assets";
      "gtk-4.0/gtk.css".source = "${pkgs.kanagawa-gtk-theme}/share/themes/Kanagawa-Dark/gtk-4.0/gtk.css";
      "gtk-4.0/gtk-dark.css".source =
        "${pkgs.kanagawa-gtk-theme}/share/themes/Kanagawa-Dark/gtk-4.0/gtk-dark.css";
      # Remmina recreates its tray applet autostart entry whenever the file is missing.
      "autostart/remmina-applet.desktop" = {
        force = true;
        text = ''
          [Desktop Entry]
          Type=Application
          Name=Remmina Applet
          Exec=remmina -i
          Hidden=true
        '';
      };
    };
  };

  gtk = {
    enable = true;
    theme = {
      name = "Kanagawa-Dark";
      package = pkgs.kanagawa-gtk-theme;
    };
    iconTheme = {
      name = "Kanagawa";
      package = pkgs.kanagawa-icon-theme;
    };
    gtk3.extraConfig.gtk-application-prefer-dark-theme = 1;
    gtk4.extraConfig.gtk-application-prefer-dark-theme = 1;
  };

  # The Settings portal reported color-scheme 0 (no preference), which
  # Rune/Hex treats as authoritative light — its fallback never overrides a
  # portal answer — so the Hex capsule/HUD stayed white despite the dark
  # GTK theme above. prefer-dark makes the portal answer 1.
  dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";

  qt = {
    enable = true;
    platformTheme.name = "qtct";
    style.name = "kvantum";
  };
  systemd.user.services = {
    wl-clip-persist.Unit = {
      After = [ "wayland-session-waitenv.service" ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };

    wave-caffeinate = {
      Unit = {
        Description = "Keep tasks running without preventing lock or DPMS";
        After = [ "wayland-session-waitenv.service" ];
        PartOf = [ sessionTarget ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
      };
      Service = {
        Type = "notify";
        # A weak sleep lock allows root's critical-battery hibernation. The
        # session sleep policy explicitly respects it even for its owning UID.
        ExecStart = "${lib.getExe pkgs.wave} caffeinate hold";
        TimeoutStartSec = 10;
        TimeoutStopSec = 5;
      };
    };
    wave-caffeinate-agents = {
      Unit = {
        Description = "Caffeinate while opencode sessions run";
        After = [
          "wayland-session-waitenv.service"
          "opencode.service"
        ];
        PartOf = [ sessionTarget ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
      };
      Service = {
        ExecStart = "${lib.getExe pkgs.wave} caffeinate agents";
        # curl asks the local opencode server which sessions run.
        Environment = [ "PATH=${lib.makeBinPath [ pkgs.curl ]}" ];
        Restart = "always";
        RestartSec = 10;
      };
      Install.WantedBy = [ sessionTarget ];
    };
    # Prepares the laptop for a Moonlight client. Sunshine starts it through
    # `wave stream on` when a client connects. The lock screen and DPMS would
    # hide the desktop from the capture, so starting unlocks the session and an
    # idle inhibitor is held while it runs; the backlight, which the capture does
    # not see, goes to its minimum. Stopping restores the brightness and reloads the Hyprland config,
    # the one place that defines the normal mode.
    "wave-stream@" = {
      Unit = {
        Description = "Stream mode: a %i screen without idle lock";
        After = [ "wayland-session-waitenv.service" ];
        PartOf = [ sessionTarget ];
      };
      Service = {
        ExecStartPre = [
          # Hyprland applies the mode on the next rendered frame, and none comes
          # while the screen is off: wake it, then give the mode time to land.
          "${hyprctl} dispatch 'hl.dsp.dpms({ action = \"enable\" })'"
          "${hyprctl} eval '${streamMode}'"
          "${pkgs.coreutils}/bin/sleep 1"
          # hyprlock unlocks on SIGUSR1; pkill fails when nothing is locked.
          "-${pkgs.procps}/bin/pkill -USR1 -x hyprlock"
          # An idle screen is already dimmed: undo that first, or the next input
          # would brighten it again and the dimmed value would be the saved one.
          "-${waveDisplay} notify dim-end"
          "-${lib.getExe pkgs.brightnessctl} -q --save set 0"
        ];
        ExecStart = "${pkgs.systemd}/bin/systemd-inhibit --what=idle --who=wave-stream --why='Streaming to Moonlight' ${lib.getExe streamHold}";
        ExecStopPost = [
          "-${hyprctl} reload"
          "-${lib.getExe pkgs.brightnessctl} -q --restore"
        ];
      };
    };
    quickshell = {
      Unit = {
        After = lib.mkForce [ "wayland-session-waitenv.service" ];
        PartOf = [ sessionTarget ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
        "X-Restart-Triggers" = [ "${./desktop/quickshell}" ];
      };
      Service = {
        Environment = [ "WAVE_NOTIFICATION_SOUND=${notificationSoundPath}" ];
        UMask = "0077";
      };
    };

    wave-blackout = {
      Unit.Description = "Trigger the Quickshell display blackout";
      Service = {
        Type = "oneshot";
        ExecStart = "${lib.getExe pkgs.quickshell} -c wave ipc call blackout trigger";
      };
    };

    wave-display = {
      Unit = {
        Description = "Wave session display policy for the lid, outputs, workspaces and sleep";
        After = [
          "wayland-session-waitenv.service"
          "quickshell.service"
        ];
        PartOf = [ sessionTarget ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
      };
      Service = {
        ExecStart = "${waveDisplay} daemon";
        # Blackout goes through the Quickshell IPC client; qmk_hid drives the
        # keyboard backlight.
        Environment = [
          "PATH=${
            lib.makeBinPath [
              pkgs.qmk_hid
              pkgs.quickshell
            ]
          }"
        ];
        Restart = "always";
        RestartSec = 1;
      };
      Install.WantedBy = [ sessionTarget ];
    };

    hyprsunset = {
      Unit = {
        Description = "Hyprsunset color temperature daemon";
        After = [ "wayland-session-waitenv.service" ];
        PartOf = [ sessionTarget ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
      };
      Service = {
        ExecStart = "${lib.getExe pkgs.hyprsunset} --identity";
        Restart = "on-failure";
        RestartSec = 1;
      };
      Install.WantedBy = [ sessionTarget ];
    };

    wave-night-light = {
      Unit = {
        Description = "Location-aware civil-twilight night light";
        Wants = [ "geoclue-agent.service" ];
        After = [
          "wayland-session-waitenv.service"
          "hyprsunset.service"
          "geoclue-agent.service"
        ];
        Requires = [ "hyprsunset.service" ];
        PartOf = [ sessionTarget ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
      };
      Service = {
        ExecStart = "${lib.getExe pkgs.wave} night-light";
        Restart = "always";
        RestartSec = 5;
      };
      Install.WantedBy = [ sessionTarget ];
    };

  };

  wayland.windowManager.hyprland = {
    enable = true;
    configType = "lua";
    package = null;
    portalPackage = null;
    systemd.enable = false;
    extraConfig = ''
      hl.plugin.load("${pkgs.hyprland-scroll-overview}/lib/scrolloverview.so")
      ${builtins.readFile ./desktop/hyprland.lua}
    '';
  };
}
