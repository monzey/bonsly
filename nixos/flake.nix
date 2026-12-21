{
  description = "Bonsly NixOS hosts";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    neovim-nightly-overlay.url = "github:nix-community/neovim-nightly-overlay";
    # Private: CI replaces it with nixos/tests/meloetta-stub.
    meloetta.url = "git+ssh://git@github.com/monzey/meloetta.git?ref=refs/tags/v0.0.2";
    # Private: CI replaces it with nixos/tests/private-stub.
    bonsly-private.url = "git+ssh://git@github.com/monzey/bonsly-private.git";
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, meloetta, bonsly-private, sops-nix, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      mkHost = host: nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          ./hosts/${host}
          sops-nix.nixosModules.sops
          bonsly-private.nixosModules.common
          bonsly-private.nixosModules.${host}
        ];
      };
      # Disko pin from the nixos-anywhere flake lock. Import the module with Bonsly's nixpkgs.
      diskoSource = builtins.fetchTarball {
        url = "https://github.com/nix-community/disko/archive/725ea35e410ad83be4931d1bff7e090eacaf3563.tar.gz";
        sha256 = "sha256-uZkBR7yHdIKUFB5SZdfgh1qkGfI3XmYmI/lTiquxbck=";
      };
      registeel = nixpkgs.lib.nixosSystem {
        modules = [
          ./hosts/registeel
          ./hosts/registeel/meloetta.nix
          ./hosts/registeel/vps.nix
          (diskoSource + "/module.nix")
          sops-nix.nixosModules.sops
          bonsly-private.nixosModules.registeel
          ({ pkgs, ... }: {
            services.meloetta.package = meloetta.packages.${pkgs.stdenv.hostPlatform.system}.default;
          })
        ];
      };
      registeelTest = registeel.extendModules {
        modules = [ ({ lib, ... }: {
          bonsly.server = {
            adminAddress = lib.mkForce "192.0.2.10";
            adminKeys = lib.mkForce [
              (import "${pkgs.path}/nixos/tests/ssh-keys.nix" pkgs).snakeOilEd25519PublicKey
            ];
          };
        }) ];
      };
    in {
      nixosConfigurations = {
        muk = mkHost "muk";
        gardevoir = mkHost "gardevoir";
        inherit registeel;
      };
      nixosModules = {
        server = ./modules/server.nix;
        meloetta = ./modules/meloetta.nix;
        tailscale = ./modules/tailscale.nix;
      };
      checks.${system} = {
        server = pkgs.testers.runNixOSTest ./tests/server.nix;
        meloetta = pkgs.testers.runNixOSTest ./tests/meloetta.nix;
        registeel = registeelTest.config.system.build.toplevel;
        registeel-disko = registeelTest.config.system.build.diskoScript;
        registeel-install = registeelTest.config.system.build.installTest;
      };
    };
}
