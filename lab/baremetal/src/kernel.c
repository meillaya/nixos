/* First C code on the metal.
 *
 * It proves three things a test harness can observe from outside:
 *   1. the boot path reached our entry point,
 *   2. the framebuffer-free console works: COM1 serial output,
 *   3. the kernel can hand QEMU an exit status.
 *
 * The exit uses the isa-debug-exit device, which maps an I/O write to the
 * QEMU process exit code: code = (value << 1) | 1. Writing 16 gives 33, the
 * harness's "pass". EXIT_VALUE can be overridden on the command line, which is
 * how `make test-fail` proves the harness notices a kernel that misbehaves.
 *
 * Built with -DWITH_INTERRUPTS, it hands off to the timer demo instead of
 * exiting immediately.
 */

#include "io.h"
#include "serial.h"

#ifdef WITH_INTERRUPTS
#include "interrupts.h"
#endif

#ifndef EXIT_VALUE
#define EXIT_VALUE 16u
#endif

#define DEBUG_EXIT_PORT 0x501

void kmain(void)
{
    serial_init();
    serial_puts("bmlab: entered C\n");
    serial_puts("bmlab: hello from bare metal\n");

#ifdef WITH_INTERRUPTS
    interrupts_demo();
#else
    serial_puts("bmlab: exiting through isa-debug-exit\n");
    outl(DEBUG_EXIT_PORT, EXIT_VALUE);
#endif

    for (;;) {
        __asm__ volatile("cli; hlt");
    }
}
