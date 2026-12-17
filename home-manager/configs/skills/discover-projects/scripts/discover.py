"""Find a project by name or description. Prefer local Git checkouts. Never clone."""

import argparse
import base64
import json
import os
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import quote

# shortcut: hidden directories and these names are skipped, pass DISCOVER_PROJECTS_ROOTS when a checkout lives in one.
SKIP_DIR_NAMES = {"node_modules", "target", "dist", "result", "vendor", "venv", ".venv"}
MAX_BYTES = 65536
GIT_ENV_DROP = ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE")


def main(argv):
    parser = argparse.ArgumentParser(prog="discover-projects")
    commands = parser.add_subparsers(dest="command", required=True)

    find = commands.add_parser("find")
    find.add_argument("query", nargs="+")

    read = commands.add_parser("read")
    read.add_argument("selector")
    read.add_argument("path", nargs="?")

    args = parser.parse_args(argv)
    try:
        if args.command == "find":
            payload = find_projects(" ".join(args.query))
            print(json.dumps(payload, ensure_ascii=False, indent=2))
            return 0
        payload, code = read_project(args.selector, args.path)
    except RuntimeError as error:
        print(str(error), file=sys.stderr)
        return 1
    print(json.dumps(payload, ensure_ascii=False, indent=2))
    return code


def find_projects(query):
    query = query.strip()
    if not query:
        raise RuntimeError("La recherche est vide.")
    local = group_matches(discover_local(), query, "local")
    if local:
        return {"query": query, "matches": local}
    owned = group_matches(github_owned(), query, "github")
    if owned:
        return {"query": query, "matches": owned}
    return {"query": query, "matches": github_search(query)}


def read_project(selector, path):
    checkouts = discover_local()
    chosen, code = choose_checkout(checkouts, selector)
    if code:
        return ambiguous_payload(chosen), code
    if chosen is not None:
        return read_local(chosen, path), 0
    slug = resolve_remote_slug(selector)
    return read_github(slug, path), 0


def discover_local():
    found = {}
    for root in search_roots():
        if not root.is_dir():
            continue
        for dirpath, dirnames, _filenames in os.walk(root, followlinks=False):
            dirnames[:] = [name for name in dirnames if keep_directory(name)]
            current = Path(dirpath)
            if (current / ".git").exists():
                record_checkout(found, current)
    return list(found.values())


def keep_directory(name):
    return not name.startswith(".") and name not in SKIP_DIR_NAMES


def search_roots():
    override = os.environ.get("DISCOVER_PROJECTS_ROOTS")
    if override:
        return [Path(path) for path in override.split(os.pathsep) if path]
    return [Path.home()]


def record_checkout(found, path):
    top = git(path, "rev-parse", "--show-toplevel")
    if top is None:
        return
    if top in found or git(path, "rev-parse", "--is-bare-repository") == "true":
        return
    url = git(path, "remote", "get-url", "origin")
    if url is None:
        names = (git(path, "remote") or "").split()
        url = git(path, "remote", "get-url", names[0]) if names else None
    root = Path(top)
    blurb, text = read_blurb(root)
    slug = normalize_remote(url or "")
    found[top] = {
        "path": top,
        "remote": url,
        "slug": slug,
        "name": slug.rsplit("/", 1)[-1] if slug else root.name,
        "linked": (root / ".git").is_file(),
        "blurb": blurb,
        "text": text,
        "markers": markers(root),
    }


def read_blurb(root):
    parts = []
    blurb = None
    for name in ("README.md", "README", "AGENTS.md"):
        file = root / name
        if not file.is_file():
            continue
        try:
            raw = file.read_text(encoding="utf-8", errors="replace")[:4000]
        except OSError:
            continue
        parts.append(raw)
        if blurb is None:
            blurb = first_text_line(raw)
    return blurb, "\n".join(parts).casefold()


def markers(root):
    readme = next((name for name in ("README.md", "README") if (root / name).is_file()), None)
    return {
        "readme": readme,
        "agents": "AGENTS.md" if (root / "AGENTS.md").is_file() else None,
        "docs": "docs" if (root / "docs").is_dir() else None,
    }


def first_text_line(raw):
    for line in raw.splitlines():
        line = line.strip().lstrip("#").strip()
        if line:
            return line[:200]
    return None


def normalize_remote(url):
    url = url.strip()
    if not url:
        return None
    url = re.sub(r"\.git$", "", url).rstrip("/")
    patterns = (
        r"git@[^:]+:(?P<slug>.+)$",
        r"(?:ssh|https?)://(?:[^@/]+@)?[^/]+/(?P<slug>.+)$",
    )
    for pattern in patterns:
        match = re.match(pattern, url)
        if match:
            return match.group("slug").casefold()
    return None


def group_matches(items, query, source):
    groups = {}
    for item in items:
        groups.setdefault(item["slug"] or f"path:{item['path']}", []).append(item)
    matches = []
    for group in groups.values():
        best = max(group, key=lambda item: score(query, item))
        ranked = score(query, best)
        if ranked < 40:
            continue
        matches.append(public_match(group, best, ranked, source))
    matches.sort(key=lambda item: (-item["score"], item["name"]))
    return matches[:8]


def score(query, item):
    folded = query.casefold().strip()
    compact = re.sub(r"[^0-9a-z]+", "", folded)
    names = {item["name"].casefold(), (item["slug"] or "").casefold()}
    if compact and compact in {re.sub(r"[^0-9a-z]+", "", name) for name in names}:
        return 100
    blob = f"{item['name']} {item['slug'] or ''}".casefold()
    if folded and folded in blob:
        return 85
    tokens = [token for token in re.split(r"[^0-9a-zà-ÿ]+", folded) if len(token) >= 2]
    if not tokens:
        return 0
    if all(token in blob for token in tokens):
        return 70
    text = item.get("text") or ""
    hits = sum(token in text for token in tokens)
    if len(tokens) == 1 and len(tokens[0]) >= 4 and re.search(rf"\b{re.escape(tokens[0])}\b", text):
        return 50
    if len(tokens) >= 2 and hits >= 2 and hits / len(tokens) >= 0.6:
        return 40 + int(20 * hits / len(tokens))
    return 0


def public_match(group, best, ranked, source):
    ordered = sorted(group, key=checkout_rank)
    primaries = [item for item in ordered if not item["linked"]] or ordered
    needs_choice = len(primaries) > 1
    primary = None if needs_choice else primaries[0]["path"]
    checkouts = [
        {
            "path": item["path"],
            "primary": item["path"] == primary,
            "linked_worktree": item["linked"],
            **item["markers"],
        }
        for item in ordered
        if item["path"]
    ]
    return {
        "name": best["name"],
        "name_with_owner": best["slug"],
        "remote": best["remote"],
        "description": best["blurb"],
        "source": source,
        "score": ranked,
        "needs_choice": needs_choice,
        "checkouts": checkouts,
    }


def checkout_rank(item):
    path = item["path"] or ""
    parts = Path(path).parts
    nested = any(part == ".worktrees" or part.endswith(".worktrees") for part in parts)
    return (item["linked"], nested, len(path), path)


def choose_checkout(checkouts, selector):
    candidate = Path(selector)
    if candidate.is_dir():
        resolved = str(candidate.resolve())
        exact = [item for item in checkouts if item["path"] == resolved]
        if exact:
            return exact[0], 0
    key = selector.strip().removesuffix(".git").casefold()
    chosen = [
        item for item in checkouts
        if (item["slug"] or "").casefold() == key or item["name"].casefold() == key
    ]
    if not chosen:
        return None, 0
    match = public_match(chosen, chosen[0], 100, "local")
    if match["needs_choice"]:
        return match, 2
    primary = next(item for item in chosen if item["path"] == next(
        checkout["path"] for checkout in match["checkouts"] if checkout["primary"]
    ))
    return primary, 0


def ambiguous_payload(match):
    return {"error": "Plusieurs clones locaux correspondent.", "match": match}


def read_local(checkout, path):
    documents = []
    for relative in target_paths(checkout["markers"], path):
        file = Path(checkout["path"]) / relative
        documents.append(local_document(file, relative))
    return {
        "source": "local",
        "name_with_owner": checkout["slug"],
        "checkout": checkout["path"],
        "documents": documents,
    }


def target_paths(markers, path):
    if path:
        safe_relative(path)
        return [path]
    paths = []
    if markers["readme"]:
        paths.append(markers["readme"])
    if markers["agents"]:
        paths.append(markers["agents"])
    if markers["docs"]:
        paths.append(markers["docs"])
    return paths or ["README.md"]


def local_document(file, relative):
    if file.is_dir():
        entries = sorted(entry.name for entry in file.iterdir() if not entry.name.startswith("."))
        return {"path": relative, "kind": "directory", "entries": entries[:200]}
    if not file.is_file():
        return {"path": relative, "kind": "missing"}
    data = file.read_bytes()
    return file_payload(relative, data)


def file_payload(relative, data):
    truncated = len(data) > MAX_BYTES
    return {
        "path": relative,
        "kind": "file",
        "truncated": truncated,
        "content": data[:MAX_BYTES].decode("utf-8", errors="replace"),
    }


def safe_relative(path):
    parts = Path(path).parts
    if not parts or any(part in ("", ".", "..") for part in parts) or Path(path).is_absolute():
        raise RuntimeError(f"Chemin refusé : {path}")
    return path


def resolve_remote_slug(selector):
    key = selector.strip().removesuffix(".git")
    if re.fullmatch(r"[\w.-]+/[\w.-]+", key):
        return key
    owned = [
        item for item in github_owned()
        if item["name"].casefold() == key.casefold() or (item["slug"] or "").casefold() == key.casefold()
    ]
    slugs = list(dict.fromkeys(item["slug"] for item in owned if item["slug"]))
    if len(slugs) == 1:
        return slugs[0]
    if len(slugs) > 1:
        raise RuntimeError("Plusieurs dépôts GitHub portent ce nom.")
    found = [item["name_with_owner"] for item in github_search(key) if item.get("name_with_owner")]
    if len(found) == 1:
        return found[0]
    if not found:
        raise RuntimeError(f"Aucun dépôt trouvé pour {selector}.")
    raise RuntimeError("Plusieurs dépôts GitHub correspondent. Préciser propriétaire/nom.")


def read_github(slug, path):
    if path:
        safe_relative(path)
        documents = [github_document(slug, path)]
    else:
        documents = [github_document(slug, "README.md"), github_document(slug, "AGENTS.md"), github_document(slug, "docs")]
        if documents[0]["kind"] == "missing":
            readme = github_document(slug, "README")
            if readme["kind"] != "missing":
                documents[0] = readme
    return {
        "source": "github",
        "name_with_owner": slug,
        "checkout": None,
        "documents": documents,
    }


def github_document(slug, relative):
    proc = run(["gh", "api", f"repos/{slug}/contents/{quote(relative, safe='/')}"])
    if proc.returncode != 0:
        return {"path": relative, "kind": "missing"}
    try:
        payload = json.loads(proc.stdout or "null")
    except json.JSONDecodeError as error:
        raise RuntimeError(f"Réponse GitHub illisible pour {relative}.") from error
    if isinstance(payload, list):
        entries = [item.get("name") for item in payload if item.get("name") and not item["name"].startswith(".")]
        return {"path": relative, "kind": "directory", "entries": entries[:200]}
    if isinstance(payload, dict) and payload.get("encoding") == "base64":
        data = base64.b64decode(payload.get("content") or "")
        return file_payload(relative, data)
    return {"path": relative, "kind": "missing"}


def github_owned():
    repos = gh_json(["repo", "list", "--limit", "200", "--json", "name,description,nameWithOwner,url"])
    return [github_item(repo["name"], repo.get("nameWithOwner"), repo.get("url"), repo.get("description")) for repo in repos]


def github_search(query):
    repos = gh_json([
        "search", "repos", query, "--limit", "8",
        "--json", "name,description,fullName,url",
    ])
    return [
        public_match(
            [github_item(repo.get("name") or repo["fullName"].rsplit("/", 1)[-1], repo.get("fullName"), repo.get("url"), repo.get("description"))],
            github_item(repo.get("name") or repo["fullName"].rsplit("/", 1)[-1], repo.get("fullName"), repo.get("url"), repo.get("description")),
            40,
            "github-search",
        )
        for repo in repos
        if repo.get("fullName")
    ]


def github_item(name, slug, url, description):
    text = (description or "").casefold()
    return {
        "path": None,
        "remote": url,
        "slug": slug.casefold() if slug else None,
        "name": name,
        "linked": False,
        "blurb": first_text_line(description or ""),
        "text": text,
        "markers": {"readme": None, "agents": None, "docs": None},
    }


def gh_json(args):
    proc = run(["gh", *args])
    if proc.returncode != 0:
        message = proc.stderr.strip() or "GitHub CLI a échoué."
        raise RuntimeError(message)
    try:
        payload = json.loads(proc.stdout or "[]")
    except json.JSONDecodeError as error:
        raise RuntimeError("Réponse GitHub illisible.") from error
    if not isinstance(payload, list):
        raise RuntimeError("Réponse GitHub inattendue.")
    return payload


def git(path, *args):
    proc = run(["git", "-C", str(path), *args])
    if proc.returncode != 0:
        return None
    return proc.stdout.strip()


def run(command):
    env = os.environ.copy()
    for name in GIT_ENV_DROP:
        env.pop(name, None)
    env["GIT_TERMINAL_PROMPT"] = "0"
    return subprocess.run(command, text=True, capture_output=True, env=env, timeout=20)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
