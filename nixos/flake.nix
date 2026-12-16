{
  description = "Bonsly NixOS hosts";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    neovim-nightly-overlay.url = "github:nix-community/neovim-nightly-overlay";
  };

  outputs = { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      mkHost = host: nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [ ./hosts/${host} ];
      };
    in {
      nixosConfigurations = {
        muk = mkHost "muk";
        gardevoir = mkHost "gardevoir";
      };
      nixosModules = {
        server = ./modules/server.nix;
        meloetta = ./modules/meloetta.nix;
      };
      checks.${system} = {
        server = pkgs.testers.runNixOSTest ./tests/server.nix;
        meloetta = pkgs.testers.runNixOSTest ./tests/meloetta.nix;
      };
    };
}
