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

gardevoir runs one OpenClaw gateway as the user service `openclaw-gateway.service`.
`home-manager/hosts/gardevoir.nix` imports `nix-openclaw.homeManagerModules.openclaw`
and sets `programs.openclaw.package` to `nix-openclaw.packages.<system>.openclaw-gateway`.
The `default` package is the same batteries-included build and also pulls summarize, camsnap, gogcli, goplaces, and sonoscli.
The module is not imported on muk. Nix mode is on: `~/.openclaw/openclaw.json` is a
symlink to the store, and `openclaw setup`, `openclaw config set`, and
`openclaw plugins install` refuse to edit it. Change `programs.openclaw` and run
`update -h`.

The gateway listens on `127.0.0.1:18789`. Its token is the regular file
`~/.secrets/openclaw-gateway` (mode `0600`), referenced by the config and never
stored in the repository. The default model is `openai/gpt-6.2-sol` with `high`
reasoning via Sign in with ChatGPT. The fallback is `ollama/qwen3:4b` on the
local Ollama server. Sign in on gardevoir
with `openclaw models auth login --provider openai --method siwc` and allow
usage from the ChatGPT plan in the browser. The credential is stored in
OpenClaw's local state. Check the selected account and endpoint with `/status`
in a new conversation and manage the OpenClaw limit in ChatGPT's Usage settings.

Workspace bootstrap files live in `home-manager/configs/openclaw/`. Home
Manager builds `~/.openclaw/workspace/AGENTS.md` from the common communication,
verification and host guidance, then appends the conversation and tool rules
from `home-manager/configs/openclaw/AGENTS.md`. OpenClaw reads project guidance
when it works in a repository. Start a new conversation after switching to
load the updated guidance.
Use `/context list` to see the injected `AGENTS.md`, `SOUL.md`, `IDENTITY.md`
and `USER.md`. The workspace's `TOOLS.md` holds the generated tool inventory.
`programs.openclaw.skills` loads `discover-projects` and `openvide` from the
same sources as the other Home Manager agents. The `openvide` skill owns the
Zed draft procedure.
The upstream unit does not install itself;
the host file adds `WantedBy = [ "default.target" ]`.

Agent commands need the `io` cgroup controller. `nixos/hosts/gardevoir/default.nix`
adds it to `user@.service` with `Delegate=cpu io memory pids`. The user manager
does not restart on switch, so the controller appears at the next login.
`update -s` is what keeps this Home Manager generation across boot, because
`home-manager-monzey.service` reactivates the generation frozen in the NixOS
build.

```sh
systemctl --user status openclaw-gateway.service
journalctl --user -b -u openclaw-gateway.service
ss -ltn 'sport = :18789'
curl -fsS http://127.0.0.1:18789/health
systemctl show user@1000.service -p DelegateControllers
```
