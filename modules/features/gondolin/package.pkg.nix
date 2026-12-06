{
  lib,
  buildNpmPackage,
  fetchFromGitHub,
  jq,
  nodejs_24,
}:

buildNpmPackage rec {
  pname = "gondolin";
  version = "0.14.0";

  src = fetchFromGitHub {
    owner = "earendil-works";
    repo = "gondolin";
    tag = "v${version}";
    hash = "sha256-sOEHON0LkUtrZQSIyZJ8sxqGK7VxxRIqdy3uh/VD1p8=";
  };

  sourceRoot = "${src.name}/host";

  nodejs = nodejs_24;
  npmDepsHash = "sha256-BABX7mYRYf1uS5z7jFNUzwaLIpD5/tEQJwNvgbAt+SQ=";

  # Upstream uses a pnpm workspace. The local npm lock covers the host CLI,
  # which uses QEMU without the optional libkrun runners.
  postPatch = ''
    cp ${./package-lock.json} package-lock.json
    ${lib.getExe jq} 'del(.optionalDependencies)' package.json > package.json.tmp
    mv package.json.tmp package.json
  '';

  npmBuildScript = "build";

  meta = {
    description = "Alpine Linux sandbox for running untrusted code with controlled filesystem and network access";
    homepage = "https://github.com/earendil-works/gondolin";
    license = lib.licenses.asl20;
    mainProgram = "gondolin";
    platforms = lib.platforms.unix;
  };
}
