---
name: discover-projects
description: >
  Retrouve un dépôt à partir de son nom ou de sa description. Cherche d'abord
  les checkouts Git locaux, reconnus par leur remote, puis GitHub CLI.
  Utiliser quand le checkout est inconnu, ou pour lire un README, un AGENTS.md,
  une documentation ou un fichier distant sans cloner. Ne pas l'utiliser si
  le checkout de la tâche est déjà ouvert.
---

# Découvrir un projet

Le programme est `discover-projects`. S'il n'est pas dans le PATH, exécuter
`python3` sur `scripts/discover.py` de ce skill, avec les mêmes arguments.

## Trouver

`discover-projects find <nom ou description>`

La sortie est un objet JSON. Chaque élément de `matches` est un dépôt.

- `source` vaut `local` pour un checkout déjà présent, `github` pour un dépôt
  du compte GitHub CLI, et `github-search` pour une recherche GitHub plus large.
- Les checkouts qui partagent le même remote forment un seul résultat.
  `needs_choice` est vrai quand plusieurs clones indépendants existent :
  ne pas en choisir un au hasard, ne pas les synchroniser et ne pas en
  supprimer. Utiliser le checkout déjà ouvert pour la tâche, ou demander.
- Un worktree lié n'est pas un second dépôt. `primary` désigne le checkout à
  lire quand `needs_choice` est faux.
- Aucun `git fetch`, `git pull` ou `git clone`.

La recherche locale part de `$HOME`. Elle ignore les dossiers cachés et les
dossiers `node_modules`, `target`, `dist`, `result`, `vendor` et `venv`.

## Lire sans cloner

Si un checkout `primary` existe, lire ses fichiers sur place : `README.md` ou
`README`, `AGENTS.md`, puis le dossier `docs/` s'il existe.

Sinon :

`discover-projects read <propriétaire/nom> [chemin]`

Sans chemin, la commande renvoie le README, `AGENTS.md` et la liste de `docs/`.
Avec un chemin, elle renvoie ce fichier, ou les noms contenus dans le dossier.
Le contenu vient de l'API GitHub. Rien n'est cloné. Un fichier de plus d'un
mégaoctet n'est pas renvoyé par cette API : le dire plutôt que de cloner.

Si `read` se termine avec le code 2, les clones locaux sont ambigus. Passer le
chemin du checkout choisi comme sélecteur pour lire celui-là.
