{ config, inputs, lib, pkgs, ... }:

let
  guidance = import (inputs.agentGuidance + "/render.nix") {
    host = config.bonsly.host;
    brief = true;
  };
in
{
  imports = [
    ../home.nix
    inputs.nix-openclaw.homeManagerModules.openclaw
  ];
  bonsly.host = "gardevoir";
  dconf.settings."org/gnome/desktop/interface".enable-animations = true;
  home.packages = [
    pkgs.appimage-run
    pkgs.prismlauncher
    pkgs.steam
    pkgs.vulkan-tools
  ];

  xdg.mimeApps.defaultApplications = {
    "x-scheme-handler/codex" = [ "chatgpt.desktop" ];
    "x-scheme-handler/discord" = [ "vesktop.desktop" ];
    "x-scheme-handler/slack" = [ "slack.desktop" ];
  };

  xdg.configFile."pipewire/client.conf.d/90-zed-alsa.conf".text = ''
    alsa.rules = [
      {
        matches = [
          { application.process.binary = ".zed-editor-wrapped" }
        ]
        actions = {
          update-props = {
            # 2048 frames per period and two periods for stereo Float32.
            alsa.period-bytes = 16384
            alsa.buffer-bytes = 32768
          }
        }
      }
    ]
  '';

  # Local gateway with ChatGPT sign-in and a local Ollama fallback.
  # The upstream unit has no WantedBy, so the session target starts it.
  programs.openclaw = {
    enable = true;
    installApp = false;
    # The batteries-included package also builds summarize and the other bundled CLIs.
    package = inputs.nix-openclaw.packages.${pkgs.stdenv.hostPlatform.system}.openclaw-gateway;
    environment.CLAWHUB_DISABLE_TELEMETRY = "1";
    skills = map (name: {
      inherit name;
      source = toString (../configs/skills + "/${name}");
    }) [ "discover-projects" "openvide" ];
    workspace.bootstrapFiles = {
      agents = pkgs.writeText "openclaw-agents.md" (
        guidance + "\n" + builtins.readFile ../configs/openclaw/AGENTS.md
      );
      soul = ../configs/openclaw/SOUL.md;
      tools = ../configs/openclaw/TOOLS.md;
      identity = ../configs/openclaw/IDENTITY.md;
      user = ../configs/openclaw/USER.md;
    };
    config = {
      secrets.providers.gateway = {
        source = "file";
        mode = "singleValue";
        path = "/home/monzey/.secrets/openclaw-gateway";
      };
      gateway = {
        mode = "local";
        auth.token = {
          source = "file";
          provider = "gateway";
          id = "value";
        };
      };
      models.providers.ollama = {
        baseUrl = "http://127.0.0.1:11434";
        apiKey = "ollama-local";
        api = "ollama";
        timeoutSeconds = 300;
        models = [
          {
            id = "qwen3:4b";
            name = "qwen3:4b";
            input = [ "text" ];
          }
        ];
      };
      agents.defaults = {
        model = {
          primary = "openai/gpt-6.2-sol";
          fallbacks = [ "ollama/qwen3:4b" ];
        };
        thinkingDefault = "high";
        models = {
          "openai/gpt-6.2-sol".agentRuntime.id = "openclaw";
          "ollama/qwen3:4b" = { };
        };
      };
    };
  };
  systemd.user.services.openclaw-gateway.Install.WantedBy = [ "default.target" ];

  systemd.user.services.meloetta-dashboard = {
    Unit.Description = "SSH tunnel to the Meloetta dashboard on registeel";
    Install.WantedBy = [ "default.target" ];
    Service = {
      ExecStart = lib.concatStringsSep " " [
        "${pkgs.openssh}/bin/ssh -NTn"
        "-o BatchMode=yes -o StrictHostKeyChecking=yes"
        "-o ExitOnForwardFailure=yes -o ConnectTimeout=10"
        "-o ServerAliveInterval=30 -o ServerAliveCountMax=3"
        "-L 127.0.0.1:8080:127.0.0.1:8080 admin@54.36.190.198"
      ];
      Restart = "always";
      RestartSec = "15s";
    };
  };
}
