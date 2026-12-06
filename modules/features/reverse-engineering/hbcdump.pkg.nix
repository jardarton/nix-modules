{
  cmake,
  fetchFromGitHub,
  icu,
  lib,
  ninja,
  nix-update-script,
  python3,
  stdenv,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "hbcdump";
  version = "260318099.0.9";

  src = fetchFromGitHub {
    owner = "facebook";
    repo = "hermes";
    tag = "hermes-v${finalAttrs.version}";
    hash = "sha256-PbKWQ6P6WQKAyq0Ofe6Qi5VGGMM9ePNTWoE7KTdlDAs=";
  };

  buildInputs = [ icu ];

  nativeBuildInputs = [
    cmake
    ninja
    python3
  ];

  cmakeFlags = [
    (lib.cmakeBool "HERMES_BUILD_APPLE_FRAMEWORK" false)
    (lib.cmakeBool "HERMES_BUILD_SHARED_JSI" false)
    (lib.cmakeBool "HERMES_ENABLE_DEBUGGER" false)
    (lib.cmakeBool "HERMES_ENABLE_INTL" false)
    (lib.cmakeBool "HERMES_ENABLE_TEST_SUITE" false)
    (lib.cmakeBool "HERMES_ENABLE_TOOLS" true)
    (lib.cmakeBool "HERMES_ENABLE_UNICODE_REGEXP_PROPERTY_ESCAPES" false)
  ];

  buildPhase = ''
    runHook preBuild
    cmake --build . --target hbcdump
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 bin/hbcdump "$out/bin/hbcdump"
    runHook postInstall
  '';

  passthru.updateScript = nix-update-script {
    extraArgs = [
      "--version-regex"
      "hermes-v(.*)"
    ];
  };

  meta = {
    description = "Disassembler for Hermes bytecode files";
    homepage = "https://github.com/facebook/hermes";
    license = lib.licenses.mit;
    mainProgram = "hbcdump";
    platforms = lib.platforms.unix;
  };
})
