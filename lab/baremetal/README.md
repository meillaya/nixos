# Bare-metal OS lab

A freestanding i386 kernel with four boot paths and one test harness: QEMU's
multiboot loader, a 512-byte real-mode MBR, a two-stage MBR that enters 32-bit
protected mode on its own, and a higher-half kernel that builds page tables and
runs above 3 GiB.

```
make            build/kernel.elf
make run        boot it, serial console on your terminal
make test       boot it, assert the serial banner and exit code 33
make test-fail  build a kernel that exits wrongly, prove the harness notices
make debug      wait for gdb on :1234
make disasm     objdump the kernel
make sector     build/boot.img, a 512-byte real-mode MBR
make test-sector  boot the MBR, same serial and exit-code checks
make pm         build/pm.img, MBR + flat kernel in protected mode
make test-pm    boot it, assert both banners and the exit code
make hh         build/hh.img, paging and a kernel above 3 GiB
make test-hh    boot it, assert both banners and the exit code
```

Everything comes from the flake:

```
nix develop
make test
```

## How it verifies

Three independent signals, all observable from outside the guest:

- **serial**: the kernel writes its banner to COM1, which QEMU records with
  `-serial file:build/serial.log`. The harness greps it.
- **exit code**: the `isa-debug-exit` device maps an I/O write to QEMU's exit
  status, `(value << 1) | 1`. Writing 16 gives 33, the pass value. A kernel
  that fails can exit with something else and `make` fails.
- **gdb**: `make debug` starts QEMU with `-s -S`, so the first instruction is
  not executed until a debugger attaches. Breakpoints at `_start` and `kmain`
  are the fastest way to see a triple fault.

`make test-fail` rebuilds with `-DEXIT_VALUE=32` and asserts that the harness
notices. A test that cannot fail is not a test.

## Layout

```
flake.nix    clang, lld, nasm, qemu, gdb, xorriso, mtools
linker.ld    i386 ELF at 1 MiB, multiboot header first
linker-pm.ld flat binary at 0x10000 for the protected-mode path
linker-stage2.ld  paging stub at 0x8000
linker-hh.ld flat binary at 0xC0010000, the higher-half kernel
src/boot.S   multiboot header, stack, jump to kmain
src/boot-sector.asm  512-byte MBR, nasm, real mode at 0x7C00
src/boot-pm.asm      MBR: int 13h disk read, GDT, protected mode, jump to 0x10000
src/entry-pm.S       flat 32-bit entry for the protected-mode kernel
src/boot-hh.asm      MBR: loads stage2 at 0x8000 and the kernel at 0x10000
src/stage2-hh.S      page directory, PSE, paging, jump to 0xC0010000
src/entry-hh.S       higher-half entry, stack, call kmain
src/io.h     inb/outb/outl
src/kernel.c serial console, banner, isa-debug-exit
Makefile     build, run, test, test-fail, debug, sector, test-sector, pm, test-pm, hh, test-hh
```

## Verified here

```
$ make test
qemu exit: 33
PASS

$ make test-fail
qemu exit: 65
PASS: harness noticed 65 instead of 33

$ make sector test-sector
build/boot.img: DOS/MBR boot sector
0001fe 55 aa
qemu exit: 33
PASS

$ make pm test-pm
build/pm.img: DOS/MBR boot sector
qemu exit: 33
PASS

$ make hh test-hh
build/hh.img: DOS/MBR boot sector
qemu exit: 33
PASS
```

The protected-mode run logs both banners: the MBR reading the kernel and
entering protected mode, then the C kernel on the other side of the GDT.

`build/kernel-hh.elf` keeps its symbols above 3 GiB, so a passing run also
proves the mapping:

```
$ llvm-nm build/kernel-hh.elf | grep -E '(_start|kmain)$'
c0010000 T _start
c0010020 T kmain
```

`build/kernel.elf` is `ELF 32-bit LSB executable, Intel i386`, with
`.multiboot` at `0x100000`, so QEMU's loader finds it in the first 8 KiB and
jumps straight to `_start`.

The nix-wrapped clang prints two harmless warnings (`--target` not matching the
wrapper's native target, unused wrapper flags) on every compile. They are
noise; swap `clang` for `pkgs.llvmPackages.clang-unwrapped` in the flake if you
would rather not see them.

## Where to take it next

- **Interrupts**: load an IDT, remap the PIC (or use the APIC), and take a
  timer interrupt. The first rung where a bug hangs silently instead of
  triple-faulting, so add a serial line from the handler before anything else.
- **UEFI**: build a PE/COFF application, install `OVMF` from nixpkgs, and add
  `-drive if=pflash,format=raw,readonly=on,file=${OVMF.fd}`.
- **Rust or C++**: `--target=i386-none-elf` works the same; a `#![no_std]`
  binary with `_start` exported and the same linker script.
- **Assertions beyond a banner**: write structured lines to serial
  (`testname: ok`) and grep them; keep the exit code for the overall result.

## In a VM

The lab works unchanged inside a smolvm machine (`--nested` for KVM, or plain
TCG), a NixOS container image, or any Linux box. Inside a VM the toolchain and
QEMU are the same; the extra layer only changes the device model and the
speed, not the workflow. Keep the workspace unmounted if you want the lab's
writes bounded to the guest.
