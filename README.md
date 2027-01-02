# ❄️ nix-modules

Reusable NixOS and Home Manager modules, packages, and development tooling.

This repository is the public module layer. It contains shared defaults,
application modules, desktop wiring, packages, and small utilities. Host
composition, secrets, private network layout, users, SSH keys, and
machine-specific state belong in the consuming configuration repository.

## Outputs

### Home Manager modules

Home Manager modules are exported under `homeModules` and
`modules.homeManager`:

- `aerospace`
- `agent-screens` (Linux only)
- `ai`
- `bat`
- `bitwarden`
- `btop`
- `bun`
- `cli-tools`
- `default`
- `devops`
- `direnv`
- `dwm`
- `eza`
- `firefox`
- `firefox-minimal`
- `fonts`
- `fsel`
- `fzf`
- `ghostty`
- `git`
- `gondolin`
- `herdr`
- `hyprland`
- `i3`
- `jujutsu`
- `kitty`
- `mango`
- `media`
- `neovim`
- `nh`
- `node`
- `presentation`
- `reverse-engineering`
- `screenshot`
- `starship`
- `stylix`
- `sway`
- `taskwarrior`
- `television`
- `tmux`
- `vscode`
- `waybar`
- `xdg`
- `yazi`
- `zathura`
- `zsh`

### NixOS modules

NixOS modules are exported under `nixosModules` and `modules.nixos`:

- `base-packages`
- `bluetooth`
- `disk-monitor`
- `fonts`
- `home-assistant`
- `kanata`
- `keyd`
- `laptop-base`
- `mango`
- `oryx`
- `stylix`
- `sudo-approval`
- `unattended-host`
- `wifi`

### Packages

Packages are exported under `packages.${system}`:

- `agent-screens` (Linux only)
- `angr` (x86 Linux only)
- `cargo-fframes`
- `cclip` (Linux only)
- `chdman`
- `codex`
- `duckstation` (x86_64 Linux only)
- `firecrawl-cli`
- `gondolin`
- `hbcdump`
- `herdr-plugin-annotate`
- `herdr-plugin-jj-workspace`
- `herdr-plugin-worktrunk`
- `herdr-plugin-nvim`
- `herdr-plugin-navigator`
- `hunk`
- `kli`
- `mango` (Linux only)
- `ntn`
- `openbios` (Linux only)
- `playwright-cli`
- `stack`
- `terminal-browser`

The bundled `angr` package is available only on x86 Linux. On other platforms,
enabling `modules.home.reverse-engineering.dynamicAnalysis.enable` requires
a consumer-supplied `modules.home.reverse-engineering.angrPackage`.

Build a package directly:

```sh
nix build .#cclip
```

Or consume one from another flake:

```nix
{ inputs, pkgs, ... }:
{
  environment.systemPackages = [
    inputs.nix-modules.packages.${pkgs.stdenv.hostPlatform.system}.gondolin
  ];
}
```

### Herdr plugins

The Herdr module packages and registers bundled plugins declaratively:

```nix
modules.home.herdr = {
  enable = true;
  plugins.jjWorkspace.enable = false; # defaults to true
  plugins.navigator = {
    enable = true; # defaults to false
    keybinds.open = "prefix+tab";
    keybinds.openSide = "prefix+shift+tab";
    keybinds.jumpBack = "prefix+shift+a";
    settings.picker.vim_mode = true;
  };
  plugins.annotate = {
    enable = true; # defaults to false
    keybinds.capture = "prefix+s";
    keybinds.copyContext = "prefix+shift+s";
    keybinds.copyArchive = "prefix+ctrl+s";
    keybinds.manage = "prefix+m";
    keybinds.open = "prefix+shift+f";
    keybinds.last = "prefix+shift+l";
  };
  plugins.nvim = {
    enable = true; # defaults to false
    keybinds.toggle = "prefix+e";
    keybinds.pickFile = "prefix+shift+e";
    settings.sidebar.position = "right";
  };
  plugins.worktrunk = {
    enable = true; # defaults to false, independent of Git's Worktrunk integration
    keybinds.open = "prefix+shift+g";
    keybinds.remove = "prefix+shift+x"; # default; distinct from detach
    settings = {
      picker_placement = "popup";
      show_remote_branches = true;
    };
  };
};
```

Each bundled plugin exposes `enable`, `package`, `manifestFile`, and
`keybinds` options. Set `keybinds.enable = false` to omit its default bindings.
Package overrides use the package's `manifestFile` passthru when available;
otherwise the manifest is read from the built package (which requires IFD).
An explicit source `manifestFile` avoids that build during evaluation.
Install/configure the Worktrunk CLI separately using `modules.home.git.worktrunk`.

The Neovim plugin requires Herdr >= 0.7.4 and Neovim >= 0.10. It uses `nvim`
from PATH; set `plugins.nvim.settings.sidebar.nvim_bin` to select a wrapped
executable, and `sidebar.nvim_env` for environment overrides such as
`[ "NVIM_APPNAME=myapp" ]`. Settings go to `~/.config/herdr-nvim/config.toml`;
an empty set leaves that file unmanaged. The sidebar injects the bundled Lua
annotation plugin automatically; ordinary Neovim sessions need the Neovim-side
plugin installed separately. The picker binding avoids the existing `prefix+o`
sessionizer binding.

Navigator requires Herdr >= 0.7.3. Its settings are written to
`~/.config/herdr/plugins/config/herdr-navigator/config.toml`. Update checks
default to false because Nix manages the package; this can be overridden with
`plugins.navigator.settings.picker.check_updates`. Navigator keybindings replace
the default `prefix+tab` workspace-fzf binding with Navigator and bind
`prefix+shift+a` to previous workspace, keeping `prefix+a` for last pane.
Disabling Navigator or its keybindings restores the old picker binding. Zoxide and Herdr Plus are
optional integrations and are not installed by this plugin.

Herdr Annotate requires Herdr >= 0.8.0. The package includes the pinned
Plannotator TUI release and enabling it adds Bun and, on Linux, `wl-clipboard`
to the Home Manager profile. Its module defaults intentionally differ from
upstream's recommended bindings so it can be enabled alongside this module's
sessionizer, last-pane, notification-target, and Navigator bindings.

Third-party plugins can be registered with `modules.home.herdr.extraPlugins`,
a list of records with `id`, `package`, optional `manifestFile` (defaults to
`package.manifestFile or null`), and `enabled` (defaults to true). IDs must be
unique and match the corresponding manifests.

Worktrunk's `settings` are serialized to its managed `config.toml`; an empty
set leaves that file unmanaged. The plugin reads settings on each invocation.

Migration from the previous API:

- `enableWorktrunkPlugin` → `plugins.worktrunk.enable` (now defaults to false)
- `enableJjWorkspacePlugin` → `plugins.jjWorkspace.enable`
- `worktrunkPluginPackage` / `jjWorkspacePluginPackage` → `plugins.<name>.package`
- `worktrunkPluginManifestFile` / `jjWorkspacePluginManifestFile` → `plugins.<name>.manifestFile`
- `pluginKeybinds.<name>` → `plugins.<name>.keybinds`
- The old `plugins` list → `extraPlugins`
- Worktrunk's default remove binding is now `prefix+shift+x`, avoiding detach

### Utilities

- `utils/fix-nix-daemon-ca.sh`

## Use from another flake

Add the repository as an input:

```nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager.url = "github:nix-community/home-manager";
    nix-modules.url = "github:USER/nix-modules";
  };
}
```

For unpublished local development, use a path input:

```nix
nix-modules.url = "path:/path/to/nix-modules";
```

## Import individual modules

### Module activation

Importing a public leaf module enables its primary behavior by default on
supported platforms. Consumers can still disable it explicitly or conditionally;
ordinary definitions override
the module's `lib.mkDefault` activation:

```nix
{
  imports = [ inputs.nix-modules.homeModules.television ];
  modules.home.television.enable = isDesktop;
}
```

Optional subfeatures remain opt-in. Collection and support modules without one
primary behavior also expose explicit capability switches. Wrapped Neovim is
consumed directly from its own flake rather than through this repository.

Disk monitoring and `sudo-approval` are also opt-in. For disk monitoring, import
`nixosModules.disk-monitor`, set `modules.nixos.disk-monitor.enable = true`, and
supply `modules.nixos.disk-monitor.ntfyUrl` with your notification topic URL.
There is no default URL to avoid sending alerts to an unrelated endpoint.
Similarly, `nixosModules.sudo-approval` stays disabled until enabled with a
consumer-supplied ntfy server and access tokens.

`nixosModules.unattended-host` is for machines nobody sits at. Importing it
disables sleep, reboots after a kernel panic or oops, and warns at login when the
running kernel has crashed before. Two settings under
`modules.nixos.unattended-host` stay opt-in because they depend on the hardware:
`hardwareWatchdog.enable` and `batteryChargeLimit`.

`homeModules.agent-screens` gives each coding agent session a private X screen that
the agent sees and controls over MCP. Claude Code is registered automatically. For
Codex, merge `config.modules.home.agent-screens.codexSettings` into a Codex
configuration you manage, such as `/etc/codex/config.toml`. To watch a screen, tunnel
its VNC port over SSH (`agent-screens list` shows the ports) and use the password in
`~/.config/agent-screens/vnc-password`. `tailscale.enable` forwards the ports to the
tailnet instead. Screens keep private X input and windows apart, but agents still run
as your user and share its files and D-Bus session.

Importing `flakeModules.default` only registers the public module collections and
packages in a flake-parts consumer; it does not activate every Home Manager or
NixOS module in a host configuration.

### NixOS

```nix
{ inputs, ... }:
{
  imports = [
    inputs.nix-modules.nixosModules.base-packages
    inputs.nix-modules.nixosModules.bluetooth
    inputs.nix-modules.nixosModules.fonts
  ];
}
```

### Home Manager

```nix
{
  inputs,
  pkgs,
  ...
}:
{
  imports = [
    inputs.nix-modules.homeModules.default
    inputs.nix-modules.homeModules.git
    inputs.nix-modules.homeModules.firefox
    inputs.nix-modules.homeModules.reverse-engineering
    inputs.nix-modules.homeModules.zsh
  ];

  programs.firefox.profiles.default.settings."browser.startup.homepage" = "https://example.org";

  # The imported parent feature is active; optional tool groups remain opt-in.
  modules.home.reverse-engineering = {
    android.enable = true;
    extraPackages = [ pkgs.ghidra ];
  };
}
```

## Import the complete flake-parts module

A consumer using flake-parts can import the complete feature collection:

```nix
{ inputs, ... }:
{
  imports = [ inputs.nix-modules.flakeModules.default ];
}
```

The exported flake module captures its owning flake, so it works regardless of
the consumer-side input name. It contributes class-aware collections under
`flake.modules.homeManager` and `flake.modules.nixos`, while preserving the
established `homeModules`, `nixosModules`, and package outputs.

Directly importing `"${inputs.nix-modules}/modules"` remains supported for
compatibility.
