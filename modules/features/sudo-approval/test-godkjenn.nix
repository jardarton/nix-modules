{ sudoApprovalModule }:
{ pkgs, ... }:
let
  python = pkgs.python3.withPackages (p: [ p.cryptography ]);
in
{
  name = "sudo-approval-godkjenn";
  nodes.machine = {
    imports = [ sudoApprovalModule ];
    systemd.services.broker = {
      wantedBy = [ "multi-user.target" ];
      serviceConfig.ExecStart = "${python}/bin/python3 ${./test-broker.py}";
    };
    environment.etc."host-token" = {
      text = "test-token";
      mode = "0400";
    };
    modules.nixos.sudo-approval = {
      enable = true;
      backend = "godkjenn";
      timeout = 6;
      godkjenn = {
        url = "http://localhost:8787";
        hostTokenFile = "/etc/host-token";
        # Test key derived from scalar 1 in test-broker.py (P-256 generator).
        publicKey = "BGsX0fLhLEJH+Lzm5WOkQPJ3A32BLeszoPShOUXYmMKWT+NC4v4af5uO5+tKfA+eFivOM1drMV7Oy7ZAaDe/UfU=";
      };
    };
    users.users.alice = {
      isNormalUser = true;
      extraGroups = [ "wheel" ];
      password = "alice-password";
    };
  };

  testScript = ''
    import shlex

    machine.wait_for_unit("multi-user.target")
    machine.wait_for_open_port(8787)
    machine.fail("su - alice -c 'test -r /etc/host-token'")

    def run(command, success=False):
        machine.succeed("rm -f /run/request")
        invoke = machine.succeed if success else machine.fail
        invoke(f"su - alice -c {shlex.quote(command)} >>/tmp/result 2>&1")

    agent = "CLAUDECODE=1 sudo -n id -u"
    modes = (
        "approve", "deny", "wrong-key", "wrong-body", "wrong-id", "wrong-host",
        "swapped-decision", "timeout", "broker-error",
    )
    for mode in modes:
        with subtest(mode):
            machine.succeed(f"echo {mode} >/run/answer; rm -f /tmp/result")
            run(agent, mode == "approve")
            machine.succeed("grep -q '^sudo -n id -u' /run/request")
            expected = {"approve": "^0$", "timeout": "timed out", "broker-error": "timed out"}.get(mode, "denied from phone")
            machine.succeed(f"grep -q '{expected}' /tmp/result")

    with subtest("a validated session still requires approval"):
        machine.succeed("echo deny >/run/answer")
        run("echo alice-password | sudo -S -v && " + agent)
        machine.succeed("grep -q '^sudo -n id -u' /run/request")

    with subtest("an approved agent call leaves no ticket for a call that hides the agent"):
        machine.succeed("echo approve >/run/answer; rm -f /tmp/result")
        run(agent + " && sudo -n id -g")
        machine.succeed("grep -qx 0 /tmp/result && grep -q 'a password is required' /tmp/result")
        machine.succeed("test $(grep -cx 0 /tmp/result) -eq 1")

    with subtest("an approved command cannot be swapped through PATH"):
        machine.succeed("mkdir -p /tmp/evil && printf '#!/bin/sh\\necho swapped\\n' >/tmp/evil/id && chmod 755 /tmp/evil/id")
        machine.succeed("echo approve >/run/answer; rm -f /tmp/result")
        run("PATH=/tmp/evil:$PATH " + agent, True)
        machine.succeed("grep -qx 0 /tmp/result")
        machine.fail("grep -q swapped /tmp/result")

    with subtest("oversized command is denied before posting"):
        machine.succeed("echo approve >/run/answer")
        run("CLAUDECODE=1 sudo -n true " + "x" * 3000)
        machine.succeed("test ! -e /run/request && grep -q 'command too long to show on the phone, denied' /tmp/result")

    with subtest("humans keep password authentication"):
        run("echo alice-password | sudo -S true", True)
        machine.succeed("test ! -e /run/request")
        run("sudo -n true")
        machine.succeed("test ! -e /run/request")
  '';
}
