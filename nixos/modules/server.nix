{ config, lib, ... }:

let
  cfg = config.bonsly.server;
  addressType = lib.types.strMatching "([0-9]{1,3}\\.){3}[0-9]{1,3}|[0-9A-Fa-f:.]*:[0-9A-Fa-f:.]*";
  sshPorts = lib.concatMapStringsSep ", " toString config.services.openssh.ports;
in
{
  options.bonsly.server = {
    adminAddress = lib.mkOption {
      type = lib.types.nullOr addressType;
      default = null;
      example = "192.0.2.10";
      description = "Legacy single source address used when adminAddresses is unset.";
    };

    adminAddresses = lib.mkOption {
      type = lib.types.listOf addressType;
      default = lib.optional (cfg.adminAddress != null) cfg.adminAddress;
      defaultText = lib.literalExpression "lib.optional (config.bonsly.server.adminAddress != null) config.bonsly.server.adminAddress";
      example = [ "192.0.2.10" "2001:db8::10" ];
      description = "Source IPv4 or IPv6 addresses allowed to reach SSH. Each entry is a single address.";
    };

    adminKeys = lib.mkOption {
      type = lib.types.nonEmptyListOf lib.types.nonEmptyStr;
      description = "Public SSH keys for the admin account.";
    };

    allowTailscaleSsh = lib.mkEnableOption "SSH connections arriving on the Tailscale interface";
  };

  config = {
    assertions = [ {
      assertion = cfg.adminAddresses != [ ] || cfg.allowTailscaleSsh;
      message = "Set bonsly.server.adminAddresses or enable bonsly.server.allowTailscaleSsh.";
    } ];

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
      extraInputRules =
        lib.concatMapStrings (address:
          let
            family = if lib.hasInfix ":" address then "ip6" else "ip";
          in
          ''
            ${family} saddr ${address} tcp dport { ${sshPorts} } accept
          ''
        ) cfg.adminAddresses
        + lib.optionalString cfg.allowTailscaleSsh ''
          iifname "${config.services.tailscale.interfaceName}" tcp dport { ${sshPorts} } accept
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
