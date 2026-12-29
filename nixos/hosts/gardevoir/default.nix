{ config, lib, pkgs, ... }:

let
  builderKeyDir = ./builder-keys;
  builderKeyEntries = builtins.readDir builderKeyDir;
  builderPubKeys = lib.filter (key: key != "") (
    map (
      name:
      lib.removeSuffix "\n" (lib.strings.trim (builtins.readFile (builderKeyDir + "/${name}")))
    ) (
      lib.filter (
        name: builderKeyEntries.${name} == "regular" && lib.hasSuffix ".pub" name
      ) (builtins.attrNames builderKeyEntries)
    )
  );
in
{
  imports = [
    ../../configuration.nix
    ./hardware-configuration.nix
  ];

  networking.hostName = "gardevoir";
  bonsly.comin = {
    enable = true;
    operation = "boot";
  };

  # SSH for muk's remote builder. The daemon listens on every interface;
  # the firewall accepts TCP 22 only on Tailscale. See docs/gardevoir.md.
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
  networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts =
    config.services.openssh.ports;

  users.groups.nix-builder = { };
  users.users.nix-builder = {
    isSystemUser = true;
    group = "nix-builder";
    description = "Remote Nix builder";
    home = "/var/lib/nix-builder";
    createHome = true;
    shell = pkgs.bashInteractive;
    hashedPassword = "!";
    openssh.authorizedKeys.keys = builderPubKeys;
  };
  nix.settings.trusted-users = [ "nix-builder" ];

  boot.loader = {
    systemd-boot.enable = lib.mkForce false;
    timeout = 3;
    grub = {
      enable = true;
      configurationLimit = 2;
      efiSupport = true;
      device = "nodev";
      useOSProber = false;
      splashImage = null;
      theme = pkgs.catppuccin-grub.override { flavor = "mocha"; };
      # Reduce firmware framebuffer redraw cost when navigating the themed menu.
      gfxmodeEfi = "1280x720,1024x768,auto";
    };
  };
  boot.plymouth = {
    enable = true;
    theme = "cuts_alt";
    themePackages = [
      (pkgs.adi1090x-plymouth-themes.override { selected_themes = [ "cuts_alt" ]; })
    ];
  };
  boot.initrd.kernelModules = [ "nvidia" "nvidia_modeset" "nvidia_drm" ];
  boot.kernelModules = [ "nvidia_uvm" ];
  boot.consoleLogLevel = 0;
  boot.kernelParams = [ "quiet" "udev.log_level=3" ];


  # GTK supplies Settings; Hyprland keeps its existing portal responsibilities.
  nixpkgs.overlays = [
    (final: prev: {
      xdg-desktop-portal-gtk = import ../../packages/portal-gtk.nix { pkgs = prev; };
    })
  ];
  xdg.portal.extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
  xdg.portal.config.hyprland = {
    default = [ "hyprland" "gtk" ];
    "org.freedesktop.impl.portal.Settings" = [ "gtk" ];
  };

  fileSystems."/mnt/games" = {
    device = "/dev/disk/by-uuid/5899a5a9-1797-4c9e-9d05-510fd1304d8e";
    fsType = "ext4";
    options = [ "nofail" "x-systemd.automount" "x-systemd.device-timeout=10s" ];
  };
  fileSystems."/mnt/media" = {
    device = "/dev/disk/by-uuid/c8bdcdde-7711-40e3-a15b-fc3c0845d9d0";
    fsType = "ext4";
    options = [ "nofail" "x-systemd.automount" "x-systemd.device-timeout=10s" ];
  };
  fileSystems."/mnt/misc" = {
    device = "/dev/disk/by-uuid/e9a0b8a1-6c37-410a-b72f-5fbab60a1d43";
    fsType = "ext4";
    options = [ "nofail" "x-systemd.automount" "x-systemd.device-timeout=10s" ];
  };

  # Prefer compressed swap, with additional space on the NVMe for large games.
  zramSwap = {
    enable = true;
    memoryPercent = 100;
  };
  swapDevices = [ { device = "/var/swapfile"; size = 16 * 1024; } ];

  # Reclaim a misbehaving application before sustained memory pressure freezes the desktop.
  systemd.oomd = {
    enable = true;
    settings.OOM.SwapUsedLimit = "85%";
  };
  systemd.slices."-".sliceConfig.ManagedOOMSwap = "kill";
  # OpenClaw isolates agent commands in child cgroups. systemd's user
  # manager delegates cpu, memory and pids; io has to be added here.
  # X-RestartIfChanged stays false, so this applies at the next user-manager start.
  systemd.services."user@" = {
    overrideStrategy = "asDropin";
    serviceConfig.Delegate = "cpu io memory pids";
  };
  systemd.user.slices.app = {
    overrideStrategy = "asDropin";
    sliceConfig = {
      ManagedOOMMemoryPressure = "kill";
      ManagedOOMMemoryPressureLimit = "50%";
      ManagedOOMMemoryPressureDurationSec = "15s";
    };
  };

  boot.kernel.sysctl = {
    "user.max_user_namespaces" = 10000;
    "fs.inotify.max_user_watches" = 524288; # Souvent nécessaire pour les IDE/OpenCode
    "user.max_mnt_namespaces" = 10000;      # La piste la plus sérieuse ici
    "kernel.unprivileged_userns_clone" = 1;
  };
  hardware.nvidia = {
    modesetting.enable = true;
    open = false;
    powerManagement.enable = true;
    nvidiaSettings = true;
    package = config.boot.kernelPackages.nvidiaPackages.stable;
  };
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };
  services.xserver.videoDrivers = [ "nvidia" ];

  # Loopback CUDA server. Models stay in monzey's home, so the unit runs as
  # that user: the module's DynamicUser and ProtectHome would hide ~/.ollama.
  # Nothing is pulled or loaded at boot. Ollama unloads a model after
  # OLLAMA_KEEP_ALIVE, which keeps the idle server off the GPU.
  # LD_LIBRARY_PATH lets the runner open the host NVIDIA driver.
  services.ollama = {
    enable = true;
    package = pkgs.callPackage ../../packages/ollama-bin.nix { };
    host = "127.0.0.1";
    home = "/home/monzey/.ollama";
    models = "/home/monzey/.ollama/models";
    environmentVariables = {
      OLLAMA_KEEP_ALIVE = "5m";
      LD_LIBRARY_PATH = "/run/opengl-driver/lib";
    };
  };
  systemd.services.ollama.serviceConfig = {
    DynamicUser = lib.mkForce false;
    User = "monzey";
    Group = "users";
    ProtectHome = lib.mkForce false;
  };

  # Steam itself is installed by Home Manager; these integrations need NixOS.
  services.pipewire.alsa.support32Bit = true;
  hardware.steam-hardware.enable = true;

  # Normalize HID usages to Linux positional button codes (also outside SDL).
  services.udev.extraHwdb = ''
    evdev:input:b0003v20BCp5656e0111-*
     KEYBOARD_KEY_90001=btn_west
     KEYBOARD_KEY_90002=btn_south
     KEYBOARD_KEY_90003=btn_east
     KEYBOARD_KEY_90004=btn_north
     KEYBOARD_KEY_90005=btn_tl
     KEYBOARD_KEY_90006=btn_tr
     KEYBOARD_KEY_90007=btn_tl2
     KEYBOARD_KEY_90008=btn_tr2
     KEYBOARD_KEY_90009=btn_select
     KEYBOARD_KEY_9000a=btn_start
     KEYBOARD_KEY_9000b=btn_thumbl
     KEYBOARD_KEY_9000c=btn_thumbr
     KEYBOARD_KEY_9000d=btn_mode
  '';

  environment.sessionVariables = {
    # SDL button indices follow Linux key-code order: south, east, north, west.
    # GC101 triggers are digital buttons, not the right stick's two axes.
    SDL_GAMECONTROLLERCONFIG = "03000000bc2000005656000011010000,GC101 Controller 1.03,a:b0,b:b1,x:b3,y:b2,back:b8,start:b9,guide:b10,leftstick:b11,rightstick:b12,leftshoulder:b4,rightshoulder:b5,lefttrigger:b6,righttrigger:b7,leftx:a0,lefty:a1,rightx:a2,righty:a3,dpup:h0.1,dpdown:h0.4,dpleft:h0.8,dpright:h0.2,platform:Linux,";
    LIBVA_DRIVER_NAME = "nvidia";
    __GLX_VENDOR_LIBRARY_NAME = "nvidia";
  };
}
