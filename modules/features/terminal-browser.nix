{
  perSystem =
    { pkgs, ... }:
    {
      packages.terminal-browser = pkgs.callPackage ./terminal-browser/package.pkg.nix { };
    };
}
