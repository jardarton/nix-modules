{
  lib,
  rustPlatform,
  stdenv,
  dejavu_fonts,
  git,
  libgit2,
  neovim,
  pkg-config,
  procps,
  util-linux,
  src,
}:
rustPlatform.buildRustPackage {
  pname = "herdr-plugin-nvim";
  version = "1.3.1";
  inherit src;
  cargoLock.lockFile = src + "/Cargo.lock";
  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ libgit2 ];
  env.CARGO_PROFILE_RELEASE_LTO = "thin";

  # The renderer's Linux font scan does not consult fontconfig.
  postPatch = lib.optionalString stdenv.hostPlatform.isLinux ''
    substituteInPlace src/app/mermaid.rs \
      --replace-fail '.with_system_fonts(true)' \
        '.with_system_fonts(true).with_font_dir("${dejavu_fonts}/share/fonts/truetype")'
  '';

  # The daemon tests drive real nvim daemons and inspect them with ps. They
  # kill process groups with `kill -- -<pgid>`, which procps's kill rejects, so
  # util-linux's kill must come first on PATH.
  nativeCheckInputs = [
    git
    neovim
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    util-linux
    procps
  ];
  # The picker integration test indexes tracked files; flake sources omit .git.
  preCheck = ''
    git init
    git add .
  '';

  postInstall = ''
    cp herdr-plugin.toml "$out/"
    cp -R herdr lua plugin doc "$out/"
  '';

  passthru.manifestFile = src + "/herdr-plugin.toml";

  meta = {
    description = "Full-height Neovim sidebar plugin for Herdr with agent annotations";
    homepage = "https://github.com/ChmaraX/herdr-nvim";
    license = lib.licenses.mit;
    mainProgram = "herdr-nvim";
    platforms = lib.platforms.unix;
  };
}
