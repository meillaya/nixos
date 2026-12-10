#!/usr/bin/env bash
# Create the @nix subvolume before Nix is installed.
#
# Run this as root on an installed CachyOS system, before the Nix installer.
# It creates a top-level @nix subvolume, adds a host-owned /nix entry to
# /etc/fstab, and mounts it. The Nix installer then writes its store into that
# subvolume, so snapper snapshots of @ no longer include the store.
#
# After Nix exists this script refuses: moving a live store is an offline
# rescue operation, not an install step. See docs/NIXOS.md.
set -euo pipefail

if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  echo "bootstrap-nix-subvolume: run as root" >&2
  exit 1
fi

if [[ -e /nix/store ]] || command -v nix >/dev/null 2>&1; then
  echo "bootstrap-nix-subvolume: Nix is already installed; use the offline migration in docs/NIXOS.md" >&2
  exit 1
fi

if [[ -L /nix ]]; then
  echo "bootstrap-nix-subvolume: /nix is a symlink; refusing" >&2
  exit 1
fi

if [[ -e /nix ]] && [[ -n $(ls -A /nix 2>/dev/null || true) ]]; then
  echo "bootstrap-nix-subvolume: /nix exists and is not empty; refusing" >&2
  exit 1
fi

root_source=$(findmnt -n -o SOURCE /)
root_fstype=$(findmnt -n -o FSTYPE /)
root_uuid=$(findmnt -n -o UUID / || true)
root_dev=${root_source%%[*}

if [[ $root_fstype != btrfs ]]; then
  echo "bootstrap-nix-subvolume: root is $root_fstype, not btrfs; refusing" >&2
  exit 1
fi

if [[ ! -b $root_dev ]]; then
  echo "bootstrap-nix-subvolume: $root_dev is not a block device; run this in the installed system" >&2
  exit 1
fi

if [[ -z $root_uuid ]]; then
  root_uuid=$(blkid -s UUID -o value "$root_dev" || true)
fi
if [[ -z $root_uuid ]]; then
  echo "bootstrap-nix-subvolume: cannot determine the root filesystem UUID" >&2
  exit 1
fi

if mountpoint -q /nix; then
  if findmnt -n -o OPTIONS -T /nix | tr ',' '\n' | grep -qxE 'subvol=(/)?@nix'; then
    echo "bootstrap-nix-subvolume: /nix is already mounted from @nix"
    findmnt -T /nix
    exit 0
  fi
  echo "bootstrap-nix-subvolume: /nix is mounted from another source; refusing" >&2
  exit 1
fi

fstab=/etc/fstab
fstab_backup=/etc/fstab.before-nix-subvolume
if [[ ! -e $fstab_backup ]]; then
  cp -a "$fstab" "$fstab_backup"
fi

nix_line=$(grep -E '^[^#][^[:space:]]*[[:space:]]+/nix[[:space:]]' "$fstab" || true)
if [[ -n $nix_line ]]; then
  if [[ $nix_line != *"subvol=/@nix"* && $nix_line != *"subvol=@nix"* ]]; then
    echo "bootstrap-nix-subvolume: /etc/fstab already mounts /nix from another source; refusing" >&2
    exit 1
  fi
else
  printf 'UUID=%s /nix btrfs subvol=/@nix,noatime,compress=zstd:1 0 0\n' "$root_uuid" >> "$fstab"
fi

top=$(mktemp -d)
cleanup() {
  if mountpoint -q "$top"; then
    umount "$top" || true
  fi
  rmdir "$top" 2>/dev/null || true
}
trap cleanup EXIT

mount -o subvolid=5 "$root_dev" "$top"
if btrfs subvolume show "$top/@nix" >/dev/null 2>&1; then
  echo "bootstrap-nix-subvolume: @nix already exists"
else
  btrfs subvolume create "$top/@nix"
fi

mkdir -p /nix
systemctl daemon-reload
mount /nix
findmnt -T /nix
