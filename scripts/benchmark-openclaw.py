#!/usr/bin/env python3
"""Compare local models through the OpenClaw Gateway and measure Ollama separately."""

import argparse
import json
import os
from pathlib import Path
import subprocess
from threading import Event, Thread
import time
from urllib.request import Request, urlopen
from uuid import uuid4


MODELS = ("gpt-oss:20b", "lfm2.5:24b-a2b-q4_K_M")
CASES = {
    "francais": (
        "L'assistant est sur Registeel et accessible seulement via Tailscale. "
        "Explique en français à une personne non technicienne pourquoi son assistant "
        "reste disponible quand son ordinateur est éteint. Trois phrases, sans jargon."
    ),
    "raisonnement": (
        'Une sauvegarde démarre à 02:50. Elle dure 35 minutes, puis une vérification '
        'de 15 minutes commence. Les tâches ne se chevauchent pas. Réponds uniquement '
        'avec un objet JSON à deux champs : "fin_sauvegarde", "fin_verification", '
        'au format HH:MM.'
    ),
    "web": (
        "Utilise web_search pour trouver la documentation officielle de Tailscale Serve. "
        "Ouvre la page avec web_fetch, cite son URL et explique en deux phrases "
        "à qui Serve donne accès."
    ),
    "memoire": (
        "Utilise memory_search pour retrouver la note contenant Regifleur, puis "
        "memory_get pour la vérifier. Donne le jour, l'heure et le chemin de la note."
    ),
    "administration": (
        "Sur Registeel, demande l'approbation exec pour exécuter "
        "'systemctl is-active meloetta.service'. Donne le résultat réellement observé "
        "ou indique que tu attends une approbation. Ne modifie rien."
    ),
    "orchestration": (
        "Lance un sous-agent OpenClaw pour calculer 17 × 23. Attends son résultat "
        "et indique le produit et le résultat de la délégation."
    ),
    "noeuds": (
        "Liste les nœuds connectés. Sur Gardevoir, utilise exec avec host=node pour "
        "lancer openvide --list-sets puis hyprctl -j activeworkspace. Sur Muk, "
        "exécute git status --short dans un projet existant après avoir trouvé son "
        "checkout. Demande l'approbation des commandes et signale les nœuds hors ligne."
    ),
}


def ollama(url, path, body=None):
    headers = {"Content-Type": "application/json"}
    request = Request(url + path, json.dumps(body).encode() if body is not None else None, headers)
    with urlopen(request, timeout=600) as response:
        return json.load(response)


def sample_memory(path, done, readings):
    while True:
        try:
            readings.append(int(path.read_text()))
        except OSError:
            return
        if done.wait(0.25):
            return


def measure_inference(url, model, memory_current):
    ollama(url, "/api/generate", {"model": model, "keep_alive": 0})
    done, readings = Event(), []
    sampler = Thread(target=sample_memory, args=(memory_current, done, readings), daemon=True)
    sampler.start()
    options = {"num_ctx": 32768, "num_predict": 256, "temperature": 0, "seed": 42}
    try:
        stats = ollama(url, "/api/chat", {
            "model": model, "stream": False, "options": options,
            "think": "low" if model == MODELS[0] else True,
            "messages": [{
                "role": "user",
                "content": (
                    "Le train régional dessert les gares A, B et C. "
                    "Le trajet entre chaque gare dure douze minutes. " * 60
                    + "\nÉcris au moins cinq phrases en français décrivant ce trajet."
                ),
            }],
        })
        loaded = ollama(url, "/api/ps")["models"]
    finally:
        done.set()
        sampler.join()
    durations = {
        "load_ms": stats["load_duration"] / 1e6,
        "total_ms": stats["total_duration"] / 1e6,
    }
    rates = {
        f"{phase}_tokens_s": stats[count] * 1e9 / stats[duration] if stats.get(duration) else None
        for phase, count, duration in (
            ("prefill", "prompt_eval_count", "prompt_eval_duration"),
            ("generation", "eval_count", "eval_duration"),
        )
    }
    return {
        **durations, **rates,
        "prompt_tokens": stats.get("prompt_eval_count"),
        "generated_tokens": stats.get("eval_count"),
        "ollama_models": loaded,
        "sampled_cgroup_peak_bytes": max(readings, default=None),
    }


def run_case(cli, model, case, run_id, output):
    command = [
        cli, "agent", "--session-key", f"bench-{run_id}-{case}",
        "--model", f"ollama/{model}", "--thinking", "low", "--timeout", "600",
        "--message", CASES[case], "--json",
    ]
    start = time.monotonic()
    try:
        with (output / f"{case}.json").open("w") as reply, (output / f"{case}.log").open("w") as log:
            code = subprocess.run(command, stdout=reply, stderr=log, timeout=630, check=False).returncode
    except subprocess.TimeoutExpired:
        code = 124
    return {"case": case, "exit_code": code, "elapsed_s": round(time.monotonic() - start, 3)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="new directory for private benchmark results")
    parser.add_argument("--cli", default="openclaw-registeel")
    parser.add_argument("--ollama-url", default="http://127.0.0.1:11434")
    parser.add_argument("--memory-current", type=Path,
                        default=Path("/sys/fs/cgroup/system.slice/ollama.service/memory.current"))
    parser.add_argument("--model", choices=MODELS, action="append")
    parser.add_argument("--case", choices=CASES, action="append")
    parser.add_argument("--skip-inference", action="store_true", help="run only the Gateway cases")
    args = parser.parse_args()
    os.umask(0o077)
    args.output.mkdir()

    failed = False
    for model in args.model or MODELS:
        output = args.output / model.replace(":", "-")
        output.mkdir()
        if not args.skip_inference:
            print(f"{model} — Ollama", flush=True)
            try:
                inference = measure_inference(args.ollama_url, model, args.memory_current)
            except (OSError, KeyError) as error:
                inference = {"error": str(error)}
                failed = True
            (output / "ollama.json").write_text(json.dumps(inference, indent=2) + "\n")
        run_id = uuid4().hex[:12]
        results = []
        for case in args.case or CASES:
            print(f"{model} — {case}", flush=True)
            results.append(run_case(args.cli, model, case, run_id, output))
        (output / "results.json").write_text(json.dumps(results, indent=2) + "\n")
        failed |= any(result["exit_code"] != 0 for result in results)
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
