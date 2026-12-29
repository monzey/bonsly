#!/usr/bin/env bash
set -euo pipefail

list_agents() {
  printf '%s\n' '[
    {"kind":"agent","value":"zeditor","label":"Zed","subtitle":"Éditeur avec agents ACP","badge":"ACP","icon":"terminal"},
    {"kind":"agent","value":"agy","label":"Antigravity (agy)","subtitle":"Agent CLI Google Antigravity","badge":"AGENT","icon":"terminal"},
    {"kind":"agent","value":"claude","label":"Claude Code","subtitle":"Agent CLI Anthropic","badge":"AGENT","icon":"terminal"},
    {"kind":"agent","value":"codex","label":"Codex","subtitle":"Agent CLI OpenAI","badge":"AGENT","icon":"terminal"},
    {"kind":"agent","value":"opencode","label":"OpenCode","subtitle":"Agent CLI OpenCode","badge":"AGENT","icon":"terminal"},
    {"kind":"agent","value":"grok","label":"Grok","subtitle":"Agent CLI xAI","badge":"AGENT","icon":"terminal"},
    {"kind":"agent","value":"copilot","label":"Copilot","subtitle":"Agent CLI GitHub","badge":"AGENT","icon":"terminal"}
  ]'
}

check_agent() {
  local repo="$1"
  local agent="$2"

  [[ -d "$repo" ]] || {
    printf 'Repository not found: %s\n' "$repo" >&2
    exit 1
  }

  if ! list_agents | jq -e --arg agent "$agent" 'any(.[]; .value == $agent)' >/dev/null; then
    printf 'Unknown agent: %s\n' "$agent" >&2
    exit 1
  fi

  if [[ "$agent" != zeditor ]] && ! command -v kitty >/dev/null; then
    printf 'Missing dependency: kitty\n' >&2
    exit 1
  fi

  command -v "$agent" >/dev/null || {
    printf 'Agent not found: %s\n' "$agent" >&2
    exit 1
  }
}

launch_agent() {
  local repo="$1" agent="$2" script_dir
  check_agent "$repo" "$agent"
  script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
  bash "$script_dir/openvide.sh" --launch-agent "$repo" "$agent"
}

case "${1:-}" in
--list)
  list_agents
  exit 0
  ;;
--launch)
  launch_agent "${2:-}" "${3:-}"
  exit 0
  ;;
--check)
  check_agent "${2:-}" "${3:-}"
  exit 0
  ;;
  *)
    printf 'Usage: agent-menu.sh --list|--launch <repo> <agent>|--check <repo> <agent>\n' >&2
    exit 1
    ;;
esac
