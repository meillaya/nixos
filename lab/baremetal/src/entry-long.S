/* 64-bit entry for the long-mode path. The stage2 identity map covers the
   first 1 GiB, so this binary is reachable at the physical address it was
   loaded at. */

.code64
.section .text
.global _start
.type _start, @function
_start:
    lea stack_top(%rip), %rsp
    xor %rbp, %rbp
    call kmain64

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
