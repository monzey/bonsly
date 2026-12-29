#!/usr/bin/env bash
set -euo pipefail

mode="${1:-}"
if [[ "${OPENVIDE_SET_AGENT:-}" == 1 ]]; then
  case "$mode" in
  --desk-tools | --open-project | --create-worktree | --launch-agent | --send-task | --draft-task)
    echo "Openvide: this agent is already running in a set. Continue in the current checkout." >&2
    exit 1
    ;;
  esac
fi

project_root="$HOME"
max_depth="4"
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
openvide_dir=$(cd -- "$script_dir/.." && pwd)
agent_menu="$script_dir/agent-menu.sh"
codex_helper="$openvide_dir/bin/openvide-codex"
[[ -x "$codex_helper" ]] || codex_helper=openvide-codex
claude_helper="$openvide_dir/bin/openvide-claude"
[[ -x "$claude_helper" ]] || claude_helper=openvide-claude

check_agent_helper() {
  if ! command -v "$1" >/dev/null; then
    printf 'Openvide: %s is missing. Use openvide.sh from the installed Openvide package (openvide/scripts/).\n' "$1" >&2
    return 1
  fi
}
project_state_dir="${XDG_CACHE_HOME:-$HOME/.cache}/openvide"

mkdir -p "$HOME/.cache/nvim"

select_hyprland_session() {
  [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || return 0
  HYPRLAND_INSTANCE_SIGNATURE=$(hyprctl instances -j | jq -er '
    if length == 1 then .[0].instance | strings | select(length > 0) else empty end
  ') || {
    echo "Openvide: cannot identify a single Hyprland session. Set HYPRLAND_INSTANCE_SIGNATURE." >&2
    return 1
  }
  export HYPRLAND_INSTANCE_SIGNATURE
}

json_list() {
  jq -Rn '[inputs | split("\t") | select(length >= 3) | select(.[0] != "") | {kind: .[0], value: .[1], label: .[2]}]'
}

get_proj() {
  local dir="$1"
  if [[ "$dir" == *".worktrees/"* ]]; then
    local branch repo_name
    branch=$(basename "$dir")
    repo_name=$(basename "$(dirname "$dir")" | sed 's/\.worktrees$//')
    echo "$repo_name-$branch"
  else
    basename "$dir"
  fi
}

monitor_count() {
  hyprctl monitors -j | jq 'length'
}

has_three_monitors() {
  (($(monitor_count) >= 3))
}

lua_string() {
  jq -cn --arg value "$1" '$value'
}

launch_on_workspace() {
  local workspace="$1"
  shift
  local command
  printf -v command '%q ' "$@"
  hyprctl dispatch "hl.dsp.exec_cmd($(lua_string "$command"), { workspace = $(lua_string "$workspace") })"
}

# Keep the graph and push commands in a drawer toggled by openvide's Git shortcut.
# Worktrees and remotes stay visible; Neovim remains the diff viewer.
ensure_lazygit() {
  local proj="$1" dir="$2" workspace="$3"
  mkdir -p "$project_state_dir"
  # All launch paths share this lock, including creation of a new project set.
  # Hold it until the compositor sees the window, so rapid calls cannot race.
  (
    flock -w 15 9 || return 1
    if hyprctl clients -j | jq -e --arg ws "$workspace" --arg class "openvide-lazygit-$proj" \
      'any(.[]; .workspace.name == $ws and (.class == $class or ((.class | ascii_downcase) == "kitty" and .title == "lazygit")))' >/dev/null; then
      return 0
    fi
    local executable="$openvide_dir/bin/lazygit" configs="${LG_CONFIG_FILE:-}"
    [[ -x "$executable" ]] || executable="lazygit"
    if [[ -z "$configs" ]]; then
      local config_dir
      config_dir=$("$executable" --print-config-dir)
      [[ ! -f "$config_dir/config.yml" ]] || configs="$config_dir/config.yml"
    fi
    configs="${configs:+$configs,}$openvide_dir/profiles/lazygit.yml"
    if [[ "$workspace" == special:* ]]; then
      launch_on_workspace "$workspace silent" kitty --class "openvide-lazygit-$proj" --title lazygit --directory "$dir" \
        env "LG_CONFIG_FILE=$configs" OPENVIDE_GIT_OVERVIEW=1 "$executable" --screen-mode normal log
    else
      launch_on_workspace "name:$workspace" kitty --class "openvide-lazygit-$proj" --title lazygit --directory "$dir" \
        env "LG_CONFIG_FILE=$configs" OPENVIDE_GIT_OVERVIEW=1 "$executable" --screen-mode normal log
    fi
    wait_for_window "$workspace" "openvide-lazygit-$proj" >/dev/null
  ) 9>"$project_state_dir/$proj.git.lock"
}

remember_project() {
  mkdir -p "$project_state_dir"
  jq -n --arg directory "$2" '{directory: $directory}' > "$project_state_dir/$1.json"
}

project_directory() {
  local directory
  directory=$(git -C "$2" rev-parse --show-toplevel 2>/dev/null) || return 1
  [[ $(get_proj "$directory") == "$1" ]] || return 1
  printf '%s\n' "$directory"
}

resolve_project_directory() {
  local proj="$1"
  shift
  [[ -n "$proj" && "$proj" != */* ]] || return 1
  local dir="" candidate pid registry
  # Sets opened before the Caelestia split still have their registry there.
  # Only import a verified Git root, never the old focus files or locks.
  for registry in "$project_state_dir" "${XDG_CACHE_HOME:-$HOME/.cache}/caelestia/openvide"; do
    [[ -f "$registry/$proj.json" ]] || continue
    candidate=$(jq -er '.directory | strings | select(startswith("/"))' "$registry/$proj.json" 2>/dev/null) || continue
    if dir=$(project_directory "$proj" "$candidate"); then
      break
    fi
  done
  # Existing sets predate the registry: inspect only processes belonging to
  # this set and accept a repository only when its project identifier matches.
  if [[ -z "$dir" ]]; then
    for pid in "$@"; do
      [[ "$pid" =~ ^[0-9]+$ ]] || continue
      candidate=$(readlink -e "/proc/$pid/cwd" 2>/dev/null) || continue
      if dir=$(project_directory "$proj" "$candidate"); then
        break
      fi
    done
  fi
  [[ -n "$dir" ]] || return 1
  remember_project "$proj" "$dir"
  printf '%s\n' "$dir"
}

ensure_terminal() {
  local proj="$1" dir="$2" workspace="$3" class
  class="openvide-terminal-$proj"
  (
    flock -w 15 9 || return 1
    if ! hyprctl clients -j | jq -e --arg ws "$workspace" --arg class "$class" \
      'any(.[]; .workspace.name == $ws and .class == $class)' >/dev/null; then
      launch_on_workspace "$workspace silent" kitty --class "$class" --directory "$dir"
      wait_for_window "$workspace" "$class" >/dev/null || return 1
    fi
  ) 9>"$project_state_dir/$proj.terminal.lock"
}

open_terminal() {
  local proj="$1" dir
  shift
  dir=$(resolve_project_directory "$proj" "$@") || return 1
  ensure_terminal "$proj" "$dir" "special:$proj-terminal" || return 1
  hyprctl dispatch "hl.dsp.workspace.toggle_special($(lua_string "$proj-terminal"))"
}

desk_tools() {
  local proj="$1" dir pid
  pid=$(hyprctl clients -j | jq -er --arg class "openvide-agent-$proj" --arg ws "$proj-code" \
    '[.[] | select((.class == $class or .class == "dev.zed.Zed") and .workspace.name == $ws)] | if length == 1 then .[0].pid else empty end') || return 1
  dir=$(resolve_project_directory "$proj" "$pid") || return 1
  ensure_lazygit "$proj" "$dir" "$proj-lazygit" || return 1
  ensure_terminal "$proj" "$dir" "name:$proj-terminal"
}

open_git() {
  local proj="$1" dir workspace
  shift
  dir=$(resolve_project_directory "$proj" "$@") || return 1
  workspace="special:$proj-lazygit"
  # Older multi-monitor sets retain their dedicated Git workspace.
  if has_three_monitors && hyprctl workspaces -j | jq -e --arg ws "$proj-opencode" 'any(.[]; .name == $ws)' >/dev/null; then
    workspace="$proj-lazygit"
  fi
  ensure_lazygit "$proj" "$dir" "$workspace"
  if [[ "$workspace" == special:* ]]; then
    hyprctl dispatch "hl.dsp.workspace.toggle_special($(lua_string "$proj-lazygit"))"
  else
    hyprctl dispatch "hl.dsp.focus({ workspace = $(lua_string "name:$workspace") })"
  fi
}

return_to_project() {
  local proj="$1" clients="$2" target="" workspace
  if [[ -f "$project_state_dir/$proj.focus.json" ]]; then
    target=$(jq -r --slurpfile saved "$project_state_dir/$proj.focus.json" --arg proj "$proj" \
      '.[] | select(.address == $saved[0].address and .workspace.name == $saved[0].workspace)
       | select(.workspace.name == ($proj + "-code") or .workspace.name == ($proj + "-opencode"))
       | .address' <<<"$clients")
  fi
  if [[ -n "$target" ]]; then
    hyprctl dispatch "hl.dsp.focus({ window = $(lua_string "address:$target") })"
    return
  fi
  workspace=$(jq -r --arg proj "$proj" \
    '[.[] | .workspace.name | select(. == ($proj + "-code") or . == ($proj + "-opencode"))] | sort | .[0] // empty' <<<"$clients")
  [[ -n "$workspace" ]] || workspace="$proj-code"
  hyprctl dispatch "hl.dsp.focus({ workspace = $(lua_string "name:$workspace") })"
}

toggle_project_tool() {
  local tool="$1"
  [[ "$tool" == lazygit || "$tool" == terminal || "$tool" == editor ]] || return 1
  mkdir -p "$project_state_dir"
  (
    # Tool shortcuts share the lock, including window creation and focus changes.
    # Query Hyprland inside it so queued keypresses never use stale QML state.
    flock -w 30 8 || return 1
    local monitor workspace special proj clients active target target_workspace
    monitor=$(hyprctl monitors -j | jq -c '.[] | select(.focused)')
    workspace=$(jq -r '.activeWorkspace.name // ""' <<<"$monitor")
    special=$(jq -r '.specialWorkspace.name // ""' <<<"$monitor")
    [[ -z "$special" || "$special" =~ ^special:.+-(lazygit|terminal)$ ]] || return 0
    # The underlying workspace defines the set, even if an old drawer is visible.
    if [[ "$workspace" =~ ^(.+)-(code|opencode|lazygit|terminal)$ ]]; then
      proj="${BASH_REMATCH[1]}"
    elif [[ "$special" =~ ^special:(.+)-(lazygit|terminal)$ ]]; then
      proj="${BASH_REMATCH[1]}"
    else
      return 0
    fi
    clients=$(hyprctl clients -j)
    local -a pids
    mapfile -t pids < <(jq -r --arg proj "$proj" \
      '.[] | select(.workspace.name as $ws |
        ["code", "opencode", "lazygit", "terminal"] | any(. as $suffix |
          $ws == ($proj + "-" + $suffix) or $ws == ("special:" + $proj + "-" + $suffix))) | .pid' <<<"$clients")
    if [[ "$tool" == editor ]]; then
      if [[ -n "$special" ]]; then
        hyprctl dispatch "hl.dsp.workspace.toggle_special($(lua_string "${special#special:}"))"
      fi
      open_editor "$proj" "$clients" "${pids[@]}"
      return
    fi
    if [[ -z "$special" && ( "$workspace" == "$proj-code" || "$workspace" == "$proj-opencode" ) ]]; then
      active=$(hyprctl activewindow -j)
      jq -n --arg ws "$workspace" --arg address "$(jq -r '.address // ""' <<<"$active")" \
        '{workspace: $ws, address: $address}' > "$project_state_dir/$proj.focus.json"
    fi
    # Identify the process itself, rather than relying on workspace window counts.
    # Legacy Lazygit windows have a generic Kitty class and a project workspace.
    target=$(jq -c --arg class "openvide-$tool-$proj" --arg tool "$tool" --arg name "$proj-$tool" \
      '[.[] | select(.class == $class or
        ($tool == "lazygit" and (.class | ascii_downcase) == "kitty" and .title == "lazygit"
         and (.workspace.name == $name or .workspace.name == ("special:" + $name))))][0] // empty' <<<"$clients")
    target_workspace=""
    [[ -z "$target" ]] || target_workspace=$(jq -r '.workspace.name' <<<"$target")
    # Close the visible drawer explicitly before showing another one.
    if [[ -n "$special" ]]; then
      hyprctl dispatch "hl.dsp.workspace.toggle_special($(lua_string "${special#special:}"))"
    fi
    if [[ -n "$target" ]]; then
      if [[ "$target_workspace" == "${special:-$workspace}" ]]; then
        return_to_project "$proj" "$clients"
      elif [[ "$target_workspace" == special:* ]]; then
        hyprctl dispatch "hl.dsp.workspace.toggle_special($(lua_string "${target_workspace#special:}"))"
      else
        hyprctl dispatch "hl.dsp.focus({ window = $(lua_string "address:$(jq -r '.address' <<<"$target")") })"
      fi
      return
    fi
    if [[ "$tool" == terminal ]]; then
      open_terminal "$proj" "${pids[@]}"
    else
      open_git "$proj" "${pids[@]}"
    fi
  ) 8>"$project_state_dir/tools.lock"
}

launch_neovide() {
  local proj="$1" dir="$2" socket="$3" compact="$4"
  launch_on_workspace "name:$proj-code" env \
    OPENVIDE_NVIM_PROFILE="$openvide_dir/profiles/neovim.lua" OPENVIDE_NVIM_COMPACT="$compact" \
    neovide --chdir "$dir" -- --listen "$socket" -c 'lua dofile(vim.env.OPENVIDE_NVIM_PROFILE)'
}

open_editor() {
  local proj="$1" clients="$2" dir target socket compact=1
  shift 2
  dir=$(resolve_project_directory "$proj" "$@") || return 1
  target=$(jq -r --arg ws "$proj-code" \
    '[.[] | select(.workspace.name == $ws and (.class | ascii_downcase) == "neovide")][0].address // empty' <<<"$clients")
  if [[ -n "$target" ]]; then
    hyprctl dispatch "hl.dsp.focus({ window = $(lua_string "address:$target") })"
    return
  fi
  socket="$HOME/.cache/nvim/$proj.pipe"
  rm -f -- "$socket"
  if jq -e --arg ws "$proj-opencode" 'any(.[]; .workspace.name == $ws)' <<<"$clients" >/dev/null; then
    compact=0
  fi
  hyprctl dispatch "hl.dsp.focus({ workspace = $(lua_string "name:$proj-code") })"
  launch_neovide "$proj" "$dir" "$socket" "$compact"
  wait_for_window "$proj-code" neovide >/dev/null
}

wait_for_window() {
  local workspace="$1" class="$2" window attempt
  for ((attempt = 0; attempt < 100; attempt++)); do
    window=$(hyprctl clients -j | jq -c --arg ws "$workspace" --arg class "$class" \
      '[.[] | select(.workspace.name == $ws and (.class | ascii_downcase) == ($class | ascii_downcase))][0] // empty')
    if [[ -n "$window" ]]; then
      printf '%s\n' "$window"
      return
    fi
    sleep 0.1
  done
  return 1
}

zed_data_dir() {
  printf '%s/openvide/zed/%s\n' "${XDG_DATA_HOME:-$HOME/.local/share}" "$1"
}

# Bubblewrap can break Hyprland's PID tracking for the initial workspace rule.
# Only move the Zed instance launched for this checkout, even with other Zed windows open.
place_zed_window() {
  local workspace="$1" data_dir="$2" attempt pid address current
  for ((attempt = 0; attempt < 100; attempt++)); do
    while read -r pid address current; do
      [[ -r "/proc/$pid/cmdline" ]] || continue
      grep -Fxzq -- "$data_dir" "/proc/$pid/cmdline" || continue
      if [[ "$current" != "$workspace" ]]; then
        hyprctl dispatch "hl.dsp.window.move({ window = $(lua_string "address:$address"), workspace = $(lua_string "name:$workspace"), follow = false })" || return 1
      fi
      return 0
    done < <(hyprctl clients -j | jq -r '.[] | select(.class == "dev.zed.Zed") | [.pid, .address, .workspace.name] | @tsv')
    sleep 0.1
  done
  echo "Openvide: timed out waiting for the Zed window." >&2
  return 1
}

launch_agent_window() {
  local dir="$1" agent="$2" launch_mode="${3:-}" proj workspace editor agent_window class clients monitors
  local -a agent_command=("$agent")
  proj=$(get_proj "$dir")
  workspace="$proj-code"
  class="openvide-agent-$proj"
  if [[ "$agent" == zeditor ]]; then
    # Keep Zed from forwarding the checkout to an existing, unsandboxed process.
    class=dev.zed.Zed
    local data_dir
    data_dir=$(zed_data_dir "$proj")
    mkdir -p "$data_dir"
    if [[ ! -e "$data_dir/config" && ! -L "$data_dir/config" ]]; then
      ln -sT "${XDG_CONFIG_HOME:-$HOME/.config}/zed" "$data_dir/config"
    fi
    # Zed skips restoring other windows for a CLI request that waits for the opened checkout.
    agent_command=(zeditor --foreground --new --wait --user-data-dir "$data_dir" "$dir")
  elif [[ "$agent" == codex ]]; then
    check_agent_helper "$codex_helper" || return 1
    agent_command=("$codex_helper" launch "$dir")
  elif [[ "$agent" == claude ]]; then
    check_agent_helper "$claude_helper" || return 1
    agent_command=("$claude_helper" launch "$dir")
  fi
  if [[ "$launch_mode" == set ]]; then
    local skill_dir bwrap_path setpriv_path runtime_dir="${XDG_RUNTIME_DIR:-/run/user/$UID}"
    bwrap_path=$(command -v bwrap) || return 1
    setpriv_path=$(command -v setpriv) || return 1
    # Bubblewrap rejects capabilities inherited from Hyprland.
    # Keep the terminal and the native handoff sockets available to the agent.
    local -a sandbox=("$setpriv_path" --inh-caps=-all --ambient-caps=-all --
      "$bwrap_path" --bind / / --dev-bind /dev /dev
      --tmpfs "$openvide_dir/scripts" --tmpfs "$runtime_dir/hypr" --tmpfs "$runtime_dir/greninja")
    # Home Manager links all agent skill directories to this same target.
    if skill_dir=$(realpath -e -- "$HOME/.agents/skills/openvide" 2>/dev/null); then
      sandbox+=(--tmpfs "$skill_dir")
    fi
    agent_command=(env OPENVIDE_SET_AGENT=1 "${sandbox[@]}" -- "${agent_command[@]}")
  fi
  local -a terminal=()
  if [[ "$agent" != zeditor ]]; then
    terminal=(kitty --class "$class" --directory "$dir" --hold)
  fi

  if [[ "$launch_mode" == set ]]; then
    launch_on_workspace "name:$workspace silent" "${terminal[@]}" "${agent_command[@]}"
    if [[ "$agent" == zeditor ]]; then
      place_zed_window "$workspace" "$data_dir"
      return
    fi
    if ! wait_for_window "$workspace" "$class" >/dev/null; then
      printf 'Openvide: timed out waiting for the agent window.\n' >&2
      return 1
    fi
    return
  fi

  monitors=$(monitor_count 2>/dev/null || true)
  if [[ "$monitors" != 1 && "$monitors" != 2 ]] ||
    ! hyprctl workspaces -j | jq -e --arg ws "$workspace" 'any(.[]; .name == $ws)' >/dev/null; then
    if [[ "$agent" == zeditor ]]; then
      "${agent_command[@]}"
    else
      "${terminal[@]}" --detach "${agent_command[@]}"
    fi
    sleep 0.5
    return
  fi

  # Wait for the editor to map before arranging the selected agent beside it.
  if ! editor=$(wait_for_window "$workspace" neovide); then
    launch_on_workspace "name:$workspace" "${terminal[@]}" "${agent_command[@]}"
    return
  fi

  hyprctl dispatch "hl.dsp.focus({ window = \"address:$(jq -r '.address' <<<"$editor")\" })"
  hyprctl dispatch 'hl.dsp.layout("preselect r")'
  launch_on_workspace "name:$workspace" "${terminal[@]}" "${agent_command[@]}"
  if ! agent_window=$(wait_for_window "$workspace" "$class"); then
    printf 'Openvide: timed out waiting for the agent window.\n' >&2
    return 1
  fi

  # Only arrange the initial pair, leaving additional user windows alone.
  clients=$(hyprctl clients -j | jq -c --arg ws "$workspace" \
    '[.[] | select(.workspace.name == $ws and .floating == false)]')
  [[ $(jq 'length' <<<"$clients") == 2 ]] || return 0
  hyprctl dispatch "hl.dsp.focus({ window = \"address:$(jq -r '.address' <<<"$agent_window")\" })"
  # Correct the split if another window consumed the one-shot preselection.
  if jq -e '.[0].at[0] == .[1].at[0]' <<<"$clients" >/dev/null; then
    hyprctl dispatch 'hl.dsp.layout("togglesplit")'
    clients=$(hyprctl clients -j | jq -c --arg ws "$workspace" \
      '[.[] | select(.workspace.name == $ws and .floating == false)]')
  fi
  if jq -e --arg class "$class" \
    '(map(select(.class == $class))[0].at[0]) < (map(select(.class != $class))[0].at[0])' <<<"$clients" >/dev/null; then
    hyprctl dispatch 'hl.dsp.layout("swapsplit")'
  fi
  # Dwindle uses twice the left window's share: 1.3 gives the editor 65%.
  hyprctl dispatch 'hl.dsp.layout("splitratio 1.3 exact")'
}

switch_set() {
  local proj="$1" workspaces target
  [[ -n "$proj" ]] || exit 0
  workspaces=$(hyprctl workspaces -j)
  # New sets contain only the code workspace until a tool is requested.
  # Apply the old monitor arrangement only to a complete legacy set.
  if [[ $(hostname -s) == muk ]] && jq -e --arg proj "$proj" \
    'any(.[]; .name == ($proj + "-code")) and all(.[]; .name != ($proj + "-opencode"))' <<<"$workspaces" >/dev/null &&
    hyprctl monitors -j | jq -e 'any(.[]; .name == "DP-5")' >/dev/null; then
    hyprctl dispatch "hl.dsp.workspace.move({ workspace = $(lua_string "name:$proj-code"), monitor = \"DP-5\" })"
  elif has_three_monitors && jq -e --arg proj "$proj" \
    'map(.name) | contains([$proj + "-code", $proj + "-opencode", $proj + "-lazygit"])' <<<"$workspaces" >/dev/null; then
    hyprctl dispatch "hl.dsp.workspace.move({ workspace = $(lua_string "name:$proj-lazygit"), monitor = \"DP-6\" })"
    hyprctl dispatch "hl.dsp.workspace.move({ workspace = $(lua_string "name:$proj-code"), monitor = \"DP-7\" })"
    hyprctl dispatch "hl.dsp.workspace.move({ workspace = $(lua_string "name:$proj-opencode"), monitor = \"DP-5\" })"
    hyprctl dispatch 'hl.dsp.focus({ monitor = "DP-6" })'
    hyprctl dispatch "hl.dsp.focus({ workspace = $(lua_string "name:$proj-lazygit") })"
    hyprctl dispatch 'hl.dsp.focus({ monitor = "DP-5" })'
    hyprctl dispatch "hl.dsp.focus({ workspace = $(lua_string "name:$proj-opencode") })"
    hyprctl dispatch 'hl.dsp.focus({ monitor = "DP-7" })'
  fi
  target=$(jq -er --arg code "$proj-code" --arg agent "$proj-opencode" \
    'map(.name) | if index($code) then $code elif index($agent) then $agent else empty end' <<<"$workspaces") || return 1
  hyprctl dispatch "hl.dsp.focus({ workspace = $(lua_string "name:$target") })"
}

list_workspaces() {
  hyprctl workspaces -j | jq '
    [.[] | select((.name | test("^steam-[0-9]+$|^dynamic-.+-workspace$")) and .windows > 0)]
    | sort_by(.name)
    | map({kind: .monitor, value: (.id | tostring),
        label: (if (.name | startswith("dynamic-")) then (.name | ltrimstr("dynamic-") | rtrimstr("-workspace")) else .name end),
        icon: "space_dashboard"})
  '
}

switch_workspace() {
  local id="$1" name monitor selector
  name=$(hyprctl workspaces -j | jq -er --arg id "$id" '.[] | select((.id | tostring) == $id) | .name') || return 1
  if [[ "$name" == special:* ]]; then
    monitor=$(hyprctl monitors -j | jq -r --arg name "$name" '.[] | select(.specialWorkspace.name == $name) | .name')
    if [[ -n "$monitor" ]]; then
      hyprctl dispatch "hl.dsp.focus({ monitor = $(lua_string "$monitor") })"
    else
      hyprctl dispatch "hl.dsp.workspace.toggle_special($(lua_string "${name#special:}"))"
    fi
    return
  fi
  selector="$id"
  [[ "$id" == -* ]] && selector="name:$name"
  hyprctl dispatch "hl.dsp.focus({ workspace = $(lua_string "$selector") })"
}

list_projects() {
  {
    printf 'action\t__new_worktree__\t[nouveau worktree]\n'
    # Newest .git activity first. Equal times stay in path order.
    (find "$project_root" -maxdepth "$max_depth" -name ".git" -not -path "*/node_modules/*" -printf '%T@\t%p\n' 2>/dev/null || true) |
      while IFS=$'\t' read -r mtime path; do
        repo=${path%/.git}
        repo=${repo#"$HOME"/}
        printf '%s\t%s\n' "$mtime" "$repo"
      done |
      sort -t $'\t' -k1,1nr -k2,2 |
      while IFS=$'\t' read -r _mtime repo; do
        [[ -n "$repo" ]] || continue
        printf 'project\t%s\t%s\n' "$repo" "$repo"
      done
  } | json_list
}

list_repos() {
  (find "$project_root" -maxdepth "$max_depth" -name ".git" -type d -not -path "*/node_modules/*" 2>/dev/null || true) |
    sed 's|/.git$||' |
    sed "s|^$HOME/||" |
    sort |
    while IFS= read -r repo; do printf 'repo\t%s\t%s\n' "$repo" "$repo"; done |
    json_list
}

# Remote holding the shared branches: `upstream` when the checkout is a fork,
# otherwise `origin`. Prints nothing for a repository without these remotes.
source_remote() {
  local remote
  for remote in upstream origin; do
    if git -C "$1" remote get-url "$remote" >/dev/null 2>&1; then
      printf '%s\n' "$remote"
      return 0
    fi
  done
}

list_branches() {
  local repo="$1"
  local repo_path="$HOME/$repo"
  local remote
  remote=$(source_remote "$repo_path")
  {
    printf 'action\t__new_branch__\t[nouvelle branche]\n'
    if [[ -n "$remote" ]]; then
      git -C "$repo_path" for-each-ref --format='%(refname:lstrip=3)' "refs/remotes/$remote" 2>/dev/null |
        grep -vx 'HEAD' |
        sort |
        while IFS= read -r branch; do printf 'branch\t%s\t%s\n' "$branch" "$branch"; done ||
        true
    fi
  } | json_list
}

list_sets() {
  hyprctl workspaces -j |
    jq -r '.[] | .name | select(endswith("-code") or endswith("-opencode")) | sub("-(open)?code$"; "")' |
    sort -u |
    while IFS= read -r proj; do printf 'set\t%s\t%s\n' "$proj" "$proj"; done |
    json_list
}

open_project() {
  local rel="$1"
  local agent="${2:-}"
  local dir
  dir=$(realpath "$HOME/$rel")
  [[ -d "$dir" ]] || exit 0
  select_hyprland_session || return 1

  local proj
  proj=$(get_proj "$dir")
  mkdir -p "$project_state_dir"
  (
    flock -w 20 9 || return 1
    local clients previous
    clients=$(hyprctl clients -j)
    if jq -e --arg proj "$proj" 'any(.[]; .workspace.name == ($proj + "-code") or .workspace.name == ($proj + "-opencode"))' <<<"$clients" >/dev/null &&
      [[ -f "$project_state_dir/$proj.json" ]]; then
      previous=$(jq -r '.directory // empty' "$project_state_dir/$proj.json")
      if [[ "$previous" != "$dir" ]]; then
        printf 'Openvide: set %s is already associated with %s.\n' "$proj" "$previous" >&2
        return 1
      fi
    fi
    remember_project "$proj" "$dir"
    if jq -e --arg class "openvide-agent-$proj" --arg code "$proj-code" --arg agent "$proj-opencode" \
      'any(.[]; (.class == $class or .class == "dev.zed.Zed") and (.workspace.name == $code or .workspace.name == $agent))' <<<"$clients" >/dev/null; then
      return 0
    fi
    bash "$agent_menu" --check "$dir" "$agent"
    launch_agent_window "$dir" "$agent" set
  ) 9>"$project_state_dir/$proj.set.lock"
}

# Start point of a new branch: the requested base (`<remote>/<base>`, else any
# commit-ish), or the shared remote's default branch. Never a local branch that
# may lag behind, unless the repository has no remote at all.
resolve_base() {
  local repo_path="$1" remote="$2" base="$3" ref
  if [[ -n "$base" ]]; then
    for ref in ${remote:+"$remote/$base"} "$base"; do
      if git -C "$repo_path" rev-parse --verify --quiet "$ref^{commit}" >/dev/null; then
        printf '%s\n' "$ref"
        return 0
      fi
    done
    return 1
  fi
  if [[ -n "$remote" ]]; then
    ref=$(git -C "$repo_path" symbolic-ref --quiet --short "refs/remotes/$remote/HEAD" 2>/dev/null || true)
    for ref in $ref "$remote/main" "$remote/master"; do
      if git -C "$repo_path" rev-parse --verify --quiet "$ref^{commit}" >/dev/null; then
        printf '%s\n' "$ref"
        return 0
      fi
    done
  fi
  ref=$(git -C "$repo_path" branch --show-current 2>/dev/null || true)
  printf '%s\n' "${ref:-main}"
}

create_worktree() {
  local repo="$1"
  local branch="$2"
  local wt_name="${3:-$2}"
  local agent="${4:-}"
  local base_arg="${5:-}"
  local repo_path="$HOME/$repo"
  local repo_parent repo_name wt_dir wt_path base remote

  [[ -d "$repo_path" && -n "$branch" ]] || exit 0
  bash "$agent_menu" --check "$repo_path" "$agent"

  # Refresh the shared branches first: a stale fork or local branch must not
  # become the start point. Offline, keep going with the last fetched refs.
  remote=$(source_remote "$repo_path")
  if [[ -n "$remote" ]] && ! GIT_TERMINAL_PROMPT=0 timeout 60 git -C "$repo_path" fetch --quiet "$remote"; then
    printf 'Openvide: git fetch %s failed; using the last fetched branches.\n' "$remote" >&2
  fi

  repo_parent=$(dirname "$repo_path")
  repo_name=$(basename "$repo_path")
  if [[ "$repo_parent" == *".worktrees" ]]; then
    wt_dir="$repo_parent"
  else
    wt_dir="$repo_parent/$repo_name.worktrees"
  fi

  wt_path="$wt_dir/$wt_name"

  if git -C "$repo_path" show-ref --verify --quiet "refs/heads/$branch"; then
    mkdir -p "$wt_dir"
    git -C "$repo_path" worktree add "$wt_path" "$branch"
  elif [[ -n "$remote" ]] && git -C "$repo_path" show-ref --verify --quiet "refs/remotes/$remote/$branch"; then
    mkdir -p "$wt_dir"
    git -C "$repo_path" worktree add --track -b "$branch" "$wt_path" "$remote/$branch"
  else
    base=$(resolve_base "$repo_path" "$remote" "$base_arg") || {
      printf 'Openvide: base %s not found in %s.\n' "$base_arg" "$repo" >&2
      exit 1
    }
    # The new branch does not track its base, so a bare `git push` cannot
    # target the shared default branch.
    mkdir -p "$wt_dir"
    git -C "$repo_path" worktree add --no-track -b "$branch" "$wt_path" "$base"
  fi

  open_project "${wt_path#$HOME/}" "$agent"
}

send_task() {
  local rel="$1" file="$2" dir proj clients window_pid helper
  dir=$(realpath -- "$HOME/$rel")
  proj=$(get_proj "$dir")
  clients=$(hyprctl clients -j) || {
    echo "Openvide: cannot access the Hyprland session to locate the agent window. No message sent." >&2
    return 1
  }
  window_pid=$(jq -er --arg class "openvide-agent-$proj" --arg code "$proj-code" --arg agent "$proj-opencode" \
    '[.[] | select(.class == $class and (.workspace.name == $code or .workspace.name == $agent))] | if length == 1 then .[0].pid else empty end' <<<"$clients") || {
    echo "Openvide: expected exactly one agent window in the selected set." >&2
    return 1
  }
  helper="$codex_helper"
  if command -v "$claude_helper" >/dev/null && "$claude_helper" owns "$dir" --window-pid "$window_pid" 2>/dev/null; then
    helper="$claude_helper"
  fi
  check_agent_helper "$helper" || return 1
  if [[ "$file" == - ]]; then
    "$helper" send "$dir" --window-pid "$window_pid"
  else
    "$helper" send "$dir" --window-pid "$window_pid" < "$file"
  fi
}

draft_task() {
  local rel="$1" file="$2" dir proj data_dir clients window_pid
  dir=$(realpath -e -- "$HOME/$rel") || return 1
  proj=$(get_proj "$dir")
  if ! jq -e --arg dir "$dir" '.directory == $dir' "$project_state_dir/$proj.json" >/dev/null 2>&1; then
    echo "Openvide: this checkout has no registered set. No Zed draft requested." >&2
    return 1
  fi
  select_hyprland_session || return 1
  clients=$(hyprctl clients -j) || return 1
  window_pid=$(jq -er --arg ws "$proj-code" '
    [.[] | select(.class == "dev.zed.Zed")] as $zed |
    [$zed[] | select(.workspace.name == $ws)] |
    select(length == 1) | .[0].pid as $pid |
    select([$zed[] | select(.pid == $pid)] | length == 1) | $pid
  ' <<<"$clients") || {
    echo "Openvide: expected a single Zed window for this set. No Zed draft requested." >&2
    return 1
  }
  data_dir=$(zed_data_dir "$proj")
  if ! grep -Fxzq -- "$data_dir" "/proc/$window_pid/cmdline"; then
    echo "Openvide: the Zed window does not belong to this set. No Zed draft requested." >&2
    return 1
  fi
  if [[ "$file" != - ]]; then
    exec < "$file"
  fi
  # Zed's local URL listener accepts a 1024-byte datagram and has no reply.
  # Send directly to the running instance so a stale socket cannot spawn Zed.
  python3 -c '
import json
import socket
import sys
from urllib.parse import urlencode

try:
    raw_prompt = sys.stdin.buffer.read(1025)
    if len(raw_prompt) > 1024:
        raise ValueError("the draft exceeds the Zed socket limit of 1024 bytes")
    prompt = raw_prompt.decode("utf-8")
    if not prompt.strip() or "\0" in prompt:
        raise ValueError("the draft must be nonempty UTF-8 text without NUL bytes")
    url = ("zed://agent?" + urlencode({"prompt": prompt})).encode("ascii")
    if len(url) > 1024:
        raise ValueError("the encoded draft exceeds the Zed socket limit of 1024 bytes")
    with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as sender:
        sender.settimeout(2)
        sender.sendto(url, sys.argv[1])
except (OSError, ValueError) as error:
    sys.exit(f"Openvide: no Zed draft requested: {error}")
print(json.dumps({"status": "draft-requested", "acknowledged": False}))
' "$data_dir/zed-stable.sock"
}

case "$mode" in
--list-agents) bash "$agent_menu" --list ;;
--list-projects) list_projects ;;
--list-repos) list_repos ;;
--list-branches) list_branches "${2:-}" ;;
--list-sets) list_sets ;;
--list-workspaces) list_workspaces ;;
--switch-workspace) switch_workspace "${2:-}" ;;
--open-project) open_project "${2:-}" "${3:-}" ;;
--open-git) open_git "${2:-}" "${@:3}" ;;
--open-terminal) open_terminal "${2:-}" "${@:3}" ;;
--toggle-tool) toggle_project_tool "${2:-}" ;;
--desk-tools) desk_tools "${2:?set required}" ;;
--switch-set) switch_set "${2:-}" ;;
--launch-agent) launch_agent_window "${2:-}" "${3:-}" ;;
--create-worktree) create_worktree "${2:-}" "${3:-}" "${4:-${3:-}}" "${5:-}" "${6:-}" ;;
--send-task) send_task "${2:?project relative to HOME required}" "${3:--}" ;;
--draft-task) draft_task "${2:?project relative to HOME required}" "${3:--}" ;;
*)
  echo "Usage: openvide.sh --list-agents|--list-projects|--list-repos|--list-branches|--list-sets|--list-workspaces|--switch-workspace|--open-project|--open-git|--open-terminal|--toggle-tool|--desk-tools|--switch-set|--launch-agent|--create-worktree|--send-task|--draft-task" >&2
  exit 1
  ;;
esac
