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

## Caelestia configuration

`~/.config/caelestia/shell.json` and `shell-tokens.json` are writable so Caelestia can save
its settings. At each Home Manager activation, `mkImpureConfigMerger` reapplies the JSON values
from `home-manager/configs/caelestia/` and the host-specific idle overrides. It preserves keys supplied
only by the writable files. Edit the repository sources for changes to declared values that should
survive activation.

Caelestia manages idle actions for both desktops through `general.idle.timeouts` in the host
profiles. Muk locks after three minutes and turns its displays off after five minutes. Gardevoir
turns its displays off after five minutes and suspends then hibernates after ten minutes.

## Remote access to muk

`nixos/hosts/muk/default.nix` enables OpenSSH on the Tailscale interface, using public-key
authentication for `monzey` with the public key in `home-manager/configs/ssh/`. It also disables
systemd suspension and hibernation to keep muk reachable. `home-manager/hosts/muk.nix` removes the
automatic sleep timer from Caelestia while retaining screen locking and display off.

After applying both profiles on muk (`update -s && update -h`), run `ssh -t muk claude` from gardevoir to start
Claude Code on muk.

## Dynamic workspaces and Openvide

| Shortcut | Action |
|---|---|
| Super+Space | Launch an application or command on the current workspace |
| Super+Shift+Space | Name a dynamic workspace, then choose its first application or command |
| Super+Ctrl+Space | Switch between occupied dynamic and Steam game workspaces |
| Super+Shift+N | Open a project or worktree with an agent in the background |
| Super+Ctrl+O | Focus an existing Openvide set |
| Super+N | Open or focus the set's Neovide editor |
| Super+G | Toggle the set's Lazygit tool |
| Super+X | Toggle the set's terminal |

The dynamic workspace flow uses Caelestia's existing application launcher
(`desktop/caelestia/modules/launcher/`), entered through `caelestia-ipc workspaces create`.
Enter a name, then select an application. Escape returns to the name prompt or cancels.
In both launchers, when the application search has no results, Enter runs the entered
command in the configured Kitty terminal using the user's shell (for example `agy`).
The command terminal opens in the named workspace when using the dynamic workspace flow.
Spaces become hyphens; names can contain letters, numbers, dots, hyphens and underscores.
Caelestia launches the application in `dynamic-<name>-workspace` on the focused monitor
or reuses the existing named workspace. The switcher displays the chosen name without
the internal prefix and suffix. Empty dynamic workspaces are excluded from the picker;
Hyprland removes them when they are no longer active. Applications that reuse an existing
window can follow their own window activation behavior.

Openvide starts a single agent terminal silently in the project's code workspace on any
monitor layout. Select the set with Super+Ctrl+O before opening Neovide, Lazygit or the
terminal. Openvide implementation and invariants live in `desktop/caelestia/openvide/AGENTS.md`;
`desktop/caelestia/services/Hypr.qml` is the desktop integration point.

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

Lazygit is defined once in `desktop/caelestia/nix/lazygit.nix` and exported by the local shell
flake. Home Manager and Openvide use the same patched package. Update its version/source hash and
check the Openvide patch there; no flake input update is required. The patch adds remote URLs,
worktree paths and full commit descriptions only when `OPENVIDE_GIT_OVERVIEW=1`; native
`gui.sidePanels` in `desktop/caelestia/openvide/profiles/lazygit.yml` selects worktrees/remotes. Ordinary terminal use
keeps the upstream behaviour. Package builds test presentation and configuration.

Native build revisions are hashes of filtered component sources, independent of Bonsly's Git HEAD.

For Unified.nvim, see the [Neovim README](../home-manager/configs/nvim/README.md).
