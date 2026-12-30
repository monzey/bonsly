{ lib, pkgs, ... }:

{
  imports = [
    ../home.nix
    ../modules/openclaw-node.nix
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

  systemd.user.services.app-vesktop = {
    Unit = {
      Description = "Vesktop";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "exec";
      ExecStart = lib.getExe pkgs.vesktop;
      Slice = "app.slice";
    };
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
