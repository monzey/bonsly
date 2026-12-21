{ lib, pkgs, nodes, ... }:

let
  # Public test fixtures distributed with the pinned nixpkgs.
  inherit (import "${pkgs.path}/nixos/tests/ssh-keys.nix" pkgs)
    snakeOilEd25519PrivateKey
    snakeOilEd25519PublicKey
    snakeOilPrivateKey
    snakeOilPublicKey
    ;
  gardevoirIPv4 = nodes.gardevoir.networking.primaryIPAddress;
  mukIPv4 = nodes.muk.networking.primaryIPAddress;
  mukIPv6 = nodes.muk.networking.primaryIPv6Address;
  otherIPv4 = "192.168.1.99";
  otherIPv6 = nodes.gardevoir.networking.primaryIPv6Address;
  sshPort = 2222;
in
{
  name = "bonsly-server";
  requiredFeatures.kvm = false;
  defaults.system.stateVersion = "26.05";

  nodes.server = {
    imports = [ ../hosts/registeel ];
    bonsly.server = {
      adminAddresses = [ gardevoirIPv4 mukIPv4 mukIPv6 ];
      adminKeys = [ snakeOilEd25519PublicKey snakeOilPublicKey ];
    };
    services.openssh.ports = [ sshPort ];
    # Keep the module's root password lock instead of the test harness's empty password.
    users.users.root.hashedPasswordFile = null;
    users.users.root.openssh.authorizedKeys.keys = [ snakeOilEd25519PublicKey ];

    # Give the trial a distinct system closure without changing access policy.
    specialisation.trial.configuration.environment.etc."bonsly-trial".text = "trial\n";

    specialisation.tailnet.configuration.bonsly.server.adminAddresses = lib.mkForce [ ];

    # A listening port makes the negative firewall check independent of the service.
    systemd.services.application-probe = {
      wantedBy = [ "multi-user.target" ];
      serviceConfig.ExecStart = "${pkgs.socat}/bin/socat TCP4-LISTEN:8080,reuseaddr,fork EXEC:${pkgs.coreutils}/bin/true";
    };
  };

  nodes.gardevoir = {
    networking.interfaces.eth1.ipv4.addresses = [
      { address = otherIPv4; prefixLength = 24; }
    ];
  };
  nodes.muk = { };

  testScript = ''
    server.start(allow_reboot=True)
    gardevoir.start()
    muk.start()
    server.wait_for_unit("multi-user.target")
    server.wait_for_unit("nftables.service")
    server.wait_for_unit("sshd.service")
    server.wait_for_unit("tailscaled.service")
    gardevoir.wait_for_unit("multi-user.target")
    muk.wait_for_unit("multi-user.target")

    def ssh_command(family, source):
        return (
            # Keep SSH from reading the test driver shell's next command.
            f"ssh -n -{family} -b {source} -p ${toString sshPort} "
            "-F /dev/null -o BatchMode=yes -o ConnectTimeout=5 "
            "-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "
            "-o IdentitiesOnly=yes -i /tmp/admin-key"
        )

    gardevoir_ssh = ssh_command(4, "${gardevoirIPv4}")

    with subtest("The server boots with the registeel hostname"):
        server.succeed("grep -Fx registeel /proc/sys/kernel/hostname")

    with subtest("Both clients reach admin SSH with their own key and can use sudo"):
        gardevoir.succeed("install -m 0600 ${snakeOilEd25519PrivateKey} /tmp/admin-key")
        muk.succeed("install -m 0600 ${snakeOilPrivateKey} /tmp/admin-key")
        for client, ssh in (
            (gardevoir, gardevoir_ssh),
            (muk, ssh_command(4, "${mukIPv4}")),
            (muk, ssh_command(6, "${mukIPv6}")),
        ):
            identity = client.wait_until_succeeds(
                f"{ssh} admin@registeel 'id -un && sudo -n id -u'", timeout=60
            )
            assert identity.splitlines() == ["admin", "0"], identity

    with subtest("Root and password logins are disabled"):
        for setting in (
            "permitrootlogin no",
            "passwordauthentication no",
            "kbdinteractiveauthentication no",
            "authenticationmethods publickey",
        ):
            server.succeed(f"sshd -T | grep -Fx '{setting}'")
        gardevoir.fail(f"{gardevoir_ssh} root@registeel true")
        gardevoir.fail(f"{gardevoir_ssh} -o PubkeyAuthentication=no admin@registeel true")
        for user in ("admin", "root"):
            server.succeed(f"passwd -S {user} | cut -d ' ' -f 2 | grep -Fx L")

    with subtest("Tailscale daemon runs and nftables allows SSH on tailscale0"):
        ruleset = server.succeed("nft list ruleset")
        assert (
            'iifname "tailscale0" tcp dport ${toString sshPort} accept' in ruleset
            or 'iifname "tailscale0" tcp dport { ${toString sshPort} } accept' in ruleset
        ), ruleset

    with subtest("Other sources and application ports are blocked"):
        for family, source in ((4, "${otherIPv4}"), (6, "${otherIPv6}")):
            gardevoir.succeed(f"ping -{family} -c 1 -W 3 -I {source} registeel")
            gardevoir.fail(f"nc -{family} -z -w 3 -s {source} registeel ${toString sshPort}")
        server.wait_for_open_port(8080, "127.0.0.1")
        gardevoir.fail("nc -4 -z -w 3 -s ${gardevoirIPv4} registeel 8080")

    with subtest("Trial activation keeps SSH access and the original boot configuration"):
        booted = server.succeed("readlink -f /run/booted-system").strip()
        profile = server.succeed("readlink -f /nix/var/nix/profiles/system || true")
        trial = f"{booted}/specialisation/trial/bin/switch-to-configuration test"
        gardevoir.succeed(f"{gardevoir_ssh} admin@registeel 'sudo -n {trial}'")
        gardevoir.succeed(f"{gardevoir_ssh} admin@registeel 'grep -Fx trial /etc/bonsly-trial && sudo -n true'")
        assert server.succeed("readlink -f /nix/var/nix/profiles/system || true") == profile

        gardevoir.succeed(f"{gardevoir_ssh} admin@registeel 'sudo -n {booted}/bin/switch-to-configuration test'")
        gardevoir.succeed(f"{gardevoir_ssh} admin@registeel 'test ! -e /etc/bonsly-trial && sudo -n true'")

        gardevoir.succeed(f"{gardevoir_ssh} admin@registeel 'sudo -n {trial}'")
        boot_id = server.succeed("cat /proc/sys/kernel/random/boot_id")
        server.reboot()
        server.wait_for_unit("nftables.service")
        server.wait_for_unit("sshd.service")
        gardevoir.wait_until_succeeds(f"{gardevoir_ssh} admin@registeel 'test ! -e /etc/bonsly-trial && sudo -n true'")
        assert server.succeed("cat /proc/sys/kernel/random/boot_id") != boot_id
        assert server.succeed("readlink -f /run/current-system").strip() == booted

    with subtest("Tailscale-only deployment closes direct SSH from both clients"):
        server.succeed(f"{booted}/specialisation/tailnet/bin/switch-to-configuration test")
        server.wait_for_unit("sshd.service")
        ruleset = server.succeed("nft list ruleset")
        assert 'iifname "tailscale0" tcp dport' in ruleset, ruleset
        for client, source in ((gardevoir, "${gardevoirIPv4}"), (muk, "${mukIPv4}")):
            client.fail(f"nc -4 -z -w 3 -s {source} registeel ${toString sshPort}")
  '';
}
