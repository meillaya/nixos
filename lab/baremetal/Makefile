# Bare-metal lab. Everything is freestanding: no libc, no host kernel.
#
#   make            build/kernel.elf
#   make run        boot it with a serial console on your terminal
#   make test       boot it, assert the serial banner and the exit code
#   make test-fail  build a kernel that exits wrongly, prove the harness notices
#   make debug      wait for gdb on :1234 before executing the first instruction
#   make sector     build/boot.img, a 512-byte real-mode MBR
#   make test-sector  boot the MBR, same serial and exit-code checks
#   make pm         build/pm.img, MBR + flat kernel in protected mode
#   make test-pm    boot it, assert both banners and the exit code
#   make hh         build/hh.img, paging and a kernel above 3 GiB
#   make test-hh    boot it, assert both banners and the exit code

CC     := clang
LD     := ld.lld
NASM   := nasm
QEMU   ?= qemu-system-i386
BUILD  := build

TARGET_CFLAGS := --target=i386-none-elf -ffreestanding -fno-builtin \
                 -fno-stack-protector -fno-pic -fno-pie -O2 -Wall -Wextra \
                 -std=c11 -Isrc
LDFLAGS := -m elf_i386 -T linker.ld --no-undefined

KERNEL := $(BUILD)/kernel.elf
BOOTIMG := $(BUILD)/boot.img
BOOTPM  := $(BUILD)/boot-pm.bin
ENTRYPM := $(BUILD)/entry-pm.o
KERPM   := $(BUILD)/kernel-pm.o
KPMELF  := $(BUILD)/kernel-pm.elf
KPMBIN  := $(BUILD)/kernel-pm.bin
PMIMG   := $(BUILD)/pm.img
BOOTHH  := $(BUILD)/boot-hh.bin
STAGE2  := $(BUILD)/stage2-hh.bin
KHH     := $(BUILD)/kernel-hh.bin
HHIMG   := $(BUILD)/hh.img
KINT    := $(BUILD)/kernel-int.o
INTELF  := $(BUILD)/kernel-int.elf
INTBIN  := $(BUILD)/kernel-int.bin
INTIMG  := $(BUILD)/int.img

QEMU64    := qemu-system-x86_64
UEFI_OBJ  := $(BUILD)/uefi.obj
UEFI_EFI  := $(BUILD)/BOOTX64.EFI
UEFI_ESP  := $(BUILD)/esp
OVMF_CODE ?=
OVMF_VARS ?=

RUSTC    ?= rustc
RUST_EFI := $(BUILD)/BOOTX64-RUST.EFI
RUST_ESP := $(BUILD)/esp-rust

KHEAP    := $(BUILD)/kernel-heap.o
HEAPELF  := $(BUILD)/kernel-heap.elf
HEAPBIN  := $(BUILD)/kernel-heap.bin
HEAPIMG  := $(BUILD)/heap.img

STAGE2L  := $(BUILD)/stage2-long.bin
ENTRY64  := $(BUILD)/entry-long.o
K64      := $(BUILD)/kernel64.o
SER64    := $(BUILD)/serial64.o
L64ELF   := $(BUILD)/kernel-long.elf
L64BIN   := $(BUILD)/kernel-long.bin
LONGIMG  := $(BUILD)/long.img

KFAULT   := $(BUILD)/kernel-fault.o
FAULTELF := $(BUILD)/kernel-fault.elf
FAULTBIN := $(BUILD)/kernel-fault.bin
FAULTIMG := $(BUILD)/fault.img

UEFI_SVC_OBJ := $(BUILD)/uefi-svc.obj
UEFI_SVC_EFI := $(BUILD)/BOOTX64-SVC.EFI
UEFI_SVC_ESP := $(BUILD)/esp-svc

CFLAGS64 := --target=x86_64-none-elf -ffreestanding -fno-builtin \
            -fno-stack-protector -mno-red-zone -fno-pic -fno-pie -O2 \
            -Wall -Wextra -std=c11 -Isrc

# KVM when this user can open it, TCG otherwise. TCG is the path inside a
# nested guest without --nested, and on machines without virtualization.
QEMU_ACCEL := $(shell test -w /dev/kvm && echo "-accel kvm -cpu host")
QEMU_BASE  := $(QEMU_ACCEL) -machine pc -m 128M -display none -monitor none \
              -no-reboot -device isa-debug-exit,iobase=0x501,iosize=0x04

# The long-mode test needs a CPU that has long mode; qemu-system-i386's default
# qemu32 does not, qemu-system-x86_64's qemu64 does.
QEMU64_BASE := $(QEMU_ACCEL) -machine pc -m 128M -display none -monitor none \
               -no-reboot -device isa-debug-exit,iobase=0x501,iosize=0x04

all: $(KERNEL)

$(BUILD):
	mkdir -p $@

$(BUILD)/boot.o: src/boot.S | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -c $< -o $@

$(BUILD)/kernel.o: src/kernel.c src/io.h src/serial.h | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -c $< -o $@

$(BUILD)/serial.o: src/serial.c src/serial.h src/io.h | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -c $< -o $@

$(KERNEL): $(BUILD)/boot.o $(BUILD)/kernel.o $(BUILD)/serial.o linker.ld
	$(LD) $(LDFLAGS) -o $@ $(BUILD)/boot.o $(BUILD)/kernel.o $(BUILD)/serial.o

$(BOOTIMG): src/boot-sector.asm | $(BUILD)
	$(NASM) -f bin $< -o $@

# Two-stage path: MBR reads the flat kernel from the same disk, builds a GDT
# and enters 32-bit protected mode. Same serial and exit-code verification.
$(BOOTPM): src/boot-pm.asm | $(BUILD)
	$(NASM) -f bin $< -o $@

$(ENTRYPM): src/entry-pm.S | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -c $< -o $@

$(KERPM): src/kernel.c src/io.h src/serial.h | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -c $< -o $@

$(KPMELF): $(ENTRYPM) $(KERPM) $(BUILD)/serial.o linker-pm.ld
	$(LD) -m elf_i386 -T linker-pm.ld --no-undefined -o $@ $(ENTRYPM) $(KERPM) $(BUILD)/serial.o

$(KPMBIN): $(KPMELF)
	llvm-objcopy -O binary $< $@

$(PMIMG): $(BOOTPM) $(KPMBIN)
	@truncate -s 1M $@
	@dd if=$(BOOTPM) of=$@ conv=notrunc status=none
	@dd if=$(KPMBIN) of=$@ bs=512 seek=1 conv=notrunc status=none

pm: $(PMIMG)
	@file $(PMIMG)
	@ls -l $(PMIMG)

test-pm: $(PMIMG)
	@rm -f $(BUILD)/pm.log
	@set +e; \
	$(QEMU) $(QEMU_BASE) -serial file:$(BUILD)/pm.log \
	  -drive format=raw,file=$(PMIMG),if=ide,index=0; \
	code=$$?; set -e; \
	echo "qemu exit: $$code"; \
	grep -q "entering protected mode" $(BUILD)/pm.log \
	  || { echo "FAIL: MBR banner missing from $(BUILD)/pm.log"; exit 1; }; \
	grep -q "hello from bare metal" $(BUILD)/pm.log \
	  || { echo "FAIL: kernel banner missing from $(BUILD)/pm.log"; exit 1; }; \
	test "$$code" = "33" \
	  || { echo "FAIL: exit $$code, want 33"; exit 1; }; \
	echo "PASS"

# Higher half: stage2 writes a page directory, enables PSE and paging, then
# jumps to the kernel's link address at 0xC0010000 while the bytes stay loaded
# at physical 0x10000.
$(BOOTHH): src/boot-hh.asm | $(BUILD)
	$(NASM) -f bin $< -o $@

$(BUILD)/stage2-hh.o: src/stage2-hh.S | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -c $< -o $@

$(STAGE2): $(BUILD)/stage2-hh.o linker-stage2.ld
	$(LD) -m elf_i386 -T linker-stage2.ld --no-undefined \
	  -o $(BUILD)/stage2-hh.elf $(BUILD)/stage2-hh.o
	llvm-objcopy -O binary $(BUILD)/stage2-hh.elf $@

$(BUILD)/entry-hh.o: src/entry-hh.S | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -c $< -o $@

$(BUILD)/kernel-hh.o: src/kernel.c src/io.h src/serial.h | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -c $< -o $@

$(KHH): $(BUILD)/entry-hh.o $(BUILD)/kernel-hh.o $(BUILD)/serial.o linker-hh.ld
	$(LD) -m elf_i386 -T linker-hh.ld --no-undefined \
	  -o $(BUILD)/kernel-hh.elf $(BUILD)/entry-hh.o $(BUILD)/kernel-hh.o $(BUILD)/serial.o
	llvm-objcopy -O binary $(BUILD)/kernel-hh.elf $@

$(HHIMG): $(BOOTHH) $(STAGE2) $(KHH)
	@truncate -s 1M $@
	@dd if=$(BOOTHH) of=$@ conv=notrunc status=none
	@dd if=$(STAGE2) of=$@ bs=512 seek=1 conv=notrunc status=none
	@dd if=$(KHH) of=$@ bs=512 seek=9 conv=notrunc status=none

hh: $(HHIMG)
	@file $(HHIMG)

test-hh: $(HHIMG)
	@rm -f $(BUILD)/hh.log
	@set +e; \
	$(QEMU) $(QEMU_BASE) -serial file:$(BUILD)/hh.log \
	  -drive format=raw,file=$(HHIMG),if=ide,index=0; \
	code=$$?; set -e; \
	echo "qemu exit: $$code"; \
	grep -q "entering protected mode" $(BUILD)/hh.log \
	  || { echo "FAIL: MBR banner missing from $(BUILD)/hh.log"; exit 1; }; \
	grep -q "hello from bare metal" $(BUILD)/hh.log \
	  || { echo "FAIL: kernel banner missing from $(BUILD)/hh.log"; exit 1; }; \
	test "$$code" = "33" \
	  || { echo "FAIL: exit $$code, want 33"; exit 1; }; \
	echo "PASS"

sector: $(BOOTIMG)
	@file $(BOOTIMG)
	@od -A x -t x1 -j 510 -N 2 $(BOOTIMG)

run: $(KERNEL)
	$(QEMU) $(QEMU_BASE) -serial stdio -kernel $(KERNEL)

test: $(KERNEL)
	@rm -f $(BUILD)/serial.log
	@set +e; \
	$(QEMU) $(QEMU_BASE) -serial file:$(BUILD)/serial.log -kernel $(KERNEL); \
	code=$$?; set -e; \
	echo "qemu exit: $$code"; \
	grep -q "hello from bare metal" $(BUILD)/serial.log \
	  || { echo "FAIL: banner missing from $(BUILD)/serial.log"; exit 1; }; \
	test "$$code" = "33" \
	  || { echo "FAIL: exit $$code, want 33"; exit 1; }; \
	echo "PASS"

test-fail:
	@$(MAKE) --no-print-directory clean >/dev/null
	@$(MAKE) --no-print-directory \
	  TARGET_CFLAGS="$(TARGET_CFLAGS) -DEXIT_VALUE=32" $(KERNEL) >/dev/null
	@rm -f $(BUILD)/serial.log; \
	set +e; \
	$(QEMU) $(QEMU_BASE) -serial file:$(BUILD)/serial.log -kernel $(KERNEL); \
	code=$$?; set -e; \
	echo "qemu exit: $$code"; \
	test "$$code" = "33" \
	  && { echo "FAIL: harness did not notice a wrong exit code"; exit 1; }; \
	echo "PASS: harness noticed $$code instead of 33"

debug: $(KERNEL)
	@echo "in another shell: gdb $(KERNEL) -ex 'target remote :1234' -ex 'break _start'"
	$(QEMU) $(QEMU_BASE) -S -s -serial stdio -kernel $(KERNEL)

# The real-mode path: the BIOS loads the MBR at 0x7C00, exactly as it would
# from a USB stick. Same serial banner and same isa-debug-exit status.
test-sector: $(BOOTIMG)
	@rm -f $(BUILD)/sector.log
	@set +e; \
	$(QEMU) $(QEMU_BASE) -serial file:$(BUILD)/sector.log \
	  -drive format=raw,file=$(BOOTIMG),if=ide,index=0; \
	code=$$?; set -e; \
	echo "qemu exit: $$code"; \
	grep -q "hello from real mode" $(BUILD)/sector.log \
	  || { echo "FAIL: sector banner missing from $(BUILD)/sector.log"; exit 1; }; \
	test "$$code" = "33" \
	  || { echo "FAIL: exit $$code, want 33"; exit 1; }; \
	echo "PASS"

# Interrupts: IDT, remapped PIC, PIT at 100 Hz. The demo waits for three
# ticks and exits 33, so a missed interrupt hangs rather than passing.
$(KINT): src/kernel.c src/io.h src/serial.h src/interrupts.h | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -DWITH_INTERRUPTS -c $< -o $@

$(BUILD)/interrupts.o: src/interrupts.c src/interrupts.h src/io.h src/serial.h | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -c $< -o $@

$(BUILD)/isr.o: src/isr.S | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -c $< -o $@

$(INTELF): $(ENTRYPM) $(KINT) $(BUILD)/serial.o $(BUILD)/interrupts.o $(BUILD)/isr.o linker-pm.ld
	$(LD) -m elf_i386 -T linker-pm.ld --no-undefined -o $@ \
	  $(ENTRYPM) $(KINT) $(BUILD)/serial.o $(BUILD)/interrupts.o $(BUILD)/isr.o

$(INTBIN): $(INTELF)
	llvm-objcopy -O binary $< $@

$(INTIMG): $(BOOTPM) $(INTBIN)
	@truncate -s 1M $@
	@dd if=$(BOOTPM) of=$@ conv=notrunc status=none
	@dd if=$(INTBIN) of=$@ bs=512 seek=1 conv=notrunc status=none

int: $(INTIMG)
	@file $(INTIMG)

test-int: $(INTIMG)
	@rm -f $(BUILD)/int.log
	@set +e; \
	$(QEMU) $(QEMU_BASE) -serial file:$(BUILD)/int.log \
	  -drive format=raw,file=$(INTIMG),if=ide,index=0; \
	code=$$?; set -e; \
	echo "qemu exit: $$code"; \
	grep -q "timer tick 1" $(BUILD)/int.log \
	  || { echo "FAIL: no first tick in $(BUILD)/int.log"; exit 1; }; \
	grep -q "three ticks, exiting" $(BUILD)/int.log \
	  || { echo "FAIL: demo did not finish"; exit 1; }; \
	test "$$code" = "33" \
	  || { echo "FAIL: exit $$code, want 33"; exit 1; }; \
	echo "PASS"

# UEFI: a PE/COFF app on a FAT ESP, booted by OVMF instead of the BIOS. The
# firmware path is different, the verification is identical.
$(UEFI_OBJ): src/uefi.c | $(BUILD)
	$(CC) --target=x86_64-unknown-windows -ffreestanding -fno-stack-protector \
	  -mno-red-zone -O2 -Wall -Wextra -c $< -o $@

$(UEFI_EFI): $(UEFI_OBJ)
	lld-link /subsystem:efi_application /entry:efi_main /nodefaultlib /out:$@ $<

$(UEFI_ESP)/EFI/BOOT/BOOTX64.EFI: $(UEFI_EFI)
	@mkdir -p $(dir $@)
	@cp $< $@

uefi: $(UEFI_ESP)/EFI/BOOT/BOOTX64.EFI
	@file $(UEFI_EFI)
	@find $(UEFI_ESP) -type f

test-uefi: $(UEFI_ESP)/EFI/BOOT/BOOTX64.EFI
	@test -n "$(OVMF_CODE)" -a -f "$(OVMF_CODE)" \
	  || { echo "FAIL: OVMF_CODE is unset; run inside nix develop"; exit 1; }
	@rm -f $(BUILD)/OVMF_VARS.fd
	@cp $(OVMF_VARS) $(BUILD)/OVMF_VARS.fd
	@chmod u+w $(BUILD)/OVMF_VARS.fd
	@rm -f $(BUILD)/uefi.log
	@set +e; \
	$(QEMU64) $(QEMU_ACCEL) -machine q35 -m 256M -display none -monitor none \
	  -no-reboot -device isa-debug-exit,iobase=0x501,iosize=0x04 \
	  -drive if=pflash,format=raw,readonly=on,file=$(OVMF_CODE) \
	  -drive if=pflash,format=raw,file=$(BUILD)/OVMF_VARS.fd \
	  -drive file=fat:rw:$(UEFI_ESP),media=disk \
	  -serial file:$(BUILD)/uefi.log; \
	code=$$?; set -e; \
	echo "qemu exit: $$code"; \
	grep -q "hello from UEFI" $(BUILD)/uefi.log \
	  || { echo "FAIL: UEFI banner missing from $(BUILD)/uefi.log"; tail -20 $(BUILD)/uefi.log; exit 1; }; \
	test "$$code" = "33" \
	  || { echo "FAIL: exit $$code, want 33"; exit 1; }; \
	echo "PASS"

# The Rust port targets the same firmware interface: x86_64-unknown-uefi
# produces PE/COFF, and core comes from the rust-std component for the target.
$(RUST_EFI): src/uefi.rs | $(BUILD)
	$(RUSTC) --target x86_64-unknown-uefi -C panic=abort -C opt-level=2 \
	  --edition 2021 -o $@ $<

$(RUST_ESP)/EFI/BOOT/BOOTX64.EFI: $(RUST_EFI)
	@mkdir -p $(dir $@)
	@cp $< $@

rust: $(RUST_ESP)/EFI/BOOT/BOOTX64.EFI
	@file $(RUST_EFI)

test-rust: $(RUST_ESP)/EFI/BOOT/BOOTX64.EFI
	@test -n "$(OVMF_CODE)" -a -f "$(OVMF_CODE)" \
	  || { echo "FAIL: OVMF_CODE is unset; run inside nix develop"; exit 1; }
	@rm -f $(BUILD)/OVMF_VARS.fd
	@cp $(OVMF_VARS) $(BUILD)/OVMF_VARS.fd
	@chmod u+w $(BUILD)/OVMF_VARS.fd
	@rm -f $(BUILD)/rust.log
	@set +e; \
	$(QEMU64) $(QEMU_ACCEL) -machine q35 -m 256M -display none -monitor none \
	  -no-reboot -device isa-debug-exit,iobase=0x501,iosize=0x04 \
	  -drive if=pflash,format=raw,readonly=on,file=$(OVMF_CODE) \
	  -drive if=pflash,format=raw,file=$(BUILD)/OVMF_VARS.fd \
	  -drive file=fat:rw:$(RUST_ESP),media=disk \
	  -serial file:$(BUILD)/rust.log; \
	code=$$?; set -e; \
	echo "qemu exit: $$code"; \
	grep -q "hello from Rust under UEFI" $(BUILD)/rust.log \
	  || { echo "FAIL: Rust banner missing from $(BUILD)/rust.log"; tail -20 $(BUILD)/rust.log; exit 1; }; \
	test "$$code" = "33" \
	  || { echo "FAIL: exit $$code, want 33"; exit 1; }; \
	echo "PASS"

# Heap: a bump allocator over a static 1 MiB arena, three allocations, then
# the same exit status. The first rung with a real interface to get wrong.
$(KHEAP): src/kernel.c src/io.h src/serial.h src/heap.h | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -DWITH_HEAP -c $< -o $@

$(BUILD)/heap.o: src/heap.c src/heap.h | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -c $< -o $@

$(HEAPELF): $(ENTRYPM) $(KHEAP) $(BUILD)/serial.o $(BUILD)/heap.o linker-pm.ld
	$(LD) -m elf_i386 -T linker-pm.ld --no-undefined -o $@ \
	  $(ENTRYPM) $(KHEAP) $(BUILD)/serial.o $(BUILD)/heap.o

$(HEAPBIN): $(HEAPELF)
	llvm-objcopy -O binary $< $@

$(HEAPIMG): $(BOOTPM) $(HEAPBIN)
	@truncate -s 1M $@
	@dd if=$(BOOTPM) of=$@ conv=notrunc status=none
	@dd if=$(HEAPBIN) of=$@ bs=512 seek=1 conv=notrunc status=none

heap: $(HEAPIMG)
	@file $(HEAPIMG)

test-heap: $(HEAPIMG)
	@rm -f $(BUILD)/heap.log
	@set +e; \
	$(QEMU) $(QEMU_BASE) -serial file:$(BUILD)/heap.log \
	  -drive format=raw,file=$(HEAPIMG),if=ide,index=0; \
	code=$$?; set -e; \
	echo "qemu exit: $$code"; \
	grep -q "three allocations ok" $(BUILD)/heap.log \
	  || { echo "FAIL: heap demo missing from $(BUILD)/heap.log"; exit 1; }; \
	test "$$code" = "33" \
	  || { echo "FAIL: exit $$code, want 33"; exit 1; }; \
	echo "PASS"

# Long mode: stage2 builds PML4/PDPT/PD with 2 MiB pages, sets PAE, LME and
# paging, then far-jumps to 64-bit code and calls the kernel at 0x10000.
$(STAGE2L): src/stage2-long.asm | $(BUILD)
	$(NASM) -f bin $< -o $@

$(ENTRY64): src/entry-long.S | $(BUILD)
	$(CC) $(CFLAGS64) -c $< -o $@

$(K64): src/kernel64.c src/io.h src/serial.h | $(BUILD)
	$(CC) $(CFLAGS64) -c $< -o $@

$(SER64): src/serial.c src/serial.h src/io.h | $(BUILD)
	$(CC) $(CFLAGS64) -c $< -o $@

$(L64ELF): $(ENTRY64) $(K64) $(SER64) linker-long.ld
	$(LD) -m elf_x86_64 -T linker-long.ld --no-undefined -o $@ \
	  $(ENTRY64) $(K64) $(SER64)

$(L64BIN): $(L64ELF)
	llvm-objcopy -O binary $< $@

$(LONGIMG): $(BOOTHH) $(STAGE2L) $(L64BIN)
	@truncate -s 1M $@
	@dd if=$(BOOTHH) of=$@ conv=notrunc status=none
	@dd if=$(STAGE2L) of=$@ bs=512 seek=1 conv=notrunc status=none
	@dd if=$(L64BIN) of=$@ bs=512 seek=9 conv=notrunc status=none

long: $(LONGIMG)
	@file $(LONGIMG)

test-long: $(LONGIMG)
	@rm -f $(BUILD)/long.log
	@set +e; \
	$(QEMU64) $(QEMU64_BASE) -serial file:$(BUILD)/long.log \
	  -drive format=raw,file=$(LONGIMG),if=ide,index=0; \
	code=$$?; set -e; \
	echo "qemu exit: $$code"; \
	grep -q "hello from long mode" $(BUILD)/long.log \
	  || { echo "FAIL: long-mode banner missing from $(BUILD)/long.log"; exit 1; }; \
	test "$$code" = "33" \
	  || { echo "FAIL: exit $$code, want 33"; exit 1; }; \
	echo "PASS"

# Exceptions: a full 32-gate IDT and a page fault taken on purpose. The handler
# prints the vector, the error code and CR2, then exits 33.
$(KFAULT): src/kernel.c src/io.h src/serial.h src/faults.h | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -DWITH_FAULTS -c $< -o $@

$(BUILD)/faults.o: src/faults.c src/faults.h src/io.h src/serial.h | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -c $< -o $@

$(BUILD)/isr-faults.o: src/isr-faults.S | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -c $< -o $@

$(FAULTELF): $(BUILD)/entry-hh.o $(KFAULT) $(BUILD)/serial.o $(BUILD)/faults.o $(BUILD)/isr-faults.o linker-hh.ld
	$(LD) -m elf_i386 -T linker-hh.ld --no-undefined -o $@ \
	  $(BUILD)/entry-hh.o $(KFAULT) $(BUILD)/serial.o $(BUILD)/faults.o $(BUILD)/isr-faults.o

$(FAULTBIN): $(FAULTELF)
	llvm-objcopy -O binary $< $@

$(FAULTIMG): $(BOOTHH) $(STAGE2) $(FAULTBIN)
	@truncate -s 1M $@
	@dd if=$(BOOTHH) of=$@ conv=notrunc status=none
	@dd if=$(STAGE2) of=$@ bs=512 seek=1 conv=notrunc status=none
	@dd if=$(FAULTBIN) of=$@ bs=512 seek=9 conv=notrunc status=none

fault: $(FAULTIMG)
	@file $(FAULTIMG)

test-fault: $(FAULTIMG)
	@rm -f $(BUILD)/fault.log
	@set +e; \
	$(QEMU) $(QEMU_BASE) -serial file:$(BUILD)/fault.log \
	  -drive format=raw,file=$(FAULTIMG),if=ide,index=0; \
	code=$$?; set -e; \
	echo "qemu exit: $$code"; \
	grep -q "page fault at 0xE0000000" $(BUILD)/fault.log \
	  || { echo "FAIL: page fault not reported from $(BUILD)/fault.log"; exit 1; }; \
	test "$$code" = "33" \
	  || { echo "FAIL: exit $$code, want 33"; exit 1; }; \
	echo "PASS"

# UEFI boot services: the app takes the system table and prints through
# ConOut->OutputString instead of raw port I/O.
$(UEFI_SVC_OBJ): src/uefi-svc.c | $(BUILD)
	$(CC) --target=x86_64-unknown-windows -ffreestanding -fno-stack-protector \
	  -mno-red-zone -fshort-wchar -O2 -Wall -Wextra -c $< -o $@

$(UEFI_SVC_EFI): $(UEFI_SVC_OBJ)
	lld-link /subsystem:efi_application /entry:efi_main /nodefaultlib /out:$@ $<

$(UEFI_SVC_ESP)/EFI/BOOT/BOOTX64.EFI: $(UEFI_SVC_EFI)
	@mkdir -p $(dir $@)
	@cp $< $@

uefi-svc: $(UEFI_SVC_ESP)/EFI/BOOT/BOOTX64.EFI
	@file $(UEFI_SVC_EFI)
	@find $(UEFI_SVC_ESP) -type f

test-uefi-svc: $(UEFI_SVC_ESP)/EFI/BOOT/BOOTX64.EFI
	@test -n "$(OVMF_CODE)" -a -f "$(OVMF_CODE)" \
	  || { echo "FAIL: OVMF_CODE is unset; run inside nix develop"; exit 1; }
	@rm -f $(BUILD)/OVMF_VARS.fd
	@cp $(OVMF_VARS) $(BUILD)/OVMF_VARS.fd
	@chmod u+w $(BUILD)/OVMF_VARS.fd
	@rm -f $(BUILD)/uefi-svc.log
	@set +e; \
	$(QEMU64) $(QEMU_ACCEL) -machine q35 -m 256M -display none -monitor none \
	  -no-reboot -device isa-debug-exit,iobase=0x501,iosize=0x04 \
	  -drive if=pflash,format=raw,readonly=on,file=$(OVMF_CODE) \
	  -drive if=pflash,format=raw,file=$(BUILD)/OVMF_VARS.fd \
	  -drive file=fat:rw:$(UEFI_SVC_ESP),media=disk \
	  -serial file:$(BUILD)/uefi-svc.log; \
	code=$$?; set -e; \
	echo "qemu exit: $$code"; \
	grep -q "ConOut through boot services" $(BUILD)/uefi-svc.log \
	  || { echo "FAIL: ConOut output missing from $(BUILD)/uefi-svc.log"; tail -20 $(BUILD)/uefi-svc.log; exit 1; }; \
	test "$$code" = "33" \
	  || { echo "FAIL: exit $$code, want 33"; exit 1; }; \
	echo "PASS"

disasm: $(KERNEL)
	llvm-objdump -d $(KERNEL)

clean:
	rm -rf $(BUILD)

.PHONY: all run test test-fail debug disasm sector test-sector pm test-pm hh test-hh int test-int uefi test-uefi rust test-rust heap test-heap long test-long fault test-fault uefi-svc test-uefi-svc clean
