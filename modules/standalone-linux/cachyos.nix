# CachyOS-specific system state for the `massive` standalone host.
#
# system-manager cannot install pacman packages, so this module declares the
# package set and one oneshot unit reconciles it. The unit only acts when a
# package is missing or a removal target is present, and it never refreshes the
# sync database, because `pacman -Sy` without a full upgrade is unsupported.
#
# greetd runs Noctalia Greeter. The distribution owns the greetd unit, so the
# display-manager alias points at it through a tmpfiles link. The greeter state
# directory and its link to greeter.toml are prepared after the bootstrap unit
# installs the packages that create the greeter account.
{ config, lib, pkgs, ... }:

let
  cfg = config.standalone.cachyos;

  # The Gamescope session sits beside Niri at the Noctalia Greeter. Niri has no
  # HDR output, so this is where games and applications can use the HDR monitor.
  gamescopeHdrSession = pkgs.callPackage ../../pkgs/gamescope-hdr-session.nix { };

  pacman = "/usr/bin/pacman";

  managedPackages = cfg.packages;

  # The kernel, the bootloader, the initramfs, and pacman are CachyOS-owned.
  # The bootstrap unit is a gap filler for post-install extras, not a second
  # package manager, so it must not be able to install or replace those.
  forbiddenPackages = [
    "amd-ucode"
    "base"
    "base-devel"
    "cachyos-hooks"
    "cachyos-kernel-manager"
    "cachyos-plymouth-bootanimation"
    "cachyos-plymouth-theme"
    "cachyos-settings"
    "chwd"
    "glibc"
    "limine"
    "limine-mkinitcpio-hook"
    "linux"
    "linux-cachyos"
    "linux-cachyos-lts"
    "linux-firmware"
    "linux-lts"
    "mkinitcpio"
    "pacman"
    "plymouth"
    "systemd"
  ];

  forbiddenPrefixes = [
    "cachyos-plymouth-"
    "linux-"
    "mkinitcpio-"
    "pacman-"
    "systemd-"
  ];

  isForbidden = package:
    lib.elem package forbiddenPackages
    || lib.any (prefix: lib.hasPrefix prefix package) forbiddenPrefixes;

  forbiddenPresent = builtins.filter isForbidden managedPackages;

  bootstrapScript = pkgs.writeShellScript "cachyos-bootstrap" ''
    set -euo pipefail

    # system-manager gives the unit a Nix-only PATH. pacman initializes gpgme,
    # and gpgme locates the distribution's gpg through PATH, so restore the host
    # paths before any pacman call. The ExecStart path and this script remain
    # absolute Nix store paths.
    export PATH=/usr/local/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin

    install=(${lib.escapeShellArgs managedPackages})
    missing=()

    for package in "''${install[@]}"; do
      if ! ${pacman} -Qq "$package" >/dev/null 2>&1; then
        missing+=("$package")
      fi
    done

    if (( ''${#missing[@]} > 0 )); then
      echo "cachyos-bootstrap: installing ''${missing[*]}"
      ${pacman} -S --needed --noconfirm --noprogressbar -- "''${missing[@]}"
    fi

    remove=(${lib.escapeShellArgs cfg.removePackages})
    installed=()

    for package in "''${remove[@]}"; do
      if ${pacman} -Qq "$package" >/dev/null 2>&1; then
        installed+=("$package")
      fi
    done

    if (( ''${#installed[@]} > 0 )); then
      echo "cachyos-bootstrap: removing ''${installed[*]}"
      ${pacman} -R --nosave --noconfirm -- "''${installed[@]}"
    fi
  '';
in
{
  options.standalone.cachyos = {
    enable = lib.mkEnableOption "the CachyOS package bootstrap and Noctalia Greeter";

    packages = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "greetd"
        "noctalia-greeter"
        "yay"
        "cachyos-gaming-meta"
        "cachyos-gaming-applications"
        "steam"
        "gamescope"
        # The 32-bit gamescope WSI layer, so 32-bit Proton games can see HDR.
        "lib32-gamescope"
        "wine-mono"
        "winetricks"
        "mangohud"
        "gamemode"
        "lib32-gamemode"
        "snapper"
        "snap-pac"
        "limine-snapper-sync"
        "vulkan-tools"
      ];
      description = "Arch packages the CachyOS host must have.";
    };

    removePackages = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "fish"
        "cachyos-fish-config"
        "fish-autopair"
        "fish-pure-prompt"
        "fisher"
        "sddm"
      ];
      description = "Arch packages the CachyOS host must not have.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ gamescopeHdrSession ];

    environment.etc = {
      # Boot autologin starts Niri once. Ending the session returns to the
      # Noctalia Greeter, where Gamescope HDR can be picked. A GPU reset
      # therefore costs one login instead of an automatic restart.
      "greetd/config.toml" = {
        replaceExisting = true;
        text = ''
          [terminal]
          vt = 1

          [default_session]
          command = "/usr/bin/noctalia-greeter-session"
          user = "greeter"

          [initial_session]
          command = "/usr/bin/niri-session"
          user = ${builtins.toJSON config.standalone.userName}
        '';
      };

      "noctalia-greeter/greeter.toml".text = ''
        [session]
        default = "Niri"

        [user]
        default = ${builtins.toJSON config.standalone.userName}

        [keyboard]
        layout = "us"
        options = "ctrl:nocaps"

        [cursor]
        theme = "Adwaita"
        size = 24
      '';

      # Noctalia starts desktop apps with systemd-run and copies its own
      # environment into the unit. Steam then prepends its runtime to
      # LD_LIBRARY_PATH. The Nix coreutils on the inherited PATH load the host
      # libc under that library path, and Steam's shell helpers fail on
      # dirname. Give the Steam unit the host tools instead.
      "systemd/user/app-steam@.service.d/10-system-manager-path.conf".text = ''
        [Service]
        Environment=PATH=/usr/local/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
      '';
    };

    # greetd ships the unit; the display-manager alias is the enablement. The
    # alias points at the distribution unit, matching `systemctl enable greetd`.
    systemd.tmpfiles.rules = [
      "L+ /etc/systemd/system/display-manager.service - - - - /usr/lib/systemd/system/greetd.service"
    ];

    systemd.services = {
      cachyos-bootstrap = {
        description = "Install the CachyOS packages and remove the fish stack and SDDM";
        wantedBy = [ "system-manager.target" ];
        before = [ "system-manager.target" "display-manager.service" ];
        after = [ "network.target" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = bootstrapScript;
        };
      };

      # The greetd package creates the greeter account, and greeter.toml sits
      # under /var/lib rather than /etc, so the bootstrap unit installs the
      # packages before this unit creates the state directory and links the
      # declarative configuration into it.
      noctalia-greeter-config = {
        description = "Create the Noctalia Greeter state directory and greeter.toml";
        wantedBy = [ "system-manager.target" ];
        before = [ "display-manager.service" ];
        after = [ "cachyos-bootstrap.service" ];
        wants = [ "cachyos-bootstrap.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = pkgs.writeShellScript "noctalia-greeter-config" ''
            set -eu
            state=/var/lib/noctalia-greeter
            ${pkgs.coreutils}/bin/install -d -m 0750 -o greeter -g greeter "$state"
            ${pkgs.coreutils}/bin/ln -sfn /etc/noctalia-greeter/greeter.toml "$state/greeter.toml"
          '';
        };
      };

      # Snapper reads a mutable, host-owned configuration file, so this unit
      # reconciles the retention keys with set-config instead of taking over
      # the file. Four normal snapshots are two snap-pac pre/post pairs, which
      # keeps a recent rollback point without pinning six historical Nix
      # stores. The distribution's hourly cleanup timer enforces the limits.
      snapper-retention = {
        description = "Set the snapper root retention policy";
        wantedBy = [ "system-manager.target" ];
        before = [ "system-manager.target" ];
        after = [ "cachyos-bootstrap.service" ];
        wants = [ "cachyos-bootstrap.service" ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = pkgs.writeShellScript "snapper-retention" ''
            set -eu

            if [ ! -x /usr/bin/snapper ]; then
              echo "snapper-retention: snapper is not installed; skipping" >&2
              exit 0
            fi

            if ! configs=$(/usr/bin/snapper list-configs 2>/dev/null); then
              echo "snapper-retention: snapper list-configs failed" >&2
              exit 1
            fi

            if ! printf '%s\n' "$configs" | grep -q '^root[[:space:]]'; then
              echo "snapper-retention: no root configuration; skipping" >&2
              exit 0
            fi

            # set-config reads one key=value pair per argv token. A single
            # quoted string would make NUMBER_LIMIT swallow the rest.
            /usr/bin/snapper -c root set-config \
              NUMBER_LIMIT=4 \
              NUMBER_LIMIT_IMPORTANT=3 \
              TIMELINE_CREATE=no \
              TIMELINE_CLEANUP=yes
          '';
        };
      };
    };

    assertions = [
      {
        assertion = forbiddenPresent == [ ];
        message = "the CachyOS package lists declare boot or package-manager packages: ${lib.concatStringsSep ", " forbiddenPresent}";
      }
    ];
  };
}
