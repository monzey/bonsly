{
  imports = [
    ../../modules/server.nix
    ../../modules/agents-host.nix
  ];

  networking.hostName = "registeel";
}
