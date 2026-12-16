# Guide d’exploitation de registeel

Le premier lot livre le [socle NixOS serveur](server.md) avec OpenSSH, nftables
et le compte `admin`. Le [guide Meloetta](meloetta.md) décrit la mise en
service après la validation du socle.
Aujourd’hui, le module `registeel` est utilisé par le test VM. La sortie
`nixosConfigurations.registeel` et le partitionnement réel sont à livrer en
[#7](https://github.com/monzey/arceus/issues/7). Les opérations sur le VPS
relèvent de la recette opérateur en [#6](https://github.com/monzey/arceus/issues/6).

## Paramètres à reporter en #7

Partir des relevés confirmés dans [#2](https://github.com/monzey/arceus/issues/2).
L’offre OVHcloud VPS-3, l’architecture `x86_64-linux` et l’installation via
`nixos-anywhere` restent à confirmer.

| Point | À renseigner dans le profil ou dans ce guide en #7 |
| --- | --- |
| Instance et démarrage | Offre, architecture, mode BIOS ou UEFI, chargeur et pilotes nécessaires au démarrage. |
| Stockage | Identifiant stable du disque cible (par exemple sous `/dev/disk/by-id/`), taille, volumes à préserver, dispositions Disko et montages, dont l’ESP si nécessaire. |
| Réseau | Interface, adresses et préfixes IPv4/IPv6, DHCP ou statique, passerelles, DNS et règles du pare-feu fournisseur. Préciser les ports et les sources attendus pour chaque chemin d’accès retenu. |
| Administration | Nom ou IP et port SSH, clés **publiques** validées de `gardevoir` et `muk` dans `bonsly.server.adminKeys`. Reporter dans `bonsly.server.adminAddresses` chaque adresse source IPv4 ou IPv6 vue par le VPS sur les chemins confirmés en #2. Documenter le VPN, le NAT ou le bastion utilisé le cas échéant. |
| Installation et secours | Image de départ, compte et port SSH provisoires, privilèges, chemin `kexec` ou démarrage direct de l’installateur. Décrire l’accès depuis l’espace client à la console et au rescue ainsi que le retour au démarrage sur disque. |
| Révision et état | SHA de Bonsly et de `nixos-anywhere`, constructeur compatible avec l’architecture cible, `system.stateVersion` correspondant à la première installation et inventaire des données à préserver. |

## Première installation

1. Confirmer l’instance et vérifier l’accès à la console et au rescue avant
   l’intervention. Confirmer l’architecture (`uname -m`) et le mode de
   démarrage (présence de `/sys/firmware/efi` sous Linux en mode UEFI).
   Dans l’environnement qui effectuera le partitionnement, comparer
   `lsblk -o NAME,PATH,SIZE,MODEL,SERIAL,TYPE,MOUNTPOINTS` et les liens de
   `/dev/disk/by-id/` avec le disque déclaré à Disko. Suspendre l’installation
   si l’identification du disque ou la sauvegarde de son contenu reste incertaine.
2. Préparer l’image Linux initiale du fournisseur ou démarrer l’installateur
   NixOS. Vérifier la connexion SSH provisoire, l’empreinte d’hôte par un
   canal indépendant et les privilèges (`root` ou compte avec `sudo -n`).
   Confirmer le support de `kexec` et la connectivité dans l’installateur.
   Si `kexec` est indisponible, démarrer directement un installateur NixOS
   par la méthode confirmée chez le fournisseur et vérifier son accès SSH.
   Si l’identifiant du disque reste à vérifier après `kexec`, valider en #7
   une procédure en phases séparées qui permet de se reconnecter à
   l’installateur avant de lancer `disko`, ou démarrer directement sur
   l’installateur pour faire ce contrôle.
   [Prérequis de nixos-anywhere](https://nix-community.github.io/nixos-anywhere/)
3. Depuis la racine d’une copie approuvée de Bonsly, sur un constructeur
   compatible avec la cible et avec les flakes activés, construire le système
   pour le SHA complet revu.
   Consigner le SHA de Bonsly (qui fixe `nixos/flake.lock`) et le chemin
   résultant. Utiliser un chemin absolu de dépôt sans espaces.

   ```sh
   revision='<SHA Git complet de Bonsly>'
   flake="git+file://$(pwd -P)?rev=$revision&dir=nixos"
   nix build --no-update-lock-file --no-link --print-out-paths \
     "$flake#nixosConfigurations.registeel.config.system.build.toplevel"
   ```

4. Répéter le partitionnement en VM jetable. Si nécessaire, préparer une
   variante qui substitue l’identifiant du disque virtuel à celui du disque
   physique. L’identification du disque réel et son amorçage se vérifient chez
   le fournisseur. [Test Disko avec nixos-anywhere](https://nix-community.github.io/nixos-anywhere/quickstart.html)

   ```sh
   installer='github:nix-community/nixos-anywhere/<SHA Git complet>'
   nix run "$installer" -- --flake "$flake#registeel" --vm-test
   ```

5. Lors de l’intervention #6, après validation du disque et des sauvegardes,
   lancer l’installation depuis le poste de déploiement avec les mêmes
   références. **Cette commande efface les partitions ciblées par Disko.**
   Adapter le port et la méthode de démarrage aux valeurs confirmées en #7.

   ```sh
   cible_installation='<compte provisoire>@<adresse installateur>'
   port_installation='<port SSH provisoire>'
   nix run "$installer" -- --flake "$flake#registeel" --build-on local \
     --target-host "$cible_installation" --ssh-port "$port_installation"
   ```

6. Au premier démarrage, vérifier la nouvelle empreinte SSH par le canal de
   confiance prévu en #7 avant de mettre à jour `known_hosts`. Par exemple,
   après ce démarrage, le rescue peut monter la racine installée et lire
   l’empreinte de la clé **publique** d’hôte. Passer au compte `admin`, faire
   la recette depuis les deux postes et retirer les accès et ouvertures
   temporaires de l’installateur. Consigner le SHA et la première génération
   validée. L’installation écrit d’emblée la première génération de boot.
   L’essai ci-dessous s’applique après ce premier démarrage.
   [Options de nixos-anywhere](https://nix-community.github.io/nixos-anywhere/reference.html)

## Déployer une nouvelle révision

Préparer un checkout approuvé accessible à `admin` et à `root` sur `registeel`.
Reprendre la référence `flake` ci-dessus avec le SHA complet revu. Conserver
la première session SSH, la console et la génération de retour jusqu’à la fin
de la recette. Relever le numéro de la dernière génération validée dans la
liste des générations et son chemin au moyen des liens ci-dessous. Avant
l’essai, confirmer que le système actif et le profil persistant pointent
tous deux vers cette génération.

1. Construire depuis la racine du checkout sur le VPS. Comparer le résultat à
   celui du build de validation, puis activer le candidat à l’essai. L’action
   `test` modifie le système en cours et laisse la génération de démarrage
   précédente disponible.

   ```sh
   sudo nixos-rebuild list-generations
   readlink -f /run/current-system
   readlink -f /nix/var/nix/profiles/system
   nixos-rebuild build --flake "$flake#registeel" --no-update-lock-file &&
     candidate=$(readlink -f result) && printf '%s\n' "$candidate"
   ```

   Une fois le chemin validé, lancer l’essai depuis la même session.

   ```sh
   sudo "$candidate/bin/switch-to-configuration" test
   readlink -f /run/current-system
   ```

2. Ouvrir **une deuxième connexion SSH indépendante** depuis le poste autorisé.
   Vérifier qu’elle atteint le candidat et faire la recette. En cas d’échec,
   suivre le [retour arrière](#retour-arrière).

   ```sh
   hote='<nom ou adresse de registeel>'
   port='<port SSH de production>'
   ssh -o ControlMaster=no -o ControlPath=none -p "$port" "admin@$hote" \
     'id -un && sudo -n id -u && readlink -f /run/current-system'
   ```

3. Après la réussite de la recette depuis cette deuxième connexion,
   enregistrer la même révision pour le prochain démarrage. Reprendre les
   variables `flake` et `candidate` dans la première session. Après
   redémarrage, refaire la recette depuis une nouvelle connexion et comparer
   `/run/booted-system` et `/run/current-system` au chemin attendu. Consigner
   le SHA, le numéro de génération, le chemin store et le résultat.

   ```sh
   sudo nixos-rebuild boot --flake "$flake#registeel" --no-update-lock-file &&
     test "$(readlink -f /nix/var/nix/profiles/system)" = "$candidate" &&
     sudo systemctl reboot
   ```

   [Déploiement et retour arrière avec nixos-rebuild](https://wiki.nixos.org/wiki/Nixos-rebuild)

## Recette

- Depuis `gardevoir` et `muk`, vérifier l’empreinte attendue, la connexion
  avec la clé prévue, `id -un` égal à `admin` et `sudo -n id -u` égal à
  `0`. Sur le chemin autorisé, vérifier le refus de `root` et des tentatives
  sans clé, ainsi que les valeurs de `PermitRootLogin`,
  `PasswordAuthentication` et `KbdInteractiveAuthentication` avec
  `sudo sshd -T`.
- Pour chaque famille IP présente, vérifier SSH depuis chaque source autorisée
  et son blocage depuis une source routable exclue. SSH est le seul port
  entrant de service prévu au premier lot. Tester les ports sur le réseau
  retenu (par exemple `nc -vz -w 3 "$hote" "$port"`) et comparer aux écoutes
  de `sudo ss -lntup` et aux règles des pare-feu NixOS et fournisseur.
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
  chargeur échoue, démarrer le rescue, monter la racine et les partitions de
  boot selon la fiche #7. Depuis un média de secours NixOS, `nixos-enter
  --root /mnt` permet d’intervenir dans le système monté sous `/mnt`. Remettre
  la génération validée au démarrage puis quitter le rescue. En cas de perte
  du disque, reconstruire l’hôte. Les mots de passe locaux sont verrouillés.
  Vérifier la disponibilité du rescue avant l’installation.
- Refaire la recette et vérifier le système démarré. Une génération NixOS
  remet en place le système déclaré et laisse les fichiers et bases
  applicatives à leur état courant.

## Récupération du système et restauration des données

**Système et accès.** Garder hors du VPS la révision Git validée (avec le
`flake.lock`), la fiche matériel/réseau, le journal des générations, les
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
profil de #4 et deux clients sous QEMU. Le test couvre la recette SSH depuis
les deux postes de test, le filtrage IPv4 et IPv6, la nouvelle connexion
après activation d’essai, le retour en direct à la configuration de
démarrage et le redémarrage après un essai sans
persistance. Le test démarre directement le noyau. La sélection des
générations dans un chargeur et la persistance via `nixos-rebuild boot` sont
à répéter en VM avec un chargeur dès que #7 fournit le profil complet. Le
test Disko dépend aussi de cette configuration.

En #6, l’opérateur valide sur le réseau réel les sources de `gardevoir` et
`muk`, les routes, les familles IP, le filtrage fournisseur et la reconnexion
après redémarrage. L’identification du disque, le démarrage de l’installateur,
la console ou le rescue et la sélection d’une génération depuis cette
console dépendent de l’instance réelle.
