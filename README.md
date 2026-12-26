<p align="center">
  <img src="https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/438.png" width="96" alt="Bonsly" />
</p>

<h1 align="center">Bonsly</h1>

<p align="center">
  Declarative multi-host <strong>NixOS</strong> &amp; <strong>Home Manager</strong> configuration — workstations, customised Caelestia desktop shell, and VPS.
</p>

<p align="center">
  <a href="https://github.com/monzey/bonsly/actions/workflows/ci.yml"><img src="https://github.com/monzey/bonsly/actions/workflows/ci.yml/badge.svg?branch=master" alt="CI" /></a>
</p>

## Hosts

| Host | Role | Stack |
| --- | --- | --- |
| `muk` | Development workstation (Intel) | NixOS, Home Manager, Hyprland, Caelestia |
| `gardevoir` | Personal workstation (AMD & NVIDIA) | NixOS, Home Manager, Hyprland, Caelestia |
| `registeel` | VPS server | NixOS server baseline, Tailscale, Meloetta |

## Highlights

- **Declarative & reproducible** — Full system (`nixos/`) and user (`home-manager/`) configurations managed as Nix flakes.
- **Customised Caelestia desktop shell** — Lives in `desktop/caelestia/` as a local flake and full-history Git subtree, including **Openvide** for project sets, Git worktrees, and AI agent handoff.
- **Automated verification** — Isolated checks via `./scripts/check.sh` and `devenv.nix` covering scripts, Rust tooling, Nix evaluation, and NixOS VM tests.
- **Clean separation of private config** — Work-specific overrides live in a separate private flake (`bonsly-private`), stubbed in CI.

## Repository layout

```text
flake.nix             Unified root flake (NixOS, Home Manager, and checks)
nixos/                System config, shared modules, host profiles (muk, gardevoir, registeel), VM tests
home-manager/         User config, host profiles, modules, scripts, and app configs
desktop/caelestia/    Customised Caelestia shell (local flake + Git subtree) and Openvide
scripts/              Verification runner (check.sh)
docs/                 Host, desktop, server, and agent tooling documentation
```

## Usage

### Fresh NixOS install

Run as user `monzey` on a NixOS installation. Because `flake.nix` references private inputs, Nix must be able to authenticate to GitHub as `root` (for example via `access-tokens` in Nix configuration) before running `./setup`.

```bash
mkdir -p ~/monzey
git clone https://github.com/monzey/bonsly.git ~/monzey/bonsly
cd ~/monzey/bonsly
BONSLY_HOST=gardevoir ./setup   # or muk
```

`BONSLY_HOST` is required when the hostname is still the default `nixos`. Adding a new machine other than `muk` or `gardevoir` requires creating its host profile and `hardware-configuration.nix` first.

After initial activation, place your private SSH key at `~/monzey/bonsly/home-manager/configs/ssh/id_ed25519` and run `update -h`.

### Daily updates

```bash
update -h      # Switch Home Manager via nh
update -s      # Switch NixOS via nh
update -r      # Reload Hyprland
update -hsr    # All three
update -v      # Deploy registeel from gardevoir or muk (build, test, fresh SSH, boot)
```

### Verification (without activating)

```bash
./scripts/check.sh --scripts --rust --nix --stub-meloetta
```

## Caelestia desktop shell

The customised shell lives in `desktop/caelestia/`, imported with its complete Git history using `git subtree`. Edit its QML, Openvide scripts, and Nix package directly there — Home Manager consumes that local flake directly, with no separate shell repository to publish.

```bash
update -h
```

New files must be staged in Git before building. Runtime settings live in `home-manager/configs/caelestia/`; Hyprland bindings live in `home-manager/configs/hyprland/`.

To merge upstream updates from a clean working tree at the repository root:

```bash
git subtree pull --prefix=desktop/caelestia https://github.com/caelestia-dots/shell.git main
```

Resolve any conflicts with local customisations, review dependency changes, and build Home Manager before activating. Updating upstream sources does not automatically update the dependencies pinned in `flake.lock`.

## Documentation

- [Desktop & Hyprland](docs/desktop.md)
- [gardevoir](docs/gardevoir.md)
- [NixOS server baseline](docs/server.md)
- [registeel VPS](docs/registeel.md)
- [Meloetta service](docs/meloetta.md)
- [Agent tools](docs/agent-tools.md)
- [Initial migration](docs/migration.md)
