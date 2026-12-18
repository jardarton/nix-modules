{
  lib,
  rustPlatform,
  fetchCrate,
  nix-update-script,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "cargo-fframes";
  version = "1.5.0";

  # The published generator has its own lockfile, independent of the renderer.
  src = fetchCrate {
    inherit (finalAttrs) pname version;
    hash = "sha256-xZrXASXEJDACcciNbrB9HGno0oG/mJZa/HrgLEmZN+Y=";
  };

  cargoHash = "sha256-Q3UQIUlFVS2OAz0tu4k/H4qZNvSZh9xotN7U0/der/Q=";

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/cargo-fframes" new smoke --yes
    test -s smoke/src/main.rs
    runHook postInstallCheck
  '';

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Create Rust video projects with FFRames";
    homepage = "https://github.com/dmtrKovalenko/fframes";
    license = lib.licenses.mit;
    mainProgram = "cargo-fframes";
  };
})
