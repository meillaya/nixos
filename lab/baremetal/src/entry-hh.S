/* Higher-half entry: stage2 has already built the page tables and jumped to
   0xC0010000, which is the first byte of this flat binary. Everything from
   here runs above 3 GiB. */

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
