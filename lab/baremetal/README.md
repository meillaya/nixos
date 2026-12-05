# Bare-metal OS lab

Freestanding i386 and x86_64 kernels with a set of boot paths, from a 512-byte
MBR to UEFI, all verified by the same harness: a serial banner in a log file
plus an exit code.

## Rungs

| Target | What it adds | Firmware |
| --- | --- | --- |
| `make test` | QEMU multiboot loader, ELF at 1 MiB | BIOS |
| `make test-sector` | 512-byte MBR, real mode at `0x7C00` | BIOS |
| `make test-pm` | MBR reads the kernel, GDT, 32-bit protected mode | BIOS |
| `make test-hh` | stage2 builds page tables, kernel above 3 GiB | BIOS |
| `make test-int` | IDT, remapped PIC, PIT at 100 Hz | BIOS |
| `make test-heap` | bump allocator over a 1 MiB arena | BIOS |
| `make test-fault` | 32-gate IDT, page fault taken on purpose | BIOS |
| `make test-long` | PAE paging, EFER.LME, 64-bit kernel | BIOS |
| `make test-uefi` | PE/COFF app in C on a FAT ESP | OVMF |
| `make test-uefi-svc` | same, but printing through ConOut | OVMF |
| `make test-rust` | PE/COFF app in `no_std` Rust | OVMF |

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
make heap        build/heap.img, bump allocator
make fault       build/fault.img, IDT and a page fault
make long        build/long.img, 64-bit long mode
make uefi        build/BOOTX64.EFI and the ESP directory
make uefi-svc    build/BOOTX64-SVC.EFI, ConOut boot service
make rust        build/BOOTX64-RUST.EFI and its ESP directory
```

Everything comes from the flake. The UEFI targets need the firmware paths the
dev shell exports:

```
nix develop
make test-int
make test-long
make test-uefi-svc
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
linker-pm.ld flat binary at 0x10000 for the protected-mode paths
linker-stage2.ld  paging stub at 0x8000
linker-hh.ld flat binary at 0xC0010000, the higher-half kernel
linker-long.ld 64-bit flat binary at 0x10000
src/boot.S   multiboot header, stack, jump to kmain
src/boot-sector.asm  512-byte MBR, nasm, real mode at 0x7C00
src/boot-pm.asm      MBR: int 13h disk read, GDT, protected mode, jump to 0x10000
src/boot-hh.asm      MBR: loads stage2 at 0x8000 and the kernel at 0x10000
src/entry-pm.S       flat 32-bit entry for the protected-mode kernels
src/entry-hh.S       higher-half entry, stack, call kmain
src/entry-long.S     64-bit entry for the long-mode kernel
src/stage2-hh.S      page directory, PSE, paging, jump to 0xC0010000
src/stage2-long.asm  PAE, one 1 GiB page, EFER.LME, far jump to 64-bit
src/isr.S            timer interrupt stub
src/isr-faults.S     stubs for the 32 processor exceptions
src/interrupts.c     IDT, PIC remap, PIT, the three-tick demo
src/faults.c         exception IDT, page-fault handler reading CR2
src/heap.c           bump allocator over a static arena
src/serial.c         shared COM1 console
src/kernel.c         banner and the per-rung demos
src/kernel64.c       64-bit kernel: paging on, banner, exit
src/uefi.c           PE/COFF UEFI app in C
src/uefi-svc.c       PE/COFF app printing through ConOut
src/uefi.rs          PE/COFF UEFI app in Rust, no_std
```

## Verified here

```
$ make clean test test-fail test-sector test-pm test-hh test-int \
    test-heap test-fault test-long test-uefi test-uefi-svc test-rust
qemu exit: 33
PASS
... one PASS per target, plus the test-fail line
```

Notes on the two paths with the sharpest edges:

- **Higher half** keeps its symbols above 3 GiB, so a pass proves the mapping:

  ```
  $ llvm-nm build/kernel-hh.elf | grep -E '(_start|kmain)$'
  c0010000 T _start
  c0010020 T kmain
  ```

- **Long mode** uses one 1 GiB page in the PDPT, so the CPU needs 1 GiB page
  support (PDPE1GB). Every x86_64 CPU QEMU models has it. The MBR and stage2
  are the same bytes the higher-half path uses; only the stage2 differs.

The nix-wrapped clang prints two harmless warnings (`--target` not matching the
wrapper's native target, unused wrapper flags) on every compile. They are
noise; swap `clang` for `pkgs.llvmPackages.clang-unwrapped` in the flake if you
would rather not see them. The flake disables the wrapper PIC default, which
the PE/COFF target rejects.

## Where to take it next

- **SMP and the APIC**: replace the PIC with the local and IO APICs, then start
  the application processors through INIT and SIPI. The largest remaining step
  from this base to a real kernel.
- **A real allocator**: free lists and coalescing on top of the bump arena,
  then the Rust `alloc` crate behind a global allocator.
- **UEFI memory map**: call `GetMemoryMap` and `ExitBootServices`, then run the
  kernel on the memory the firmware described.
- **A filesystem**: a read-only initrd or FAT reader, so the kernel can load
  more than the sectors the MBR read.

## In a VM

The lab works unchanged inside a smolvm machine (`--nested` for KVM, or plain
TCG), a NixOS container image, or any Linux box. Inside a VM the toolchain and
QEMU are the same; the extra layer only changes the device model and the
speed, not the workflow. Keep the workspace unmounted if you want the lab's
writes bounded to the guest.
