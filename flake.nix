{
  description = "Bonsly NixOS and Home Manager configurations";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixos-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    neovim-nightly-overlay.url = "github:nix-community/neovim-nightly-overlay";
    # Pin GitHub CLI to 2.93.0.
    gh-nixpkgs.url = "github:NixOS/nixpkgs/331800de5053fcebacf6813adb5db9c9dca22a0c";
    mcp-hub.url = "github:ravitemer/mcp-hub";
    smeargle = {
      url = "github:monzey/smeargle";
      inputs.nixpkgs.follows = "nixos-unstable";
    };
    greninja = {
      url = "github:monzey/greninja";
      inputs.nixpkgs.follows = "nixos-unstable";
    };
    # Pinned. The weekly lock update does not follow this input's nixpkgs.
    nix-openclaw.url = "github:openclaw/nix-openclaw";
    # Private: CI replaces it with nixos/tests/meloetta-stub.
    meloetta.url = "github:monzey/meloetta?ref=refs/tags/v0.0.10";
    # Private: CI replaces it with nixos/tests/private-stub.
    bonsly-private.url = "github:monzey/bonsly-private";
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    comin = {
      url = "github:nlewo/comin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    agentGuidance = {
      url = "path:./nixos/modules/agents";
      flake = false;
    };
    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixos-unstable";
    };
  };

  outputs = { nixpkgs, nixos-unstable, home-manager, meloetta, bonsly-private, sops-nix, comin, ... }@inputs:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      unstablePkgs = import nixos-unstable {
        inherit system;
        config.allowUnfree = true;
      };
      hmModulesFor = host: [
        ./home-manager/hosts/${host}.nix
        bonsly-private.homeModules.common
        bonsly-private.homeModules.${host}
      ];
      mkHome = host: home-manager.lib.homeManagerConfiguration {
        pkgs = unstablePkgs;
        extraSpecialArgs = {
          inherit system inputs unstablePkgs;
        };
        modules = hmModulesFor host;
      };
      mkHost = host: nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          ./nixos/hosts/${host}
          sops-nix.nixosModules.sops
          comin.nixosModules.comin
          ./nixos/modules/comin.nix
          bonsly-private.nixosModules.common
          bonsly-private.nixosModules.${host}
          {
            services.comin.package = comin.packages.${system}.default;
            # Activate the standalone Home Manager generation on NixOS switch/boot
            # so comin deploys both NixOS (stable) and Home Manager (unstable).
            # Do not set XDG_RUNTIME_DIR or DBUS_SESSION_BUS_ADDRESS. This oneshot
            # runs before the user manager creates /run/user/1000. With the session
            # bus unset, Home Manager wraps dconf in dbus-run-session.
            systemd.services.home-manager-monzey = {
              description = "Home Manager environment for monzey";
              wantedBy = [ "multi-user.target" ];
              after = [ "local-fs.target" "systemd-user-sessions.service" ];
              path = [ pkgs.nix pkgs.coreutils pkgs.systemd pkgs.dbus pkgs.gnugrep pkgs.gnused ];
              serviceConfig = {
                Type = "oneshot";
                User = "monzey";
                Group = "users";
                RemainAfterExit = true;
                Environment = [
                  "HOME=/home/monzey"
                  "USER=monzey"
                ];
                ExecStart = "${(mkHome host).activationPackage}/activate";
              };
            };
          }
        ];
      };
      # Disko pin from the nixos-anywhere flake lock. Import the module with Bonsly's nixpkgs.
      diskoSource = builtins.fetchTarball {
        url = "https://github.com/nix-community/disko/archive/725ea35e410ad83be4931d1bff7e090eacaf3563.tar.gz";
        sha256 = "sha256-uZkBR7yHdIKUFB5SZdfgh1qkGfI3XmYmI/lTiquxbck=";
      };
      registeel = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs unstablePkgs; };
        modules = [
          ./nixos/hosts/registeel
          ./nixos/hosts/registeel/openclaw.nix
          ./nixos/hosts/registeel/meloetta.nix
          ./nixos/hosts/registeel/n8n.nix
          ./nixos/hosts/registeel/vps.nix
          (diskoSource + "/module.nix")
          sops-nix.nixosModules.sops
          comin.nixosModules.comin
          ./nixos/modules/comin.nix
          bonsly-private.nixosModules.registeel
          ({ pkgs, ... }: {
            services.comin.package = comin.packages.${pkgs.stdenv.hostPlatform.system}.default;
            services.meloetta.package = meloetta.packages.${pkgs.stdenv.hostPlatform.system}.default;
          })
        ];
      };
      registeelTest = registeel.extendModules {
        modules = [ ({ lib, ... }: {
          bonsly.server = {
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
      homeConfigurations = {
        "monzey@muk" = mkHome "muk";
        "monzey@gardevoir" = mkHome "gardevoir";
      };
      nixosModules = {
        server = ./nixos/modules/server.nix;
        meloetta = ./nixos/modules/meloetta.nix;
        tailscale = ./nixos/modules/tailscale.nix;
        comin = ./nixos/modules/comin.nix;
      };
      checks.${system} = {
        server = pkgs.testers.runNixOSTest {
          imports = [ ./nixos/tests/server.nix ];
          nodes.server = { lib, ... }: {
            imports = [ comin.nixosModules.comin ./nixos/modules/comin.nix ];
            bonsly.comin.enable = lib.mkForce false;
          };
        };
        meloetta = pkgs.testers.runNixOSTest ./nixos/tests/meloetta.nix;
        registeel = registeelTest.config.system.build.toplevel;
        registeel-disko = registeelTest.config.system.build.diskoScript;
        registeel-install = registeelTest.config.system.build.installTest;
      };
    };
}
