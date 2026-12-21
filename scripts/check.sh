#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

run_scripts=false
run_rust=false
run_nix=false
run_server_vm=false
run_meloetta_vm=false
stub_meloetta=false
stub_private=false

usage() {
  cat <<'EOF'
Usage: ./scripts/check.sh [--scripts] [--rust] [--nix] [--stub-meloetta] [--server-vm] [--meloetta-vm] [--all]

Options:
  --scripts         Run Python unit tests, shell syntax checks, and Openvide layout tests
  --rust            Run Openvide Rust tests (desktop/caelestia/openvide/codex)
  --nix             Evaluate the NixOS and Home Manager configurations with test data for registeel
  --stub-meloetta   Override private inputs (meloetta, bonsly-private) with stubs during --nix
  --stub-private    Override the private bonsly-private input with nixos/tests/private-stub during --nix
  --server-vm       Run the NixOS server baseline test in QEMU
  --meloetta-vm     Run the NixOS Meloetta service test in QEMU
  --all             Run --scripts, --rust, --nix, --server-vm, and --meloetta-vm
EOF
}

if [[ $# -eq 0 ]]; then
  run_scripts=true
  run_rust=true
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --scripts) run_scripts=true ;;
    --rust) run_rust=true ;;
    --nix) run_nix=true ;;
    --server-vm) run_server_vm=true ;;
    --meloetta-vm) run_meloetta_vm=true ;;
    --stub-meloetta)
      stub_meloetta=true
      stub_private=true
      ;;
    --stub-private) stub_private=true ;;
    --all)
      run_scripts=true
      run_rust=true
      run_nix=true
      run_server_vm=true
      run_meloetta_vm=true
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

if $run_scripts; then
  echo "==> Python tests (gh-dash, hyprland scripts, discover-projects)"
  python3 home-manager/configs/gh-dash/test-issue-prs.py
  python3 home-manager/configs/hyprland/scripts/test-gh-dash-set.py
  python3 -B home-manager/configs/skills/discover-projects/test_discover.py

  echo "==> Shell syntax checks"
  bash -n setup \
    scripts/check.sh \
    desktop/caelestia/openvide/scripts/openvide.sh \
    desktop/caelestia/openvide/scripts/agent-menu.sh \
    home-manager/configs/hyprland/scripts/gh-dash-set.sh \
    home-manager/scripts/install-registeel.sh

  echo "==> update -v"
  bash home-manager/scripts/test-update.sh

  echo "==> setup"
  bash home-manager/scripts/test-setup.sh

  echo "==> install-registeel"
  bash home-manager/scripts/test-install-registeel.sh

  echo "==> Openvide layout tests"
  bash desktop/caelestia/openvide/tests/layout.sh
fi

if $run_rust; then
  echo "==> Openvide Rust tests"
  cargo test --locked --manifest-path desktop/caelestia/openvide/codex/Cargo.toml
fi

if $run_nix; then
  private_args=()
  if $stub_private; then
    private_args=(--override-input bonsly-private "path:$PWD/nixos/tests/private-stub")
  fi

  echo "==> NixOS flake evaluation (muk, gardevoir)"
  nix eval --raw "${private_args[@]}" ./nixos#nixosConfigurations.muk.config.system.build.toplevel.drvPath
  printf '\n'
  nix eval --raw "${private_args[@]}" ./nixos#nixosConfigurations.gardevoir.config.system.build.toplevel.drvPath
  printf '\n'

  stub_args=("${private_args[@]}")
  if $stub_meloetta; then
    stub_args+=(--override-input meloetta "path:$PWD/nixos/tests/meloetta-stub")
  fi

  echo "==> NixOS flake evaluation (registeel with test SSH credentials)"
  nix eval --raw "${stub_args[@]}" ./nixos#checks.x86_64-linux.registeel.drvPath
  printf '\n'

  echo "==> Home Manager flake evaluation (monzey@muk, monzey@gardevoir)"
  nix eval --raw "${stub_args[@]}" "./home-manager#homeConfigurations.monzey@muk.activationPackage.drvPath"
  printf '\n'
  nix eval --raw "${stub_args[@]}" "./home-manager#homeConfigurations.monzey@gardevoir.activationPackage.drvPath"
  printf '\n'
fi

if $run_server_vm; then
  echo "==> NixOS server VM test"
  nix build --no-link -L ./nixos#checks.x86_64-linux.server
fi

if $run_meloetta_vm; then
  echo "==> NixOS Meloetta VM test"
  nix build --no-link -L ./nixos#checks.x86_64-linux.meloetta
fi
