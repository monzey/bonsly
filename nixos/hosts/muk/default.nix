{ config, lib, pkgs, ... }:

{
  imports = [ ../../configuration.nix ./hardware-configuration.nix ];

  networking.hostName = "muk";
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
