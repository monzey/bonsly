"""Run with python3 home-manager/configs/skills/discover-projects/test_discover.py."""

import base64
import importlib.util
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parent
SCRIPT = ROOT / "scripts" / "discover.py"
SPEC = importlib.util.spec_from_file_location("discover_projects", SCRIPT)
discover = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(discover)


class DiscoverProjectsTest(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.root = Path(self.directory.name)
        self.log = self.root / "gh.log"
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.gh = self.bin / "gh"
        self.gh.write_text("""#!/usr/bin/env python3
import json, os, sys
with open(os.environ["GH_LOG"], "a", encoding="utf-8") as log:
    log.write(json.dumps(sys.argv[1:]) + "\\n")
args = sys.argv[1:]
if args[:2] == ["repo", "list"]:
    print(os.environ.get("GH_REPOS", "[]"))
elif args[:2] == ["search", "repos"]:
    print(os.environ.get("GH_SEARCH", "[]"))
elif args and args[0] == "api":
    files = json.loads(os.environ.get("GH_FILES", "{}"))
    if args[-1] not in files:
        sys.stderr.write("introuvable")
        sys.exit(1)
    print(files[args[-1]])
else:
    sys.stderr.write("commande inattendue")
    sys.exit(1)
""")
        self.gh.chmod(0o755)

    def tearDown(self):
        self.directory.cleanup()

    def test_remote_normalization(self):
        self.assertEqual(discover.normalize_remote("git@github.com:Monzey/Bonsly.git"), "monzey/bonsly")
        self.assertEqual(
            discover.normalize_remote("ssh://git@github.com/Monzey/Bonsly.git"),
            "monzey/bonsly",
        )
        self.assertEqual(
            discover.normalize_remote("https://github.com/Monzey/Bonsly"),
            "monzey/bonsly",
        )

    def test_local_name_description_worktree_and_duplicate(self):
        remote = "git@github.com:monzey/bonsly.git"
        main = self.repo(self.root / "bonsly", remote, "NixOS Hyprland dotfiles\n")
        (main / "AGENTS.md").write_text("# Conventions\n")
        (main / "docs").mkdir()
        (main / "docs" / "guide.md").write_text("guide\n")
        self.commit(main)
        subprocess.run(
            ["git", "-C", str(main), "worktree", "add", str(self.root / "bonsly.worktrees" / "task")],
            check=True, capture_output=True, text=True,
        )
        copy = self.repo(self.root / "copies" / "bonsly", remote, "NixOS Hyprland dotfiles\n")
        self.commit(copy)
        self.repo(self.root / "widget", "https://github.com/monzey/widget.git", "un widget\n")
        self.repo(self.root / ".hidden" / "secret", "git@github.com:monzey/secret.git", "secret\n")
        self.repo(self.root / "node_modules" / "leftpad", "git@github.com:monzey/leftpad.git", "leftpad\n")

        found = self.run_cli("find", "Hyprland dotfiles")
        self.assertEqual(found.returncode, 0, found.stderr)
        payload = json.loads(found.stdout)
        self.assertEqual([item["name_with_owner"] for item in payload["matches"]], ["monzey/bonsly"])
        match = payload["matches"][0]
        self.assertEqual(match["source"], "local")
        self.assertTrue(match["needs_choice"])
        paths = {item["path"] for item in match["checkouts"]}
        self.assertEqual(paths, {str(main.resolve()), str(copy.resolve()), str((self.root / "bonsly.worktrees" / "task").resolve())})
        self.assertTrue(all(not item["primary"] for item in match["checkouts"]))
        linked = next(item for item in match["checkouts"] if item["path"].endswith("/task"))
        self.assertTrue(linked["linked_worktree"])
        self.assertEqual(self.gh_log(), [])

        widget = json.loads(self.run_cli("find", "widget").stdout)
        self.assertEqual(widget["matches"][0]["checkouts"][0]["primary"], True)
        self.assertFalse(widget["matches"][0]["needs_choice"])

        hidden = json.loads(self.run_cli("find", "secret").stdout)
        self.assertEqual(hidden["matches"], [])

    def test_read_uses_the_selected_local_checkout(self):
        remote = "git@github.com:monzey/bonsly.git"
        main = self.repo(self.root / "bonsly", remote, "readme\n")
        (main / "AGENTS.md").write_text("consigne locale\n")
        self.commit(main)
        copy = self.repo(self.root / "copies" / "bonsly", remote, "autre\n")
        (copy / "AGENTS.md").write_text("autre consigne\n")
        self.commit(copy)

        ambiguous = self.run_cli("read", "monzey/bonsly", "AGENTS.md")
        self.assertEqual(ambiguous.returncode, 2, ambiguous.stderr)
        self.assertEqual(self.gh_log(), [])

        selected = self.run_cli("read", str(copy), "AGENTS.md")
        self.assertEqual(selected.returncode, 0, selected.stderr)
        document = json.loads(selected.stdout)["documents"][0]
        self.assertEqual(document["content"], "autre consigne\n")
        self.assertEqual(json.loads(selected.stdout)["source"], "local")
        self.assertEqual(self.gh_log(), [])

    def test_github_fallback_reads_without_cloning(self):
        before = set(self.root.iterdir())
        content = base64.b64encode(b"bonjour distant\n").decode()
        listing = json.dumps([{"name": "guide.md", "type": "file"}])
        files = {
            "repos/monzey/absent/contents/README.md": json.dumps({"encoding": "base64", "content": content}),
            "repos/monzey/absent/contents/AGENTS.md": "",
            "repos/monzey/absent/contents/docs": listing,
            "repos/monzey/absent/contents/docs/guide.md": json.dumps({"encoding": "base64", "content": content}),
        }
        # An empty contents value is not used: the fake gh exits 1 when the key is absent.
        files.pop("repos/monzey/absent/contents/AGENTS.md")
        found = self.run_cli(
            "find", "absent",
            GH_REPOS=json.dumps([{
                "name": "absent",
                "nameWithOwner": "monzey/absent",
                "description": "un service absent",
                "url": "https://github.com/monzey/absent",
            }]),
        )
        self.assertEqual(found.returncode, 0, found.stderr)
        match = json.loads(found.stdout)["matches"][0]
        self.assertEqual(match["source"], "github")
        self.assertEqual(match["checkouts"], [])
        self.assertTrue(all("clone" not in " ".join(command) for command in self.gh_log()))

        read = self.run_cli("read", "monzey/absent", "docs/guide.md", GH_FILES=json.dumps(files))
        self.assertEqual(read.returncode, 0, read.stderr)
        self.assertEqual(json.loads(read.stdout)["documents"][0]["content"], "bonjour distant\n")
        self.assertEqual(json.loads(read.stdout)["checkout"], None)
        self.assertEqual(set(self.root.iterdir()), before | {self.log, self.bin})

        listed = self.run_cli("read", "monzey/absent", GH_FILES=json.dumps(files))
        documents = {item["path"]: item for item in json.loads(listed.stdout)["documents"]}
        self.assertEqual(documents["README.md"]["content"], "bonjour distant\n")
        self.assertEqual(documents["AGENTS.md"]["kind"], "missing")
        self.assertEqual(documents["docs"]["entries"], ["guide.md"])

    def test_search_is_only_the_last_resort(self):
        search_results = json.dumps([{
            "name": "shell",
            "fullName": "caelestia-dots/shell",
            "description": "gestionnaire de fenêtres",
            "url": "https://github.com/caelestia-dots/shell",
        }])
        found = self.run_cli(
            "find", "gestionnaire de fenêtres",
            GH_REPOS="[]",
            GH_SEARCH=search_results,
        )
        self.assertEqual(found.returncode, 0, found.stderr)
        match = json.loads(found.stdout)["matches"][0]
        self.assertEqual(match["source"], "github-search")
        self.assertEqual(match["name_with_owner"], "caelestia-dots/shell")
        commands = self.gh_log()
        self.assertEqual(commands[0][:2], ["repo", "list"])
        self.assertEqual(commands[1][:2], ["search", "repos"])

        content = base64.b64encode(b"shell readme\n").decode()
        files = {
            "repos/caelestia-dots/shell/contents/README.md": json.dumps({"encoding": "base64", "content": content}),
        }
        read = self.run_cli(
            "read", "shell", "README.md",
            GH_REPOS="[]",
            GH_SEARCH=search_results,
            GH_FILES=json.dumps(files),
        )
        self.assertEqual(read.returncode, 0, read.stderr)
        payload = json.loads(read.stdout)
        self.assertEqual(payload["name_with_owner"], "caelestia-dots/shell")
        self.assertEqual(payload["documents"][0]["content"], "shell readme\n")

    def test_refuses_parent_path(self):
        refused = self.run_cli("read", "monzey/absent", "../secret")
        self.assertEqual(refused.returncode, 1)
        self.assertEqual(self.gh_log(), [])

    def repo(self, path, remote, readme):
        path.mkdir(parents=True)
        self.git(path, "init", "-b", "main")
        self.git(path, "config", "user.email", "test@example.com")
        self.git(path, "config", "user.name", "test")
        (path / "README.md").write_text(readme)
        if remote:
            self.git(path, "remote", "add", "origin", remote)
        return path

    def commit(self, path):
        self.git(path, "add", ".")
        self.git(path, "-c", "commit.gpgsign=false", "commit", "-m", "init")

    def git(self, path, *args):
        subprocess.run(["git", "-C", str(path), *args], check=True, capture_output=True, text=True)

    def run_cli(self, *args, **env):
        command = [str(self.python()), str(SCRIPT), *args]
        return subprocess.run(command, check=False, capture_output=True, text=True, env=self.environment(**env))

    def python(self):
        return shutil.which("python3")

    def environment(self, **extra):
        env = os.environ.copy()
        env.pop("GIT_DIR", None)
        env.pop("GIT_WORK_TREE", None)
        env["PATH"] = f"{self.bin}{os.pathsep}{env['PATH']}"
        env["DISCOVER_PROJECTS_ROOTS"] = str(self.root)
        env["GH_LOG"] = str(self.log)
        env["GH_REPOS"] = "[]"
        env["GH_SEARCH"] = "[]"
        env["GH_FILES"] = "{}"
        env.update(extra)
        return env

    def gh_log(self):
        if not self.log.exists():
            return []
        return [json.loads(line) for line in self.log.read_text().splitlines()]


if __name__ == "__main__":
    unittest.main()
