#ifndef H7_FIBER_H_
#define H7_FIBER_H_
// H7-S6 cooperative fiber groups (testbed). Design: vault Issues/H7.md, section "H7-S6".
//
// Each E-step worker thread leads a group of B fibers. A fiber is a pooled OS thread with its own MlOptimiserCuda
// instance that runs the unchanged per-particle code. Only the holder of the group's baton runs host code, so a
// follower keeps --j active threads. Every blocking point of the per-particle path calls h7::park(stream) first:
// park records an event on that stream and, while the event is pending, hands the baton to another fiber. The parked
// fiber resumes once its event has completed, so the blocking call that follows returns at once.
//
// RELION_H7_FIBERS=B (B >= 2) enables the groups in local-search iterations; 0, 1 or unset = off.
#include <cuda_runtime.h>
#include <atomic>
#include <condition_variable>
#include <functional>
#include <memory>
#include <mutex>
#include <thread>
#include <vector>

namespace h7 {

class Group;

struct FiberCtx
{
	Group *group = nullptr;
	int id = 0;
	cudaEvent_t ev = nullptr;
};

// Non-null only while the calling thread runs a fiber body.
inline thread_local FiberCtx *tl_fiber = nullptr;

// Fibers per worker from RELION_H7_FIBERS (0 = off).
int fibersPerWorker();

void parkSlow(FiberCtx *f, cudaStream_t s);

// Call before every blocking point (D2H copy into pageable memory, stream/event synchronisation) of the
// per-particle path. Outside a fiber body this is a single thread-local load.
inline void park(cudaStream_t s)
{
	FiberCtx *f = tl_fiber;
	if (f != nullptr)
		parkSlow(f, s);
}

struct Stats
{
	std::atomic<unsigned long long> groups{0}, jobs{0}, particles{0}, parks{0}, fast{0}, handoffs{0}, gpuwaits{0};
};
Stats &stats();

class Group
{
public:
	typedef std::function<void *(int fid)> MakeState;    // runs on the fiber's own thread before its first job
	typedef std::function<void(void *state)> FreeState;  // runs on the fiber's own thread at group destruction
	typedef std::function<void(void *state, int fid)> Body;

	// nfibers includes the leader (fiber 0, the thread that calls runJob).
	Group(int nfibers, int device, MakeState make, FreeState release);
	~Group();
	int size() const { return n; }

	// Every fiber runs body(state, fid) once (fid 0 on the calling thread with leaderState); returns when all
	// fibers have returned. The body must not throw.
	void runJob(void *leaderState, const Body &body);

	void park(FiberCtx *f, cudaStream_t s);

private:
	enum State { IDLE, READY, RUN, PARKED, DONE };
	int pickNext(std::unique_lock<std::mutex> &lk, int self);
	void handoff(int next);
	void finish(int fid);
	void poolMain(int fid);

	const int n, device;
	MakeState make;
	FreeState release;
	std::mutex m;
	std::unique_ptr<std::condition_variable[]> cv;  // per fiber: baton (and job start for pool fibers)
	std::condition_variable cvDone, cvStarted;
	std::vector<State> state;
	std::vector<unsigned long long> parkSeq;
	std::vector<FiberCtx> ctx;
	std::vector<std::thread> threads;
	const Body *body = nullptr;
	unsigned long long jobGen = 0, seq = 0;
	int owner = -1, ndone = 0, started = 0;
	bool exiting = false;
};

} // namespace h7
#endif
