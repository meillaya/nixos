/* One interrupt stub. It preserves the interrupted state, calls the C
   handler, and returns with iretd. The handler sends the EOI itself, so the
   stub stays five instructions. */

.section .text
.global isr_timer
.type isr_timer, @function
isr_timer:
    pusha
    cld
    call timer_handler
    popa
    iret
.size isr_timer, . - isr_timer
