{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkDefault mkIf mkOption;
  cfg = config.modules.nixos.unattended-host;

  noticeFile = "/run/unattended-host/kernel-crash";
  issueFile = "/run/issue.d/90-kernel-crash.issue";

  crashNotice = pkgs.writeShellApplication {
    name = "kernel-crash-notice";
    runtimeInputs = with pkgs; [
      coreutils
      findutils
      gnugrep
      gnused
    ];
    text = ''
      kernel=$(uname -r)
      notice=${noticeFile}
      issue=${issueFile}
      rm -f "$notice" "$issue"

      # systemd-pstore stores each crash log under a directory named after its
      # time. Oopses name the kernel as "Not tainted 6.18.1" or
      # "Tainted: P O 6.18.1". Crashes of other kernels are ignored, so the
      # notice goes away after a kernel update.
      latest=""
      latest_time=0
      while IFS= read -r -d "" log; do
        grep -qE "ainted.* ''${kernel//./[.]} " "$log" || continue
        time=$(stat -c %Y "$log")
        if (( time >= latest_time )); then
          latest=$log
          latest_time=$time
        fi
      done < <(find /var/lib/systemd/pstore -name 'dmesg*.txt' -print0 2>/dev/null)

      [[ -n "$latest" ]] || exit 0

      reason=$(grep -m 1 -oE '(BUG:|Oops:|Kernel panic).*' "$latest" | cut -c1-120 || true)
      {
        echo "WARNING: the running kernel $kernel has crashed on this machine."
        echo "  Last crash: $(date -d "@$latest_time" '+%F %H:%M'): ''${reason:-unknown reason}"
        echo "  Log: $latest"
      } > "$notice"

      # agetty treats backslashes in issue files as escapes.
      mkdir -p "$(dirname "$issue")"
      sed 's/\\/\\\\/g' "$notice" > "$issue"
      cat "$notice" >&2
    '';
  };
in
{
  options.modules.nixos.unattended-host = {
    enable = lib.mkEnableOption "recovery and always-on settings for machines nobody sits at";

    preventSleep = mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to disable suspend and hibernation, and to ignore the laptop lid
        and the suspend and hibernate keys. The power button keeps working.
      '';
    };

    panicRebootDelay = mkOption {
      type = lib.types.nullOr lib.types.ints.positive;
      default = 10;
      example = 30;
      description = ''
        Seconds to wait before rebooting after a kernel panic. A kernel oops is
        treated as a panic too, because the system is unreliable afterwards.
        Null leaves the kernel's own behavior, which is to hang on a panic.
      '';
    };

    hardwareWatchdog = {
      enable = mkOption {
        type = lib.types.bool;
        default = false;
        example = true;
        description = ''
          Whether systemd should use the hardware watchdog, which resets the
          machine when systemd stops responding. Off by default because some
          machines have a broken watchdog that resets them during every boot.
        '';
      };

      runtimeTimeout = mkOption {
        type = lib.types.str;
        default = "30s";
        description = "Time without a response from systemd before the machine is reset.";
      };

      rebootTimeout = mkOption {
        type = lib.types.str;
        default = "2min";
        description = "Time a reboot may hang before the machine is reset.";
      };
    };

    crashNotice.enable = mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to show a warning on the console and in login shells when the
        running kernel has crashed on this machine before. It relies on crash
        logs saved by systemd-pstore, which needs firmware support.
      '';
    };

    batteryChargeLimit = mkOption {
      type = lib.types.nullOr (lib.types.ints.between 50 100);
      default = null;
      example = 80;
      description = ''
        Battery percentage at which charging stops, for laptops that are always
        plugged in. Null leaves the firmware setting alone, and batteries whose
        driver has no charge limit are skipped.
      '';
    };
  };

  config = mkIf cfg.enable (
    lib.mkMerge [
      (mkIf cfg.preventSleep {
        systemd.sleep.settings.Sleep = {
          AllowSuspend = mkDefault "no";
          AllowHibernation = mkDefault "no";
          AllowHybridSleep = mkDefault "no";
          AllowSuspendThenHibernate = mkDefault "no";
        };

        systemd.targets =
          lib.genAttrs
            [
              "sleep"
              "suspend"
              "hibernate"
              "hybrid-sleep"
              "suspend-then-hibernate"
            ]
            (_: {
              enable = mkDefault false;
            });

        services.logind.settings.Login = {
          HandleLidSwitch = mkDefault "ignore";
          HandleLidSwitchExternalPower = mkDefault "ignore";
          HandleLidSwitchDocked = mkDefault "ignore";
          HandleSuspendKey = mkDefault "ignore";
          HandleHibernateKey = mkDefault "ignore";
        };
      })

      (mkIf (cfg.panicRebootDelay != null) {
        boot.kernel.sysctl = {
          "kernel.panic" = mkDefault cfg.panicRebootDelay;
          "kernel.panic_on_oops" = mkDefault 1;
        };
      })

      (mkIf cfg.hardwareWatchdog.enable {
        systemd.settings.Manager = {
          RuntimeWatchdogSec = mkDefault cfg.hardwareWatchdog.runtimeTimeout;
          RebootWatchdogSec = mkDefault cfg.hardwareWatchdog.rebootTimeout;
        };
      })

      (mkIf cfg.crashNotice.enable {
        systemd.services.kernel-crash-notice = {
          description = "Warn when the running kernel has crashed before";
          wantedBy = [ "multi-user.target" ];
          after = [ "systemd-pstore.service" ];
          before = [ "getty.target" ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = lib.getExe crashNotice;
            RuntimeDirectory = "unattended-host";
            RuntimeDirectoryPreserve = true;
          };
        };

        # Only on a terminal, so scripted login shells stay quiet.
        environment.loginShellInit = ''
          if [ -t 2 ] && [ -r ${noticeFile} ]; then
            cat ${noticeFile} >&2
          fi
        '';
      })

      (mkIf (cfg.batteryChargeLimit != null) {
        # Some drivers add the attribute after the battery appears, so this also
        # matches change events. It writes only when the value differs.
        services.udev.extraRules =
          let
            attribute = "ATTR{charge_control_end_threshold}";
            limit = toString cfg.batteryChargeLimit;
          in
          ''
            ACTION!="remove", SUBSYSTEM=="power_supply", KERNEL=="BAT*", ${attribute}=="?*", ${attribute}!="${limit}", ${attribute}="${limit}"
          '';
      })
    ]
  );
}
