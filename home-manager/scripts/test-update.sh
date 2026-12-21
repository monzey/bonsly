#!/usr/bin/env bash
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
script="$root/home-manager/scripts/update.sh"
sh -n "$script"

fail() {
  printf 'FAIL %s\n' "$1" >&2
  exit 1
}

prepare() {
  home=$(mktemp -d)
  log=$home/log
  bin=$home/bin
  mkdir -p "$bin" "$home/.config/home-manager" "$home/repo/nixos"
  : > "$home/repo/nixos/flake.nix"
  cat > "$bin/hostname" <<EOF
#!/bin/sh
printf '%s\n' '$1'
EOF
  cat > "$bin/nixos-rebuild" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> '$log'
if [ "\$1" = build ]; then
  mkdir -p result/bin
  printf 'x\n' > result/nixos-version
fi
EOF
  cat > "$bin/ssh" <<EOF
#!/bin/sh
printf '%s\n' "ssh \$*" >> '$log'
exit $2
EOF
  cat > "$bin/nh" <<EOF
#!/bin/sh
printf '%s\n' "nh \$*" >> '$log'
EOF
  chmod +x "$bin/"*
  # Simulate the NixOS marker on CI runners too.
  sed "s|/etc/NIXOS|$home/NIXOS|" "$script" > "$home/update.sh"
  touch "$home/NIXOS"
}

run_update() {
  rc=0
  PATH="$bin:$PATH" HOME="$home" BONSLY_FLAKE="$home/repo" \
    sh "$home/update.sh" "$@" >"$home/out" 2>"$home/err" || rc=$?
}

unset BONSLY_HOST BONSLY_REGISTEEL_TARGET hm_user
prepare unknown 0
BONSLY_HOST=muk run_update -v
[ "$rc" -ne 0 ] && [ ! -s "$log" ] || fail "unknown deployment host"
run_update -hs
[ "$rc" -ne 0 ] && [ ! -s "$log" ] || fail "unknown local host"
rm -rf "$home"

prepare gardevoir 0
mkdir "$home/repo/home-manager"
touch "$home/repo/home-manager/flake.nix"
BONSLY_HOST=muk run_update -hs
[ "$rc" -eq 0 ] || fail "local switch"
diff -u - "$log" <<EOF || fail "nh switches"
nh home switch $home/repo/home-manager -c monzey@muk
nh os switch $home/repo/nixos -H muk
EOF
rm -rf "$home"

check_deploy() {
  local target=$1 candidate
  [ "$rc" -eq 0 ] || fail "deployment failed"
  candidate=$(awk 'NR==2 {print $3}' "$log")
  [ -n "$candidate" ] || fail "missing candidate"
  diff -u - "$log" <<EOF || fail "deployment sequence"
build --no-update-lock-file --flake $home/repo/nixos#registeel
test --store-path $candidate --target-host $target --sudo --no-reexec
ssh -o ControlMaster=no -o ControlPath=none -o BatchMode=yes $target id -un && sudo -n id -u && readlink -f /run/current-system
boot --store-path $candidate --target-host $target --sudo --no-reexec
EOF
}

for host in muk gardevoir; do
  prepare "$host" 0
  run_update -v
  check_deploy admin@registeel
  rm -rf "$home"
done

prepare muk 0
BONSLY_REGISTEEL_TARGET=admin@100.64.0.10 run_update -v
check_deploy admin@100.64.0.10
rm -rf "$home"

prepare gardevoir 1
run_update -v
[ "$rc" -ne 0 ] || fail "failed ssh should stop"
grep -q "^test --store-path .*--no-reexec" "$log" || fail "test should run before ssh"
grep -q "^boot " "$log" && fail "boot should not run after a failed ssh"
grep -q "génération de démarrage est inchangée" "$home/err" || fail "rollback hint"
rm -rf "$home"

printf 'ok\n'
