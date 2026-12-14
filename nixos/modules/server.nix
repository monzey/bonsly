{ config, lib, ... }:

let
  cfg = config.bonsly.server;
  addressFamily = if lib.hasInfix ":" cfg.adminAddress then "ip6" else "ip";
in
{
  options.bonsly.server = {
    adminAddress = lib.mkOption {
      type = lib.types.strMatching "([0-9]{1,3}\\.){3}[0-9]{1,3}|[0-9A-Fa-f:.]*:[0-9A-Fa-f:.]*";
      example = "192.0.2.10";
      description = "Single source IPv4 or IPv6 address allowed to reach SSH.";
    };

    adminKeys = lib.mkOption {
      type = lib.types.nonEmptyListOf lib.types.nonEmptyStr;
      description = "Public SSH keys for the admin account.";
    };
  };

  config = {
    services.openssh = {
      enable = true;
      openFirewall = false;
      authorizedKeysInHomedir = false;
      settings = {
        AuthenticationMethods = "publickey";
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
      };
    };

    networking.nftables.enable = true;
    networking.firewall = {
      enable = true;
      extraInputRules = ''
        ${addressFamily} saddr ${cfg.adminAddress} tcp dport { ${lib.concatMapStringsSep ", " toString config.services.openssh.ports} } accept
      '';
    };

    users = {
      mutableUsers = false;
      users.root.hashedPassword = "!";
      users.admin = {
        isNormalUser = true;
        hashedPassword = "!";
        extraGroups = [ "wheel" ];
        openssh.authorizedKeys.keys = cfg.adminKeys;
      };
    };

    security.sudo.extraRules = [
      {
        users = [ "admin" ];
        commands = [ { command = "ALL"; options = [ "NOPASSWD" ]; } ];
      }
    ];
  };
}
