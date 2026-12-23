# Meloetta sur registeel

Après la [recette du VPS #6](https://github.com/monzey/arceus/issues/6), le
profil de production est `nixosConfigurations.registeel` dans le flake
`nixos/` de Bonsly. L’hôte est décrit par
[`nixos/hosts/registeel/meloetta.nix`](../nixos/hosts/registeel/meloetta.nix)
et le module [`nixos/modules/meloetta.nix`](../nixos/modules/meloetta.nix).
Une seule unité `meloetta.service` lance tous les workflows de
`services.meloetta.workflows`. Elle ne démarre que si le fichier
`/var/lib/meloetta-secrets/enabled` existe.
Le [guide de déploiement](registeel.md#déployer-une-nouvelle-révision)
couvre l’activation NixOS. Le flake séparé `~/.config/registeel-deploy`
n’est plus la source de cette configuration.

## Construire le profil

L’input `meloetta` du flake NixOS pointe sur le dépôt privé
`git+ssh://git@github.com/monzey/meloetta.git?ref=refs/tags/v0.0.2`
(révision `a6bfbb5`, celle du déploiement précédent). Nix le récupère en SSH
dès l’évaluation. Le compte qui lance `nix build` doit pouvoir joindre
`git@github.com`. Sur le VPS, `admin` n’a pas cette clé. Depuis `gardevoir`, `update -v`
construit le profil et copie la fermeture. Voir
[déployer une nouvelle révision](registeel.md#déployer-une-nouvelle-révision).

`flake.nix` affecte
`meloetta.packages.${system}.default` à `services.meloetta.package`.
La CI et `./scripts/check.sh --nix --stub-meloetta` remplacent l’input par
[`nixos/tests/meloetta-stub`](../nixos/tests/meloetta-stub/flake.nix), qui ne
contacte pas GitHub. Le test VM utilise son propre binaire factice et ne
force pas cet input.

## Préparer le compte, Codex et les clones

- Le module crée le compte `meloetta:meloetta`, domicile `/var/lib/meloetta`
  en mode `0700`. Le PATH du service contient le paquet Meloetta, Git, Bash,
  puis `runtimePackages` : Codex, Antigravity (`agy`), Grok (`grok`),
  `bubblewrap`, `devenv`, Nix, Node.js 22, Python 3 et ripgrep. Le paquet Codex vient de
  [`nixos/packages/codex.nix`](../nixos/packages/codex.nix), l’archive npm
  qui place `codex-code-mode-host` à côté du binaire réel. L’archive GitHub
  ne contient que `codex` et fait échouer chaque appel d’outil.
  `bubblewrap` est aussi sur le PATH pour le bac à sable.
  Ces trois CLI sont dans `environment.systemPackages` pour les vérifications
  manuelles. La connexion Codex sans navigateur reste
  `sudo -u meloetta -H codex login --device-auth`.
  [Connexion Codex sur un serveur](https://developers.openai.com/codex/auth#login-on-headless-devices)
- Antigravity et Grok sont les binaires officiels,
  [`nixos/packages/antigravity.nix`](../nixos/packages/antigravity.nix) et
  [`nixos/packages/grok.nix`](../nixos/packages/grok.nix). Antigravity est lié
  à la glibc de nixpkgs : son bac à sable relance son propre binaire et ne
  voit pas `/lib64`. Les workflows les déclarent en repli ; l’agent qui
  tourne reste Codex. Chaque repli a besoin de sa propre session pour
  traiter un ticket.
- `services.meloetta.sources` liste les dépôts. Avant chaque démarrage, le
  service les clone ou les met à jour, puis fait un `reset` sur la branche
  déclarée. Une modification locale dans ces répertoires est donc effacée.
  Les URL sont en HTTPS, sans jeton : le jeton de publication, déjà chargé
  comme credential, authentifie la lecture. Les tmpfiles créent les
  répertoires en `0750 meloetta:meloetta`.
  - `/srv/meloetta`, branche `main` (`workspace.source: .`) ;
  - `/srv/bonsly`, branche `master` (`workspace.source: /srv/bonsly`) ;
  - `/srv/smeargle`, branche `master` (`workspace.source: /srv/smeargle`).
  Le répertoire de lancement est `/srv/meloetta`.
- Les fichiers workflow restent ceux de ces clones :

  | Workflow | Fichier | Racine déclarée | État persistant |
  | --- | --- | --- | --- |
  | `bonsly` | `/srv/bonsly/WORKFLOW.md` | `/tmp/meloetta-workspaces-bonsly` | `/var/lib/meloetta/workflows/bonsly` |
  | `meloetta` | `/srv/meloetta/WORKFLOW.md` | `/tmp/meloetta-workspaces-monzey` | `/var/lib/meloetta/workflows/meloetta` |
  | `smeargle` | `/srv/smeargle/WORKFLOW.md` | `/tmp/meloetta-workspaces-smeargle` | `/var/lib/meloetta/workflows/smeargle` |

  `PrivateTmp` isole `/tmp`. Chaque racine est un montage lié de l’état
  systemd (`StateDirectory`, mode `0700`). Conserver le même nom et le même
  chemin au redémarrage pour retrouver les copies de tickets et les fichiers
  `.meloetta-recovery-*.json` et `.meloetta-observability-*.json`.
  Le module ne définit pas `MELOETTA_WORKSPACE_ROOT` : les racines du YAML
  sont absolues et distinctes. Les deux workflows partagent le port `8080`
  et `--max-concurrent-agents 2`.
  [Documentation Meloetta](https://github.com/monzey/meloetta#lancer-le-service)
  · [StateDirectory](https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#StateDirectory=)

## Fournir les credentials

Les deux jetons GitHub (`meloetta/github-tracker` et `meloetta/github-publish`)
sont chiffrés avec `sops-nix` dans `bonsly-private/secrets/registeel.yaml` et
déchiffrés dans `/run/secrets/meloetta/` (`0400 root:root`, avec redémarrage
automatique de `meloetta.service` à la rotation). Seul le fichier sentinelle
`/var/lib/meloetta-secrets/enabled` reste manuel sur `registeel`.
systemd charge les jetons via `LoadCredential`, puis le lanceur exporte les
variables et efface `CREDENTIALS_DIRECTORY`.
[Credentials systemd](https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#Credentials)

| Secret / Fichier | Variable | Usage |
| --- | --- | --- |
| `meloetta/github-tracker` (`sops`) | `MELOETTA_GITHUB_TOKEN` | Lecture du GitHub Project (`repo` + `read:project`). |
| `meloetta/github-publish` (`sops`) | `MELOETTA_GITHUB_PUBLISH_TOKEN` | Publication PR, CI et colonnes Status (`repo` + `workflow` + `project`). |
| `/var/lib/meloetta-secrets/enabled` | — | Fichier vide. Sa présence lève `ConditionPathExists` et autorise le démarrage. |

Pour tourner un jeton : éditer `secrets/registeel.yaml` avec `sops` dans
`bonsly-private`, pousser, mettre à jour `bonsly-private` dans `bonsly`
(`nix flake update bonsly-private`) et pousser (`comin` applique et redémarre
`meloetta.service`, ou `update -v` pour déployer immédiatement).
[Permissions de publication](https://github.com/monzey/meloetta#passer-un-ticket-en-revue)

Créer `enabled` seulement quand les clones, les jetons et la session Codex
sont prêts. Tant que le fichier est absent, l’unité reste inactive même si
`services.meloetta.enable` est vrai.

## Basculer depuis le développement

1. Sur l’instance de développement, envoyer `SIGUSR1` au PID de Meloetta.
   Le processus unique draine tous ses workflows. Attendre `drain_completed`
   et la sortie. Conserver les espaces de travail de développement et traiter
   les changements non publiés avant la bascule.
   [Arrêt progressif](https://github.com/monzey/meloetta#arr%C3%AAt-progressif-avant-maintenance)
2. Retirer les workflows Bonsly et Meloetta de la commande de développement.
   Vérifier que le développement ne lit plus le tracker `monzey/bonsly`
   ni le tracker `monzey/meloetta`, puis créer `enabled` sur `registeel` et
   démarrer `meloetta.service`.
3. Pour revenir au développement, drainer le VPS puis retirer `enabled` :

   ```sh
   sudo systemctl kill --signal=SIGUSR1 --kill-whom=main meloetta.service
   ```

   Attendre la sortie, supprimer `/var/lib/meloetta-secrets/enabled` et
   vérifier que l’unité est inactive avant de relancer le développement.

## Vérifier sur le VPS

Pour accéder au tableau de bord depuis gardevoir, utiliser le
[service utilisateur](gardevoir.md#meloetta-dashboard) à la place du tunnel manuel ci-dessous.

1. Vérifier le compte, les deux workflows, la version et les racines
   persistantes.

   ```sh
   systemctl is-active meloetta.service
   systemctl show meloetta.service -p User -p MainPID -p WorkingDirectory -p StateDirectory
   sudo stat -c '%U:%G %a %n' /var/lib/meloetta/workflows/bonsly /var/lib/meloetta/workflows/meloetta
   sudo journalctl -u meloetta.service -b
   ```

2. Vérifier `dashboard_listening` et l’écoute sur `127.0.0.1:8080` avec
   `ss -ltn`. Depuis un poste autorisé par le pare-feu SSH :

   ```sh
   hote='<nom ou adresse de registeel>'
   port_ssh='<port SSH de production>'
   ssh -N -o ExitOnForwardFailure=yes -p "$port_ssh" \
     -L 127.0.0.1:8080:127.0.0.1:8080 "admin@$hote"
   ```

   Ouvrir `http://127.0.0.1:8080` sur ce poste.
   [Tableau de bord](https://github.com/monzey/meloetta#consulter-le-tableau-de-bord-local)

3. Vérifier un cycle de lecture, puis un ticket de recette. Les deux workflows
   partagent le GitHub Project `monzey#1` (`Todo`/`In Progress` → `In Review`
   ou `Blocked`), filtré par dépôt (`monzey/bonsly` et `monzey/meloetta`).
   Confirmer l’agent sous le
   compte `meloetta`, la copie sous la racine du workflow, le push, la PR
   brouillon, la lecture de la CI et la remise en revue. Les journaux ne
   doivent pas contenir les jetons. Répéter le contrôle après un redémarrage
   du VPS.

## Test en VM

`./scripts/check.sh --meloetta-vm` lance le contrôle sous QEMU. Le binaire
factice vérifie l’utilisateur, les arguments des deux workflows, le port, la
limite d’agents, l’injection des credentials factices, leur absence dans le
journal, le PATH et les répertoires persistants, y compris après redémarrage.
La recette sur le VPS couvre GitHub, Codex et le tableau de bord.
