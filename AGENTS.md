# PROJECT KNOWLEDGE BASE

**Updated:** 2026-11-07
**Branch:** main

## OVERVIEW

Personal Nix flake: two NixOS workstations, one Apple silicon macOS host, one
standalone Linux Home Manager host, and a separate distro flake for the personal
live/install medium. Den owns the entity and aspect tree; flake-parts owns the
fleet outputs.

There is no machine authority. Host identity is plain Den user data. Installed
NixOS systems use a fixed filesystem-label contract, so the installer accepts
any whole disk.

## STRUCTURE

```
nixos/
├── flake.nix            # no flake inputs: one mkFlake call over .tack pins
├── .tack/               # pins.toml, pins.lock.json, vendored resolver
├── modules/
│   ├── aspects/         # FLAT: hosts, roles, platforms, feature aspects
│   │                    # inventory.nix schema.nix nixpkgs.nix
│   │                    # <host>.nix workstation-*.nix linux.nix darwin.nix
│   │                    # storage-labels.nix x86-hardware.nix
│   │                    # mei.nix niri.nix noctalia.nix sops.nix ...
│   ├── flake/           # flake-parts outputs per system
│   ├── nixos/           # NixOS + HM payload owned by aspects
│   ├── shared/          # cross-platform HM payload for the mei user
│   ├── linux/           # Linux HM payload shared by NixOS and standalone-linux
│   ├── darwin/          # nix-darwin modules
│   └── standalone-linux/# standalone HM home and system-manager layer
├── distro/              # SEPARATE flake: ISO, installer, live/installed modules
│   ├── flake.nix
│   ├── modules/         # identity, base, live, installed, iso, installer, encrypted
│   ├── pkgs/            # installer and Zenity GUI wrappers
│   ├── scripts/         # install.py, install-gui.sh
│   └── tests/           # config-eval, installer-disk-vm, installer-installs-and-boots
├── lab/baremetal/       # SEPARATE flake: freestanding i386 kernel and MBR
├── apps/<system>/       # committed build/switch/clean scripts
├── tests/               # architecture, boundaries, config-eval, script args
├── pkgs/                # repo-local derivations (helium, omniwm, ...)
├── lib/                 # keys, caches, nixpkgs policy, helpers
├── tools/zix/           # zix: standalone CLI (own flake)
├── zix.json             # zix manifest
├── zix/managed/         # zix-generated package set and pins
├── secrets/             # sops/age stores
└── docs/                # the fleet manual and the logo
```

## HOSTS

- `remembrance`, `antagony`: NixOS x86_64 workstations.
- `entropy`: nix-darwin aarch64-darwin.
- `massive`: standalone Home Manager plus `systemConfigs.massive`.
- The distro flake owns `live` and the four `installed-<host>-<plain|luks>`
  variants; they are not main-flake hosts.

Identity lives in `modules/aspects/inventory.nix` under
`users.mei.identity`. Host aspects read `host.users.mei.identity` and
`host.hostName`. The standalone home also carries `identity` for
`system-manager`. There is no `machine`, `boot`, `storage`, capability, or
profile record.

## WHERE TO LOOK

| Task | Location | Notes |
|------|----------|-------|
| Add or change a host | `modules/aspects/inventory.nix`, `modules/aspects/<host>.nix` | identity only in the entity |
| Add a capability | `modules/aspects/<kebab-name>.nix` | select it from a role/platform |
| Change the personal chain | `modules/aspects/{linux,darwin,workstation-*}.nix` | inward-only |
| Change the distro | `distro/` | separate flake; extends `remembrance` and `antagony` |
| Change the bare-metal lab | `lab/baremetal/` | separate flake; `nix develop ./lab/baremetal` |
| Change the standalone system layer | `modules/standalone-linux/system.nix` | system-manager owns `/etc`, units, users, wrappers |
| Prepare the Nix store layout on a fresh CachyOS install | `modules/standalone-linux/bootstrap-nix-subvolume.sh` | run before the Nix installer; creates `@nix` and the fstab mount |
| Add a CachyOS package or change fish removal | `modules/standalone-linux/cachyos.nix` | pacman bootstrap unit |
| Change the CachyOS login greeter | `modules/standalone-linux/cachyos.nix` | greetd runs Noctalia Greeter; Niri autologin |
| Change the NixOS login greeter | `modules/nixos/system.nix` | greetd runs Noctalia Greeter; the live profile starts niri from `initial_session` |
| Configure OpenRGB | `modules/standalone-linux/openrgb.nix` | generated udev rules and `i2c-dev` |
| Change Hydra game launching | `pkgs/hydralauncher.nix` | massive uses the tack `hydra` pin; NixOS hosts use nixpkgs hydralauncher |
| Change game trainer launching | `pkgs/game-trainer.nix`, `pkgs/game-trainer.sh` | prefix detection, config, CE auto-attach |
| Change Cheat Engine | `pkgs/cheat-engine.nix` | pinned Linux build |
| Change game streaming | `modules/aspects/rubylight.nix`, `modules/aspects/nightjar.nix`, `pkgs/rubylight.nix`, `pkgs/nightjar*.nix` | Rubylight host service, udev, firewall, WebRTC; Nightjar client |
| Change remote SSH access | `modules/standalone-linux/ssh.nix`, `modules/shared/home-manager.nix` | OpenSSH on massive through the Tailscale interface |
| Change the gaming health check | `pkgs/gaming-health.nix` | host Vulkan report |
| Change Rex, Rex Rune, or the personal server | `modules/aspects/rex.nix` | official rex client on macOS; Rex Rune client and official rex server on Linux |
| Change Zellij | `modules/aspects/zellij.nix` | Home Manager config, layouts, and keybinds on every host |
| Change the omp coding agent | `modules/aspects/omp.nix` | Home Manager module from the `omp` pin |
| Change DeepSeek Harness | `modules/aspects/dsh.nix` | Home Manager module from the `deepseek-harness` pin, TUI profile, and `dsh-tui` wrapper |
| Change Tern | `modules/aspects/tern.nix`, `pkgs/tern.nix` | prebuilt Linux and macOS release binary |
| Change Herdr or its layouts | `modules/aspects/herdr.nix`, `pkgs/herdr-layouts.nix` | TUI, desktop app, core runtime, and six pinned layout repositories |
| Change Docker or the container engines | `modules/aspects/rootless-containers.nix`, `modules/darwin/packages.nix` | rootless dockerd on Linux, colima VM on the Mac |
| Change session recovery | `modules/standalone-linux/cachyos.nix`, `system.nix` | autologin, coredump, journal |
| Change the Nix update guard | `tools/gaming-update` | builds in a temporary copy |
| Change storage labels | `modules/nixos/storage-labels.nix` | `NIXBOOT`, `NIXROOT`; `my.storage.labels.enable` |
| Change the installer | `distro/scripts/install.py` + `distro/pkgs/distro-installer.nix` | `--test` covers plain and encrypted disk logic; `encrypted.nix` is the initrd side |
| Change the graphical installer | `distro/scripts/install-gui.sh` + `distro/pkgs/distro-installer-gui.nix` | Zenity wrapper over the console installer |
| Add or pin a package | `zix add ...` | `tools/zix/README.md` |
| Change an input pin | `.tack/pins.toml` | `tack update <pin>`; nixpkgs and home-manager are frozen |
| Change zix | `zix.json` | targets, tools, switches, checks |
| Change agent rules | `agent-settings.nix`, `agents/excalidraw.nix` | render with `nix build .#agent-settings` |
| Allow unfree | `lib/nixpkgs.nix` | name-only list |
| Change the fleet key | `lib/keys.nix` | one public key |
| Change binary caches | `lib/nix-caches.nix` | one list for all hosts |
| Build the ISO | `nix build ./distro#iso.live` | x86_64-linux only |
| Run checks | `docs/CHECKS.md` | what to run after touching what |

## CONVENTIONS

- One acyclic chain: `shared-policy -> {linux,darwin}-platform -> role ->
  hardware -> host`. The distro is not a second chain; it extends a real host.
- Behavior lives in an aspect; the inventory holds identity only.
- Agent rules live in `agent-settings.nix`; read it before editing code, prose,
  or a commit message. The `agent-settings` package and check import it, so a
  broken edit fails evaluation.
- Aspect files are flat and named `<kebab-name>.nix`.
- `distro/modules/*` are raw NixOS modules consumed by the distro flake.
  `encrypted.nix` is only imported by the `luks` variants. They do
  not take the Den `host` argument.
- Storage is a label contract. Never add a disk ID, UUID, `diskById`, disko
  device, or per-host storage branch.
- `zix` owns package-list edits. Entries live between `# BEGIN zix` / `# END
  zix` or in `zix/managed/`; the manifest is canonical. zix is a developer tool,
  not a host package.
- One ISO only: `distro/flake.nix`. The installer copies the prebuilt variant
  the operator chose, and each variant is the real workstation profile of its
  host.
- Nushell is the login shell; Bash is the fallback. Zsh is not a login shell,
  but the Powerlevel10k config at `modules/shared/config/p10k.zsh` is kept on
  purpose; do not remove it. Do not add fish or zsh to `environment.shells`,
  and keep `/etc/shells` in step with the Nushell profile path on the
  standalone host.
- system-manager owns the standalone host's `/etc` files, systemd units, login
  account, wrappers, and pacman package bootstrap. Home Manager does not reach
  those.
- `secrets/*` is ignored except the tracked files. Do not commit private keys.
- Prefer one source for the key, cache list, user identity, unfree policy, and
  storage labels.

## ANTI-PATTERNS

- No machine authority, intake JSON, hardware enrollment, `host.machine`,
  `machineAuthority`, or per-host `boot`/`storage`/`capabilities` records.
- No disk IDs or `/dev/disk/by-id` in modules. The installer selects the disk.
- No `specialArgs` / `extraSpecialArgs` in `flake.nix`, `modules/flake`, or
  `modules/aspects`.
- No `nixosSystem` / `darwinSystem` / `homeManagerConfiguration` in `flake.nix`.
  Den creates the fleet configurations; the distro flake extends one of them.
- No sub-classification folders under `modules/aspects/`.
- No second Niri session authority: Noctalia owns bar, notifications, lock, and
  wallpaper. No polybar, dunst, rofi, waybar, mako, picom, bspwm, sxhkd, swaybg,
  awww/swww, i3lock, or betterlockscreen.
- No `live`/`installed` entities, ISO wiring, or distro modules in the main
  flake.
- No handwritten `zix/managed/*` or generated marker blocks.
- No kernel or filesystem command in the installer that skips the UEFI/live
  medium/size checks.

## COMMANDS

```bash
nix run .#build                # build the current host
nix run .#build-switch         # build and activate the current host
nix run .#home-switch          # standalone Home Manager switch
nix run .#update               # tack pins + source pins
nix run .#clean                # delete generations older than 7 days
nix run .#zix -- --help        # developer tool
nix build .#agent-settings     # render the merged agent rules
nix build ./distro#iso.live    # live ISO
cd distro && nix build .#checks.x86_64-linux.installer-disk-vm
zix doctor

# checks
nix flake check --all-systems --no-build
cd distro && nix flake check
bash tests/dendritic-architecture.sh
bash tests/dendritic-boundaries.sh
bash tests/dendritic-apps.sh
bash tests/dendritic-shells.sh
bash tests/script-args.sh
bash tests/prose.sh
nix-instantiate --eval --strict --expr 'import ./tests/dendritic-config-eval.nix {}'
```

## NOTES

- The main flake builds `x86_64-linux` and `aarch64-darwin`. The distro flake
  builds only `x86_64-linux`.
- `nix flake check` runs the fleet checks. The distro has its own check and VM
  test.
- The live ISO's installer needs UEFI, at least 16 GiB, and a non-live disk.
- The installer asks which host this is (remembrance or antagony) and whether
  to encrypt the disk, then copies the matching prebuilt system. The encrypted
  layout is a LUKS2 container labelled NIXCRYPT with a btrfs NIXROOT inside;
  the ESP stays plain. The four variants are built by the distro flake.
- Secure Boot, persistence/vaults, public-release hardening, and the
  MeccanicOS command-bar/AI/fleet features are deferred.
- Pins live in `.tack/pins.toml` and are locked in `.tack/pins.lock.json`;
  `flake.nix` declares no inputs. `tack update` moves them, `tack look` shows
  drift, `tack freeze`/`unfreeze` gate a move. nixpkgs and home-manager are
  frozen: move one with `tack update nixpkgs`, on purpose.
- `.tack/` must stay git-tracked. Nix cannot see an untracked resolver, so a
  fresh clone without it fails to evaluate.
- The distro declares only the `nixos-config` path input. The tack pins travel
  inside that path, so the ISO builds from the fleet's nixpkgs and there is no
  second pin to keep in step.
