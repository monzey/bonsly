# Desktop configuration

Paths below are relative to the Bonsly root. For gardevoir hardware and activation checks,
see [gardevoir.md](gardevoir.md).

## Hyprland configuration

Hyprland monitor/workspace layouts live in `home-manager/configs/hyprland/hosts/<host>.lua`;
`home-manager/modules/hyprland.nix` prepends the selected layout to the shared `hyprland.lua`. Other Hyprland
files remain symlinked.

Hyprland disables animations for all layers whose namespace starts with `greninja` so Greninja controls panel transitions.

On each Hyprland start, the shared config exports `WAYLAND_DISPLAY` and `XDG_CURRENT_DESKTOP`
to the systemd user session, then waits for `xdg-desktop-portal-hyprland` and
`xdg-desktop-portal` to restart. This reconnects the screen share picker after a compositor
restart. On gardevoir, the same startup command starts `app-vesktop.service` once both
portals are ready, so Vesktop can open the picker on its first share attempt.
Home Manager declares the user service in `home-manager/hosts/gardevoir.nix`.
After `update -h`, start a fresh desktop session and try sharing a window in Vesktop.

## Applications and workspaces

On gardevoir, Hyprland places Vesktop on workspace 3 (`vesktop`, Super+Ctrl+N).
The host layout starts Steam on workspace 4 (`ia`, Super+Ctrl+P) and ChatGPT Desktop on
workspace 9 (`conf`, Super+Ctrl+S). Super+Ctrl+I opens Codex from `$HOME` on gardevoir.
The shared profile reads shortcut overrides from `hostBindings`.

### muk desk

With DP-6, DP-7 and DP-5 connected, Hyprland disables eDP-1. Removing any one
external display restores the panel. Hyprland launches ChatGPT on DP-6 (`chatgpt`), btop on DP-6
(`monitor`), Firefox on DP-7 (`web`) and Slack on DP-5 (`slack`) silently.
Chromium also opens on `test` when `BONSLY_DEBUG_URL` is set. At session start, the three external
displays show ChatGPT, Firefox and Slack from left to right, with focus on
Firefox. On the laptop alone, the session starts on Slack. Partial desk layouts
keep Hyprland's selection. Reloading the config leaves the current selection
alone. Codex and gh-dash have no dedicated
workspace or autostart on muk.

The following shortcuts use Super+Ctrl on muk.

| Key | Action | Display |
|---|---|---|
| S | Open the team's GitHub Project view in Firefox (same `default` profile as `web`) or return to `stories` | DP-7 |
| I | Reuse the master Claude terminal or start it in `~/rg` | DP-5 |
| D | Open or focus ChatGPT | DP-6 |
| N | Slack | DP-5 |
| J | Web | DP-7 |
| Z | Manual Chromium testing with DevTools | DP-6 and DP-7 |
| E | Expand the visible Openvide set or restore the previous workspaces | All three |
| W | Toggle the set's Playwright browser and the previous central workspace | DP-7 |

The GitHub view opens on demand in a regular Firefox window that shares the
`default` profile with `web`. The old Codex pair and monitor bindings
are disabled on muk. The generic workspace picker still exposes open windows.
The host helper `home-manager/configs/hyprland/scripts/muk-desk.py` routes
new browser windows only when their process ancestry includes Playwright and
a known Openvide agent. Headless runs, remote browsers and existing Chromium
sessions connected via CDP keep their usual behaviour. A browser on a separate
workspace must be moved to the shell workspace before floating it over logs.

## Remote access to muk

`nixos/hosts/muk/default.nix` enables OpenSSH on the Tailscale interface, using public-key
authentication for `monzey` with the public key in `home-manager/configs/ssh/`.

After applying both profiles on muk (`update -s && update -h`), run `ssh -t muk claude` from gardevoir to start
Claude Code on muk.

## Workspaces and Openvide

| Shortcut | Action |
|---|---|
| Super+Space | Launch an application (`greninja launcher`) |
| Super+Shift+Space | Create and focus a named workspace (`greninja-workspace-create`) |
| Super+Tab | Switch workspaces (`greninja spaces`) |
| Super+Shift+N | Open a project or worktree with an agent and focus its set (`greninja-openvide open`) |
| Super+Ctrl+O | Focus an existing Openvide set (`greninja-openvide switch`) |
| Super+Ctrl+A | Ask the local Ollama model for a scene and open it in the Greninja picker (`greninja-scene`) |
| Super+N | Open or focus the set's Neovide editor (`openvide --toggle-tool editor`) |
| Super+G | Toggle the set's Lazygit tool (`openvide --toggle-tool lazygit`) |
| Super+X | Toggle the set's terminal (`openvide --toggle-tool terminal`) |

Openvide lists Zed first in the agent picker for projects and worktrees. It opens the
checkout directly in Zed (`zeditor`), with the ACP agents described in [Agent tools](agent-tools.md#zed-external-agents).
The other choices start in Kitty. Each set starts one agent in its code workspace.
`greninja-openvide open` then switches focus to that set. Openvide implementation and invariants
live in `openvide/AGENTS.md`.

`greninja-scene` (`home-manager/scripts/greninja-scene.sh`) sends the active workspace and the
open Openvide sets to the local `qwen3:4b` server. The picker only keeps ids the script already
listed: `focus:` plus a set name, or `panel:system`, `panel:spaces`, `panel:launcher`.
The script runs only the Ollama request through `greninja loading --texte "Génération de la scène" -- curl …`.
After 200 ms, the shell displays the label at the bottom of the focused output.
The connection closes as soon as curl exits, before the picker opens. The request keeps
its 90-second timeout and runs even when the Greninja control socket is unavailable.
With an older Greninja package, the script runs curl directly.

Hyprland hides special workspaces when switching workspace. The `openvide-shortcuts` window rule
prevents Openvide's Lazygit/terminal windows from inhibiting compositor shortcuts
(`home-manager/configs/hyprland/hyprland.lua`).

## Firefox

Firefox uses profile `default` on both hosts. Shared Hyprland autostart must allow remote commands
(no `--no-remote`); `home-manager/home.nix` routes HTML and HTTP/HTTPS links through
`firefox-default.desktop` with the same explicit profile.

Firefox stable uses `unstablePkgs.firefox` in `home-manager/home.nix`; update the Home Manager
`nixos-unstable` input for browser updates.

## Fonts

Fontconfig is enabled in `home-manager/home.nix`; its `refreshFontCache` activation rebuilds user
font caches after package installation and config linking on every Home Manager switch.

## Editors

Home Manager installs Zed (`zeditor`) through `programs.zed-editor` in `home-manager/home.nix`
alongside VS Code and Neovim on both `muk` and `gardevoir`. On activation, `userSettings` merges
`git_panel.starts_open = true` and `project_panel.starts_open = false` into
`~/.config/zed/settings.json` (alongside the ACP `agent_servers` described in
[Agent tools](agent-tools.md#zed-external-agents)) so new workspaces open on the Git panel,
while `userKeymaps` merges `Alt+J` (`workspace::ActivatePaneLeft`) and `Alt+M`
(`workspace::ActivatePaneRight`) into `~/.config/zed/keymap.json` (including overriding `alt-j`
in `Editor && edit_prediction`). Other settings and bindings remain editable in Zed.

## Shared Lazygit package

Lazygit is defined once in `openvide/nix/lazygit.nix` and shared between Home Manager and Openvide.
Update its version/source hash and check the Openvide patch (`openvide/nix/patches/lazygit-context.patch`) there.
The patch adds remote URLs, worktree paths and full commit descriptions only when `OPENVIDE_GIT_OVERVIEW=1`;
native `gui.sidePanels` in `openvide/profiles/lazygit.yml` selects worktrees/remotes. Ordinary terminal use
keeps the upstream behaviour. Package builds test presentation and configuration.

Native build revisions are hashes of filtered component sources, independent of Bonsly's Git HEAD.

For Unified.nvim, see the [Neovim README](../home-manager/configs/nvim/README.md).
