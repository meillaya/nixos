/* First C code on the metal.
 *
 * It proves three things a test harness can observe from outside:
 *   1. the multiboot loader reached our entry point,
 *   2. the framebuffer-free console works: COM1 serial output,
 *   3. the kernel can hand QEMU an exit status.
 *
 * The exit uses the isa-debug-exit device, which maps an I/O write to the
 * QEMU process exit code: code = (value << 1) | 1. Writing 16 gives 33, the
 * harness's "pass". EXIT_VALUE can be overridden on the command line, which is
 * how `make test-fail` proves the harness notices a kernel that misbehaves.
 */

#include "io.h"

#ifndef EXIT_VALUE
#define EXIT_VALUE 16u
#endif

#define COM1 0x3F8
#define DEBUG_EXIT_PORT 0x501

static void serial_init(void)
{
    outb(COM1 + 1, 0x00); /* no interrupts */
    outb(COM1 + 3, 0x80); /* enable DLAB */
    outb(COM1 + 0, 0x03); /* divisor 3 = 38400 baud */
    outb(COM1 + 1, 0x00);
    outb(COM1 + 3, 0x03); /* 8 bits, no parity, one stop bit */
    outb(COM1 + 2, 0xC7); /* FIFO on, cleared, 14-byte threshold */
    outb(COM1 + 4, 0x0B); /* DTR, RTS, OUT2 */
}

static void serial_putc(char c)
{
    while ((inb(COM1 + 5) & 0x20) == 0) {
        /* wait for the transmit buffer to empty */
    }
    outb(COM1, (uint8_t)c);
}

static void serial_puts(const char *s)
{
    while (*s != '\0') {
        if (*s == '\n') {
            serial_putc('\r');
        }
        serial_putc(*s++);
    }
}

void kmain(void)
{
    serial_init();
    serial_puts("bmlab: entered C from multiboot\n");
    serial_puts("bmlab: hello from bare metal\n");
    serial_puts("bmlab: exiting through isa-debug-exit\n");

    outl(DEBUG_EXIT_PORT, EXIT_VALUE);

    for (;;) {
        __asm__ volatile("cli; hlt");
    }
}
