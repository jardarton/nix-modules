{
  config,
  moduleWithSystem,
  ...
}:
let
  moduleFlake = config.nixModules.sourceFlake;
in
{
  flake.modules.homeManager.ai = moduleWithSystem (
    { config, ... }:
    { lib, pkgs, ... }:
    let
      system = pkgs.stdenv.hostPlatform.system;
      llmPackages = moduleFlake.inputs.llm-agents.packages.${system};
      # llm-agents installs 2.x as opencode2 so it can coexist with 1.x; keep
      # the usual command name since this replaces 1.x.
      opencode = pkgs.symlinkJoin {
        name = "opencode-${llmPackages.opencode2.version}";
        paths = [ llmPackages.opencode2 ];
        postBuild = "ln -s opencode2 $out/bin/opencode";
        inherit (llmPackages.opencode2) meta;
      };
      # Pin Claude Code ahead of llm-agents, which follows the `latest` release
      # pointer. Drop this once llm-agents ships this version or newer.
      claudeCodeVersion = "2.1.354";
      claudeCodeHashes = {
        x86_64-linux = "sha256-kN5PMn45t1DZWS9cUlSzmPQ7XbxvqpHcaItwBpZu1+U=";
        aarch64-linux = "sha256-VRk8OexR3RxGKbaXF3YfHOT/L6HxGfjZ2Z5aI8J1Ru8=";
        aarch64-darwin = "sha256-JJIwxSP8IChPCeX5RFEXacxGYqDleZs32+VFvY2Idhg=";
      };
      claudeCodePlatforms = {
        x86_64-linux = "linux-x64";
        aarch64-linux = "linux-arm64";
        aarch64-darwin = "darwin-arm64";
      };
      claude-code =
        if lib.versionOlder llmPackages.claude-code.version claudeCodeVersion then
          llmPackages.claude-code.overrideAttrs {
            version = claudeCodeVersion;
            src = pkgs.fetchurl {
              url = "https://storage.googleapis.com/claude-code-dist-86c565f3-f756-42ad-8dfa-d59b1c096819/claude-code-releases/${claudeCodeVersion}/${claudeCodePlatforms.${system}}/claude";
              hash = claudeCodeHashes.${system};
            };
          }
        else
          llmPackages.claude-code;
    in
    {
      imports = [ ./ai/home.nix ];

      modules.home.ai.defaultPackages = lib.mapAttrs (_: lib.mkDefault) {
        inherit (llmPackages) agent-browser antigravity-cli copilot-cli;
        inherit opencode;
        claude = claude-code;
        codex = config.packages.codex;
        playwright-cli = config.packages.playwright-cli;
      };
    }
  );

  perSystem =
    { pkgs, ... }:
    {
      packages = {
        codex = pkgs.callPackage ./ai/codex.pkg.nix { };
        playwright-cli = pkgs.callPackage ./ai/playwright-cli.pkg.nix { };
      };
    };

  # Export groups evaluated together by this flake's module checks.
  nixModules.checkCompositions.homeManager.workstation = [ "ai" ];
}
