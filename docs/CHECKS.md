# Checks

What to run after a change, and which mistake each gate catches. `docs/NIXOS.md`
is the manual; this file is the map from "I touched X" to "run Y".

## The two gates

| Gate | Command | Cost | What it covers |
| --- | --- | --- | --- |
| prose | `bash tests/prose.sh` | seconds | the rules in `tools/check-prose.py` |
| full | `nix flake check --all-systems --no-build` | minutes, evaluation only | architecture, boundaries, apps, shells, config eval, zix, agent settings, prose, thyx theme |

Run the full gate before a commit. It is the command CI runs in its `check` job,
and `--all-systems` means a mistake on the host you are not sitting in front of
still fails. `zix check` runs the same suite through the `zix.json` manifest, and
`zix check --full` adds the flake check.

To see what a switch would do without touching the running system, `nix run
.#build` builds the current host and changes nothing.

## Change to check

| You changed | Run | Why |
| --- | --- | --- |
| `modules/aspects/*.nix` | `bash tests/dendritic-architecture.sh`, then `nix-instantiate --eval --strict --expr 'import ./tests/dendritic-config-eval.nix {}'` | flat aspect rules, then every host's evaluated config |
| `modules/aspects/inventory.nix` | `bash tests/dendritic-boundaries.sh`, plus the row above | identity only; machine data, disk IDs, and a second identity source fail here |
| `modules/nixos`, `modules/linux`, `modules/shared`, `modules/darwin`, `modules/standalone-linux` | the config-eval row | it asserts the payload each host ends up with |
| the login shell or `p10k.zsh` | `bash tests/dendritic-shells.sh` | Nushell and Bash must resolve to store paths |
| `flake.nix`, `modules/flake/*` | full gate, plus `bash tests/dendritic-apps.sh` | the app inventory is asserted, so a new app needs the test updated |
| `apps/<system>/*` | `bash tests/script-args.sh` and `bash tests/dendritic-apps.sh` | argument passing and the app list |
| `pkgs/*.nix` | `nix build .#<name>`; for `thyx.nix`, `nix build .#checks.x86_64-linux.thyx-theme` | the derivation builds and keeps the SDDM theme contract |
| `zix.json`, `tools/zix`, `zix/managed` | `bash tests/zix.sh` | unit tests and the offline smoke checks |
| `agent-settings.nix`, `agents/*.nix` | `nix build .#agent-settings` | the merged rules must render and keep every section |
| `docs`, `README.md`, comments | `bash tests/prose.sh` | the prose rules apply to comments too |
| `tests/*` | run the script you changed, then the full gate | a check that reads no file must fail, never pass |
| `secrets`, `.sops.yaml`, `lib/keys.nix` | nothing automated; see Secrets | no check can decrypt |
| `.github/workflows/ci.yml` | nothing local | the darwin build only runs on the macOS runner |

## Adding a host

Four places, in this order: the entity in `modules/aspects/inventory.nix`, an
aspect in `modules/aspects/<host>.nix`, the name sets in
`tests/dendritic-config-eval.nix`, and `modules/nixos/storage-labels.nix` when
the host installs to a disk. The config-eval check fails until the name sets
agree, which is the point.

## Untracked files

The flake is a git flake, so `nix flake check` and `nix build` see tracked files
only. `git add` a new module, aspect, or test before running anything, or the
build silently uses the old tree. `git add -N` is enough to make the file
visible.

## The distro

`distro/` is a second flake with its own gate:

```bash
cd distro
nix flake check --no-build             # evaluate every distro check and output
nix build .#checks.x86_64-linux.installer-disk-vm   # plain and encrypted disk phase, under a minute
nix build .#checks.x86_64-linux.installer-installs-and-boots
nix build .#checks.x86_64-linux.installer-installs-and-boots-antagony-encrypted
nix build .#iso.live                   # ISO, live, and installed profile changes
```

`installer-disk-vm` runs the installer's disk phase twice on the same blank
disk, once unencrypted and once with a LUKS2 root, and asserts the labels, the
GPT types, the btrfs subvolumes, and `cryptsetup isLuks` plus the `NIXCRYPT`
label for the encrypted pass.

`installer-installs-and-boots` installs the prebuilt workstation closure onto a
blank disk and cold-boots it, so it needs about 33 GiB of closure and a 64 GiB
target. The `antagony-encrypted` sibling does the same with a LUKS2 root: it
formats the disk with a test passphrase, the target boots through the initrd
passphrase prompt (the test types it on the console, no network), and it
asserts the root is on the dm-crypt mapper and the hostname is antagony. Run
them before cutting an ISO, not on every change; CI evaluates the distro checks
instead of building them for that reason.

`distro/flake.nix` pins nixpkgs explicitly because a path input carries no lock
of its own, and the distro re-resolves the rest of the fleet graph. After a root
pin move, set that pin to the fleet revision and refresh the distro:

```bash
nix flake update                       # at the root
# set nixpkgs.url in distro/flake.nix to flake.lock's nixpkgs rev, then
cd distro && nix flake update nixos-config
```

The root and distro locks are independent files; the steps above are what keep
them in step.

## Secrets

Nothing in CI can decrypt `secrets/*`. A creation rule that names a key nobody
holds fails at switch time, on the host, which is the worst place to find out.
After touching `.sops.yaml`, `secrets/*`, or `lib/keys.nix`, decrypt with a key
you hold:

```bash
sops --decrypt secrets/github-ssh.yaml > /dev/null
```

## What no check covers

- a real disk: the installer checks use a blank virtio disk and OVMF, not a
  physical NVMe with its firmware quirks
- restores, backups, printer and scanner behavior, hardware quirks, and a game
  actually running
- secrets decryption, as above

When one of these bites often enough, the answer is a check, not a note in this
file.
