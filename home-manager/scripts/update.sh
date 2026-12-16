#!/bin/sh
set -e

hm_user="${hm_user:-monzey}"

usage() {
  echo "Usage: update [-h] [-r] [-s] [-v]"
  echo "  -h  Update Home Manager"
  echo "  -r  Reload Hyprland"
  echo "  -s  Update NixOS system"
  echo "  -v  Deploy registeel from gardevoir (build, test, fresh SSH, boot)"
  echo "  Options can be combined (e.g. update -hrs)"
  echo "  BONSLY_HOST=muk|gardevoir overrides hostname detection"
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

  if [ "$flake_name" = "home-manager" ] && [ -f "$HOME/.config/home-manager/flake.nix" ]; then
    printf '%s\n' "$HOME/.config/home-manager"
    return 0
  fi

  echo "Flake $flake_name introuvable." >&2
  echo "Lance update depuis le dépôt bonsly ou définis BONSLY_FLAKE." >&2
  return 1
}

deploy_registeel() {
  if [ "$(hostname)" != gardevoir ]; then
    echo "update -v se lance depuis gardevoir." >&2
    exit 1
  fi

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

  flake_path=$(resolve_flake nixos)
  target=admin@54.36.190.198
  build_dir=$(mktemp -d)
  trap 'rm -rf "$build_dir"' EXIT
  here=$PWD
  cd "$build_dir"
  echo "Construction de registeel..."
  nixos-rebuild build --impure --no-update-lock-file --flake "$flake_path#registeel"
  candidate=$(readlink -f result)
  cd "$here"

  # --store-path désactive le mode flake. Sans --no-reexec, nixos-rebuild
  # reconstruit son binaire via <nixpkgs/nixos>, qui exige nixos-config.
  echo "Activation d'essai..."
  nixos-rebuild test --store-path "$candidate" --target-host "$target" --sudo --no-reexec

  echo "Vérification d'une nouvelle connexion SSH..."
  if ! ssh -4 -o ControlMaster=no -o ControlPath=none -o BatchMode=yes \
    "$target" 'id -un && sudo -n id -u && readlink -f /run/current-system'
  then
    echo "La nouvelle connexion a échoué. La génération de démarrage est inchangée." >&2
    echo "Redémarre par la console OVH pour revenir à la génération précédente, ou annule depuis une session SSH encore ouverte." >&2
    exit 1
  fi

  echo "Enregistrement pour le prochain démarrage..."
  nixos-rebuild boot --store-path "$candidate" --target-host "$target" --sudo --no-reexec
}

if [ $# -eq 0 ]; then
  usage
fi

update_home=false
reload_hyprland=false
update_system=false
deploy_vps=false

while getopts "hrsv" opt; do
  case $opt in
    h)
      update_home=true
      ;;
    r)
      reload_hyprland=true
      ;;
    s)
      update_system=true
      ;;
    v)
      deploy_vps=true
      ;;
    *)
      usage
      ;;
  esac
done

if ! $update_home && ! $reload_hyprland && ! $update_system && ! $deploy_vps; then
  usage
fi

host="${BONSLY_HOST:-$(hostname)}"
if $update_home || $update_system; then
  case "$host" in
    muk|gardevoir) ;;
    *)
      echo "Machine inconnue: $host. Utilise BONSLY_HOST=muk ou gardevoir." >&2
      exit 1
      ;;
  esac
fi

if $update_home; then
  flake_path=$(resolve_flake home-manager)
  echo "Mise à jour de Home Manager..."
  home-manager switch --flake "$flake_path#$hm_user@$host"
fi

if $reload_hyprland; then
  echo "Reloading Hyprland..."
  hyprctl reload
fi

if $update_system; then
  if [ -f "/etc/NIXOS" ]; then
    flake_path=$(resolve_flake nixos)
    echo "Mise à jour de NixOS..."
    sudo nixos-rebuild switch --flake "$flake_path#$host"
  else
    echo "NixOS system not detected."
  fi
fi

if $deploy_vps; then
  deploy_registeel
fi
