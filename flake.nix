{
  description = "Reusable NixOS and Home Manager modules";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    pre-commit-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    stylix = {
      url = "github:danth/stylix";
      inputs.flake-parts.follows = "flake-parts";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.systems.follows = "fsel/flake-utils/systems";
      # Override upstream's gitlab.gnome.org input with its GitHub mirror to
      # avoid GitLab fetch failures.
      inputs.gnome-shell.url = "github:GNOME/gnome-shell/50.1";
    };
    textfox = {
      url = "github:adriankarlen/textfox";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    arkenfox = {
      url = "github:arkenfox/user.js";
      flake = false;
    };
    mango = {
      url = "github:DreamMaoMao/mango";
      inputs.flake-parts.follows = "flake-parts";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.scenefx.inputs.flake-utils.follows = "fsel/flake-utils";
    };
    fsel = {
      url = "github:Mjoyufull/fsel";
      inputs.naersk.inputs.nixpkgs.follows = "nixpkgs";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      inputs.flake-parts.follows = "flake-parts";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.systems.follows = "fsel/flake-utils/systems";
    };
    hunk = {
      url = "github:modem-dev/hunk";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.bun2nix.inputs.flake-parts.follows = "flake-parts";
    };
    herdr = {
      url = "github:ogulcancelik/herdr";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rust-overlay.follows = "worktrunk/rust-overlay";
    };
    herdr-plugin-jj-workspace = {
      url = "github:NathanFlurry/herdr-plugin-jj-workspace";
      flake = false;
    };
    herdr-worktrunk = {
      url = "github:devashish2203/herdr-worktrunk";
      flake = false;
    };
    herdr-nvim = {
      url = "github:ChmaraX/herdr-nvim";
      flake = false;
    };
    herdr-navigator = {
      url = "github:thanhdat77/herdr-navigator";
      flake = false;
    };
    herdr-annotate = {
      url = "github:plannotator/herdr-annotate";
      flake = false;
    };
    jj-starship = {
      url = "github:dmmulroy/jj-starship";
      inputs.flake-utils.follows = "fsel/flake-utils";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    worktrunk = {
      url = "github:max-sixty/worktrunk";
      inputs.flake-utils.follows = "fsel/flake-utils";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Prebuilt Rex releases (stable channel); `nix flake update rex` upgrades.
    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/stable.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { flake-parts, ... }@inputs:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];

      imports = [
        inputs.flake-parts.flakeModules.flakeModules
        ./modules/repository/development.nix
        ./modules/repository/flake-module.nix
        ./modules/repository/module-checks.nix
      ];
    };
}
