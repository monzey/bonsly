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

usage() {
  cat <<'EOF'
Usage: ./scripts/check.sh [--scripts] [--rust] [--nix] [--stub-meloetta] [--server-vm] [--meloetta-vm] [--all]

Options:
  --scripts         Run Python unit tests, shell syntax checks, and Openvide layout tests
  --rust            Run Openvide Rust tests (desktop/caelestia/openvide/codex)
  --nix             Evaluate the NixOS and Home Manager configurations with test data for registeel
  --stub-meloetta   Override the private meloetta Home Manager input with a pure local stub during --nix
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
    --stub-meloetta) stub_meloetta=true ;;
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
  echo "==> Python tests (gh-dash & hyprland scripts)"
  python3 home-manager/configs/gh-dash/test-issue-prs.py
  python3 home-manager/configs/hyprland/scripts/test-gh-dash-set.py

  echo "==> Shell syntax checks"
  bash -n setup \
    scripts/check.sh \
    desktop/caelestia/openvide/scripts/openvide.sh \
    desktop/caelestia/openvide/scripts/agent-menu.sh \
    home-manager/configs/hyprland/scripts/gh-dash-set.sh

  echo "==> Openvide layout tests"
  bash desktop/caelestia/openvide/tests/layout.sh
fi

if $run_rust; then
  echo "==> Openvide Rust tests"
  cargo test --locked --manifest-path desktop/caelestia/openvide/codex/Cargo.toml
fi

if $run_nix; then
  echo "==> NixOS flake evaluation (muk, gardevoir)"
  nix eval --raw ./nixos#nixosConfigurations.muk.config.system.build.toplevel.drvPath
  printf '\n'
  nix eval --raw ./nixos#nixosConfigurations.gardevoir.config.system.build.toplevel.drvPath
  printf '\n'

  echo "==> NixOS flake evaluation (registeel with test SSH credentials)"
  nix eval --raw ./nixos#checks.x86_64-linux.registeel.drvPath
  printf '\n'

  hm_args=()
  stub_dir=""
  if $stub_meloetta; then
    stub_dir="$(mktemp -d)"
    trap 'rm -rf -- "$stub_dir"' EXIT
    cat > "$stub_dir/flake.nix" <<'NIX'
{
  outputs = _: {
    packages.x86_64-linux.default = builtins.derivation {
      name = "meloetta-ci-stub";
      system = "x86_64-linux";
      builder = "/bin/sh";
      args = [ "-c" "mkdir -p $out" ];
    };
  };
}
NIX
    hm_args=(--override-input meloetta "path:$stub_dir")
  fi

  echo "==> Home Manager flake evaluation (monzey@muk, monzey@gardevoir)"
  nix eval --raw "${hm_args[@]}" "./home-manager#homeConfigurations.monzey@muk.activationPackage.drvPath"
  printf '\n'
  nix eval --raw "${hm_args[@]}" "./home-manager#homeConfigurations.monzey@gardevoir.activationPackage.drvPath"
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
