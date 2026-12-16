#!/usr/bin/env bash
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
script="$root/home-manager/scripts/install-registeel.sh"
sh -n "$script"

fail() {
  printf 'FAIL %s\n' "$1" >&2
  exit 1
}

prepare() {
  home=$(mktemp -d)
  log=$home/log
  bin=$home/bin
  key=$home/id_install
  mkdir -p "$bin" "$home/.config/home-manager" "$home/repo/nixos"
  : > "$home/repo/nixos/flake.nix"
  : > "$key"
  cat > "$bin/hostname" <<EOF
#!/bin/sh
printf '%s\n' '$1'
EOF
  cat > "$bin/nix" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> '$log'
prev=
for arg in "\$@"; do
  if [ "\$prev" = --out-link ]; then
    mkdir -p "\$arg"
  fi
  prev=\$arg
done
EOF
  cat > "$bin/ssh" <<EOF
#!/bin/sh
printf '%s\n' "ssh \$*" >> '$log'
exit 0
EOF
  chmod +x "$bin/hostname" "$bin/nix" "$bin/ssh"
}

run_install() {
  set +e
  PATH="$bin:$PATH" HOME="$home" BONSLY_FLAKE="$home/repo" \
    env -u BONSLY_REGISTEEL_ADMIN_ADDRESS ${2:-} \
    sh "$script" -i "$key" >"$home/out" 2>"$home/err"
  rc=$?
  set -e
}

prepare muk
printf 'BONSLY_REGISTEEL_ADMIN_ADDRESS=203.0.113.10\n' > "$home/.config/home-manager/.env"
run_install
[ "$rc" -ne 0 ] || fail "muk should refuse"
[ ! -s "$log" ] || fail "muk should not install"
rm -rf "$home"

prepare gardevoir
run_install
[ "$rc" -ne 0 ] || fail "missing address should refuse"
[ ! -s "$log" ] || fail "missing address should not install"
grep -q "BONSLY_REGISTEEL_ADMIN_ADDRESS manquante" "$home/err" || fail "missing address message"
rm -rf "$home"

prepare gardevoir
printf 'BONSLY_REGISTEEL_ADMIN_ADDRESS=203.0.113.10\n' > "$home/.config/home-manager/.env"
run_install
[ "$rc" -ne 0 ] || fail "missing confirm should refuse"
grep -q "ssh -4 -i $key .*debian@54.36.190.198" "$log" || fail "debian preflight"
grep -q "toplevel" "$log" || fail "system build"
grep -q "diskoScript" "$log" || fail "disko build"
grep -q "run github:nix-community/nixos-anywhere/58bdb570377fd6e8b6c59132daa649617d19833e -- --phases kexec" "$log" || fail "kexec"
grep -q "disko,install,reboot" "$log" && fail "wipe should wait for confirmation"
grep -q "Effacement annulé" "$home/err" || fail "cancel message"
rm -rf "$home"

prepare gardevoir
printf 'BONSLY_REGISTEEL_ADMIN_ADDRESS=203.0.113.10\n' > "$home/.config/home-manager/.env"
run_install gardevoir "BONSLY_REGISTEEL_INSTALL_CONFIRM=effacer"
[ "$rc" -eq 0 ] || fail "confirmed install should succeed"
grep -q -- "--impure" "$log" || fail "impure"
grep -q "debian@54.36.190.198" "$log" || fail "kexec target"
grep -q -- "--phases disko,install,reboot" "$log" || fail "install phases"
grep -q "root@54.36.190.198" "$log" || fail "install target"
awk 'NR==1 && $1!="ssh" { exit 1 } NR==2 && $1!="build" { exit 1 } NR==3 && $1!="build" { exit 1 } NR==4 && $1!="run" { exit 1 } NR==5 && $1!="run" { exit 1 }' "$log" \
  || fail "command order"
rm -rf "$home"

printf 'ok\n'
