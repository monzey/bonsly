{ config, lib, pkgs, ... }:

let
  # settings.json stays writable. Declared objects merge in; declared lists replace
  # the same key. `$dynamic * $static` would concatenate allow rules on every switch.
  settingsMerge = ''
    def merge(d; s):
      if (d | type) == "object" and (s | type) == "object" then
        reduce (s | keys_unsorted[]) as $k
          (d; .[$k] = merge(d[$k]; s[$k]))
      else
        s
      end;
    merge($dynamic; $static)
  '';

  # Patch the downloaded binary directly against nixpkgs glibc instead of using
  # buildFHSEnv or relying on /lib64/ld-linux-x86-64.so.2 (nix-ld): agy's command
  # sandbox re-execs /proc/self/exe inside a minimal mount namespace where neither
  # buildFHSEnv's /lib64 nor nix-ld's /run/current-system path is available.
  antigravityLauncher = pkgs.writeShellScriptBin "agy" ''
    set -euo pipefail
    AGY_HOME="$HOME/.local/share/antigravity"
    BINARY_PATH="$AGY_HOME/bin/agy"
    INTERP="$(${pkgs.coreutils}/bin/cat ${pkgs.stdenv.cc}/nix-support/dynamic-linker)"
    RPATH="${lib.makeLibraryPath [ pkgs.glibc pkgs.stdenv.cc.cc.lib ]}"

    if [ ! -x "$BINARY_PATH" ]; then
      echo "[+] Installation de antigravity CLI (agy)..."
      PATH="${lib.makeBinPath [ pkgs.bash pkgs.curl pkgs.coreutils pkgs.gnutar pkgs.gnused ]}:$PATH" \
        ${pkgs.curl}/bin/curl -fsSL https://antigravity.google/cli/install.sh | ${pkgs.bash}/bin/bash -s -- --dir "$AGY_HOME/bin"
    fi

    if [ "$(${pkgs.patchelf}/bin/patchelf --print-interpreter "$BINARY_PATH" 2>/dev/null || true)" != "$INTERP" ]; then
      tmp="$(${pkgs.coreutils}/bin/mktemp "$AGY_HOME/bin/.agy.patchelf.XXXXXX")"
      trap '${pkgs.coreutils}/bin/rm -f "$tmp"' EXIT
      ${pkgs.coreutils}/bin/cp -p "$BINARY_PATH" "$tmp"
      ${pkgs.patchelf}/bin/patchelf --set-interpreter "$INTERP" --set-rpath "$RPATH" "$tmp"
      ${pkgs.coreutils}/bin/mv -f "$tmp" "$BINARY_PATH"
      trap - EXIT
    fi

    export EDITOR=neovide
    exec "$BINARY_PATH" "$@"
  '';
in
{
  config = {
    home.packages = [ antigravityLauncher ];

    # The upstream installer previously put the real binary here, ahead of the
    # Nix profile in PATH. Keep this command managed by Home Manager instead.
    home.file.".local/bin/agy" = {
      source = "${antigravityLauncher}/bin/agy";
      force = true;
    };

    home.file.".gemini/antigravity-cli/keybindings.json" = {
      source = ../../configs/antigravity/keybindings.json;
      force = true;
    };

    home.activation.antigravityMutableSettings = lib.hm.dag.entryBetween [ "reloadSystemd" ] [ "linkGeneration" ] (
      lib.hm.generators.mkImpureConfigMerger {
        inherit pkgs;
        format = "json";
        empty = "{}";
        jqOperation = settingsMerge;
        path = "${config.home.homeDirectory}/.gemini/antigravity-cli/settings.json";
        staticSettings = pkgs.writeText "antigravity-cli-settings.json" (
          builtins.readFile ../../configs/antigravity/settings.json
        );
        mode = "600";
      }
    );
  };
}
