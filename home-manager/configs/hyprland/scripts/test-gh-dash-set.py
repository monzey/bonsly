#!/usr/bin/env python3
"""Exercise the gh-dash shortcut with a stateful Hyprland stub."""
import json
import os
from pathlib import Path
import subprocess
import tempfile

SCRIPT = Path(__file__).with_name("gh-dash-set.sh")
STUB = r'''#!/usr/bin/env python3
import json, os, re, shlex, sys
from pathlib import Path
path = Path(os.environ["HYPR_TEST_STATE"])
state = json.loads(path.read_text())
args = sys.argv[1:]
if args[0] in ("monitors", "clients"):
    print(json.dumps(state[args[0]]))
    sys.exit()
if args[0] == "dispatch":
    command = args[1]
    state["commands"].append(command)
    def field(name):
        match = re.search(r'\b' + name + r' = ("(?:\\.|[^"\\])*"|[0-9]+)', command)
        return json.loads(match[1])
    def workspace(value):
        value = str(value).removesuffix(" silent").removeprefix("name:")
        return {"id": 9 if value == "9" else -1, "name": "conf" if value == "9" else value}
    focused = next(m for m in state["monitors"] if m["focused"])
    if "exec_cmd" in command:
        argv = shlex.split(json.loads(re.search(r'exec_cmd\(("(?:\\.|[^"\\])*")', command)[1]))
        cls = argv[argv.index("--class") + 1]
        state["clients"].append({"class": cls, "address": "0x" + str(len(state["clients"])),
                                 "workspace": workspace(field("workspace")), "argv": argv})
    elif "window.move" in command:
        next(c for c in state["clients"] if "address:" + c["address"] == field("window"))["workspace"] = workspace(field("workspace"))
    elif "workspace.move" in command:
        state["placements"][str(field("workspace"))] = field("monitor")
    elif "toggle_special" in command:
        name = "special:" + json.loads(re.search(r'toggle_special\((.*)\)', command)[1])
        focused["specialWorkspace"]["name"] = "" if focused["specialWorkspace"]["name"] == name else name
    elif "focus" in command:
        if "monitor =" in command:
            for monitor in state["monitors"]:
                monitor["focused"] = monitor["name"] == field("monitor")
        else:
            focused["activeWorkspace"] = workspace(field("workspace"))
            focused["specialWorkspace"]["name"] = ""
else:
    raise AssertionError(args)
path.write_text(json.dumps(state))
'''


def monitors(names):
    return [{"name": name, "focused": i == 0,
             "activeWorkspace": {"id": 9, "name": "conf"},
             "specialWorkspace": {"name": ""}}
            for i, name in enumerate(names)]


with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    binary = root / "hyprctl"
    binary.write_text(STUB)
    binary.chmod(0o755)
    state_path = root / "state.json"
    env = dict(os.environ, PATH=f"{root}:{os.environ['PATH']}",
               XDG_CACHE_HOME=str(root), HYPR_TEST_STATE=str(state_path))

    def save(state):
        state_path.write_text(json.dumps(state))

    def run():
        subprocess.run(["bash", str(SCRIPT)], env=env, check=True)
        return json.loads(state_path.read_text())

    for names in (["DP-6", "DP-7", "DP-5"], ["eDP-1", "DP-6", "DP-7", "DP-5"]):
        save(dict(monitors=monitors(names), clients=[], commands=[], placements={}))
        state = run()
        assert state["placements"] == {"9": "DP-7"}
        focused = next(m for m in state["monitors"] if m["focused"])
        assert focused["name"] == "DP-7"
        assert focused["activeWorkspace"]["id"] == 9
        assert [c["class"] for c in state["clients"]] == ["gh-dash"]
        assert state["clients"][0]["argv"][-3:] == ["-e", "gh", "dash"]
        assert len(run()["clients"]) == 1, "Repeated entry must reuse gh-dash"

    claude = {"class": "rg-claude", "address": "0xc",
              "workspace": {"id": -1, "name": "rg-claude"}}
    state["clients"].append(claude)
    for names in (["eDP-1"], ["eDP-1", "DP-6"]):
        state["monitors"] = monitors(names)
        state["monitors"][0]["specialWorkspace"]["name"] = "special:other-terminal"
        save(state)
        state = run()
        assert state["placements"] == {"9": "eDP-1"}
        assert state["monitors"][0]["activeWorkspace"]["id"] == 9
        assert state["monitors"][0]["specialWorkspace"]["name"] == ""
        assert [c["class"] for c in state["clients"]] == ["gh-dash", "rg-claude"]
        assert state["clients"][1] == claude

print("gh-dash shortcut: placement, focus, reuse and existing Claude session OK")
