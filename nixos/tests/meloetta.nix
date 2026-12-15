{ pkgs, ... }:

let
  fakeMeloetta = pkgs.writeShellScriptBin "meloetta" ''
    set -eu

    [[ "$(id -un)" == meloetta ]]
    [[ "$(id -gn)" == meloetta ]]
    [[ "$MELOETTA_GITHUB_TOKEN" == vm-tracker-fixture ]]
    case "$MELOETTA_WORKSPACE_ROOT" in
      */bonsly) [[ "$MELOETTA_GITHUB_PUBLISH_TOKEN" == vm-publish-fixture ]] ;;
      */readonly) [[ ! -v MELOETTA_GITHUB_PUBLISH_TOKEN ]] ;;
      *) exit 1 ;;
    esac
    command -v git >/dev/null
    command -v meloetta-test-agent >/dev/null

    printf '%s\n' "$PWD" "$HOME" "$STATE_DIRECTORY" "$MELOETTA_WORKSPACE_ROOT" "$@" \
      > "$STATE_DIRECTORY/invocation.tmp"
    mv "$STATE_DIRECTORY/invocation.tmp" "$STATE_DIRECTORY/invocation"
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
      "d /srv/meloetta/repos/bonsly 0755 root root -"
      "d /srv/meloetta/repos/readonly 0755 root root -"
      "d /run/meloetta-fixtures 0700 root root -"
      "f /run/meloetta-fixtures/tracker 0600 root root - vm-tracker-fixture"
      "f /run/meloetta-fixtures/publish 0600 root root - vm-publish-fixture"
    ];
    environment.etc."meloetta/bonsly workflow.md".text = "VM workflow fixture";
    environment.etc."meloetta/readonly.md".text = "VM workflow fixture";

    services.meloetta = {
      enable = true;
      package = fakeMeloetta;
      runtimePackages = [ (pkgs.writeShellScriptBin "meloetta-test-agent" "exit 1") ];
      workflows = {
        bonsly = {
          workingDirectory = "/srv/meloetta";
          workflowFile = "/etc/meloetta/bonsly workflow.md";
          trackerTokenFile = "/run/meloetta-fixtures/tracker";
          publishTokenFile = "/run/meloetta-fixtures/publish";
          port = 8080;
        };
        readonly = {
          workingDirectory = "/srv/meloetta/repos/readonly";
          workflowFile = "/etc/meloetta/readonly.md";
          trackerTokenFile = "/run/meloetta-fixtures/tracker";
        };
      };
    };
  };

  testScript = ''
    machine.start(allow_reboot=True)

    with subtest("Each configured workflow starts with its own arguments and state"):
        for name, cwd, args in (
            ("bonsly", "/srv/meloetta", ["--workflow", "/etc/meloetta/bonsly workflow.md", "--port", "8080"]),
            ("readonly", "/srv/meloetta/repos/readonly", ["--workflow", "/etc/meloetta/readonly.md"]),
        ):
            unit = f"meloetta-{name}.service"
            state = f"/var/lib/meloetta/workflows/{name}"
            machine.wait_for_unit(unit)
            machine.wait_for_file(f"{state}/invocation")
            invocation = machine.succeed(f"cat {state}/invocation").splitlines()
            assert invocation == [cwd, "/var/lib/meloetta", state, state, *args], invocation
            machine.succeed(f"stat -c '%U:%G %a' {state} | grep -Fx 'meloetta:meloetta 700'")
            machine.succeed(f"sudo -u meloetta touch {state}/persisted")
            machine.succeed(f"rm {state}/invocation")
            journal = machine.succeed(f"journalctl -u {unit} -o cat")
            assert "vm-tracker-fixture" not in journal and "vm-publish-fixture" not in journal, journal

    with subtest("Workspaces and state survive a reboot"):
        machine.reboot()
        for name in ("bonsly", "readonly"):
            machine.wait_for_unit(f"meloetta-{name}.service")
            state = f"/var/lib/meloetta/workflows/{name}"
            machine.wait_for_file(f"{state}/invocation")
            machine.succeed(f"test -f {state}/persisted")
  '';
}
