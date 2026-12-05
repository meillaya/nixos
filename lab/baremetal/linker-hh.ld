/* Higher half: the kernel runs at 0xC0010000. The flat binary is still loaded
   at physical 0x10000; the stage2 page directory maps 0xC0000000 to physical 0,
   so the link address and the load address agree through the mapping. */
ENTRY(_start)

SECTIONS
{
    . = 0xC0010000;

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
