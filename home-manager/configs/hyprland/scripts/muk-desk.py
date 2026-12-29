"""Desk-only shortcuts for the currently visible Openvide set on muk."""

import fcntl
import json
import os
from pathlib import Path
import subprocess
import sys

LEFT, CENTER, RIGHT = "DP-6", "DP-7", "DP-5"
DESK = (LEFT, CENTER, RIGHT)
runtime = Path(os.environ["XDG_RUNTIME_DIR"]) / os.environ["HYPRLAND_INSTANCE_SIGNATURE"]


def query(subject):
    return json.loads(subprocess.check_output(["hyprctl", subject, "-j"]))


def dispatch(command):
    subprocess.run(["hyprctl", "dispatch", command], check=True, stdout=subprocess.DEVNULL)


def show(output, workspace):
    monitor = json.dumps(output)
    dispatch(f'hl.dsp.focus({{ monitor = {monitor} }})')
    if isinstance(workspace, str):
        workspace = json.dumps("name:" + workspace)
    dispatch(f'hl.dsp.focus({{ workspace = {workspace} }})')
    dispatch(f'hl.dsp.workspace.move({{ workspace = {workspace}, monitor = {monitor} }})')


def move(client, workspace):
    address = json.dumps("address:" + client["address"])
    target = json.dumps(workspace)
    dispatch(f'hl.dsp.window.move({{ window = {address}, workspace = {target}, follow = false }})')


def agent_for_browser(pid, agents):
    # Only route browsers launched by a Playwright process under a known agent.
    playwright = False
    while pid > 1:
        if pid in agents:
            return agents[pid] if playwright else None
        process = Path("/proc") / str(pid)
        try:
            playwright |= b"playwright" in (process / "cmdline").read_bytes().lower()
            pid = int((process / "stat").read_text().rsplit(")", 1)[1].split()[1])
        except (OSError, ValueError, IndexError):
            return None
    return None


def route(pid, clients, agents):
    project = agent_for_browser(pid, agents)
    if not project:
        return
    workspace = project + "-browser"
    for client in clients:
        if client["pid"] == pid and client["workspace"]["name"] != workspace:
            move(client, "name:" + workspace)
    if any(w["name"] == workspace for w in query("workspaces")):
        dispatch(f'hl.dsp.workspace.move({{ workspace = {json.dumps("name:" + workspace)}, monitor = "DP-7" }})')


def toggle_browser(project, center, clients):
    browser = project + "-browser"
    previous = runtime.with_suffix(".browser")
    if center["name"] == browser:
        saved = json.loads(previous.read_text()) if previous.exists() else {}
        show(CENTER, saved.get(project, project + "-terminal"))
    elif any(c["workspace"]["name"] == browser for c in clients):
        previous.write_text(json.dumps({project: center["id"] if center["id"] > 0 else center["name"]}))
        show(CENTER, browser)
    else:
        subprocess.run(["notify-send", "Openvide", "Aucun navigateur Playwright visible pour ce projet."])


def expand(project, monitors, clients):
    snapshot = runtime.with_suffix(".desk")
    if snapshot.exists():
        saved = json.loads(snapshot.read_text())
        if saved["project"] == project:
            for output, workspace in saved["previous"].items():
                show(output, workspace)
            dispatch(f'hl.dsp.focus({{ monitor = {json.dumps(saved["focus"])} }})')
            snapshot.unlink()
            return

    previous = {name: m["activeWorkspace"]["id"] if m["activeWorkspace"]["id"] > 0
                else m["activeWorkspace"]["name"] for name, m in monitors.items() if name in DESK}
    focused = next(m["name"] for m in monitors.values() if m["focused"])
    for tool in ("lazygit", "terminal"):
        for client in clients:
            if client["class"] == f"openvide-{tool}-{project}":
                move(client, f"name:{project}-{tool}")
    subprocess.run(["openvide", "--desk-tools", project], check=True)
    snapshot.write_text(json.dumps({"project": project, "previous": previous, "focus": focused}))
    show(LEFT, project + "-lazygit")
    show(CENTER, project + "-terminal")
    show(RIGHT, project + "-code")


def main(action):
    monitors = {m["name"]: m for m in query("monitors")}
    if CENTER not in monitors:
        return
    clients = query("clients")
    agents = {c["pid"]: c["class"].removeprefix("openvide-agent-") for c in clients
              if c["class"].startswith("openvide-agent-")}
    for client in clients:
        project, _, suffix = client["workspace"]["name"].rpartition("-")
        if client["class"] == "dev.zed.Zed" and suffix == "code":
            agents[client["pid"]] = project
    if action == "route":
        route(int(sys.argv[2]), clients, agents)
        return
    visible = sorted(monitors.values(), key=lambda m: (not m["focused"], m["name"] != RIGHT))
    for monitor in visible:
        name = monitor["activeWorkspace"]["name"]
        project, _, suffix = name.rpartition("-")
        if project in agents.values() and suffix in ("code", "terminal", "lazygit", "browser"):
            if action == "browser":
                toggle_browser(project, monitors[CENTER]["activeWorkspace"], clients)
            elif action == "expand" and all(output in monitors for output in DESK):
                expand(project, monitors, clients)
            return
    subprocess.run(["notify-send", "Openvide", "Affiche d’abord un projet Openvide."])


if __name__ == "__main__":
    with runtime.with_suffix(".lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        main(sys.argv[1])
