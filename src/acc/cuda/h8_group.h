#ifndef H8_GROUP_H_
#define H8_GROUP_H_
// H7-S8 lockstep particle groups: scheduler (see h8_lockstep.h). Included by cuda_ml_optimiser.cu and h8_lockstep.cu.
#include "src/acc/cuda/h8_lockstep.h"
#include <ucontext.h>
#include <atomic>
#include <pthread.h>
#include <exception>
#include <memory>
#include <vector>

namespace h8 {

struct Fiber
{
	ucontext_t ctx;
	void *stack = nullptr;      // mmap'd, lowest page is a guard page
	size_t stackBytes = 0;
	class Group *group = nullptr;
	int id = 0;
	enum State { IDLE, READY, PARKED, COLLECTIVE, DONE } state = IDLE;
	void *userState = nullptr;  // MlOptimiserCuda instance owned by this fiber (fiber 0: the worker's instance)
	long task = -1;             // job-relative particle index of the current wave
	cudaStream_t parkStream = 0;
	void *slot = nullptr;       // pinned slot for the deferred device-to-host copy
	size_t slotCap = 0;
	struct Chunk { char *p; size_t cap; };
	std::vector<Chunk> h2d;    // pinned host-to-device staging arena, reset at every group synchronisation
	size_t h2dChunk = 0, h2dOff = 0;
	struct Fls { const void *key; void *p; void (*del)(void *); };
	std::vector<Fls> fls;
	std::exception_ptr exc;
};

struct Stats
{
	std::atomic<unsigned long long> groups{0}, jobs{0}, waves{0}, particles{0}, rounds{0}, parks{0}, d2h{0},
		syncs{0}, resumes{0}, collectives{0}, collMembers{0}, h2dStaged{0}, h2dBytes{0}, gates{0}, gateRescues{0}, gateUngates{0};
};
Stats &stats();

class Group
{
public:
	typedef void (*Body)(void *ctx, void *state, int fid, long task);
	typedef bool (*Next)(void *ctx, long *task);
	typedef void (*FreeState)(void *state);

	// states[i] is fiber i's user state. At destruction freeState(states[i]) is called for i >= 1 (fiber 0 runs on the
	// worker's own instance).
	Group(const std::vector<void *> &states, FreeState freeState);
	~Group();
	int size() const { return n; }

	// Pulls tasks with next(ctx, &task) and runs body(ctx, state, fid, task) for each, in waves of up to size()
	// fibers on the calling thread. Returns when no task is left. Rethrows the first exception a body threw (after
	// its wave has finished).
	void run(Next next, Body body, void *ctx);

	void park(Fiber *x, cudaStream_t s);
	void collective(Fiber *x, const Site *site, const void *args);

	// fiber entry (internal)
	static void entry(unsigned lo, unsigned hi);

	// H7-S8 gate (RELION_H7_GATE=1): the worker's stream waits on a host-written flag while the fibers of a round
	// queue their work, so the GPU receives each round as one burst instead of a trickle of small submissions.
	struct Gate
	{
		volatile unsigned *h = nullptr;   // mapped pinned flag
		void *d = nullptr;                // its device address
		unsigned target = 0;              // value the armed wait needs
		std::atomic<bool> armed{false};
		std::atomic<long long> armedAt{0};  // steady-clock ns
		pthread_t owner{};                  // worker thread that armed it (watchdog trap, RELION_H7_GATE_TRAP=1)
	};

private:
	void syncRound();
	void arm();
	void release();
	Gate gate;
	bool gateOn = false;
	int flushCollectives();   // launches every pending collective; returns the number of fibers released

	struct Pending { const Site *site; std::vector<char> args; std::vector<int> fibers; };
	std::vector<Pending> pending;

	ucontext_t sched;
	int n = 0;
	std::unique_ptr<Fiber[]> f;   // never moved: a ucontext_t points into itself (fpregs) once captured
	FreeState freeState;
	Body body = nullptr;
	void *bodyCtx = nullptr;
	std::vector<cudaStream_t> roundStreams;
};

} // namespace h8
#endif
