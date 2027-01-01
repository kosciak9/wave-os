{
  description = "Wave OS configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-ahri.url = "github:NixOS/nixpkgs/cdaea047fcab9e534ffff5011e32872ec500665d";
    deploy-rs.url = "github:serokell/deploy-rs/0ce0cab976b2b9fad4ebbe21d366300830f4a67a";
    # devenv 2.4.0's pinned Nix fork does not compile against libgit2 2, which newer nixpkgs gives it.
    devenv-nixpkgs.url = "github:NixOS/nixpkgs/23bf3288d87fd6d46b0f2ef6e7050b770839f5d6";
    # Keep the release-tested pin for Darwin's qtkeychain; Linux uses system packages in the home module.
    vicinae = {
      url = "github:vicinaehq/vicinae/v0.31.2";
    };
    vicinae-extensions = {
      url = "github:vicinaehq/extensions";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.vicinae.follows = "vicinae";
    };
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-flatpak.url = "github:gmodena/nix-flatpak?ref=v0.8.0";

    # Private, so fetched over SSH with the caller's key; Nix fetches them only for hosts that use them.
    opencode-av = {
      url = "git+ssh://git@github.com/Alergeek-Ventures/opencode?ref=ocfork/workspace-api&shallow=1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    opencode-plugin-muse = {
      url = "git+ssh://git@github.com/Alergeek-Ventures/opencode-plugin-muse?ref=alergeek&shallow=1";
      flake = false;
    };

    claude-code = {
      url = "github:sadjow/claude-code-nix/v2.1.358";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sqlit = {
      url = "github:Maxteabag/sqlit";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    spotifast = {
      url = "github:crmne/spotifast/v0.19.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hex = {
      url = "github:anomalyco/hex";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    zen-browser = {
      url = "github:youwen5/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    kanagawa-kvantum = {
      url = "github:LuDreamst/Kanagawa-Kvantum";
      flake = false;
    };

    ghostty-cursor-shaders = {
      url = "github:sahaj-b/ghostty-cursor-shaders";
      flake = false;
    };

    # Stay before ff6c2f9: its global renderRect hook copies a relative jump
    # into the trampoline unrelocated, which crashes Hyprland 0.57.1 on blur.
    # Move on once upstream drops that hook or HookSystem relocates jumps.
    hyprland-scroll-overview = {
      url = "github:yayuuu/hyprland-scroll-overview/a8dcca6fe3ddc2164774cb6925bc67c0b974a78f";
      flake = false;
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      nixos-hardware,
      home-manager,
      nix-flatpak,
      hex,
      ...
    }:
    let
      system = "x86_64-linux";
      ahriSystem = "aarch64-linux";
      zacSystem = "armv7l-linux";
      packageOverlay =
        final: prev:
        let
          wrapAgentHarness = import ./packages/agent-harness.nix {
            inherit (final) lib makeBinaryWrapper runCommand;
          };
        in
        {
          wave = final.callPackage ./packages/wave.nix {
            deploy-rs =
              inputs.deploy-rs.packages.${final.stdenv.hostPlatform.system}.deploy-rs
                or final.deploy-rs.deploy-rs;
            deployNodes = builtins.attrNames self.deploy.nodes;
          };
          leak-scan = final.callPackage ./packages/leak-scan.nix { inherit (prev) gh; };
          # Every gh scans the PR and issue texts it publishes (packages/leak-scan.py).
          gh = final.symlinkJoin {
            name = "gh-leak-scan-${prev.gh.version}";
            inherit (prev.gh) version;
            paths = [
              "${final.leak-scan}/libexec/gh"
              prev.gh
            ];
            meta = prev.gh.meta // {
              mainProgram = "gh";
            };
          };
          wave-dashboard = final.callPackage ./packages/wave-dashboard.nix { };
          slack-mirror = final.callPackage ./packages/slack-mirror.nix { };
          slack-mirror-context = final.callPackage ./packages/slack-mirror-context.nix { };
          slack-mirror-image = final.callPackage ./packages/slack-mirror-image.nix {
            context = final.slack-mirror-context;
          };
          opencode = final.callPackage ./packages/opencode-darwin.nix { };
          opencode-av = inputs.opencode-av.packages.${final.stdenv.hostPlatform.system}.opencode;
          opencode-plugin-muse = final.callPackage ./packages/opencode-plugin-muse.nix {
            src = inputs.opencode-plugin-muse;
          };
          # The fork's nix/hashes.json lags its desktop Cargo.lock: it names an older rune revision,
          # so this hash came from nix-prefetch-git. Drop the override once the fork lists it.
          opencode-av-desktop =
            (inputs.opencode-av.packages.${final.stdenv.hostPlatform.system}.opencode-desktop.override {
              desktopHashes =
                final.lib.recursiveUpdate
                  (builtins.fromJSON (builtins.readFile "${inputs.opencode-av}/nix/hashes.json")).desktop
                  {
                    cargoGit = {
                      "https://github.com/anomalyco/rune#68bbb641ccfa3d4f0539004b57fbacc8cc7c52cd" =
                        "sha256-LN/6z4qsPSpf8ljeZ6Xyad016c3EsadFtRdea+rpBW0=";
                    };
                  };
            }).overrideAttrs
              (old: {
                # The fork builds the desktop to find service-prod.json, but its Nix CLI (channel
                # latest) registers the user service in service.json.
                env = old.env // {
                  OPENCODE_RUNE_SERVICE_FILE = "service.json";
                };
                # nixpkgs makes every Rust build look for a system AWS-LC; the desktop uses the copy
                # bundled with its aws-lc-sys crate, as upstream's releases do.
                preBuild = ''
                  unset AWS_LC_SYS_USE_SYSTEM
                ''
                + old.preBuild;
                # The fork installs the translations from release/i18n, where its build script means to
                # write them, but Cargo's OUT_DIR is one level deeper than that script expects.
                postInstall = ''
                  for release in target/*/release; do
                    ln -s build/i18n "$release/i18n"
                  done
                ''
                + old.postInstall;
              });
          opencode-rescue = final.callPackage ./packages/opencode-rescue.nix { };
          kanagawa-gtk-theme = final.callPackage ./packages/kanagawa-gtk-theme.nix { };
          openclaw-sandbox-machine-check =
            final.callPackage ./packages/openclaw-sandbox-machine-check.nix
              { };
          openclaw-languagetool-mcp-context =
            final.callPackage ./packages/openclaw-languagetool-mcp-context.nix
              { };
          openclaw-languagetool-mcp-image = final.callPackage ./packages/openclaw-languagetool-mcp-image.nix {
            context = final.openclaw-languagetool-mcp-context;
          };
          cohere-transcribe-model = final.callPackage ./packages/cohere-transcribe-model.nix { };
          anytype-mcp = final.callPackage ./packages/anytype-mcp.nix { };
          # nixpkgs links libzstd for tantivy-go but gives the Go test binaries no rpath to it,
          # so checkPhase fails with "libzstd.so.1: cannot open shared object file".
          anytype-cli = prev.anytype-cli.overrideAttrs (old: {
            ldflags = old.ldflags ++ [
              "-r"
              (prev.lib.makeLibraryPath [ final.zstd ])
            ];
          });
          mcp-email-server = final.callPackage ./packages/mcp-email-server.nix { };
          substack-mcp = final.callPackage ./packages/substack-mcp.nix { };
          twikit-x-mcp = final.callPackage ./packages/twikit-x-mcp.nix { };
          whatsapp-mcp = final.callPackage ./packages/whatsapp-mcp.nix { };
          workspace-mcp = final.callPackage ./packages/workspace-mcp.nix { };
          camofox-browser-source = final.callPackage ./packages/camofox-browser-source.nix { };
          camofox-browser-cli = final.callPackage ./packages/camofox-browser-cli.nix { };
          claude-code = wrapAgentHarness (import ./packages/claude-code.nix {
            inherit (inputs.claude-code.overlays.default final prev) claude-code;
            inherit (final) bashInteractive;
          }) "claude-code";
        }
        // prev.lib.optionalAttrs prev.stdenv.hostPlatform.isLinux {
          crispasr = final.callPackage ./packages/crispasr.nix { };
          sendspin-player = final.callPackage ./packages/sendspin-player.nix { };
          spotifast = final.callPackage ./packages/spotifast.nix {
            spotifast = inputs.spotifast.packages.${final.stdenv.hostPlatform.system}.default;
          };
          wave-hyprland = prev.hyprland.overrideAttrs (old: {
            patches = (old.patches or [ ]) ++ [ ./configurations/jayce/desktop/hyprland-niri-parity.patch ];
          });
          hyprland-scroll-overview = final.callPackage ./packages/hyprland-scroll-overview.nix {
            src = inputs.hyprland-scroll-overview;
            hyprland = final.wave-hyprland;
            version = inputs.hyprland-scroll-overview.shortRev or "unstable";
          };
        };
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
        overlays = [ packageOverlay ];
      };
      ahriPkgs = import inputs.nixpkgs-ahri {
        system = ahriSystem;
        overlays = [ packageOverlay ];
      };
      zacPkgs = import nixpkgs {
        localSystem = system;
        crossSystem = nixpkgs.lib.systems.examples.armv7l-hf-multiplatform;
        config.allowUnfree = true;
        overlays = [
          inputs.deploy-rs.overlays.default
          packageOverlay
          (final: prev: {
            # GCC has no -static-pie for 32-bit ARM and links a dynamic program instead, for a loader
            # this system lacks, so no setuid wrapper started: sudo failed, and sshd refused every login
            # because PAM could not run unix_chkpwd. NixOS passes the flag since NixOS/nixpkgs#597236.
            pkgsStatic = prev.pkgsStatic // {
              callPackage =
                path: args:
                let
                  package = prev.pkgsStatic.callPackage path args;
                in
                if
                  builtins.isPath path && toString path == "${nixpkgs}/nixos/modules/security/wrappers/wrapper.nix"
                then
                  package.overrideAttrs (old: {
                    installPhase = prev.lib.replaceStrings [ "-static-pie" ] [ "-static" ] old.installPhase;
                  })
                else
                  package;
            };
            # rdma-core does not cross-compile (CMake rejects the build Python), and no RDMA hardware exists here.
            libpcap = prev.libpcap.override { withRdma = false; };
            # GCC rejects opus's NEON intrinsics for this target's baseline FPU, which lacks NEON.
            opus = prev.opus.overrideAttrs (old: {
              cmakeFlags = old.cmakeFlags or [ ] ++ [ "-DOPUS_DISABLE_INTRINSICS=ON" ];
            });
            # GNU as rejects the PIC literal in LLVM 23's optimized divdf3.S (NixOS/nixpkgs#599492).
            llvmPackages_23 =
              if prev.stdenv.hostPlatform.isAarch32 then
                prev.llvmPackages_23.overrideScope (
                  _: llvmPrev: {
                    compiler-rt-libc = llvmPrev.compiler-rt-libc.overrideAttrs (old: {
                      cmakeFlags = old.cmakeFlags ++ [ "-DCOMPILER_RT_ARM_OPTIMIZED_FP=OFF" ];
                    });
                  }
                )
              else
                prev.llvmPackages_23;
            # Meson compiles leancrypto's hasher for the build machine. Drop with NixOS/nixpkgs#607043.
            leancrypto = prev.leancrypto.overrideAttrs {
              depsBuildBuild = prev.lib.optionals (prev.stdenv.buildPlatform != prev.stdenv.hostPlatform) [
                final.buildPackages.stdenv.cc
              ];
            };
            # gnulib's open() replacement, used when cross-compiling, calls close() undeclared. Drop with
            # NixOS/nixpkgs#607261.
            nano = prev.nano.overrideAttrs (old: {
              patches = old.patches or [ ] ++ [
                (final.fetchpatch {
                  url = "https://github.com/coreutils/gnulib/commit/c73ea2687f88759a7f68f6f8a881b458b85520bd.patch";
                  includes = [ "lib/open.c" ];
                  hash = "sha256-Ncrg7cMrudB7D2OsGuKuQZ15PN3FgO6UVPU9CXHgqAY=";
                })
              ];
            });
          })
        ];
      };
      kanagawa-kvantum = pkgs.callPackage ./packages/kanagawa-kvantum.nix {
        src = inputs.kanagawa-kvantum;
      };
      ahriNode = import ./tools/deploy-node.nix {
        pkgs = ahriPkgs;
        deployLib = inputs.deploy-rs.lib.${ahriSystem};
        configuration = self.nixosConfigurations.ahri;
        hostname = "ahri";
      };
      zileanNode = import ./tools/deploy-node.nix {
        inherit pkgs;
        deployLib = inputs.deploy-rs.lib.${system};
        configuration = self.nixosConfigurations.zilean;
        hostname = "zilean";
      };
      zacNode = import ./tools/deploy-node.nix {
        pkgs = zacPkgs;
        deployLib = zacPkgs.deploy-rs.lib;
        configuration = self.nixosConfigurations.zac;
        hostname = "zac";
      };
    in
    {
      # TODO: Generated manuals remain enabled despite Determinate Nix's contextless options.json warning.
      # Remove this note after NixOS/nixpkgs#485682, nix-community/home-manager#8942,
      # and a matching nix-darwin fix land.
      nixosConfigurations = {
        jayce = nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs.waveRevision = self.rev or "unknown";
          modules = [
            nixos-hardware.nixosModules.framework-16-7040-amd
            inputs.vicinae.nixosModules.default
            inputs.sops-nix.nixosModules.sops
            ./configurations/jayce/default.nix
            home-manager.nixosModules.home-manager
            (_: { nixpkgs.overlays = [ packageOverlay ]; })
            (_: {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                extraSpecialArgs = {
                  inherit inputs kanagawa-kvantum;
                  ghosttyCursorShaders = inputs.ghostty-cursor-shaders;
                };
                sharedModules = [
                  nix-flatpak.homeManagerModules.nix-flatpak
                  hex.homeManagerModules.default
                ];
                users.kosciak = ./configurations/jayce/home.nix;
              };
            })
            (
              { config, ... }:
              {
                programs.vicinae.input-server.package = config.home-manager.users.kosciak.programs.vicinae.package;
              }
            )
          ];
        };

        ahri = inputs.nixpkgs-ahri.lib.nixosSystem {
          system = ahriSystem;
          specialArgs = {
            inherit inputs;
            waveRevision = self.rev or "unknown";
          };
          modules = [
            inputs.sops-nix.nixosModules.sops
            ./configurations/ahri/default.nix
            (_: { nixpkgs.pkgs = ahriPkgs; })
          ];
        };

        zilean = nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs.waveRevision = self.rev or "unknown";
          modules = [
            inputs.sops-nix.nixosModules.sops
            home-manager.nixosModules.home-manager
            ./configurations/zilean/default.nix
            (_: { nixpkgs.pkgs = pkgs; })
            (_: {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                extraSpecialArgs = { inherit inputs; };
                users.kosciak = ./configurations/zilean/home.nix;
              };
            })
          ];
        };

        zac = nixpkgs.lib.nixosSystem {
          system = zacSystem;
          specialArgs.waveRevision = self.rev or "unknown";
          modules = [
            ./configurations/zac/default.nix
            (_: { nixpkgs.pkgs = zacPkgs; })
          ];
        };

      };

      # AV sandboxes apply this as their own user: `nix build --impure ...activationPackage && ./result/activate`.
      homeConfigurations.selenge = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = [ ./configurations/selenge/home.nix ];
      };

      # Lets other flakes apply these home modules with the same package set.
      overlays.default = packageOverlay;

      packages = {
        ${system} = {
          deploy-rs = inputs.deploy-rs.packages.${system}.deploy-rs;
          zac-cache = pkgs.linkFarm "zac-cache" [
            {
              name = "system";
              path = zacNode.profiles.system.path;
            }
            {
              name = "image";
              path = self.nixosConfigurations.zac.config.system.build.sdImage;
            }
            {
              name = "player-check";
              path = pkgs.sendspin-player;
            }
          ];
          inherit kanagawa-kvantum;
          inherit (pkgs)
            wave
            camofox-browser-cli
            slack-mirror
            slack-mirror-context
            slack-mirror-image
            spotifast
            openclaw-languagetool-mcp-context
            openclaw-languagetool-mcp-image
            cohere-transcribe-model
            crispasr
            anytype-mcp
            substack-mcp
            twikit-x-mcp
            whatsapp-mcp
            workspace-mcp
            ;
        };
        ${ahriSystem} = {
          deploy-rs = inputs.deploy-rs.packages.${ahriSystem}.deploy-rs;
          inherit (ahriPkgs) wave;
        };
      };
      deploy.nodes = {
        ahri = ahriNode;
        zilean = zileanNode;
        zac = zacNode;
      };
      checks = {
        ${system} =
          let
            configuration = self.nixosConfigurations.jayce.config;
            home = configuration.home-manager.users.kosciak;
          in
          {
            quickshell = home.programs.quickshell.package;
            hyprland = configuration.programs.hyprland.package;
          };
        ${ahriSystem} = inputs.deploy-rs.lib.${ahriSystem}.deployChecks {
          nodes.ahri = ahriNode;
        };
      };
    };
}
