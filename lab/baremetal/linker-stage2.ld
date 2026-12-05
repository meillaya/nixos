/* Stage2 runs at its physical address, before paging exists. */
ENTRY(_start)

SECTIONS
{
    . = 0x8000;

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
