// H7-S6 cooperative fiber groups (testbed). See h7_fiber.h.
#include "src/acc/cuda/h7_fiber.h"
#include <algorithm>
#include <cstdio>
#include <cstdlib>

#define H7_CK(x) do { cudaError_t h7_e_ = (x); if (h7_e_ != cudaSuccess) { \
	std::fprintf(stderr, "H7 CUDA error %s at %s:%d\n", cudaGetErrorString(h7_e_), __FILE__, __LINE__); std::abort(); } } while (0)

namespace h7 {

int fibersPerWorker()
{
	static const int b = [] {
		const char *e = std::getenv("RELION_H7_FIBERS");
		const int v = (e != nullptr && *e) ? std::atoi(e) : 0;
		return v < 2 ? 0 : std::min(v, 64);
	}();
	return b;
}

static Stats g_stats;
Stats &stats() { return g_stats; }

namespace {
struct StatsPrinter
{
	~StatsPrinter()
	{
		if (g_stats.groups == 0)
			return;
		std::fprintf(stderr, "H7_STATS fibers=%d groups=%llu jobs=%llu particles=%llu parks=%llu fast=%llu handoffs=%llu gpuwaits=%llu\n",
				fibersPerWorker(), (unsigned long long)g_stats.groups, (unsigned long long)g_stats.jobs,
				(unsigned long long)g_stats.particles, (unsigned long long)g_stats.parks, (unsigned long long)g_stats.fast,
				(unsigned long long)g_stats.handoffs, (unsigned long long)g_stats.gpuwaits);
	}
};
static StatsPrinter g_printer;   // defined after g_stats in this file: destroyed before it
}

void parkSlow(FiberCtx *f, cudaStream_t s)
{
	f->group->park(f, s);
}

Group::Group(int nfibers, int dev, MakeState mk, FreeState rel) :
	n(nfibers), device(dev), make(mk), release(rel), cv(new std::condition_variable[nfibers]),
	state(nfibers, IDLE), parkSeq(nfibers, 0), ctx(nfibers)
{
	stats().groups++;
	for (int i = 0; i < n; i++)
	{
		ctx[i].group = this;
		ctx[i].id = i;
		H7_CK(cudaEventCreateWithFlags(&ctx[i].ev, cudaEventDisableTiming));
	}
	for (int i = 1; i < n; i++)
		threads.emplace_back(&Group::poolMain, this, i);
	// Every pool fiber builds its state before the first job, so no job races with instance creation.
	std::unique_lock<std::mutex> lk(m);
	cvStarted.wait(lk, [&] { return started == n - 1; });
}

Group::~Group()
{
	{
		std::lock_guard<std::mutex> g(m);
		exiting = true;
	}
	for (int i = 1; i < n; i++)
		cv[i].notify_all();
	for (std::thread &t : threads)
		t.join();
	for (int i = 0; i < n; i++)
		cudaEventDestroy(ctx[i].ev);
}

void Group::poolMain(int fid)
{
	H7_CK(cudaSetDevice(device));
	void *st = make(fid);
	unsigned long long seen = 0;
	std::unique_lock<std::mutex> lk(m);
	started++;
	cvStarted.notify_all();
	while (true)
	{
		cv[fid].wait(lk, [&] { return exiting || (jobGen != seen && owner == fid); });
		if (exiting)
			break;
		seen = jobGen;
		const Body *b = body;
		lk.unlock();
		tl_fiber = &ctx[fid];
		(*b)(st, fid);
		tl_fiber = nullptr;
		finish(fid);
		lk.lock();
	}
	lk.unlock();
	H7_CK(cudaStreamSynchronize(cudaStreamPerThread));
	release(st);
}

void Group::runJob(void *leaderState, const Body &b)
{
	{
		std::lock_guard<std::mutex> g(m);
		body = &b;
		jobGen++;
		ndone = 0;
		for (int i = 0; i < n; i++)
			state[i] = READY;
		state[0] = RUN;
		owner = 0;
	}
	stats().jobs++;
	tl_fiber = &ctx[0];
	b(leaderState, 0);
	tl_fiber = nullptr;
	finish(0);
	std::unique_lock<std::mutex> lk(m);
	cvDone.wait(lk, [&] { return ndone == n; });
	body = nullptr;
}

// Lock held. Returns the next fiber to run (possibly self), or -1 if none is READY or PARKED.
int Group::pickNext(std::unique_lock<std::mutex> &lk, int self)
{
	// 1. fibers that have not started their share of the job: new GPU submissions first
	for (int k = 1; k <= n; k++)
	{
		const int j = (self + k) % n;
		if (state[j] == READY)
			return j;
	}
	// 2. parked fibers whose GPU work has completed, oldest park first
	int order[64];
	int np = 0;
	for (int j = 0; j < n; j++)
		if (state[j] == PARKED)
			order[np++] = j;
	if (np == 0)
		return -1;
	std::sort(order, order + np, [&](int a, int c) { return parkSeq[a] < parkSeq[c]; });
	for (int i = 0; i < np; i++)
	{
		const cudaError_t e = cudaEventQuery(ctx[order[i]].ev);
		if (e == cudaSuccess)
			return order[i];
		if (e != cudaErrorNotReady)
			H7_CK(e);
	}
	// 3. nothing runnable: wait for the oldest parked fiber's work. Nobody else changes the group state meanwhile:
	// every other fiber waits for the baton or has finished the job.
	stats().gpuwaits++;
	const int j = order[0];
	const cudaEvent_t ev = ctx[j].ev;
	lk.unlock();
	H7_CK(cudaEventSynchronize(ev));
	lk.lock();
	return j;
}

// Lock held.
void Group::handoff(int next)
{
	owner = next;
	state[next] = RUN;
	stats().handoffs++;
	cv[next].notify_one();
}

void Group::finish(int fid)
{
	std::unique_lock<std::mutex> lk(m);
	state[fid] = DONE;
	if (++ndone == n)
	{
		owner = -1;
		cvDone.notify_all();
		return;
	}
	const int next = pickNext(lk, fid);
	if (next >= 0)
		handoff(next);
	else
		owner = -1;
}

void Group::park(FiberCtx *f, cudaStream_t s)
{
	stats().parks++;
	H7_CK(cudaEventRecord(f->ev, s));
	const cudaError_t e = cudaEventQuery(f->ev);
	if (e == cudaSuccess)
	{
		stats().fast++;
		return;
	}
	if (e != cudaErrorNotReady)
		H7_CK(e);
	const int me = f->id;
	std::unique_lock<std::mutex> lk(m);
	state[me] = PARKED;
	parkSeq[me] = ++seq;
	const int next = pickNext(lk, me);
	if (next == me)
	{
		state[me] = RUN;
		owner = me;
		return;
	}
	handoff(next);
	cv[me].wait(lk, [&] { return owner == me; });
}

} // namespace h7
