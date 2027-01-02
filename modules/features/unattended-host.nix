{ config, lib, ... }:
{
  flake.modules.nixos.unattended-host = {
    imports = [ ./unattended-host/nixos.nix ];
    modules.nixos.unattended-host.enable = lib.mkDefault true;
  };

  perSystem =
    { lib, pkgs, ... }:
    {
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        unattended-host = pkgs.testers.runNixOSTest (
          import ./unattended-host/test.nix {
            unattendedHostModule = config.flake.modules.nixos.unattended-host;
          }
        );
      };
    };

  # Export groups evaluated together by this flake's module checks.
  nixModules.checkCompositions.nixos.server = [ "unattended-host" ];
}
