{
  perSystem =
    { pkgs, ... }:
    {
      packages.cargo-fframes = pkgs.callPackage ./fframes/package.pkg.nix { };
    };
}
