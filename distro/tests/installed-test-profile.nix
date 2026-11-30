# Test-only instrumentation for the installed profile.
#
# `installer-installs-and-boots` cold-boots the installed system and drives it
# through the nixpkgs test framework's virtio-console backdoor. That backdoor
# needs the virtio-console device, and the workstation profile never had a
# reason to load it, so this module makes the modules explicit. It is imported
# by the test's `installed` configuration only; the ISO and a real install
# never see it.
{ lib, ... }:
{
  boot.kernelModules = [
    "virtio_pci"
    "virtio_blk"
    "virtio_console"
    "virtio_net"
  ];
  boot.initrd.availableKernelModules = [
    "virtio_pci"
    "virtio_blk"
    "virtio_console"
    "virtio_net"
  ];
  # The backdoor talks on /dev/hvc0; a getty on the same device steals it.
  systemd.services."serial-getty@hvc0".enable = lib.mkForce false;
}
