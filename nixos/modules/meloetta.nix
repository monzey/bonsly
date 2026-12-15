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
      workingDirectory = mkOption {
        type = absolutePath;
        description = "Launch directory used to resolve a relative workspace.source.";
      };
      workflowFile = mkOption {
        type = absolutePath;
        description = "Absolute path to the workflow file passed to Meloetta.";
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
    };
  };
in
{
  options.services.meloetta = {
    enable = mkEnableOption "the configured Meloetta workflows";
    package = mkOption {
      type = types.package;
      description = "Package providing bin/meloetta, supplied by the host.";
    };
    runtimePackages = mkOption {
      type = types.listOf types.package;
      default = [ ];
      description = "Agent runtimes and additional workflow tools added to the service PATH.";
    };
    workflows = mkOption {
      type = types.attrsOf (types.submodule workflowModule);
      default = { };
      description = "Workflows to start, keyed by their systemd unit suffix.";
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
    ];

    users.groups.meloetta = { };
    users.users.meloetta = {
      isSystemUser = true;
      group = "meloetta";
      inherit home;
      createHome = true;
      homeMode = "0700";
    };

    systemd.services = lib.mapAttrs' (
      name: workflow:
      let
        unit = "meloetta-${name}";
        stateDirectory = "meloetta/workflows/${name}";
        publish = workflow.publishTokenFile != null;
        args = [ "--workflow" workflow.workflowFile ]
          ++ lib.optionals (workflow.port != null) [ "--port" (toString workflow.port) ];
        launch = pkgs.writeShellScript unit ''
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
      lib.nameValuePair unit {
        description = "Meloetta workflow ${name}";
        wantedBy = [ "multi-user.target" ];
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
        path = [ cfg.package pkgs.bash pkgs.git ] ++ cfg.runtimePackages;
        environment = {
          HOME = home;
          MELOETTA_WORKSPACE_ROOT = "/var/lib/${stateDirectory}";
        };
        serviceConfig = {
          Type = "exec";
          User = "meloetta";
          Group = "meloetta";
          WorkingDirectory = workflow.workingDirectory;
          StateDirectory = stateDirectory;
          StateDirectoryMode = "0700";
          UMask = "0077";
          LimitCORE = 0;
          LoadCredential = [ "github-tracker:${workflow.trackerTokenFile}" ]
            ++ lib.optional publish "github-publish:${workflow.publishTokenFile}";
          ExecStart = launch;
          Restart = "on-failure";
          RestartSec = "5s";
        };
      }
    ) cfg.workflows;
  };
}
