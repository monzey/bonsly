# gardevoir host notes

Paths below are relative to the Bonsly root. These notes describe the declared configuration;
activation and hardware checks are separate steps.

## Meloetta dashboard

Before the first Home Manager activation, stop the manual SSH tunnel with Ctrl+C in
its terminal. Confirm that `ss -ltn 'sport = :8080'` shows no listener. As `monzey`,
run `update -h` on gardevoir. The user service uses the existing SSH identity and
requires a verified host key for `54.36.190.198` in known_hosts. It cannot answer prompts.

After the next automatic login, check the tunnel without starting it manually.

```sh
systemctl --user status meloetta-dashboard.service
journalctl --user -b -u meloetta-dashboard.service
ss -ltn 'sport = :8080'
```

Confirm that the service is active and listens only on `127.0.0.1:8080`. Open
[the dashboard](http://127.0.0.1:8080) and check that both the Bonsly and Meloetta
workflow views load and show their respective data. Repeat after network recovery
or a VPS restart. SSH probes every 30 seconds during inactivity and systemd retries
15 seconds after SSH exits. To retry immediately after fixing a port or SSH error,
run `systemctl --user restart meloetta-dashboard.service`.

## Boot

gardevoir uses UEFI GRUB (at most 2 generations on the 512 MiB ESP, 3-second menu, Catppuccin Mocha,
1280×720 preferred for menu responsiveness) and Plymouth with adi1090x `cuts_alt`, configured in
`nixos/hosts/gardevoir/default.nix`; muk retains the shared systemd-boot configuration. Boot
appearance must be checked after reboot.

## Storage

gardevoir mounts its ext4 data partitions by filesystem UUID at `/mnt/games` (Crucial BX500),
`/mnt/media` (Toshiba MQ04UBF100) and `/mnt/misc` (Samsung 860 EVO), declared in
`nixos/hosts/gardevoir/default.nix`. The internal SSDs (`/mnt/games`, `/mnt/misc`) mount at boot
with `nofail`; the external USB HDD (`/mnt/media`) keeps `x-systemd.automount` so it stays spun
down until accessed. All three tolerate absent drives; ext4 ownership is stored on disk, not set
through mount options.

## Memory pressure

gardevoir uses zram swap sized at 100% of the physical RAM, prioritized over the existing NVMe
swap partition and the additional 16 GiB `/var/swapfile`. The host profile declares all changes
in `nixos/hosts/gardevoir/default.nix`.
Systemd-oomd monitors system-wide swap exhaustion (85% memory and swap usage) and sustained
memory pressure in the user application slice (50% for 15 seconds). Under these conditions it
can terminate an application scope to recover memory and keep the desktop responsive.
After activation, check `swapon --show`, `zramctl`, and `oomctl`; inspect past terminations
with `journalctl -u systemd-oomd` and `journalctl -k -g 'Out of memory'`.

## Locking

Manual locking uses `greninja lock` (`ext-session-lock-v1` and PAM service `greninja-lock`).

## Local models

gardevoir runs an Ollama server from the upstream CUDA archive pinned in
`nixos/packages/ollama-bin.nix`, started by `nixos/hosts/gardevoir/default.nix`.
It listens on `127.0.0.1:11434` and reads
models from `/home/monzey/.ollama/models`. The unit runs as `monzey` so that
directory stays usable. No model is downloaded or loaded at boot. The OpenClaw
gateway on this host uses `qwen3:4b` as a local fallback for ChatGPT.
See [OpenClaw](agent-tools.md#openclaw). After a
request, Ollama keeps the model resident for five minutes, then unloads it.

After `update -s`, stop any manually started `ollama serve` before checking the
unit. Confirm the server and that a short request uses the GPU:

```sh
systemctl status ollama.service
ss -ltn 'sport = :11434'
journalctl -b -u ollama.service | grep 'inference compute'
```

The log line for the RTX 4060 names `library=CUDA`. `ollama ps` is empty once
the five minutes have passed without a request.

## Games

Steam, Prism Launcher, `appimage-run` and `vulkan-tools` are installed only by `home-manager/hosts/gardevoir.nix`; the games disk
replaces the former Windows F disk; use `/mnt/games` for Steam and Prism data (launcher
configuration stays in the Linux home); `nixos/hosts/gardevoir/default.nix` supplies 32-bit
graphics/audio, Steam hardware rules, and loads `nvidia_uvm` (needed by Vulkan `VK_NVX_binary_import`
/ NVIDIA DLSS), without enabling `programs.steam`.
`home-manager/configs/hyprland/hosts/gardevoir.lua` inhibits idle (`idle_inhibit = "always"`) while
Steam games (`steam_app_*`) or `eden` are open so the display does not turn off during controller
play.

## Reduced motion portal

gardevoir exports the standard `org.freedesktop.appearance/reduced-motion` portal setting through a
GTK compatibility patch in `nixos/packages/portal-gtk.nix` and `nixos/packages/portal-gtk-reduced-motion.patch`,
selected by the host overlay. It maps the existing `org.gnome.desktop.interface/enable-animations`
preference (Home Manager host profile) to 0/1 and emits live changes; remove the patch when upstream
provides this mapping.

## Zed notification audio

The Home Manager host profile installs `pipewire/client.conf.d/90-zed-alsa.conf`.
It increases the ALSA buffer for the packaged Zed process so the agent completion
sound plays cleanly through the Scarlett 2i2 in Pro Audio mode. The rule is read
when Zed next opens its ALSA stream. To verify it, let an agent finish with Zed
in the background and check the Zed playback stream in `pw-top`.

## GC101 controller

gardevoir remaps the GC101 Controller 1.03 (`20bc:5656`, revision `0111`) HID button usages to
positional Linux gamepad codes via `services.udev.extraHwdb` in `nixos/hosts/gardevoir/default.nix`.
This applies outside Steam, including Firefox. After activation, reconnect the controller and
reconfigure any Steam custom input mapping if needed; joydev button indices may change. Axes are
unchanged.

The same host exports `SDL_GAMECONTROLLERCONFIG` for the GC101's normalized Linux layout: X/Y use
button indices 3/2, digital L2/R2 use 6/7, and guide/stick clicks use 10/11/12. This complements
hwdb for SDL applications; it does not override application-owned mappings. Log out and back in
after a system switch to propagate session variables.

## Remote Nix builder

`muk` offloads Nix builds to this host over Tailscale. The client settings live in
`nixos/hosts/muk/default.nix` (`nix.distributedBuilds`, `nix.settings.builders-use-substitutes`,
`nix.buildMachines`). The builder account and SSH policy live in
`nixos/hosts/gardevoir/default.nix`.

OpenSSH accepts public keys only and refuses root login. The firewall allows
`services.openssh.ports` only on the Tailscale interface, so TCP 22 stays closed on the LAN and the
public WAN. The system user `nix-builder` has a locked password, is outside `wheel`, and is a Nix
`trusted-users` entry so `ssh-ng` builds are accepted. Its home is `/var/lib/nix-builder`.

`muk` calls `ssh-ng://nix-builder@gardevoir` (MagicDNS) with the private key
`/etc/nix/builder_ed25519`, system `x86_64-linux`, and features `nixos-test`, `benchmark`,
`big-parallel`, and `kvm`. One remote job runs at a time. `builders-use-substitutes` makes
gardevoir fetch its own substitutes. `programs.ssh.extraConfig` on `muk` waits at most 5 seconds
for `gardevoir` and uses that private key only for the `nix-builder` login. When gardevoir is off,
Tailscale is down, or the private key is missing, SSH fails and Nix builds on `muk`.

The private key stays out of Git. Generate it on muk with an empty passphrase, because the Nix
daemon cannot type one:

```sh
sudo ssh-keygen -t ed25519 -N "" -f /etc/nix/builder_ed25519 -C "nix-builder@muk"
sudo chown root:root /etc/nix/builder_ed25519
sudo chmod 600 /etc/nix/builder_ed25519
```

Keep the key readable only by root. The Nix daemon uses it for distributed builds.
Treat access to the key as administrative access to gardevoir because Nix trusts the builder.

Install the matching public key in one of these places, then activate.

- In Bonsly: copy `/etc/nix/builder_ed25519.pub` to `nixos/hosts/gardevoir/builder-keys/` (one
  OpenSSH line per `.pub` file). Commit that file. Nix loads only `*.pub`. Git ignores every other
  name except `.gitkeep`. On gardevoir, run `update -s`.
- Only on gardevoir: run `update -s` first so the account exists, then install the line from the
  generated `.pub` file:

```sh
sudo install -d -m 700 -o nix-builder -g nix-builder /var/lib/nix-builder/.ssh
printf '%s\n' 'ssh-ed25519 AAAA... nix-builder@muk' | sudo tee /var/lib/nix-builder/.ssh/authorized_keys >/dev/null
sudo chown nix-builder:nix-builder /var/lib/nix-builder/.ssh/authorized_keys
sudo chmod 600 /var/lib/nix-builder/.ssh/authorized_keys
```

On muk, run `update -s`. With gardevoir powered on and Tailscale up:

```sh
sudo nix store ping --store ssh-ng://nix-builder@gardevoir
```

Running the ping as root uses the same identity and known hosts file as the Nix daemon.
The first connection records gardevoir's host key in `/root/.ssh/known_hosts`
(`StrictHostKeyChecking accept-new`). A later host-key change is rejected.
