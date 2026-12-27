set -euo pipefail

error_plate() {
  local spec
  spec=$(jq -nc --arg msg "$1" '{
    id: "scene-error",
    eyebrow: "OLLAMA // SCÈNE",
    title_main: "Scène",
    title_accent: "indisponible",
    placeholder: "Fermer…",
    cta_label: "Fermer",
    items: [{
      id: "dismiss",
      title: $msg,
      subtitle: "Aucune action lancée",
      badge: "ERREUR",
      group: "error",
      icon: "search-x"
    }]
  }')
  greninja picker --spec "$spec" >/dev/null || true
}

active=""
if active_json=$(hyprctl activeworkspace -j 2>/dev/null); then
  active=$(jq -r '.name // ""' <<<"$active_json")
fi

sets_json='[]'
if listed=$(openvide --list-sets 2>/dev/null); then
  if jq -e 'type == "array"' >/dev/null <<<"$listed"; then
    sets_json=$listed
  fi
fi

actions=$(jq -c '
  [
    .[]
    | select(.value | type == "string" and test("^[A-Za-z0-9._+-]+$"))
    | {
        id: ("focus:" + .value),
        title: (.label // .value),
        subtitle: "Set Openvide",
        icon: "folder-git-2",
        badge: "SET",
        group: "sets"
      }
  ] + [
    {id:"panel:system", title:"Système", subtitle:"Volume, réseau, session", icon:"sliders-horizontal", badge:"PANEL", group:"panels"},
    {id:"panel:spaces", title:"Espaces", subtitle:"Changer d’espace", icon:"layers", badge:"PANEL", group:"panels"},
    {id:"panel:launcher", title:"Lanceur", subtitle:"Applications", icon:"search", badge:"PANEL", group:"panels"}
  ]
' <<<"$sets_json")

facts=$(jq -rn --arg active "$active" --argjson actions "$actions" --argjson sets "$sets_json" '
  "Espace actif: \(if $active == "" then "(inconnu)" else $active end)\n"
  + "Sets ouverts:\n"
  + (if ($sets | length) == 0 then "- aucun\n" else ([$sets[] | "- \(.label // .value)"] | join("\n")) + "\n" end)
  + "Actions autorisées, recopie l'\''id exactement:\n"
  + ([$actions[] | "- \(.id) — \(.title)"] | join("\n"))
  + "\nChoisis entre 2 et 4 actions, les plus utiles pour cet espace."
')

req=$(jq -nc --arg facts "$facts" '{
  model: "qwen3:4b",
  think: false,
  stream: false,
  format: {
    type: "object",
    properties: {
      title_main: {type: "string"},
      title_accent: {type: "string"},
      items: {
        type: "array",
        items: {
          type: "object",
          properties: {
            id: {type: "string"},
            title: {type: "string"},
            subtitle: {type: "string"}
          },
          required: ["id", "title", "subtitle"]
        }
      }
    },
    required: ["title_main", "title_accent", "items"]
  },
  options: {temperature: 0.2, num_ctx: 8192, num_predict: 400},
  messages: [
    {role: "system", content: "Tu remplis un panneau Greninja. Tu ne renvoies que le JSON du schéma. Chaque id est recopié depuis la liste. Titres courts en français."},
    {role: "user", content: $facts}
  ]
}')

# La sortie standard doit contenir uniquement la réponse JSON d’Ollama.
# Home Manager peut encore utiliser une révision antérieure de Greninja.
loading=()
if [[ "$(greninja --help 2>/dev/null)" == *"loading "* ]]; then
  loading=(greninja loading --texte "Génération de la scène" --)
fi
if ! raw=$("${loading[@]}" curl -sf --max-time 90 -H 'Content-Type: application/json' --data "$req" http://127.0.0.1:11434/api/chat); then
  error_plate "Ollama ne répond pas"
  exit 0
fi

content=$(jq -r '.message.content // empty' <<<"$raw")
spec=$(
  jq -nc --argjson actions "$actions" --arg content "$content" '
    def scene: ($content | gsub("^```(json)?[[:space:]]*|[[:space:]]*```$"; "") | fromjson);
    scene as $scene
    | [
        $scene.items[]?
        | .id as $id
        | ($actions | map(select(.id == $id)) | .[0]) as $known
        | select($known != null)
        | {
            id: $id,
            title: $known.title,
            subtitle: $known.subtitle,
            badge: $known.badge,
            group: $known.group,
            icon: $known.icon
          }
      ]
    | unique_by(.id)
    | .[0:4]
    | if length == 0 then empty else {
        id: "scene",
        eyebrow: "OLLAMA // SCÈNE",
        title_main: (if ($scene.title_main | type == "string" and length > 0) then $scene.title_main else "Choisir" end),
        title_accent: (if ($scene.title_accent | type == "string") then $scene.title_accent else "une action" end),
        placeholder: "Filtrer une action…",
        unit_singular: "action",
        unit_plural: "actions",
        cta_label: "Ouvrir",
        cta_busy: "Ouverture…",
        items: .
      } end
  ' 2>/dev/null || true
)

if [[ -z "${spec:-}" ]]; then
  error_plate "Le modèle n'a pas renvoyé une scène utilisable"
  exit 0
fi

if [[ "${GRENINJA_SCENE_DRY:-}" == 1 ]]; then
  printf '%s\n' "$spec"
  exit 0
fi

res=$(greninja picker --spec "$spec")
sel=$(jq -r '.selected // empty' <<<"$res")
[[ -n "$sel" && "$sel" != "dismiss" ]] || exit 0
jq -e --arg sel "$sel" 'map(.id) | index($sel) != null' >/dev/null <<<"$actions"

case "$sel" in
  focus:*)
    exec openvide --switch-set "${sel#focus:}"
    ;;
  panel:system)
    exec greninja system
    ;;
  panel:spaces)
    exec greninja spaces
    ;;
  panel:launcher)
    exec greninja launcher
    ;;
  *)
    exit 0
    ;;
esac
