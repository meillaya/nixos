/* Exception rung: a full IDT for the 32 processor exceptions, then a store to
   an unmapped address to prove the page-fault path reports CR2 and exits
   cleanly instead of triple-faulting. */

#include <stddef.h>
#include <stdint.h>

#include "faults.h"
#include "io.h"
#include "serial.h"

#define DEBUG_EXIT_PORT 0x501
#define EXIT_VALUE 16u
#define FAULT_TARGET 0xE0000000u /* not mapped by the higher-half stage2 */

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

struct exception_frame {
    uint32_t edi, esi, ebp, esp, ebx, edx, ecx, eax; /* pusha order */
    uint32_t vector;
    uint32_t error;
};

static struct idt_entry idt[32];
static struct idt_pointer idtr;

extern void isr0(void);
extern void isr1(void);
extern void isr2(void);
extern void isr3(void);
extern void isr4(void);
extern void isr5(void);
extern void isr6(void);
extern void isr7(void);
extern void isr8(void);
extern void isr9(void);
extern void isr10(void);
extern void isr11(void);
extern void isr12(void);
extern void isr13(void);
extern void isr14(void);
extern void isr15(void);
extern void isr16(void);
extern void isr17(void);
extern void isr18(void);
extern void isr19(void);
extern void isr20(void);
extern void isr21(void);
extern void isr22(void);
extern void isr23(void);
extern void isr24(void);
extern void isr25(void);
extern void isr26(void);
extern void isr27(void);
extern void isr28(void);
extern void isr29(void);
extern void isr30(void);
extern void isr31(void);

static void serial_hex(uint32_t value)
{
    static const char digits[] = "0123456789ABCDEF";
    int shift;

    serial_puts("0x");
    for (shift = 28; shift >= 0; shift -= 4) {
        serial_putc(digits[(value >> shift) & 0xFu]);
    }
}

static void idt_set(int vector, uint32_t handler)
{
    idt[vector].offset_low = (uint16_t)(handler & 0xFFFF);
    idt[vector].selector = 0x08;
    idt[vector].zero = 0;
    idt[vector].type = 0x8E;
    idt[vector].offset_high = (uint16_t)(handler >> 16);
}

static void idt_install(void)
{
    static void (*const handlers[32])(void) = {
        isr0,  isr1,  isr2,  isr3,  isr4,  isr5,  isr6,  isr7,
        isr8,  isr9,  isr10, isr11, isr12, isr13, isr14, isr15,
        isr16, isr17, isr18, isr19, isr20, isr21, isr22, isr23,
        isr24, isr25, isr26, isr27, isr28, isr29, isr30, isr31,
    };
    int vector;

    for (vector = 0; vector < 32; vector++) {
        idt_set(vector, (uint32_t)handlers[vector]);
    }
    idtr.limit = (uint16_t)(sizeof(idt) - 1);
    idtr.base = (uint32_t)&idt;
    __asm__ volatile("lidt %0" : : "m"(idtr));
}

void exception_handler(struct exception_frame *frame)
{
    uint32_t cr2 = 0;

    serial_puts("bmlab-fault: exception vector ");
    serial_hex(frame->vector);
    serial_puts(", error ");
    serial_hex(frame->error);
    serial_puts("\n");

    if (frame->vector == 14) {
        __asm__ volatile("mov %%cr2, %0" : "=r"(cr2));
        serial_puts("bmlab-fault: page fault at ");
        serial_hex(cr2);
        serial_puts("\n");
    }

    outl(DEBUG_EXIT_PORT, EXIT_VALUE);
    for (;;) {
        __asm__ volatile("cli; hlt");
    }
}

void faults_demo(void)
{
    serial_puts("bmlab-fault: installing 32 exception gates\n");
    idt_install();

    serial_puts("bmlab-fault: writing to unmapped memory\n");
    *(volatile uint32_t *)FAULT_TARGET = 0xDEADBEEFu;

    serial_puts("bmlab-fault: unreachable\n");
    outl(DEBUG_EXIT_PORT, 32);
    for (;;) {
        __asm__ volatile("cli; hlt");
    }
}
