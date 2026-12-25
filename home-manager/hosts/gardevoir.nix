{ lib, pkgs, ... }:

{
  imports = [ ../home.nix ];
  bonsly.host = "gardevoir";
  bonsly.shell = "greninja";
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

  xdg.configFile."caelestia/home-manager/shell.json".source = lib.mkForce (
    pkgs.writeText "caelestia-gardevoir-shell.json" (builtins.toJSON (
      lib.recursiveUpdate
        (builtins.fromJSON (builtins.readFile ../configs/caelestia/shell.json))
        {
          general.idle = {
            lockBeforeSleep = false;
            timeouts = [
              { timeout = 300; idleAction = "dpms off"; returnAction = "dpms on"; }
              { timeout = 600; idleAction = [ "suspendThenHibernate" ]; }
            ];
          };
        }
    ))
  );
}
