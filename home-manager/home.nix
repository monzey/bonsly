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
    inputs.greninja.homeModules.default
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
    swaybg
    hyprlock
    (pkgs.writeShellScriptBin "greninja-osd" ''
      set -euo pipefail
      case "''${1:-}" in
        vol-up)
          wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+
          ;;
        vol-down)
          wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-
          ;;
        vol-mute)
          wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
          ;;
        bright-up)
          brightnessctl s 10%+ >/dev/null
          pct="$(brightnessctl -m | cut -d, -f4 | tr -d '%')"
          exec greninja osd --kind brightness --value "''${pct:-50}"
          ;;
        bright-down)
          brightnessctl s 10%- >/dev/null
          pct="$(brightnessctl -m | cut -d, -f4 | tr -d '%')"
          exec greninja osd --kind brightness --value "''${pct:-50}"
          ;;
        *)
          exit 1
          ;;
      esac
      info="$(wpctl get-volume @DEFAULT_AUDIO_SINK@)"
      vol="$(awk '{printf "%d", $2 * 100 + 0.5}' <<<"$info")"
      if grep -q MUTED <<<"$info"; then
        exec greninja osd --kind volume --value "$vol" --muted
      else
        exec greninja osd --kind volume --value "$vol"
      fi
    '')
    (pkgs.writeShellScriptBin "greninja-workspace-create" ''
      set -euo pipefail
      spec="$(jq -nc '{
        id: "workspace-create",
        eyebrow: "HYPRLAND // NOUVEL ESPACE",
        title_main: "Créer un",
        title_accent: "Espace",
        placeholder: "Nom du nouvel espace (Entrée pour créer)…",
        unit_singular: "espace",
        unit_plural: "espaces",
        cta_label: "Créer",
        cta_busy: "Création…",
        empty_title: "Tapez un nom puis Entrée",
        allow_custom_input: true,
        items: []
      }')"
      res="$(greninja picker --spec "$spec")"
      name="$(jq -r '.selected // empty' <<<"$res")"
      [[ -n "$name" ]] || exit 0
      exec hyprctl dispatch "hl.dsp.focus({ workspace = \"name:$name\" })"
    '')
    (pkgs.writeShellScriptBin "greninja-openvide" ''
      set -euo pipefail
      pick() {
        local res
        res="$(greninja picker --spec "$1")"
        jq -r '.selected // empty' <<<"$res"
      }
      pick_agent() {
        pick "$(jq -nc '{
          id: "openvide-agent",
          eyebrow: "OPENVIDE // AGENT",
          title_main: "Choisir un",
          title_accent: "Agent",
          placeholder: "Filtrer un agent…",
          unit_singular: "agent",
          unit_plural: "agents",
          cta_label: "Lancer",
          cta_busy: "Lancement…",
          items: [
            {id:"agy", title:"Antigravity (agy)", subtitle:"Agent CLI Google Antigravity", badge:"AGENT", group:"agents", icon:"terminal", meta:"agy"},
            {id:"claude", title:"Claude Code", subtitle:"Agent CLI Anthropic", badge:"AGENT", group:"agents", icon:"terminal", meta:"claude"},
            {id:"codex", title:"Codex", subtitle:"Agent CLI OpenAI", badge:"AGENT", group:"agents", icon:"terminal", meta:"codex"},
            {id:"opencode", title:"OpenCode", subtitle:"Agent CLI OpenCode", badge:"AGENT", group:"agents", icon:"terminal", meta:"opencode"},
            {id:"grok", title:"Grok", subtitle:"Agent CLI xAI", badge:"AGENT", group:"agents", icon:"terminal", meta:"grok"},
            {id:"copilot", title:"Copilot", subtitle:"Agent CLI GitHub", badge:"AGENT", group:"agents", icon:"terminal", meta:"copilot"}
          ]
        }')"
      }
      case "''${1:-open}" in
        switch)
          sets_json="$(openvide --list-sets 2>/dev/null || echo '[]')"
          spec="$(jq -nc --argjson list "$sets_json" '{
            id: "openvide-sets",
            eyebrow: "OPENVIDE // SETS ACTIFS",
            title_main: "Openvide",
            title_accent: "Sets",
            placeholder: "Basculer sur un set…",
            unit_singular: "set",
            unit_plural: "sets",
            cta_label: "Basculer",
            cta_busy: "Bascule…",
            empty_title: "Aucun set actif",
            items: ($list | map({id:.value, title:.label, subtitle:"Set Openvide actif", badge:"SET", group:"sets", icon:"folder-git-2", meta:.value, live:true}))
          }')"
          sel="$(pick "$spec")"
          [[ -n "$sel" ]] || exit 0
          exec openvide --switch-set "$sel"
          ;;
        open)
          proj_json="$(openvide --list-projects 2>/dev/null || echo '[]')"
          spec="$(jq -nc --argjson list "$proj_json" '{
            id: "openvide-projects",
            eyebrow: "OPENVIDE // PROJETS",
            title_main: "Ouvrir un",
            title_accent: "Projet",
            placeholder: "Rechercher un dépôt ou créer un worktree…",
            unit_singular: "projet",
            unit_plural: "projets",
            cta_label: "Ouvrir",
            cta_busy: "Ouverture…",
            items: ($list | map({
              id: .value,
              title: (if .value == "__new_worktree__" then "+ Nouveau worktree" else .label end),
              subtitle: (if .value == "__new_worktree__" then "Créer un worktree isolé depuis un dépôt existant" else ("~/" + .value) end),
              badge: (if .value == "__new_worktree__" then "ACTION" else "REPO" end),
              group: (if .value == "__new_worktree__" then "actions" else "repos" end),
              icon: (if .value == "__new_worktree__" then "git-branch" else "folder-git-2" end),
              meta: .value
            }))
          }')"
          sel="$(pick "$spec")"
          [[ -n "$sel" ]] || exit 0
          if [[ "$sel" == "__new_worktree__" ]]; then
            repos_json="$(openvide --list-repos 2>/dev/null || echo '[]')"
            repo="$(pick "$(jq -nc --argjson list "$repos_json" '{
              id: "openvide-repos",
              eyebrow: "OPENVIDE // WORKTREE (1/3)",
              title_main: "Dépôt",
              title_accent: "Source",
              placeholder: "Choisir le dépôt…",
              cta_label: "Suivant",
              items: ($list | map({id:.value, title:.label, subtitle:("~/" + .value), badge:"REPO", group:"repos", icon:"folder-git-2", meta:.value}))
            }')")"
            [[ -n "$repo" ]] || exit 0
            branches_json="$(openvide --list-branches "$repo" 2>/dev/null || echo '[]')"
            branch="$(pick "$(jq -nc --argjson list "$branches_json" --arg repo "$repo" '{
              id: "openvide-branches",
              eyebrow: "OPENVIDE // WORKTREE (2/3)",
              title_main: "Branche",
              title_accent: "de base",
              placeholder: ("Branche dans " + $repo + "…"),
              cta_label: "Suivant",
              items: ($list | map({id:.value, title:.label, subtitle:$repo, badge:"BRANCH", group:"branches", icon:"git-branch", meta:.value}))
            }')")"
            [[ -n "$branch" ]] || exit 0
            wt_name="$(pick "$(jq -nc --arg repo "$repo" --arg branch "$branch" '{
              id: "openvide-wt-name",
              eyebrow: "OPENVIDE // WORKTREE (3/3)",
              title_main: "Nom du",
              title_accent: "Worktree",
              placeholder: ("Nom (ex: fix-auth) depuis " + $branch + "…"),
              cta_label: "Créer",
              empty_title: "Tapez le nom du worktree puis Entrée",
              allow_custom_input: true,
              items: []
            }')")"
            [[ -n "$wt_name" ]] || exit 0
            agent="$(pick_agent)"
            [[ -n "$agent" ]] || exit 0
            exec openvide --create-worktree "$repo" "$wt_name" "$wt_name" "$branch" "$agent"
          else
            agent="$(pick_agent)"
            [[ -n "$agent" ]] || exit 0
            exec openvide --open-project "$sel" "$agent"
          fi
          ;;
        *)
          exit 1
          ;;
      esac
    '')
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

  systemd.user.services.caelestia-shell = lib.mkIf (config.bonsly.shell == "caelestia") {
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

  systemd.user.services.greninja = lib.mkIf (config.bonsly.shell == "greninja") {
    Unit = {
      Description = "Greninja Wayland Shell";
      After = [ "graphical-session.target" ];
    };

    Service = {
      Type = "exec";
      ExecStart = "${inputs.greninja.packages.${system}.default}/bin/greninja";
      Restart = "on-failure";
      RestartSec = "2s";
      TimeoutStopSec = "5s";
    };
  };

  systemd.user.services.greninja-wallpaper = lib.mkIf (config.bonsly.shell == "greninja") {
    Unit = {
      Description = "Greninja Wallpaper (swaybg)";
      After = [ "graphical-session.target" ];
    };

    Service = {
      Type = "exec";
      ExecStart = "${pkgs.swaybg}/bin/swaybg -i ${inputs.greninja}/docs/design/ligne-de-nuit/assets/city.png -m fill";
      Restart = "on-failure";
      RestartSec = "2s";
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
    key="${config.home.homeDirectory}/monzey/bonsly/home-manager/configs/ssh/id_ed25519"
    if [ -f "$key" ]; then
      mkdir -p -m 700 "${config.home.homeDirectory}/.ssh"
      install -m 600 "$key" "${config.home.homeDirectory}/.ssh/id_ed25519"
    fi
  '';

  programs.home-manager.enable = true;
}
