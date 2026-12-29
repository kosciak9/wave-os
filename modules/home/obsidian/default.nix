{
  config,
  lib,
  pkgs,
  ...
}:

let
  # Obsidian's settings for each kind of device, as plain files in the vault: Syncthing carries them
  # to the tablet and the phone, which have no Nix and could not follow links into the store. Each
  # device picks its folder in Settings -> Files and links -> Override config folder.
  #
  # Unmanaged on purpose, because this repository is public: daily-notes.json, bookmarks.json and
  # other files that name notes or folders. Obsidian also keeps its window state there.
  vault = "${config.home.homeDirectory}/Documents/zk";

  json = pkgs.formats.json { };

  release =
    repo: version: hashes:
    pkgs.runCommand "${baseNameOf repo}-${version}" { } (
      "mkdir $out\n"
      + lib.concatStrings (
        lib.mapAttrsToList (file: hash: ''
          cp --no-preserve=mode ${
            pkgs.fetchurl {
              url = "https://github.com/${repo}/releases/download/${version}/${file}";
              inherit hash;
            }
          } $out/${file}
        '') hashes
      )
      # Obsidian rewrites main.js like this when it installs a plugin.
      + ''
        if [[ -f $out/main.js ]]; then
          sed -i 's|^//# sourceMappingURL=.*||' $out/main.js
          printf '\n/* nosourcemap */' >> $out/main.js
        fi
      ''
    );

  minimal_8_1_6 = release "kepano/obsidian-minimal" "8.1.6" {
    "manifest.json" = "sha256-dF1IBR0oe5Ox/ezWQ956YGU0aN2eHGqgdeD9/3OeAIE=";
    "theme.css" = "sha256-eC3LxhajKdiP+i0INof5ySyLvrh1ggsaOH+OjwMPByg=";
  };
  minimal = release "kepano/obsidian-minimal" "9.1.4" {
    "manifest.json" = "sha256-Z6T/joSGB2RKMJK7WwFsk026BnKjQRFD4xQ0isbU9+c=";
    "theme.css" = "sha256-tj74oWJSmgapRbUaTaz3MzOx0nNmC+Jsht70VVhJlqg=";
  };
  minimalSettings_8_2_1 = release "kepano/obsidian-minimal-settings" "8.2.1" {
    "main.js" = "sha256-L2fmepJsNDupQY6rSMoZzoKCFtKhufrJdWAO04JgAMk=";
    "manifest.json" = "sha256-TK+6P+2bcwyGyX7ss4Ce9VBHP+MxIwaG4fa99Ad15vM=";
    "styles.css" = "sha256-UAhHYNqSelv1rBudO5YNxS4dCjv2kOVN+PTXb4ISYow=";
  };
  minimalSettings = release "kepano/obsidian-minimal-settings" "9.0.0" {
    "main.js" = "sha256-91TgzmUj5DO/+OeZWoSPfX+sIFOZ+as7ElhDAmH9kMQ=";
    "manifest.json" = "sha256-IDj5wfXKAm68Hz4Va62XxnHSxAGiBxg4RQjvcgcejF8=";
    "styles.css" = "sha256-UAhHYNqSelv1rBudO5YNxS4dCjv2kOVN+PTXb4ISYow=";
  };
  styleSettings = release "mgmeyers/obsidian-style-settings" "1.0.9" {
    "main.js" = "sha256-GCirqs2rTFV4twWmJcWFswUS+O+tTHz8WhjnDMNVdGg=";
    "manifest.json" = "sha256-nP/cIM8qoTVIIOAFC2lLD5tXZEbj1dRKNq6LAYflv7g=";
    "styles.css" = "sha256-7nk30r5QZTqJzLMK5fBXKyNQfVt/EyjQBScaNjB1v9g=";
  };
  advancedCodeblock = release "lijyze/obsidian-advanced-codeblock" "1.1.5" {
    "main.js" = "sha256-ViRU0AdnWbwhwkD6U5Fgdb79h9yz6jOc38+sAPnAkDo=";
    "manifest.json" = "sha256-ZMDPjAlQL8KBtu9B7WHlG2c6K9Q9pz9sZe92iCu/4fU=";
    "styles.css" = "sha256-MaGyKjNYkE81UP7DuMuMvLY6c/OyjjmBQEseXgVZiNs=";
  };
  tabLimit = release "lizard-heart/obsidian-tab-limit" "1.0.1" {
    "main.js" = "sha256-TG9+nbR7D2UYu5pAZCFeyComQQ9tCkfSySegzSQ1OBA=";
    "manifest.json" = "sha256-MhATioOqECu7GCpPg2jML6qAkARADlofxdV93HA5fSY=";
  };

  # Phones and tablets cannot install fonts for Obsidian, so the font travels inside a snippet.
  overpassCss =
    pkgs.runCommand "overpass.css"
      {
        nativeBuildInputs = [
          (pkgs.python3.withPackages (ps: [
            ps.brotli
            ps.fonttools
          ]))
        ];
      }
      ''
        face() {
          fonttools ttLib.woff2 compress -o font.woff2 \
            ${pkgs.overpass}/share/fonts/opentype/"$1".otf
          printf '@font-face{font-family:"%s";font-weight:%s;font-style:%s;src:url(data:font/woff2;base64,%s) format("woff2")}\n' \
            "$2" "$3" "$4" "$(base64 -w0 font.woff2)" >> $out
        }
        face overpass-regular "Overpass" 400 normal
        face overpass-italic "Overpass" 400 italic
        face overpass-semibold "Overpass" 600 normal
        face overpass-bold "Overpass" 700 normal
        face overpass-bold-italic "Overpass" 700 italic
        face overpass-mono-regular "Overpass Mono" 400 normal
        face overpass-mono-bold "Overpass Mono" 700 normal
      '';
  overpass = {
    interfaceFontFamily = "Overpass";
    textFontFamily = "Overpass";
    monospaceFontFamily = "Overpass Mono";
  };

  app = {
    alwaysUpdateLinks = true;
    defaultViewMode = "source";
  };

  corePlugins = {
    audio-recorder = false;
    backlink = true;
    bases = true;
    bookmarks = false;
    canvas = false;
    command-palette = true;
    daily-notes = true;
    editor-status = true;
    file-explorer = true;
    file-recovery = true;
    footnotes = false;
    global-search = true;
    graph = true;
    markdown-importer = false;
    note-composer = false;
    outgoing-link = true;
    outline = true;
    page-preview = false;
    properties = false;
    publish = false;
    random-note = false;
    slash-command = true;
    slides = true;
    switcher = true;
    sync = false;
    tag-pane = true;
    templates = false;
    webviewer = true;
    word-count = true;
    workspaces = false;
    zk-prefixer = false;
  };

  minimalOptions = {
    lightStyle = "minimal-light";
    darkStyle = "minimal-dark";
    lightScheme = "minimal-default-light";
    darkScheme = "minimal-default-dark";
    editorFont = "";
    lineHeight = 1.5;
    lineWidth = 40;
    lineWidthWide = 50;
    maxWidth = 88;
    textNormal = 20;
    textSmall = 13;
    imgGrid = false;
    imgWidth = "img-default-width";
    tableWidth = "table-default-width";
    iframeWidth = "iframe-default-width";
    mapWidth = "map-default-width";
    chartWidth = "chart-default-width";
    colorfulHeadings = true;
    colorfulFrame = false;
    colorfulActiveStates = true;
    trimNames = true;
    labeledNav = false;
    fullWidthMedia = true;
    bordersToggle = false;
    minimalStatus = true;
    focusMode = true;
    underlineInternal = true;
    underlineExternal = true;
    folding = true;
    lineNumbers = false;
    readableLineLength = true;
    devBlockWidth = false;
  };

  # Kanagawa over Minimal, in the form Style Settings stores it.
  kanagawa = {
    "minimal-style@@bg1@@light" = "#1F1F28";
    "minimal-style@@tx1@@light" = "#DCD7BA";
    "minimal-style@@bg1@@dark" = "#1F1F28";
    "minimal-style@@tx1@@dark" = "#DCD7BA";
    "minimal-style@@bg2@@dark" = "#16161D";
    "minimal-style@@bg3@@dark" = "#49443C";
    "minimal-style@@ax1@@dark" = "#98BB6C";
    "minimal-style@@window-title-off" = false;
    "minimal-style@@ax2@@dark" = "#49443C";
    "minimal-style@@ax3@@dark" = "#2B3328";
    "minimal-style@@bg2@@light" = "#2A2A37";
    "minimal-style@@bg3@@light" = "#363646";
    "minimal-style@@ax1@@light" = "#98BB6C";
    "minimal-style@@ax2@@light" = "#49443C";
    "minimal-style@@ax3@@light" = "#C34043";
    "minimal-style@@heading-spacing" = "8em";
    "minimal-style@@p-spacing" = "4rem";
    "minimal-style@@minimal-code-scroll" = true;
    "minimal-style@@blockquote-border-thickness" = 3;
  };

  profiles = {
    ".obsidian" = {
      "app.json" = app // {
        vimMode = true;
      };
      "appearance.json" = {
        cssTheme = "Minimal";
        nativeMenus = true;
        theme = "obsidian";
        interfaceFontFamily = "Overpass,Overpass Nerd Font";
        textFontFamily = "Overpass,Overpass Nerd Font";
        monospaceFontFamily = "OverpassM Nerd Font Mono";
        baseFontSize = 20;
        baseFontSizeAction = true;
        enabledCssSnippets = [ "better-headings" ];
        showRibbon = true;
      };
      "core-plugins.json" = corePlugins;
      "community-plugins.json" = [
        "templater-obsidian"
        "obsidian-minimal-settings"
        "obsidian-style-settings"
        "tab-limit"
        "obsidian-advanced-codeblock"
      ];
      "hotkeys.json" = {
        "editor:insert-link" = [ ];
        "switcher:open" = [
          {
            modifiers = [ "Mod" ];
            key = "K";
          }
        ];
      };
      "snippets/better-headings.css" = ./better-headings.css;
      "themes/Minimal" = minimal_8_1_6;
      "plugins/obsidian-minimal-settings" = minimalSettings_8_2_1;
      "plugins/obsidian-minimal-settings/data.json" = minimalOptions;
      "plugins/obsidian-style-settings" = styleSettings;
      "plugins/obsidian-style-settings/data.json" = kanagawa;
      "plugins/tab-limit" = tabLimit;
      "plugins/tab-limit/data.json".globalTabLimit = 1;
      "plugins/obsidian-advanced-codeblock" = advancedCodeblock;
    };

    # BOOX Note Air4 C, color e-ink: reading and small edits. Every repaint shows, so nothing moves.
    ".obsidian-eink" = {
      "app.json" = app // {
        defaultViewMode = "preview";
        mobileToolbarCommands = [
          "editor:undo"
          "editor:redo"
          "editor:toggle-checklist-status"
          "editor:insert-wikilink"
          "editor:set-heading"
          "editor:toggle-bold"
          "editor:toggle-highlight"
          "editor:indent-list"
          "editor:unindent-list"
        ];
      };
      "appearance.json" = overpass // {
        cssTheme = "Minimal";
        theme = "moonstone";
        baseFontSize = 16;
        autoFullScreen = false;
        floatingNavigation = false;
        showRibbon = true;
        enabledCssSnippets = [
          "overpass"
          "eink"
        ];
      };
      "core-plugins.json" = corePlugins // {
        daily-notes = false;
        graph = false;
        slash-command = false;
        slides = false;
        webviewer = false;
        word-count = false;
      };
      "community-plugins.json" = [ "obsidian-minimal-settings" ];
      "snippets/eink.css" = ./eink.css;
      "snippets/overpass.css" = overpassCss;
      "themes/Minimal" = minimal;
      "plugins/obsidian-minimal-settings" = minimalSettings;
      "plugins/obsidian-minimal-settings/data.json" = minimalOptions // {
        lightStyle = "minimal-light-tonal";
        lightScheme = "minimal-eink-light";
        darkScheme = "minimal-eink-dark";
        textNormal = 16;
        colorfulHeadings = false;
        colorfulActiveStates = false;
        bordersToggle = true;
        focusMode = false;
      };
    };

    ".obsidian-iphone" = {
      "app.json" = app;
      "appearance.json" = overpass // {
        cssTheme = "Minimal";
        theme = "obsidian";
        baseFontSize = 20;
        showRibbon = true;
        enabledCssSnippets = [
          "overpass"
          "better-headings"
        ];
      };
      "core-plugins.json" = corePlugins // {
        slides = false;
        webviewer = false;
      };
      "community-plugins.json" = [
        "obsidian-minimal-settings"
        "obsidian-style-settings"
      ];
      "snippets/better-headings.css" = ./better-headings.css;
      "snippets/overpass.css" = overpassCss;
      "themes/Minimal" = minimal;
      "plugins/obsidian-minimal-settings" = minimalSettings;
      "plugins/obsidian-minimal-settings/data.json" = minimalOptions // {
        focusMode = false;
      };
      "plugins/obsidian-style-settings" = styleSettings;
      "plugins/obsidian-style-settings/data.json" = kanagawa;
    };
  };

  tree = pkgs.runCommand "obsidian-profiles" { } (
    lib.concatStrings (
      lib.mapAttrsToList (
        folder: files:
        lib.concatStrings (
          lib.mapAttrsToList (
            path: value:
            let
              source =
                if builtins.isPath value || lib.isDerivation value then
                  value
                else
                  json.generate (baseNameOf path) value;
              target = lib.escapeShellArg "${folder}/${path}";
            in
            # Attribute names sort a plugin's directory before the data.json that goes into it.
            ''
              mkdir -p "$out"/${lib.escapeShellArg (dirOf "${folder}/${path}")}
              cp -r --no-preserve=mode ${source} "$out"/${target}
            ''
          ) files
        )
      ) profiles
    )
  );

  obsidianProfiles = pkgs.writeShellApplication {
    name = "obsidian-profiles";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.diffutils
      pkgs.findutils
      pkgs.jq
    ];
    runtimeEnv = {
      TREE = tree;
      DEFAULT_VAULT = vault;
    };
    text = builtins.readFile ./obsidian-profiles.sh;
  };
in
{
  home = {
    packages = [ obsidianProfiles ];
    activation.obsidianProfiles = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${lib.getExe obsidianProfiles} apply || warnEcho "obsidian-profiles: the vault was not updated"
    '';
  };

  programs.zsh.generatedCompletions.obsidian-profiles = "printf '%s\\n' '#compdef obsidian-profiles' '_arguments \"1:command:(diff apply)\" \"2:option:(--force)\"'";
}
