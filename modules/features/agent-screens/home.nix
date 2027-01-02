{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkIf mkOption types;
  cfg = config.modules.home.agent-screens;
  package = cfg.package.override (
    { gpuSupport = cfg.gpu; } // lib.optionalAttrs (cfg.browser != null) { inherit (cfg) browser; }
  );
  agentShell = "${package}/share/agent-screens/agent-shell.sh";

  memoryLimit =
    args:
    mkOption (
      {
        type = types.nullOr types.str;
      }
      // args
    );

  # Claude Code loads plugins from its skills directory. This keeps the MCP
  # server and the hook declarative, without editing ~/.claude.json, which
  # Claude Code rewrites while it runs.
  claudePlugin =
    let
      json = name: value: pkgs.writeText name (builtins.toJSON value);
      # Claude Code sources CLAUDE_ENV_FILE before each shell command.
      hook = pkgs.writeShellScript "agent-screens-claude-hook" ''
        [ -n "''${CLAUDE_ENV_FILE:-}" ] || exit 0
        printf '%s\n' 'export AGENT_SCREENS_AGENT=claude' '. ${agentShell}' >> "$CLAUDE_ENV_FILE"
      '';
    in
    pkgs.linkFarm "agent-screens-claude-plugin" {
      ".claude-plugin/plugin.json" = json "plugin.json" {
        name = "agent-screens";
        description = "A private screen for each session, with screenshots, mouse and keyboard.";
        version = "1.0.0";
      };
      ".mcp.json" = json "mcp.json" {
        mcpServers.desktop.command = "${package}/bin/agent-screens-mcp";
      };
      "hooks/hooks.json" = json "hooks.json" {
        hooks.SessionStart = [
          {
            hooks = [
              {
                type = "command";
                command = "${hook}";
              }
            ];
          }
        ];
      };
    };
in
{
  options.modules.home.agent-screens = {
    enable = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether to give each coding agent session its own private X screen, which
        the agent controls over MCP and a person can watch over VNC. Linux only.
        The user needs lingering for screens to work while nobody is logged in.
      '';
    };

    package = mkOption {
      type = types.package;
      description = "The agent-screens package.";
    };

    browser = mkOption {
      type = types.nullOr types.package;
      default = null;
      example = lib.literalExpression "pkgs.chromium";
      description = ''
        Chromium-based browser that the agent's `open_url` tool starts. Null uses
        Google Chrome where it is available, and Chromium elsewhere.
      '';
    };

    gpu = mkOption {
      type = types.bool;
      default = false;
      example = true;
      description = ''
        Whether screens render on the first GPU render node, if there is one,
        instead of in software. This builds TigerVNC locally, because nixpkgs
        builds it without DRI3.
      '';
    };

    memoryMax = memoryLimit {
      default = "6G";
      description = "Memory limit of each screen and the apps started on it with the MCP tools.";
    };

    totalMemoryMax = memoryLimit {
      default = "25%";
      example = "10G";
      description = "Memory limit of all screens together.";
    };

    tailscale.enable = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether to forward the VNC port of each open screen (5911 and up) to the
        tailnet with `tailscale serve`. One password of 8 characters protects all
        screens. The user must be the Tailscale operator. Without this, VNC only
        listens on localhost, so watching needs an SSH tunnel.
      '';
    };

    claude.enable = mkOption {
      type = types.bool;
      default = true;
      description = "Whether to register the screens with Claude Code, as a user plugin.";
    };

    codexSettings = mkOption {
      type = types.attrsOf types.anything;
      readOnly = true;
      description = ''
        Codex settings that register the screens. Codex edits its own
        `~/.codex/config.toml`, so this module does not write it. Merge this into
        a configuration you manage, such as `/etc/codex/config.toml`.
      '';
    };
  };

  config = lib.mkMerge [
    {
      modules.home.agent-screens.codexSettings = {
        mcp_servers.desktop = {
          command = "${package}/bin/agent-screens-mcp";
          # The tools only reach the session's own screen, and `codex exec` cannot ask.
          default_tools_approval_mode = "approve";
        };
        # A snapshot can restore the old DISPLAY after the shell hook ran.
        features.shell_snapshot = false;
        shell_environment_policy.set = {
          AGENT_SCREENS_AGENT = "codex";
          BASH_ENV = agentShell;
        };
      };
    }

    (mkIf cfg.enable {
      assertions = [
        (lib.hm.assertions.assertPlatform "modules.home.agent-screens" pkgs lib.platforms.linux)
      ];

      home.packages = [ package ];

      systemd.user.services.agent-screens = {
        Unit = {
          Description = "Private screens for coding agents";
          # A restart closes every open screen, so a new version waits for the
          # next boot or `systemctl --user restart agent-screens`.
          X-SwitchMethod = "keep-old";
        };
        Service = {
          ExecStart = "${package}/bin/agent-screens daemon";
          Environment = [
            "AGENT_SCREENS_TAILSCALE=${if cfg.tailscale.enable then "1" else "0"}"
          ];
          Restart = "on-failure";
          RestartSec = 5;
        };
        Install.WantedBy = [ "default.target" ];
      };

      # Screen N runs in agent-screens-N.slice, which systemd nests in this slice.
      systemd.user.slices.agent-screens = {
        Unit.Description = "All agent screens";
        Slice = lib.optionalAttrs (cfg.totalMemoryMax != null) {
          MemoryMax = cfg.totalMemoryMax;
          MemorySwapMax = "1G";
        };
      };

      # A truncated name applies to every agent-screens-N.slice.
      xdg.configFile."systemd/user/agent-screens-.slice.d/memory.conf" = mkIf (cfg.memoryMax != null) {
        text = ''
          [Slice]
          MemoryMax=${cfg.memoryMax}
          MemorySwapMax=1G
        '';
      };

      home.file.".claude/skills/agent-screens" = mkIf cfg.claude.enable { source = claudePlugin; };

      # Codex runs commands in the login shell, and zsh ignores BASH_ENV.
      programs.zsh.envExtra = ''
        if [[ ''${AGENT_SCREENS_AGENT:-} == codex ]]; then
          . ${agentShell}
        fi
      '';
    })
  ];
}
