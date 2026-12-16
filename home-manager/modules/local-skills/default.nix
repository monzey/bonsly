{ lib, ... }:

let
  skillsDir = ../../configs/skills;
  # Skill directories and the agents that read them are documented in docs/agent-tools.md.
  names = lib.filter (name:
    (builtins.readDir skillsDir).${name} == "directory"
    && builtins.pathExists (skillsDir + "/${name}/SKILL.md")
  ) (builtins.attrNames (builtins.readDir skillsDir));
  roots = [
    ".agents/skills"
    ".grok/skills"
    ".claude/skills"
  ];
in
{
  # Parents stay unmanaged so skills installed outside Bonsly are left alone.
  home.file = lib.listToAttrs (lib.concatMap (root:
    map (name: {
      name = "${root}/${name}";
      value.source = "${skillsDir}/${name}";
    }) names
  ) roots);
}
