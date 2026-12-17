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

    environment.systemPackages = [ pkgs.git ];
    environment.etc.gitconfig.text = ''
      [safe]
        directory = *
    '';

    systemd.services.meloetta-source-fixture = {
      description = "Local Git origin for the Meloetta source sync";
      requiredBy = [ "meloetta.service" ];
      before = [ "meloetta.service" ];
      path = [ pkgs.git ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        if [ ! -d /var/lib/meloetta-origin/.git ]; then
          mkdir -p /var/lib/meloetta-origin
          git init -b master /var/lib/meloetta-origin
          git -C /var/lib/meloetta-origin config user.email fixture@example.com
          git -C /var/lib/meloetta-origin config user.name fixture
          printf '%s\n' workflow > /var/lib/meloetta-origin/WORKFLOW.md
          git -C /var/lib/meloetta-origin add WORKFLOW.md
          git -C /var/lib/meloetta-origin commit -m init
          chmod -R a+rX /var/lib/meloetta-origin
        fi
      '';
    };

    services.meloetta = {
      enable = true;
      package = fakeMeloetta;
      runtimePackages = [ (pkgs.writeShellScriptBin "meloetta-test-agent" "exit 1") ];
      workingDirectory = "/srv/meloetta";
      trackerTokenFile = "/run/meloetta-fixtures/tracker";
      publishTokenFile = "/run/meloetta-fixtures/publish";
      port = 8080;
      maxConcurrentAgents = 2;
      sources.bonsly = {
        url = "file:///var/lib/meloetta-origin";
        path = "/srv/source-bonsly";
        branch = "master";
      };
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
        machine.succeed("grep -Fx workflow /srv/source-bonsly/WORKFLOW.md")
        machine.succeed("stat -c '%U:%G' /srv/source-bonsly | grep -Fx 'meloetta:meloetta'")
        machine.succeed("printf '%s\n' followed > /var/lib/meloetta-origin/WORKFLOW.md")
        machine.succeed(
            "git -C /var/lib/meloetta-origin add WORKFLOW.md && git -C /var/lib/meloetta-origin commit -m follow"
        )
        machine.succeed("chmod -R a+rX /var/lib/meloetta-origin")
        machine.succeed("systemctl restart meloetta.service")
        machine.wait_for_file(f"{state}/bonsly/invocation")
        machine.succeed("grep -Fx followed /srv/source-bonsly/WORKFLOW.md")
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
