{
  config,
  lib,
  moduleWithSystem,
  ...
}:
{
  flake.modules.homeManager.agent-screens = moduleWithSystem (
    { config, ... }:
    { lib, pkgs, ... }:
    {
      imports = [ ./agent-screens/home.nix ];

      modules.home.agent-screens = {
        enable = lib.mkDefault pkgs.stdenv.hostPlatform.isLinux;
        package = lib.mkIf pkgs.stdenv.hostPlatform.isLinux (lib.mkDefault config.packages.agent-screens);
      };
    }
  );

  perSystem =
    { pkgs, ... }:
    lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      packages.agent-screens = pkgs.callPackage ./agent-screens/package.pkg.nix { };

      checks.agent-screens = pkgs.testers.runNixOSTest (
        import ./agent-screens/test.nix {
          homeManagerModule = config.nixModules.sourceFlake.inputs.home-manager.nixosModules.home-manager;
          agentScreensModule = config.flake.modules.homeManager.agent-screens;
        }
      );
    };

  # Export groups evaluated together by this flake's module checks.
  nixModules.checkCompositions.homeManager.workstation = [ "agent-screens" ];
}
