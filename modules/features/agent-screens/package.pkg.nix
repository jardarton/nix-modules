{
  lib,
  stdenvNoCC,
  makeWrapper,
  python3,
  bash,
  chromium,
  google-chrome,
  imagemagick,
  libdrm,
  libgbm,
  libx11,
  libxshmfence,
  openbox,
  openssl,
  systemd,
  tigervnc,
  tint2,
  xdotool,
  xdpyinfo,
  xmodmap,
  xprop,
  xrdb,
  xsetroot,
  xterm,
  xwininfo,
  # Needs a local build of TigerVNC, which nixpkgs builds without DRI3.
  gpuSupport ? false,
  browser ?
    if lib.meta.availableOn stdenvNoCC.hostPlatform google-chrome then google-chrome else chromium,
}:
let
  tigervnc' =
    if gpuSupport then
      tigervnc.overrideAttrs (old: {
        postBuild =
          assert lib.hasInfix "--disable-dri3" old.postBuild;
          lib.replaceStrings [ "--disable-dri3" ] [ "--enable-dri3" ] old.postBuild;
        buildInputs = old.buildInputs ++ [
          libdrm
          libgbm
          libxshmfence
        ];
      })
    else
      tigervnc;

  tools = [
    imagemagick
    openbox
    systemd
    tigervnc'
    tint2
    xdotool
    xdpyinfo
    xmodmap
    xprop
    xrdb
    xsetroot
    xterm
    xwininfo
  ];
in
stdenvNoCC.mkDerivation {
  pname = "agent-screens";
  version = "0-unstable-2026-12-26";

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./LICENSE
      ./Xresources
      ./agent-screens.py
      ./agent-shell.sh
      ./desktop_mcp.py
      ./menu.xml
      ./panel.sh
      ./tint2rc
      ./wait_button.py
    ];
  };

  nativeBuildInputs = [ makeWrapper ];
  buildInputs = [
    bash
    python3
  ];

  installPhase = ''
    runHook preInstall

    lib=$out/libexec/agent-screens
    share=$out/share/agent-screens
    install -Dm644 -t $share Xresources agent-shell.sh menu.xml tint2rc
    install -Dm644 LICENSE $out/share/licenses/agent-screens/LICENSE
    install -Dm755 agent-screens.py $lib/agent-screens
    install -Dm644 -t $lib desktop_mcp.py wait_button.py
    { echo "#!${lib.getExe bash}"; cat panel.sh; } > $lib/panel
    chmod 755 $lib/panel
    sed -i '1i #!${python3.interpreter}' $lib/agent-screens

    substituteInPlace $lib/agent-screens \
      --replace-fail @libcrypto@ ${lib.getLib openssl}/lib/libcrypto.so \
      --replace-fail @out@ $out
    substituteInPlace $lib/desktop_mcp.py --replace-fail @bash@ ${lib.getExe bash} \
      --replace-fail @xterm@ ${lib.getBin xterm}/bin
    substituteInPlace $lib/wait_button.py --replace-fail @libX11@ ${lib.getLib libx11}/lib/libX11.so.6
    substituteInPlace $lib/panel --replace-fail @out@ $out

    # One desktop, so the bar shows every window, and no shortcuts for programs
    # that are not here. type_text changes the keyboard map for letters such as
    # é, and Openbox must not bind its shortcuts again each time, or clicks wait.
    sed -e 's|<number>4</number>|<number>1</number>|' \
      -e 's|<animateIconify>yes|<animateIconify>no|' \
      -e "s|<file>menu.xml</file>|<file>$share/menu.xml</file>|" \
      -e '/<keybind key="A-Print">/,/<\/keybind>/d' \
      -e '/<keybind key="Print">/,/<\/keybind>/d' \
      -e '/<keybind key="W-e">/,/<\/keybind>/d' \
      -e 's|<keyboard>|<keyboard><rebindOnMappingNotify>no</rebindOnMappingNotify>|' \
      ${openbox}/etc/xdg/openbox/rc.xml > $share/openbox-rc.xml
    grep -q "$share/menu.xml" $share/openbox-rc.xml
    grep -q rebindOnMappingNotify $share/openbox-rc.xml

    makeWrapper $lib/agent-screens $out/bin/agent-screens \
      --set AGENT_SCREENS_GPU ${if gpuSupport then "1" else "0"} \
      --prefix PATH : ${lib.makeBinPath tools}
    makeWrapper ${python3.interpreter} $out/bin/agent-screens-mcp \
      --add-flags "-I $lib/desktop_mcp.py" \
      --set AGENT_SCREENS_BROWSER ${lib.getExe browser} \
      --prefix PATH : ${lib.makeBinPath tools}

    runHook postInstall
  '';

  passthru = { inherit browser; };

  meta = {
    description = "Private X screens that coding agents can see and control over MCP";
    homepage = "https://github.com/pingdotgg/t3os";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "agent-screens";
  };
}
