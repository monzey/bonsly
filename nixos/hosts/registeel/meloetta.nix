{ pkgs, ... }:

let
  checkout = "/srv/meloetta";
  bonsly = "/srv/bonsly";
  # Root-only token files provisioned by hand: github-tracker, github-publish.
  # Creating `enabled` here allows the service to start.
  secrets = "/var/lib/meloetta-secrets";
  codex = pkgs.callPackage ../../packages/codex.nix { };
in
{
  imports = [ ../../modules/meloetta.nix ];

  services.meloetta = {
    enable = true;
    # package comes from the private meloetta flake input (see nixos/flake.nix).
    runtimePackages = [
      codex
      pkgs.bubblewrap
      pkgs.devenv
      pkgs.nix
      pkgs.python3
      pkgs.ripgrep
    ];
    workingDirectory = checkout;
    trackerTokenFile = "${secrets}/github-tracker";
    publishTokenFile = "${secrets}/github-publish";
    port = 8080;
    maxConcurrentAgents = 2;
    workflows = {
      bonsly = {
        workflowFile = "${bonsly}/WORKFLOW.md";
        workspaceRoot = "/tmp/meloetta-workspaces-bonsly";
      };
      meloetta = {
        workflowFile = "${checkout}/WORKFLOW.md";
        workspaceRoot = "/tmp/meloetta-workspaces-monzey";
      };
    };
    sources = {
      bonsly = {
        url = "https://github.com/monzey/bonsly.git";
        path = bonsly;
        branch = "master";
      };
      meloetta = {
        url = "https://github.com/monzey/meloetta.git";
        path = checkout;
        branch = "main";
      };
    };
  };

  systemd.services.meloetta.unitConfig.ConditionPathExists = "${secrets}/enabled";

  systemd.tmpfiles.rules = [
    "d ${secrets} 0700 root root -"
  ];

  # For `sudo -u meloetta -H codex login --device-auth` and manual checks.
  environment.systemPackages = [ codex pkgs.git ];
}
