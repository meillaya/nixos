/* Flat 32-bit entry for the protected-mode path. The MBR loads this kernel as
   a raw binary at 0x10000 and jumps here, so the first byte of the image is
   _start. No ELF headers, no multiboot. */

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

.section .bss
.align 16
stack_bottom:
    .skip 16384
stack_top:
