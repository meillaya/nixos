/* Flat binary for the protected-mode path: the MBR jumps to 0x10000, so the
   code has to start there and there are no headers to parse. */
ENTRY(_start)

SECTIONS
{
    . = 0x10000;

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
