{ lib, modulesPath, ... }:

let
  # The initial Debian installer supplies a source address via --impure.
  adminAddress = builtins.getEnv "BONSLY_REGISTEEL_ADMIN_ADDRESS";
  octet = "([0-9]|[1-9][0-9]|1[0-9]{2}|2[0-4][0-9]|25[0-5])";
in
{
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    ./disk.nix
  ];

  nixpkgs.hostPlatform = "x86_64-linux";
  boot.initrd.availableKernelModules = [ "sd_mod" ];
  boot.loader.grub.enable = true;

  networking.useDHCP = false;
  networking.useNetworkd = true;
  services.resolved.enable = true;
  systemd.network.networks."10-ens3" = {
    matchConfig.Name = "ens3";
    address = [ "2001:41d0:404:200::aaf3/128" ];
    networkConfig = {
      DHCP = "ipv4";
      IPv6AcceptRA = false;
    };
    routes = [ {
      Destination = "::/0";
      Gateway = "2001:41d0:404:200::1";
      GatewayOnLink = true;
    } ];
  };

  bonsly.server = {
    adminAddress = lib.mkDefault (
      if adminAddress == "" then null
      else if builtins.match "(${octet}\\.){3}${octet}" adminAddress != null then adminAddress
      else throw "BONSLY_REGISTEEL_ADMIN_ADDRESS must be a single IPv4 address."
    );
    adminKeys = [
      (lib.removeSuffix "\n" (builtins.readFile ../../../home-manager/configs/ssh/id_ed25519.pub))
    ];
  };

  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  # `update -v` copie la fermeture en tant que admin. trusted-users équivaut à root.
  nix.settings.trusted-users = [ "admin" ];
  system.stateVersion = "26.05";
}
