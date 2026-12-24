{ lib, pkgs, ... }:

let
  grok = pkgs.callPackage ../../packages/grok.nix { };
in
{
  nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) [
    "n8n"
  ];

  users.groups.n8n = { };
  users.users.n8n = {
    isSystemUser = true;
    group = "n8n";
    home = "/var/lib/n8n";
    createHome = false;
  };

  services.n8n = {
    enable = true;
    openFirewall = false;
    environment = {
      GENERIC_TIMEZONE = "Europe/Paris";
      TZ = "Europe/Paris";
      N8N_LISTEN_ADDRESS = "127.0.0.1";
      N8N_PORT = 5678;
      N8N_PROXY_HOPS = 1;
      # n8n 2.x disables Execute Command by default; re-enable it for the
      # local `grok` CLI while keeping Local File Trigger disabled.
      NODES_EXCLUDE = builtins.toJSON [ "n8n-nodes-base.localFileTrigger" ];
    };
  };

  systemd.services.n8n = {
    path = [
      grok
      pkgs.bash
      pkgs.coreutils
      pkgs.nodejs_22
    ];
    serviceConfig = {
      DynamicUser = lib.mkForce false;
      User = "n8n";
      Group = "n8n";
      StateDirectoryMode = "0700";
    };
  };

  systemd.services.n8n-tailscale-serve = {
    description = "Expose n8n over Tailscale HTTPS (port 8443)";
    after = [ "tailscaled.service" "n8n.service" ];
    wants = [ "tailscaled.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.tailscale}/bin/tailscale serve --https=8443 --yes http://127.0.0.1:5678";
      Restart = "on-failure";
      RestartSec = 5;
    };
  };
}
