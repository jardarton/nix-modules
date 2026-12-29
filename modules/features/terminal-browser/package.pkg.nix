{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  versionCheckHook,
  alsa-lib,
  at-spi2-core,
  cairo,
  coreutils,
  cups,
  dbus,
  expat,
  glib,
  gsettings-desktop-schemas,
  gtk3,
  libgbm,
  libGL,
  libnotify,
  libpulseaudio,
  libsecret,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxkbcommon,
  libxrandr,
  lsof,
  nspr,
  nss,
  pango,
  pciutils,
  pipewire,
  procps,
  systemd,
  vulkan-loader,
}:

let
  # Upstream's Electron carries patches, so nixpkgs' Electron cannot replace it.
  # Hashes for new versions: https://terminal-browser.sh/install/latest.json
  sources = {
    aarch64-darwin = {
      target = "darwin-arm64";
      sha256 = "ea489bb64aa1b90edbe32b263e8f7ecc9da0e0fda38e200aa7efdb3c436b6e34";
    };
    aarch64-linux = {
      target = "linux-arm64";
      sha256 = "3788d15c0c80c9db25e0acc4532a7f250b0c692079a8c9aaa517c4bf2d2d644f";
    };
    x86_64-linux = {
      target = "linux-x64";
      sha256 = "9244661b7905c52df1d54a7b1e8647b316ac81e3173c8b2971b6579772d1da7b";
    };
  };
  source =
    sources.${stdenv.hostPlatform.system}
      or (throw "terminal-browser: unsupported platform ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation (finalAttrs: {
  pname = "terminal-browser";
  version = "0.19.0";

  src = fetchurl {
    url = "https://terminal-browser.sh/install/dl/stable/v${finalAttrs.version}/terminal-browser-${source.target}.tar.gz";
    inherit (source) sha256;
  };

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [ autoPatchelfHook ];

  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    alsa-lib
    at-spi2-core
    cairo
    cups
    dbus
    expat
    glib
    gtk3
    libgbm
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    nspr
    nss
    pango
    stdenv.cc.cc
    systemd
  ];

  # Libraries Chromium opens at runtime instead of linking.
  runtimeDependencies = lib.optionals stdenv.hostPlatform.isLinux [
    libGL
    libnotify
    libpulseaudio
    libsecret
    pciutils
    pipewire
    (lib.getLib systemd)
    vulkan-loader
  ];

  postPatch = ''
    # The profile directory is named after a hash of the install path, which
    # would discard cookies and logins on every rebuild. Use a fixed identity.
    substituteInPlace cli/dist/main.js browser/dist/main.js \
      --replace-fail \
        '/([/\\]Caskroom[/\\]terminal-browser[/\\])[^/\\]+/, "$1"' \
        '/^.*$/, "nix"' \
      --replace-fail '.includes("Caskroom") ?? false' '.includes("Caskroom") || true' \
      --replace-fail 'brew upgrade --cask terminal-browser' 'nix flake update'
    # Reuse the Homebrew code path so `upgrade` never runs the curl installer.
    substituteInPlace cli/dist/main.js \
      --replace-fail 'managed by Homebrew, run:' 'managed by Nix. Update the flake input providing it:'
    # Telemetry and crash reports are off unless the user sets this to 0.
    substituteInPlace bin/terminal-browser \
      --replace-fail 'export TERMINAL_BROWSER_DIST_ROOT=' \
        'export TERMINAL_BROWSER_NO_TELEMETRY="''${TERMINAL_BROWSER_NO_TELEMETRY:-1}"
    export TERMINAL_BROWSER_DIST_ROOT='
  ''
  + lib.optionalString stdenv.hostPlatform.isLinux ''
    # Edit the launcher instead of wrapping it: it re-executes itself by path
    # and records how it was invoked to resume sessions.
    substituteInPlace bin/terminal-browser --replace-fail '#!/bin/sh' '#!/bin/sh
    export PATH="''${PATH:+$PATH:}${
      lib.makeBinPath [
        coreutils
        lsof
        procps
      ]
    }"
    export XDG_DATA_DIRS="''${XDG_DATA_DIRS:-/usr/local/share:/usr/share}:${glib.getSchemaDataDirPath gtk3}:${glib.getSchemaDataDirPath gsettings-desktop-schemas}"'
  '';

  dontConfigure = true;
  dontBuild = true;
  # Stripping breaks Electron and invalidates the macOS signature.
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/bin $out/libexec
    cp -R . $out/libexec/terminal-browser
    ln -s $out/libexec/terminal-browser/bin/terminal-browser $out/bin/terminal-browser
  ''
  + lib.optionalString stdenv.hostPlatform.isLinux ''
    ln -sf ${lib.getLib vulkan-loader}/lib/libvulkan.so.1 \
      $out/libexec/terminal-browser/electron/libvulkan.so.1
  ''
  + ''

    runHook postInstall
  '';

  # Untested in the macOS build sandbox, where Electron would have to start.
  doInstallCheck = stdenv.hostPlatform.isLinux;
  nativeInstallCheckInputs = [ versionCheckHook ];

  meta = {
    description = "Chromium-based web browser that runs inside the terminal";
    homepage = "https://github.com/zenbu-labs/terminal-browser";
    license = lib.licenses.mit;
    mainProgram = "terminal-browser";
    platforms = builtins.attrNames sources;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
