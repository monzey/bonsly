{ pkgs, ... }:

{
  home.packages = [
    (pkgs.writeShellScriptBin "greninja-scene" ''
      export PATH="${pkgs.jq}/bin:${pkgs.curl}/bin:$PATH"
      ${builtins.readFile ./greninja-scene.sh}
    '')
  ];
}
