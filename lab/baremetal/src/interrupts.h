#ifndef BMLAB_INTERRUPTS_H
#define BMLAB_INTERRUPTS_H

/* Enables interrupts, waits for three PIT ticks and exits 33. Never returns. */
void interrupts_demo(void);

/* Called from the assembly stub with interrupts already disabled. */
void timer_handler(void);

#endif
