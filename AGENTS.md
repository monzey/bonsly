# AGENTS.md — bonsly dotfiles

## Agent instructions

Keep this file focused on repository-wide workflow, entry points and safeguards.
Update it when those change. Put tool behavior, host details and implementation notes in the
relevant documentation linked below; update that documentation when its subject changes.

NixOS + Home Manager dotfiles with a customised Caelestia shell. User: `monzey`;
hosts: `muk` (development, Intel) and `gardevoir` (home, AMD/NVIDIA).

## Repo map

```text
flake.nix             Unified root flake (NixOS + Home Manager + checks)
nixos/                System configuration: configuration.nix + hosts/<host>/default.nix
home-manager/         User configuration: home.nix + hosts/<host>.nix, modules/, configs/, scripts/
desktop/caelestia/    Local shell flake and full-history Git subtree
scripts/check.sh      Isolated verification runner (scripts, Rust, Nix eval, server and Meloetta VMs)
devenv.nix            Isolated development and verification toolchain shell
WORKFLOW.md           Meloetta multi-workflow definition (tracker: GitHub Project monzey#1 -> monzey/bonsly)
.github/              CI (ci.yml), weekly flake lock update (flake-update.yml) and pull request template
.specify/             Spec Kit tooling; feature artifacts in specs/
docs/                 Host, desktop, agent integration and migration notes
```

## Entry points by task

| Task | Start here |
|------|-----------|
| Add/remove system package | `nixos/configuration.nix` |
| Add/remove user package | `home-manager/home.nix` (packages list) |
| Add/remove host-specific user package | `home-manager/hosts/<host>.nix` |
| Edit shell (zsh, aliases, env) | `home-manager/modules/zsh.nix` |
| Edit keybinds / WM behaviour | `home-manager/configs/hyprland/hyprland.lua` |
| Edit monitor layout | `home-manager/configs/hyprland/hosts/{muk,gardevoir}.lua` (monitor + workspace rules) |
| Edit screen sharing portal | `home-manager/configs/hyprland/xdph.conf` |
| Edit Neovim plugin | `home-manager/configs/nvim/lua/plugins/<name>.lua` |
| Edit Unified.nvim | `home-manager/configs/nvim/README.md` |
| Edit Neovim options/keymaps | `home-manager/configs/nvim/lua/config/` |
| Edit opencode config | `home-manager/configs/opencode/opencode.json` |
| Edit Codex CLI wrapper | `home-manager/modules/codex/default.nix` |
| Edit Codex settings and plugin choices | `~/.codex/config.toml` (managed manually and by Codex Desktop, outside Bonsly) |
| Edit global agent guidance and project discovery | `nixos/modules/agents/AGENTS.md` and `home-manager/configs/skills/discover-projects/`; installed by `home-manager/modules/agents/default.nix` (`muk`, `gardevoir`) and `nixos/modules/agents-host.nix` (`registeel`) |
| Edit Grok CLI wrapper | `home-manager/modules/grok/default.nix` |
| Edit shared RTK agent integrations (muk + gardevoir) | `home-manager/modules/rtk/default.nix`, imported by `home-manager/home.nix` |
| Edit Claude Code launcher / update channel | `home-manager/modules/claude/default.nix` (shared native installation for terminal and Openvide) |
| Edit Claude Code user settings | `home-manager/configs/claude/settings.json` (+ `bonsly-private` for muk work overrides); `programs.claude-code.mutableSettings` in `home-manager/modules/claude/default.nix` |
| Edit desktop MIME associations | `home-manager/home.nix` (shared Firefox and image defaults) + `home-manager/hosts/{muk,gardevoir}.nix` (host handlers) |
| Edit global caveman skills | `home-manager/modules/caveman/default.nix` |
| Edit shared Ponytail skill (muk + gardevoir) | `home-manager/modules/ponytail/default.nix` |
| Edit shared Smeargle CLI & mockup skill (muk + gardevoir) | Flake input `smeargle` in `flake.nix`, imported via `inputs.smeargle.homeModules.default` in `home-manager/home.nix` |
| Edit Greninja Wayland shell (toggle via `bonsly.shell`) | Flake input `greninja` in `flake.nix`, imported via `inputs.greninja.homeModules.default` in `home-manager/home.nix`; `bonsly.shell` in `home-manager/modules/hyprland.nix` and `home-manager/hosts/<host>.nix` |
| Edit local shared agent skills | `home-manager/configs/skills/` + `home-manager/modules/local-skills/default.nix` |
| Edit Antigravity CLI config | `home-manager/configs/antigravity/` + `home-manager/modules/antigravity/default.nix` |
| Edit Caelestia shell behaviour | `desktop/caelestia/` (see its `README.md`) |
| Edit dynamic workspace creation or application launch | `desktop/caelestia/modules/launcher/` and `modules/Shortcuts.qml` in the shell; see `docs/desktop.md` |
| Edit Openvide sets, worktrees, picker or agent handoff | `desktop/caelestia/openvide/AGENTS.md` |
| Update shared Lazygit (terminal + Openvide) | `desktop/caelestia/nix/lazygit.nix` (version/source) + `desktop/caelestia/openvide/nix/patches/lazygit-context.patch` |
| Edit Caelestia Shell config | `home-manager/configs/caelestia/shell.json` + `shell-tokens.json` |
| Edit icon theme | `home-manager/home.nix` (`gtk.iconTheme` + Caelestia service environment) |
| Edit opencode Neovim plugin | `home-manager/configs/opencode/plugins/nvim.ts` |
| Edit bar (waybar) | `home-manager/configs/waybar/config` + `style.css` |
| Edit widgets (eww) | `home-manager/configs/eww/eww.yuck` + `eww.scss` |
| Edit Git config/hooks | `home-manager/configs/git/` |
| Edit muk gh-dash workspace shortcut | `home-manager/configs/hyprland/scripts/gh-dash-set.sh` + `home-manager/configs/hyprland/hosts/muk.lua`; checks in the gh-dash README |
| Edit gh-dash (muk only) | `home-manager/configs/gh-dash/config.yml`, installed by `home-manager/hosts/muk.nix` |
| Edit work/private overlays & encrypted secrets (`sops-nix`) | Private flake `monzey/bonsly-private` (`.sops.yaml`, `secrets/`, stubbed in CI via `nixos/tests/private-stub`) |
| Install registeel from Debian 13 | `home-manager/scripts/install-registeel.sh` |
| Edit MCP servers | `home-manager/configs/mcphub/servers.json` |
| Edit NixOS services | `nixos/configuration.nix` (systemd, networking, etc.) |
| Edit the shared Cachix binary cache | `nixos/configuration.nix` (`extra-substituters`, `extra-trusted-public-keys`) and `.github/workflows/ci.yml` |
| Edit Tailscale module | `nixos/modules/tailscale.nix` (imported by `nixos/configuration.nix` and `nixos/hosts/registeel/default.nix`) |
| Edit Comin pull-deployment module | `nixos/modules/comin.nix` (`switch` on `registeel`, `boot` on `muk`/`gardevoir`) |
| Edit the remote Nix builder (muk to gardevoir) | `nixos/hosts/muk/default.nix`, `nixos/hosts/gardevoir/default.nix`, public keys in `nixos/hosts/gardevoir/builder-keys/`; see `docs/gardevoir.md` |
| Edit the NixOS server baseline | `nixos/modules/server.nix` and `nixos/tests/server.nix` |
| Edit the registeel VPS profile | `nixos/hosts/registeel/` and `docs/registeel.md` |
| Edit the NixOS Meloetta service | `nixos/modules/meloetta.nix` and `nixos/tests/meloetta.nix` |
| New HM module | Create `home-manager/modules/<name>.nix`, import in `home.nix` |
| Update public flake inputs | `.github/workflows/flake-update.yml` |

## Targeted documentation

Read the relevant notes before changing these areas. Paths in those notes are relative to the
Bonsly root unless stated otherwise.

- [Desktop](docs/desktop.md): Hyprland layout, shortcuts, Firefox, fonts and shared Lazygit.
- [gardevoir](docs/gardevoir.md): boot/ESP constraints, storage, locking, games, portal and controller.
- [NixOS server](docs/server.md): host inputs, SSH policy and VM test.
- [Meloetta on registeel](docs/meloetta.md): service settings, credentials, cutover and acceptance checks.
- [Agent tools](docs/agent-tools.md): launchers, skills, RTK, mutable settings and Claude permissions.
- [gh-dash](home-manager/configs/gh-dash/README.md): shortcuts, repository paths and checks.
- [Neovim](home-manager/configs/nvim/README.md): Unified.nvim configuration and Openvide startup.
- [Initial migration](docs/migration.md): installations predating host-specific outputs.
- [Openvide instructions](desktop/caelestia/openvide/AGENTS.md): sets, worktrees and agent delivery.

## Build and activation

```bash
./setup         # First NixOS and Home Manager activation on a fresh NixOS install
update -h       # Home Manager switch via nh
update -s       # NixOS switch via nh
update -r       # Hyprland reload only
update -hsr     # All three
update -v       # Deploy registeel from gardevoir or muk (build, test, fresh SSH, boot)
install-registeel -i cle  # Install registeel from Debian 13 (kexec, then effacer)
```

For verification without activation (or inside an isolated workspace/CI), use `./scripts/check.sh`
(`--scripts`, `--rust`, `--nix --stub-meloetta`, `--server-vm`, `--meloetta-vm`) or
`devenv tasks run check:all`.

`muk` and `gardevoir` share the public binary cache `https://bonsly.cachix.org`.
The substituter and its public key live in `nixos/configuration.nix`. `registeel`
keeps the Nix settings in `nixos/hosts/registeel/vps.nix`, so the VPS store stays
limited to its own closure. The Nix jobs in `.github/workflows/ci.yml`
(`nix-eval`, `nixos-server`, `nixos-meloetta`) use the same cache through
`cachix/cachix-action` (pinned by full commit SHA). A run pushes only when the
`CACHIX_AUTH_TOKEN` secret is present; a pull request without that secret stays
read-only. The `cachix` CLI is in the shared Home Manager package list for a
manual push from `muk` or `gardevoir`. Keep the auth token outside the repository.
After merge, run `update -s` on `muk` and `gardevoir`, then `update -h` to install the CLI.

`update -h` and `update -s` call `nh home switch` and `nh os switch`. The pinned `nh` shows
the build and the package diff itself, so `nvd` and `nix-output-monitor` are not installed.
Both commands resolve their flakes from cwd or `BONSLY_FLAKE` (repo root or the
corresponding flake directory); Home Manager also falls back to `~/.config/home-manager`.
Outputs are NixOS `muk` / `gardevoir` and Home Manager `monzey@muk` / `monzey@gardevoir`.
Selection uses hostname unless `BONSLY_HOST` overrides it; unknown hosts fail before switching.
`update -v` ignores `BONSLY_HOST` and requires an actual hostname of `gardevoir`
or `muk`. It builds locally in pure mode and targets `admin@registeel` over Tailscale
(override with `BONSLY_REGISTEEL_TARGET`). Verify tailnet SSH before deploying as this
closes public SSH. It does not reboot the VPS. Only the initial Debian installer needs
`BONSLY_REGISTEEL_ADMIN_ADDRESS`. See [registeel](docs/registeel.md).
Identify the actual machine before selecting a host output; see the migration notes for an old hostname.

## Working conventions

- When you add or change architecture, an entry point, or behavior an agent needs, update the existing note that owns that area in the same change: this file's table, the linked `docs/` page, or the feature `AGENTS.md`. Do not add a document when one already covers it. Versions, hashes and lock revisions stay in the Nix expression or the script that uses them.
- Agents started by opening an Openvide set (`OPENVIDE_SET_AGENT=1`) work in that set's checkout. The launcher restricts access to Openvide and desktop control for those sessions.
- For other sessions, use the shared `openvide` skill before editing a repository or creating a worktree.
  Keep the checkout already selected for the task. For a new task, prefer the main checkout when
  suitable, then reuse a suitable existing worktree if needed. Create one through Openvide only for
  a concrete isolation need or an explicit request. When continuing a task that uses a set, reopen
  or reuse its set on the same checkout. The skill lives in `home-manager/configs/skills/openvide/`
  and is distributed by `home-manager/modules/local-skills/default.nix`.
- Spec Kit uses `.agents/skills/speckit-*/` and `specs/`. Commit shared tooling, manifests,
  configuration and feature artifacts; respect `.specify/.gitignore` for local state.
- Root `flake.nix` unifies NixOS (`nixosConfigurations.{muk,gardevoir,registeel}`, with Home Manager integrated as a NixOS module on `muk` and `gardevoir` so `comin` deploys both) and standalone Home Manager (`homeConfigurations.monzey@{muk,gardevoir}` for fast `update -h` iterations without `sudo`).
- The `shell` input is `path:./desktop/caelestia` (Nix >= 2.26). Build shell edits with
  `update -h`; no separate Shell push or lock revision bump is needed. Add new files to Git before building.
- Caelestia is a full-history subtree. From a clean Bonsly root, merge upstream with
  `git subtree pull --prefix=desktop/caelestia https://github.com/caelestia-dots/shell.git main`;
  review conflicts/dependencies and build Home Manager afterward. Keep the license and subtree history.
- Shell dependencies are pinned in `flake.lock`; the subtree lock is for standalone
  development. Update lockfiles with Nix commands, not by hand; avoid unrelated input updates.
- `.github/workflows/flake-update.yml` runs every Monday at 06:00 UTC and on `workflow_dispatch`.
  It updates only `nixpkgs`, `nixos-unstable`, `neovim-nightly-overlay`, `home-manager`, `mcp-hub`,
  `sops-nix` and `comin` in the root `flake.lock`.
  It leaves `meloetta`, `bonsly-private`, the pins `gh-nixpkgs` and `shell-nixpkgs`, and the path
  inputs `shell` and `agentGuidance` unchanged, and it fails before opening a pull request if one
  of those nodes changes revision, URL or path. The pull request targets `master` on branch
  `chore/flake-lock-update`. A repository secret `FLAKE_UPDATE_TOKEN` (fine-grained PAT or GitHub
  App token with contents and pull requests write) lets that pull request start `ci.yml`. With the
  default `GITHUB_TOKEN`, the repository setting “Allow GitHub Actions to create and approve pull
  requests” must be enabled, and GitHub still does not run workflows for the generated pull request;
  close and reopen it once to start `ci.yml`. Once merged, `comin` deploys automatically (`switch` on
  `registeel`, `boot` on `gardevoir` and `muk`); `update -h` / `update -s` remain available for
  immediate local activation.
- Edit tracked configuration in `configs/`. Home Manager links most files and merges the Caelestia
  JSON settings into writable files as described in [Desktop](docs/desktop.md#caelestia-configuration).
- Scripts use `pkgs.writeShellScriptBin` in `home-manager/scripts/`, exported through `home.nix`.
- Git uses `~/.config/git/hooks`; `commit-msg` removes all `Co-authored-by` trailers.

## Tool safeguards

- Codex's native npm installation lives in `~/.codex-npm`. Do not wrap its static musl binary in
  `buildFHSEnv`/Bubblewrap: desktop-inherited capabilities prevent launch.
- Global agent guidance is `nixos/modules/agents/AGENTS.md`. Installation appends a
  « Cet hôte » section for `muk`, `gardevoir` or `registeel`. Home Manager installs
  that read-only file at `~/.codex/AGENTS.md`, `~/.grok/AGENTS.md`, `~/.gemini/AGENTS.md`
  and `~/.config/opencode/AGENTS.md`. Home Manager also installs it at
  `~/.claude/CLAUDE.md` on `muk` and `gardevoir`. The registeel profile installs the
  four `AGENTS.md` paths for `admin`. RTK appends its Codex section to the Codex copy
  and `@RTK.md` to the Claude copy on the Home Manager hosts. A custom `CODEX_HOME`
  needs separate wiring. Codex settings remain in
  `~/.codex/config.toml` outside Bonsly.
- Keep the single native Claude installation at the upstream-managed `~/.local/bin/claude` symlink.
  Do not replace it with a Home Manager file or reinstall nixpkgs `claude-code`. Preserve unrelated
  mutable Claude settings when changing activation merges.
- Copilot's npm prefix is separate from `~/.copilot`; do not export it as `COPILOT_HOME`.
- Firefox uses profile `default`. Keep remote commands enabled in Hyprland autostart (no
  `--no-remote`) and use the same profile for desktop URL handlers.
- Lazygit is shared by Home Manager and Openvide through `desktop/caelestia/nix/lazygit.nix`.
  Update its version/source hash and check the Openvide patch; no flake input update is required.

## Generated and unrelated files

- Do not manually edit `nixos/hosts/*/hardware-configuration.nix` (generated hardware configuration).
- Leave `animate/`, `wall.png`, `recdsk` and binary cursor assets in
  `home-manager/configs/cursor/` alone unless the task concerns them.
