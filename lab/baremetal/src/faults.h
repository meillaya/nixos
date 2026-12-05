#ifndef BMLAB_FAULTS_H
#define BMLAB_FAULTS_H

/* Installs an IDT with the 32 processor exceptions, then faults on purpose.
   Never returns. */
void faults_demo(void);

/* C side of the common stub. */
struct exception_frame;
void exception_handler(struct exception_frame *frame);

#endif
