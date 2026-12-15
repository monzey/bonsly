# Socle serveur NixOS

Le flake `nixos/` expose `nixosModules.server`. Un profil serveur l’importe
avec ses propres réglages de démarrage, de stockage et de réseau. Le profil
fournit les deux options suivantes.

- `bonsly.server.adminAddress` désigne l’adresse IP source vue par le serveur,
  par exemple `192.0.2.10` ou `2001:db8::10`.
- `bonsly.server.adminKeys` contient les clés publiques SSH du compte `admin`.

Le pare-feu nftables autorise SSH depuis cette seule adresse. Les services qui
ont besoin de connexions entrantes déclarent leurs propres ouvertures. SSH exige
une clé publique et interdit la connexion directe de `root`. Les comptes
`admin` et `root` ont un mot de passe verrouillé. Le compte `admin` dispose
de `sudo` sans mot de passe.

## Profil `registeel`

Le module [`nixos/hosts/registeel/default.nix`](../nixos/hosts/registeel/default.nix)
déclare le nom d’hôte et importe le socle serveur. Le ticket #7 ajoutera la
sortie `nixosConfigurations.registeel` et les paramètres du VPS, dont le chargeur
d’amorçage, le disque, le réseau et `system.stateVersion`. La configuration de
production fournira l’adresse source autorisée via `bonsly.server.adminAddress`
et les clés publiques SSH de `gardevoir` et de `muk` dans la liste
`bonsly.server.adminKeys`.

Le [guide d’exploitation de `registeel`](registeel.md) couvre l’installation,
le déploiement, la recette, le retour arrière et la restauration.

## Vérification

Depuis la racine de Bonsly, avec Nix et les flakes disponibles, lancer les
contrôles suivants.

```sh
./scripts/check.sh --server-vm
./scripts/check.sh --nix --stub-meloetta
```

Le premier contrôle démarre un client et le profil `registeel` sous QEMU sur
`x86_64-linux`. Les adresses, la paire de clés de test publiée par Nixpkgs et
la valeur de `system.stateVersion` sont propres au test. Le contrôle vérifie
le nom d’hôte `registeel`, la connexion SSH de `admin`, l’accès à `sudo`, le
refus de `root` et du mot de passe, ainsi que le filtrage par adresse source et
par port. Il vérifie aussi la reconnexion après une activation d’essai, le
retour en direct à la configuration de démarrage et le redémarrage après un
essai sans persistance. QEMU peut émuler les VM sans KVM.

Le second contrôle évalue les configurations NixOS et Home Manager de
`muk` et `gardevoir`. Les deux contrôles tournent dans la CI Bonsly et
s’exécutent sans compte fournisseur, sans clé personnelle et sans activation
sur la machine qui lance le test.
