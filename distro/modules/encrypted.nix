# Full-disk encryption for the installed system.
#
# The installer creates a LUKS2 container labelled NIXCRYPT on the second
# partition and a btrfs filesystem labelled NIXROOT on its mapper. This module
# only adds the initrd device, by label, the same way the root filesystem uses
# NIXROOT: no UUID, no disk name, so the same closure boots from any disk the
# installer encrypted. udev labels the btrfs on the mapper, so the root device
# in modules/nixos/storage-labels.nix stays /dev/disk/by-label/NIXROOT.
{ config, lib, ... }:
{
  boot.initrd.luks.devices.nixroot = {
    device = "/dev/disk/by-label/${config.distro.labels.luks}";
    # The root is one btrfs filesystem on the mapper; discard keeps the SSD's
    # trim working through dm-crypt.
    allowDiscards = true;
  };

  # NixOS adds cryptsetup itself when a LUKS device is declared; the modules
  # are listed here so the initrd can open the container either way.
  boot.initrd.availableKernelModules = [
    "dm_crypt"
    "cryptd"
  ];

  assertions = [
    {
      assertion = lib.hasPrefix "/dev/disk/by-label/" config.fileSystems."/".device;
      message = "the encrypted root must keep the shared label contract";
    }
  ];
}
