{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.nixos.sudo-approval;
  pam = config.security.pam.services.sudo.rules;

  # Vendored unchanged from godkjenn/host/godkjenn_client.py.
  client = pkgs.writeTextDir "godkjenn_client.py" (builtins.readFile ./godkjenn_client.py);
  helper = pkgs.writers.writePython3 "sudo-approval" {
    flakeIgnore = [ "E501" ];
  } (builtins.readFile ./sudo-approval.py);

  # Only token paths are recorded here; the tokens stay in their files.
  helperConfig = pkgs.writeText "sudo-approval.json" (
    builtins.toJSON (
      {
        inherit (cfg) backend timeout;
        inherit (cfg.agents) processNames environmentVariables;
        hostname = config.networking.hostName;
      }
      // (
        if cfg.backend == "ntfy" then
          cfg.ntfy // { inherit (cfg) priority; }
        else
          {
            inherit (cfg.godkjenn) url publicKey hostTokenFile;
            clientPath = "${client}";
          }
      )
    )
  );

  # seteuid keeps the helper out of reach of the invoking user, who could
  # otherwise ptrace it and read the backend tokens.
  pamExecArgs = [
    "quiet"
    "seteuid"
    "${helper}"
    "${helperConfig}"
  ];
in
{
  options.modules.nixos.sudo-approval = {
    enable = lib.mkEnableOption ''
      phone approval through ntfy or godkjenn for sudo calls made by coding agents.
      Agents skip the password but every sudo invocation, including one with a
      cached timestamp, waits for an Approve or Deny tap. Other callers keep
      regular password authentication. Detection relies on the caller's
      environment and process ancestry, so it protects against accidents rather
      than an agent that deliberately hides its origin
    '';

    backend = lib.mkOption {
      type = lib.types.enum [
        "ntfy"
        "godkjenn"
      ];
      default = "ntfy";
      description = ''
        Phone approval service. Only the selected service needs configuration.
        godkjenn shows the whole command and never truncates it, so a command
        too long for one notification (roughly 1.8 kB) is denied.
      '';
    };

    timeout = lib.mkOption {
      type = lib.types.ints.positive;
      default = 120;
      description = "Seconds to wait for a decision before denying.";
    };

    priority = lib.mkOption {
      type = lib.types.ints.between 1 5;
      default = 4;
      description = "ntfy priority of approval requests.";
    };

    noninteractiveAuth = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether `sudo -n` still runs PAM authentication. Agents commonly pass
        `-n`; password prompts still fail under it, so humans are unaffected.
      '';
    };

    securePath = lib.mkOption {
      type = lib.types.nullOr (lib.types.listOf lib.types.str);
      default = [
        "/run/wrappers/bin"
        "/run/current-system/sw/bin"
        "/nix/var/nix/profiles/default/bin"
      ]
      ++ map (user: "/etc/profiles/per-user/${user.name}/bin") (
        lib.filter (user: user.isNormalUser) (lib.attrValues config.users.users)
      );
      defaultText = lib.literalMD "the system profile, the setuid wrappers and every normal user's system-managed profile";
      description = ''
        Directories sudo searches for commands, and the PATH it gives them. The
        approval shows the command as typed, so without this an agent could
        put a directory it controls first in PATH and have an approved
        `sudo ls` run its own `ls`. Every entry must be writable only by root.
        Commands elsewhere, such as in ~/.nix-profile, need their full path.
        Null keeps sudo's default of searching the caller's PATH.
      '';
    };

    credentialCache = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether sudo keeps its credential timestamp. An approved agent call
        would leave one behind, and a later call from the same session that no
        longer looks like an agent would then run without a password or an
        approval. Without the cache every sudo call authenticates again, so
        people type their password each time.
      '';
    };

    ntfy = {
      url = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "https://ntfy.example.com";
        description = "Base URL of the ntfy server, without a topic.";
      };

      requestTopic = lib.mkOption {
        type = lib.types.str;
        default = "sudo-approval";
        description = ''
          Topic that receives approval requests. Only the approving device
          should be able to read it, because requests embed the reply token.
        '';
      };

      replyTopic = lib.mkOption {
        type = lib.types.str;
        default = "sudo-approval-reply";
        description = "Topic that receives Approve and Deny replies.";
      };

      hostTokenFile = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
        description = ''
          Root-only file with an ntfy access token that may write the
          request topic and read the reply topic.
        '';
      };

      replyTokenFile = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
        description = ''
          Root-only file with an ntfy access token that may only write the
          reply topic. It is embedded in the notification's action buttons.
        '';
      };
    };

    godkjenn = {
      url = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "HTTPS base URL of the godkjenn broker (HTTP allowed on loopback).";
      };
      hostTokenFile = lib.mkOption {
        type = lib.types.nullOr (
          lib.types.pathWith {
            absolute = true;
            inStore = false;
          }
        );
        default = null;
        description = "Absolute path to a root-only file containing the broker host token.";
      };
      publicKey = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Pinned base64 uncompressed P-256 public key copied from the phone app.";
      };
    };

    agents = {
      processNames = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "claude"
          "codex"
          "opencode"
          "pi"
        ];
        description = ''
          Process names that mark an agent when found among the ancestors of
          sudo. Names are compared after removing Nix `.<name>-wrapped`
          decoration from comm, executable, and argv[0].
        '';
      };

      environmentVariables = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "CLAUDECODE"
          "PI_CODING_AGENT_DIR"
        ];
        description = "Environment variables whose presence in sudo's environment marks an agent.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.security.sudo.enable;
        message = "modules.nixos.sudo-approval requires security.sudo.enable";
      }
      {
        assertion =
          cfg.backend != "ntfy"
          || (
            cfg.ntfy.url != null
            && cfg.ntfy.url != ""
            && cfg.ntfy.hostTokenFile != null
            && cfg.ntfy.replyTokenFile != null
          );
        message = "sudo-approval requires ntfy.url, ntfy.hostTokenFile and ntfy.replyTokenFile";
      }
      {
        assertion =
          cfg.backend != "godkjenn"
          || (
            cfg.godkjenn.url != null
            && cfg.godkjenn.url != ""
            && cfg.godkjenn.hostTokenFile != null
            && cfg.godkjenn.publicKey != null
            && cfg.godkjenn.publicKey != ""
          );
        message = "sudo-approval requires godkjenn.url, godkjenn.hostTokenFile and godkjenn.publicKey";
      }
      {
        # The broker refuses requests that expire more than an hour ahead.
        assertion = cfg.backend != "godkjenn" || cfg.timeout <= 3600;
        message = "sudo-approval with the godkjenn backend requires timeout <= 3600";
      }
      {
        # The client refuses anything else at runtime, which denies every agent call.
        assertion =
          cfg.backend != "godkjenn"
          || cfg.godkjenn.url == null
          ||
            builtins.match "(https://.+|http://(localhost|127\\.0\\.0\\.1)(:[0-9]+)?(/.*)?)" cfg.godkjenn.url
            != null;
        message = "sudo-approval: godkjenn.url must be https://, or http:// on loopback";
      }
    ];

    security.sudo.extraConfig = lib.mkMerge [
      (lib.mkIf cfg.noninteractiveAuth "Defaults noninteractive_auth")
      (lib.mkIf (!cfg.credentialCache) "Defaults timestamp_timeout=0")
      (lib.mkIf (cfg.securePath != null) ''
        Defaults secure_path="${lib.concatStringsSep ":" cfg.securePath}"
      '')
    ];

    security.pam.services.sudo.rules = {
      # Lets agents skip the password; on any other result the regular stack runs.
      auth.sudo-approval = {
        order = pam.auth.unix.order - 10;
        control = "[success=done default=ignore]";
        modulePath = "${config.security.pam.package}/lib/security/pam_exec.so";
        args = pamExecArgs;
      };
      # sudo calls account management on every invocation, after any cached
      # timestamp check, so this is where agent calls are approved.
      account.sudo-approval = {
        order = pam.account.unix.order + 10;
        control = "required";
        modulePath = "${config.security.pam.package}/lib/security/pam_exec.so";
        args = pamExecArgs;
      };
    };
  };
}
