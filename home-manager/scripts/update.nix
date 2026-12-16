{ config, pkgs, ... }:

{
  home.packages = [
    (pkgs.writeShellScriptBin "update" ''
      hm_user='${config.home.username}'
      ${builtins.readFile ./update.sh}
    '')
  ];
}
