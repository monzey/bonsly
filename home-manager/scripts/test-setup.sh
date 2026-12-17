#!/bin/sh
set -eu

root="$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)"
script="$root/setup"
sh -n "$script"

fail() {
  printf 'FAIL %s\n' "$1" >&2
  exit 1
}

prepare() {
  home=$(mktemp -d)
  log=$home/log
  bin=$home/bin
  marker=$home/NIXOS
  mkdir -p "$bin"
  : > "$marker"
  cat > "$bin/id" <<EOF
#!/bin/sh
printf '%s\n' "\${FAKE_USER:-monzey}"
EOF
  cat > "$bin/sudo" <<EOF
#!/bin/sh
printf '%s\n' "sudo \$*" >> '$log'
EOF
  cat > "$bin/nix" <<EOF
#!/bin/sh
printf '%s\n' "nix \$*" >> '$log'
out='$home/hm-out'
mkdir -p "\$out"
cat > "\$out/activate" <<'ACT'
#!/bin/sh
printf '%s\n' activate >> '$log'
ACT
  chmod +x "\$out/activate"
  printf '%s\n' "\$out"
EOF
  chmod +x "$bin/id" "$bin/sudo" "$bin/nix"
}

run_setup() {
  set +e
  PATH="$bin:$PATH" HOME="$home" BONSLY_NIXOS_MARKER="$marker" \
    FAKE_USER="${1:-monzey}" BONSLY_HOST="${2:-muk}" \
    sh "$script" >"$home/out" 2>"$home/err"
  rc=$?
  set -e
}

prepare
run_setup root muk
[ "$rc" -ne 0 ] || fail "other user should refuse"
[ ! -s "$log" ] || fail "other user should not activate"
rm -rf "$home"

prepare
rm -f "$marker"
run_setup monzey muk
[ "$rc" -ne 0 ] || fail "non-nixos should refuse"
[ ! -s "$log" ] || fail "non-nixos should not activate"
rm -rf "$home"

prepare
run_setup monzey registeel
[ "$rc" -ne 0 ] || fail "registeel should refuse"
[ ! -s "$log" ] || fail "registeel should not activate"
rm -rf "$home"

prepare
run_setup monzey muk
[ "$rc" -eq 0 ] || fail "muk should activate"
[ "$(readlink "$home/.config/home-manager")" = "$root/home-manager" ] || fail "home-manager link"
grep -q "sudo nixos-rebuild switch --flake $root/nixos#muk --option experimental-features nix-command flakes" "$log" || fail "nixos switch"
grep -q "nix build --no-link --print-out-paths $root/home-manager#homeConfigurations.monzey@muk.activationPackage" "$log" || fail "home-manager build"
grep -q '^activate$' "$log" || fail "activate"
rm -rf "$home"
