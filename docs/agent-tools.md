# Agent tool integrations

Paths below are relative to the Bonsly root. Edit the declared modules and source configuration;
generated files and mutable upstream installations have different ownership.

## Codex

Codex CLI uses a native npm launcher in `home-manager/modules/codex/default.nix`, with Node and
command dependencies on PATH. Its Linux binary is static musl; do not wrap it in
`buildFHSEnv`/Bubblewrap, which rejects capabilities inherited from desktop launches. The mutable
npm installation remains in `~/.codex-npm`.

`home-manager/modules/codex/default.nix` assembles common guidance and only the selected host's
context into `~/.codex/AGENTS.md`. Edit its sources in `home-manager/configs/codex/`; the generated
file is read-only. This is agent/Codex guidance, not an automatic replacement for ordinary ChatGPT
chat custom instructions. A custom `CODEX_HOME` needs separate wiring.

## Openvide delivery

Home Manager exposes `openvide` through Caelestia's `with-cli` package. Use `openvide
--list-projects` to list projects. `openvide --send-task` supports bound Codex and Claude terminals;
Claude uses a private experimental MCP channel with terminal confirmation. See
`desktop/caelestia/openvide/AGENTS.md` for receipt semantics.

## Third-party skills

Third-party agent skills are pinned with `fetchFromGitHub` (Caveman uses `sparseCheckout` of the
skill dirs) and linked with `home.file`. Same store path into `~/.agents/skills`, `~/.grok/skills`
and `~/.claude/skills`. Parents stay unmanaged. Read-only at runtime. Bump `rev` + `hash` in the
module to update. Ponytail's main skill is imported through shared `home.nix` for both hosts; its
plugin, hooks and companion skills are not installed.

## OpenCode

opencode runs in an FHS env (see `home-manager/modules/opencode/default.nix`)

## RTK and Copilot

Both hosts install RTK from the pinned unstable input via `home-manager/modules/rtk/`, imported by
the shared `home-manager/home.nix`. Its pinned binary generates Codex, OpenCode, Copilot CLI and
Antigravity integration files during the build. The module declares Claude's `PreToolUse` hook
with the pinned RTK binary. Home Manager applies it before `rtk init` installs the Claude
documentation. Grok has no RTK integration. Copilot's npm prefix is separate from its
standard `~/.copilot` configuration directory; do not export that prefix as `COPILOT_HOME`.

## Antigravity CLI

`home-manager/modules/antigravity/default.nix` installs the `agy` launcher and links
`keybindings.json` from `home-manager/configs/antigravity/`. That link is read-only.

`settings.json` stays writable. Activation merges `home-manager/configs/antigravity/settings.json`
into `~/.gemini/antigravity-cli/settings.json`. Declared values replace the same keys, including
`permissions.allow`. Keys the CLI writes and that Bonsly does not declare, such as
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

The shared Claude module reads `home-manager/configs/claude/settings.json` and adds the overrides
in `home-manager/configs/claude/muk.json` on muk. Home Manager's `mutableSettings` merges those
declarations into the writable `~/.claude/settings.json` on activation. Undeclared keys are
preserved. Declared lists, including `permissions.allow` and `hooks.PreToolUse`, replace the
corresponding local lists. Add persistent entries for those lists to Bonsly. muk pre-approves
`*.dashboard.rg-supervision.local` for WebFetch and sandbox networking, the `npx playwright` /
`playwright` command prefixes, and the exact command `ssh dev@localhost -p 8888`. Playwright command
permissions cover their arguments globally; they do not restrict Playwright to that domain or to
headless mode.

On muk and gardevoir, NixOS inlines the packaged libvirt and systemd SSH proxy rules into the generated
`/etc/ssh/ssh_config` at build time. OpenSSH checks the ownership of included files, which can
appear as owned by `nobody` in agent user namespaces. The main system configuration still applies,
including both proxies. After a NixOS switch, check `ssh -G git@github.com` and a read-only
`git ls-remote` from an affected session.
