{ config, lib, pkgs, ... }:

let
  cfg = config.programs.grok;

  # The installed Grok binary is statically linked; no buildFHSEnv/Bubblewrap wrapper is needed.
  grokLauncher = pkgs.writeShellScriptBin "grok" ''
    set -euo pipefail
    export GROK_HOME="$HOME/.grok"
    export GROK_BIN_DIR="$GROK_HOME/bin"
    BINARY_PATH="$GROK_BIN_DIR/grok"

    export PATH="$GROK_BIN_DIR:$PATH"

    WANTED_VERSION="${lib.optionalString (cfg.version != null) cfg.version}"
    INSTALLED_VERSION=$(cat "$GROK_HOME/.version" 2>/dev/null || echo "")
    INSTALL_PATH="${lib.makeBinPath (with pkgs; [ bash curl coreutils gawk gnugrep gnused gzip zstd ])}:$PATH"

    if [ -n "$WANTED_VERSION" ]; then
      if [ ! -x "$BINARY_PATH" ] || [ "$INSTALLED_VERSION" != "$WANTED_VERSION" ]; then
        echo "[+] (Re)installation de Grok Build CLI ($WANTED_VERSION)..."
        PATH="$INSTALL_PATH" ${pkgs.curl}/bin/curl -fsSL https://x.ai/cli/install.sh | PATH="$INSTALL_PATH" SHELL=/bin/sh ${pkgs.bash}/bin/bash -s "$WANTED_VERSION"
        echo "$WANTED_VERSION" > "$GROK_HOME/.version"
      fi
    elif [ ! -x "$BINARY_PATH" ]; then
      echo "[+] Installation de Grok Build CLI (grok)..."
      PATH="$INSTALL_PATH" ${pkgs.curl}/bin/curl -fsSL https://x.ai/cli/install.sh | PATH="$INSTALL_PATH" SHELL=/bin/sh ${pkgs.bash}/bin/bash
    fi

    exec "$BINARY_PATH" "$@"
  '';
in
{
  options.programs.grok = {
    version = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional version of Grok Build CLI to install (defaults to latest stable)";
    };
  };

  config = {
    home.packages = [ grokLauncher ];

    # The upstream installer may put symlinks here, ahead of the
    # Nix profile in PATH. Keep this command managed by Home Manager instead.
    home.file.".local/bin/grok" = {
      source = "${grokLauncher}/bin/grok";
      force = true;
    };
  };
}
