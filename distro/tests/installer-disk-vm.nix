# Boot the live profile in a VM with one blank disk and run the installer's disk
# phase against it. No system is installed: --test stops after the label,
# filesystem, and mount checks, so this stays a check that runs in seconds.
#
# The live node is direct-booted: no bootloader, tmpfs root, OVMF present. The
# only persistent disk in the VM is the install target, the same shape the full
# installer-installs-and-boots check uses. Giving the live medium its own disk
# image instead makes make-disk-image build a multi-gigabyte bootable image on
# every run, which was most of this check's cost.
{ pkgs, liveConfig }:
let
  vmFixture =
    { lib, ... }:
    {
      virtualisation.memorySize = 2048;
      virtualisation.cores = 2;
      # No bootloader: the live system is direct-booted, so the install target
      # is the only persistent disk.
      virtualisation.useBootLoader = false;
      # Kept on: qemu-vm attaches OVMF under useEFIBoot even without a
      # bootloader, and the installer refuses to run outside UEFI.
      virtualisation.useEFIBoot = true;
      virtualisation.diskImage = null;
      # MiB. install.py refuses anything under MIN_DISK_BYTES (16 GiB), and
      # --list-disks lists only eligible disks, so this cannot be smaller.
      virtualisation.emptyDiskImages = [ 32768 ];
      # qemu-vm sizes the tmpfs root at half of RAM by default.
      fileSystems."/".options = lib.mkForce [
        "mode=0755"
        "size=4G"
      ];
    };
in
pkgs.testers.runNixOSTest {
  name = "installer-disk-vm";
  node.pkgsReadOnly = false;
  # qemu-vm falls back to TCG, so this also runs on builders without /dev/kvm.
  requiredFeatures.kvm = false;

  nodes.installer = {
    imports = liveConfig.type.getSubModules ++ [ vmFixture ];
  };

  testScript = ''
    installer.start()
    installer.wait_for_unit("multi-user.target")

    with subtest("the fixture really is a UEFI machine"):
        # The installer refuses to run without /sys/firmware/efi. This is OVMF,
        # not a direct-boot shim.
        installer.succeed("test -d /sys/firmware/efi")
        installer.succeed("test -d /sys/firmware/efi/efivars")

    with subtest("the target is the only eligible install disk"):
        listed = installer.succeed("nixos-install-tui --list-disks")
        assert "/dev/vda" in listed, listed
        assert "/dev/vdb" not in listed, listed

    with subtest("the installer partitions and mounts the blank disk"):
        output = installer.succeed(
            "nixos-install-tui --test --disk /dev/vda --yes --non-interactive"
        )
        assert "install: test mode complete" in output, output
        assert "NIXBOOT" in output, output
        assert "NIXROOT" in output, output
        for subvolume in ("@root", "@home", "@nix", "@log"):
            assert subvolume in output, (subvolume, output)

    with subtest("the target carries both labels and the UEFI ESP"):
        installer.succeed("blkid -o value -s LABEL /dev/vda1 | grep -Fx NIXBOOT")
        installer.succeed("blkid -o value -s LABEL /dev/vda2 | grep -Fx NIXROOT")
        installer.succeed("blkid -o value -s TYPE /dev/vda1 | grep -Fx vfat")
        installer.succeed("blkid -o value -s TYPE /dev/vda2 | grep -Fx btrfs")

    # GPT type GUIDs, not the MBR hex codes: EF00/8300 make sfdisk abort the
    # whole script with "Failed to add #1 partition: Invalid argument".
    installer.succeed(
        "sfdisk --part-type /dev/vda 1 | grep -Fx C12A7328-F81F-11D2-BA4B-00A0C93EC93B"
    )
    installer.succeed(
        "sfdisk --part-type /dev/vda 2 | grep -Fx 0FC63DAF-8483-4772-8E79-3D69D8477DE4"
    )
    installer.succeed("lsblk -o NAME,LABEL,PARTLABEL,FSTYPE /dev/vda")
  '';
}
