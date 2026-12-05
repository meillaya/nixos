/* A UEFI application. OVMF loads it as PE/COFF from the ESP, it talks to COM1
   directly and exits through isa-debug-exit, so the harness is the same one the
   BIOS paths use.

   The app does not call any boot service: serial and the debug port are enough
   to prove the firmware loaded it and ran it. Building for
   x86_64-unknown-windows gives the PE/COFF the firmware expects. */

#include <stdint.h>

#define COM1 0x3F8
#define DEBUG_EXIT_PORT 0x501
#define EXIT_VALUE 16u

static inline void outb(uint16_t port, uint8_t value)
{
    __asm__ volatile("outb %0, %1" : : "a"(value), "Nd"(port));
}

static inline void outl(uint16_t port, uint32_t value)
{
    __asm__ volatile("outl %0, %1" : : "a"(value), "Nd"(port));
}

static inline uint8_t inb(uint16_t port)
{
    uint8_t value;
    __asm__ volatile("inb %1, %0" : "=a"(value) : "Nd"(port));
    return value;
}

static void serial_init(void)
{
    outb(COM1 + 1, 0x00);
    outb(COM1 + 3, 0x80);
    outb(COM1 + 0, 0x03);
    outb(COM1 + 1, 0x00);
    outb(COM1 + 3, 0x03);
    outb(COM1 + 2, 0xC7);
    outb(COM1 + 4, 0x0B);
}

static void serial_puts(const char *s)
{
    while (*s != '\0') {
        if (*s == '\n') {
            outb(COM1, '\r');
        }
        while ((inb(COM1 + 5) & 0x20) == 0) {
        }
        outb(COM1, (uint8_t)*s++);
    }
}

void efi_main(void *image_handle, void *system_table)
{
    (void)image_handle;
    (void)system_table;

    serial_init();
    serial_puts("bmlab-uefi: firmware loaded the PE/COFF app\n");
    serial_puts("bmlab-uefi: hello from UEFI\n");
    outl(DEBUG_EXIT_PORT, EXIT_VALUE);

    for (;;) {
        __asm__ volatile("hlt");
    }
}
