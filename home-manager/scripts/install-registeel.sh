#!/bin/sh
set -eu

installer='github:nix-community/nixos-anywhere/58bdb570377fd6e8b6c59132daa649617d19833e'
vps="${BONSLY_REGISTEEL_VPS:-54.36.190.198}"
disk='/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi0-0-0-0'

usage() {
  echo "Usage: install-registeel -i cle_ssh"
  echo "  Installe NixOS sur le Debian 13 de registeel, depuis gardevoir."
  echo "  kexec démarre l'installateur. Le disque n'est effacé qu'après le mot effacer."
  echo "  BONSLY_REGISTEEL_INSTALL_CONFIRM=effacer remplace la saisie."
  exit 1
}

resolve_flake() {
  flake_name="$1"

  if [ -n "${BONSLY_FLAKE:-}" ]; then
    candidate="${BONSLY_FLAKE%/}"

    if [ -f "$candidate/$flake_name/flake.nix" ]; then
      printf '%s\n' "$candidate/$flake_name"
      return 0
    fi

    if [ "${candidate##*/}" = "$flake_name" ] && [ -f "$candidate/flake.nix" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi

    repo_candidate="${candidate%/*}"
    [ -n "$repo_candidate" ] || repo_candidate="/"
    if [ -f "$repo_candidate/$flake_name/flake.nix" ]; then
      printf '%s\n' "$repo_candidate/$flake_name"
      return 0
    fi

    echo "BONSLY_FLAKE ne permet pas de trouver le flake $flake_name: $candidate" >&2
    return 1
  fi

  candidate="$PWD"
  while [ "$candidate" != "/" ]; do
    if [ -f "$candidate/$flake_name/flake.nix" ]; then
      printf '%s\n' "$candidate/$flake_name"
      return 0
    fi

    if [ "${candidate##*/}" = "$flake_name" ] && [ -f "$candidate/flake.nix" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi

    candidate="${candidate%/*}"
    [ -n "$candidate" ] || candidate="/"
  done

  echo "Flake $flake_name introuvable." >&2
  echo "Lance install-registeel depuis le dépôt bonsly ou définis BONSLY_FLAKE." >&2
  return 1
}

load_address() {
  if [ -z "${BONSLY_REGISTEEL_ADMIN_ADDRESS:-}" ] && [ -f "$HOME/.config/home-manager/.env" ]; then
    set -a
    # shellcheck disable=SC1091
    . "$HOME/.config/home-manager/.env"
    set +a
  fi

  if [ -z "${BONSLY_REGISTEEL_ADMIN_ADDRESS:-}" ]; then
    echo "BONSLY_REGISTEEL_ADMIN_ADDRESS manquante. Ajoute-la dans ~/.config/home-manager/.env (voir home-manager/.env.example)." >&2
    exit 1
  fi
  export BONSLY_REGISTEEL_ADMIN_ADDRESS
}

preflight() {
  echo "Vérification de Debian sur $vps..."
  ssh -4 -i "$key" -o BatchMode=yes -o ConnectTimeout=20 "debian@$vps" \
    sh -s -- "$BONSLY_REGISTEEL_ADMIN_ADDRESS" <<'EOF'
set -eu
expected=$1
sudo -n id -u >/dev/null
seen=${SSH_CONNECTION%% *}
if [ "$seen" != "$expected" ]; then
  echo "Adresse source $seen différente de $expected." >&2
  exit 1
fi
[ "$(uname -m)" = x86_64 ]
[ ! -e /sys/firmware/efi ]
command -v tar >/dev/null
command -v cpio >/dev/null
command -v setsid >/dev/null
command -v curl >/dev/null || command -v wget >/dev/null
lsblk -o NAME,PATH,SIZE,MODEL,SERIAL,TYPE,MOUNTPOINTS
EOF
}

build_artifacts() {
  flake_path=$(resolve_flake nixos)
  repo=${flake_path%/nixos}
  if git -C "$repo" rev-parse HEAD >/dev/null 2>&1; then
    echo "Révision $(git -C "$repo" rev-parse HEAD)"
    if [ -n "$(git -C "$repo" status --porcelain)" ]; then
      echo "L'arbre Git est modifié. Le SHA seul ne décrit pas ces artefacts." >&2
    fi
  fi
  echo "nixos-anywhere $installer"
  build_dir=$(mktemp -d)
  trap 'rm -rf "$build_dir"' EXIT
  echo "Construction de registeel..."
  nix build --impure --no-update-lock-file --out-link "$build_dir/system" \
    "$flake_path#nixosConfigurations.registeel.config.system.build.toplevel"
  nix build --impure --no-update-lock-file --out-link "$build_dir/disko" \
    "$flake_path#nixosConfigurations.registeel.config.system.build.diskoScript"
}

kexec_installer() {
  echo "Démarrage de l'installateur (kexec)..."
  nix run "$installer" -- --phases kexec --build-on local \
    --store-paths "$build_dir/disko" "$build_dir/system" \
    --target-host "debian@$vps" --ssh-port 22 --post-kexec-ssh-port 22 \
    -i "$key"
}

confirm_wipe() {
  cat <<EOF
L'installateur tourne. Avant d'effacer, ouvre sa console et vérifie le disque :
  disque=$disk
  lsblk -o NAME,PATH,SIZE,MODEL,SERIAL,TYPE,MOUNTPOINTS
  test -b "\$disque" && readlink -f "\$disque" && lsblk -d -o NAME,PATH,SIZE,MODEL,SERIAL,TYPE "\$disque"
Si le lien manque ou si le disque n'est pas celui de 200 Go, n'efface pas.
La commande suivante lance disko,install,reboot sur root@$vps et efface ce disque.
EOF
  if [ "${BONSLY_REGISTEEL_INSTALL_CONFIRM:-}" = effacer ]; then
    return 0
  fi
  if [ ! -t 0 ]; then
    echo "Effacement annulé. Relance dans un terminal et tape effacer, ou exporte BONSLY_REGISTEEL_INSTALL_CONFIRM=effacer." >&2
    return 1
  fi
  printf 'Tape effacer pour continuer : '
  IFS= read -r answer || return 1
  [ "$answer" = effacer ]
}

wipe_and_install() {
  echo "Effacement et installation..."
  nix run "$installer" -- --phases disko,install,reboot --build-on local \
    --store-paths "$build_dir/disko" "$build_dir/system" \
    --target-host "root@$vps" --ssh-port 22 -i "$key"
}

key=
while getopts "i:" opt; do
  case $opt in
    i) key=$OPTARG ;;
    *) usage ;;
  esac
done
shift $((OPTIND - 1))
[ $# -eq 0 ] || usage
[ -n "$key" ] || usage
[ -f "$key" ] || {
  echo "Clé SSH introuvable: $key" >&2
  exit 1
}

if [ "$(hostname)" != gardevoir ]; then
  echo "install-registeel se lance depuis gardevoir." >&2
  exit 1
fi

load_address
preflight
build_artifacts
kexec_installer
if ! confirm_wipe; then
  echo "Effacement annulé. L'installateur kexec reste démarré." >&2
  exit 1
fi
wipe_and_install
