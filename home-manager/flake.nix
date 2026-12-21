{
  description = "Home Manager configuration of monzey";

  inputs = {
    nixpkgs.follows = "nixos-unstable";
    nixos-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    # Pin GitHub CLI to 2.93.0.
    gh-nixpkgs.url = "github:NixOS/nixpkgs/331800de5053fcebacf6813adb5db9c9dca22a0c";
    mcp-hub.url = "github:ravitemer/mcp-hub";
    meloetta.url = "git+ssh://git@github.com/monzey/meloetta.git";
    # Private: CI replaces it with nixos/tests/private-stub.
    bonsly-private.url = "git+ssh://git@github.com/monzey/bonsly-private.git";
    # The shell's pinned Quickshell 0.3.0 does not build with Qt 6.12.
    shell-nixpkgs.url = "github:nixos/nixpkgs/b51242d7d43689db2f3be91bd05d5b24fbb469c4";
    shell = {
      url = "path:../desktop/caelestia";
      inputs.nixpkgs.follows = "shell-nixpkgs";
    };
    # Shared guidance lives in the NixOS flake so a registeel build with dir=nixos
    # contains it. Same local path pattern as shell.
    agentGuidance = {
      url = "path:../nixos/modules/agents";
      flake = false;
    };
    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, home-manager, nixos-unstable, mcp-hub, shell, bonsly-private, ... }@inputs: 
    let
      system = "x86_64-linux";
      mkHome = host: home-manager.lib.homeManagerConfiguration {
        pkgs = import nixpkgs {
          inherit system;
        };

        extraSpecialArgs = {
          inherit system;
          inherit inputs;
          unstablePkgs = import nixos-unstable {
            inherit system;
            config.allowUnfree = true;
          };
        };

        modules = [
          ./hosts/${host}.nix
          bonsly-private.homeModules.common
          bonsly-private.homeModules.${host}
        ];
      };
    in {
      homeConfigurations = {
        "monzey@muk" = mkHome "muk";
        "monzey@gardevoir" = mkHome "gardevoir";
      };
    };
}
