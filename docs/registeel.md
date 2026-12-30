# Guide d’exploitation de registeel

Le profil `nixosConfigurations.registeel` installe le [socle NixOS serveur](server.md)
avec OpenSSH, nftables et le compte `admin`. Le [guide Meloetta](meloetta.md)
décrit la mise en service après la validation du socle. L’opérateur réalise
l’installation et la recette en
[#6](https://github.com/monzey/arceus/issues/6).

## VPS OVHcloud

Le profil reprend les [relevés du ticket #2](https://github.com/monzey/arceus/issues/2).

| Point | Configuration |
| --- | --- |
| Système | VPS `x86_64-linux` livré sous Debian 13.8. Première installation NixOS 26.05 (`system.stateVersion = "26.05"`). |
| Amorçage | BIOS avec GRUB sur le disque entier. |
| Stockage | Disque unique de 200 Go, vu sous `/dev/sda` avec une racine Debian ext4 sur `/dev/sda1`. Disko écrit une table GPT avec 1 Mio de type BIOS Boot (`EF02`), puis une racine ext4 `registeel-root` sur le reste du disque. Le relevé confirme que les données du disque peuvent être effacées. |
| Réseau | `ens3` reçoit par DHCP l’IPv4 `54.36.190.198/32` et la passerelle `54.36.188.1`. Le profil utilise les DNS annoncés par DHCP. L’IPv6 statique `2001:41d0:404:200::aaf3/128` utilise `2001:41d0:404:200::1` comme passerelle directement joignable sur le lien (`GatewayOnLink`). |
| Administration | `admin` sur TCP 22, via Tailscale (`tailscale0`). L’installation Debian autorise temporairement l’IPv4 source de `gardevoir` pour inscrire le VPS au tailnet. |

En #6, avant l’installation, ouvrir **Bare Metal Cloud → VPS** dans l’espace
client OVHcloud et sélectionner l’instance de remplacement par son IPv4.
Confirmer l’accès à la **Console KVM** ou au mode rescue depuis les actions
de la vue d’ensemble. Vérifier les règles réseau éventuelles du fournisseur
et prévoir TCP 22 depuis la source IPv4 confirmée pour Debian, l’installateur
et le premier démarrage. Pour quitter le rescue, utiliser le redémarrage normal
dans l’espace client avec l’option rescue décochée. Les noms de périphériques
peuvent changer dans le rescue.
[Mode rescue OVHcloud](https://docs.ovhcloud.com/en/guides/bare-metal-cloud/virtual-private-servers/rescue) · [IPv6 OVHcloud](https://docs.ovhcloud.com/en/guides/bare-metal-cloud/virtual-private-servers/configure-ipv6)

## Construire les artefacts de première installation

Depuis la racine d’une copie Git approuvée de Bonsly, utiliser un constructeur
`x86_64-linux` avec Nix et les flakes activés. Saisir l’IPv4 source de
`gardevoir` relevée en #2. Pour cet amorçage uniquement, fournir une IPv4 unique via
`BONSLY_REGISTEEL_ADMIN_ADDRESS` et `--impure`. Garder la valeur et les
artefacts de production hors du Git public, du cache public et des journaux
partagés. L’adresse figure dans les règles nftables du système construit.

```sh
revision='<SHA Git complet de Bonsly>'
flake="git+file://$(pwd -P)?rev=$revision&dir=nixos"
systeme="$flake#nixosConfigurations.registeel.config.system.build"
printf 'IPv4 source confirmée de gardevoir : ' >&2
IFS= read -r BONSLY_REGISTEEL_ADMIN_ADDRESS
export BONSLY_REGISTEEL_ADMIN_ADDRESS

build_dir=$(mktemp -d) &&
  nix build --impure --no-update-lock-file --out-link "$build_dir/system" \
    --print-out-paths "$systeme.toplevel" &&
  nix build --impure --no-update-lock-file --out-link "$build_dir/disko" \
    --print-out-paths "$systeme.diskoScript"
```

Utiliser un chemin absolu de dépôt sans espaces. Consigner le SHA de Bonsly,
le SHA de `nixos-anywhere` et les chemins store obtenus. Garder les liens
dans `build_dir` jusqu’à la fin de l’installation.

## Installation depuis Debian

Depuis `gardevoir`, dans un checkout Bonsly, avec la clé SSH déjà autorisée
sur le compte `debian` du VPS :

```sh
install-registeel -i "$cle_installation"
```

La commande vérifie Debian 13, construit la configuration avec
`BONSLY_REGISTEEL_ADMIN_ADDRESS`, lance `kexec`, puis attend le mot
`effacer` avant `disko,install,reboot`. Ce mot efface le disque. Le script
reprend les étapes 2, 3 et 5. L’essai en VM (étape 1) et l’identité du disque
sur la console (étape 4) restent manuels.
`BONSLY_REGISTEEL_INSTALL_CONFIRM=effacer` remplace la saisie.

## Première installation

1. Construire les deux artefacts sur le poste de déploiement. Répéter le
   partitionnement et l’amorçage BIOS en VM jetable. Disko substitue les
   disques QEMU au chemin du VPS et le contrôle utilise une identité SSH
   fictive. [Test Disko avec nixos-anywhere](https://nix-community.github.io/nixos-anywhere/quickstart.html)

   ```sh
   nix build --no-update-lock-file --no-link -L "$flake#checks.x86_64-linux.registeel-install"
   ```

2. Depuis `gardevoir`, vérifier l’empreinte SSH de Debian via la KVM, puis
   l’accès `debian` sur IPv4, le résultat `0` de `sudo -n id -u` et la
   concordance de l’adresse source vue par Debian avec la valeur du build.
   Confirmer `uname -m`, l’amorçage BIOS (absence de `/sys/firmware/efi`)
   et l’inventaire des disques avant de démarrer l’installateur. Vérifier
   que Debian dispose de `tar`, `cpio`, `setsid` et de `curl` ou `wget`.
   Utiliser la clé SSH déjà autorisée sur Debian avec `-i` pour retrouver le
   même accès dans la seconde phase.

   ```sh
   vps=54.36.190.198
   cle_installation='<chemin de la clé SSH autorisée sur Debian>'
   ssh -4 -i "$cle_installation" "debian@$vps" \
     'sudo -n id -u && printf "%s\n" "${SSH_CONNECTION%% *}"'
   ```

3. Démarrer l’installateur via `kexec` seul. Si `kexec` échoue ou si
   l’installateur perd la connectivité, reprendre la main via la KVM. Avant
   de poursuivre, confirmer le moyen de démarrer directement un installateur
   NixOS chez OVHcloud et d’y configurer l’accès provisoire `root` par clé.
   La commande de l’étape 5 convient aussi à cet installateur.
   [Options de nixos-anywhere](https://nix-community.github.io/nixos-anywhere/reference.html)

   ```sh
   installer=$(awk -F"'" '/^installer=/{print $2; exit}' home-manager/scripts/install-registeel.sh)
   nix run "$installer" -- --phases kexec --build-on local \
     --store-paths "$build_dir/disko" "$build_dir/system" \
     --target-host "debian@$vps" --ssh-port 22 --post-kexec-ssh-port 22 \
     -i "$cle_installation"
   ```

4. Vérifier l’empreinte SSH de l’installateur via la console et ouvrir une
   session `root` dans l’installateur. Y exécuter les commandes suivantes.
   Comparer le lien et sa cible avec le disque de 200 Go relevé sous Debian.
   Le lien `by-id` ci-dessous est celui déclaré dans
   [`disk.nix`](../nixos/hosts/registeel/disk.nix).
   Vérifier la taille, le modèle et le numéro de série lorsque celui-ci est
   disponible. Confirmer le mode BIOS et l’autorisation d’effacer le disque.
   Suspendre l’installation si le lien manque ou si l’identité du disque
   reste incertaine.

   ```sh
   disque=/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi0-0-0-0
   lsblk -o NAME,PATH,SIZE,MODEL,SERIAL,TYPE,MOUNTPOINTS
   test -b "$disque" && readlink -f "$disque" &&
     lsblk -d -o NAME,PATH,SIZE,MODEL,SERIAL,TYPE "$disque"
   ```

5. Depuis `gardevoir`, passer à `disko,install,reboot` avec les artefacts
   validés. **Cette commande efface le disque sélectionné à l’étape 4.**

   ```sh
   nix run "$installer" -- --phases disko,install,reboot --build-on local \
     --store-paths "$build_dir/disko" "$build_dir/system" \
     --target-host "root@$vps" --ssh-port 22 -i "$cle_installation"
   ```

6. Vérifier la nouvelle empreinte SSH via un canal de confiance avant de
   mettre à jour `known_hosts`. Après un premier démarrage, le rescue peut
   monter la racine installée et lire l’empreinte de la clé publique d’hôte.
   Faire la recette depuis `gardevoir`, retirer les ouvertures temporaires
   et consigner le SHA et la première génération validée. Elle est écrite
   au premier déploiement. La procédure d’essai suivante s’applique aux
   révisions ultérieures.

## Déployer une nouvelle révision

Depuis `gardevoir` ou `muk`, dans un checkout Bonsly, vérifier d’abord
[l’inscription à Tailscale](#tailscale), sa persistance après redémarrage
et l’accès par clé avec `ssh -o BatchMode=yes admin@registeel 'sudo -n id -u'`.
**Le premier essai en mode pur ferme l’accès SSH public.** Garder une session
ouverte et l’accès à la console OVH. Le profil ajoute `admin` à
`nix.settings.trusted-users` pour accepter la copie du store, ce qui équivaut
à un accès root.

```sh
update -v
```

La commande construit `nixos#registeel` localement en mode pur, sans adresse
source, active cette fermeture avec `nixos-rebuild test`, ouvre une nouvelle
connexion SSH non interactive vers `admin@registeel`, puis lance
`nixos-rebuild boot` sur la même fermeture. Si MagicDNS est indisponible,
utiliser `BONSLY_REGISTEEL_TARGET=admin@100.64.0.10 update -v` avec l’adresse
Tailscale réelle. La surcharge change la destination des trois étapes et
n’ouvre aucun port public.
Elle ne redémarre pas le VPS. `test` laisse la génération de démarrage
précédente en place. Si la nouvelle connexion échoue, `boot` n’est pas lancé.
Le système en cours d’exécution est alors déjà le candidat, et un redémarrage
par la console OVH revient à la génération précédente. Une session SSH ouverte
avant la commande peut aussi lancer le [retour arrière](#retour-arrière).

Le poste de déploiement doit pouvoir lire les entrées privées du flake en SSH. Consigner le SHA de Bonsly, le numéro
de génération et le chemin store après la commande.
[Déploiement et retour arrière avec nixos-rebuild](https://wiki.nixos.org/wiki/Nixos-rebuild)

## Tailscale

Tailscale est activé sur `gardevoir`, `muk` et `registeel` via
[`nixos/modules/tailscale.nix`](../nixos/modules/tailscale.nix) (`services.tailscale.enable`,
ouverture du port UDP WireGuard et `checkReversePath = "loose"`). Sur `registeel`,
`bonsly.server.allowTailscaleSsh = true` ouvre uniquement le port OpenSSH sur
`tailscale0` ; OpenSSH reste authentifié par clé publique (Tailscale SSH n’est
pas utilisé).

Mise en service avant le premier `update -v` sur chaque machine :

1. Connecter l’hôte au tailnet : `sudo tailscale up`.
2. Dans la console Tailscale, désactiver l’expiration de clé (*Key Expiry*) sur
   `registeel` pour éviter une déconnexion après 180 jours.
3. Depuis `gardevoir` (et `muk`), vérifier `tailscale status` puis
   `ssh admin@registeel 'id -un && sudo -n id -u'`.
4. Pour exposer le front Meloetta (`127.0.0.1:8080`) en HTTPS sur le tailnet
   sans ouvrir de port dans `nftables`, activer *HTTPS Certificates* dans la
   console Tailscale puis lancer une seule fois sur `registeel` :

   ```sh
   sudo tailscale serve --bg http://127.0.0.1:8080
   ```

   La configuration est persistée par `tailscaled` après redémarrage
   (`tailscale serve status` pour vérifier, `sudo tailscale serve reset` pour
   la retirer).

## n8n

Le profil [`nixos/hosts/registeel/n8n.nix`](../nixos/hosts/registeel/n8n.nix)
active `services.n8n` sur `127.0.0.1:5678` (fuseau `Europe/Paris`, sans port
ouvert dans `nftables`). Il utilise un compte système dédié `n8n` (`/var/lib/n8n`
en `0700`), place `grok` dans le `PATH` du service et réactive le nœud
*Execute Command* tout en gardant *Local File Trigger* désactivé.

`bonsly-private` fournit `WEBHOOK_URL` et la clé de chiffrement
`n8n/encryption-key` via `sops-nix` (`N8N_ENCRYPTION_KEY_FILE`, chargée comme
credential systemd).

Mise en service :

1. Dans `bonsly-private`, ajouter la clé `n8n.encryption-key` dans
   `secrets/registeel.yaml` avec `sops` (par exemple générée via
   `head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n'`), pousser, puis mettre
   à jour l’input `bonsly-private` dans `bonsly` et déployer (`update -v` ou
   `comin`).
2. L’exposition HTTPS sur le port `8443` (Meloetta occupe le port `443`) est
   gérée automatiquement par `n8n-tailscale-serve.service`
   (`tailscale serve --https=8443 --yes http://127.0.0.1:5678`).
3. Authentifier le CLI Grok pour le compte `n8n` :

   ```sh
   sudo -u n8n -H grok login
   ```

   Dans les nœuds *Execute Command*, utiliser `grok --sandbox disabled -p ...`
   (le service systemd `n8n` active `RestrictNamespaces=yes`).

## OpenClaw et Ollama

Registeel héberge le gateway OpenClaw et l’inférence CPU. Le port HTTPS
`8444` de Tailscale Serve dessert le Control UI et le WebSocket. Ollama
écoute sur la boucle locale et utilise son propre cgroup pour laisser
des ressources à Meloetta. La configuration, la migration depuis
Gardevoir et le rollback sont décrits dans [la documentation OpenClaw](agent-tools.md#openclaw).

## Recette

- Depuis `gardevoir` et `muk` via Tailscale, vérifier l’empreinte attendue, la connexion
  avec la clé prévue, `id -un` égal à `admin` et `sudo -n id -u` égal à
  `0`. Sur le chemin autorisé, vérifier le refus de `root` et des tentatives
  sans clé, ainsi que les valeurs de `PermitRootLogin`,
  `PasswordAuthentication` et `KbdInteractiveAuthentication` avec
  `sudo sshd -T`.
- Vérifier le refus de TCP 22 depuis une source IPv4 publique et depuis une
  source IPv6 routable. SSH est le seul port entrant de service prévu au
  premier lot. Tester les ports sur le réseau
  retenu (par exemple `nc -vz -w 3 "$hote" "$port"`) et comparer aux écoutes
  de `sudo ss -lntup` et aux règles des pare-feu NixOS et fournisseur.
- Sur le VPS, vérifier `ip -4 addr show dev ens3`, `ip -6 addr show dev ens3`,
  `ip -4 route show default`, `ip -6 route show default` et
  `resolvectl status ens3`. Comparer les résultats au tableau OVHcloud.
- Confirmer le nom `registeel`, l’état `active` de `sshd.service` et
  `nftables.service` avec `systemctl status`, les échecs éventuels avec
  `systemctl --failed` et les erreurs avec `sudo journalctl -b -p err`.
  Pour tout service ajouté, compléter la matrice des ports et vérifier son
  état et sa fonction depuis le réseau prévu.

## Retour arrière

- **Pendant l’essai, SSH disponible.** Depuis la session conservée, affecter
  à `precedente` le chemin store de la dernière génération validée puis
  lancer `sudo "$precedente/bin/switch-to-configuration" test`. Si la
  session est perdue, redémarrer via la console sur la génération persistante.
- **Nouvelle génération persistante, SSH disponible.** Retrouver la
  génération validée avec `sudo nixos-rebuild list-generations`. Utiliser son
  numéro relevé avant le changement pour la remettre au démarrage.

  ```sh
  generation='<numéro de la génération validée>'
  profil=/nix/var/nix/profiles/system
  sudo nix-env --profile "$profil" --switch-generation "$generation" &&
    sudo "$profil/bin/switch-to-configuration" boot &&
    sudo systemctl reboot
  ```

- **SSH indisponible ou démarrage en échec.** Par la console, sélectionner la
  génération validée dans le menu du chargeur. Après avoir retrouvé SSH,
  appliquer la procédure précédente pour la remettre par défaut. Si le
  chargeur échoue, démarrer le rescue, identifier le disque et monter la
  partition `registeel-root` sous `/mnt`. Depuis un média de secours NixOS, `nixos-enter
  --root /mnt` permet d’intervenir dans le système monté sous `/mnt`. Remettre
  la génération validée au démarrage puis quitter le rescue. En cas de perte
  du disque, reconstruire l’hôte. Les mots de passe locaux sont verrouillés.
  Vérifier la disponibilité du rescue avant l’installation.
- Refaire la recette et vérifier le système démarré. Une génération NixOS
  remet en place le système déclaré et laisse les fichiers et bases
  applicatives à leur état courant.

## Récupération du système et restauration des données

**Système et accès.** Garder hors du VPS la révision Git validée (avec le
`flake.lock`), les informations du tailnet, le journal des générations, les
empreintes SSH d’hôte et le moyen de rétablir l’accès fournisseur. Les clés
privées d’administration restent sur les postes et dans leur sauvegarde
chiffrée. Si une clé est perdue, remettre une nouvelle clé publique dans le
profil depuis un accès valide ou via le rescue et révoquer l’ancienne.
Protéger l’identité SSH du serveur (`/etc/ssh/ssh_host_*`) par une sauvegarde
chiffrée hors hôte si elle doit être conservée. Restaurer les clés privées
d’hôte en `root:root` mode `0600` et les fichiers publics en `0644`. En cas
de régénération, vérifier l’empreinte par un canal indépendant avant
d’actualiser `known_hosts`. En cas de perte du disque, reconstruire le
système depuis la révision connue, rétablir les accès et refaire la recette.

**Secrets à l’exécution.** Le premier lot utilise les clés publiques
d’administration et l’identité SSH générée sur l’hôte. Il ne requiert aucun
secret applicatif. Pour un futur service, déposer le secret depuis le coffre
hors Git et hors du store, par exemple sous `/etc/credstore/<service>/` en
`root:root` avec un répertoire en `0700` et un fichier en `0600`. Déclarer
une chaîne `nom:/etc/credstore/<service>/fichier` dans
`systemd.services.<service>.serviceConfig.LoadCredential`. Le service lit
`$CREDENTIALS_DIRECTORY/nom`. Approvisionner avant le
démarrage, vérifier propriétaire et droits, puis redémarrer le service à la
rotation. Écarter les valeurs en clair de l’expression Nix et des journaux.
[Identifiants systemd](https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#Credentials)

**Données.** Le socle livré ne crée aucune donnée applicative à restaurer.
Consigner avant tout reprovisionnement les éventuels fichiers ajoutés
manuellement et la décision de conserver ou de renouveler l’identité SSH.
Avant la mise en service d’une application à état, inventorier volumes,
bases, configurations non déclaratives et secrets. Fixer les responsables,
la fréquence de sauvegarde, la rétention hors hôte, la perte de données
tolérée et le délai de reprise. Sauvegarder de façon cohérente avec
l’application et valider sa restauration avant ouverture du service.

**Répétition hors production.** Démarrer une VM neuve sur la révision de
reprise avec des clés et un réseau de test. Vérifier le retour de l’accès
`admin`, de `sudo` et de la politique réseau. Pour un futur service à état,
restaurer une sauvegarde de test dans une VM isolée, sans DNS ni intégration
de production. Rétablir propriétaires et droits, puis contrôler l’intégrité
des données, la version de schéma, l’état du service et une lecture et une
écriture applicatives. Consigner la sauvegarde, le temps de reprise, la
perte de données mesurée et le résultat avant de valider la mise en service.

## Répétitions et limites de la VM

Depuis la racine de Bonsly, `./scripts/check.sh --server-vm` démarre le
profil serveur et deux clients sous QEMU. Le test couvre la recette SSH depuis
les deux postes de test, le filtrage IPv4 et IPv6, la nouvelle connexion
après activation d’essai, le retour en direct à la configuration de démarrage
et le redémarrage après un essai sans persistance. Ce test démarre directement
le noyau. Le contrôle Disko décrit dans la procédure d’installation prépare
le disque virtuel et démarre par GRUB. La sélection d’une génération et la
persistance restent à exercer lors de la recette.

En #6, l’opérateur valide sur le réseau réel la source de `gardevoir`, les
routes, les familles IP, le filtrage fournisseur et la reconnexion après
redémarrage. L’identification du disque, le démarrage de l’installateur,
la console et le rescue se vérifient sur l’instance OVHcloud.
