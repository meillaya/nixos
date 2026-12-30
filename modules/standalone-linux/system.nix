{ config, lib, pkgs, utils, ... }:

# System-level layer for the `massive` standalone host, built into
# `systemConfigs.massive` by modules/flake/system-manager.nix.
#
# This file owns what Home Manager cannot reach on a non-NixOS machine: the
# static hostname, the tailscaled service, the GPU driver tree that Nix
# packages expect under /run/opengl-driver, the Nix settings that the
# distribution's nix.conf includes, the 970 EVO data mount, the login account
# and its shell, the PAM helper wrapper, and the OpenRGB system package. The
# CachyOS pacman package set and the greetd configuration live in
# ./cachyos.nix. The desktop and every user package stay with
# ./home-manager.nix.
let
  caches = import ../../lib/nix-caches.nix;

  disk = config.standalone.dataDisk;

  # Nix packages that use EGL, GL, or VA-API read their vendor descriptions and
  # driver libraries from /run/opengl-driver. This is the package set Home
  # Manager's genericLinux module builds. system-manager owns it here because
  # system-manager may write the /etc tmpfiles rule which points at the tree,
  # and Home Manager on a foreign distribution may not.
  gpuDrivers = pkgs.buildEnv {
    name = "non-nixos-gpu";
    paths = [
      pkgs.mesa
      pkgs.libglvnd
      pkgs.libvdpau-va-gl
    ]
    ++ lib.optional (pkgs.stdenv.hostPlatform.system == "x86_64-linux") pkgs.intel-media-driver;
  };

  # amdgpu publishes a device coredump under /sys/class/devcoredump after a
  # reset. The data file is root-only and disappears when it is read, so keep a
  # small root-owned watcher rather than relying on a user to notice the reset.
  amdgpuCoredumpWatch = pkgs.writeShellApplication {
    name = "amdgpu-coredump-watch";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      set -u

      out=/var/lib/amdgpu-coredump
      mkdir -p "$out"

      while :; do
        for data in /sys/class/devcoredump/devcd*/data; do
          [ -r "$data" ] || continue

          dev=$(basename "$(dirname "$data")")
          marker="$out/.seen-$dev"
          signature=$(stat -c '%d:%i:%Y.%y' "$data" 2>/dev/null || true)
          [ -n "$signature" ] || continue
          if [ -f "$marker" ] && [ "$(cat "$marker" 2>/dev/null)" = "$signature" ]; then
            continue
          fi

          stamp=$(date -u +%Y%m%dT%H%M%SZ)
          file="$out/amdgpu-$dev-$stamp.bin"
          tmp="$out/.$dev-$stamp.tmp"

          if cat "$data" > "$tmp"; then
            mv "$tmp" "$file"
            printf '%s\n' "$signature" > "$marker"
            sync
            printf 'saved %s\n' "$file"
          else
            rm -f "$tmp"
          fi
        done

        sleep 10
      done
    '';
  };

  # systemd derives a mount unit name from the mount point, and the ownership
  # service has to order itself after exactly that unit.
  mountUnit = "${utils.escapeSystemdPath disk.mountPoint}.mount";
in
{
  imports = [
    ./cachyos.nix
    ./nightjar.nix
    ./openrgb.nix
    ./rubylight.nix
    ./ssh.nix
  ];

  options.standalone = {
    hostName = lib.mkOption {
      type = lib.types.str;
      default = "massive";
      description = "Static hostname for the standalone host.";
    };

    userName = lib.mkOption {
      type = lib.types.str;
      description = "User that owns the mounted data disk and the desktop session.";
    };

    userUid = lib.mkOption {
      type = lib.types.ints.unsigned;
      description = "UID of the standalone host's login account.";
    };

    userGid = lib.mkOption {
      type = lib.types.ints.unsigned;
      description = "GID of the standalone host's user-private primary group.";
    };

    homeDirectory = lib.mkOption {
      type = lib.types.str;
      description = "Home directory of the standalone host's login account.";
    };

    dataDisk = {
      enable = lib.mkEnableOption "the 970 EVO data disk";

      device = lib.mkOption {
        type = lib.types.str;
        default = "LABEL=970EVO";
        description = ''
          Device to mount. The ext4 label survives reconnects and keeps a UUID
          out of the module, matching the storage-label contract.
        '';
      };

      mountPoint = lib.mkOption {
        type = lib.types.str;
        default = "/mnt/970";
        description = "Directory where the data disk is mounted.";
      };
    };
  };

  config = {
    nixpkgs.hostPlatform = "x86_64-linux";

    # CachyOS is an Arch derivative, and system-manager's pre-activation
    # assertion only accepts nixos, ubuntu and debian. It ships this option for
    # untested distributions, and everything this layer owns is
    # distribution-neutral: host data, systemd units, tmpfiles rules, and etc
    # files.
    system-manager.allowAnyDistro = true;

    # Daemon and CLI come from the same nixpkgs revision, so they cannot drift
    # apart the way a profile CLI and a distribution daemon did.
    environment.systemPackages = [ pkgs.tailscale ];

    # system-manager owns the account record on this host. userborn never
    # changes an existing UID and leaves supplementary groups alone because no
    # extraGroups are declared, so this only updates the primary group and the
    # shell of the account the CachyOS installer created.
    users.groups.${config.standalone.userName} = {
      gid = config.standalone.userGid;
    };

    users.users.${config.standalone.userName} = {
      isNormalUser = true;
      uid = config.standalone.userUid;
      group = config.standalone.userName;
      home = config.standalone.homeDirectory;
      createHome = false;
      shell = pkgs.nushell;
    };

    # pam_shells reads this file before it runs pam_unix, so a login shell that
    # is absent here fails authentication even with the correct password. The
    # NixOS hosts get the same list from environment.shells in
    # modules/aspects/mei.nix.
    environment.etc."shells" = {
      replaceExisting = true;
      text = ''
        # Managed by modules/standalone-linux/system.nix through system-manager.
        /bin/sh
        /bin/bash
        ${utils.toShellPath pkgs.nushell}
      '';
    };

    # These three files are usually written by localectl and timedatectl. Owning
    # them here makes the repository the author; a later host-tool edit is
    # replaced on the next switch. Change the values in this file instead.
    # The locale data itself stays in /usr/lib/locale with CachyOS, and
    # en_CA.UTF-8 is already generated there.
    environment.etc."locale.conf" = {
      replaceExisting = true;
      mode = "0644";
      text = ''
        LANG=en_CA.UTF-8
        LC_ADDRESS=en_CA.UTF-8
        LC_IDENTIFICATION=en_CA.UTF-8
        LC_MEASUREMENT=en_CA.UTF-8
        LC_MONETARY=en_CA.UTF-8
        LC_NAME=en_CA.UTF-8
        LC_NUMERIC=en_CA.UTF-8
        LC_PAPER=en_CA.UTF-8
        LC_TELEPHONE=en_CA.UTF-8
        LC_TIME=en_CA.UTF-8
      '';
    };

    environment.etc."vconsole.conf" = {
      replaceExisting = true;
      mode = "0644";
      text = ''
        KEYMAP=us
        XKBLAYOUT=us
        XKBMODEL=pc105
      '';
    };

    environment.etc."localtime" = {
      replaceExisting = true;
      source = "${pkgs.tzdata}/share/zoneinfo/America/Toronto";
    };

    # OpenSSH checks the owner of every file pulled in by an Include. The
    # distribution ssh_config includes /etc/ssh/ssh_config.d/*.conf, and the
    # systemd SSH proxy drop-in there is a root-owned symlink. In a user
    # namespace sandbox the host root UID is unmapped, so ssh rejects that file
    # with "Bad owner or permissions" although the host file is correct.
    # Nothing on this host uses the systemd-ssh-proxy Host entries, so the
    # managed client config omits the include. Home Manager applies the same
    # fix to ~/.ssh/config through fixSshConfigPermissions.
    environment.etc."ssh/ssh_config" = {
      replaceExisting = true;
      text = ''
        # Managed by modules/standalone-linux/system.nix through system-manager.
        # The distribution Include of /etc/ssh/ssh_config.d/*.conf is removed.
      '';
    };

    # Nix-built Noctalia links nixpkgs libpam, whose pam_unix calls
    # /run/wrappers/bin/unix_chkpwd. NixOS creates that wrapper through
    # security.pam; a foreign distribution does not. This is the same wrapper
    # definition NixOS uses, so lock screen password authentication reaches the
    # distribution's setuid helper.
    security.wrappers.unix_chkpwd = {
      source = "${pkgs.pam}/bin/unix_chkpwd";
      owner = "root";
      group = "root";
      setuid = true;
    };

    # Determinate Nix includes this file from /etc/nix/nix.conf, so daemon
    # settings can be declarative without taking over the installer's own file.
    # wheel gains trust, which lets a user-level nix.conf add substituters. The
    # cache union is repeated here so root and every user build from the same
    # signed caches.
    environment.etc."nix/nix.custom.conf" = {
      replaceExisting = true;
      text = ''
        # Managed by modules/standalone-linux/system.nix through system-manager.
        trusted-users = root @wheel
        extra-substituters = ${lib.concatStringsSep " " caches.substituters}
        extra-trusted-public-keys = ${lib.concatStringsSep " " caches.trustedPublicKeys}
      '';
    };

    environment.etc."systemd/journald.conf.d/99-gaming.conf" = {
      replaceExisting = true;
      text = ''
        [Journal]
        Storage=persistent
        SystemMaxUse=1G
      '';
    };

    # Docker defaults to unlimited json-file logs. A container that logs a
    # crash loop can fill the root filesystem, so cap each file and keep three.
    # dockerd reads this file at start; restart it once after the first switch.
    environment.etc."docker/daemon.json" = {
      replaceExisting = true;
      text = builtins.toJSON {
        log-driver = "json-file";
        log-opts = {
          max-size = "10m";
          max-file = "3";
        };
      };
    };

    # Cheat Engine reads another process's memory through process_vm_readv.
    # Yama scope 1 only permits tracing descendants, so it rejects the game.
    # Scope 0 permits same-user process inspection; this is a single-user
    # gaming desktop. Restore 1 on a shared host.
    environment.etc."sysctl.d/99-gaming-ptrace.conf" = {
      replaceExisting = true;
      text = ''
        kernel.yama.ptrace_scope = 0
      '';
    };

    # Harbor's Docker egress sidecar enforces its policy with nftables NAT,
    # redirect, and reject rules. The kernel loads nft_redir, nft_reject, and
    # the NAT helpers on first use, and autoload needs a module tree that
    # matches the running kernel. Loading the set at boot turns a missing tree
    # into a failed systemd-modules-load unit instead of a half-applied egress
    # policy inside a container.
    environment.etc."modules-load.d/nftables-egress.conf".text = ''
      nft_chain_nat
      nft_fib_inet
      nft_masq
      nft_nat
      nft_redir
      nft_reject
      nft_reject_inet
    '';

    # Both directories hold runtime and node-identity state rather than data
    # private to one unit, so activation creates them instead of tying their
    # lifetime to tailscaled. The paths are the ones the distribution package
    # used, so the node identity already on disk carries over without a second
    # login.
    systemd.tmpfiles.rules = [
      "d /var/lib/tailscale 0700 root root -"
      "d /run/tailscale 0755 root root -"
      "d /var/lib/amdgpu-coredump 0750 root root -"
      "L+ /run/opengl-driver - - - - ${gpuDrivers}"
    ] ++ lib.optionals disk.enable [
      "d ${disk.mountPoint} 0755 root root -"
    ];

    systemd.services.amdgpu-coredump = {
      description = "Save AMDGPU device coredumps";
      wantedBy = [ "multi-user.target" ];
      after = [ "local-fs.target" ];
      serviceConfig = {
        Type = "simple";
        ExecStart = "${amdgpuCoredumpWatch}/bin/amdgpu-coredump-watch";
        Restart = "always";
        RestartSec = 10;
        Nice = 10;
      };
    };

    # system-manager writes sysctl.d entries but does not apply them. This
    # oneshot makes a switch effective without waiting for a reboot.
    systemd.services.sysctl-apply = {
      description = "Apply sysctl settings managed by system-manager";
      wantedBy = [ "system-manager.target" ];
      after = [ "systemd-sysctl.service" ];
      restartTriggers = [ config.environment.etc."sysctl.d/99-gaming-ptrace.conf".source ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${pkgs.procps}/bin/sysctl -e --system";
      };
    };

    # The /nix mount belongs in the host fstab, not in system-manager: a
    # system-manager mount unit can be stopped during a switch, which would
    # unmount the store that system-manager itself is running from. This check
    # reports the layout without failing a host that has not migrated yet.
    systemd.services.nix-store-layout = {
      description = "Check that /nix is the @nix subvolume";
      wantedBy = [ "system-manager.target" ];
      before = [ "system-manager.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = pkgs.writeShellScript "nix-store-layout" ''
          set -eu

          if ${pkgs.util-linux}/bin/findmnt -n -o OPTIONS -T /nix \
            | tr ',' '\n' | grep -qxE 'subvol=(/)?@nix'; then
            echo "/nix is mounted from @nix"
            exit 0
          fi

          echo "nix-store-layout: /nix is not mounted from @nix; snapshots of / still capture the store" >&2
        '';
      };
    };

    systemd.mounts = lib.optional disk.enable {
      what = disk.device;
      where = disk.mountPoint;
      type = "ext4";
      options = "defaults";
      wantedBy = [ "multi-user.target" ];
    };

    # The filesystem root belongs to root when the disk comes from another
    # install, so the mount is not writable by the desktop user until ownership
    # moves. chown does not recurse, so existing files keep their owners.
    systemd.services.data-disk-ownership = lib.mkIf disk.enable {
      description = "Give ${config.standalone.userName} ownership of ${disk.mountPoint}";
      requires = [ mountUnit ];
      after = [ mountUnit ];
      wantedBy = [ "multi-user.target" ];
      unitConfig.ConditionPathIsMountPoint = disk.mountPoint;
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = pkgs.writeShellScript "data-disk-ownership" ''
          ${pkgs.coreutils}/bin/chown ${config.standalone.userName} ${disk.mountPoint}
          ${pkgs.coreutils}/bin/chmod 0755 ${disk.mountPoint}
        '';
      };
    };

    systemd.services.tailscaled = {
      description = "Tailscale node agent";
      documentation = [ "https://tailscale.com/kb/1017/install/" ];
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-pre.target" "systemd-resolved.service" ];
      after = [ "network-pre.target" "systemd-resolved.service" "set-hostname.service" ];
      unitConfig.ConditionPathExists = "/dev/net/tun";
      serviceConfig = {
        Type = "notify";
        ExecStartPre = "${pkgs.tailscale}/bin/tailscaled --cleanup";
        ExecStart = "${pkgs.tailscale}/bin/tailscaled --state=/var/lib/tailscale/tailscaled.state --socket=/run/tailscale/tailscaled.sock";
        ExecStopPost = "${pkgs.tailscale}/bin/tailscaled --cleanup";
        Restart = "on-failure";
        RestartSec = "5";
      };
    };

    # The static write is the only mechanism that sets the file, the kernel
    # hostname, and systemd-hostnamed together, so it is what runs here and it
    # is idempotent on later activations.
    #
    # Two nearby designs do not work on a foreign distribution. An
    # `environment.etc."hostname"` entry is ignored while a regular file already
    # sits at that path, because the engine replaces only files whose entry opts
    # into `replaceExisting`; and `hostnamectl set-hostname --transient` is
    # refused outright while a static hostname exists, which is the state this
    # machine is in.
    systemd.services.set-hostname = {
      description = "Set the static hostname to ${config.standalone.hostName}";
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${pkgs.systemd}/bin/hostnamectl set-hostname ${config.standalone.hostName}";
      };
    };

    # Rootful Docker Engine for LayerFS × DSH. LayerFS's Linux sandboxes run
    # their daemon as container root and require /dev/fuse to be owned by that
    # uid; rootless engines expose the host's root-owned device as uid 65534
    # inside the sandbox, so their daemon refuses to start. The dsh-layerfs
    # deployment also installs each project's Store into /var/lib/docker/volumes,
    # which this engine keeps root-only. This is deliberately the one rootful
    # container daemon: it is needed by that plugin and never by the podman or
    # rootless-docker tooling above.
    systemd.services.docker = {
      description = "Docker Application Container Engine";
      documentation = [ "https://docs.docker.com" ];
      wantedBy = [ "multi-user.target" ];
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      serviceConfig = {
        Type = "notify";
        ExecStart = "${pkgs.docker}/bin/dockerd";
        ExecReload = "/bin/kill -s HUP $MAINPID";
        Restart = "always";
        RestartSec = "2s";
        LimitNOFILE = 1048576;
        LimitNPROC = "infinity";
        LimitCORE = "infinity";
        TasksMax = "infinity";
        Delegate = "yes";
        KillMode = "mixed";
      };
    };

    # Determinate Nix already runs its own store collector, which frees
    # unreachable paths on a regular schedule. It does not expire profile
    # generations, so this unit only removes old system-manager and root
    # generation links; the next Determinate collection reclaims their paths.
    # The user's Home Manager timer handles the profiles under /home/mei,
    # because a root collector does not scan that directory.
    systemd.services.nix-generation-expire = {
      description = "Expire old system-manager and root Nix generations";
      startAt = "monthly";
      serviceConfig = {
        Type = "oneshot";
        Nice = 19;
        IOSchedulingClass = "idle";
        ExecStart = pkgs.writeShellScript "nix-generation-expire" ''
          set -eu

          nix_env=/nix/var/nix/profiles/default/bin/nix-env
          system_manager_profile=/nix/var/nix/profiles/system-manager-profiles/system-manager
          root_profile=/nix/var/nix/profiles/per-user/root/profile
          status=0

          if [ -L "$system_manager_profile" ]; then
            if ! "$nix_env" --profile "$system_manager_profile" --delete-generations +5; then
              echo "nix-generation-expire: could not prune the system-manager profile" >&2
              status=1
            fi
          fi

          if [ -L "$root_profile" ]; then
            if ! "$nix_env" --profile "$root_profile" --delete-generations +5; then
              echo "nix-generation-expire: could not prune the root profile" >&2
              status=1
            fi
          fi

          exit "$status"
        '';
      };
    };

    systemd.timers.nix-generation-expire = {
      # The system-manager timer type reads these common unit options even
      # though systemd ignores them on a timer; leaving them undefined fails
      # the generated unit.
      startLimitBurst = 0;
      startLimitIntervalSec = 0;
      timerConfig = {
        Persistent = true;
        RandomizedDelaySec = "1h";
      };
    };
  };
}
