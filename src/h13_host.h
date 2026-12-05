#ifndef H13_HOST_H_
#define H13_HOST_H_
#include <cstddef>
// H13-S2: thread count for element-wise host loops of the serial phases (M-step, E-step set-up/teardown), set from
// --j at start-up. RELION_H13_HOSTPAR=0 keeps every such loop serial. Every use is element-wise (each output element
// is written by exactly one thread with the same expression as the serial loop, no reductions), so results are
// bitwise identical for any thread count.
int h13HostThreads();
void h13SetHostThreads(int n);
// memset(p, 0, bytes) split over h13HostThreads() threads
void h13ParallelZero(void *p, size_t bytes);
#endif
