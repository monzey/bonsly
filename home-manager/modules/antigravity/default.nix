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

  antigravityWrapper = pkgs.buildFHSEnv {
    name = "agy";

    targetPkgs = pkgs: with pkgs; [
      bash
      curl
      coreutils
      gnutar
      git
      stdenv.cc.cc.lib
      gnused
    ];

    runScript = ''
      bash -c '
        AGY_HOME="$HOME/.local/share/antigravity"
        BINARY_PATH="$AGY_HOME/bin/agy"

        if [ ! -x "$BINARY_PATH" ]; then
          echo "[+] Installation de antigravity CLI (agy)..."
          curl -fsSL https://antigravity.google/cli/install.sh | bash -s -- --dir "$AGY_HOME/bin"
        fi

        exec "$BINARY_PATH" "$@"
      ' bash "$@"
    '';
  };
in
{
  config = {
    home.packages = [ antigravityWrapper ];

    # The upstream installer previously put the real binary here, ahead of the
    # Nix profile in PATH. Keep this command managed by Home Manager instead.
    home.file.".local/bin/agy" = {
      source = "${antigravityWrapper}/bin/agy";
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
