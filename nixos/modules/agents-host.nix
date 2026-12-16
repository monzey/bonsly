{ config, lib, pkgs, ... }:

let
  guidance = pkgs.writeText "bonsly-agents.md" (import ./agents/render.nix { host = "registeel"; });
  home = config.users.users.admin.home;
  user = "admin";
  group = config.users.users.admin.group;
in
{
  # Registeel imports this beside server.nix, which creates admin. The users
  # script creates that account before chown.
  system.activationScripts.bonsly-agents = {
    deps = [ "users" ];
    text = ''
      home=${lib.escapeShellArg home}
      install -d -m 0755 -o ${user} -g ${group} \
        "$home/.codex" "$home/.grok" "$home/.gemini" "$home/.config/opencode"
      for rel in .codex/AGENTS.md .grok/AGENTS.md .gemini/AGENTS.md .config/opencode/AGENTS.md; do
        ln -sfn ${guidance} "$home/$rel"
        chown -h ${user}:${group} "$home/$rel"
      done
    '';
  };
}
