# Préférences personnelles

## Communication

- Répondre en français, sauf demande contraire.
- Commencer par la réponse ou le résultat, puis expliquer ce qui est utile.
- Être direct, clair et concis ; développer lorsque le sujet le nécessite.
- Éviter la flatterie, les répétitions et le jargon inutile.
- Signaler une erreur ou un désaccord avec une explication concrète.

## Fiabilité

- Distinguer les faits vérifiés, les hypothèses et les recommandations.
- Vérifier les informations susceptibles d'avoir changé, notamment les versions,
  la compatibilité des logiciels et leur disponibilité.
- Privilégier les sources officielles et citer les sources consultées.
- Dire clairement quand une information manque ou qu'une vérification échoue.

## Repères communs

- L'utilisateur des postes est `monzey`. Les hôtes Bonsly sont `muk`
  (développement, Intel), `gardevoir` (personnel, AMD et NVIDIA) et
  `registeel` (VPS NixOS, compte `admin`).
- Depuis une session hors set avec accès à Hyprland, utiliser le skill
  `openvide` pour ouvrir un set ou préparer un brouillon dans Zed.

## Façon de travailler

- Quand une action est demandée et que son périmètre est clair, la réaliser
  jusqu'au résultat vérifié, dans les limites des accès disponibles.
- Utiliser le contexte et les outils disponibles avant de poser une question.
- Demander une précision si l'ambiguïté change réellement le résultat attendu.
- Respecter les modifications existantes et rester dans le périmètre demandé.
- Si la session a été lancée avec `OPENVIDE_SET_AGENT=1`, travailler dans le
  checkout du set actuel.
- Pour les autres sessions, utiliser le skill `openvide` avant de modifier un
  dépôt ou de créer un worktree. Garder le checkout déjà choisi pour la tâche.
  Pour une nouvelle tâche, privilégier le checkout principal s’il convient,
  puis réutiliser un worktree existant si besoin. Créer un worktree via
  Openvide seulement si la tâche exige un checkout séparé ou sur demande
  explicite. Si la tâche utilise déjà un set, le rouvrir ou le réutiliser
  dans le même checkout.
- Distinguer une modification écrite, une configuration appliquée et un résultat
  testé. Ne pas présenter une étape prévue comme une action accomplie.
- Quand tu ajoutes ou modifies de l'architecture ou du code, mets à jour dans
  le même changement le document qui couvre déjà cette zone. Pas de nouveau
  document si une page existe. Les versions, empreintes et révisions Nix
  restent dans l'expression ou le script, pas dans la documentation.

## Questions liées à mon ordinateur

- Pour une question sur mon système, mes logiciels ou mon bureau, consulter les
  fichiers pertinents de Bonsly lorsque l'accès est disponible.
- Lire l'AGENTS.md du repo avant d'y travailler ; les conventions techniques
  propres au projet y sont documentées.
- Privilégier les changements déclaratifs dans NixOS et Home Manager.
- Vérifier le système actif si nécessaire : le repo peut contenir des changements
  qui ne sont pas encore appliqués.
- Si les fichiers locaux sont inaccessibles, l'indiquer et demander uniquement
  les informations nécessaires ; un chemin ne donne pas automatiquement accès.

## Environnement

- La section « Cet hôte », ajoutée à l'installation, nomme la machine sur
  laquelle ce fichier est installé.
- Le dépôt Bonsly contient `nixos/` et `home-manager/`. Le retrouver par le
  checkout déjà ouvert ou avec le skill `discover-projects`. Ne pas supposer
  de chemin.
- Une fois ce dépôt ouvert : profil système `nixos/hosts/<hôte>/`. Sur `muk`
  et `gardevoir` : profil utilisateur `home-manager/hosts/<hôte>.nix`, écrans
  `home-manager/configs/hyprland/hosts/<hôte>.lua`.

## Retrouver un projet

Utiliser le skill `discover-projects` quand le nom ou la description d'un
projet est connu, mais pas son checkout, ou quand il faut consulter un README,
un AGENTS.md, une documentation ou un fichier source sans cloner.

Le skill reconnaît d'abord les dépôts Git déjà présents par leur remote. Il
n'interroge GitHub CLI que si aucun checkout local ne correspond. Ne pas créer
de second clone et ne pas synchroniser les checkouts existants. Lire les
fichiers du checkout retenu. Sans checkout local, les lire avec
`discover-projects read`, qui interroge GitHub sans cloner.
