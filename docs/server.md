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
- `bonsly.server.allowTailscaleSsh` autorise en plus les connexions SSH entrantes
  sur l’interface Tailscale (`services.tailscale.interfaceName`), sans ouvrir
  les autres ports sur cette interface.

Le pare-feu nftables autorise ces sources sur les ports TCP déclarés dans
`services.openssh.ports`. Les autres services qui ont besoin de connexions
entrantes déclarent leurs propres ouvertures. SSH exige une clé publique
et interdit la connexion directe de `root`. Les comptes
`admin` et `root` ont un mot de passe verrouillé. Le compte `admin` dispose
de `sudo` sans mot de passe.

## Profil `registeel`

Le module [`nixos/hosts/registeel/default.nix`](../nixos/hosts/registeel/default.nix)
déclare le nom d’hôte, importe le socle serveur, active Tailscale
([`nixos/modules/tailscale.nix`](../nixos/modules/tailscale.nix)) avec
`bonsly.server.allowTailscaleSsh = true` et installe les instructions
d’agent du compte `admin`. La sortie
`nixosConfigurations.registeel` y ajoute les paramètres matériels et réseau
du VPS OVHcloud. Elle utilise la clé publique de `gardevoir` et exige son
IPv4 source dans `BONSLY_REGISTEEL_ADMIN_ADDRESS` lors du build de production.
Le profil fournit cette seule adresse via `bonsly.server.adminAddress`. La
valeur reste hors du dépôt public, dans `~/.config/home-manager/.env`.
Depuis `gardevoir`, `update -v` la lit et déploie cette configuration.
`install-registeel -i` fait la première installation depuis Debian 13.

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
`muk` et `gardevoir`, puis le profil complet de `registeel` avec une adresse
source et une clé de test. La CI construit aussi ce système et le script
Disko sur `x86_64-linux`.
