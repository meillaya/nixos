# Boot the live profile in a VM with one blank disk and run the installer's disk
# phase against it twice: once plain and once encrypted. No system is
# installed: --test stops after the label, filesystem, and mount checks, so
# this stays a check that runs in under a minute.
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

    with subtest("the installer asks for a host and an encryption choice"):
        hosts = installer.succeed("nixos-install-tui --list-hosts")
        assert '"remembrance"' in hosts, hosts
        assert '"antagony"' in hosts, hosts

    with subtest("the installer partitions and mounts a plain disk"):
        output = installer.succeed(
            "nixos-install-tui --test --host remembrance --no-encrypt"
            " --disk /dev/vda --yes --non-interactive"
        )
        assert "install: test mode complete" in output, output
        assert "NIXBOOT" in output, output
        assert "NIXROOT" in output, output
        for subvolume in ("@root", "@home", "@nix", "@log"):
            assert subvolume in output, (subvolume, output)
        assert "install: host remembrance, unencrypted root" in output, output

    with subtest("the plain target carries both labels and the UEFI ESP"):
        installer.succeed("blkid -o value -s LABEL /dev/vda1 | grep -Fx NIXBOOT")
        installer.succeed("blkid -o value -s LABEL /dev/vda2 | grep -Fx NIXROOT")
        installer.succeed("blkid -o value -s TYPE /dev/vda1 | grep -Fx vfat")
        installer.succeed("blkid -o value -s TYPE /dev/vda2 | grep -Fx btrfs")

    with subtest("the plain GPT types are the UEFI and Linux GUIDs"):
        installer.succeed(
            "sfdisk --part-type /dev/vda 1 | grep -Fx C12A7328-F81F-11D2-BA4B-00A0C93EC93B"
        )
        installer.succeed(
            "sfdisk --part-type /dev/vda 2 | grep -Fx 0FC63DAF-8483-4772-8E79-3D69D8477DE4"
        )

    with subtest("the same disk encrypted is LUKS2 NIXCRYPT with btrfs inside"):
        installer.succeed("umask 077; printf '%s' 'disk-vm-luks' > /run/luks")
        output = installer.succeed(
            "nixos-install-tui --test --host antagony --encrypt"
            " --luks-password-file /run/luks --disk /dev/vda --yes --non-interactive"
        )
        assert "install: test mode complete" in output, output
        assert "install: host antagony, encrypted root" in output, output
        assert "NIXCRYPT" in output, output
        assert "NIXROOT" in output, output
        for subvolume in ("@root", "@home", "@nix", "@log"):
            assert subvolume in output, (subvolume, output)

    with subtest("the encrypted target is a LUKS2 container labelled NIXCRYPT"):
        installer.succeed("cryptsetup isLuks /dev/vda2")
        assert installer.succeed("blkid -o value -s TYPE /dev/vda2").strip() == "crypto_LUKS"
        assert installer.succeed("blkid -o value -s LABEL /dev/vda2").strip() == "NIXCRYPT"
        # The ESP stays a plain vfat filesystem.
        installer.succeed("blkid -o value -s TYPE /dev/vda1 | grep -Fx vfat")
        assert installer.succeed("blkid -o value -s LABEL /dev/vda1").strip() == "NIXBOOT"

    with subtest("the LUKS payload is btrfs NIXROOT with the four subvolumes"):
        # install.py consumes and removes the passphrase file, so write it
        # again for the inspection open.
        installer.succeed("umask 077; printf '%s' 'disk-vm-luks' > /run/luks")
        installer.succeed("cryptsetup open --key-file /run/luks /dev/vda2 check")
        assert installer.succeed("blkid -o value -s LABEL /dev/mapper/check").strip() == "NIXROOT"
        assert installer.succeed("blkid -o value -s TYPE /dev/mapper/check").strip() == "btrfs"
        installer.succeed(
            "mkdir -p /run/rootfs && mount -o ro,subvolid=5 /dev/mapper/check /run/rootfs"
        )
        subvolumes = installer.succeed("btrfs subvolume list /run/rootfs")
        for subvolume in ("@root", "@home", "@nix", "@log"):
            assert subvolume in subvolumes, (subvolume, subvolumes)
        installer.succeed("umount /run/rootfs")
        installer.succeed("cryptsetup close check")

    with subtest("the GPT types survive the encrypted layout"):
        installer.succeed(
            "sfdisk --part-type /dev/vda 1 | grep -Fx C12A7328-F81F-11D2-BA4B-00A0C93EC93B"
        )
        installer.succeed(
            "sfdisk --part-type /dev/vda 2 | grep -Fx 0FC63DAF-8483-4772-8E79-3D69D8477DE4"
        )
        installer.succeed("lsblk -o NAME,LABEL,PARTLABEL,FSTYPE /dev/vda")
  '';
}
