{
  lib,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  installShellFiles,
  writeText,
  gcc-unwrapped,
  glib,
  pango,
  gdk-pixbuf,
  gsettings-desktop-schemas,
  librsvg,
  fontconfig,
  coreutils,
  libxkbcommon,
  wayland,
  vulkan-loader,
  alsa-lib,
  libpulseaudio,
  util-linux,
  ffmpeg,
  ffmpegthumbnailer,
  imagemagick,
  libraw,
  squashfsTools,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "strata";
  version = "1.5.1";

  src = fetchurl {
    url = "https://github.com/lgse/strata/releases/download/v${finalAttrs.version}/strata-${finalAttrs.version}-x86_64-unknown-linux-gnu.tar.gz";
    hash = "sha256-ePuldB68bDBPUYmGx/YBGze9Vwgf6NoDCJv9IcYzOwE=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    installShellFiles
  ];
  buildInputs = [
    gcc-unwrapped.lib
    glib
    pango
    gdk-pixbuf
    libxkbcommon
  ];
  # Loaded with dlopen: the Wayland window and Vulkan renderer, and audio for video previews.
  runtimeDependencies = [
    wayland
    vulkan-loader
    alsa-lib
    libpulseaudio
  ];

  installPhase = ''
    runHook preInstall
    install -Dm755 strata "$out/libexec/strata"
    # The release binary embeds /usr paths for its preview sandbox; it accepts Nix paths at launch.
    # Integrations installed from Strata's settings run libexec/strata directly and miss them;
    # the desktop and D-Bus files below start the wrapper.
    makeWrapper "$out/libexec/strata" "$out/bin/strata" \
      --set STRATA_SANDBOX_ROOT /nix/store \
      --set STRATA_SANDBOX_PRLIMIT ${util-linux}/bin/prlimit \
      --set STRATA_SANDBOX_GDK_PIXBUF_MODULE_FILE ${librsvg}/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache \
      --set STRATA_SANDBOX_PATH ${
        lib.makeBinPath [
          ffmpeg
          ffmpegthumbnailer
          imagemagick
          libraw
          squashfsTools
          util-linux
          coreutils
          fontconfig
        ]
      } \
      --prefix XDG_DATA_DIRS : ${glib.getSchemaDataDirPath gsettings-desktop-schemas}

    install -Dm644 io.github.lgse.Strata.desktop \
      "$out/share/applications/io.github.lgse.Strata.desktop"
    substituteInPlace "$out/share/applications/io.github.lgse.Strata.desktop" \
      --replace-fail 'Exec=strata ' "Exec=$out/bin/strata "
    install -Dm644 io.github.lgse.Strata.svg \
      "$out/share/icons/hicolor/scalable/apps/io.github.lgse.Strata.svg"
    install -Dm644 io.github.lgse.Strata.FileManager1.service \
      "$out/share/dbus-1/services/io.github.lgse.Strata.FileManager1.service"
    substituteInPlace "$out/share/dbus-1/services/io.github.lgse.Strata.FileManager1.service" \
      --replace-fail /usr/bin/strata "$out/bin/strata"
    # Marks the install as managed, so Strata does not update itself.
    install -Dm644 ${writeText "strata-install-source.toml" ''
      manager = "Nix"
      channel = "stable"
    ''} "$out/share/strata/install-source.toml"
    # Strata loads its bundled plugins from ../share/strata/plugins beside the binary.
    cp -R plugins "$out/share/strata/"

    installShellCompletion --zsh ${writeText "_strata" ''
      #compdef strata

      _arguments \
        '--version[Print the installed version]' \
        '--help[Show help]' \
        '--unlock-volume[Unlock an encrypted volume]:device:_files -W /dev' \
        '(--check-integration)--check-plugin[Check a plugin directory]' \
        '(--check-plugin)--check-integration[Check an integration directory]' \
        '--load[Also load the checked plugin]' \
        '--json[Print the check result as JSON]' \
        '*:directory:_files -/'
    ''}
    runHook postInstall
  '';

  meta = {
    description = "Fast, keyboard-first file manager for Linux";
    homepage = "https://stratafiles.io";
    license = [
      lib.licenses.mit
      lib.licenses.unfreeRedistributable
    ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "strata";
    platforms = [ "x86_64-linux" ];
  };
})
