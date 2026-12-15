# Socle serveur NixOS

Le flake `nixos/` expose `nixosModules.server`. Un profil serveur l’importe
avec ses propres réglages de démarrage, de stockage et de réseau. Le profil
fournit les deux options suivantes.

- `bonsly.server.adminAddresses` contient une ou plusieurs adresses IP source
  vues par le serveur. Chaque entrée est une adresse individuelle, sans
  préfixe CIDR. La liste peut mélanger IPv4 et IPv6, par exemple
  `[ "192.0.2.10" "2001:db8::10" ]`. Quand cette liste est omise,
  `bonsly.server.adminAddress` permet toujours de fournir une seule adresse.
- `bonsly.server.adminKeys` contient les clés publiques SSH du compte `admin`.

Le pare-feu nftables autorise ces sources sur les ports TCP déclarés dans
`services.openssh.ports`. Les autres services qui ont besoin de connexions
entrantes déclarent leurs propres ouvertures. SSH exige une clé publique
et interdit la connexion directe de `root`. Les comptes
`admin` et `root` ont un mot de passe verrouillé. Le compte `admin` dispose
de `sudo` sans mot de passe.

## Profil `registeel`

Le module [`nixos/hosts/registeel/default.nix`](../nixos/hosts/registeel/default.nix)
déclare le nom d’hôte et importe le socle serveur. Le ticket #7 ajoutera la
sortie `nixosConfigurations.registeel` et les paramètres du VPS, dont le chargeur
d’amorçage, le disque, le réseau et `system.stateVersion`. La configuration de
production renseignera `bonsly.server.adminAddresses` et les clés publiques SSH
de `gardevoir` et de `muk` dans `bonsly.server.adminKeys`, d’après les relevés
du ticket #2.

Le [guide d’exploitation de `registeel`](registeel.md) couvre l’installation,
le déploiement, la recette, le retour arrière et la restauration.

## Vérification

Depuis la racine de Bonsly, avec Nix et les flakes disponibles, lancer les
contrôles suivants.

```sh
./scripts/check.sh --server-vm
./scripts/check.sh --nix --stub-meloetta
```

Le premier contrôle démarre deux clients (`gardevoir` et `muk`) et le profil
`registeel` sous QEMU sur `x86_64-linux`. Il utilise des adresses de test et
deux paires de clés publiées par Nixpkgs. Le contrôle vérifie le nom d’hôte
`registeel`, la connexion SSH de `admin` et l’accès à `sudo` depuis chaque
client, ainsi que le refus de `root` et du mot de passe. Il teste les sources
autorisées et bloquées en IPv4 et IPv6 et l’accès limité au port OpenSSH
configuré. Il vérifie aussi la reconnexion après une activation d’essai, le
retour en direct à la configuration de démarrage et le redémarrage après un
essai sans persistance. QEMU peut émuler les VM sans KVM.

Le second contrôle évalue les configurations NixOS et Home Manager de
`muk` et `gardevoir`. Les deux contrôles tournent dans la CI Bonsly et
s’exécutent sans compte fournisseur, sans clé personnelle et sans activation
sur la machine qui lance le test.
