/* COM1 at 38400 8N1, polled. Shared by every boot path and the interrupt
   demo, so a kernel never carries its own copy. */

#include "io.h"
#include "serial.h"

#define COM1 0x3F8

void serial_init(void)
{
    outb(COM1 + 1, 0x00); /* no interrupts */
    outb(COM1 + 3, 0x80); /* enable DLAB */
    outb(COM1 + 0, 0x03); /* divisor 3 = 38400 baud */
    outb(COM1 + 1, 0x00);
    outb(COM1 + 3, 0x03); /* 8 bits, no parity, one stop bit */
    outb(COM1 + 2, 0xC7); /* FIFO on, cleared, 14-byte threshold */
    outb(COM1 + 4, 0x0B); /* DTR, RTS, OUT2 */
}

void serial_putc(char c)
{
    while ((inb(COM1 + 5) & 0x20) == 0) {
        /* wait for the transmit buffer to empty */
    }
    outb(COM1, (uint8_t)c);
}

void serial_puts(const char *s)
{
    while (*s != '\0') {
        if (*s == '\n') {
            serial_putc('\r');
        }
        serial_putc(*s++);
    }
}
