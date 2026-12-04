{ config, lib, pkgs, ... }:

{
  imports = [ ../../configuration.nix ./hardware-configuration.nix ];

  networking.hostName = "muk";
  networking.extraHosts =
    ''
      127.0.0.1 api.rg-supervision.local
      127.0.0.1 dashboard.rg-supervision.local
      127.0.0.1 zaza.rg-supervision.local
      127.0.0.1 local.staging.rg.gg
    ''
  ;

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; [ mesa ];
  };

  # OpenSSH rejects included files when a user namespace does not map their root owner.
  environment.etc."ssh/ssh_config".source = lib.mkForce (
    let
      libvirtProxy = "${config.virtualisation.libvirtd.package}/etc/ssh/ssh_config.d/30-libvirt-ssh-proxy.conf";
      systemdProxy = "${config.systemd.package}/lib/systemd/ssh_config.d/20-systemd-ssh-proxy.conf";
      generatedConfig = pkgs.writeText "ssh-config-generated" config.environment.etc."ssh/ssh_config".text;
    in
    pkgs.runCommand "ssh-config-muk" { } ''
      libvirtRules=$(cat "${libvirtProxy}")
      systemdRules=$(cat "${systemdProxy}")

      # Restore the global scope that OpenSSH would restore after each Include.
      substitute "${generatedConfig}" "$out" \
        --replace-fail "Include ${libvirtProxy}" "$libvirtRules"$'\nHost *' \
        --replace-fail "Include ${systemdProxy}" "$systemdRules"$'\nHost *'
    ''
  );

  environment.sessionVariables = {
    EDITOR = "neovide";
    GBM_BACKENDS_PATH = "${pkgs.mesa}/lib/gbm";
  };
}
