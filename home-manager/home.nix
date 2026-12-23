{ config, inputs, lib, pkgs, system, unstablePkgs, ... }:

{
  imports = [
    ./modules/zsh.nix
    ./modules/hyprland.nix
    ./modules/rofi.nix
    ./modules/copilot-cli
    ./modules/opencode
    ./modules/antigravity
    ./modules/codex
    ./modules/claude
    ./modules/rtk
    ./modules/grok
    ./modules/caveman
    ./modules/ponytail
    ./modules/local-skills
    ./modules/agents
    inputs.smeargle.homeModules.default
    ./scripts/update.nix
    ./scripts/install-registeel.nix
    ./scripts/nv.nix
    ./scripts/update-notifier.nix
    ./scripts/watch-dev-sets.nix
  ];

  programs.copilot-cli.version = "1.0.63";
  programs.opencode.version = "2.2.5";

  fonts.fontconfig.enable = true;

  xdg.desktopEntries.firefox-default = {
    name = "Firefox (default)";
    exec = "${pkgs.firefox}/bin/firefox -P default %u";
    icon = "firefox";
    terminal = false;
    categories = [ "Network" "WebBrowser" ];
    mimeType = [ "text/html" "x-scheme-handler/http" "x-scheme-handler/https" ];
  };

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = [ "firefox-default.desktop" ];
      "x-scheme-handler/http" = [ "firefox-default.desktop" ];
      "x-scheme-handler/https" = [ "firefox-default.desktop" ];
    } // lib.genAttrs [
      "image/avif"
      "image/bmp"
      "image/gif"
      "image/heif"
      "image/jpeg"
      "image/jxl"
      "image/png"
      "image/svg+xml"
      "image/tiff"
      "image/webp"
    ] (_: [ "swayimg.desktop" ]);
  };

  programs.nnn = {
    enable = true;
    package = pkgs.nnn.override { withNerdIcons = true; };
    plugins = {
      src = "${pkgs.nnn}/share/plugins";
      mappings = {
        p = "preview-tui";
      };
    };
  };

  gtk = {
    enable = true;
    iconTheme = {
      name = "Adwaita";
      package = pkgs.adwaita-icon-theme;
    };
    cursorTheme = {
      name = "Bibata";
      size = 24;
    };
  };

  home.username = "monzey";
  home.homeDirectory = "/home/monzey";

  home.stateVersion = "24.05";
  home.packages = with pkgs; [
    # nh 4.5 bundles rom and dix, so nvd and nix-output-monitor are unnecessary.
    nh
    clevis
    git
    gcc
    inputs.gh-nixpkgs.legacyPackages.${system}.gh
    python3
    direnv
    dnsmasq
    fd
    obs-studio
    virtiofsd
    httpie
    httpie-desktop
    lsd
    shotcut
    libnotify
    lsof
    teams-for-linux
    brightnessctl
    wl-clipboard
    jq
    wf-recorder
    waybar
    chromium
    unstablePkgs.firefox
    acpi
    inputs.shell.packages.${system}.lazygit
    gnumake
    delta
    nerd-fonts.victor-mono
    nerd-fonts.fira-code
    swayimg
    ripgrep
    bat
    btop
    cachix
    vesktop
    vbam
    unzip
    grim
    # mako
    slurp
    oxker
    docker
    mkcert
    cassandra
    alsa-utils
    pavucontrol
    dig
    ferdium
    nodejs_22
    vlc
    ffmpeg
    waybar
    inputs.mcp-hub.packages."${system}".default
    inputs.shell.packages."${system}".with-cli
    deno
    just
    difftastic
    worktrunk
    rofi
    uv
    bubblewrap
    sops
    age
    ssh-to-age

    unstablePkgs.google-chrome
    unstablePkgs.firefox-devedition
    unstablePkgs.chatgpt
    unstablePkgs.devenv
    unstablePkgs.kitty
    unstablePkgs.typescript
    unstablePkgs.ollama
    (unstablePkgs.slack.overrideAttrs (_: {
      version = "4.51.180";
      src = fetchurl {
        url = "https://downloads.slack-edge.com/desktop-releases/linux/x64/4.51.180/slack-desktop-4.51.180-amd64.deb";
        hash = "sha256-qkXhUXlHAzdwEqmtePCyFSw2iFLghSZ65ona+1wwjqE=";
      };
    }))
    unstablePkgs.neovide
    unstablePkgs.vscode
    unstablePkgs.neovim
    unstablePkgs.microsoft-edge
    unstablePkgs.quickshell
    unstablePkgs.qt6.qtwayland
    (import ./cleanup.nix { inherit pkgs; })
  ] ++ lib.optionals (config.bonsly.host == "gardevoir") [
    inputs.meloetta.packages.${system}.default
  ];

  home.file = {
    ".config/nixpkgs" = { source = ./configs/nixpkgs; recursive = true; };
    ".config/bat" = { source = ./configs/bat; recursive = true; };
    ".config/waybar" = { source = ./configs/waybar; recursive = true; };
    ".config/btop" = { source = ./configs/btop; recursive = true; };
    ".config/eww" = { source = ./configs/eww; recursive = true; };
    ".config/kitty" = { source = ./configs/kitty; recursive = true; };
    ".config/lazygit" = { source = ./configs/lazygit; recursive = true; };
    # ".config/mako" = { source = ./configs/mako; recursive = true; };
    ".config/rofi" = { source = ./configs/rofi; recursive = true; };
    ".config/nvim" = { source = ./configs/nvim; recursive = true; };
    ".local/share/nvim/nix-plugins".source = "${inputs.shell.packages.${system}.with-cli}/share/caelestia-shell/assets/nvim-plugins";
    ".config/swayimg" = { source = ./configs/swayimg; recursive = true; };
    ".config/neovide" = { source = ./configs/neovide; recursive = true; };
    ".config/openvpn" = { source = ./configs/openvpn; recursive = true; };
    ".config/direnv" = { source = ./configs/direnv; recursive = true; };
    ".config/mcphub" = { source = ./configs/mcphub; recursive = true; };
    ".config/opencode" = { source = ./configs/opencode; recursive = true; };
    ".aider.conf.yml" = { source = ./configs/aider/.aider.conf.yml; };
    ".ssh/id_ed25519.pub" = { source = ./configs/ssh/id_ed25519.pub; };
    ".gitconfig" = { source = ./configs/git/.gitconfig; };
    ".gitignore" = { source = ./configs/git/.gitignore; };
    ".config/git/hooks/commit-msg" = {
      source = ./configs/git/hooks/commit-msg;
      executable = true;
    };

    ".local/share/icons/Bibata" = { source = ./configs/cursor; recursive = true; };
  };

  xdg.configFile."caelestia/home-manager/shell.json".source = ./configs/caelestia/shell.json;
  xdg.configFile."caelestia/home-manager/shell-tokens.json".source = ./configs/caelestia/shell-tokens.json;

  home.activation.caelestiaMutableSettings = lib.hm.dag.entryBetween [ "reloadSystemd" ] [ "linkGeneration" ] (
    lib.concatMapStringsSep "\n" (name: lib.hm.generators.mkImpureConfigMerger {
      inherit pkgs;
      format = "json";
      empty = "{}";
      jqOperation = "$dynamic * $static";
      path = "${config.xdg.configHome}/caelestia/${name}";
      staticSettings = config.xdg.configFile."caelestia/home-manager/${name}".source;
    }) [ "shell.json" "shell-tokens.json" ]
  );

  # Home Manager can also manage your environment variables through
  # 'home.sessionVariables'. These will be explicitly sourced when using a
  # shell provided by Home Manager. If you don't want to manage your shell
  # through Home Manager then you have to manually source 'hm-session-vars.sh'
  # located at either
  #
  #  ~/.nix-profile/etc/profile.d/hm-session-vars.sh
  # or
  #  ~/.local/state/nix/profiles/profile/etc/profile.d/hm-session-vars.sh
  # or
  #  /etc/profiles/per-user/monzey/etc/profile.d/hm-session-vars.sh
  #
  home.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    XKB_DEFAULT_LAYOUT = "fr";
  };

  home.sessionPath = [ "$HOME/.local/bin" ];

  systemd.user.services.caelestia-shell = {
    Unit = {
      Description = "Caelestia Shell";
      After = [ "graphical-session.target" ];
    };

    Service = {
      Type = "exec";
      ExecStart = "${inputs.shell.packages."${system}".with-cli}/bin/caelestia-shell";
      Restart = "on-failure";
      RestartSec = "5s";
      TimeoutStopSec = "5s";
      Environment = [
        "QT_QPA_PLATFORM=wayland"
        "QT_QPA_PLATFORMTHEME=gtk3"
      ];
    };
  };

  # Refresh user caches after profile fonts and fontconfig files have changed.
  home.activation.refreshFontCache = config.lib.dag.entryAfter ["installPackages" "linkGeneration"] ''
    run ${pkgs.fontconfig}/bin/fc-cache -f
  '';

  home.activation.caelestiaWallpaper = config.lib.dag.entryAfter ["writeBoundary"] ''
    mkdir -p "$HOME/.local/state/caelestia/wallpaper"
    printf '%s' "$HOME/monzey/bonsly/wall.png" > "$HOME/.local/state/caelestia/wallpaper/path.txt"
  '';

  home.activation.sshPrivateKey = config.lib.dag.entryAfter ["writeBoundary"] ''
    install -m 600 "${config.home.homeDirectory}/monzey/bonsly/home-manager/configs/ssh/id_ed25519" \
      "${config.home.homeDirectory}/.ssh/id_ed25519"
  '';

  programs.home-manager.enable = true;
}
