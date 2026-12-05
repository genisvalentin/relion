// H7-S8 lockstep particle groups (testbed). See h8_lockstep.h and h8_group.h.
#include "src/acc/cuda/h8_group.h"
#include "src/acc/cuda/custom_allocator.cuh"
#include <sys/mman.h>
#include <unistd.h>
#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <chrono>
#include <map>
#include <mutex>
#include <thread>
#include <cuda.h>
#include <csignal>
#include <execinfo.h>
#include <pthread.h>

#define H8_CK(x) do { cudaError_t h8_e_ = (x); if (h8_e_ != cudaSuccess) { \
	std::fprintf(stderr, "H8 CUDA error %s at %s:%d\n", cudaGetErrorString(h8_e_), __FILE__, __LINE__); std::abort(); } } while (0)

namespace h8 {

int groupSize()
{
	static const int b = [] {
		const char *e = std::getenv("RELION_H7_LOCKSTEP");
		const int v = (e != nullptr && *e) ? std::atoi(e) : 0;
		return v < 2 ? 0 : std::min(v, 64);
	}();
	return b;
}

int collectivesOn()
{
	static const int c = [] {
		const char *e = std::getenv("RELION_H7_COLLECTIVE");
		return (e != nullptr && *e) ? std::atoi(e) : 1;
	}();
	return c;
}

// ---- gate: cuStreamWaitValue32 through the runtime's driver entry point (no link dependency on libcuda) ----
typedef CUresult (*WaitValue32Fn)(CUstream, CUdeviceptr, cuuint32_t, unsigned int);
static WaitValue32Fn waitValue32()
{
	static WaitValue32Fn fn = [] {
		void *p = nullptr;
		cudaDriverEntryPointQueryResult q;
		if (cudaGetDriverEntryPoint("cuStreamWaitValue32", &p, cudaEnableDefault, &q) != cudaSuccess ||
				q != cudaDriverEntryPointSuccess)
		{
			cudaGetLastError();
			return (WaitValue32Fn) nullptr;
		}
		return (WaitValue32Fn) p;
	}();
	return fn;
}

static int gateMode()
{
	static const int g = [] {
		const char *e = std::getenv("RELION_H7_GATE");
		return (e != nullptr && *e) ? std::atoi(e) : 0;
	}();
	return g;
}

static long long nowNs()
{
	return std::chrono::duration_cast<std::chrono::nanoseconds>(std::chrono::steady_clock::now().time_since_epoch()).count();
}

// Watchdog: a gate armed for longer than RELION_H7_GATE_MS (default 50 ms) is released and counted. A round takes
// about a millisecond, so this only fires when a fiber blocks inside a round on a call that is not a park point
// (it would otherwise wait for the gated stream forever); the run stays correct and the count names the problem.
namespace {
std::mutex g_gm;
std::vector<Group::Gate *> g_gates;
// RELION_H7_GATE_TRAP=1: the watchdog signals the stuck worker, which prints its stack (diagnostic).
void trapHandler(int)
{
	void *bt[64];
	const int n = backtrace(bt, 64);
	static const char hdr[] = "H8 GATE TRAP: stack of the blocked worker\n";
	ssize_t w = write(2, hdr, sizeof(hdr) - 1);
	(void) w;
	backtrace_symbols_fd(bt, n, 2);
}
bool trapOn()
{
	static const bool on = [] {
		const char *e = std::getenv("RELION_H7_GATE_TRAP");
		if (e == nullptr || std::atoi(e) == 0)
			return false;
		struct sigaction sa;
		std::memset(&sa, 0, sizeof(sa));
		sa.sa_handler = trapHandler;
		sa.sa_flags = SA_RESTART;
		sigaction(SIGUSR2, &sa, nullptr);
		return true;
	}();
	return on;
}
void watchdogMain()
{
	trapOn();
	const char *e = std::getenv("RELION_H7_GATE_MS");
	const long long lim = (long long) ((e != nullptr && *e) ? std::atof(e) : 50.0) * 1000000LL;
	for (;;)
	{
		std::this_thread::sleep_for(std::chrono::milliseconds(5));
		std::lock_guard<std::mutex> l(g_gm);
		const long long t = nowNs();
		for (Group::Gate *g : g_gates)
			if (g->armed.load() && t - g->armedAt.load() > lim)
			{
				if (trapOn())
				{
					pthread_kill(g->owner, SIGUSR2);
					std::this_thread::sleep_for(std::chrono::milliseconds(20));   // let it print before release
				}
				*g->h = g->target;
				__sync_synchronize();
				g->armed = false;
				stats().gateRescues++;
				std::fprintf(stderr, "H8 GATE WATCHDOG: released a gate armed for %.1f ms (blocking call inside a round)\n",
						(t - g->armedAt.load()) / 1e6);
			}
	}
}
void registerGate(Group::Gate *g)
{
	static std::once_flag once;
	std::call_once(once, [] { std::thread(watchdogMain).detach(); });
	std::lock_guard<std::mutex> l(g_gm);
	g_gates.push_back(g);
}
void unregisterGate(Group::Gate *g)
{
	std::lock_guard<std::mutex> l(g_gm);
	g_gates.erase(std::remove(g_gates.begin(), g_gates.end(), g), g_gates.end());
}
}

// Release every armed gate of the process: called before calls that may wait for the device (plan creation, the
// allocator's out-of-memory recovery), whose waits may depend on any thread's gated stream.
void ungateAll()
{
	std::lock_guard<std::mutex> l(g_gm);
	for (Group::Gate *g : g_gates)
		if (g->armed.load())
		{
			*g->h = g->target;
			__sync_synchronize();
			g->armed = false;
			stats().gateUngates++;
		}
}

// ---- process-wide pools: pinned host buffers and fiber stacks outlive groups (one group per worker per iteration)
// ---- so that cudaHostAlloc/cudaFreeHost (which synchronises the device) and mmap/munmap run once per run.
namespace {
std::mutex g_pool_m;
std::multimap<size_t, void *> g_pinned;   // capacity -> buffer (cudaHostAllocPortable)
std::multimap<size_t, void *> g_mapped;   // capacity -> buffer (cudaHostAllocMapped | Portable)
std::vector<std::pair<void *, size_t> > g_stacks;
}

static void *pinnedGet(size_t &cap, bool mapped)
{
	{
		std::lock_guard<std::mutex> l(g_pool_m);
		std::multimap<size_t, void *> &m = mapped ? g_mapped : g_pinned;
		auto it = m.lower_bound(cap);
		if (it != m.end())
		{
			cap = it->first;
			void *p = it->second;
			m.erase(it);
			return p;
		}
	}
	void *p = nullptr;
	if (cudaHostAlloc(&p, cap, mapped ? (cudaHostAllocMapped | cudaHostAllocPortable) : cudaHostAllocPortable) != cudaSuccess)
	{
		cudaGetLastError();
		return nullptr;
	}
	return p;
}

static void pinnedPut(void *p, size_t cap, bool mapped)
{
	if (p == nullptr)
		return;
	std::lock_guard<std::mutex> l(g_pool_m);
	(mapped ? g_mapped : g_pinned).emplace(cap, p);
}

void Group::arm()
{
	if (!gateOn || gate.armed.load())
		return;
	gate.target++;
	gate.owner = pthread_self();
	gate.armedAt = nowNs();
	gate.armed = true;
	CUresult r = waitValue32()((CUstream) cudaStreamPerThread, (CUdeviceptr) gate.d, gate.target, CU_STREAM_WAIT_VALUE_GEQ);
	if (r != CUDA_SUCCESS)
	{
		std::fprintf(stderr, "H8: cuStreamWaitValue32 failed (%d); gating off\n", (int) r);
		gate.armed = false;
		gateOn = false;
		return;
	}
	stats().gates++;
}

void Group::release()
{
	if (!gate.armed.load())
		return;
	{
		std::lock_guard<std::mutex> l(g_gm);   // no race with the watchdog
		*gate.h = gate.target;
		__sync_synchronize();
		gate.armed = false;
	}
}

static size_t stackBytes()
{
	static const size_t s = [] {
		const char *e = std::getenv("RELION_H7_LOCKSTEP_STACK_MB");
		const long v = (e != nullptr && *e) ? std::atol(e) : 8;
		return (size_t) std::max(1L, v) << 20;
	}();
	return s;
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
		const double p = std::max(1.0, (double) g_stats.particles);
		std::fprintf(stderr, "H8_STATS B=%d groups=%llu jobs=%llu waves=%llu particles=%llu rounds=%llu (%.2f/particle) "
				"parks=%llu (%.2f/particle) d2h=%llu syncs=%llu (%.2f/particle) resumes=%llu collectives=%llu "
				"(%.2f members each, %.2f/particle) h2d_staged=%llu (%.1f MB/particle) gates=%llu rescues=%llu ungates=%llu alloc_waits=%llu\n",
				groupSize(), (unsigned long long) g_stats.groups, (unsigned long long) g_stats.jobs,
				(unsigned long long) g_stats.waves, (unsigned long long) g_stats.particles,
				(unsigned long long) g_stats.rounds, g_stats.rounds / p, (unsigned long long) g_stats.parks,
				g_stats.parks / p, (unsigned long long) g_stats.d2h, (unsigned long long) g_stats.syncs,
				g_stats.syncs / p, (unsigned long long) g_stats.resumes, (unsigned long long) g_stats.collectives,
				(double) g_stats.collMembers / std::max(1.0, (double) g_stats.collectives), g_stats.collectives / p,
				(unsigned long long) g_stats.h2dStaged, g_stats.h2dBytes / p / 1e6, (unsigned long long) g_stats.gates,
				(unsigned long long) g_stats.gateRescues, (unsigned long long) g_stats.gateUngates,
				(unsigned long long) allocWaits().load());
	}
};
static StatsPrinter g_printer;   // defined after g_stats in this file: destroyed before it
}

void parkSlow(Fiber *f, cudaStream_t s)
{
	f->group->park(f, s);
}

cudaError_t d2hDeferred(Fiber *f, void *h, const void *d, size_t n, cudaStream_t s)
{
	if (n == 0)
		return cudaSuccess;
	if (n > f->slotCap)
	{
		pinnedPut(f->slot, f->slotCap, false);   // idle: its last copy completed in an earlier round
		size_t c = 4096;
		while (c < n)
			c <<= 1;
		f->slot = pinnedGet(c, false);
		if (f->slot == nullptr)
		{
			f->slotCap = 0;
			// no pinned slot: plain copy (blocks this thread until the stream drains; same result)
			return cudaMemcpyAsync(h, d, n, cudaMemcpyDeviceToHost, s);
		}
		f->slotCap = c;
	}
	cudaError_t e = cudaMemcpyAsync(f->slot, d, n, cudaMemcpyDeviceToHost, s);
	if (e != cudaSuccess)
		return e;
	stats().d2h++;
	f->group->park(f, s);
	std::memcpy(h, f->slot, n);
	return cudaSuccess;
}

void *h2dStage(Fiber *f, size_t n)
{
	const size_t a = (n + 255) & ~(size_t) 255;
	while (f->h2dChunk < f->h2d.size() && f->h2dOff + a > f->h2d[f->h2dChunk].cap)
	{
		f->h2dChunk++;
		f->h2dOff = 0;
	}
	if (f->h2dChunk == f->h2d.size())
	{
		Fiber::Chunk c;
		c.cap = std::max(a, (size_t) 4 << 20);
		c.p = (char *) pinnedGet(c.cap, false);
		if (c.p == nullptr)
			return nullptr;   // caller falls back to the pageable copy
		f->h2d.push_back(c);
		f->h2dOff = 0;
	}
	void *p = f->h2d[f->h2dChunk].p + f->h2dOff;
	f->h2dOff += a;
	stats().h2dStaged++;
	stats().h2dBytes += n;
	return p;
}

bool collectiveSlow(Fiber *f, const Site *site, const void *args)
{
	if (collectivesOn() == 0)
		return false;
	f->group->collective(f, site, args);
	return true;
}

void *flsSlow(Fiber *f, const void *key, void *(*make)(), void (*del)(void *))
{
	for (Fiber::Fls &e : f->fls)
		if (e.key == key)
			return e.p;
	void *p = make();
	f->fls.push_back(Fiber::Fls{key, p, del});
	return p;
}

void Group::entry(unsigned lo, unsigned hi)
{
	Fiber *x = (Fiber *) (((uintptr_t) hi << 32) | (uintptr_t) lo);
	Group *g = x->group;
	for (;;)
	{
		try
		{
			g->body(g->bodyCtx, x->userState, x->id, x->task);
		}
		catch (...)
		{
			x->exc = std::current_exception();
		}
		x->state = Fiber::DONE;
		swapcontext(&x->ctx, &g->sched);   // resumed with the next task of a later wave
	}
}

Group::Group(const std::vector<void *> &states, FreeState fs) :
	n((int) states.size()), f(new Fiber[states.size()]), freeState(fs)
{
	stats().groups++;
	if (gateMode() > 0 && waitValue32() != nullptr)
	{
		size_t cap = 64;
		unsigned *h = (unsigned *) pinnedGet(cap, true);
		if (h != nullptr && cudaHostGetDevicePointer(&gate.d, h, 0) == cudaSuccess)
		{
			*h = 0;
			gate.h = h;
			gateOn = true;
			registerGate(&gate);
		}
		else
			cudaGetLastError();
	}
	const size_t page = (size_t) sysconf(_SC_PAGESIZE);
	for (int i = 0; i < n; i++)
	{
		Fiber &x = f[i];
		x.group = this;
		x.id = i;
		x.userState = states[i];
		x.stackBytes = stackBytes();
		x.stack = nullptr;
		{
			std::lock_guard<std::mutex> l(g_pool_m);
			for (size_t k = 0; k < g_stacks.size(); k++)
				if (g_stacks[k].second == x.stackBytes)
				{
					x.stack = g_stacks[k].first;
					g_stacks.erase(g_stacks.begin() + k);
					break;
				}
		}
		if (x.stack == nullptr)
		{
			x.stack = mmap(nullptr, x.stackBytes, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE | MAP_STACK, -1, 0);
			if (x.stack == MAP_FAILED)
			{
				std::perror("H8 fiber stack mmap");
				std::abort();
			}
			mprotect(x.stack, page, PROT_NONE);   // guard page at the low end
		}
		if (getcontext(&x.ctx) != 0)
		{
			std::perror("H8 getcontext");
			std::abort();
		}
		x.ctx.uc_stack.ss_sp = (char *) x.stack;
		x.ctx.uc_stack.ss_size = x.stackBytes;
		x.ctx.uc_link = nullptr;   // entry never returns
		const uintptr_t p = (uintptr_t) &x;
		makecontext(&x.ctx, (void (*)()) &Group::entry, 2, (unsigned) (p & 0xffffffffu), (unsigned) (p >> 32));
	}
}

Group::~Group()
{
	release();
	if (gate.h != nullptr)
	{
		unregisterGate(&gate);
		pinnedPut((void *) gate.h, 64, true);
	}
	// Every fiber is suspended at the end of its entry loop (DONE): no live objects on its stack.
	for (int i = 0; i < n; i++)
	{
		Fiber &x = f[i];
		for (Fiber::Fls &e : x.fls)
			e.del(e.p);
		x.fls.clear();
		// run() ends with every queued copy completed: the buffers are idle
		pinnedPut(x.slot, x.slotCap, false);
		x.slot = nullptr;
		for (Fiber::Chunk &c : x.h2d)
			pinnedPut(c.p, c.cap, false);
		x.h2d.clear();
		if (x.stack != nullptr)
		{
			std::lock_guard<std::mutex> l(g_pool_m);
			g_stacks.emplace_back(x.stack, x.stackBytes);
		}
		if (i > 0 && freeState != nullptr && x.userState != nullptr)
			freeState(x.userState);
	}
}

void Group::park(Fiber *x, cudaStream_t s)
{
	x->state = Fiber::PARKED;
	x->parkStream = s;
	stats().parks++;
	swapcontext(&x->ctx, &sched);
	// resumed after the group synchronisation
}

void Group::collective(Fiber *x, const Site *site, const void *args)
{
	Pending *p = nullptr;
	for (Pending &q : pending)
		if (q.site == site)
			p = &q;
	if (p == nullptr)
	{
		pending.push_back(Pending{site, {}, {}});
		p = &pending.back();
	}
	const char *a = (const char *) args;
	p->args.insert(p->args.end(), a, a + site->argBytes);
	p->fibers.push_back(x->id);
	x->state = Fiber::COLLECTIVE;
	swapcontext(&x->ctx, &sched);
	// resumed after the collective launch was enqueued
}

int Group::flushCollectives()
{
	int released = 0;
	for (Pending &p : pending)
	{
		const int m = (int) p.fibers.size();
		if (m == 0)
			continue;
		p.site->launch(p.args.data(), m, cudaStreamPerThread);
		stats().collectives++;
		stats().collMembers += m;
		for (int id : p.fibers)
		{
			f[id].state = Fiber::READY;
			released++;
		}
		p.args.clear();
		p.fibers.clear();
	}
	return released;
}

// One synchronisation for the whole group: every stream a fiber parked on (and the per-thread stream, where all
// fibers submit), each once.
void Group::syncRound()
{
	release();
	roundStreams.clear();
	roundStreams.push_back(cudaStreamPerThread);
	for (int i = 0; i < n; i++)
	{
		const Fiber &x = f[i];
		if (x.state != Fiber::PARKED)
			continue;
		cudaStream_t s = (x.parkStream == 0) ? cudaStreamPerThread : x.parkStream;
		if (std::find(roundStreams.begin(), roundStreams.end(), s) == roundStreams.end())
			roundStreams.push_back(s);
	}
	for (cudaStream_t s : roundStreams)
	{
		H8_CK(cudaStreamSynchronize(s));
		stats().syncs++;
	}
	// every copy queued on the per-thread stream so far has completed: the staging arenas can be reused
	for (int i = 0; i < n; i++)
	{
		f[i].h2dChunk = 0;
		f[i].h2dOff = 0;
	}
}

void Group::run(Next next, Body b, void *ctx)
{
	body = b;
	bodyCtx = ctx;
	stats().jobs++;
	std::exception_ptr first;
	bool more = true;
	// a fiber that finishes a particle starts the next one at once (no wave barrier)
	auto refill = [&](Fiber &x) -> bool {
		long t = -1;
		if (!more || !next(ctx, &t))
		{
			more = false;
			return false;
		}
		x.task = t;
		x.state = Fiber::READY;
		stats().particles++;
		return true;
	};
	int active = 0;
	for (int i = 0; i < n; i++)
		active += refill(f[i]) ? 1 : 0;
	if (active > 0)
		stats().waves++;
	while (active > 0)
	{
		arm();   // gate the round (no-op if armed or off)
		for (int i = 0; i < n; i++)
		{
			Fiber &x = f[i];
			while (x.state == Fiber::READY)
			{
				tl_fiber = &x;
				stats().resumes++;
				swapcontext(&sched, &x.ctx);
				tl_fiber = nullptr;
				if (x.state == Fiber::DONE)
				{
					if (x.exc && !first)
						first = x.exc;
					x.exc = nullptr;
					x.state = Fiber::IDLE;
					if (!refill(x))
						active--;
				}
			}
		}
		// Collectives first (no synchronisation needed): the released fibers run on in the next pass. Parked
		// fibers wait until no fiber can continue, so one synchronisation serves them all.
		if (flushCollectives() > 0)
			continue;
		int parked = 0;
		for (int i = 0; i < n; i++)
			parked += (f[i].state == Fiber::PARKED);
		if (parked > 0)
		{
			syncRound();
			stats().rounds++;
			for (int i = 0; i < n; i++)
				if (f[i].state == Fiber::PARKED)
					f[i].state = Fiber::READY;
		}
	}
	release();   // nothing may stay gated outside a job
	// Staged host-to-device copies may still be queued: complete them, so that the staging buffers are idle when the
	// group returns them to the pool (the destructor may run on another thread).
	bool staged = false;
	for (int i = 0; i < n; i++)
		staged = staged || f[i].h2dChunk > 0 || f[i].h2dOff > 0;
	if (staged)
	{
		H8_CK(cudaStreamSynchronize(cudaStreamPerThread));
		for (int i = 0; i < n; i++)
		{
			f[i].h2dChunk = 0;
			f[i].h2dOff = 0;
		}
	}
	for (int i = 0; i < n; i++)
		f[i].state = Fiber::IDLE;
	if (first)
		std::rethrow_exception(first);
}

} // namespace h8
