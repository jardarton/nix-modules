{
  lib,
  mame,
  mame-tools,
  runCommand,
}:
runCommand "chdman-${mame.version}"
  {
    # Some nixpkgs revisions wrap the tools to add MAME assets to XDG_DATA_DIRS.
    # Install the standalone binary so chdman never pulls those assets in.
    disallowedReferences = [
      mame
      mame-tools
    ];

    meta = {
      description = "Manager for MAME compressed hunks of data (CHD) images";
      homepage = "https://docs.mamedev.org/tools/chdman.html";
      license = with lib.licenses; [
        bsd3
        gpl2Plus
      ];
      mainProgram = "chdman";
      platforms = lib.platforms.unix;
    };
  }
  ''
    chdman=${mame-tools}/bin/.chdman-wrapped
    if [ ! -f "$chdman" ]; then
      chdman=${mame-tools}/bin/chdman
    fi
    install -Dm755 "$chdman" "$out/bin/chdman"
  ''
