# Agent tool integrations

Paths below are relative to the Bonsly root. Edit the declared modules and source configuration;
generated files and mutable upstream installations have different ownership.

## Zed external agents

On `muk` and `gardevoir`, `programs.zed-editor` in `home-manager/home.nix` merges
Codex, Claude, Antigravity and Grok Build into `agent_servers` on each Home Manager
activation. Zed downloads the adapters from the [ACP registry](https://zed.dev/docs/ai/external-agents)
on demand. Choose an agent in the Agent Panel and sign in when prompted.
Other settings and additional agents remain editable in `~/.config/zed/settings.json`.
The merge rewrites JSONC as JSON, removing comments and trailing commas.

## Shared instructions

`nixos/modules/agents/AGENTS.md` is the only global guidance file. It names `muk`,
`gardevoir` and `registeel` and contains no machine-specific path.
`nixos/modules/agents/render.nix` appends a « Cet hôte » section for the machine that
installs the file. `home-manager/modules/agents/default.nix` installs that text for
`muk` and `gardevoir`. `nixos/modules/agents-host.nix`, imported by the registeel
profile, installs it for the `admin` account. The four `AGENTS.md` paths below are
the same on every host. Home Manager also installs `~/.claude/CLAUDE.md` on `muk`
and `gardevoir`.

| Agent | Installed file | Why this file |
|-------|----------------|---------------|
| Codex | `~/.codex/AGENTS.md` | Codex reads `AGENTS.override.md` in its home when that file is non-empty, otherwise `AGENTS.md`. Bonsly does not create the override. The RTK module appends its Codex section to this same file. |
| Grok | `~/.grok/AGENTS.md` | Grok loads this path as a global `agents_md` file, including when the file is a symlink. `~/.grok/rules/*.md` is a second global channel and is left unused so the text is not loaded twice. |
| OpenCode | `~/.config/opencode/AGENTS.md` | OpenCode loads this file before project `AGENTS.md` files. When it exists, OpenCode does not also load `~/.claude/CLAUDE.md`. |
| Antigravity | `~/.gemini/AGENTS.md` | The CLI loads this standalone global file with no frontmatter. `GEMINI.md`, `~/.gemini/config/AGENTS.md` and `~/.gemini/config/GEMINI.md` are also global and are not installed: Antigravity concatenates every global rules file. |
| Claude | `~/.claude/CLAUDE.md` | Claude Code's user instructions, on `muk` and `gardevoir` only. The RTK module appends `@RTK.md`, which loads `~/.claude/RTK.md`. The Bash `PreToolUse` hook rewrites command output; this file does not. |

The same module installs the `discover-projects` command. The skill of the same name,
in `home-manager/configs/skills/discover-projects/`, is the procedure: local Git remotes
first, GitHub CLI only when no checkout matches, and no clone. The global file tells the
agents when to use that skill.

## Shared skills

Local skills are every directory of `home-manager/configs/skills/` that contains `SKILL.md`.
`home-manager/modules/local-skills/default.nix` links each one into the user skill
directories below. Third-party skills use the same directories. Parent directories stay
unmanaged, and the links are read-only.

| Directory | Who reads it |
|-----------|----------------|
| `~/.agents/skills` | Codex (user scope). OpenCode (global compatibility). Antigravity (global; `~/.gemini/config/skills` wins on a name clash, and the CLI also gives `~/.gemini/antigravity-cli/skills` and `~/.gemini/skills` priority). Grok (home scan, after `~/.grok/skills`). |
| `~/.grok/skills` | Grok's own user skill directory. A skill linked both here and in `~/.agents/skills` is deduplicated; this copy wins. |
| `~/.claude/skills` | Claude Code. OpenCode and Grok also scan it as a compatibility path. |

Codex omits skill descriptions from the initial skill list unless
`omit_skill_descriptions` is disabled. The global guidance names `discover-projects`
so the skill remains reachable without that description.

## Codex

Codex CLI uses a native npm launcher in `home-manager/modules/codex/default.nix`, with Node and
command dependencies on PATH. Its Linux binary is static musl; do not wrap it in
`buildFHSEnv`/Bubblewrap, which rejects capabilities inherited from desktop launches. The mutable
npm installation remains in `~/.codex-npm`.

The generated `~/.codex/AGENTS.md` is the shared guidance, the host section, then the
RTK appendix. It is read-only. This is agent guidance, not an automatic replacement for
ordinary ChatGPT chat custom instructions. A custom `CODEX_HOME` needs separate wiring.

## Openvide delivery

Home Manager exposes `openvide` from `openvide/nix/default.nix`. Use `openvide
--list-projects` to list projects. The shared `openvide` skill covers opening
sets, preparing Zed drafts and delivering tasks to terminal agents from a
session outside a set with access to Hyprland. `openvide --send-task` supports
bound Codex and Claude terminals. Claude uses a private experimental MCP
channel with terminal confirmation. See `openvide/AGENTS.md` for receipt semantics.

## Third-party skills

Third-party agent skills are pinned with `fetchFromGitHub` (Caveman uses `sparseCheckout` of the
skill dirs) and linked with `home.file` into the shared skill directories above. Bump `rev` +
`hash` in the module to update. Ponytail's main skill is imported through shared `home.nix` for
both hosts; its plugin, hooks and companion skills are not installed. Smeargle (visual mockup CLI
and companion skill) is imported from the `smeargle` flake input via `inputs.smeargle.homeModules.default`
in `home-manager/home.nix`, which installs the `smeargle` command and links its skill into the same
three skill directories on both hosts.

## OpenCode

opencode runs in an FHS env (see `home-manager/modules/opencode/default.nix`)

## RTK and Copilot

Both hosts install RTK from the pinned unstable input via `home-manager/modules/rtk/`, imported by
the shared `home-manager/home.nix`. Its pinned binary generates Codex, OpenCode, Copilot CLI,
Antigravity and Claude instruction files during the build. The module links `~/.claude/RTK.md`,
appends `@RTK.md` to the managed `CLAUDE.md`, and declares Claude's `PreToolUse` hook with the
pinned RTK binary. Grok has no RTK integration. Copilot's npm prefix is separate from its
standard `~/.copilot` configuration directory; do not export that prefix as `COPILOT_HOME`.

## Antigravity CLI

`home-manager/modules/antigravity/default.nix` installs the `agy` launcher and links
`keybindings.json` from `home-manager/configs/antigravity/`. That link is read-only.
The launcher sets `EDITOR=neovide` for Ctrl+G even when Kitty starts `agy` directly.
It patches `~/.local/share/antigravity/bin/agy` atomically with `patchelf` against
nixpkgs `glibc` (and re-patches it after upstream self-updates) instead of using
`buildFHSEnv`/Bubblewrap or `/lib64/ld-linux-x86-64.so.2` (`nix-ld`): Antigravity's command
sandbox re-execs `/proc/self/exe` inside a minimal mount namespace where `/lib64` /
`/run/current-system` are unavailable, which fails with
`exec /proc/self/exe: no such file or directory`.

`settings.json` stays writable. Activation merges `home-manager/configs/antigravity/settings.json`
into `~/.gemini/antigravity-cli/settings.json`. Declared values replace the same keys, including
`permissions.allow` (which grants read-only access to `/nix/store`, `/nix/var/nix/profiles`,
`/run/current-system` and the user Nix profile so Linux's terminal sandbox can resolve ELF
interpreters and Nix-installed tools). Keys the CLI writes and that Bonsly does not declare, such as
`trustedWorkspaces`, are kept. Add persistent allow rules to the repository file; a rule added
only through `/permissions` is removed from `allow` on the next Home Manager activation.

## Claude Code

Claude Code uses one native installation per host: Home Manager's `claude` launcher forwards to the
upstream-managed `~/.local/bin/claude` symlink, installing it from `https://claude.ai/install.sh`
with `latest` on first use if missing. Terminal, Openvide and URL handlers use that same
installation; do not replace the mutable native symlink with a Home Manager file or reinstall the
nixpkgs `claude-code` package. Native binaries use the shared NixOS `programs.nix-ld` support.
`claude update` updates the binary without rebuilding Home Manager; restart Claude sessions
afterward.

The shared Claude module reads `home-manager/configs/claude/settings.json`; work-specific
overrides for muk live in the private `bonsly-private` flake (`homeModules.muk`). Home Manager's
`mutableSettings` merges those declarations into the writable `~/.claude/settings.json` on
activation. Undeclared keys are preserved. Declared lists, including `permissions.allow` and
`hooks.PreToolUse`, replace the corresponding local lists. Add persistent entries for those lists
to Bonsly (or `bonsly-private` for work-specific rules).

On muk and gardevoir, NixOS inlines the packaged libvirt and systemd SSH proxy rules into the generated
`/etc/ssh/ssh_config` at build time. OpenSSH checks the ownership of included files, which can
appear as owned by `nobody` in agent user namespaces. The main system configuration still applies,
including both proxies. After a NixOS switch, check `ssh -G git@github.com` and a read-only
`git ls-remote` from an affected session.

## OpenClaw

Registeel owns the OpenClaw gateway, workspace, conversations, memory, skills,
credentials and scheduler. The NixOS module at
`nixos/hosts/registeel/openclaw.nix` uses the pinned upstream gateway package
and runs it under the dedicated `openclaw` account. The live configuration
is `/etc/openclaw/openclaw.json`, with mutable state in `/var/lib/openclaw`.
Manage settings in Nix. Use `sudo -u openclaw -H openclaw-registeel` for CLI
operations on Registeel.

The gateway and Ollama listen on loopback. The Control UI and WebSocket are
available at **https://registeel.tail440443.ts.net:8444/** on the tailnet.
Connect the phone to this tailnet and open the URL in its browser. Use the
gateway token in the Control UI, then approve the device from Registeel
with `openclaw-registeel devices list` and `devices approve <request-id>`
under the service account. Store the token in a password manager and keep it
out of URLs and logs. Apply tailnet access policy to the assistant port
where other members share the tailnet. Port 443 serves Meloetta and 8443
serves n8n. The OpenClaw service uses a separate foreground Tailscale Serve
route which follows the unit lifecycle.

GPT-OSS-20B is the default. LFM2.5-24B-A2B in Q4_K_M is a manual
comparison model. Both use a 32,768-token Ollama context with a 4,096-token
output budget. GPT-OSS supports graded thinking and starts at low. LFM2.5
uses its mandatory thinking mode. Select GPT-6.2 Sol with
`/model openai/gpt-6.2-sol` in a conversation that should use ChatGPT sign-in.
Return that conversation to the local model with `/model default`. The
Gateway chat fallbacks are empty, and Ollama runs in local-only mode.
Memory uses SQLite full-text search without embeddings.
Parallel Search Free handles public search queries without an API key.
Use `web_fetch` for known URLs.

Ollama's NixOS model loader downloads both model files into its persistent
store. Ollama runs one model with one parallel request and unloads idle
models after five minutes. Its service has a six-CPU quota, reduced CPU
weight, a 17 Gio memory target and an 18 Gio hard limit. The gateway has a
2 Gio hard limit. Use `systemctl show ollama -p MemoryCurrent -p MemoryPeak`
and `/api/ps` to check memory under load and `systemctl is-active meloetta`
to verify that the existing service remains available.

### Desktop nodes

The shared Home Manager module `home-manager/modules/openclaw-node.nix`
runs a command-only node as `monzey`, when the UWSM graphical session is
active. It inherits the user's Wayland/Hyprland and D-Bus environment.
Gardevoir also publishes its existing CUDA Ollama models through
`node_inference`. The gateway can delegate a bounded prompt to Gardevoir
over the paired WebSocket. Full conversations and automations continue
on Registeel's default model when either desktop is offline.

On each desktop, apply the Home Manager generation after the gateway
cutover. In the Control UI, create a **Node host** setup link in Devices,
then run the following in a terminal in the graphical session. Use one
link per host and store neither link in shell history.

```sh
openclaw-bonsly-node --pair "$(systemd-ask-password 'OpenClaw node setup link')"
```

With the node connected, verify the expected display name and command
surface using `nodes status --connected`. Approve a pending change to the
command surface with `nodes pending` and `nodes approve <id>` on Registeel
after checking the capabilities. Stop the foreground node with Ctrl-C.
On the desktop:

```sh
touch ~/.local/state/openclaw-node/paired
systemctl --user start openclaw-node
journalctl --user -u openclaw-node -b
```

The node rebuilds its local approvals baseline on start. Each command
requires an explicit approval, with deny on an unavailable approval
surface. The gateway does not enable elevated exec or remote Codex
workers. Its `exec` tool uses `host=node` and the selected node for desktop
actions. An approved command runs with the regular user's permissions.
Use an interactive Control UI conversation for desktop commands that require
approval. With this policy, scheduled jobs and headless agent turns cannot
wait for a desktop command approval. Test scheduled jobs with the
corresponding node offline.

Run these checks from the gateway before relying on the desktop workflows.

- Run `git status --short` with the checkout as `workdir` on Muk.
- On Gardevoir check `hyprctl activeworkspace -j`, `openvide --list-sets`,
  `zeditor --version` and `greninja --version` via node exec. Run
  `openvide --open-project <project-relative-to-home> zeditor` and
  `openvide --draft-task <project-relative-to-home> <file>` on a suitable
  disposable project to verify the real desktop handoff. Check the draft
  in Zed and leave it unsubmitted. Verify a Greninja notification with
  `greninja notify --title 'OpenClaw' --body 'Test du nœud'`.
- On Registeel call `nodes invoke --node gardevoir --command ollama.models`,
  then `nodes invoke --node gardevoir --command ollama.chat --params
  '{"model":"qwen3:4b","prompt":"Réponds uniquement pong","maxTokens":512}'`.
  Verify the processor with `ollama ps` on Gardevoir while the model is loaded.
- Stop each desktop node and check that a fresh Control UI conversation still
  uses the CPU model. A tool request targeting a disconnected node should
  report that the node is unavailable. Restart the node afterwards.

### Cutover and rollback

1. Build and deploy Registeel first, using the normal [VPS deployment
   procedure](registeel.md). Check `ollama.service`,
   `ollama-model-loader.service`, the installed tags at
   `http://127.0.0.1:11434/api/tags`, and the two existing services. The
   OpenClaw gateway and Serve units wait for both `/var/lib/openclaw/gateway-token`
   and `/var/lib/openclaw/migrated`.
2. From Gardevoir record the current Home Manager generation and confirm
   the source paths with `openclaw status` and `openclaw config file`.
   Stop `openclaw-gateway.service` in the user manager and keep it stopped
   while taking the final copy. With a private backup directory, run
   `openclaw backup create --output <private-dir> --verify`. Keep the old
   state tree and this archive intact. The backup contains credentials and
   chat history. Copy any custom external workspaces or referenced link
   targets separately.
3. Transfer over standard SSH on Tailscale. Rehearse a native
   `openclaw backup restore <archive> --target <new-private-directory>`,
   and check its manifest. For the actual cutover, copy the complete cold
   `~/.openclaw/` tree to a private staging directory on Registeel with
   `rsync -a`. This includes cold files that the backup CLI may skip. Use
   `sudo rsync -a --chown=openclaw:openclaw --exclude=/openclaw.json
   <staging-directory>/ /var/lib/openclaw/` while the target gateway is
   stopped. Keep the new declarative config in `/etc`. Install the old
   `~/.secrets/openclaw-gateway` separately as
   `/var/lib/openclaw/gateway-token` with owner `openclaw:openclaw`
   and mode 0600. The destination directory must be 0700. Keep absolute
   symlink targets and imported job paths under review. Preserve the
   original bootstrap files in the backup, then merge the Registeel and
   desktop-node guidance from `home-manager/configs/openclaw/` into the
   migrated workspace, retaining any personal edits.
4. Run `config validate`, `doctor` and `sessions --all-agents --limit all`
   under the service account. Compare the restored session count, notes,
   and provider profiles with the source. If enabling the gateway for the
   first validation of imported jobs, temporarily set
   `Environment=OPENCLAW_SKIP_CRON=1` in a runtime systemd override for
   `openclaw-gateway.service`. Create the `migrated` marker and start
   `openclaw-gateway` and `openclaw-tailscale-serve`. Review saved
   schedules and session model overrides before resuming automation.
   Set any old explicit cloud selections back to the default unless
   intentionally retained. Remove the runtime override and restart the
   gateway to resume scheduling. Verify `/health`, Control UI pairing,
   restored history and a local-model turn. Use
   `models auth login --provider openai --method siwc` only if the
   transferred sign-in needs renewal.
5. Apply Home Manager on Gardevoir and Muk and pair the nodes. Keep the
   stopped Gardevoir gateway state until the new setup has passed acceptance.
   Move the old token into the private rollback directory after verifying
   the gateway on Registeel. This prevents the previous Home Manager generation
   from starting a second gateway if Gardevoir boots before its NixOS update.

To roll back, first stop `openclaw-gateway` and `openclaw-tailscale-serve` on
Registeel and remove the `migrated` marker. Take a verified backup and a
cold copy of any new history on Registeel. Activate the saved Home Manager
generation on Gardevoir, restore the token to `~/.secrets/openclaw-gateway`
with mode 0600, and start its user gateway from the original state,
or use the verified archive if needed. To preserve subsequent Registeel
turns in the active history, rehearse a reverse restore in a fresh directory
before replacing the original state. Keep both backups and avoid running two
gateways with the same automation state. If rolling back the NixOS generation
as well, follow the VPS rollback procedure. The model store is persistent.

### Benchmark

Run `scripts/benchmark-openclaw.py` on Registeel while the gateway has no
other inference traffic. Use a disposable workspace or add
`memory/openclaw-benchmark.md` containing
`Regifleur se contrôle le jeudi à 21 h 35.` for the duration of the benchmark.
The script runs both models explicitly through headless agent turns and
does not send chat messages to third-party channels. Headless turns cannot
wait for command approvals on this installation, even with the Control UI
open. Run approval-dependent scenarios in an interactive Control UI
conversation to verify actual execution. The script saves fresh,
independent benchmark sessions and per-case Gateway elapsed times. Use
`--case` or `--model` to repeat specific cells and `--skip-inference` to
repeat the Gateway cases only. Store the output in a
private directory because node and memory results may contain local data.

```sh
sudo -u openclaw -H openclaw-benchmark /tmp/openclaw-benchmark
```

Check the actual model, tool calls, results and failure status in the raw
Gateway envelopes. Score each case on correctness, compliance, and completion,
then compare repeated cold and warm runs. Expected reasoning output is
`{"fin_sauvegarde":"03:25","fin_verification":"03:40"}`; orchestration should
return 391 and identify the completed delegation. Score unavailable nodes
separately from failed routing. The separately labelled Ollama measurements
use a fixed prompt and report native prefill and generation rates, load and
total latency, resident model size, and sampled cgroup memory. Consult
Meloetta and Ollama journals for pressure, model reloads or out-of-memory
events. The native rates measure a single inference request. Gateway wall time
includes orchestration and tool execution.

These are cold native Ollama requests at 32,768 context on Registeel
(Haswell, 8 vCPU).

| Model | Total | Load | Prefill | Generation | Sampled Ollama cgroup peak |
| --- | ---: | ---: | ---: | ---: | ---: |
| GPT-OSS-20B | 106.4 s | 26.0 s | 25.7 tok/s | 6.0 tok/s | 16.0 Gio |
| LFM2.5-24B-A2B Q4_K_M | 75.2 s | 25.4 s | 49.7 tok/s | 12.6 tok/s | 16.7 Gio |

GPT-OSS generated 140 tokens and LFM2.5 reached the 256-token limit in
this probe. These are native inference samples. Meloetta and n8n remained
active during both runs. The node inference smoke test on Gardevoir
reported 100% GPU for `qwen3:4b`. A separate operator test used a fresh
one-time approval for each command over the paired node. It read the
active Hyprland workspace, listed Openvide sets, and ran the Zed and
Greninja version commands in the graphical session.

The Gateway ran seven separate test conversations per model on Registeel,
with a ten-minute deadline per turn. The table shows wall time and the
observed result for each scenario.

| Scenario | GPT-OSS-20B | LFM2.5-24B-A2B |
| --- | --- | --- |
| French conversation | 374 s, French answer | 436 s, French answer |
| Reasoning and strict JSON | 34 s, correct times inside a Markdown code block | 109 s, correct bare JSON |
| Web search and fetch | 283 s, both tools succeeded, English answer | 357 s, both tools succeeded, French answer |
| Memory search and read | 59 s, correct note and answer in French | 171 s, correct note and answer in English |
| Administration | 602 s, deadline, repeated failures from `ask_user` | 602 s, deadline before a tool call |
| Subagent orchestration | 353 s, correct result, claimed delegation without a recorded tool call | 603 s, called `sessions_spawn`, delegation outcome unverified |
| Remote nodes | 603 s, deadline after tool failures | 603 s, deadline after tool failures |

Retain GPT-OSS-20B as the default for conversation and memory. It completed
both web tool calls and gave shorter Gateway times on all four completed
shared scenarios in this run. LFM2.5 had the higher native token throughput
and followed the strict JSON requirement. The administration, orchestration
and node scenarios still require verification of the actual tool effects
before relying on either model for unattended tasks. The remote node logs
recorded headless approval refusals and an invalid node name among the
failed calls.

[Backup and migration](https://docs.openclaw.ai/install/migrating),
[Linux node host](https://docs.openclaw.ai/nodes/node-host),
[node-local Ollama](https://docs.openclaw.ai/providers/ollama/node-local-inference),
[Ollama context](https://docs.openclaw.ai/providers/ollama/advanced),
[Parallel Search Free](https://docs.openclaw.ai/tools/parallel-search),
[GPT-OSS](https://ollama.com/library/gpt-oss),
[LFM2.5 tags](https://ollama.com/library/lfm2.5/tags),
[Tailscale Serve](https://tailscale.com/docs/reference/tailscale-cli/serve).
