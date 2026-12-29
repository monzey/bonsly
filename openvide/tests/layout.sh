#!/usr/bin/env bash
set -euo pipefail

# Accept either the source openvide directory or <package>/share/openvide.
openvide="${1:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"
for file in scripts/openvide.sh scripts/agent-menu.sh profiles/neovim.lua profiles/lazygit.yml; do
  [[ -r "$openvide/$file" ]]
done

temporary=$(mktemp -d)
trap 'rm -rf -- "$temporary"' EXIT
mkdir -p "$temporary/bin" "$temporary/home/fixture"
cat > "$temporary/bin/hyprctl" <<'MOCK'
#!/usr/bin/env bash
case "$1" in
  instances)
    if [[ -v OPENVIDE_TEST_INSTANCES ]]; then
      printf '%s\n' "$OPENVIDE_TEST_INSTANCES"
    else
      echo '[{"instance":"openvide-test"}]'
    fi
    ;;
  monitors)
    jq -n --arg workspace "${OPENVIDE_TEST_ACTIVE:-fixture-code}" --argjson count "${OPENVIDE_TEST_MONITORS:-2}" \
      '[{"focused":true,"activeWorkspace":{"name":$workspace},"specialWorkspace":{"name":""}}] + [range($count - 1) | {}]'
    ;;
  workspaces)
    jq -n --argjson mapped "$(if [[ -f "$OPENVIDE_TEST_AGENT_MAPPED" ]]; then echo true; else echo false; fi)" '
      [{"id":-1337,"name":"fixture-code","monitor":"DP-2"},
       {"id":-1338,"name":"steam-42","monitor":"DP-1","windows":1},
       {"id":-1339,"name":"steam-other","monitor":"DP-1"},
       {"id":-1340,"name":"dynamic-Recherche-workspace","monitor":"DP-2","windows":1},
       {"id":-1341,"name":"dynamic-Vide-workspace","monitor":"DP-2","windows":0}]
      + (if $mapped then [{"id":-1342,"name":"agent-fixture-code","monitor":"DP-2","windows":1}] else [] end)'
    ;;
  activewindow) echo '{"address":"0xf00"}' ;;
  clients)
    [[ "${OPENVIDE_TEST_NO_CLIENTS:-}" != 1 ]] || exit 1
    if [[ -n "${OPENVIDE_TEST_TOOL:-}" && -f "$OPENVIDE_TEST_DISPATCH.$OPENVIDE_TEST_TOOL" ]]; then
      export OPENVIDE_TEST_MAPPED=1
    fi
    if [[ -f "$OPENVIDE_TEST_AGENT_MAPPED" && -n "${OPENVIDE_TEST_ZED_PID:-}" ]]; then
      [[ "$HYPRLAND_INSTANCE_SIGNATURE" == openvide-test ]] || exit 1
      jq -n --argjson pid "$OPENVIDE_TEST_ZED_PID" --arg ws "${OPENVIDE_TEST_ZED_WORKSPACE:-other}" '
        [{"class":"dev.zed.Zed","workspace":{"name":$ws},"address":"0xabc","pid":$pid}]'
      exit 0
    fi
    # Worktree sets of the base-selection test count as already running.
    worktrees=$(find "$HOME/wt-fixture.worktrees" -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null | jq -Rn '[inputs]')
    jq -n --argjson mapped "$(if [[ -f "$OPENVIDE_TEST_AGENT_MAPPED" ]]; then echo true; else echo false; fi)" \
      --argjson editor "$(if [[ -f "$OPENVIDE_TEST_EDITOR_MAPPED" ]]; then echo true; else echo false; fi)" \
      --argjson worktrees "$worktrees" '
      [{"class":"openvide-agent-fixture","workspace":{"name":"fixture-code"},"pid":42}]
      + (if env.OPENVIDE_TEST_TOOL != null and env.OPENVIDE_TEST_MAPPED == "1" then
          [{"class":("openvide-" + env.OPENVIDE_TEST_TOOL + "-fixture"),
            "workspace":{"name":("special:fixture-" + env.OPENVIDE_TEST_TOOL)}}]
        else [] end)
      + ($worktrees | map({"class":("openvide-agent-wt-fixture-" + .),"workspace":{"name":("wt-fixture-" + . + "-code")},"pid":45}))
      + (if $mapped then [{"class":"openvide-agent-agent-fixture","workspace":{"name":"agent-fixture-code"},"pid":43}] else [] end)
      + (if $editor then [{"class":"neovide","workspace":{"name":"agent-fixture-code"},"address":"0x123","pid":44}] else [] end)'
    ;;
  dispatch)
    if [[ -n "${OPENVIDE_TEST_TOOL:-}" && "$2" == *"openvide-$OPENVIDE_TEST_TOOL-fixture"* ]]; then
      touch "$OPENVIDE_TEST_DISPATCH.$OPENVIDE_TEST_TOOL"
    fi
    printf '%s\n' "$2" >> "$OPENVIDE_TEST_DISPATCH"
    if [[ "$2" == *'name:agent-fixture-code silent'* ]]; then
      command=${2#hl.dsp.exec_cmd(}
      command=${command%, \{ workspace =*}
      bash -c "$(jq -r . <<<"$command")"
      touch "$OPENVIDE_TEST_AGENT_MAPPED"
    elif [[ "$2" == *'neovide --chdir'* ]]; then
      touch "$OPENVIDE_TEST_EDITOR_MAPPED"
    fi
    ;;
  *) exit 1 ;;
esac
MOCK
chmod +x "$temporary/bin/hyprctl"
export PATH="$temporary/bin:$PATH"
export HOME="$temporary/home" XDG_CACHE_HOME="$temporary/cache"
export XDG_RUNTIME_DIR="$temporary/runtime"
export OPENVIDE_TEST_DISPATCH="$temporary/dispatch"
export OPENVIDE_TEST_AGENT_MAPPED="$temporary/agent-mapped"
export OPENVIDE_TEST_EDITOR_MAPPED="$temporary/editor-mapped"
touch "$OPENVIDE_TEST_DISPATCH"
unset OPENVIDE_SET_AGENT HYPRLAND_INSTANCE_SIGNATURE

git init -q "$HOME/older-repo"
git init -q "$HOME/newer-repo"
touch -d '2020-01-01 00:00:00' "$HOME/older-repo/.git"
touch -d '2024-06-01 00:00:00' "$HOME/newer-repo/.git"
bash "$openvide/scripts/openvide.sh" --list-projects |
  jq -e '.[0].value == "__new_worktree__" and ([.[].value] | index("newer-repo") < index("older-repo"))' >/dev/null

agents=$(bash "$openvide/scripts/openvide.sh" --list-agents)
jq -e '.[0].value == "zeditor" and any(.[]; .value == "codex") and
  all(.[]; .kind == "agent" and (.value and .label and .subtitle and .badge and .icon)) and
  (length == (unique_by(.value) | length))' <<<"$agents" >/dev/null
if bash "$openvide/scripts/agent-menu.sh" --check "$HOME/fixture" bash 2>/dev/null; then
  echo "Accepted an unlisted command as an agent" >&2
  exit 1
fi
bash "$openvide/scripts/openvide.sh" --list-sets | jq -e 'any(.[]; .value == "fixture")' >/dev/null
bash "$openvide/scripts/openvide.sh" --list-workspaces |
  jq -e 'map(.label) == ["Recherche", "steam-42"]' >/dev/null
bash "$openvide/scripts/openvide.sh" --switch-workspace -1340
[[ $(< "$temporary/dispatch") == *'name:dynamic-Recherche-workspace'* ]]
: > "$temporary/dispatch"
bash "$openvide/scripts/openvide.sh" --open-project fixture codex
[[ ! -s "$temporary/dispatch" ]]
jq -e --arg directory "$HOME/fixture" '.directory == $directory' \
  "$XDG_CACHE_HOME/openvide/fixture.json" >/dev/null

# An existing set may have only the pre-extraction registry and no usable PID.
git init -q "$HOME/fixture"
legacy="$XDG_CACHE_HOME/caelestia/openvide"
current="$XDG_CACHE_HOME/openvide/fixture.json"
mkdir -p "$legacy"
mv "$current" "$legacy/fixture.json"
for tool in terminal lazygit; do
  OPENVIDE_TEST_TOOL=$tool LG_CONFIG_FILE="$temporary/config.yml" bash "$openvide/scripts/openvide.sh" --toggle-tool "$tool"
  jq -e --arg directory "$HOME/fixture" '.directory == $directory' "$current" >/dev/null
  grep -F -- "--directory $HOME/fixture" "$temporary/dispatch" >/dev/null
  [[ $(tail -n1 "$temporary/dispatch") == *"fixture-$tool"* ]]
  : > "$temporary/dispatch"
  rm "$current"
done

# A different repository must not be used, even if the cached path exists.
git init -q "$HOME/other"
jq -n --arg directory "$HOME/other" '{directory: $directory}' > "$legacy/fixture.json"
jq -n --arg directory "$HOME/fixture" '{directory: $directory}' > "$current"
OPENVIDE_TEST_TOOL=terminal bash "$openvide/scripts/openvide.sh" --open-terminal fixture
rm "$current"
if OPENVIDE_TEST_TOOL=terminal bash "$openvide/scripts/openvide.sh" --open-terminal fixture; then
  echo "Accepted a mismatched legacy project" >&2
  exit 1
fi
[[ ! -e "$current" ]]
: > "$temporary/dispatch"

dispatch=$(< "$temporary/dispatch")
for mode in --open-project --create-worktree --launch-agent --send-task --draft-task; do
  if result=$(OPENVIDE_SET_AGENT=1 bash "$openvide/scripts/openvide.sh" "$mode" fixture codex </dev/null 2>&1); then
    echo "Expected $mode to be rejected inside a set" >&2
    exit 1
  fi
  [[ "$result" == *'already running in a set'* ]]
done
[[ $(< "$temporary/dispatch") == "$dispatch" && ! -e "$HOME/fixture.worktrees" ]]
OPENVIDE_SET_AGENT=1 bash "$openvide/scripts/openvide.sh" --list-sets |
  jq -e 'any(.[]; .value == "fixture")' >/dev/null

mkdir -p "$HOME/.agents/skills/openvide" "$HOME/agent-fixture"
git init -q "$HOME/agent-fixture"
touch "$HOME/.agents/skills/openvide/SKILL.md"
cat > "$temporary/bin/kitty" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$OPENVIDE_TEST_KITTY"
MOCK
cat > "$temporary/bin/bwrap" <<'MOCK'
#!/usr/bin/env bash
exit 1
MOCK
cp "$temporary/bin/bwrap" "$temporary/bin/claude"
cp "$temporary/bin/bwrap" "$temporary/bin/setpriv"
chmod +x "$temporary/bin/kitty" "$temporary/bin/bwrap" "$temporary/bin/claude" "$temporary/bin/setpriv"
cat > "$temporary/bin/openvide-claude" <<'MOCK'
#!/usr/bin/env bash
if [[ "$1" == owns ]]; then exit "${OPENVIDE_TEST_CLAUDE_OWNER:-1}"; fi
printf 'claude\n' > "$OPENVIDE_TEST_HELPER"
printf '%s\n' "$@" > "$OPENVIDE_TEST_KITTY"
if [[ "$1" == send ]]; then cat > "$OPENVIDE_TEST_MESSAGE"; fi
MOCK
cat > "$temporary/bin/openvide-codex" <<'MOCK'
#!/usr/bin/env bash
printf 'codex\n' > "$OPENVIDE_TEST_HELPER"
printf '%s\n' "$@" > "$OPENVIDE_TEST_KITTY"
if [[ "$1" == send ]]; then cat > "$OPENVIDE_TEST_MESSAGE"; fi
MOCK
chmod +x "$temporary/bin/openvide-claude" "$temporary/bin/openvide-codex"
export OPENVIDE_TEST_KITTY="$temporary/kitty-args"
export OPENVIDE_TEST_HELPER="$temporary/helper"
cp "$temporary/bin/bwrap" "$temporary/bin/zeditor"
export XDG_DATA_HOME="$temporary/data"
# The mock compositor reports the parent shell as a native Zed process.
# Its command line contains the same per-set directory as the real GUI.
bash -c '
  export OPENVIDE_TEST_ZED_PID=$$
  bash "$1" --open-project agent-fixture zeditor || exit 1
  grep -F "address:0xabc" "$OPENVIDE_TEST_DISPATCH" | grep -F "name:agent-fixture-code" >/dev/null
' _ "$openvide/scripts/openvide.sh" "$XDG_DATA_HOME/openvide/zed/agent-fixture"
dispatch=$(< "$temporary/dispatch")
[[ "$dispatch" == *'name:agent-fixture-code silent'* && "$dispatch" != *kitty* ]]
[[ "$dispatch" == *'OPENVIDE_SET_AGENT=1 '*'--tmpfs '*'-- zeditor --foreground --new --wait --user-data-dir '*'/openvide/zed/agent-fixture '*"$HOME/agent-fixture"* ]]
[[ -L "$XDG_DATA_HOME/openvide/zed/agent-fixture/config" ]]
python3 - "$XDG_DATA_HOME/openvide/zed/agent-fixture" "$openvide/scripts/openvide.sh" <<'PY'
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
from urllib.parse import parse_qs, urlsplit

data_dir, script = sys.argv[1:]
env = dict(os.environ, OPENVIDE_TEST_ZED_PID=str(os.getpid()),
           OPENVIDE_TEST_ZED_WORKSPACE="agent-fixture-code")
command = ["bash", script, "--draft-task", "agent-fixture"]
dispatch = Path(env["OPENVIDE_TEST_DISPATCH"])
original_dispatch = dispatch.read_bytes()
message = "Vérifie foo & bar.\nLigne 2.\n"
with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as receiver:
    receiver.bind(str(Path(data_dir) / "zed-stable.sock"))
    receiver.settimeout(3)
    result = subprocess.run(command, input=message, env=env, text=True,
                            capture_output=True, check=True)
    assert json.loads(result.stdout) == {"status": "draft-requested", "acknowledged": False}
    url = urlsplit(receiver.recv(1024).decode("ascii"))
    assert (url.scheme, url.netloc, parse_qs(url.query)) == ("zed", "agent", {"prompt": [message]})

    task_file = Path(env["HOME"]) / "task.txt"
    task_file.write_text(message, encoding="utf-8")
    subprocess.run([*command, str(task_file)], env=env, capture_output=True, check=True)
    assert parse_qs(urlsplit(receiver.recv(1024).decode("ascii")).query) == {"prompt": [message]}

    long_message = subprocess.run(command, input="é" * 300, env=env, text=True,
                                  capture_output=True)
    assert long_message.returncode != 0 and "1024 bytes" in long_message.stderr
    wrong_window = subprocess.run(command, input=message,
                                   env=dict(env, OPENVIDE_TEST_ZED_WORKSPACE="other"),
                                   text=True, capture_output=True)
    assert wrong_window.returncode != 0 and "single Zed window" in wrong_window.stderr
    no_session = subprocess.run(command, input=message,
                                env=dict(env, OPENVIDE_TEST_INSTANCES="[]"),
                                text=True, capture_output=True)
    assert no_session.returncode != 0 and "single Hyprland session" in no_session.stderr
    receiver.setblocking(False)
    try:
        receiver.recv(1024)
    except BlockingIOError:
        pass
    else:
        raise AssertionError("an invalid draft reached the Zed socket")

result = subprocess.run(command, input=message, env=env, text=True, capture_output=True)
assert result.returncode != 0 and "no Zed draft requested" in result.stderr
assert dispatch.read_bytes() == original_dispatch
PY
rm "$OPENVIDE_TEST_AGENT_MAPPED"
: > "$temporary/dispatch"
bash "$openvide/scripts/openvide.sh" --open-project agent-fixture claude
dispatch=$(< "$temporary/dispatch")
[[ "$dispatch" == *'name:agent-fixture-code silent'* && "$dispatch" != *'hl.dsp.focus'* && "$dispatch" != *neovide* && "$dispatch" != *lazygit* ]]
bash "$openvide/scripts/openvide.sh" --open-project agent-fixture codex
[[ $(< "$temporary/dispatch") == "$dispatch" ]]
OPENVIDE_TEST_MONITORS=3 bash "$openvide/scripts/openvide.sh" --switch-set agent-fixture
[[ $(tail -n1 "$temporary/dispatch") == 'hl.dsp.focus({ workspace = "name:agent-fixture-code" })' ]]
[[ $(< "$temporary/dispatch") != *'hl.dsp.workspace.move'* ]]
agent_args=$(< "$OPENVIDE_TEST_KITTY")
[[ "$agent_args" == *$'OPENVIDE_SET_AGENT=1\n'"$temporary/bin/setpriv"$'\n--inh-caps=-all\n--ambient-caps=-all\n--\n'"$temporary/bin/bwrap"$'\n--bind\n/\n/\n--dev-bind\n/dev\n/dev\n'* ]]
for path in "$openvide/scripts" "$XDG_RUNTIME_DIR/hypr" "$XDG_RUNTIME_DIR/greninja"; do
  [[ "$agent_args" == *$'\n--tmpfs\n'"$path"$'\n'* ]]
done
[[ "$agent_args" == *$'\n--tmpfs\n'"$HOME/.agents/skills/openvide"$'\n--\n'*openvide-claude$'\nlaunch\n'"$HOME/agent-fixture" ]]
mv "$HOME/.agents/skills/openvide" "$temporary/skill"
rm "$OPENVIDE_TEST_AGENT_MAPPED"
: > "$temporary/dispatch"
OPENVIDE_TEST_MONITORS=3 bash "$openvide/scripts/openvide.sh" --open-project agent-fixture claude
[[ $(< "$temporary/dispatch") == *'name:agent-fixture-code silent'* && $(< "$temporary/dispatch") != *'hl.dsp.focus'* ]]
[[ $(< "$OPENVIDE_TEST_KITTY") == *$'\n--tmpfs\n'"$XDG_RUNTIME_DIR/greninja"$'\n--\n'* ]]
OPENVIDE_TEST_ACTIVE=agent-fixture-code bash "$openvide/scripts/openvide.sh" --toggle-tool editor
[[ -f "$OPENVIDE_TEST_EDITOR_MAPPED" ]]
OPENVIDE_TEST_ACTIVE=agent-fixture-code bash "$openvide/scripts/openvide.sh" --toggle-tool editor
[[ $(tail -n1 "$temporary/dispatch") == 'hl.dsp.focus({ window = "address:0x123" })' ]]
rm "$OPENVIDE_TEST_AGENT_MAPPED" "$OPENVIDE_TEST_EDITOR_MAPPED"
OPENVIDE_SET_AGENT=0 bash "$openvide/scripts/openvide.sh" --launch-agent "$HOME/agent-fixture" claude
[[ $(< "$OPENVIDE_TEST_KITTY") != *bwrap* ]]

# New worktrees start from the freshly fetched shared remote (`upstream` in a fork),
# never from a stale fork or local branch; an explicit base wins; a missing base fails.
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
git init -q --bare -b master "$temporary/upstream.git"
git init -q -b master "$temporary/seed"
git -C "$temporary/seed" commit -q --allow-empty -m one
git -C "$temporary/seed" push -q "$temporary/upstream.git" master
git clone -q --bare "$temporary/upstream.git" "$temporary/fork.git"
git clone -q -o upstream "$temporary/upstream.git" "$HOME/wt-fixture"
git -C "$HOME/wt-fixture" remote add origin "$temporary/fork.git"
git -C "$temporary/seed" commit -q --allow-empty -m two
git -C "$temporary/seed" branch feat-1-iu
git -C "$temporary/seed" commit -q --allow-empty -m three
git -C "$temporary/seed" push -q "$temporary/upstream.git" master feat-1-iu
bash "$openvide/scripts/openvide.sh" --create-worktree wt-fixture task-1 task-1 claude
[[ $(git -C "$HOME/wt-fixture.worktrees/task-1" rev-parse HEAD) == $(git -C "$temporary/seed" rev-parse master) ]]
[[ -z $(git -C "$HOME/wt-fixture" config --get branch.task-1.merge || true) ]]
bash "$openvide/scripts/openvide.sh" --create-worktree wt-fixture task-2 task-2 claude feat-1-iu
[[ $(git -C "$HOME/wt-fixture.worktrees/task-2" rev-parse HEAD) == $(git -C "$temporary/seed" rev-parse feat-1-iu) ]]
if bash "$openvide/scripts/openvide.sh" --create-worktree wt-fixture task-3 task-3 claude missing 2>/dev/null; then
  echo 'Expected a missing base to be rejected' >&2
  exit 1
fi
[[ ! -e "$HOME/wt-fixture.worktrees/task-3" ]]
bash "$openvide/scripts/openvide.sh" --list-branches wt-fixture |
  jq -e 'map(.value) | index("feat-1-iu") and index("master") and (index("HEAD") | not)' >/dev/null

# Exercise shell dispatch in a source checkout (installed packages use real helpers).
if [[ ! -d "$openvide/bin" ]]; then
  if result=$(OPENVIDE_TEST_NO_CLIENTS=1 bash "$openvide/scripts/openvide.sh" --send-task fixture - </dev/null 2>&1); then
    echo 'Expected handoff without Hyprland access to be rejected' >&2
    exit 1
  fi
  [[ "$result" == *'cannot access the Hyprland session'* ]]

  cat > "$temporary/bin/hyprctl" <<'MOCK'
#!/usr/bin/env bash
printf '[{"class":"openvide-agent-fixture","workspace":{"name":"fixture-code"},"pid":42}]\n'
MOCK
  export OPENVIDE_TEST_MESSAGE="$temporary/message"
  printf 'A task\nwith quotes: '\'' and $(literal)\n' > "$temporary/task"
  OPENVIDE_TEST_CLAUDE_OWNER=0 bash "$openvide/scripts/openvide.sh" --send-task fixture "$temporary/task"
  [[ $(< "$OPENVIDE_TEST_HELPER") == claude ]]
  [[ $(< "$OPENVIDE_TEST_KITTY") == $'send\n'"$HOME/fixture"$'\n--window-pid\n42' ]]
  cmp "$temporary/task" "$OPENVIDE_TEST_MESSAGE"
  bash "$openvide/scripts/openvide.sh" --send-task fixture - < "$temporary/task"
  [[ $(< "$OPENVIDE_TEST_HELPER") == codex ]]
  cmp "$temporary/task" "$OPENVIDE_TEST_MESSAGE"
fi

if [[ -d "$openvide/bin" ]]; then
  [[ -x "$openvide/bin/openvide-codex" && -x "$openvide/bin/openvide-claude" && -x "$openvide/bin/lazygit" ]]
  if result=$("$openvide/bin/openvide-codex" send "$HOME/fixture" --window-pid "$$" <<< '' 2>&1); then
    echo 'Expected an empty Codex task to be rejected' >&2
    exit 1
  fi
  [[ "$result" == *'Task message is empty'* ]]
fi
echo 'PASS: QML namespace, profiles, helper discovery, set reuse, worktree bases and packaged binaries'
