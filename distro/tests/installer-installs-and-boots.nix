# End-to-end installer check: install the prebuilt system onto a blank disk and
# cold-boot the result.
#
# The boot proof follows nixos/tests/installer.nix: two nodes, one disk image,
# one state directory. Nothing reboots the live medium.
#
# The live node is a real ISO-shaped machine: the kernel is booted directly (no
# bootloader, no root disk, tmpfs root) and the only persistent disk is the
# installer's target, /dev/vda. OVMF still runs, so the firmware view matches an
# ISO boot and the installer's UEFI requirement is genuine.
#
# The target node is a boot shim: its only drive is the qcow2 the live node
# created, it has no -kernel, and it boots through OVMF and the systemd-boot
# entry the installer wrote. `target.state_dir = installer.state_dir` is what
# points the second QEMU at the disk the first one installed to.
#
# The check runs twice through the flake: once plain (remembrance) and once with
# a LUKS2 root (antagony). In the encrypted run the initrd asks for the
# passphrase on the console, so the test types it there; that is the boot's
# passphrase prompt, with no network in the VM.
{ pkgs, liveConfig, installedToplevel, host, encrypted, luksPassword }:
let
  liveToplevel = liveConfig.config.system.build.toplevel;

  # The guest Nix database is populated at boot only for the node's own
  # closure, so the prebuilt installed closure is registered explicitly in
  # testScript. Its registration file is small; the closure itself is visible
  # in the guest through the read-only 9p store mount.
  installedClosureInfo = pkgs.closureInfo { rootPaths = [ installedToplevel ]; };

  # 64 GiB: the real workstation closure is ~33 GiB once copied.
  targetDiskMiB = 65536;
  memorySize = 4096;
  cores = 4;

  lib = pkgs.lib;
  testName = "installer-installs-and-boots${lib.optionalString encrypted "-${host}-encrypted"}";
  # The filesystem the tests mount to inspect the disk. For the encrypted run
  # the payload is behind the LUKS mapper the test opens with the same
  # passphrase the installer formatted it with.
  rootDevice = if encrypted then "/dev/mapper/check" else "/dev/vda2";
  installFlags = "--host ${host} " + (if encrypted then "--encrypt --luks-password-file /run/luks" else "--no-encrypt");

  liveFixture =
    { lib, ... }:
    {
      virtualisation.memorySize = memorySize;
      virtualisation.cores = cores;
      # No bootloader: the live system is direct-booted the way the ISO boots,
      # and the only persistent disk in the VM is the install target.
      virtualisation.useBootLoader = false;
      virtualisation.useEFIBoot = true;
      virtualisation.diskImage = null;
      virtualisation.emptyDiskImages = [ targetDiskMiB ];
      # qemu-vm sizes the tmpfs root at half of RAM by default.
      fileSystems."/".options = lib.mkForce [
        "mode=0755"
        "size=4G"
      ];
    };

  targetFixture =
    { lib, ... }:
    {
      virtualisation = {
        memorySize = memorySize;
        cores = cores;
        # The file the live node's emptyDiskImages creates, resolved against
        # the shared state directory assigned in testScript.
        diskImage = "./empty0.qcow2";
        diskSize = targetDiskMiB;
        useBootLoader = true;
        useEFIBoot = true;
        useDefaultFilesystems = false;
        # Start from a clean NVRAM every time; OVMF must find the removable
        # fallback entry on the ESP, which is what a machine with an empty
        # NVRAM does.
        efi.keepVariables = false;
      };
      # Never booted: the disk carries the installed system. qemu-vm still
      # wants a root filesystem definition for the shim configuration.
      virtualisation.fileSystems."/" = {
        device = lib.mkForce "/dev/disk/by-label/this-is-not-real-and-will-never-be-used";
        fsType = lib.mkForce "ext4";
      };
    };
in
pkgs.testers.runNixOSTest {
  name = testName;
  node.pkgsReadOnly = false;
  # qemu-vm falls back to TCG, so the check also runs on builders without
  # /dev/kvm. KVM is used automatically when it is there.
  requiredFeatures.kvm = false;

  nodes.installer = {
    imports = liveConfig.type.getSubModules ++ [ liveFixture ];
  };

  nodes.target = {
    imports = [ targetFixture ];
  };

  testScript = ''
    installed = "${installedToplevel}"
    live = "${liveToplevel}"
    registration = "${installedClosureInfo}/registration"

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

    with subtest("the prebuilt closure is valid in the guest store"):
        # The installer copies this path with no network, so it has to be
        # registered in the guest Nix database first.
        installer.succeed("test -f " + registration)
        installer.succeed("nix-store --load-db < " + registration)
        installer.succeed("nix-store --check-validity " + installed)

    with subtest("the installer installs the prebuilt ${host} system"):
        installer.succeed(
            "printf 'e2e-password\\n' > /run/install-password"
            " && chmod 600 /run/install-password"
        )
        ${lib.optionalString encrypted ''
          installer.succeed("printf '%s' '${luksPassword}' > /run/luks && chmod 600 /run/luks")
        ''}
        out = installer.succeed(
            "nixos-install-tui --disk /dev/vda --yes --non-interactive"
            " --password-file /run/install-password ${installFlags}",
            timeout=2400,
        )
        assert "install: complete" in out, out
        assert "install: host ${host}" in out, out
        assert "free on the target" in out, out

    with subtest("the target disk carries the expected labels"):
        installer.succeed("blkid -o value -s LABEL /dev/vda1 | grep -Fx NIXBOOT")
        ${if encrypted then ''
          assert installer.succeed("blkid -o value -s TYPE /dev/vda2").strip() == "crypto_LUKS"
          assert installer.succeed("blkid -o value -s LABEL /dev/vda2").strip() == "NIXCRYPT"
        '' else ''
          installer.succeed("blkid -o value -s LABEL /dev/vda2 | grep -Fx NIXROOT")
        ''}

    with subtest("the ESP carries systemd-boot and a real entry"):
        installer.succeed("mkdir -p /run/esp && mount -o ro /dev/vda1 /run/esp")
        installer.succeed("test -f /run/esp/loader/loader.conf")
        # The removable fallback is what a machine with an empty NVRAM boots.
        installer.succeed("test -f /run/esp/EFI/BOOT/BOOTX64.EFI")
        installer.succeed("test -f /run/esp/EFI/systemd/systemd-bootx64.efi")
        entries = installer.succeed("ls /run/esp/loader/entries").split()
        assert entries, "systemd-boot has no entries"
        for entry in entries:
            conf = installer.succeed("cat /run/esp/loader/entries/" + entry)
            for line in conf.splitlines():
                if line.startswith("linux ") or line.startswith("initrd "):
                    path = line.split(None, 1)[1].strip()
                    installer.succeed("test -f /run/esp" + path)

    ${lib.optionalString encrypted ''
      with subtest("the LUKS2 container holds a btrfs NIXROOT"):
        installer.succeed("cryptsetup isLuks /dev/vda2")
        # install.py consumes and removes the passphrase file, so write it
        # again for the inspection open.
        installer.succeed("printf '%s' '${luksPassword}' > /run/luks && chmod 600 /run/luks")
        installer.succeed("cryptsetup open --key-file /run/luks /dev/vda2 check")
        assert installer.succeed("blkid -o value -s LABEL /dev/mapper/check").strip() == "NIXROOT"
        installer.succeed("mkdir -p /run/uuidcheck && mount -o ro,subvolid=5 /dev/mapper/check /run/uuidcheck")
        installer.succeed("umount /run/uuidcheck")
    ''}

    with subtest("the root filesystem has the four subvolumes"):
        installer.succeed(
            "mkdir -p /run/rootfs && mount -o ro,subvolid=5 ${rootDevice} /run/rootfs"
        )
        subvolumes = installer.succeed("btrfs subvolume list /run/rootfs")
        for subvolume in ("@root", "@home", "@nix", "@log"):
            assert subvolume in subvolumes, (subvolume, subvolumes)
        installer.succeed("umount /run/rootfs")

    with subtest("the installed generation and flake source are on the disk"):
        installer.succeed(
            "mkdir -p /run/target-root && mount -o ro,subvol=@root ${rootDevice} /run/target-root"
        )
        installer.succeed(
            "mkdir -p /run/target-nix && mount -o ro,subvol=@nix ${rootDevice} /run/target-nix"
        )
        installer.succeed("test -f /run/target-root/etc/nixos/flake.nix")
        installer.succeed("test -f /run/target-root/etc/nixos/distro/flake.nix")
        profile = installer.succeed(
            "readlink -f /run/target-nix/var/nix/profiles/system"
        ).strip()
        # The generation on disk is exactly the closure the installer was
        # built with, not something rebuilt in the VM.
        assert profile == installed, (profile, installed)

    for mount in ("/run/target-nix", "/run/target-root", "/run/esp"):
        installer.succeed("umount " + mount)
    ${lib.optionalString encrypted ''installer.succeed("cryptsetup close check")''}
    installer.succeed("sync")
    installer.shutdown()

    # The same disk, booted this time: the target node shares the live node's
    # state directory, so its diskImage is the installed disk.
    target.state_dir = installer.state_dir
    target.start()
    ${lib.optionalString encrypted ''
      # The initrd asks for the passphrase on the console; type it there. This
      # is the real passphrase prompt, with no network in the VM.
      target.wait_for_console_text("passphrase", timeout=600)
      target.send_chars("${luksPassword}\n")
    ''}
    target.wait_for_unit("multi-user.target", timeout=2400)

    with subtest("the installed system cold-booted from firmware"):
        # There is no -kernel on the target node: /sys/firmware/efi existing
        # means OVMF ran, and the bootloader entry on the disk is the only way
        # to the installed kernel.
        target.succeed("test -d /sys/firmware/efi")
        target.succeed("test -f /boot/loader/loader.conf")
        status = target.succeed("bootctl status")
        print(status)
        assert "Firmware: UEFI" in status, status
        assert "Product: systemd-boot" in status, status
        # OVMF found the removable fallback because the NVRAM starts empty; no
        # firmware boot entry was written by the installer.
        assert "/EFI/BOOT/BOOTX64.EFI" in status, status
        assert "No boot loaders listed in EFI Variables" in status, status
        # The entry the firmware booted points at the installed generation, and
        # its title is the distro name.
        assert "init=" + installed + "/init" in status, status
        assert "title: MeiNixOS" in status, status

    with subtest("it is the installed profile, not the live session"):
        assert target.succeed("uname -n").strip() == "${host}"
        booted = target.succeed("readlink -f /run/booted-system").strip()
        current = target.succeed("readlink -f /run/current-system").strip()
        assert booted == installed, (booted, installed)
        assert current == installed, (current, installed)
        assert booted != live, (booted, live)
        print("booted-system:", booted)
        print("current-system:", current)
        print("live toplevel:", live)
        # The host profile keeps SSH, tailscale and syncthing; the live profile
        # forces all three off.
        assert target.succeed("systemctl is-enabled sshd").strip() == "enabled"
        assert target.succeed("systemctl is-enabled tailscaled").strip() == "enabled"
        assert target.succeed("systemctl is-enabled syncthing").strip() == "enabled"

    ${lib.optionalString encrypted ''
      with subtest("the root is on the LUKS mapper the initrd opened"):
        root = target.succeed("findmnt -no SOURCE,FSTYPE /")
        assert "/dev/mapper/" in root, root
        assert "btrfs" in root, root
        # cryptsetup status is the authoritative check: the mapper is active
        # and it is the LUKS2 container the installer formatted.
        status = target.succeed("cryptsetup status nixroot")
        print(status)
        assert "is active" in status, status
        assert "LUKS2" in status, status
        target.succeed("test -e /dev/mapper/nixroot")
    ''}
    ${lib.optionalString (!encrypted) ''
      with subtest("the root is the plain NIXROOT btrfs"):
        # findmnt renders the source as /dev/vda2[/@root] for a subvolume.
        root = target.succeed("findmnt -no SOURCE,FSTYPE /")
        assert "/@root" in root, root
        assert "btrfs" in root, root
        assert target.succeed("blkid -o value -s LABEL /dev/vda2").strip() == "NIXROOT"
    ''}

    with subtest("the rest of the disk layout"):
        boot = target.succeed("findmnt -no SOURCE,FSTYPE /boot")
        assert "/dev/vda1" in boot and "vfat" in boot, boot
        target.succeed("test -f /etc/nixos/flake.nix")
        # /home and /nix are the other subvolumes of the same filesystem.
        target.succeed("findmnt -no SOURCE,OPTIONS /nix | grep -q @nix")
        target.succeed("findmnt -no SOURCE,OPTIONS /home | grep -q @home")
  '';
}
