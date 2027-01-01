# The nixos fleet manual

This repository configures four personal machines and a separate live/install
medium from one Nix flake. Den owns the host and user entities and composes
aspects into classes. flake-parts owns the per-system outputs. The distro is its
own flake under `distro/`.

The design rule that everything else follows: hosts and users carry identity
data, aspects own behavior, and the flake exposes outputs. There is no machine
record, no per-host storage binding, and no second source for a key, a cache, or
a package pin.

## Hosts

| Host | System | Role | Applies with |
| --- | --- | --- | --- |
| `remembrance` | NixOS `x86_64-linux` | `workstation-role-linux` | `nix run .#build-switch` |
| `antagony` | NixOS `x86_64-linux` | `workstation-role-linux` | `nix run .#build-switch` |
| `entropy` | nix-darwin `aarch64-darwin` | `workstation-role-darwin` | `nix run .#build-switch` |
| `massive` | CachyOS `x86_64-linux` | standalone Home Manager plus `systemConfigs.massive` | `nix run .#home-switch` |

The users on the NixOS hosts share one account identity. The standalone host has
its own primary group, so its identity carries `gid = 1000` instead of the shared
`gid = 100`. Every host name comes from Den, which defaults `host.hostName` to
the entity name.

## Composition

The entity registry lives in `modules/aspects/inventory.nix` and holds only
identity data:

```nix
den.hosts.x86_64-linux = {
  remembrance.users.mei.identity = linuxIdentity;
  antagony.users.mei.identity = linuxIdentity;
};
den.hosts.aarch64-darwin.entropy.users.mei.identity = darwinIdentity;
den.homes.x86_64-linux.massive = {
  userName = "mei";
  homeDirectory = "/home/mei";
  identity = massiveIdentity;
};
```

`modules/aspects/schema.nix` adds the user `identity` option, the `nixos`,
`darwin`, and `homeManager` class payload options, and the standalone home's
`homeDirectory` option. A standalone home also receives its package set from the
shared nixpkgs policy, so overlays and pins apply there too.

Composition runs inward only:

```text
named host -> role -> platform -> feature aspects
```

The Linux side:

```nix
den.aspects.workstation-role-linux.includes = [
  den.aspects.linux-platform
  den.aspects.niri
  den.aspects.noctalia
  den.aspects.luciole
  den.aspects.linux-desktop
];

den.aspects.linux-platform.includes = [
  den.aspects.shared-policy
  den.aspects.nixos-base
  den.aspects.rootless-containers
  den.aspects.sops
  den.aspects.desktop-media
  den.aspects.x86-hardware
  den.aspects.rex
  den.aspects.herdr
  den.aspects.zellij
  den.aspects.omp
  den.aspects.dsh
  den.aspects.tern
];
```

The macOS side is the same shape:

```nix
den.aspects.workstation-role-darwin.includes = [
  den.aspects.darwin-platform
  den.aspects.darwin-dock
];
```

An aspect can carry a payload per class, and can include other aspects. A raw
module goes in `imports` when no aspect owns it:

```nix
den.aspects.noctalia = {
  nixos = {
    imports = [ inputs.noctalia.nixosModules.default ];
    programs.noctalia.enable = true;
  };
  homeManager = {
    imports = [ inputs.noctalia.homeModules.default ];
    programs.noctalia.enable = true;
  };
};
```

### How Home Manager content reaches a machine

The two kinds of machine deliver Home Manager content differently, and new
aspects have to fit the one they target.

- On NixOS hosts, Home Manager is a user service under the host. Host aspects
  hand modules to their users with `provides.to-users.homeManager`. The
  `linux-desktop` aspect provides `modules/nixos/home-manager.nix` this way, and
  `nix-plist-manager` and `darwin-home` do the same on Darwin. A plain
  `homeManager` payload on a role aspect reaches the standalone home, not the
  NixOS users.
- On the standalone host, `den.homes` evaluates the `massive` aspect directly.
  Its `homeManager` payload imports `modules/standalone-linux/home-manager.nix`
  with the home identity.

The `luciole` aspect shows both routes for one feature:

```nix
{ inputs, ... }:
let
  module = {
    imports = [ inputs.luciole.homeModules.default ];
    programs.luciole.enable = true;
  };
in
{
  den.aspects.luciole = {
    # NixOS workstations consume this through their users.
    provides.to-users.homeManager = module;
    # The standalone home consumes this directly.
    homeManager = module;
  };
}
```

### Add a host

1. Add the identity to `modules/aspects/inventory.nix` under `den.hosts` or
   `den.homes`.
2. Add `modules/aspects/<name>.nix` selecting the role and, for a NixOS or
   Darwin machine, the hardware facts.
3. Add `den.aspects.storage-labels` when the host installs to a disk.
4. Add the exact name to the expected sets in
   `tests/dendritic-config-eval.nix`.

### Add a feature

1. Add one flat `modules/aspects/<kebab-name>.nix`.
2. Put the implementation in the matching payload directory:
   `modules/nixos`, `modules/darwin`, `modules/linux`, `modules/shared`, or
   `modules/standalone-linux`.
3. Select it from a platform or role aggregator, not from a host directly.

A capability used by one host can stay inline in that host's aspect.

## Repository layout

```text
flake.nix              inputs and one mkFlake call
agent-settings.nix     agent rules, rendered by `nix build .#agent-settings`
agents/                the hand-drawn figure rules
modules/
  aspects/             the flat Den tree: hosts, roles, platforms, features
  flake/               flake-parts outputs: apps, checks, packages, systems
  nixos/               NixOS payload, including the NixOS Home Manager module
  linux/               Linux Home Manager payload shared by three hosts
  shared/              cross-platform Home Manager payload
  darwin/              nix-darwin payload and macOS Home Manager module
  standalone-linux/    Home Manager and system-manager layer for massive
distro/                separate flake: ISO, installer, live and installed profiles
apps/<system>/         committed build, build-switch, and clean scripts
lib/                   keys, caches, nixpkgs policy
pkgs/                  repo-local derivations
tests/, distro/tests/  evaluation and architecture checks
tools/zix/             the developer CLI, its own flake
docs/                  this manual and the logo
```

`flake.nix` holds no `nixosSystem`, `darwinSystem`, or
`homeManagerConfiguration` call. Den creates the configurations and
`modules/flake` creates the outputs.

## Shared policy

Three files provide the fleet-wide facts.

### `lib/nixpkgs.nix`

The nixpkgs policy has three jobs:

- It allows a short, name-only list of unfree packages: `android-studio`,
  `google-chrome`, `obsidian`, `postman`, `raycast`, `spotify`, `steam`,
  `terraform`, `unrar`, and `vagrant`.
- It applies the overlays every host shares. `ghostty-bin` provides the signed
  macOS DMG because upstream's source package does not build there. The zix pin
  overlay applies `zix/managed/pins.json` through nixpkgs-multiverse.
  `rustSystemLibsOverlay` adds the system library inputs that the current
  nixpkgs cargo setup hook requires for `fnm`, `tectonic-unwrapped`, and `yaak`.
- It exposes `mkPkgs`, the single package-set constructor. NixOS, nix-darwin,
  the standalone home, and the flake apps all use it.

### `lib/nix-caches.nix`

One substituter list for every host: `noctalia.cachix.org`,
`nix-community.cachix.org`, and `cache.nixos.org`, with their public keys. The
NixOS hosts and the standalone system layer both read it.

### `lib/keys.nix`

One public key, the fleet GitHub key. The user and root authorize it on NixOS
and Darwin hosts. The distro profile empties both lists, so the live and
installed media trust no personal key until an operator adds one.

### Storage labels

Installed NixOS systems never name a disk. `modules/nixos/storage-labels.nix`
mounts a fixed label contract:

| Label | Filesystem | Mount |
| --- | --- | --- |
| `NIXBOOT` | FAT32 | `/boot` |
| `NIXROOT` | Btrfs `@root` | `/` |
| `NIXROOT` | Btrfs `@home` | `/home` |
| `NIXROOT` | Btrfs `@nix` | `/nix` |
| `NIXROOT` | Btrfs `@log` | `/var/log` |

The installer creates those labels on any eligible disk, so the same closure
boots from any of them. The live profile sets `my.storage.labels.enable = false`
because its root is the medium. No module carries a disk ID, UUID, or disko
device.

## NixOS workstations

`modules/nixos/system.nix` is the shared NixOS base. It reads the host and user
from the entity and owns:

- systemd-boot with a 42-generation limit, the latest kernel, and `zfs.forceImportRoot = false` because the fleet does not use ZFS;
- the Noctalia greeter through greetd, with `Niri` preselected and the greeter pointed at the session desktop files;
- OpenSSH with the fleet key for the user and root;
- Tailscale and Syncthing, with Syncthing limited to LAN discovery and configured under the user's home;
- WirePlumber, NetworkManager, power-profiles-daemon, UPower, libinput, gvfs, tumbler, Bluetooth, and processor microcode;
- the user's `i2c` and `video` groups, and a NOPASSWD rule for `reboot`;
- fonts, `gitFull`, and `stateVersion = "21.05"`. Leave the state version alone.

Home Manager content comes from `modules/nixos/home-manager.nix`, which imports
`modules/linux/home-manager.nix` and then adds the NixOS package list. The
`linux-desktop` aspect supplies it to every user of the host:

```nix
provides.to-users.homeManager = import ../nixos/home-manager.nix;
```

That module sets the username, home directory, package list, managed files,
GTK theme, udiskie, and gpg. `useGlobalPkgs` and `useUserPackages` are on, and
collisions are backed up with `backupFileExtension = "before-home-manager"`.

The user aspect (`modules/aspects/mei.nix`) carries the cross-platform Home
Manager payload and three activation scripts that run after `writeBoundary`:

- `installGithubSshKey` decrypts the escrowed GitHub key with sops and installs
  `~/.ssh/id_github` with mode 0600. It validates the key with `ssh-keygen`
  first, never overwrites an existing `id_ed25519`, and never fails a switch.
- `setupGitSigningKey` generates the per-machine signing key once and refreshes
  `~/.ssh/allowed_signers`.
- `fixSshConfigPermissions` runs after `linkGeneration` and replaces the
  Home Manager store link at `~/.ssh/config` with a user-owned 0600 copy.
  OpenSSH rejects the store link inside a user namespace with "Bad owner or
  permissions", which otherwise breaks `git push` from FHS wrappers and
  sandboxes. The Home Manager entry carries `force = true` so the next switch
  treats the copy as replaceable.

Nushell is the login shell and Bash is the fallback. Zsh is not a configured
login shell, but it is still part of the repository: the Powerlevel10k config
at `modules/shared/config/p10k.zsh` is kept on purpose, and zsh remains
installed on the CachyOS and macOS hosts. The Nushell prompt reproduces the
Powerlevel10k lean style with Catppuccin Mocha colors from
`modules/shared/config/nushell/prompt.nu`. The Nushell PATH lists
the nix profiles plus `/run/wrappers/bin`, `/run/system-manager/sw/bin`, and
`/usr/bin`, so `sudo` and `run0` resolve even when a GUI launcher hands the shell
a reduced environment. `nix run .#build-switch` prepends the wrapper and system
directories as well, because nh calls `sudo` by name.

## The macOS host

`entropy` composes `darwin-platform` (`shared-policy`, `darwin-base`,
`nix-plist-manager`, `sops`, `darwin-home`, `rex`, `herdr`, `zellij`, `omp`,
`dsh`, `tern`) with `darwin-dock`.

- `modules/darwin/base.nix` sets the Nix settings (automatic store optimisation,
  free-space thresholds, the shared caches, weekly garbage collection), enables
  Remote Login for the fleet key, runs Tailscale as a LaunchDaemon, loads the
  package set at system level so nix-darwin copies app bundles into
  `/Applications/Nix Apps`, and runs OmniWM at login. The `nix-gc` launchd job
  also runs at load and logs to `/var/log/nix-gc.log`.
- `nix-plist-manager` is the only author of the macOS preference keys it
  manages. `modules/darwin/mac-settings-{system,user}.nix` hold those keys.
  `system.defaults` keeps the remaining settings.
- `modules/darwin/user-home.nix` is the Home Manager module, with a backup
  command that never clobbers an earlier backup.
- `modules/darwin/packages.nix` starts from the shared package list and adds the
  macOS-only apps, including the local `ghostty-bin` DMG, OmniWM, and Steam,
  plus colima for the Docker engine's Lima VM.
- `nix run .#build-switch` runs `darwin-rebuild switch` through sudo.

There is no Homebrew in this configuration. Look packages up with `mcp-nixos` or
the unstable package index before adding them.

## massive, the standalone Linux host

`massive` runs CachyOS. Home Manager owns the user payload; system-manager owns
the system state that Home Manager cannot reach on a foreign distribution.
`massive` is the only host with a system layer outside NixOS.

### The system-manager layer

`systemConfigs.massive` is built from `modules/standalone-linux/system.nix`,
`cachyos.nix`, `nightjar.nix`, `openrgb.nix`, `rubylight.nix`, and `ssh.nix`.
It owns:

- the static hostname, applied to the file, the kernel, and systemd-hostnamed;
- `tailscaled` from nixpkgs, on the distribution's socket and state paths;
- `/run/opengl-driver`, a symlink to a `buildEnv` of Mesa, libglvnd, and the
  VA-API drivers;
- `/etc/nix/nix.custom.conf`, with `trusted-users = root @wheel` and the shared
  substituter list;
- the locale, timezone, and virtual console files;
- the 970 EVO data disk at `/mnt/970`, with a oneshot that gives the desktop
  user ownership;
- the login account, its Nushell shell, and `/etc/shells`;
- the OpenSSH server, its fleet-key authorization, and its ufw rule;
- `/etc/ssh/ssh_config`, without the distribution's `ssh_config.d` include,
  because OpenSSH rejects the root-owned systemd SSH proxy drop-in inside a
  user namespace sandbox;
- the `unix_chkpwd` PAM helper wrapper;
- the CachyOS pacman bootstrap, fish and SDDM removal, and snapper retention;
- the greetd configuration, Noctalia Greeter packages, and display-manager
  alias to its unit;
- OpenRGB with generated udev rules and `i2c-dev`;
- a Steam PATH drop-in, the gaming autologin and journal settings, the
  Rubylight kernel, udev and ufw reconciliation, and the Nightjar controller
  udev rule;
- Docker's log rotation and a monthly system-manager generation expiry.

The `massive` SSH daemon uses the system-manager OpenSSH module. Password and
keyboard-interactive authentication are off, the fleet key is authorized for
`mei`, and the `ssh-firewall` unit allows TCP 22 only on `tailscale0`. The
host's tailnet node is `massive-1.tailf8e61e.ts.net`; Home Manager maps
`ssh massive` to that node on every host.

Apply it from the repository root:

```bash
nix run github:numtide/system-manager -- switch --flake .#massive --sudo
```

The kernel, the bootloader, and pacman stay with CachyOS. Packages declared in
`standalone.cachyos.packages` are reconciled by a unit, not installed by
system-manager.

GPU applications resolve EGL and GL through `/run/opengl-driver`. NixOS creates
that path from `hardware.graphics`; CachyOS does not, so the system layer writes
the tmpfiles rule itself and a reboot creates the symlink. Home Manager's
`targets.genericLinux.gpu` is off for the same reason.

A GPU reset can kill the compositor. `amdgpu-coredump` reads the kernel dump
from `/sys/class/devcoredump` and writes it under `/var/lib/amdgpu-coredump`.
The journal is persistent and capped at 1 GB. greetd autologins Niri at boot;
when a session ends it returns to the Noctalia Greeter. A GPU reset therefore
costs one login.

### Home Manager on massive

`modules/standalone-linux/home-manager.nix` imports the shared Linux payload
and adds:

- the shared, Linux, and standalone package lists;
- container policy files under `~/.config/containers` because CachyOS ships no
  podman policy;
- a Steam wrapper that clears the Nix library path and uses host tools;
- session variables, including `BROWSER`, `QT_QPA_PLATFORMTHEME`,
  `GTK_THEME`, and a pinned Java 21 home for Android builds;
- `targets.genericLinux` with the GPU target off;
- fontconfig defaults that make `sans-serif` resolve to Fira Sans.

The system-manager switch and the Home Manager switch are separate:

```bash
nix run github:numtide/system-manager -- switch --flake .#massive --sudo
nix run .#home-switch
```

### Disk space, generations, and snapshots

`/nix` is still a directory inside the CachyOS `@` subvolume, unlike the NixOS
hosts, which mount `@nix` separately. Snapper snapshots `/`, so a snapshot
keeps the Nix store blocks that existed when it was taken. Deleting a store
path then frees nothing until the snapshot is deleted. This layout is the
structural reason the store grew past 100 GB; generation expiry and retention
bound it, but moving `/nix` to `@nix` is the durable fix. That move is an
offline rescue operation, not a system-manager unit: a managed `/nix.mount`
would be stopped during a switch, and the host-owned fstab must carry the
mount. Keep the existing pre-migration snapshots until the copy is verified,
and delete them only after the new layout boots.

Three jobs keep the current layout bounded:

- Home Manager's `nix.gc` timer runs weekly as `mei` with
  `--delete-older-than 14d`. Nix scans `~/.local/state/nix/profiles`, so this
  expires both the Home Manager and `nix profile` generations, then collects
  unreachable paths. The current generation and the newest generation older
  than the cutoff survive.
- `nix-generation-expire` runs monthly as root and keeps the five newest
  system-manager and root generations. It does not run a full collector;
  Determinate Nix already runs its own store collector, and the Home Manager
  timer runs the user-side collector.
- `snapper-retention` sets `NUMBER_LIMIT=4` and `NUMBER_LIMIT_IMPORTANT=3`
  through `snapper set-config`. Four normal snapshots are two snap-pac
  pre/post pairs. The distribution's hourly `snapper-cleanup.timer` enforces
  the limits; the unit sets the keys when system-manager activates it.

The Home Manager timer is a user timer, so it runs while the user manager is
active; `Persistent=true` catches up at the next login. The root timer runs
without a session.

Reboot once after the first switch that adds these units, so systemd starts
the new services and timer. Later changes to the managed files are picked up
on the next boot or when the unit is started explicitly.

Lowering retention alone does not reclaim the current 100 GB. The newest
snapshot contains the current store, so it pins the blocks that generation
expiry makes unreachable. To reclaim them, expire the generations, collect,
take a fresh post-cleanup snapshot, and delete every older snapshot:

```bash
# 1. Expire and collect the user profiles.
nix-collect-garbage --delete-older-than 14d

# 2. Expire the system-manager profiles and collect the store.
sudo /nix/var/nix/profiles/default/bin/nix-env \
  --profile /nix/var/nix/profiles/system-manager-profiles/system-manager \
  --delete-generations +5
sudo /nix/var/nix/profiles/default/bin/nix-store --gc

# 3. Keep one snapshot of the cleaned tree, then delete the old ones.
sudo snapper -c root create -d "post-nix-cleanup"
sudo snapper -c root list
sudo snapper -c root delete --sync <first>-<last>
```

The first command removes the old Home Manager and `nix profile` generations;
the root commands remove the old system-manager links and collect their paths.
The new snapshot is the highest number. Delete the range from the oldest
snapshot up to the number before it; if the new snapshot is 67 and the oldest
is 57, delete `57-66`. If the list has gaps, delete the remaining old numbers
one at a time. Deleting those snapshots gives up rollback to the pre-cleanup
states, which is the trade for freeing their blocks. Run this when no switch
or package transaction is active. Measure with `df -h /` and
`sudo snapper -c root list` before and after.

#### Fresh install: create `@nix` before Nix

On the next CachyOS install, clone the repository and run the bootstrap script
before the Nix installer:

```bash
git clone <repo> ~/nixos
sudo bash ~/nixos/modules/standalone-linux/bootstrap-nix-subvolume.sh
```

The script creates `@nix`, adds a host-owned `/nix` entry to `/etc/fstab`, and
mounts it. The Nix installer then writes its store into that subvolume. The
script refuses once `/nix/store` exists, so it cannot be used as a live
migration. After Nix and the two switches, reboot once, then `nix-store-layout`
reports whether the running host uses `@nix`; check it with
`journalctl -u nix-store-layout -b`.

#### Moving `/nix` to `@nix` (manual, offline)

The structural fix is a separate `@nix` subvolume, which btrfs excludes from
snapshots of `@`. It is not automated because a failed `/nix` mount breaks
every Nix-built login shell and system-manager itself, and because the copy
needs the daemon stopped. The outline:

1. Boot a rescue medium and mount the btrfs top level (`subvolid=5`).
2. Create `@nix` and mount `@` and `@nix`. The rescue boot keeps the installed
   `nix-daemon` and user sessions off the store.
3. Copy with `cp -a --reflink=always /mnt/old/nix/. /mnt/new/`. Reflink shares
   extents on the same filesystem, so the store does not need a second full
   copy's worth of free space.
4. Move the old directory aside, create an empty `/nix` mountpoint, add
   `UUID=... /nix btrfs subvol=@nix,noatime,compress=zstd:1 0 0` to
   `/etc/fstab`, and reboot.
5. Verify `findmnt -T /nix` shows `subvol=/@nix`, then run `nix doctor` and
   `nix-store --verify --check-contents`. Delete the old directory, delete
   every pre-migration snapshot, and collect.

The locale, timezone, and virtual console are managed files. `localectl` and
`timedatectl` can still change them at runtime, but the next system-manager
switch replaces those edits. Change `modules/standalone-linux/system.nix`
instead. Docker's json-file logs are capped at 10 MB per file and three files;
restart Docker once after the first switch that writes
`/etc/docker/daemon.json`. The cap applies to new containers; recreate an
existing container to change its log driver.

### Gaming

Game launchers stay host-native. Steam and Heroic come from CachyOS. NixOS
hosts take Hydra from nixpkgs so a switch does not compile the pinned Rust
client. On massive, Hydra is built in `pkgs/hydralauncher.nix` from the main
branch source pinned as the tack `hydra` input. The build takes the prebuilt
helper files from the v5.0.4 release package: Legendary, the Epic prerequisite
runner, 7-Zip, the overlay libraries and the save-stats parser. The wrapper
clears `LD_LIBRARY_PATH` and `LD_PRELOAD` and points Hydra at the Nix Python
for its bundled `umu-run`. Games launched from Hydra keep the `PROTONPATH`
from its settings and use the host graphics stack.

On massive, run `tack update hydra` to move the source pin. The sidecar release
and hash in `pkgs/hydralauncher.nix` move with a new upstream release.

```bash
pid=$(pgrep -f 'LOP-Win64-Shipping.exe' | head -1)
grep -E 'libvulkan_radeon|mesa' /proc/"$pid"/maps | head
```

A game process that names `/nix/store/*-mesa-*` is still on the old path.

`game-trainer` reads the running game's environment and starts a trainer or
Cheat Engine in that Wine or Proton prefix. Create the writable config once,
then name entries in `~/.config/game-trainer/games.conf`:

```ini
[LOP-Win64-Shipping.exe]
trainer=/home/mei/Downloads/Lies of P v1.2-v1.8 Plus 25 Trainer.exe
```

With the game running, press `Super+ALT+T`. Cheat Engine needs Yama
`ptrace_scope = 0`; the system layer writes
`/etc/sysctl.d/99-gaming-ptrace.conf` and applies it at boot and whenever the
managed file changes.

`gaming-health` prints Vulkan details, the Nix driver tree, Niri outputs, and
detected games after a host update. Snap-pac, snapper, and limine-snapper-sync
create and expose pre-update snapshots. A failed graphics update is rolled back
from the pre-update Limine entry before trying again.

Trainers and Cheat Engine are for single-player offline games. Online and
anti-cheat games are not supported.

## Game streaming

`modules/aspects/rubylight.nix` installs the Rubylight host on every Linux
host, and `modules/aspects/nightjar.nix` installs the Nightjar client on the
Linux hosts and the Mac. Rubylight runs as a systemd user service and starts
with the graphical session. The Niri startup hook imports `WAYLAND_DISPLAY`
and the other session variables into the user manager and restarts the service
once the compositor is ready. When the NVIDIA kernel driver is nouveau, the
Nightjar wrapper disables its Vulkan video path so it stays on OpenGL and
VA-API instead of opening the NVIDIA GPU.

NixOS opens TCP 47984, 47989, 47990, 47991, 48010 and 8000, UDP 47998
through 48010, UDP 8001 through 8005 for WebRTC media and guest media, UDP
8000 for WebRTC discovery, and UDP 5353 for mDNS discovery. On `massive`, the
`rubylight-firewall` unit adds the same rules to ufw when ufw is active, and
the `rubylight-udev-reload` unit loads `uinput` and `uhid` and reloads the udev
rules. On NixOS, `hardware.graphics.extraPackages` includes
`intel-media-driver` for VA-API encoding on Intel GPUs, and
`pkgs/rubylight-vdisplay.nix` builds and loads Rubylight's virtual display
module for the host kernel. The `rubylight` group owns the virtual display
device; local seat users reach it through uaccess. On a hybrid NVIDIA host
running nouveau, choose the Intel GPU under Graphics card so the stream uses
VA-API instead of unavailable NVENC. The unit omits upstream's
`--service-stop-source systemd` flag because that path calls
`/usr/bin/systemctl`, which NixOS does not provide; the pre-login boot target is
not used here.

Open `https://localhost:47990` on the host, set a password, then pair a device
from the console with the PIN Nightjar shows. Nightjar keeps its settings in
`~/.config/nightjar` on Linux and `~/Library/Application Support/Nightjar` on
macOS. Rubylight keeps settings and pairings in `~/.config/rubylight` and
`~/.local/share/rubylight`. In-app updates stay off: the Rubylight package
leaves out its release-package marker, so update `pkgs/rubylight.nix` and
`pkgs/nightjar.nix` with the flake.

The Rubylight unit sets `webrtc_server = true` in `sunshine.conf` when the
setting is absent; the console remains the authority after that. Open
`https://<PC address>:47991/play` in a TV or console browser, accept the
self-signed certificate, and enter the four-digit PIN under Devices. The
console's Stream in the browser page uses the same WebRTC server and media
port UDP 8001. Signalling uses TCP 8000 and discovery uses UDP 8000.

Rubylight and Nightjar also work over Tailscale from outside the house. Use
the PC's Tailscale address or `massive-1.tailf8e61e.ts.net`; LAN discovery
does not cross the tailnet, so add the PC by address. The firewall ports are
already open on all interfaces, and Rubylight accepts Tailscale peers for
Moonlight, Nightjar, the console, and the `/play` page.

## The desktop session

Niri is the compositor and Noctalia is the single authority for the bar,
notifications, screen lock, and wallpaper. The session does not start a second
shell, bar, notification daemon, wallpaper daemon, or lockscreen. The retired
surfaces are Dunst, Polybar, Waybar, Mako, Rofi, Picom, BSPWM, SXHKD, i3lock,
and awww/swww.

- The Noctalia aspect imports the upstream NixOS and Home Manager modules.
  `modules/nixos/files.nix` remains the single owner of the NixOS
  `config.toml`.
- Niri's lock binding calls `noctalia msg screen-lock`.
- The standalone unit sets `X-SwitchMethod=keep-old`, so a Home Manager switch
  leaves the running shell alone. The new unit takes over at the next session
  or service start.
- The config sets `launch_apps_as_systemd_services = true`, so applications
  started from Noctalia run in their own units rather than in the shell's
  cgroup.

External monitor brightness uses DDC/CI. `modules/standalone-linux/openrgb.nix`
writes `/etc/modules-load.d/i2c-dev.conf` and udev rules with `uaccess`, and the
Noctalia config enables `enable_ddcutil`. Check it with:

```bash
ls /dev/i2c-*
ddcutil detect
```

Do not restart Niri or Noctalia just to test DDC access. Toggle the brightness
setting in the Noctalia UI if it needs a refresh.

Every Linux host uses Noctalia Greeter through greetd. The NixOS hosts configure
it through the nixpkgs module, and massive configures greetd and the greeter
files through system-manager.

## Applications, media, and browsers

The package lists are the source of truth. `modules/shared/packages.nix` covers
cross-platform tools, `modules/linux/packages.nix` covers Linux desktop
applications, `modules/nixos/packages.nix` covers NixOS-only tools,
`modules/standalone-linux/packages.nix` covers the CachyOS host, and
`modules/darwin/packages.nix` covers macOS. `zix` manages package-list edits
through the manifest.

- Zen Browser runs from the `zen-browser` flake input with a declarative profile
  fragment. Spaces, pins, settings, and policies stay declarative; cookies,
  history, sessions, and extension state do not. On Linux, Sine is the mod
  manager; macOS leaves Sine off because its bootloader cannot be injected into
  the signed app. A Home Manager activation removes the retired Tidy Tabs mod
  entry and directory from existing profiles. The profile's `userChrome.css`
  and `userContent.css` are managed stubs, and transparent browser windows are
  off, so old theme imports and transparent page bodies cannot show the dark
  window.
- Helium comes from the `helium` input through `pkgs/helium.nix`. The wrapper
  replaces the AppImage's bundled fontconfig with the Nix one and points it at a
  generated `FONTCONFIG_FILE`. The bwrap sandbox binds the host `/etc/fonts` but
  replaces `/usr`, so a foreign distro resolves browser UI text to whichever
  font fontconfig finds first; on CachyOS that was an icon font. Both browser
  profiles stay unmanaged.
- Luciole is the Noctalia Wayland file manager. The `luciole` aspect installs
  the upstream Home Manager module on the Linux hosts. The Linux package list
  also carries its runtime helpers: `ffmpegthumbnailer` for video thumbnails,
  `poppler-utils` for PDF thumbnails, `_7zz` for encrypted archives, and
  `xdg-terminal-exec` for terminal actions. NixOS enables gvfs for Trash and
  network locations.
- Rex comes from the `rex` flake input through `modules/aspects/rex.nix`. The
  Mac gets the official rex client with its terminfo entry and ssh guard.
  The Linux hosts use Rex Rune from the `rex-rune` pin as their client, keep
  the terminfo entry and ssh guard from the official package, and run the
  personal Rex server as a systemd user unit. The Rex app owns the server on
  macOS.
- Zellij comes from `modules/aspects/zellij.nix`, which enables the Home
  Manager module on every host with its default colours, Nushell, custom
  layouts, and a keymap layered over the default preset.
- NixOS Ghostty loads the same Catppuccin Mocha configuration as the
  standalone host, with `nu --login` as its shell.
- omp comes from the `omp` flake input through `modules/aspects/omp.nix`. The
  upstream Home Manager module installs the prebuilt coding agent on every
  host.
- Tern comes from `pkgs/tern.nix` through `modules/aspects/tern.nix`. The
  package wraps the published Linux archive and macOS app bundle, with the
  display, audio, and WebKit libraries Tern loads at run time on Linux.
- Aeri comes from `pkgs/aeri.nix` through `modules/aspects/aeri.nix`. The
   package wraps the published Linux binary and macOS app bundle; on Linux the
   wrapper supplies WebKitGTK, GTK, GStreamer, and ALSA, and on macOS nix-darwin
   copies the app bundle into `/Applications/Nix Apps`.
- Zed comes from nixpkgs through `pkgs/zed-editor.nix`. On a Linux host with
   both an Intel GPU and a nouveau NVIDIA GPU, the wrapper points Vulkan at the
   Intel ICD; otherwise Zed picks the NVIDIA adapter and blocks in the nouveau
   driver before mapping a window.
- DeepSeek Harness comes from the `deepseek-harness` flake input through
  `modules/aspects/dsh.nix`. The upstream Home Manager module installs `dsh`
  and a managed `nix-tui` profile with `pkgs.dsh.bundles.tui`; `dsh-tui`
  launches that profile. The shared overlay in `lib/nixpkgs.nix` provides
  `pkgs.dsh` on every host. Managed profiles restore `cordis.patch.yml` from
  Nix on each run, so settings made in the TUI are not kept; put them in
  `programs.dsh.profiles.tui.patch` or change the profile mode to mutable.
- Herdr installs the `herdr` TUI, the `herdr-desktop` app, and the
  `herdr-core` runtime (`hc`) on every host. `pkgs/herdr-layouts.nix` pins
  seven layouts from six repositories (Lisa and Lisa Airbrush, Kaiju, Orrery,
  Herdr T3, Power Tools, and World of Codecraft), with their themes, mods, and
  assets. Activation copies them as real files into `~/.config/herdr-app`,
  because Herdr loads images and hot reloads mods only from real files, and
  merges missing shortcuts into `keys.json` without replacing existing
  bindings. Herdr writes `keys.json` on first launch, so a fresh install needs
  another `home-switch` after that. The TUI config skips onboarding and uses
  Nushell.
- Steam is a local DMG package from `pkgs/steam.nix` because nixpkgs' `steam`
  is the Linux FHS wrapper. The signed bootstrap downloads the full client
  into `~/Library/Application Support/Steam` on first launch.
- Docker CLI and compose come from the shared package list on every host. The
  NixOS workstations run the rootless dockerd through `rootless-containers`;
  the Mac has no native daemon, so `colima start` brings up the engine in a
  Lima VM and the CLI talks to it there.
- `uv` is in the shared package list, so every host has it.
- Calibre has a split: preferences such as save-to-disk templates and
  metadata-source behavior are managed files under `~/.config/calibre`, while
  files that carry machine paths, UUIDs, or history stay outside Home Manager.
  Install the private ones manually with `install -m 0600`.
- Kavita's appsettings are not committed. Keep the real file in an ignored
  local tree and install it by hand; the tracked template is
  `modules/standalone-linux/templates/kavita-appsettings.example.json`.

## Secrets, SSH, and signing

One ed25519 keypair is the GitHub identity of the fleet. The private half is
escrowed in `secrets/github-ssh.yaml`, represented by the `&github` age
recipient in `.sops.yaml`, and installed as `~/.ssh/id_github` (0600) by Home
Manager activation. The public half is `lib/keys.nix`'s `github` entry. The
NixOS and Darwin hosts authorize that key for the user and root; the distro
authorizes nothing.

The age identity that decrypts the store is `~/.config/sops/age/keys.txt`, or
`$SOPS_AGE_KEY_FILE`. A new machine needs that file before the first switch.
Without it the activation warns and leaves `~/.ssh` untouched. The store must be
committed for evaluation to see it. The same key is `sops.age.sshKeyPaths` on
NixOS and Darwin, derived from `~/.ssh/id_ed25519`.

Rotation touches three places: `lib/keys.nix`, the sops store, and the GitHub
registration. Re-derive the recipient with `ssh-to-age < ~/.ssh/id_github.pub`,
reseal the store, update the public key, register the new half with `gh ssh-key
add`, delete the old entry, then switch every host.

Git signing uses a per-machine key generated once by activation. The public half
goes to `~/.ssh/allowed_signers`, and `gpg.ssh.allowedSignersFile` points there.
Commits are SSH-signed.

A fresh host also needs `github.com` in `~/.ssh/known_hosts` before
`git pull` works over SSH. There is no managed known_hosts; run
`ssh -T git@github.com` once and accept the host key.

The full sops workflow and recipient list live in `secrets/README.md`.

## Updates and switches

`nix run .#update` refreshes the flake inputs and then runs the repository-local
updaters. The local updater covers the Linux Home Manager theme sources
(`garuda-dr460nized`, `beautyline`, and `candy-icons`) and rewrites their commit
URLs and hashes in `modules/linux/home-manager.nix`.

```bash
nix run .#update                                # pins plus theme pins
nix run .#update -- nixpkgs home-manager        # selected inputs
nix run .#update -- --flake-only                # skip the local updaters
nix run .#update -- --local-only --package linux-home-sources
```

Pins live in `.tack/pins.toml` and are locked in `.tack/pins.lock.json`;
`flake.nix` declares no inputs. `nixpkgs` and `home-manager` are frozen, so a
move has to name them:

```bash
tack look                     # what would move, without writing the lock
nix run .#update -- nixpkgs   # move nixpkgs on purpose
tack freeze home-manager      # gate a pin; `tack unfreeze` re-opens it
```

The distro needs no pin of its own. A path input carries no lock, but the tack
pins travel inside the path, so the ISO builds from the fleet's nixpkgs and the
old two-pin rule is gone. Keep `.tack/` git-tracked: Nix cannot see an
untracked resolver.

Several bumps need a follow-up:

- New untracked files are invisible to a `git+file` flake. Stage a new aspect
  or module with `git add` before `nix build` or `nix flake check` can see it.
- `cargoUseSystemLibs` now drives every Rust build. When a package's dependency
  tree needs a system library the package does not declare, add the input to
  `rustSystemLibsOverlay` in `lib/nixpkgs.nix`.
- The theme updater records hashes for the archived theme trees. If a different
  machine records values that do not match the archives served here, re-run the
  local updater and commit the reproducible values.
- nixpkgs can mark a propagated dependency insecure. The current audited
  exception is `python-jose` through `glances`; keep the policy assertion in
  `tests/dendritic-config-eval.nix` in step.

### Switches

```bash
nix run .#build              # build the current host, change nothing
nix run .#build-switch       # NixOS: nh os switch; Darwin: darwin-rebuild switch
nix run .#home-switch        # standalone Home Manager only
nix run .#nh -- os dry-build # print the activation diff
nix run .#home-news          # Home Manager news for the current generation
nix run .#search-pkgs -- gdb # search stable and unstable nixpkgs
nix run .#clean              # drop generations older than seven days
```

The bare `home-manager news` command reads `~/.config/home-manager/home.nix`,
which this standalone configuration does not use. `nix run .#home-news` passes
`--flake` and the current host for you; `home-manager news --flake
<checkout>#massive` is the same call by hand.

`build` and `build-switch` infer the current hostname and refuse to fall back to
another host. `home-switch` selects the only standalone home. `zix switch HOST`
wraps the same commands, and `zix check` runs the quick suite.

### Checks

```bash
nix flake check --all-systems --no-build
bash tests/dendritic-architecture.sh
bash tests/dendritic-boundaries.sh
bash tests/dendritic-apps.sh
bash tests/dendritic-shells.sh
bash tests/script-args.sh
bash tests/prose.sh
bash tests/zix.sh
nix-instantiate --eval --strict --expr 'import ./tests/dendritic-config-eval.nix {}'

cd distro
nix flake check
nix build .#checks.x86_64-linux.installer-disk-vm
```

`nix run .#build` is the full local build check. `nix run .#agent-settings`
renders the merged agent rules, and `bash tests/prose.sh` enforces the prose
rules for every markdown and Nix file.

## The distro flake

`distro/` owns one live ISO and four installed variants, one per host and
encryption choice. They extend the real `remembrance` and `antagony`
workstation configurations; the distro is not a second desktop role.

- `nixosConfigurations.installed-<host>-<plain|luks>` adds the distro identity
  and a mutable user so the installer can set a password, then keeps SSH on.
  The first boot is the named host. The only difference between plain and
  encrypted is the initrd LUKS device; the disk layout is the installer's.
- `nixosConfigurations.installed` is the default alias for
  `installed-remembrance-plain`.
- `nixosConfigurations.live` adds a tmpfs root, autologin as the live user,
  passwordless sudo, and turns off the personal keys, Tailscale, Syncthing, and
  label mounts.
- `iso.live` adds the ISO plumbing, the installer packages, all four installed
  toplevels, and the flake source. Store dedup makes the four cheap: the hosts
  differ only in hostname and plain and encrypted differ only in boot config.

The installer writes the label contract from the storage section:

- GPT partition 1: 1 GiB, type `EF00`, partlabel `NIXBOOT`, FAT32 label
  `NIXBOOT`. It is never encrypted, so the firmware can read it.
- GPT partition 2, plain: the remainder, type `8300`, partlabel `NIXROOT`,
  Btrfs label `NIXROOT`.
- GPT partition 2, encrypted: the remainder, type `8300`, partlabel `NIXCRYPT`,
  a LUKS2 container labelled `NIXCRYPT`; inside it a Btrfs label `NIXROOT`.
- Btrfs subvolumes `@root`, `@home`, `@nix`, and `@log`, on the partition or on
  the mapper.
- `distro/modules/encrypted.nix` sets
  `boot.initrd.luks.devices.nixroot.device = "/dev/disk/by-label/NIXCRYPT"`;
  the root filesystem device stays `by-label/NIXROOT` because udev labels the
  Btrfs on the mapper. The installer opens the mapper as `nixroot` too.

### Build and install

```bash
nix build ./distro#iso.live
sudo dd if=result/iso/*.iso of=/dev/sdX bs=4M status=progress oflag=sync
```

The live ISO needs UEFI, at least 16 GiB, and a non-live disk. Boot the medium,
wait for Niri, and the graphical installer opens. It asks, in order, which host
this is, whether to encrypt the disk, which disk to erase, the login password,
and (when encrypting) the LUKS passphrase twice. The console installer asks the
same questions:

```bash
sudo nixos-install-tui
sudo nixos-install-tui --list-disks                 # JSON list of eligible disks
sudo nixos-install-tui --list-hosts                 # JSON list of installed hosts
sudo nixos-install-tui --disk /dev/nvme0n1 --host remembrance --no-encrypt --yes
sudo nixos-install-tui --disk /dev/nvme0n1 --host antagony --encrypt --yes \
  --non-interactive --password-file /run/user/1000/password \
  --luks-password-file /run/user/1000/luks
sudo nixos-install-tui --test --disk /dev/vdb --host remembrance --no-encrypt
```

The installer rejects read-only disks, the live medium, USB transports, zram,
device-mapper devices, and disks below 16 GiB. It selects the prebuilt system
for the chosen host and encryption from a JSON map the wrapper carries, creates
the partitions and subvolumes (formatting the LUKS2 container and opening it
for the copy when encrypting), computes the selected closure's size and refuses
a disk that cannot hold it plus a ten percent margin, runs `nixos-install
--system` against that closure, sets the password, copies the flake source to
`/etc/nixos`, and unmounts. No network is needed.

Existing hosts use the same labels. Relabel root and ESP once before switching:

```bash
sudo btrfs filesystem label / NIXROOT
boot_dev=$(findmnt -no SOURCE /boot)
sudo umount /boot
sudo fatlabel "$boot_dev" NIXBOOT
sudo mount /boot
```

Two disks with `NIXROOT` make the boot ambiguous, so keep one system disk per
machine. A missing label drops the boot to emergency mode; relabel from the live
medium or install again.

After the install, rebuilds run from the target's `/etc/nixos` checkout:

```bash
sudo nixos-rebuild switch --flake /etc/nixos#remembrance
```

or use `nix run .#build-switch` from that checkout.

The distro does not cover Secure Boot, persistence or vaults, public release
hardening, a generic username, or the MeccanicOS extras.

## Tests and checks

| Check | What it pins |
| --- | --- |
| `tests/dendritic-architecture.sh` | flat aspects, entity shape, no machine authority, distro boundary |
| `tests/dendritic-boundaries.sh` | identity sources, no disk IDs, retired desktop stack |
| `tests/dendritic-apps.sh` | app inventory and the app wrapper contract |
| `tests/dendritic-shells.sh` | Nushell and Bash resolve to store paths |
| `tests/dendritic-config-eval.nix` | host evaluation, packages, policy, and the one insecure exception |
| `tests/script-args.sh` | `build-switch` host default and argument pass-through |
| `tests/prose.sh` | prose rules from `tools/check-prose.py` |
| `tests/zix.sh` | zix unit, fixture, and offline smoke tests |
| `distro/tests/config-eval.nix` | installed, live, and ISO contracts |
| `distro/tests/installer-disk-vm.nix` | partitioning and labels on a blank virtual disk |

The agent rules live in `agent-settings.nix` and are rendered by
`nix build .#agent-settings`. Read `AGENTS.md` before editing the repository.

## Known limits

- The distro is unverified on Secure Boot and LUKS2, and the live/installed
  profiles trust no personal SSH key until an operator adds one.
- `freecad` is paused until its dependency compiles against the pinned boost.
- ZFS is unused. The explicit `forceImportRoot = false` keeps nixpkgs quiet.
- A store link for `~/.ssh/config` fails inside user namespaces. Activation
  replaces it with a private copy; `git push` from an FHS wrapper or sandbox
  then works.
- Nix flake evaluation reads tracked files only. Stage new files before
  building.
- macOS app bundle appearance and the first Darwin activation are checked by
  hand; the darwin-uninstaller is disabled until its manual renderer matches
  nix-darwin.

## History

The repository started as a Flat or dendritic config for the two workstations,
then absorbed the macOS host. The April 2026 audit of the CachyOS laptop decided
which packages stay host-native and which move into Home Manager and a small
system-manager layer; that layer is the reason `massive` has no NixOS
configuration. The October 2026 tooling review brought nixpkgs-multiverse pins
and produced `zix`, which now owns the managed package set and its tests. The
current tree keeps those decisions: no machine authority, one label contract,
and one policy file for keys, caches, unfree names, and overlays.
