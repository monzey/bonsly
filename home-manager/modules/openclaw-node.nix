{ config, inputs, lib, pkgs, ... }:

let
  inherit (import ../configs/openclaw/endpoint.nix) host port;
  desktop = config.bonsly.host;
  openclaw = lib.getExe' inputs.nix-openclaw.packages.${pkgs.stdenv.hostPlatform.system}.openclaw-gateway "openclaw";
  commands = lib.concatStringsSep "," (
    [ "system.run.prepare" "system.run" "system.which" ]
    ++ lib.optionals (desktop == "gardevoir") [ "ollama.models" "ollama.chat" ]
  );
  approvals = pkgs.writeText "openclaw-node-approvals.json" (builtins.toJSON {
    version = 1;
    defaults = {
      security = "allowlist";
      ask = "always";
      askFallback = "deny";
      autoAllowSkills = false;
    };
  });
  node = pkgs.writeShellScriptBin "openclaw-bonsly-node" ''
    set -eu
    umask 077
    export OPENCLAW_STATE_DIR="$HOME/.local/state/openclaw-node"
    export OPENCLAW_CONFIG_PATH="$OPENCLAW_STATE_DIR/openclaw.json"
    export CLAWHUB_DISABLE_TELEMETRY=1
    unset OPENCLAW_GATEWAY_TOKEN OPENCLAW_GATEWAY_PASSWORD
    mkdir -p "$OPENCLAW_STATE_DIR"
    ${openclaw} approvals set --file ${approvals} >/dev/null
    exec ${openclaw} node run --host ${host} --port ${toString port} --tls \
      --display-name ${desktop} --commands ${commands} "$@"
  '';
in
{
  home.packages = [ node ];

  systemd.user.services.openclaw-node = {
    Unit = {
      Description = "OpenClaw node for the ${desktop} desktop session";
      PartOf = [ "graphical-session.target" ];
      ConditionPathExists = "%h/.local/state/openclaw-node/paired";
    };
    Install.WantedBy = [ "graphical-session.target" ];
    Service = {
      ExecStart = lib.getExe node;
      Restart = "on-failure";
      RestartSec = 10;
      UMask = "0077";
      NoNewPrivileges = true;
    };
  };
}
