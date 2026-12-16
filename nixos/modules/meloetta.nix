{ config, lib, pkgs, ... }:

let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.services.meloetta;
  home = "/var/lib/meloetta";
  absolutePath = types.strMatching "/.*";
  credentialPath = types.addCheck (types.pathWith { absolute = true; inStore = false; }) (
    path: !builtins.hasContext path
  );
  workflowModule = {
    options = {
      workflowFile = mkOption {
        type = absolutePath;
        description = "Absolute path to the workflow file passed to Meloetta.";
      };
      workspaceRoot = mkOption {
        type = absolutePath;
        description = "workspace.root declared by the workflow. Persisted under /var/lib/meloetta/workflows/<name>.";
      };
    };
  };
  stateDirectory = name: "meloetta/workflows/${name}";
  publish = cfg.publishTokenFile != null;
  args =
    lib.concatMap (workflow: [ "--workflow" workflow.workflowFile ]) (lib.attrValues cfg.workflows)
    ++ lib.optionals (cfg.port != null) [ "--port" (toString cfg.port) ]
    ++ lib.optionals (cfg.maxConcurrentAgents != null) [
      "--max-concurrent-agents"
      (toString cfg.maxConcurrentAgents)
    ];
  launch = pkgs.writeShellScript "meloetta" ''
    set -eu

    read_credential() {
      local token
      if ! token="$(<"$CREDENTIALS_DIRECTORY/$1")" || [[ -z "$token" ]]; then
        echo "Missing or empty Meloetta credential: $1" >&2
        return 1
      fi
      printf '%s' "$token"
    }

    MELOETTA_GITHUB_TOKEN="$(read_credential github-tracker)"
    export MELOETTA_GITHUB_TOKEN
    ${if publish then ''
      MELOETTA_GITHUB_PUBLISH_TOKEN="$(read_credential github-publish)"
      export MELOETTA_GITHUB_PUBLISH_TOKEN
    '' else ''
      unset MELOETTA_GITHUB_PUBLISH_TOKEN
    ''}
    unset CREDENTIALS_DIRECTORY

    exec ${lib.getExe' cfg.package "meloetta"} ${lib.escapeShellArgs args}
  '';
in
{
  options.services.meloetta = {
    enable = mkEnableOption "Meloetta and its configured workflows";
    package = mkOption {
      type = types.package;
      description = "Package providing bin/meloetta, supplied by the host.";
    };
    runtimePackages = mkOption {
      type = types.listOf types.package;
      default = [ ];
      description = "Agent runtimes and additional workflow tools added to the service PATH.";
    };
    workingDirectory = mkOption {
      type = absolutePath;
      description = "Launch directory used to resolve relative workspace.source paths.";
    };
    trackerTokenFile = mkOption {
      type = credentialPath;
      description = "Host file outside the Nix store containing the GitHub tracker token.";
    };
    publishTokenFile = mkOption {
      type = types.nullOr credentialPath;
      default = null;
      description = "Host file outside the Nix store containing the GitHub publication token.";
    };
    port = mkOption {
      type = types.nullOr (types.ints.between 1 65535);
      default = null;
      description = "Port passed to Meloetta's loopback dashboard. Null omits the CLI override.";
    };
    maxConcurrentAgents = mkOption {
      type = types.nullOr types.ints.positive;
      default = null;
      description = "Global agent limit shared by all workflows. Null omits the CLI override.";
    };
    workflows = mkOption {
      type = types.attrsOf (types.submodule workflowModule);
      default = { };
      description = "Workflows run by the single meloetta.service process, keyed by state directory name.";
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.workflows != { };
        message = "services.meloetta.workflows must contain at least one workflow when enabled.";
      }
      {
        assertion = lib.all (name: builtins.match "[a-z0-9][a-z0-9_-]*" name != null) (
          builtins.attrNames cfg.workflows
        );
        message = "Meloetta workflow names must begin with a lowercase ASCII letter or digit and use only those characters, underscores and hyphens.";
      }
      {
        assertion = lib.allUnique (map (workflow: workflow.workspaceRoot) (lib.attrValues cfg.workflows));
        message = "Each Meloetta workflow needs a distinct workspaceRoot.";
      }
    ];

    users.groups.meloetta = { };
    users.users.meloetta = {
      isSystemUser = true;
      group = "meloetta";
      inherit home;
      createHome = true;
      homeMode = "0700";
    };

    systemd.services.meloetta = {
      description = "Meloetta";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      path = [ cfg.package pkgs.bash pkgs.git ] ++ cfg.runtimePackages;
      environment.HOME = home;
      serviceConfig = {
        Type = "exec";
        User = "meloetta";
        Group = "meloetta";
        WorkingDirectory = cfg.workingDirectory;
        StateDirectory = map stateDirectory (builtins.attrNames cfg.workflows);
        StateDirectoryMode = "0700";
        # Workspace roots usually live in /tmp: keep them private and persistent.
        PrivateTmp = true;
        BindPaths = lib.mapAttrsToList (
          name: workflow: "/var/lib/${stateDirectory name}:${workflow.workspaceRoot}"
        ) cfg.workflows;
        UMask = "0077";
        LimitCORE = 0;
        LoadCredential = [ "github-tracker:${cfg.trackerTokenFile}" ]
          ++ lib.optional publish "github-publish:${cfg.publishTokenFile}";
        ExecStart = launch;
        Restart = "on-failure";
        RestartSec = "5s";
      };
    };
  };
}
