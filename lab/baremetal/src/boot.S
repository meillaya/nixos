/* Multiboot entry. QEMU's built-in loader finds the header, puts the CPU in
   32-bit protected mode and jumps to _start with EAX = 0x2BADB002 and EBX
   pointing at the multiboot info. We only need the stack. */

.set MB_MAGIC,    0x1BADB002
.set MB_FLAGS,    0x00000003          /* page-align modules, memory info */
.set MB_CHECKSUM, -(MB_MAGIC + MB_FLAGS)

.section .multiboot, "a"
.align 4
.long MB_MAGIC
.long MB_FLAGS
.long MB_CHECKSUM

.section .bss
.align 16
stack_bottom:
    .skip 16384
stack_top:

.section .text
.global _start
.type _start, @function
_start:
    mov $stack_top, %esp
    mov $0, %ebp
    call kmain

1:
    cli
    hlt
    jmp 1b
.size _start, . - _start
