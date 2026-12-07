{ config, ... }:
let
  moduleFlake = config.nixModules.sourceFlake;
in
{
  # Rex terminal multiplexer (https://www.superlogical.com/rex). Upstream ships
  # prebuilt binaries plus NixOS and Home Manager modules; these exports import
  # them and pick defaults. Personal policy (which hosts run a long-lived
  # server, login-server accounts, Tailscale auth keys) belongs to consumers.
  flake.modules.homeManager.rex =
    { config, lib, ... }:
    {
      imports = [ moduleFlake.inputs.rex.homeModules.default ];

      # Client, xterm-rex terminfo and ~/.config/rex/init.lua. Without
      # services.rex, the first `rex` command over SSH starts an on-demand
      # server, so connecting to this machine works out of the box.
      programs.rex.enable = lib.mkDefault true;

      # The per-user TERM guard needs Home Manager's programs.ssh, which these
      # modules don't enable; upstream warns otherwise. On NixOS the `rex`
      # NixOS export installs the same guard system-wide instead.
      programs.rex.sshGuard = lib.mkDefault config.programs.ssh.enable;
    };

  # Upstream only installs the client and SSH guard when a server mode is on.
  # Rex's system modes (a shared server as the `rex` account, or a root login
  # server mapping principals to accounts) are host decisions; neither is
  # enabled here, but importing this still provides the client, its terminfo
  # (through the system profile) and the system-wide SSH TERM guard.
  flake.modules.nixos.rex =
    { config, lib, ... }:
    let
      cfg = config.services.rex;
    in
    {
      imports = [ moduleFlake.inputs.rex.nixosModules.default ];

      config = lib.mkIf (!cfg.enable && !cfg.loginServer.enable) {
        environment.systemPackages = lib.optional cfg.installClient cfg.package;
        programs.ssh.extraConfig = lib.mkAfter ''
          Include ${cfg.package}/share/rex/ssh_config.d/50-rex.conf
        '';
      };
    };

  # Export groups evaluated together by this flake's module checks.
  nixModules.checkCompositions.homeManager.workstation = [ "rex" ];
  nixModules.checkCompositions.nixos."laptop-kanata" = [ "rex" ];
}
