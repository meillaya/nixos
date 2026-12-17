{ pkgs }:

with pkgs;
let
  shared-packages = import ../shared/packages.nix { inherit pkgs; };
in
shared-packages ++ [
  # App replacements formerly installed as casks
  bruno
  dbeaver-bin
  # Upstream 1.4.0 DMG; nixpkgs still ships 1.3.1. See pkgs/ghostty-bin.nix.
  ghostty-bin
  iterm2
  kitty
  obsidian
  postman
  vesktop
  raycast
  # nixpkgs' steam is the Linux FHS wrapper, so the Mac takes Valve's signed
  # bootstrap DMG through the local derivation.
  (pkgs.callPackage ../../pkgs/steam.nix { })

  # tailscale is deliberately absent here: modules/darwin/base.nix enables
  # services.tailscale, which installs the package itself and runs the daemon.

  # Development tools
  cocoapods
  # The Docker engine on macOS runs in a VM. Colima owns that Lima VM; the
  # shared package list supplies the docker CLI and compose.
  colima
  dockutil
  helix
  micro
  neovim
  omniorb
  (pkgs.callPackage ../../pkgs/omniwm.nix { })
  # Hand-drawn diagrams for agents. The renderer uses a host Chrome or
  # Chromium through EXCALIDRAW_BROWSER_PATH.
  (pkgs.callPackage ../../pkgs/excalidraw-cli { })
]
