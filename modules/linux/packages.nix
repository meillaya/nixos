{ pkgs, ... }:

with pkgs;
[
  # Security and authentication
  keepassxc

  # Wayland/Niri desktop
  brightnessctl
  cliphist
  ddcutil
  fontconfig
  fuzzel
  kdePackages.konsole
  kdePackages.polkit-kde-agent-1
  libnotify
  niri
  pavucontrol
  playerctl
  wl-clipboard
  wofi
  xdg-utils
  xwayland-satellite

  # KDE file manager, document viewer, and Sweet/Dr460nized Qt theming
  kdePackages.ark
  kdePackages.dolphin
  kdePackages.dolphin-plugins
  kdePackages.ffmpegthumbs
  kdePackages.kio-admin
  kdePackages.kio-extras
  kdePackages.okular
  kdePackages.partitionmanager
  kdePackages.qt6ct
  kdePackages.qtstyleplugin-kvantum
  libsForQt5.qt5ct
  libsForQt5.qtstyleplugin-kvantum

  # Cross-Linux desktop applications
  calibre
  conky
  # freecad is paused 2026-09-15: python3.14-ifcopenshell 0.8.0 fails to compile
  # against boost 1.91 at nixpkgs ef34387, so freecad is absent from
  # cache.nixos.org and its local build fails the same way. Restore once the
  # upstream build works again.
  # freecad
  fsearch
  gimp
  ghostty
  halloy
  # Hydra builds from the tack-pinned main branch. Its wrapper clears the Nix
  # library path before launching Proton, so games keep the host graphics stack.
  (pkgs.callPackage ../../pkgs/hydralauncher.nix { })
  # Launch a trainer or Cheat Engine in the prefix of the running game.
  (pkgs.callPackage ../../pkgs/game-trainer.nix { })
  # Read-only health report for the graphics stack and trainer detector.
  (pkgs.callPackage ../../pkgs/gaming-health.nix { })
  (pkgs.callPackage ../../pkgs/cheat-engine.nix { })
  imhex
  incus
  kicad
  kitty
  libreoffice
  llama-cpp
  meld
  mission-center
  mpv
  obs-studio
  ollama
  openrgb
  ptyxis
  qbittorrent
  remmina
  virt-manager
  vesktop
  vlc
  wireshark
  yaak
  zathura

  # Hand-drawn diagrams for agents. The wrapper points at the host Chrome.
  (pkgs.callPackage ../../pkgs/excalidraw-cli {
    browser = lib.getExe pkgs.google-chrome;
  })

  # Luciole runtime helpers: media and PDF thumbnails, encrypted 7z input, and
  # terminal actions. The Luciole module is in modules/aspects/luciole.nix; these
  # helpers are optional but keep the file manager's actions working.
  ffmpegthumbnailer
  poppler-utils
  _7zz
  xdg-terminal-exec

  # Vendored: removed upstream over gtk-engine-murrine (nixpkgs #549887)
  (pkgs.callPackage ../../pkgs/sweet.nix { })

  # Android development (android-studio is in the unfree list in lib/nixpkgs.nix)
  android-studio
  android-tools
]
++ lib.optionals (stdenv.hostPlatform.system == "x86_64-linux") [
  hoppscotch
  obsidian
  (pkgs.callPackage ../../pkgs/elecwhat-bin.nix { })
]
