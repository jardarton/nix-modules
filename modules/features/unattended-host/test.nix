# Crashes a real kernel to check that the machine comes back by itself.
{ unattendedHostModule }:
{
  name = "unattended-host";

  nodes.machine = {
    imports = [ unattendedHostModule ];

    modules.nixos.unattended-host = {
      panicRebootDelay = 1;
      hardwareWatchdog.enable = true;
      batteryChargeLimit = 80;
    };

    virtualisation.qemu.options = [ "-device i6300esb" ];
    boot.kernelModules = [ "i6300esb" ];
  };

  testScript = ''
    machine.start(allow_reboot=True)
    machine.wait_for_unit("multi-user.target")

    with subtest("sleep is unavailable"):
        machine.fail("systemctl suspend")
        assert "masked" in machine.execute("systemctl is-enabled suspend.target")[1]

    with subtest("systemd uses the hardware watchdog"):
        machine.wait_until_succeeds("test $(cat /sys/class/watchdog/watchdog0/state) = active")
        machine.succeed("test $(cat /sys/class/watchdog/watchdog0/timeout) = 30")

    with subtest("udev accepts the battery rule"):
        machine.succeed("udevadm verify /etc/udev/rules.d/99-local.rules")

    with subtest("no notice without a crash"):
        machine.succeed("systemctl is-active kernel-crash-notice.service || test $(systemctl show -P Result kernel-crash-notice.service) = success")
        machine.fail("test -e /run/unattended-host/kernel-crash")

    def save_crash(kernel):
        # The VM has no persistent pstore, so place the log that systemd-pstore would save.
        machine.succeed(
            "mkdir -p /var/lib/systemd/pstore/1700000000/001",
            "printf 'Oops: general protection fault\\nCPU: 0 PID: 1 Comm: x Tainted: P O "
            + kernel
            + " #1-NixOS\\n' > /var/lib/systemd/pstore/1700000000/001/dmesg.txt",
            "systemctl restart kernel-crash-notice.service",
        )

    with subtest("crashes of other kernels are ignored"):
        save_crash("1.2.3")
        machine.fail("test -e /run/unattended-host/kernel-crash")

    with subtest("a crash of this kernel is reported"):
        save_crash(machine.succeed("uname -r").strip())
        machine.succeed("grep 'general protection fault' /run/unattended-host/kernel-crash")
        machine.succeed("grep 'general protection fault' /run/issue.d/90-kernel-crash.issue")
        machine.succeed("script -qec 'bash -lc true' /dev/null | grep 'has crashed'")
        machine.fail("bash -lc true 2>&1 | grep 'has crashed'")

    with subtest("a kernel crash reboots the machine"):
        machine.succeed("sync")
        boot_id = machine.succeed("cat /proc/sys/kernel/random/boot_id")
        # Delayed, so the shell has answered before the kernel dies.
        machine.succeed("systemd-run --on-active=2 sh -c 'echo c > /proc/sysrq-trigger'")
        machine.connected = False
        machine.wait_for_unit("multi-user.target")
        assert machine.succeed("cat /proc/sys/kernel/random/boot_id") != boot_id
        machine.wait_until_succeeds("test -e /run/unattended-host/kernel-crash")
  '';
}
