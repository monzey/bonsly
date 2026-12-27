# Desktop configuration

Paths below are relative to the Bonsly root. For gardevoir hardware and activation checks,
see [gardevoir.md](gardevoir.md).

## Hyprland configuration

Hyprland monitor/workspace layouts live in `home-manager/configs/hyprland/hosts/<host>.lua`;
`home-manager/modules/hyprland.nix` prepends the selected layout to the shared `hyprland.lua`. Other Hyprland
files remain symlinked.

On each Hyprland start, after exporting `WAYLAND_DISPLAY` and `XDG_CURRENT_DESKTOP` to the
systemd user session, the shared config restarts `xdg-desktop-portal-hyprland` and
`xdg-desktop-portal`. A compositor restart otherwise leaves the previous portal connected
to the old session, and the screen share picker stops opening. This does not restart a
portal that hangs during a session that never restarts Hyprland.

## Applications and workspaces

Host-specific autostart also lives in those Hyprland host files: `gardevoir` starts Vesktop on
workspace 3 (`vesktop`, Super+Ctrl+N), Steam on workspace 4 (`ia`, Super+Ctrl+P) and ChatGPT Desktop
on workspace 9 (`conf`, Super+Ctrl+S); `muk` keeps Slack on workspace 3, starts Codex in `~/monzey`
on workspace 4 (`ia`, Super+Ctrl+P) on the right desk screen (DP-5), ChatGPT Desktop on the named
`chatgpt` workspace on the middle desk screen (DP-7), and `gh dash` in Kitty on workspace 9
(Super+Ctrl+S). Super+Ctrl+P displays the ChatGPT workspace on DP-7 and Codex workspace 4 on DP-5,
starting either application if its workspace is empty. On muk, Super+Ctrl+S opens or focuses gh-dash
on workspace 9, using DP-7 at the desk and the focused monitor when away from the desk. The host
profile supplies optional `hostBindings` overrides consumed by the shared Hyprland configuration.

`Super+Ctrl+I` opens the shared named workspace `agent`: Codex from `$HOME` on gardevoir's left
screen (DP-2), and Claude from `$HOME/rg` on muk's middle desk screen (DP-7). The shortcut reuses
the existing terminal on that workspace.

On gardevoir, Hyprland opens new windows with class `steam_app_<id>` on a dedicated `steam-<id>`
workspace on DP-1 and follows the game. The host rules live in
`home-manager/configs/hyprland/hosts/gardevoir.lua`.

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

Openvide starts a single agent terminal in the project's code workspace on any monitor layout;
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

## Shared Lazygit package

Lazygit is defined once in `openvide/nix/lazygit.nix` and shared between Home Manager and Openvide.
Update its version/source hash and check the Openvide patch (`openvide/nix/patches/lazygit-context.patch`) there.
The patch adds remote URLs, worktree paths and full commit descriptions only when `OPENVIDE_GIT_OVERVIEW=1`;
native `gui.sidePanels` in `openvide/profiles/lazygit.yml` selects worktrees/remotes. Ordinary terminal use
keeps the upstream behaviour. Package builds test presentation and configuration.

Native build revisions are hashes of filtered component sources, independent of Bonsly's Git HEAD.

For Unified.nvim, see the [Neovim README](../home-manager/configs/nvim/README.md).
