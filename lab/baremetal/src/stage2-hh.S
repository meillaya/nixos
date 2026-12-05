/* Stage2 for the higher-half path: build a page directory with two 4 MiB
   pages, enable paging and jump above 3 GiB.

   The kernel is linked at 0xC0010000 but loaded at physical 0x10000, so the
   high mapping at 0xC0000000 has to cover the same first 4 MiB as the identity
   map. Four-megabyte pages keep this to two page-directory entries and no page
   tables at all. */

.section .text
.global _start
.type _start, @function
_start:
    cld

    /* Page directory at 0x2000, 4 KiB, zeroed. */
    mov $0x2000, %edi
    xor %eax, %eax
    mov $1024, %ecx
    rep stosl

    /* Entry 0: 0..4 MiB identity, 4 MiB page, present, writable. */
    movl $0x00000083, 0x2000

    /* Entry 768 (0xC0000000 >> 22): the same 4 MiB, mapped high. */
    movl $0x00000083, 0x2000 + 768 * 4

    /* PSE for 4 MiB pages, then the directory and paging itself. */
    mov %cr4, %eax
    or $0x00000010, %eax
    mov %eax, %cr4

    mov $0x2000, %eax
    mov %eax, %cr3

    mov %cr0, %eax
    or $0x80000001, %eax
    mov %eax, %cr0

    /* Paging is on. This instruction still runs at the identity address,
       which entry 0 covers, and the target is the high mapping of the
       kernel's first byte. */
    mov $0xC0010000, %eax
    jmp *%eax
.size _start, . - _start
