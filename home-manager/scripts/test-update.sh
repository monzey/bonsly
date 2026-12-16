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
  printf 'addr=%s\n' "\${BONSLY_REGISTEEL_ADMIN_ADDRESS-}" >> '$log'
  mkdir -p result/bin
  printf 'x\n' > result/nixos-version
fi
EOF
  cat > "$bin/ssh" <<EOF
#!/bin/sh
printf '%s\n' "ssh \$*" >> '$log'
exit $2
EOF
  chmod +x "$bin/hostname" "$bin/nixos-rebuild" "$bin/ssh"
}

run_update() {
  set +e
  PATH="$bin:$PATH" HOME="$home" BONSLY_FLAKE="$home/repo" \
    env -u BONSLY_REGISTEEL_ADMIN_ADDRESS \
    sh "$script" -v >"$home/out" 2>"$home/err"
  rc=$?
  set -e
}

prepare muk 0
run_update
[ "$rc" -ne 0 ] || fail "muk should refuse"
[ ! -s "$log" ] || fail "muk should not deploy"
rm -rf "$home"

prepare gardevoir 0
run_update
[ "$rc" -ne 0 ] || fail "missing address should refuse"
[ ! -s "$log" ] || fail "missing address should not deploy"
grep -q "BONSLY_REGISTEEL_ADMIN_ADDRESS manquante" "$home/err" || fail "missing address message"
rm -rf "$home"

prepare gardevoir 0
printf 'BONSLY_REGISTEEL_ADMIN_ADDRESS=203.0.113.10\n' > "$home/.config/home-manager/.env"
run_update
[ "$rc" -eq 0 ] || fail "deploy should succeed"
grep -q "addr=203.0.113.10" "$log" || fail "address not exported"
grep -q -- "--flake $home/repo/nixos#registeel" "$log" || fail "flake"
grep -q -- "--impure" "$log" || fail "impure"
grep -q -- "--no-update-lock-file" "$log" || fail "lock file"
grep -q "^build " "$log" || fail "build"
grep -q "^test --store-path .*--no-reexec" "$log" || fail "test"
grep -q "^boot --store-path .*--no-reexec" "$log" || fail "boot"
grep -q "ssh -4 .*admin@54.36.190.198" "$log" || fail "fresh ssh"
test_path=$(sed -n 's/^test --store-path \([^ ]*\).*/\1/p' "$log")
boot_path=$(sed -n 's/^boot --store-path \([^ ]*\).*/\1/p' "$log")
[ -n "$test_path" ] && [ "$test_path" = "$boot_path" ] || fail "test and boot paths differ"
awk 'NR==1 && $1!="build" { exit 1 } NR==2 && $1!="addr=203.0.113.10" { exit 1 } NR==3 && $1!="test" { exit 1 } NR==4 && $1!="ssh" { exit 1 } NR==5 && $1!="boot" { exit 1 }' "$log" \
  || fail "command order"
rm -rf "$home"

prepare gardevoir 1
printf 'BONSLY_REGISTEEL_ADMIN_ADDRESS=203.0.113.10\n' > "$home/.config/home-manager/.env"
run_update
[ "$rc" -ne 0 ] || fail "failed ssh should stop"
grep -q "^test --store-path .*--no-reexec" "$log" || fail "test should run before ssh"
grep -q "^boot " "$log" && fail "boot should not run after a failed ssh"
grep -q "génération de démarrage est inchangée" "$home/err" || fail "rollback hint"
rm -rf "$home"

printf 'ok\n'
