{
  lib,
  stdenv,
  fetchurl,
  nix-update-script,
}:

let
  platform =
    {
      aarch64-darwin = "darwin-arm64";
      x86_64-darwin = "darwin-x64";
      aarch64-linux = "linux-arm64";
      x86_64-linux = "linux-x64";
    }
    .${stdenv.hostPlatform.system} or (throw "ntn: unsupported platform ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation (finalAttrs: {
  pname = "ntn";
  version = "0.23.36";

  src = fetchurl {
    url = "https://registry.npmjs.org/ntn/-/ntn-${finalAttrs.version}.tgz";
    hash = "sha256-ps1YCh+utVkgj2crvb+u8bYb8E8B0d2X3QEKNKSZ1Co=";
  };

  sourceRoot = "package";

  dontBuild = true;
  dontStrip = true;
  dontPatchELF = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 dist/ntn-${platform}/ntn $out/bin/ntn

    runHook postInstall
  '';

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Notion CLI";
    homepage = "https://ntn.dev";
    license = lib.licenses.mit;
    mainProgram = "ntn";
    platforms = [
      "aarch64-darwin"
      "x86_64-darwin"
      "aarch64-linux"
      "x86_64-linux"
    ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
