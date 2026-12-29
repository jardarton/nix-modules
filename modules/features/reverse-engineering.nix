{
  moduleWithSystem,
  ...
}:
{
  flake.modules.homeManager.reverse-engineering = moduleWithSystem (
    { config, ... }:
    { lib, pkgs, ... }:
    {
      imports = [ ./reverse-engineering/home.nix ];

      modules.home.reverse-engineering = {
        enable = lib.mkDefault true;
        hbcdumpPackage = lib.mkDefault config.packages.hbcdump;
        mitmproxyPackage = lib.mkDefault pkgs.mitmproxy;
        angrPackage = lib.mkDefault (
          config.packages.angr
            or (throw "The bundled angr package supports only x86_64-linux; set modules.home.reverse-engineering.angrPackage to enable dynamic analysis on this platform.")
        );
      };
    }
  );

  perSystem =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      python3 = pkgs.python3.override {
        packageOverrides = _final: prev: {
          pyvex = prev.pyvex.overridePythonAttrs (
            old:
            lib.optionalAttrs (old.version == "10.0.8") {
              # nixpkgs bumped the version but kept the 10.0.7 source hash, so
              # it builds the old code. The new name avoids reusing that source.
              src = pkgs.fetchFromGitHub {
                name = "pyvex-10.0.8-source";
                owner = "angr";
                repo = "pyvex";
                tag = "v10.0.8";
                fetchSubmodules = true;
                hash = "sha256-Ths+osivSyEYjd0oO364Rw8aLhTJjLJ9TPWuavUnE90=";
              };
              # This source sets its own version, which conflicts with the hook.
              nativeBuildInputs = lib.remove prev.pyprojectVersionPatchHook old.nativeBuildInputs;
            }
          );
        };
      };
      inherit (python3.pkgs) angr pycparser;
    in
    {
      packages = {
        hbcdump = pkgs.callPackage ./reverse-engineering/hbcdump.pkg.nix { };
      }
      // lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
        angr = angr.overridePythonAttrs (old: {
          # angr 10.0.7 predates the upstream fix for pycparser 3.12.
          patches =
            (old.patches or [ ])
            ++ lib.optional (angr.version == "10.0.7" && lib.versionAtLeast pycparser.version "3.12") (
              pkgs.fetchpatch2 {
                url = "https://github.com/angr/angr/commit/9411b1b87d077d6ab954b0f7e433dc8f466a4857.patch";
                includes = [ "angr/sim_type.py" ];
                hash = "sha256-vcjOK9K7M8OBsPzKmyzLjFN9igTNQi/8sl0yuIE6vNI=";
              }
            );
          # nixpkgs ships grpcio-tools 1.86, just past angr 10.0.8's build bound.
          # The bound keeps the generated protobuf code loadable, which the smoke
          # check covers by importing it.
          postPatch =
            (old.postPatch or "")
            + lib.optionalString (angr.version == "10.0.8") ''
              substituteInPlace pyproject.toml \
                --replace-fail '"grpcio-tools>=1.80,<1.86"' '"grpcio-tools>=1.80"'
            '';
        });
      };

      checks = lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
        angr-smoke =
          pkgs.runCommand "angr-smoke"
            {
              nativeBuildInputs = [ (python3.withPackages (_: [ config.packages.angr ])) ];
            }
            ''
              python ${./reverse-engineering/angr-smoke.py}
              touch "$out"
            '';
      };
    };

  # Export groups evaluated together by this flake's module checks.
  nixModules.checkCompositions.homeManager.workstation = [ "reverse-engineering" ];
}
