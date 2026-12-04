# Bare-metal lab. Everything is freestanding: no libc, no host kernel.
#
#   make            build/kernel.elf
#   make run        boot it with a serial console on your terminal
#   make test       boot it, assert the serial banner and the exit code
#   make test-fail  build a kernel that exits wrongly, prove the harness notices
#   make debug      wait for gdb on :1234 before executing the first instruction
#   make sector     build/boot.img, a 512-byte real-mode MBR
#   make test-sector  boot the MBR, same serial and exit-code checks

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

# KVM when this user can open it, TCG otherwise. TCG is the path inside a
# nested guest without --nested, and on machines without virtualization.
QEMU_ACCEL := $(shell test -w /dev/kvm && echo "-accel kvm -cpu host")
QEMU_BASE  := $(QEMU_ACCEL) -machine pc -m 128M -display none -monitor none \
              -no-reboot -device isa-debug-exit,iobase=0x501,iosize=0x04

all: $(KERNEL)

$(BUILD):
	mkdir -p $@

$(BUILD)/boot.o: src/boot.S | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -c $< -o $@

$(BUILD)/kernel.o: src/kernel.c src/io.h | $(BUILD)
	$(CC) $(TARGET_CFLAGS) -c $< -o $@

$(KERNEL): $(BUILD)/boot.o $(BUILD)/kernel.o linker.ld
	$(LD) $(LDFLAGS) -o $@ $(BUILD)/boot.o $(BUILD)/kernel.o

$(BOOTIMG): src/boot-sector.asm | $(BUILD)
	$(NASM) -f bin $< -o $@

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

disasm: $(KERNEL)
	llvm-objdump -d $(KERNEL)

clean:
	rm -rf $(BUILD)

.PHONY: all run test test-fail debug disasm sector test-sector clean
