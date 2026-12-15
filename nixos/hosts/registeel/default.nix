{
  imports = [
    ../../modules/server.nix
    ../../modules/meloetta.nix
  ];

  networking.hostName = "registeel";
}
