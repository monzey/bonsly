{ host, brief ? false }:
let
  guidance = builtins.readFile ./AGENTS.md;
  common = builtins.head (builtins.split "\n## Façon de travailler\n" guidance);
  notes = {
    muk = ''
      ## Cet hôte

      Cette machine est `muk`, le poste de développement (Intel). NixOS, Home Manager, Hyprland et Greninja. Profils `nixos/hosts/muk/`, `home-manager/hosts/muk.nix`, écrans `home-manager/configs/hyprland/hosts/muk.lua`.
    '';
    gardevoir = ''
      ## Cet hôte

      Cette machine est `gardevoir`, le poste personnel (AMD et NVIDIA). NixOS, Home Manager, Hyprland et Greninja. Profils `nixos/hosts/gardevoir/`, `home-manager/hosts/gardevoir.nix`, écrans `home-manager/configs/hyprland/hosts/gardevoir.lua`.
    '';
    registeel = ''
      ## Cet hôte

      Cette machine est `registeel`, le VPS. NixOS serveur, compte `admin`. Profil `nixos/hosts/registeel/`.
    '';
  };
in
(if brief then common + "\n" else guidance)
+ "\n"
+ (notes.${host} or (throw "Unknown Bonsly host: ${host}"))
