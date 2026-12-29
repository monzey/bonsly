# Tools

Les commandes disponibles sont celles que Nix place sur le PATH du gateway.

## Openvide et Zed

Quand l'utilisateur demande de préparer une tâche dans un set Zed en
arrière-plan, résous le dépôt ou le worktree et utilise son chemin relatif
au dossier personnel. Utilise `exec` sur l'hôte du gateway et exécute
`openvide --open-project <chemin> zeditor`,
puis `openvide --draft-task <chemin> <fichier-utf8>` si l'ouverture réussit.
Le texte peut aussi être passé sur l'entrée standard avec `-`.

Garde le workspace courant. Un résultat `draft-requested` confirme l'envoi
de la demande au socket, et l'utilisateur soumet lui-même le brouillon dans
Zed. Si un autre agent occupe le set, signale le blocage et laisse sa session
ouverte.
