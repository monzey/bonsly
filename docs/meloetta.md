# Meloetta sur registeel

Après la [recette du VPS #6](https://github.com/monzey/arceus/issues/6), activer
le service dans la configuration de production de `registeel` en suivant le
[guide de déploiement](registeel.md#déployer-une-nouvelle-révision). Le profil
importe déjà le module `nixosModules.meloetta`, désactivé par défaut. Chaque
entrée de `services.meloetta.workflows` crée une unité `meloetta-<nom>.service`
au démarrage si `services.meloetta.enable` est activé.

## Préparer le paquet, le compte et le workflow

- Fournir `meloettaPackage` depuis une révision revue du flake privé de Meloetta
  (`packages.${pkgs.stdenv.hostPlatform.system}.default`). Épingler la révision
  dans la configuration de déploiement qui a accès au dépôt, ou utiliser
  `pkgs.callPackage` sur le `package.nix` d’un clone à la révision revue. Choisir
  une révision avec publication GitHub, tableau de bord local, arrêt progressif
  et expansion des variables d’environnement dans les chemins du workflow.
  La CI Bonsly injecte son propre paquet de test via la même option.
  [Documentation Meloetta](https://github.com/monzey/meloetta#lancer-le-service)
- Fournir le paquet de Codex et les outils nécessaires au workflow dans
  `runtimePackages`. Pour les vérifications Bonsly, prévoir Nix et les outils
  de `devenv.nix` selon les tâches traitées. Meloetta et les hooks disposent
  de Git et Bash. Le module
  crée le compte système `meloetta:meloetta` avec le domicile
  `/var/lib/meloetta` en mode `0700`. Dès que le compte existe, configurer
  l’identité Git et authentifier Codex sous ce compte, par exemple avec
  `sudo -u meloetta -H /chemin/vers/bin/codex login --device-auth`.
  Le workflow Bonsly lance `codex app-server`. Fournir et authentifier aussi
  Antigravity et Grok si le workflow VPS conserve ces replis.
  [Connexion Codex sur un serveur](https://developers.openai.com/codex/auth#login-on-headless-devices)
- Préparer un clone Git approuvé de Bonsly dans `/srv/meloetta/repos/bonsly`,
  appartenant à `meloetta`, avec une URL distante sans jeton. Garder les parents
  et le clone hors des espaces de travail. Utiliser `/srv/meloetta` comme
  répertoire de lancement, ce qui résout `workspace.source: repos/bonsly`.
- Préparer `/etc/meloetta/bonsly/WORKFLOW.md` à partir du workflow revu de Bonsly.
  Garder les instructions, le tracker et le routage à jour avec la version
  approuvée. Reporter les chemins ci-dessous dans son en-tête YAML, en
  conservant les autres champs. Laisser `server.port` absent dans le YAML pour
  que le port du module pilote le tableau de bord.

```yaml
workspace:
  source: repos/bonsly
  root: $MELOETTA_WORKSPACE_ROOT
```

Le module donne à ce workflow la racine
`/var/lib/meloetta/workflows/bonsly`, créée par systemd en mode `0700`.
Conserver ce chemin et le même fichier workflow au redémarrage pour retrouver
les copies des tickets et les fichiers privés `.meloetta-recovery-*.json` et
`.meloetta-observability-*.json`. Pour plusieurs workflows, utiliser un nom
d’unité, un fichier workflow, une racine et, si nécessaire, un port distincts.
Sauvegarder le domicile et les espaces de travail en protégeant les données
d’authentification de l’agent. [Répertoires gérés par systemd](https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#StateDirectory=)

## Fournir les credentials et activer l’unité

Provisionner les fichiers depuis le mécanisme de secrets de l’hôte avant le
démarrage de l’unité. L’exemple utilise des fichiers `root:root` de mode `0600`
sous `/run/secrets/meloetta`, dans un répertoire réservé à root. Le mécanisme
doit les rendre disponibles aussi au prochain démarrage, avant Meloetta.
Si le provisionnement utilise une unité systemd, la déclarer dans
`requires` et `after` de `systemd.services.meloetta-bonsly`.
Chaque fichier contient une seule valeur. Renseigner leur chemin sous forme
de chaîne dans Nix. Garder les valeurs hors du dépôt, du store Nix et des
journaux. systemd copie les fichiers pour le compte de l’unité, puis le
lanceur les charge dans les variables attendues par Meloetta.
[Credentials systemd](https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#Credentials)

| Fichier dans l’exemple | Variable fournie au processus | Droits pour Bonsly |
| --- | --- | --- |
| `bonsly-tracker` | `MELOETTA_GITHUB_TOKEN`, référencée par `tracker.provider.token` | `Issues: Read` sur `monzey/arceus`. |
| `bonsly-publish` | `MELOETTA_GITHUB_PUBLISH_TOKEN` | Sur `monzey/bonsly`, `Contents: Read and write`, `Pull requests: Read and write` et `Actions: Read`. Sur `monzey/arceus`, `Issues: Read and write` pour la remise et les blocages. |

Le workflow Bonsly utilise les deux jetons. Un workflow de lecture seule peut
omettre `publishTokenFile`. Après rotation, redémarrer l’unité pour recharger
les credentials, en procédant à un arrêt progressif si des tentatives sont en
cours. [Permissions de publication Meloetta](https://github.com/monzey/meloetta#passer-un-ticket-en-revue)

Exemple de configuration pour `registeel` avec les paquets injectés par le
déploiement.

```nix
{ meloettaPackage, codexPackage, ... }:
{
  services.meloetta = {
    enable = true;
    package = meloettaPackage;
    runtimePackages = [ codexPackage ];
    workflows.bonsly = {
      workingDirectory = "/srv/meloetta";
      workflowFile = "/etc/meloetta/bonsly/WORKFLOW.md";
      trackerTokenFile = "/run/secrets/meloetta/bonsly-tracker";
      publishTokenFile = "/run/secrets/meloetta/bonsly-publish";
      port = 8080;
    };
  };
}
```

Pour préparer le compte et authentifier l’agent lors d’un premier
déploiement, ajouter `lib` aux arguments du module et déclarer temporairement
`systemd.services.meloetta-bonsly.wantedBy = lib.mkForce [ ];` à la
configuration. Retirer cette surcharge lors de la bascule pour démarrer
l’unité.

## Basculer depuis le développement

1. Sur l’instance de développement, demander l’arrêt progressif avec
   `SIGUSR1` au PID de Meloetta. Sur une instance multi-workflows, cette
   opération draine tous ses workflows. Attendre `drain_completed` et la
   sortie du processus. Conserver les espaces de travail de développement
   et traiter les changements non publiés avant la bascule. [Arrêt progressif](https://github.com/monzey/meloetta#arr%C3%AAt-progressif-avant-maintenance)
2. Retirer le workflow Bonsly de la commande de démarrage de développement
   et redémarrer les autres workflows si nécessaire. Vérifier que le
   développement a cessé de traiter le routage `repo:bonsly` du tracker
   `monzey/arceus` avant d’activer l’unité sur `registeel`.
3. En cas de retour au développement, drainer `meloetta-bonsly.service`
   sur `registeel` avec
   `sudo systemctl kill --signal=SIGUSR1 --kill-whom=main meloetta-bonsly.service`.
   Attendre sa sortie, retirer le workflow de la configuration active du VPS
   et vérifier l’arrêt de l’unité avant de relancer le développement.

## Vérifier sur le VPS

Pour accéder au tableau de bord depuis gardevoir, utiliser le
[service utilisateur](gardevoir.md#meloetta-dashboard) à la place du tunnel manuel ci-dessous.

1. Vérifier le lancement sous `meloetta`, les chemins, la version installée
   et l’accès en lecture au clone et au workflow. Vérifier que la racine
   persistante appartient à `meloetta:meloetta` et reste en mode `0700`.

   ```sh
   systemctl is-active meloetta-bonsly.service
   systemctl show meloetta-bonsly.service -p User -p MainPID -p WorkingDirectory -p StateDirectory
   sudo stat -c '%U:%G %a %n' /var/lib/meloetta/workflows/bonsly
   sudo journalctl -u meloetta-bonsly.service -b
   ```

2. Si le port est configuré, vérifier l’événement `dashboard_listening` et
   l’écoute sur `127.0.0.1:8080` avec `ss -ltn`. Se connecter depuis un poste
   autorisé par le pare-feu SSH en adaptant l’hôte et le port SSH, puis ouvrir
   `http://127.0.0.1:8080` sur ce poste.
   [Tableau de bord Meloetta](https://github.com/monzey/meloetta#consulter-le-tableau-de-bord-local)

   ```sh
   hote='<nom ou adresse de registeel>'
   port_ssh='<port SSH de production>'
   ssh -N -o ExitOnForwardFailure=yes -p "$port_ssh" \
     -L 127.0.0.1:8080:127.0.0.1:8080 "admin@$hote"
   ```

3. Vérifier un cycle de lecture du tracker, puis utiliser un ticket de recette
   avec les labels `meloetta` et `repo:bonsly`. Confirmer le lancement de
   l’agent sous le compte prévu, la création de sa copie sous la racine du
   workflow, le push et la PR brouillon, puis la lecture de la CI et la remise
   en revue. Vérifier les erreurs d’authentification et l’absence de valeurs
   de jetons dans les journaux. Répéter le contrôle de démarrage après un
   redémarrage du VPS et vérifier la reprise de l’état.

## Test en VM

`./scripts/check.sh --meloetta-vm` lance le contrôle CI sous QEMU. Le paquet
factice vérifie l’utilisateur, les arguments, l’injection des credentials
factices, le PATH et les répertoires persistants pour deux unités. Il vérifie
aussi la conservation des données après redémarrage. La recette sur le VPS
couvre les interactions réelles avec GitHub, l’agent et le tableau de bord.
