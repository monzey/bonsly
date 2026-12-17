{ config, inputs, pkgs, ... }:

let
  body = import (inputs.agentGuidance + "/render.nix") { host = config.bonsly.host; };
  discover = ../../configs/skills/discover-projects/scripts/discover.py;
in
{
  home.packages = [
    (pkgs.writeShellScriptBin "discover-projects" ''
      exec ${pkgs.python3}/bin/python3 ${discover} "$@"
    '')
  ];

  # Text on every copy so the host section is included. RTK appends to Codex
  # and to Claude's CLAUDE.md with mkAfter. One AGENTS.md each: Grok also loads
  # ~/.grok/rules, and Antigravity concatenates every global rules file.
  # Claude reads CLAUDE.md. OpenCode skips it when its own AGENTS.md exists.
  home.file = {
    ".codex/AGENTS.md".text = body;
    ".grok/AGENTS.md".text = body;
    ".gemini/AGENTS.md".text = body;
    ".config/opencode/AGENTS.md".text = body;
    ".claude/CLAUDE.md".text = body;
  };
}
