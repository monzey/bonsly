{ pkgs, ... }:
{
  languages.rust = {
    enable = true;
    channel = "nixpkgs";
    components = [ "rustc" "cargo" ];
  };

  packages = with pkgs; [
    bash
    git
    jq
    neovim
    python3
    ripgrep
  ];

  tasks = {
    "check:scripts".exec = "./scripts/check.sh --scripts";
    "check:rust".exec = "./scripts/check.sh --rust";
    "check:nix".exec = "./scripts/check.sh --nix --stub-meloetta";
    "check:server-vm".exec = "./scripts/check.sh --server-vm";
    "check:meloetta-vm".exec = "./scripts/check.sh --meloetta-vm";
    "check:all" = {
      exec = "true";
      after = [ "check:scripts" "check:rust" "check:nix" "check:server-vm" "check:meloetta-vm" ];
    };
  };

  enterTest = "devenv tasks run check:all";
}
