{ pkgs, nodes, ... }:

let
  # Public test fixture distributed with the pinned nixpkgs.
  inherit (import "${pkgs.path}/nixos/tests/ssh-keys.nix" pkgs)
    snakeOilEd25519PrivateKey
    snakeOilEd25519PublicKey
    ;
  adminAddress = nodes.client.networking.primaryIPAddress;
  otherAddress = "192.168.1.99";
  serverAddress = nodes.server.networking.primaryIPAddress;
in
{
  name = "bonsly-server";
  requiredFeatures.kvm = false;
  defaults.system.stateVersion = "26.05";

  nodes.server = {
    imports = [ ../hosts/registeel ];
    bonsly.server = {
      inherit adminAddress;
      adminKeys = [ snakeOilEd25519PublicKey ];
    };
    # Keep the module's root password lock instead of the test harness's empty password.
    users.users.root.hashedPasswordFile = null;
    users.users.root.openssh.authorizedKeys.keys = [ snakeOilEd25519PublicKey ];

    # Give the trial a distinct system closure without changing access policy.
    specialisation.trial.configuration.environment.etc."bonsly-trial".text = "trial\n";

    # A listening port makes the negative firewall check independent of the service.
    systemd.services.application-probe = {
      wantedBy = [ "multi-user.target" ];
      serviceConfig.ExecStart = "${pkgs.socat}/bin/socat TCP4-LISTEN:8080,reuseaddr,fork EXEC:${pkgs.coreutils}/bin/true";
    };
  };

  nodes.client = {
    networking.interfaces.eth1.ipv4.addresses = [
      { address = otherAddress; prefixLength = 24; }
    ];
  };

  testScript = ''
    server.start(allow_reboot=True)
    client.start()
    server.wait_for_unit("multi-user.target")
    server.wait_for_unit("nftables.service")
    server.wait_for_unit("sshd.service")
    client.wait_for_unit("multi-user.target")

    with subtest("The server boots with the registeel hostname"):
        server.succeed("grep -Fx registeel /proc/sys/kernel/hostname")

    with subtest("Administrative SSH uses the declared key and grants sudo"):
        client.wait_until_succeeds("nc -4 -z -w 3 -s ${adminAddress} ${serverAddress} 22")
        client.succeed("install -m 0600 ${snakeOilEd25519PrivateKey} /tmp/admin-key")
        ssh = (
            "ssh -4 -b ${adminAddress} -F /dev/null -o BatchMode=yes -o ConnectTimeout=5 "
            "-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "
            "-o IdentitiesOnly=yes -i /tmp/admin-key"
        )
        identity = client.succeed(f"{ssh} admin@registeel 'id -un && sudo -n id -u'")
        assert identity.splitlines() == ["admin", "0"], identity

    with subtest("Root and password logins are disabled"):
        for setting in (
            "permitrootlogin no",
            "passwordauthentication no",
            "kbdinteractiveauthentication no",
            "authenticationmethods publickey",
        ):
            server.succeed(f"sshd -T | grep -Fx '{setting}'")
        client.fail(f"{ssh} root@registeel true")
        client.fail(f"{ssh} -o PubkeyAuthentication=no admin@registeel true")
        for user in ("admin", "root"):
            server.succeed(f"passwd -S {user} | cut -d ' ' -f 2 | grep -Fx L")

    with subtest("Other sources and application ports are blocked"):
        client.succeed("ping -4 -c 1 -W 3 -I ${otherAddress} registeel")
        client.fail("nc -4 -z -w 3 -s ${otherAddress} registeel 22")
        client.succeed("ping -6 -c 1 -W 3 registeel")
        client.fail("nc -6 -z -w 3 registeel 22")
        server.wait_for_open_port(8080, "127.0.0.1")
        client.fail("nc -4 -z -w 3 -s ${adminAddress} registeel 8080")

    with subtest("Trial activation keeps SSH access and the original boot configuration"):
        booted = server.succeed("readlink -f /run/booted-system").strip()
        profile = server.succeed("readlink -f /nix/var/nix/profiles/system || true")
        trial = f"{booted}/specialisation/trial/bin/switch-to-configuration test"
        client.succeed(f"{ssh} admin@registeel 'sudo -n {trial}'")
        client.succeed(f"{ssh} admin@registeel 'grep -Fx trial /etc/bonsly-trial && sudo -n true'")
        assert server.succeed("readlink -f /nix/var/nix/profiles/system || true") == profile

        client.succeed(f"{ssh} admin@registeel 'sudo -n {booted}/bin/switch-to-configuration test'")
        client.succeed(f"{ssh} admin@registeel 'test ! -e /etc/bonsly-trial && sudo -n true'")

        client.succeed(f"{ssh} admin@registeel 'sudo -n {trial}'")
        boot_id = server.succeed("cat /proc/sys/kernel/random/boot_id")
        server.reboot()
        server.wait_for_unit("nftables.service")
        server.wait_for_unit("sshd.service")
        client.wait_until_succeeds(f"{ssh} admin@registeel 'test ! -e /etc/bonsly-trial && sudo -n true'")
        assert server.succeed("cat /proc/sys/kernel/random/boot_id") != boot_id
        assert server.succeed("readlink -f /run/current-system").strip() == booted
  '';
}
