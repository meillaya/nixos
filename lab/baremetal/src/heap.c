/* A bump allocator over a static 1 MiB arena. The point of the rung is the
   allocator interface and alignment, not free(): there is none, and a test
   that allocated and freed would hide that. */

#include <stddef.h>

#include "heap.h"

#define HEAP_SIZE (1u << 20)
#define HEAP_ALIGN 16u

static unsigned char arena[HEAP_SIZE] __attribute__((aligned(4096)));
static size_t used;

void *heap_alloc(unsigned size)
{
    size_t rounded;

    if (size == 0) {
        return NULL;
    }
    rounded = (size + (HEAP_ALIGN - 1u)) & ~(size_t)(HEAP_ALIGN - 1u);
    if (used + rounded > HEAP_SIZE) {
        return NULL;
    }

    void *result = &arena[used];
    used += rounded;
    return result;
}
