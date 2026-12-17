{ config, lib, pkgs, inputs, ... }:

{
  imports = [
    ./modules/tailscale.nix
  ];

  i18n.defaultLocale = "fr_FR.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "fr_FR.UTF-8";
    LS_IDENTIFICATION = "fr_FR.UTF-8";
    LS_MEASUREMENT = "fr_FR.UTF-8";
    LS_MONETARY = "fr_FR.UTF-8";
    LS_NAME = "fr_FR.UTF-8";
    LS_NUMERIC = "fr_FR.UTF-8";
    LS_PAPER = "fr_FR.UTF-8";
    LS_TELEPHONE = "fr_FR.UTF-8";
    LS_TIME = "fr_FR.UTF-8";
  };
  
  nix.settings.experimental-features = ["nix-command" "flakes"];
  nix.settings.auto-optimise-store = true;
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 7d";
  };

  system.stateVersion = "24.05";

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  nix.settings.trusted-users = [ "root" "monzey" ];
  networking.networkmanager.dns = "dnsmasq";
  networking.networkmanager.enable = true;

  console.keyMap = "fr";

  hardware.pulseaudio.enable = false;
  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = true;
  programs.hyprland.enable = true;
  programs.hyprland.withUWSM = true;
  programs.nix-ld.enable = true;
  programs.zsh.enable = true;

  security.rtkit.enable = true;

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
    jack.enable = true;
  };

  xdg.portal = {
    enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-hyprland ];
  };

  time.timeZone = "Europe/Paris";

  users.users.monzey = {
    isNormalUser = true;
    description = "monzey";
    extraGroups = [ "wheel" "networkmanager" "docker" "libvirtd" "video" "render" ];
    shell = pkgs.zsh;
  };
  security.sudo.extraRules = [
    {
      groups = [ "wheel" ];
      commands = [
        { command = "ALL" ; options= [ "NOPASSWD" ]; }
      ];
    }
  ];

  virtualisation.docker.enable = true;
  virtualisation.docker.daemon.settings.dns = [ "8.8.8.8" "1.1.1.1" ];
  virtualisation.libvirtd = {
    enable = true;
    qemu = {
      package = pkgs.qemu_full;
      runAsRoot = true;
    };
  };
  programs.virt-manager.enable = true;

  # OpenSSH rejects included files when a user namespace does not map their root owner.
  environment.etc."ssh/ssh_config".source = lib.mkForce (
    let
      libvirtProxy = "${config.virtualisation.libvirtd.package}/etc/ssh/ssh_config.d/30-libvirt-ssh-proxy.conf";
      systemdProxy = "${config.systemd.package}/lib/systemd/ssh_config.d/20-systemd-ssh-proxy.conf";
      generatedConfig = pkgs.writeText "ssh-config-generated" config.environment.etc."ssh/ssh_config".text;
    in
    pkgs.runCommand "ssh-config" { } ''
      libvirtRules=$(cat "${libvirtProxy}")
      systemdRules=$(cat "${systemdProxy}")

      # Restore the global scope that OpenSSH would restore after each Include.
      substitute "${generatedConfig}" "$out" \
        --replace-fail "Include ${libvirtProxy}" "$libvirtRules"$'\nHost *' \
        --replace-fail "Include ${systemdProxy}" "$systemdRules"$'\nHost *'
    ''
  );

  environment.etc."NetworkManager/dnsmasq.d/rg-devbox.conf".text = ''
    address=/dashboard.rg-supervision.local/127.0.0.1
  '';

  services.openvpn.servers.dev = {
    config = "config /root/openvpn/mbertrand.ovpn";
    updateResolvConf = false;
    up = ''
      echo "server=''${nameserver:-10.30.30.200}" > /etc/NetworkManager/dnsmasq.d/rg-devbox-vpn-default.conf
      systemctl restart NetworkManager
    '';
    down = ''
      rm -f /etc/NetworkManager/dnsmasq.d/rg-devbox-vpn-default.conf
      systemctl restart NetworkManager
    '';
  };

  services.blueman.enable = true;
  services.dbus.enable = true;
  services.udev.packages = [ pkgs.libinput ];  

  services.kanata.enable = true;
  services.kanata.keyboards.default.config = ''
    (defsrc
      rshift
      caps)
    
    (deflayermap (default-layer)
      rshift esc
      caps lctl)
  '';

  services.greetd = {
    enable = true;
    settings = rec {
      initial_session = {
        command = "${pkgs.uwsm}/bin/uwsm start -e -D Hyprland hyprland.desktop";
        user = "monzey";
      };
      default_session = initial_session;
    };
  };

  nixpkgs.config.allowUnfree = true;

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    XKB_DEFAULT_LAYOUT = "fr";
  };
}
