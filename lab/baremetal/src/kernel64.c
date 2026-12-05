/* First C code in 64-bit mode. Same console and same harness, now with the
   registers and calling convention the rest of the kernel would use. */

#include "io.h"
#include "serial.h"

#define DEBUG_EXIT_PORT 0x501
#define EXIT_VALUE 16u

void kmain64(void)
{
    serial_init();
    serial_puts("bmlab-long: paging on, 64-bit code running\n");
    serial_puts("bmlab-long: hello from long mode\n");
    outl(DEBUG_EXIT_PORT, EXIT_VALUE);

    for (;;) {
        __asm__ volatile("cli; hlt");
    }
}
