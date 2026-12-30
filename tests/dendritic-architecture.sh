#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"

a=modules/aspects

grep -Fq 'inputs.flake-parts.lib.mkFlake' flake.nix
grep -Fq 'inputs.import-tree ./modules' flake.nix
# The input lock moved to tack; the den pin must still be the same commit.
grep -Fq 'github:denful/den/1614f6f8ed435c5bb257408bf91fd662f9aac43e' .tack/pins.toml
# One pin source: flake.nix carries no pin URLs of its own.
test -f .tack/pins.toml
if grep -Eq 'github:|gitlab:|git\+|https://' flake.nix; then
  echo 'flake.nix pins something; pins belong in .tack/pins.toml' >&2
  exit 1
fi
grep -Fq 'inputs.den.flakeModules.strict' modules/flake/dendritic.nix
grep -Fq 'inputs.import-tree ../aspects' modules/flake/dendritic.nix

grep -Fq 'options.identity = lib.mkOption' $a/schema.nix
if grep -Eq 'machineType|options\.machine|machineAuthority' $a/schema.nix; then
  echo 'machine-authority schema returned; host data is plain Den user identity now' >&2
  exit 1
fi

for path in \
  modules/flake/dendritic.nix \
  $a/inventory.nix \
  $a/schema.nix \
  $a/nixpkgs.nix \
  $a/linux.nix \
  $a/workstation-linux.nix \
  $a/remembrance.nix \
  $a/antagony.nix \
  $a/entropy.nix \
  $a/storage-labels.nix \
  $a/x86-hardware.nix \
  $a/mei.nix \
  $a/nixos-base.nix \
  $a/niri.nix \
  $a/nightjar.nix \
  $a/rubylight.nix \
  $a/desktop-media.nix \
  $a/linux-desktop.nix \
  $a/sops.nix \
  modules/nixos/storage-labels.nix \
  modules/standalone-linux/bootstrap-nix-subvolume.sh \
  modules/standalone-linux/system.nix \
  modules/standalone-linux/cachyos.nix \
  modules/standalone-linux/nightjar.nix \
  modules/standalone-linux/openrgb.nix \
  modules/standalone-linux/rubylight.nix \
  modules/standalone-linux/ssh.nix \
  pkgs/hydralauncher.nix \
  pkgs/game-trainer.nix \
  pkgs/game-trainer.sh \
  pkgs/gaming-health.nix \
  pkgs/cheat-engine.nix \
  pkgs/nightjar.nix \
  pkgs/nightjar-macos.nix \
  pkgs/rubylight.nix \
  distro/flake.nix \
  distro/modules/identity.nix \
  distro/modules/base.nix \
  distro/modules/live.nix \
  distro/modules/installed.nix \
  distro/modules/iso.nix \
  distro/modules/installer.nix \
  distro/pkgs/distro-installer.nix \
  distro/scripts/install.py \
  distro/tests/installer-disk-vm.nix
do
  test -f "$path" || {
    echo "missing expected file: $path" >&2
    exit 1
  }
done
test -x modules/standalone-linux/bootstrap-nix-subvolume.sh

for retired in \
  modules/flake/outputs.nix \
  modules/flake/iso-images.nix \
  modules/aspects/live.nix \
  modules/aspects/installed.nix \
  modules/aspects/distro-platform.nix \
  modules/aspects/distro-role.nix \
  modules/distro \
  pkgs/distro-installer.nix \
  pkgs/gamescope-hdr-session.nix \
  pkgs/hydralauncher-fhs.nix \
  scripts/distro \
  tests/installer-disk-vm.nix \
  modules/aspects/_machine-authority \
  modules/aspects/authority.nix \
  modules/aspects/bootstrap-password.nix \
  modules/aspects/storage.nix \
  modules/aspects/storage-remembrance.nix \
  modules/aspects/storage-antagony.nix \
  modules/aspects/storage-entropy.nix \
  modules/aspects/enrolled-x86.nix \
  modules/aspects/enrolled-x86-workstation.nix \
  modules/aspects/pending-x86-workstation.nix \
  modules/aspects/x86-vendor-routing.nix \
  modules/aspects/device-capability-routing.nix \
  modules/aspects/apple-silicon.nix \
  modules/nixos/bootstrap-password.nix \
  modules/nixos/disk-config.nix \
  config/hosts \
  config/install \
  scripts/hardware \
  scripts/readiness \
  scripts/support \
  pkgs/enrollment-tooling.nix \
  apps/x86_64-linux/install \
  tests/readiness \
  tests/iso-autostart-vm.nix \
  tests/install-staging.sh \
  tests/bootstrap-password-config-eval.nix \
  tests/bootstrap-password-lifecycle.sh \
  tests/bootstrap-password-mutations.sh \
  tests/bootstrap-password-secret-scan.sh
do
  if test -e "$retired"; then
    echo "retired machine-authority or enrollment file returned: $retired" >&2
    exit 1
  fi
done

if grep -R -E '_machine-authority|machineAuthority|host\.machine|diskById|config/hosts/intake|hardware-enroll|nixos\.autoinstall' \
  --include='*.nix' --include='*.sh' --include='*.py' \
  modules flake.nix apps scripts 2>/dev/null \
  | grep -v '__pycache__'; then
  echo 'machine-authority or enrollment reference remains in active code' >&2
  exit 1
fi

if grep -R -E 'specialArgs|extraSpecialArgs' \
  --include='*.nix' flake.nix modules/flake modules/aspects 2>/dev/null; then
  echo 'hidden specialArgs coupling remains in the dendritic graph' >&2
  exit 1
fi

for legacy in \
  modules/aspects/features modules/aspects/hardware modules/aspects/hosts \
  modules/aspects/named-hosts modules/aspects/platforms modules/aspects/roles \
  modules/aspects/shared-policy modules/aspects/storage modules/aspects/users \
  modules/entities
do
  if test -e "$legacy"; then
    echo "sub-classification folder returned; aspects are flat: $legacy" >&2
    exit 1
  fi
done

if ! test -f modules/shared/config/fastfetch/snoopy-mugiwara.png; then
  echo 'Darwin Fastfetch profile is missing the configured Snoopy logo asset' >&2
  exit 1
fi

grep -Fq '"source": "~/.config/fastfetch/snoopy-mugiwara.png"' \
  modules/shared/config/fastfetch/config.jsonc

# The NixOS workstations keep the shared Snoopy profile but force the NixOS
# snowflake config on top of it. The standalone host and macOS keep Snoopy.
test -f modules/shared/config/fastfetch/linux.jsonc
grep -Fq '"source": "~/.config/fastfetch/logo/nixos_logo_2.png"' \
  modules/shared/config/fastfetch/linux.jsonc
grep -Fq 'lib.mkForce ../shared/config/fastfetch/linux.jsonc' \
  modules/nixos/home-manager.nix
if grep -Fq 'linux.jsonc' modules/linux/home-manager.nix; then
  echo 'the shared Linux payload must not choose the NixOS Fastfetch config' >&2
  exit 1
fi
test -f modules/shared/config/p10k.zsh

if grep -Eq 'nixpkgs\.lib\.nixosSystem|darwin\.lib\.darwinSystem|homeManagerConfiguration' flake.nix; then
  echo 'flake.nix still manually constructs configuration entities' >&2
  exit 1
fi

if grep -R -E 'den\.ctx|mutual-provider|mutualProvider' --include='*.nix' modules flake.nix; then
  echo 'deprecated Den compatibility API detected' >&2
  exit 1
fi

if grep -R -Eq 'den\.aspects\.(x86_64-linux|nixos-workstation|darwin-workstation|massive-aarch64|qualifier-role-linux|evaluation-role-linux)\b' \
  --include='*.nix' modules; then
  echo 'unselectable compatibility alias aspect returned' >&2
  exit 1
fi

if grep -Eq 'nixpkgsPolicy|pkgs[[:space:]]*=' $a/inventory.nix; then
  echo 'Den entity declarations contain non-identity package policy' >&2
  exit 1
fi

if grep -Eq '^[[:space:]]*(aspect|includes|nixos|darwin|homeManager|machine)[[:space:]]*=' \
  $a/inventory.nix; then
  echo 'Den entity declarations contain behavior, aspect selection, or machine data' >&2
  exit 1
fi

for identity in remembrance antagony; do
  grep -Fq "${identity}.users.mei.identity" $a/inventory.nix
done
grep -Fq 'entropy.users.mei.identity' $a/inventory.nix
grep -Fq 'den.homes' $a/inventory.nix

if grep -R -Fq 'x86_64-darwin' \
  $a/inventory.nix modules/flake/systems.nix \
  modules/flake/apps.nix; then
  echo 'unsupported x86_64-darwin output remains in the Dendritic graph' >&2
  exit 1
fi

test ! -e apps/x86_64-darwin

grep -Fq 'den.aspects.linux-platform' $a/linux.nix
grep -Fq 'den.aspects.workstation-role-linux' $a/workstation-linux.nix
grep -Fq 'den.aspects.storage-labels' $a/remembrance.nix

grep -Fq '/dev/disk/by-label/NIXROOT' modules/nixos/storage-labels.nix
grep -Fq '/dev/disk/by-label/NIXBOOT' modules/nixos/storage-labels.nix

grep -Fq 'host.users.mei.identity' modules/nixos/system.nix
grep -Fq 'host.users.mei.identity' modules/darwin/base.nix
grep -Fq 'host.users.mei.identity' modules/darwin/system.nix
grep -Fq 'host.users.mei.identity' $a/sops.nix
grep -Fq 'host.users.mei.identity' $a/rootless-containers.nix

printf '%s\n' 'dendritic-architecture=PASS'
