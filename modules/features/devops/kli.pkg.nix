{
  lib,
  buildGoModule,
  fetchFromGitHub,
  nix-update-script,
}:

buildGoModule rec {
  pname = "kli";
  version = "0.14.0";

  src = fetchFromGitHub {
    owner = "bjarneo";
    repo = "ku";
    rev = "v${version}";
    hash = "sha256-BQf+G0njcRlzvAJiyVfbuyTXAYgmbDlH7+3/lnP/eMA=";
  };

  vendorHash = "sha256-x7O2/uKnIIFDr8WK0ej3FJiIGxN5Fq5Czqrv4OJ5A44=";

  ldflags = [
    "-s"
    "-w"
    "-X main.version=${version}"
  ];

  postInstall = ''
    ln -s ku "$out/bin/kli"
  '';

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Terminal UI for Kubernetes";
    homepage = "https://github.com/bjarneo/ku";
    license = lib.licenses.mit;
    mainProgram = "kli";
    platforms = lib.platforms.unix;
  };
}
