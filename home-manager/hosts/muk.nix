{ lib, pkgs, ... }:

{
  imports = [ ../home.nix ];
  bonsly.host = "muk";
  home.packages = [ pkgs.snyk ];

  xdg.configFile."caelestia/home-manager/shell.json".source = lib.mkForce (
    pkgs.writeText "caelestia-muk-shell.json" (builtins.toJSON (
      lib.recursiveUpdate
        (builtins.fromJSON (builtins.readFile ../configs/caelestia/shell.json))
        {
          general.idle.timeouts = [
            { timeout = 180; idleAction = "lock"; }
            { timeout = 300; idleAction = "dpms off"; returnAction = "dpms on"; }
          ];
        }
    ))
  );
  home.file.".config/hypr/hypridle.conf".source = lib.mkForce (
    pkgs.writeText "hypridle-muk.conf" (builtins.replaceStrings
      [ "listener {\n    timeout = 1800                                # 30min\n    on-timeout = systemctl suspend                # suspend pc\n}\n" ]
      [ "" ]
      (builtins.readFile ../configs/hyprland/hypridle.conf))
  );

  home.file.".config/gh-dash/config.yml" = {
    source = ../configs/gh-dash/config.yml;
    force = true;
  };

  xdg.mimeApps = {
    defaultApplications = {
      "x-scheme-handler/msteams" = [ "teams-for-linux.desktop" ];
      "x-scheme-handler/figma" = [ "figma-linux.desktop" ];
      "x-scheme-handler/slack" = [ "slack.desktop" ];
      "x-scheme-handler/discord" = [ "vesktop.desktop" ];
      "x-scheme-handler/claude-cli" = [ "claude-code-url-handler.desktop" ];
      "x-scheme-handler/codex" = [ "chatgpt.desktop" ];
    } // lib.genAttrs [
      "x-scheme-handler/chrome"
      "application/xhtml+xml"
      "application/x-extension-htm"
      "application/x-extension-html"
      "application/x-extension-shtml"
      "application/x-extension-xhtml"
      "application/x-extension-xht"
    ] (_: [ "firefox-default.desktop" ]);
    associations.added = lib.genAttrs [
      "x-scheme-handler/http"
      "x-scheme-handler/https"
      "x-scheme-handler/chrome"
      "text/html"
      "application/xhtml+xml"
      "application/x-extension-htm"
      "application/x-extension-html"
      "application/x-extension-shtml"
      "application/x-extension-xhtml"
      "application/x-extension-xht"
    ] (_: [ "firefox-default.desktop" ]);
  };
}
