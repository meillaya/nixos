/* i386 multiboot kernel at 1 MiB. The multiboot header goes first, and inside
   the first 8 KiB of the file, because QEMU's multiboot loader searches only
   that window. */
ENTRY(_start)

SECTIONS
{
    . = 1M;

    .multiboot : {
        KEEP(*(.multiboot))
    }

    .text : {
        *(.text*)
    }

    .rodata : {
        *(.rodata*)
    }

    .data : {
        *(.data*)
    }

    .bss : {
        *(COMMON)
        *(.bss*)
    }
}
