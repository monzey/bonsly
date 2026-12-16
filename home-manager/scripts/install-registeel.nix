{ pkgs, ... }:

{
  home.packages = [
    (pkgs.writeShellScriptBin "install-registeel" (builtins.readFile ./install-registeel.sh))
  ];
}
