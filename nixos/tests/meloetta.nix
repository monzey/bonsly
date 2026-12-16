{ pkgs, ... }:

let
  fakeMeloetta = pkgs.writeShellScriptBin "meloetta" ''
    set -eu

    [[ "$(id -un)" == meloetta ]]
    [[ "$(id -gn)" == meloetta ]]
    [[ "$MELOETTA_GITHUB_TOKEN" == vm-tracker-fixture ]]
    [[ "$MELOETTA_GITHUB_PUBLISH_TOKEN" == vm-publish-fixture ]]
    [[ ! -v CREDENTIALS_DIRECTORY ]]
    command -v git >/dev/null
    command -v meloetta-test-agent >/dev/null

    # Workspace roots are bind mounts of the persistent state directories.
    for root in /tmp/workspaces-bonsly /tmp/workspaces-readonly; do
      touch "$root/seen"
    done
    printf '%s\n' "$PWD" "$HOME" "$@" > /tmp/workspaces-bonsly/invocation.tmp
    mv /tmp/workspaces-bonsly/invocation.tmp /tmp/workspaces-bonsly/invocation
    exec sleep infinity
  '';
in
{
  name = "bonsly-meloetta";
  requiredFeatures.kvm = false;
  defaults.system.stateVersion = "26.05";

  nodes.machine = {
    imports = [ ../modules/meloetta.nix ];

    systemd.tmpfiles.rules = [
      "d /srv/meloetta 0755 root root -"
      "d /run/meloetta-fixtures 0700 root root -"
      "f /run/meloetta-fixtures/tracker 0600 root root - vm-tracker-fixture"
      "f /run/meloetta-fixtures/publish 0600 root root - vm-publish-fixture"
    ];

    services.meloetta = {
      enable = true;
      package = fakeMeloetta;
      runtimePackages = [ (pkgs.writeShellScriptBin "meloetta-test-agent" "exit 1") ];
      workingDirectory = "/srv/meloetta";
      trackerTokenFile = "/run/meloetta-fixtures/tracker";
      publishTokenFile = "/run/meloetta-fixtures/publish";
      port = 8080;
      maxConcurrentAgents = 2;
      workflows = {
        bonsly = {
          workflowFile = "/etc/meloetta/bonsly workflow.md";
          workspaceRoot = "/tmp/workspaces-bonsly";
        };
        readonly = {
          workflowFile = "/etc/meloetta/readonly.md";
          workspaceRoot = "/tmp/workspaces-readonly";
        };
      };
    };
  };

  testScript = ''
    machine.start(allow_reboot=True)
    state = "/var/lib/meloetta/workflows"

    with subtest("One process runs every workflow with shared settings"):
        machine.wait_for_unit("meloetta.service")
        machine.wait_for_file(f"{state}/bonsly/invocation")
        invocation = machine.succeed(f"cat {state}/bonsly/invocation").splitlines()
        assert invocation == [
            "/srv/meloetta", "/var/lib/meloetta",
            "--workflow", "/etc/meloetta/bonsly workflow.md",
            "--workflow", "/etc/meloetta/readonly.md",
            "--port", "8080", "--max-concurrent-agents", "2",
        ], invocation
        for name in ("bonsly", "readonly"):
            machine.succeed(f"test -f {state}/{name}/seen")
            machine.succeed(f"stat -c '%U:%G %a' {state}/{name} | grep -Fx 'meloetta:meloetta 700'")
        machine.succeed(f"rm {state}/bonsly/invocation")
        journal = machine.succeed("journalctl -u meloetta.service -o cat")
        assert "vm-tracker-fixture" not in journal and "vm-publish-fixture" not in journal, journal

    with subtest("Workspaces survive a reboot"):
        machine.succeed(f"sudo -u meloetta touch {state}/readonly/persisted")
        machine.reboot()
        machine.wait_for_unit("meloetta.service")
        machine.wait_for_file(f"{state}/bonsly/invocation")
        machine.succeed(f"test -f {state}/readonly/persisted")
  '';
}
