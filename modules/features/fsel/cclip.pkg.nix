{
  lib,
  stdenv,
  sqlite,
  wayland,
  wayland-scanner,
  fetchgit,
  meson,
  ninja,
  git,
  xxhash,
  cmake,
  nix-update-script,
  pkg-config,
  ...
}:

stdenv.mkDerivation rec {
  pname = "cclip";
  version = "3.3.2";

  src = fetchgit {
    url = "https://github.com/heather7283/cclip.git";
    rev = "55521a83278f4a1c1bf96b6b25bf543c8350d4c3";
    branchName = "main";
    leaveDotGit = false;
    sha256 = "sha256-tUS6EGXSbd46lcDO2/GXxJv9ym3QaCt0k7ufnyvXH1Q=";

  };

  nativeBuildInputs = [
    meson
    cmake
    git
    ninja # Meson often uses Ninja as its backend
    pkg-config
    wayland-scanner
  ];

  buildInputs = [
    sqlite
    wayland
    xxhash
  ];

  passthru.updateScript = nix-update-script { extraArgs = [ "--version=branch" ]; };

  meta = {
    description = "cclip clipboard history";
    homepage = "https://github.com/heather7283/cclip";
    license = lib.licenses.mit;
    mainProgram = "cclip";
    platforms = lib.platforms.linux;
  };
}
