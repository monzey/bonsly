{ config, lib, ... }:

let
  cfg = config.bonsly.comin;
in
{
  options.bonsly.comin = {
    enable = lib.mkEnableOption "pull-based NixOS deployment with comin";

    operation = lib.mkOption {
      type = lib.types.enum [ "switch" "boot" "test" ];
      default = "boot";
      description = "Activation mode executed by comin when master advances.";
    };

    pollPeriod = lib.mkOption {
      type = lib.types.int;
      default = 300;
      description = "Polling interval in seconds for origin/master.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.comin = {
      enable = true;
      repositorySubdir = "nixos";
      remotes = [
        {
          name = "origin";
          url = "https://github.com/monzey/bonsly.git";
          branches.main = {
            name = "master";
            operation = cfg.operation;
          };
          poller.period = cfg.pollPeriod;
        }
      ];
    };

    # Non-interactive SSH fetches of private flake inputs need GitHub's host key.
    programs.ssh.knownHosts."github.com".publicKey =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
  };
}
