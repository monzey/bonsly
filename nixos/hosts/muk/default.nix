{ config, lib, pkgs, ... }:

{
  imports = [ ../../configuration.nix ./hardware-configuration.nix ];

  networking.hostName = "muk";
  bonsly.comin = {
    enable = true;
    operation = "boot";
  };
  services.openssh = {
    enable = true;
    openFirewall = false;
    settings = {
      AuthenticationMethods = "publickey";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };
  networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts = [ 22 ];
  users.users.monzey.openssh.authorizedKeys.keys = [
    (lib.removeSuffix "\n" (builtins.readFile ../../../home-manager/configs/ssh/id_ed25519.pub))
  ];

  nix.distributedBuilds = true;
  nix.settings.builders-use-substitutes = true;
  nix.buildMachines = [
    {
      hostName = "gardevoir";
      sshUser = "nix-builder";
      sshKey = "/etc/nix/builder_ed25519";
      systems = [ "x86_64-linux" ];
      protocol = "ssh-ng";
      supportedFeatures = [
        "nixos-test"
        "benchmark"
        "big-parallel"
        "kvm"
      ];
    }
  ];
  # Short connect timeout: a powered-off gardevoir or a missing key falls back
  # to a local build. The identity applies only to the builder login.
  programs.ssh.extraConfig = ''
    Host gardevoir
      ConnectTimeout 5
      ConnectionAttempts 1

    Match host gardevoir user nix-builder
      IdentityFile /etc/nix/builder_ed25519
      IdentitiesOnly yes
      StrictHostKeyChecking accept-new

    # Close the Match so the libvirt SSH proxy Include stays global.
    Host *
  '';

  systemd.sleep.settings.Sleep = {
    AllowSuspend = false;
    AllowHibernation = false;
    AllowSuspendThenHibernate = false;
    AllowHybridSleep = false;
  };

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; [ mesa ];
  };

  environment.sessionVariables = {
    EDITOR = "neovide";
    GBM_BACKENDS_PATH = "${pkgs.mesa}/lib/gbm";
  };
}
