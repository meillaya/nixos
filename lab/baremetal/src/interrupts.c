/* The first rung with asynchronous code: remap the 8259 PIC, program the PIT
   for 100 Hz, load an IDT with one gate and let the timer interrupt prove the
   whole path. A bug here hangs instead of triple-faulting, so every step
   prints before it is taken. */

#include <stddef.h>

#include "interrupts.h"
#include "io.h"
#include "serial.h"

#define DEBUG_EXIT_PORT 0x501
#define EXIT_VALUE 16u

#define PIC1_CMD 0x20
#define PIC1_DATA 0x21
#define PIC2_CMD 0xA0
#define PIC2_DATA 0xA1
#define PIT_CHANNEL0 0x40
#define PIT_COMMAND 0x43

struct idt_entry {
    uint16_t offset_low;
    uint16_t selector;
    uint8_t zero;
    uint8_t type;
    uint16_t offset_high;
} __attribute__((packed));

struct idt_pointer {
    uint16_t limit;
    uint32_t base;
} __attribute__((packed));

static struct idt_entry idt[256];
static struct idt_pointer idtr;
static volatile unsigned ticks;

extern void isr_timer(void);

static void idt_set(int vector, uint32_t handler)
{
    idt[vector].offset_low = (uint16_t)(handler & 0xFFFF);
    idt[vector].selector = 0x08; /* the flat code segment from the MBR */
    idt[vector].zero = 0;
    idt[vector].type = 0x8E;     /* present, ring 0, 32-bit interrupt gate */
    idt[vector].offset_high = (uint16_t)(handler >> 16);
}

static void idt_install(void)
{
    idtr.limit = (uint16_t)(sizeof(idt) - 1);
    idtr.base = (uint32_t)&idt;
    __asm__ volatile("lidt %0" : : "m"(idtr));
}

static void pic_remap(void)
{
    /* ICW1: init, ICW4 follows. */
    outb(PIC1_CMD, 0x11);
    outb(PIC2_CMD, 0x11);
    /* ICW2: master vectors at 0x20, slave at 0x28. */
    outb(PIC1_DATA, 0x20);
    outb(PIC2_DATA, 0x28);
    /* ICW3: slave on master IRQ2. */
    outb(PIC1_DATA, 0x04);
    outb(PIC2_DATA, 0x02);
    /* ICW4: 8086 mode. */
    outb(PIC1_DATA, 0x01);
    outb(PIC2_DATA, 0x01);
    /* Only IRQ0 (the PIT) is unmasked. */
    outb(PIC1_DATA, 0xFE);
    outb(PIC2_DATA, 0xFF);
}

static void pit_init(void)
{
    unsigned divisor = 1193182 / 100; /* 100 Hz */

    outb(PIT_COMMAND, 0x36); /* channel 0, lo/hi, mode 3, binary */
    outb(PIT_CHANNEL0, (uint8_t)(divisor & 0xFF));
    outb(PIT_CHANNEL0, (uint8_t)((divisor >> 8) & 0xFF));
}

void timer_handler(void)
{
    outb(PIC1_CMD, 0x20); /* EOI before doing anything else */

    ticks++;
    if (ticks == 1) {
        serial_puts("bmlab-int: timer tick 1\n");
    }
    if (ticks == 2) {
        serial_puts("bmlab-int: timer tick 2\n");
    }
    if (ticks >= 3) {
        serial_puts("bmlab-int: three ticks, exiting\n");
        outl(DEBUG_EXIT_PORT, EXIT_VALUE);
    }
}

void interrupts_demo(void)
{
    size_t i;

    for (i = 0; i < sizeof(idt) / sizeof(idt[0]); i++) {
        idt[i].zero = 0;
    }

    idt_set(0x20, (uint32_t)&isr_timer); /* IRQ0 after the remap */
    idt_install();
    serial_puts("bmlab-int: IDT loaded\n");

    pic_remap();
    serial_puts("bmlab-int: PIC remapped, IRQ0 unmasked\n");

    pit_init();
    serial_puts("bmlab-int: PIT at 100 Hz\n");

    __asm__ volatile("sti");
    serial_puts("bmlab-int: interrupts on, waiting for the PIT\n");

    for (;;) {
        __asm__ volatile("hlt");
    }
}
