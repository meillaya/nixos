# Bare-metal OS lab

A freestanding i386 kernel with four BIOS boot paths and two UEFI apps, all
verified by the same harness: a serial banner in a log file plus an exit code.

## Boot paths

| Target | Path | Firmware |
| --- | --- | --- |
| `make test` | QEMU multiboot loader, ELF at 1 MiB | BIOS |
| `make test-sector` | 512-byte MBR, real mode at `0x7C00` | BIOS |
| `make test-pm` | MBR reads the kernel, GDT, 32-bit protected mode | BIOS |
| `make test-hh` | stage2 builds page tables, kernel above 3 GiB | BIOS |
| `make test-int` | same as `pm`, plus IDT, PIC and PIT interrupts | BIOS |
| `make test-uefi` | PE/COFF C app on a FAT ESP | OVMF |
| `make test-rust` | the same app in Rust, `no_std` | OVMF |

## Commands

```
make             build/kernel.elf (multiboot)
make run         boot it, serial console on your terminal
make test        assert the serial banner and exit code 33
make test-fail   build a kernel that exits wrongly, prove the harness notices
make debug       wait for gdb on :1234
make disasm      objdump the kernel
make sector      build/boot.img, a 512-byte real-mode MBR
make pm          build/pm.img, MBR + flat kernel in protected mode
make hh          build/hh.img, paging and a kernel above 3 GiB
make int         build/int.img, interrupts enabled
make uefi        build/BOOTX64.EFI and the ESP directory
make rust        build/BOOTX64-RUST.EFI and its ESP directory
```

Everything comes from the flake. The UEFI targets need the firmware paths the
dev shell exports:

```
nix develop
make test-int
make test-uefi
nix develop --command make -C lab/baremetal test-rust   # from the repo root
```

## How it verifies

Three independent signals, all observable from outside the guest:

- **serial**: the kernel writes its banner to COM1, which QEMU records with
  `-serial file:build/<target>.log`. The harness greps it.
- **exit code**: the `isa-debug-exit` device maps an I/O write to QEMU's exit
  status, `(value << 1) | 1`. Writing 16 gives 33, the pass value.
- **gdb**: `make debug` starts QEMU with `-s -S`, so the first instruction is
  not executed until a debugger attaches. Breakpoints at `_start` and `kmain`
  are the fastest way to see a triple fault.

`make test-fail` rebuilds with `-DEXIT_VALUE=32` and asserts that the harness
notices. A test that cannot fail is not a test.

## Layout

```
flake.nix    clang, lld, nasm, qemu, gdb, mtools, OVMF paths, rust + uefi target
linker.ld    i386 ELF at 1 MiB, multiboot header first
linker-pm.ld flat binary at 0x10000 for the protected-mode path
linker-stage2.ld  paging stub at 0x8000
linker-hh.ld flat binary at 0xC0010000, the higher-half kernel
src/boot.S   multiboot header, stack, jump to kmain
src/boot-sector.asm  512-byte MBR, nasm, real mode at 0x7C00
src/boot-pm.asm      MBR: int 13h disk read, GDT, protected mode, jump to 0x10000
src/boot-hh.asm      MBR: loads stage2 at 0x8000 and the kernel at 0x10000
src/entry-pm.S       flat 32-bit entry for the protected-mode kernel
src/entry-hh.S       higher-half entry, stack, call kmain
src/stage2-hh.S      page directory, PSE, paging, jump to 0xC0010000
src/isr.S            timer interrupt stub
src/interrupts.c     IDT, PIC remap, PIT, the three-tick demo
src/serial.c         shared COM1 console
src/kernel.c         banner, optional interrupt demo, isa-debug-exit
src/uefi.c           PE/COFF UEFI app in C
src/uefi.rs          PE/COFF UEFI app in Rust, no_std
```

One kernel source builds for every BIOS path; the UEFI targets have their own
entry because the firmware ABI and the loader differ.

## Verified here

```
$ make test test-sector test-pm test-hh test-int test-uefi test-rust
qemu exit: 33
PASS
... one PASS per target
```

The higher-half run keeps its symbols above 3 GiB, so a pass also proves the
mapping:

```
$ llvm-nm build/kernel-hh.elf | grep -E '(_start|kmain)$'
c0010000 T _start
c0010020 T kmain
```

`build/BOOTX64.EFI` and `build/BOOTX64-RUST.EFI` are both
`PE32+ executable for EFI (application), x86-64`, and OVMF serial shows
`BdsDxe: starting Boot0002` before either banner.

The nix-wrapped clang prints two harmless warnings (`--target` not matching the
wrapper's native target, unused wrapper flags) on every compile. They are
noise; swap `clang` for `pkgs.llvmPackages.clang-unwrapped` in the flake if you
would rather not see them. The flake disables the wrapper PIC default, which
the PE/COFF target rejects.

## Where to take it next

- **Long mode**: a second stage that builds 4-level page tables, sets EFER.LME,
  and jumps to a 64-bit kernel. The natural follow-up to the higher half and
  the prerequisite for a modern kernel.
- **More interrupts**: a full ISR table with error-code handling, page-fault
  reporting, and the keyboard, so a fault prints instead of resetting.
- **A heap**: a bump allocator over a reserved region, then a linked-list
  allocator. The first rung that needs Rust's alloc crate or C's malloc shape.
- **UEFI boot services**: take the system table and use `ConOut`,
  `GetMemoryMap` and `ExitBootServices` instead of raw port I/O.

## In a VM

The lab works unchanged inside a smolvm machine (`--nested` for KVM, or plain
TCG), a NixOS container image, or any Linux box. Inside a VM the toolchain and
QEMU are the same; the extra layer only changes the device model and the
speed, not the workflow. Keep the workspace unmounted if you want the lab's
writes bounded to the guest.
