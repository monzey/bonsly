{
  imports = [
    ../../modules/server.nix
    ../../modules/meloetta.nix
    ./meloetta.nix
  ];

  networking.hostName = "registeel";
}
