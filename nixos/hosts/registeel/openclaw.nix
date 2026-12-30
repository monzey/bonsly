{ config, inputs, lib, pkgs, unstablePkgs, ... }:

let
  inherit (import ../../../home-manager/configs/openclaw/endpoint.nix) host port;
  workspaceFiles = ../../../home-manager/configs/openclaw;
  skills = ../../../home-manager/configs/skills;
  openclawPkgs = inputs.nix-openclaw.packages.${pkgs.stdenv.hostPlatform.system};
  gateway = config.services.openclaw-gateway;
  gatewayPort = toString gateway.port;
  state = gateway.stateDir;
  workspace = "${state}/workspace";
  token = "${state}/gateway-token";
  ready = "${state}/migrated";
  context = 32768;
  ollamaUrl = "http://127.0.0.1:11434";
  primary = "gpt-oss:20b";
  comparison = "lfm2.5:24b-a2b-q4_K_M";
  cloud = "openai/gpt-6.2-sol";
  modelRefs = [ "ollama/${primary}" "ollama/${comparison}" cloud ];
  model = id: {
    inherit id;
    name = id;
    input = [ "text" ];
    reasoning = true;
    contextWindow = 131072;
    contextTokens = context;
    maxTokens = 4096;
    agentRuntime.id = "openclaw";
  };
  guidance = import (inputs.agentGuidance + "/render.nix") { host = "registeel"; brief = true; };
  bootstrapFiles = {
    "AGENTS.md" = pkgs.writeText "openclaw-agents.md" (
      guidance + "\n" + builtins.readFile (workspaceFiles + "/AGENTS.md")
    );
    "SOUL.md" = workspaceFiles + "/SOUL.md";
    "TOOLS.md" = workspaceFiles + "/TOOLS.md";
    "IDENTITY.md" = workspaceFiles + "/IDENTITY.md";
    "USER.md" = workspaceFiles + "/USER.md";
  };
  gatewayEnvironment = gateway.environment // {
    OPENCLAW_CONFIG_PATH = gateway.configPath;
    OPENCLAW_STATE_DIR = state;
  };
in
{
  imports = [ inputs.nix-openclaw.nixosModules.openclaw-gateway ];

  services.ollama = {
    enable = true;
    package = unstablePkgs.ollama-cpu;
    host = "127.0.0.1";
    openFirewall = false;
    loadModels = [ primary comparison ];
    environmentVariables = {
      OLLAMA_NO_CLOUD = "1";
      OLLAMA_CONTEXT_LENGTH = toString context;
      OLLAMA_NUM_PARALLEL = "1";
      OLLAMA_MAX_LOADED_MODELS = "1";
      OLLAMA_KEEP_ALIVE = "5m";
    };
  };
  systemd.services.ollama.serviceConfig = {
    CPUQuota = "600%";
    CPUWeight = 25;
    MemoryHigh = "17G";
    MemoryMax = "18G";
  };

  services.openclaw-gateway = {
    enable = true;
    package = openclawPkgs.openclaw-gateway;
    environment = {
      CLAWHUB_DISABLE_TELEMETRY = "1";
      OPENCLAW_NIX_MODE = "1";
    };
    servicePath = [ pkgs.curl pkgs.git pkgs.gh pkgs.jq pkgs.python3 pkgs.ripgrep ];
    config = {
      secrets.providers.gateway = { source = "file"; mode = "singleValue"; path = token; };
      gateway = {
        mode = "local";
        bind = "loopback";
        publicOrigin = "https://${host}:${toString port}";
        trustedProxies = [ "127.0.0.1" ];
        auth = {
          mode = "token";
          allowTailscale = false;
          token = { source = "file"; provider = "gateway"; id = "value"; };
        };
        nodes = {
          allowSkills = false;
          commands.allow = [ "ollama.models" "ollama.chat" ];
        };
      };
      discovery.mdns.mode = "off";
      plugins = {
        load.paths = [ "${openclawPkgs.openclaw-runtime-plugin-parallel}" ];
        entries.parallel.enabled = true;
      };
      tools = {
        profile = "coding";
        alsoAllow = [ "browser" "cron" "message" "nodes" "node_inference" ];
        exec = { mode = "ask"; strictInlineEval = true; };
        elevated.enabled = false;
        web.search = { enabled = true; provider = "parallel-free"; };
      };
      memory.search = { provider = "none"; fallback = "none"; };
      skills.load.extraDirs = [
        "${skills + "/discover-projects"}"
        "${skills + "/openvide"}"
      ];
      models.providers.ollama = {
        baseUrl = ollamaUrl;
        apiKey = "ollama-local";
        api = "ollama";
        timeoutSeconds = 600;
        models = [
          ((model primary) // {
            thinkingLevelMap = { off = "low"; low = "low"; medium = "medium"; high = "high"; };
          })
          ((model comparison) // {
            # LFM2.5 reasons on every turn; Ollama doesn't expose a graded level.
            params.think = true;
          })
        ];
      };
      agents.defaults = {
        model = { primary = "ollama/${primary}"; fallbacks = [ ]; };
        modelPolicy.allow = modelRefs;
        models = lib.genAttrs modelRefs (_: { agentRuntime.id = "openclaw"; });
        thinkingDefault = "low";
        maxConcurrent = 2;
        subagents.maxConcurrent = 1;
      };
    };
  };

  systemd.tmpfiles.rules = [
    "z ${state} 0700 openclaw openclaw - -"
    "d ${workspace} 0700 openclaw openclaw - -"
  ] ++ lib.mapAttrsToList (name: source:
    # Seed a fresh workspace without replacing an existing identity or notes.
    "C ${workspace}/${name} 0600 openclaw openclaw - ${source}"
  ) bootstrapFiles;

  systemd.services.openclaw-gateway = {
    after = [ "ollama.service" ];
    wants = [ "ollama.service" ];
    unitConfig.ConditionPathExists = [ token ready ];
    serviceConfig = {
      UMask = "0077";
      NoNewPrivileges = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      ReadWritePaths = [ state ];
      PrivateTmp = true;
      MemoryMax = "2G";
      StandardOutput = lib.mkForce "journal";
      StandardError = lib.mkForce "journal";
    };
  };
  systemd.services.openclaw-tailscale-serve = {
    description = "OpenClaw Control UI and WebSocket on the tailnet";
    wantedBy = [ "multi-user.target" ];
    requires = [ "tailscaled.service" ];
    after = [ "tailscaled.service" "openclaw-gateway.service" ];
    unitConfig.ConditionPathExists = [ token ready ];
    serviceConfig = {
      ExecStart = "${lib.getExe config.services.tailscale.package} serve --https=${toString port} --yes http://127.0.0.1:${gatewayPort}";
      Restart = "on-failure";
      RestartSec = 10;
    };
  };

  environment.systemPackages = [
    (pkgs.writeShellScriptBin "openclaw-registeel" ''
      ${lib.concatLines (lib.mapAttrsToList (name: value: "export ${name}=${lib.escapeShellArg value}") gatewayEnvironment)}
      if [ -r ${lib.escapeShellArg token} ]; then
        OPENCLAW_GATEWAY_TOKEN="$(<${lib.escapeShellArg token})"
        export OPENCLAW_GATEWAY_TOKEN
      fi
      exec ${lib.getExe' gateway.package "openclaw"} "$@"
    '')
    (pkgs.writeScriptBin "openclaw-benchmark" ''
      #!${lib.getExe pkgs.python3}
      ${builtins.readFile ../../../scripts/benchmark-openclaw.py}
    '')
  ];
}
