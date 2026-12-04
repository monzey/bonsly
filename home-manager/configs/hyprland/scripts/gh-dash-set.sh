#!/usr/bin/env bash
set -euo pipefail

state_dir="${XDG_CACHE_HOME:-$HOME/.cache}/hypr"
mkdir -p "$state_dir"
exec 9>"$state_dir/gh-dash-set.lock"
flock -w 30 9

dispatch() {
  hyprctl dispatch "$1" >/dev/null
}

lua_string() {
  jq -cn --arg value "$1" '$value'
}

monitors=$(hyprctl monitors -j)
# The laptop panel can remain enabled alongside the three desk monitors.
if jq -e 'length >= 3 and any(.[]; .name == "DP-7") and any(.[]; .name == "DP-5")' \
  <<<"$monitors" >/dev/null; then
  middle=DP-7
else
  middle=$(jq -r '.[] | select(.focused) | .name' <<<"$monitors")
fi

gh_dash_window() {
  hyprctl clients -j | jq -r '[.[] | select(.class == "gh-dash")][0].address // empty'
}

window=$(gh_dash_window)
if [[ -z "$window" ]]; then
  command='kitty --class gh-dash --directory "$HOME/rg" -e gh dash'
  dispatch "hl.dsp.exec_cmd($(lua_string "$command"), { workspace = \"9 silent\" })"
  for ((attempt = 0; attempt < 100; attempt++)); do
    window=$(gh_dash_window)
    [[ -z "$window" ]] || break
    sleep 0.1
  done
  if [[ -z "$window" ]]; then
    printf 'Timed out waiting for gh-dash.\n' >&2
    exit 1
  fi
fi
dispatch "hl.dsp.window.move({ window = $(lua_string "address:$window"), workspace = \"9\", follow = false })"
dispatch "hl.dsp.workspace.move({ workspace = 9, monitor = $(lua_string "$middle") })"
dispatch "hl.dsp.focus({ monitor = $(lua_string "$middle") })"
special=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .specialWorkspace.name // empty')
if [[ -n "$special" ]]; then
  dispatch "hl.dsp.workspace.toggle_special($(lua_string "${special#special:}"))"
fi
dispatch 'hl.dsp.focus({ workspace = 9 })'
