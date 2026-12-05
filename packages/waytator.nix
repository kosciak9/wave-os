{
  lib,
  stdenv,
  fetchFromGitHub,
  meson,
  ninja,
  pkg-config,
  installShellFiles,
  wayland-scanner,
  writeText,
  wrapGAppsHook4,
  gtk4,
  libadwaita,
  gtk4-layer-shell,
  wayland,
  wayland-protocols,
  ffmpeg,
  libdrm,
  libva,
  pipewire,
  rubberband,
  libgbm,
  libglvnd,
  dbus,
  wireplumber,
  writableTmpDirAsHomeHook,
}:

stdenv.mkDerivation {
  pname = "waytator";
  version = "1.7.0";

  src = fetchFromGitHub {
    owner = "faetalize";
    repo = "waytator";
    rev = "44d6c9688aa41279bdee47451badbab25eb99ee7";
    hash = "sha256-6dgh9gudoEgNBblAIwY98h2KkMzjCkadMYqbU2xEZiE=";
  };

  patches = [
    ./waytator-save-copy.patch
    # The generated stream stays under the test's old size limit with this ffmpeg.
    ./waytator-disk-full.patch
  ];
  doCheck = true;
  # Recording fixtures feed frames in real time; parallel encoders make them drop frames.
  enableParallelChecking = false;

  nativeCheckInputs = [
    dbus
    wireplumber
    writableTmpDirAsHomeHook
  ];

  nativeBuildInputs = [
    meson
    ninja
    pkg-config
    installShellFiles
    wayland-scanner
    wrapGAppsHook4
  ];

  buildInputs = [
    gtk4
    libadwaita
    gtk4-layer-shell
    wayland
    wayland-protocols
    ffmpeg
    libdrm
    libva
    pipewire
    rubberband
    libgbm
    libglvnd
  ];

  postInstall = ''
    installShellCompletion --zsh ${writeText "_waytator" ''
      #compdef waytator

      _arguments \
        '--stdin[Read image or video from standard input]' \
        '--name[Default name for media read from standard input]:name:' \
        '--save-path[Where Save puts an image read from standard input, without asking]:path:_files' \
        '--screenshot[Capture the screen and open the result]::mode:(area screen)' \
        '--record[Record the screen and open the result]::mode:(area screen window)' \
        '--screen[Screen to capture with --screenshot or --record]:screen:' \
        '--notify[With --screenshot or --record, notify instead of opening the editor]' \
        '--delay[Wait before a screenshot or recording]:seconds:' \
        '--gapplication-service[Run as a background application service]' \
        '(--no-close-on-copy)--close-on-copy[Close after copying]' \
        '(--close-on-copy)--no-close-on-copy[Keep the window open after copying]' \
        '--close-window-shortcut[Override the close window shortcut]:shortcut:' \
        '--copy-shortcut[Override the copy shortcut]:shortcut:' \
        '--copy-without-closing-shortcut[Override the copy without closing shortcut]:shortcut:' \
        '--save-shortcut[Override the save shortcut]:shortcut:' \
        '--save-and-close-shortcut[Override the save and close shortcut]:shortcut:' \
        '--save-copy-and-close-shortcut[Override the save, copy and close shortcut]:shortcut:' \
        '--screenshot-area-shortcut[Override the capture area shortcut]:shortcut:' \
        '--screenshot-screen-shortcut[Override the capture screen shortcut]:shortcut:' \
        '--capture-area-shortcut[Override the capture area shortcut]:shortcut:' \
        '--capture-screen-shortcut[Override the capture screen shortcut]:shortcut:' \
        '(- *)'{-h,--help}'[Show help]' \
        '1:image or video:_files'
    ''}
  '';

  meta = {
    description = "Screenshot annotator and lightweight image editor";
    homepage = "https://github.com/faetalize/waytator";
    license = lib.licenses.gpl3Plus;
    mainProgram = "waytator";
    platforms = lib.platforms.linux;
  };
}
