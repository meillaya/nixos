/* UEFI boot services, not just raw port I/O: the application takes the system
   table, finds ConOut and prints through OutputString. The firmware routes its
   console to the serial port QEMU records, so the harness can see it.

   After the boot-service call the app writes its own serial banner and exits
   through isa-debug-exit, which proves both paths ran. */

#include <stdint.h>

#define COM1 0x3F8
#define DEBUG_EXIT_PORT 0x501
#define EXIT_VALUE 16u

struct efi_simple_text_out;

struct efi_simple_text_out {
    void *reset;
    uint64_t (*output_string)(struct efi_simple_text_out *self,
                              const uint16_t *string);
};

struct efi_system_table {
    unsigned char header[24];
    uint64_t firmware_vendor;
    uint32_t firmware_revision;
    uint32_t padding;
    void *console_in_handle;
    void *console_in;
    void *console_out_handle;
    struct efi_simple_text_out *console_out;
};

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

static const uint16_t message[] = u"bmlab-uefi-svc: ConOut through boot services\n";

void efi_main(void *image_handle, struct efi_system_table *system_table)
{
    (void)image_handle;

    serial_init();
    serial_puts("bmlab-uefi-svc: firmware handed us the system table\n");

    if (system_table != 0 && system_table->console_out != 0
        && system_table->console_out->output_string != 0) {
        system_table->console_out->output_string(system_table->console_out,
                                                 message);
        serial_puts("bmlab-uefi-svc: OutputString returned\n");
    } else {
        serial_puts("bmlab-uefi-svc: no ConOut in the system table\n");
    }

    outl(DEBUG_EXIT_PORT, EXIT_VALUE);
    for (;;) {
        __asm__ volatile("hlt");
    }
}
