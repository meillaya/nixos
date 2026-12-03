#!/usr/bin/env python3
"""Offline NixOS installer for the live ISO.

The installed systems are prebuilt and carried by the ISO, so installation
needs no network and no evaluation. This script asks which host this is and
whether to encrypt the disk, partitions the selected disk (a plain btrfs root,
or a LUKS2 container labelled NIXCRYPT with the btrfs labelled NIXROOT inside
it), copies the matching prebuilt system with `nixos-install --system`, sets
the user's password, and copies the flake source to /etc/nixos.

Usage:
    sudo nixos-install-tui
    sudo nixos-install-tui --disk /dev/nvme0n1 --host remembrance --no-encrypt --yes
    sudo nixos-install-tui --list-disks
    sudo nixos-install-tui --list-hosts
    sudo nixos-install-tui --disk /dev/nvme0n1 --yes --non-interactive \
        --host antagony --encrypt --luks-password-file /run/user/1000/luks \
        --password-file /run/user/1000/password
    sudo nixos-install-tui --test --disk /dev/vdb --host remembrance --no-encrypt \
        --yes --non-interactive
"""

# /// script
# requires-python = ">=3.11"
# dependencies = []
# ///

from __future__ import annotations

import argparse
import getpass
import json
import os
import pathlib
import shutil
import subprocess
import sys
import time

TARGET = pathlib.Path("/mnt")
LOG = pathlib.Path("/tmp/nixos-install.log")
MIN_DISK_BYTES = 16 * 1024**3
# The live medium is a USB disk. Excluding USB transports keeps the Ventoy
# stick out of the target list and out of an explicit --disk selection.
EXCLUDED_TRANSPORTS = frozenset({"usb"})
# zram and device-mapper entries are not install targets.
EXCLUDED_NAME_PREFIXES = ("/dev/zram", "/dev/dm-", "/dev/loop", "/dev/md")
QUIET = False

# The installed hosts the medium carries, with the one-line description the
# interactive prompt and the GUI show.
HOSTS = {
    "remembrance": "the workstation this medium was built from",
    "antagony": "the matching second workstation",
}
# The LUKS2 container the encrypted variant's initrd opens by label.
LUKS_LABEL = "NIXCRYPT"
LUKS_MAPPER = "nixroot"

INSTALLED_SYSTEMS = os.environ.get("NIXOS_INSTALLED_SYSTEMS", "")
FLAKE_SOURCE = os.environ.get("NIXOS_FLAKE_SOURCE", "")
BOOT_LABEL = os.environ.get("NIXBOOT_LABEL", "NIXBOOT")
ROOT_LABEL = os.environ.get("NIXROOT_LABEL", "NIXROOT")
LIVE_USER = os.environ.get("NIXOS_LIVE_USER", "mei")


def log(message: str) -> None:
    if QUIET:
        return
    print(message, flush=True)
    LOG.parent.mkdir(parents=True, exist_ok=True)
    with LOG.open("a", encoding="utf-8") as handle:
        handle.write(message + "\n")


def die(message: str) -> "NoReturn":
    # Errors go to stderr so --list-disks can keep stdout as clean JSON.
    print(f"install: {message}", file=sys.stderr, flush=True)
    if not QUIET:
        LOG.parent.mkdir(parents=True, exist_ok=True)
        with LOG.open("a", encoding="utf-8") as handle:
            handle.write(f"install: {message}\n")
    raise SystemExit(1)


def run(
    argv: list[str],
    *,
    input_text: str | None = None,
    check: bool = True,
    quiet: bool | None = None,
) -> subprocess.CompletedProcess[str]:
    quiet = QUIET if quiet is None else quiet
    if not quiet:
        log("+ " + " ".join(argv))
    result = subprocess.run(
        argv,
        input=input_text,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    )
    if result.stdout and not quiet:
        for line in result.stdout.splitlines():
            log("  " + line)
    if check and result.returncode != 0:
        die(f"command failed ({result.returncode}): {' '.join(argv)}")
    return result


def require_root() -> None:
    if os.geteuid() != 0:
        die("run as root (sudo nixos-install-tui)")


def require_uefi() -> None:
    if not pathlib.Path("/sys/firmware/efi").is_dir():
        die("this installer needs UEFI firmware; BIOS boot is not supported")


def block_devices() -> list[dict[str, object]]:
    result = run(
        ["lsblk", "--json", "-b", "-d", "-p", "-o", "NAME,SIZE,TYPE,TRAN,MODEL,RO"],
        check=False,
    )
    if result.returncode != 0:
        die("could not list block devices")
    data = json.loads(result.stdout or "{}")
    return list(data.get("blockdevices", []))


def parent_disk(source: str) -> str | None:
    source = source.strip()
    if not source.startswith("/dev/"):
        return None
    result = run(["lsblk", "-no", "PKNAME", source], check=False)
    name = result.stdout.strip().splitlines()
    if not name:
        return None
    parent = name[0].strip()
    return f"/dev/{parent}" if parent else source


def live_disks() -> set[str]:
    disks: set[str] = set()
    for mount in ("/iso", "/nix/.ro-store", "/nix/store"):
        result = run(["findmnt", "-no", "SOURCE", mount], check=False)
        if result.returncode != 0 or not result.stdout.strip():
            continue
        source = result.stdout.strip()
        if source.startswith("/dev/"):
            disk = parent_disk(source)
            if disk:
                disks.add(disk)
    return disks


def read_only(disk: str) -> bool:
    name = pathlib.Path(disk).name
    path = pathlib.Path("/sys/block") / name / "ro"
    try:
        return path.read_text(encoding="utf-8").strip() == "1"
    except OSError:
        return False


def eligible_disks() -> list[dict[str, object]]:
    live = live_disks()
    result = []
    for device in block_devices():
        name = str(device.get("name", ""))
        kind = str(device.get("type", ""))
        if kind != "disk" or not name.startswith("/dev/"):
            continue
        if name in live or read_only(name):
            continue
        if any(name.startswith(prefix) for prefix in EXCLUDED_NAME_PREFIXES):
            continue
        transport = str(device.get("tran") or "").lower()
        if transport in EXCLUDED_TRANSPORTS:
            continue
        size = int(device.get("size") or 0)
        if size < MIN_DISK_BYTES:
            continue
        result.append(device)
    return result


def human(size: object) -> str:
    value = float(size or 0)
    for unit in ("B", "KiB", "MiB", "GiB", "TiB"):
        if value < 1024 or unit == "TiB":
            return f"{value:.1f} {unit}"
        value /= 1024
    return f"{value:.1f} TiB"


def list_disks() -> int:
    disks = eligible_disks()
    for device in disks:
        device["size_human"] = human(device.get("size"))
    print(json.dumps(disks, indent=2))
    return 0


def list_hosts() -> int:
    print(json.dumps([{"name": name, "description": text} for name, text in HOSTS.items()], indent=2))
    return 0


def describe_disk(device: dict[str, object]) -> None:
    print(
        f"\nTarget: {device['name']}\n"
        f"  size:  {human(device.get('size'))}\n"
        f"  model: {device.get('model') or 'unknown'}\n"
        "Everything on this disk will be erased."
    )


def choose_disk(explicit: str | None, non_interactive: bool) -> str:
    disks = eligible_disks()
    if explicit:
        selected = next((device for device in disks if str(device["name"]) == explicit), None)
        if selected is None:
            die(f"{explicit} is not an eligible whole disk (UEFI, >=16 GiB, internal, not the live medium)")
        describe_disk(selected)
        return explicit
    if non_interactive:
        die("--non-interactive needs --disk")
    if not disks:
        die("no eligible disk found; pass --disk explicitly")

    # A single internal disk needs no selection prompt.
    if len(disks) == 1:
        describe_disk(disks[0])
        return str(disks[0]["name"])

    print("\nEligible disks:")
    for index, device in enumerate(disks, start=1):
        print(
            f"  {index}. {device['name']}  {human(device.get('size'))}  "
            f"{device.get('model') or 'unknown model'}  {device.get('tran') or ''}"
        )
    choice = input("\nDisk number: ").strip()
    try:
        selected = disks[int(choice) - 1]
    except (ValueError, IndexError):
        die("invalid disk selection")
    describe_disk(selected)
    return str(selected["name"])


def choose_host(args: argparse.Namespace) -> str:
    if args.host:
        return args.host
    if args.non_interactive:
        die("--non-interactive needs --host remembrance|antagony")
    names = list(HOSTS)
    print("\nHost:")
    for index, name in enumerate(names, start=1):
        print(f"  {index}. {name:<12} {HOSTS[name]}")
    choice = input("\nHost number: ").strip()
    try:
        return names[int(choice) - 1]
    except (ValueError, IndexError):
        die("invalid host selection")


def choose_encryption(args: argparse.Namespace) -> bool:
    if args.encrypt is not None:
        return args.encrypt
    if args.non_interactive:
        die("--non-interactive needs --encrypt or --no-encrypt")
    answer = input("Encrypt the disk with LUKS2? [y/N] ").strip().lower()
    return answer in ("y", "yes")


def read_secret_file(path: str, what: str) -> str:
    file = pathlib.Path(path)
    try:
        mode = file.stat().st_mode & 0o777
    except OSError as exc:
        die(f"cannot stat {what} file: {exc}")
    if mode & 0o077:
        die(f"{what} file must not be readable or writable by group or other")
    try:
        lines = file.read_text(encoding="utf-8").splitlines()
    except OSError as exc:
        die(f"cannot read {what} file: {exc}")
    if not lines or not lines[0]:
        die(f"{what} file is empty")
    try:
        file.unlink()
    except OSError:
        pass
    return lines[0]


def choose_password(args: argparse.Namespace) -> str:
    password: str | None
    if args.password_file:
        password = read_secret_file(args.password_file, "password")
    else:
        password = os.environ.get("NIXOS_PASSWORD")
    if password is None:
        if args.non_interactive:
            die("set --password-file or NIXOS_PASSWORD for --non-interactive")
        password = getpass.getpass(f"Password for {LIVE_USER}: ")
        if password != getpass.getpass("Repeat password: "):
            die("passwords do not match")
    if not password:
        die("password must not be empty")
    return password


def choose_luks_passphrase(args: argparse.Namespace, encrypted: bool) -> str | None:
    if not encrypted:
        return None
    passphrase: str | None
    if args.luks_password_file:
        passphrase = read_secret_file(args.luks_password_file, "LUKS passphrase")
    else:
        passphrase = os.environ.get("NIXOS_LUKS_PASSWORD")
    if passphrase is None:
        if args.non_interactive:
            die("set --luks-password-file or NIXOS_LUKS_PASSWORD for --non-interactive")
        passphrase = getpass.getpass("LUKS passphrase: ")
        if passphrase != getpass.getpass("Repeat LUKS passphrase: "):
            die("LUKS passphrases do not match")
    if not passphrase:
        die("the LUKS passphrase must not be empty")
    return passphrase


def installed_systems() -> dict[str, dict[str, str]]:
    if not INSTALLED_SYSTEMS:
        die("NIXOS_INSTALLED_SYSTEMS is not set; this medium carries no prebuilt system")
    try:
        data = json.loads(INSTALLED_SYSTEMS)
    except json.JSONDecodeError as exc:
        die(f"NIXOS_INSTALLED_SYSTEMS is not valid JSON: {exc}")
    if not isinstance(data, dict):
        die("NIXOS_INSTALLED_SYSTEMS is not a JSON object")
    return data


def select_toplevel(host: str, encrypted: bool) -> str:
    variant = "luks" if encrypted else "plain"
    system = installed_systems().get(host, {}).get(variant)
    if not system:
        die(f"this medium does not carry the {host} {variant} system")
    if not pathlib.Path(system).is_dir():
        die(f"the prebuilt system is missing from the store: {system}")
    return system


def partition_name(disk: str, number: int) -> str:
    return f"{disk}p{number}" if disk[-1:].isdigit() else f"{disk}{number}"


def partition(disk: str, encrypted: bool) -> tuple[str, str]:
    run(["wipefs", "-a", "-f", disk])
    # The type is a GPT type GUID or a GPT shortcut. The MBR hex codes EF00
    # and 8300 are not GPT types: sfdisk aborts the whole script with
    # "Failed to add #1 partition: Invalid argument" and no partition is
    # created. U is the EFI System GUID, L is the Linux filesystem GUID.
    root_name = LUKS_LABEL if encrypted else ROOT_LABEL
    layout = (
        "label: gpt\n"
        f'size=1GiB, type=U, name="{BOOT_LABEL}"\n'
        f'type=L, name="{root_name}"\n'
    )
    run(["sfdisk", "--wipe", "always", "--wipe-partitions", "always", disk], input_text=layout)
    run(["udevadm", "settle"], check=False)
    run(["partx", "-u", disk], check=False)
    time.sleep(1)
    boot = partition_name(disk, 1)
    root = partition_name(disk, 2)
    if not pathlib.Path(boot).exists() or not pathlib.Path(root).exists():
        die(f"partitioning {disk} did not create the expected partitions")
    return boot, root


def write_keyfile(passphrase: str) -> pathlib.Path:
    path = pathlib.Path("/run") / "nixos-install-luks.key"
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as handle:
        handle.write(passphrase)
    return path


def mount_layout(root: str, boot: str, encrypted: bool, passphrase: str | None) -> None:
    TARGET.mkdir(parents=True, exist_ok=True)
    run(["mkfs.fat", "-F", "32", "-n", BOOT_LABEL, boot])

    if encrypted:
        if passphrase is None:
            die("the encrypted layout needs a LUKS passphrase")
        keyfile = write_keyfile(passphrase)
        try:
            run(
                [
                    "cryptsetup",
                    "luksFormat",
                    "--type",
                    "luks2",
                    "--label",
                    LUKS_LABEL,
                    "--batch-mode",
                    "--key-file",
                    str(keyfile),
                    root,
                ]
            )
            run(["cryptsetup", "open", "--key-file", str(keyfile), root, LUKS_MAPPER])
        finally:
            keyfile.unlink(missing_ok=True)
        device = f"/dev/mapper/{LUKS_MAPPER}"
    else:
        device = root

    run(["mkfs.btrfs", "-f", "-L", ROOT_LABEL, device])

    run(["mount", device, str(TARGET)])
    for subvolume in ("@root", "@home", "@nix", "@log"):
        run(["btrfs", "subvolume", "create", str(TARGET / subvolume)])
    run(["umount", str(TARGET)])

    run(["mount", "-o", "subvol=@root,compress=zstd:3,noatime", device, str(TARGET)])
    for subvolume, mountpoint in (
        ("@home", "home"),
        ("@nix", "nix"),
        ("@log", "var/log"),
    ):
        path = TARGET / mountpoint
        path.mkdir(parents=True, exist_ok=True)
        run(["mount", "-o", f"subvol={subvolume},compress=zstd:3,noatime", device, str(path)])
    (TARGET / "boot").mkdir(parents=True, exist_ok=True)
    run(["mount", "-o", "umask=0077", boot, str(TARGET / "boot")])


def unmount() -> None:
    result = run(["umount", "-R", str(TARGET)], check=False)
    if result.returncode != 0:
        log(f"install: warning: could not unmount {TARGET} cleanly")


def close_luks() -> None:
    result = run(["cryptsetup", "close", LUKS_MAPPER], check=False)
    if result.returncode != 0:
        log(f"install: warning: could not close {LUKS_MAPPER}")


def show_layout() -> None:
    run(["lsblk", "-o", "NAME,SIZE,LABEL,PARTLABEL,FSTYPE,MOUNTPOINTS"])
    run(["btrfs", "subvolume", "list", str(TARGET)])


def closure_bytes(system: str) -> int:
    result = run(
        ["nix", "path-info", "--closure-size", "--offline", "--json", system],
        check=False,
        quiet=True,
    )
    if result.returncode == 0:
        try:
            data = json.loads(result.stdout)
            return sum(int(item.get("closureSize", 0)) for item in data.values())
        except (json.JSONDecodeError, AttributeError):
            pass
    # No `nix path-info`: sum the store path sizes instead. This is the size
    # of the paths, not their disk usage, but it is the same measure the
    # closure-size field uses.
    result = run(["nix-store", "--query", "--requisites", system], check=False, quiet=True)
    if result.returncode != 0:
        die("cannot compute the size of the selected system")
    total = 0
    for path in result.stdout.splitlines():
        try:
            total += pathlib.Path(path).stat().st_size
        except OSError:
            pass
    return total


def check_space(system: str) -> None:
    closure = closure_bytes(system)
    margin = max(2 * 1024**3, closure // 10)
    required = closure + margin
    result = run(["df", "-B1", "--output=avail", str(TARGET)], check=False, quiet=True)
    lines = result.stdout.splitlines()
    try:
        available = int(lines[-1].strip())
    except (ValueError, IndexError):
        die("cannot read the free space of the target")
    log(
        f"install: {system} needs {human(closure)}, margin {human(margin)}, "
        f"{human(available)} free on the target"
    )
    if available < required:
        die(f"the disk is too small: {human(required)} needed, {human(available)} free")


def install(password: str, system: str) -> None:
    if not FLAKE_SOURCE:
        die("NIXOS_FLAKE_SOURCE is not set")

    (TARGET / "etc/nixos").mkdir(parents=True, exist_ok=True)
    run(
        [
            "nixos-install",
            "--root",
            str(TARGET),
            "--system",
            system,
            "--no-root-passwd",
            "--no-channel-copy",
        ]
    )

    run(
        ["nixos-enter", "--root", str(TARGET), "-c", "chpasswd"],
        input_text=f"{LIVE_USER}:{password}\n",
    )

    source = pathlib.Path(FLAKE_SOURCE)
    if not source.is_dir():
        die(f"flake source is not a directory: {source}")
    shutil.copytree(source, TARGET / "etc/nixos", dirs_exist_ok=True, symlinks=True)
    run(["chmod", "-R", "u+w", str(TARGET / "etc/nixos")])

    log_path = TARGET / "var/log/nixos-install.log"
    log_path.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(LOG, log_path)


def main() -> int:
    global QUIET

    parser = argparse.ArgumentParser(description="Install a prebuilt NixOS system on a disk.")
    parser.add_argument("--disk", help="whole-disk device, for example /dev/nvme0n1")
    parser.add_argument("--host", choices=sorted(HOSTS), help="which host this install is")
    parser.add_argument(
        "--encrypt",
        dest="encrypt",
        action="store_true",
        help="encrypt the root partition with LUKS2 (label NIXCRYPT)",
    )
    parser.add_argument(
        "--no-encrypt",
        dest="encrypt",
        action="store_false",
        help="leave the root partition unencrypted",
    )
    parser.set_defaults(encrypt=None)
    parser.add_argument("--yes", action="store_true", help="skip the typed confirmation")
    parser.add_argument("--non-interactive", action="store_true", help="never prompt")
    parser.add_argument(
        "--password-file",
        help="read the login password from this file (mode 0600)",
    )
    parser.add_argument(
        "--luks-password-file",
        help="read the LUKS passphrase from this file (mode 0600)",
    )
    parser.add_argument(
        "--list-disks",
        action="store_true",
        help="print eligible disks as JSON and exit",
    )
    parser.add_argument(
        "--list-hosts",
        action="store_true",
        help="print the installed hosts as JSON and exit",
    )
    parser.add_argument("--test", action="store_true", help="partition and mount, then stop")
    args = parser.parse_args()

    if args.list_disks:
        QUIET = True
        return list_disks()
    if args.list_hosts:
        QUIET = True
        return list_hosts()

    LOG.write_text("", encoding="utf-8")
    os.chmod(LOG, 0o600)
    require_root()
    require_uefi()

    host = choose_host(args)
    encrypted = choose_encryption(args)
    disk = choose_disk(args.disk, args.non_interactive)
    if not args.yes and not args.non_interactive and input(f'Type "YES" to erase {disk}: ') != "YES":
        die("cancelled")

    # Secrets are collected before the first disk write: the LUKS passphrase
    # formats the container, and the login password is written after the
    # system copy.
    password = None if args.test else choose_password(args)
    passphrase = choose_luks_passphrase(args, encrypted)
    system = None if args.test else select_toplevel(host, encrypted)

    log(f"install: host {host}, {'encrypted' if encrypted else 'unencrypted'} root")
    log(f"install: target {disk}")
    mounted = False
    try:
        boot, root = partition(disk, encrypted)
        mount_layout(root, boot, encrypted, passphrase)
        mounted = True
        show_layout()

        if args.test:
            log("install: test mode complete; no system was installed")
            return 0

        assert system is not None and password is not None
        check_space(system)
        install(password, system)
        log("install: complete; remove the ISO and reboot into the installed system")
        return 0
    finally:
        if mounted:
            unmount()
        if encrypted:
            close_luks()


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except KeyboardInterrupt:
        raise SystemExit(130)
