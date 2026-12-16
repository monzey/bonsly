{ host }:
let
  notes = {
    muk = ''
      ## Cet hôte

      Cette machine est `muk`, le poste de développement (Intel). NixOS, Home Manager, Hyprland et Caelestia. Profils `nixos/hosts/muk/`, `home-manager/hosts/muk.nix`, écrans `home-manager/configs/hyprland/hosts/muk.lua`.
    '';
    gardevoir = ''
      ## Cet hôte

      Cette machine est `gardevoir`, le poste personnel (AMD et NVIDIA). NixOS, Home Manager, Hyprland et Caelestia. Profils `nixos/hosts/gardevoir/`, `home-manager/hosts/gardevoir.nix`, écrans `home-manager/configs/hyprland/hosts/gardevoir.lua`.
    '';
    registeel = ''
      ## Cet hôte

      Cette machine est `registeel`, le VPS. NixOS serveur, compte `admin`. Profil `nixos/hosts/registeel/`.
    '';
  };
in
builtins.readFile ./AGENTS.md + "\n" + (notes.${host} or (throw "Unknown Bonsly host: ${host}"))
