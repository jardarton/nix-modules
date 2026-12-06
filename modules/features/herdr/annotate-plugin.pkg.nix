{
  autoPatchelfHook,
  fetchurl,
  lib,
  src,
  stdenv,
  zlib,
}:
let
  version = "0.19.0";
  herdrAnnotateVersion = "0.2.4";
  plannotatorTuiVersion = "0.19.0";
  targets = {
    x86_64-linux = {
      name = "x86_64-unknown-linux-gnu";
      annotateHash = "sha256-ggpribpM1MTXhu2HWdrSDA01tZT1PNJ4vnu/8lx7EGI=";
      tuiHash = "sha256-0qgpFUvZ0dU35ug0wJRWPX0sPsA0l8MsTQU10GMc+3Q=";
    };
    aarch64-linux = {
      name = "aarch64-unknown-linux-gnu";
      annotateHash = "sha256-lgjyNTPZAKrKD25Uy07yO6xuj5fdiagIdKN9bBrr7Tg=";
      tuiHash = "sha256-ZW3DnchnZeGmlbtLI2AvXPyyUqHVf8WntpVOiaOzd8c=";
    };
    aarch64-darwin = {
      name = "aarch64-apple-darwin";
      annotateHash = "sha256-kSWnyd13H47ndzzZRoM1nlivfLjMZeZC5mNno9Ezpzc=";
      tuiHash = "sha256-EL6lrKqY4dU4s4B8K5WYhFBpQcQ8HnzVckjy8xw73do=";
    };
  };
  target =
    targets.${stdenv.hostPlatform.system}
      or (throw "herdr-annotate: unsupported system ${stdenv.hostPlatform.system}");
  plannotatorTui = fetchurl {
    url = "https://github.com/plannotator/plannotator-tui/releases/download/v${plannotatorTuiVersion}/plannotator-tui-${target.name}";
    hash = target.tuiHash;
  };
  herdrAnnotate = fetchurl {
    url = "https://github.com/plannotator/herdr-annotate/releases/download/rust-lite-v${herdrAnnotateVersion}/herdr-annotate-${target.name}";
    hash = target.annotateHash;
  };
in
stdenv.mkDerivation {
  pname = "herdr-plugin-annotate";
  inherit version src;

  dontBuild = true;
  dontStrip = true;
  nativeBuildInputs = lib.optional stdenv.hostPlatform.isLinux autoPatchelfHook;
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    stdenv.cc.cc.lib
    zlib
  ];

  installPhase = ''
    runHook preInstall

    mkdir -p "$out"
    cp -R . "$out/"
    chmod -R u+w "$out"
    install -Dm755 ${herdrAnnotate} "$out/bin/herdr-annotate.exe"
    printf %s ${lib.escapeShellArg herdrAnnotateVersion} > "$out/bin/herdr-annotate.version"
    install -Dm755 ${plannotatorTui} "$out/bin/plannotator-tui.exe"
    printf %s ${lib.escapeShellArg plannotatorTuiVersion} > "$out/bin/plannotator-tui.version"

    runHook postInstall
  '';

  passthru.manifestFile = src + "/herdr-plugin.toml";

  meta = {
    description = "Annotate terminal selections and documents inside Herdr";
    homepage = "https://github.com/plannotator/herdr-annotate";
    license = lib.licenses.mit;
    platforms = builtins.attrNames targets;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
