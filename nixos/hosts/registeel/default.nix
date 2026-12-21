{
  imports = [
    ../../modules/server.nix
    ../../modules/tailscale.nix
    ../../modules/agents-host.nix
  ];

  networking.hostName = "registeel";
  bonsly.server.allowTailscaleSsh = true;
  bonsly.comin = {
    enable = true;
    operation = "switch";
  };
}
