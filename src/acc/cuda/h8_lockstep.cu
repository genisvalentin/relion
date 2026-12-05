// H7-S8 lockstep particle groups (testbed). See h8_lockstep.h and h8_group.h.
#include "src/acc/cuda/h8_group.h"
#include <sys/mman.h>
#include <unistd.h>
#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>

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
				"(%.2f members each, %.2f/particle)\n",
				groupSize(), (unsigned long long) g_stats.groups, (unsigned long long) g_stats.jobs,
				(unsigned long long) g_stats.waves, (unsigned long long) g_stats.particles,
				(unsigned long long) g_stats.rounds, g_stats.rounds / p, (unsigned long long) g_stats.parks,
				g_stats.parks / p, (unsigned long long) g_stats.d2h, (unsigned long long) g_stats.syncs,
				g_stats.syncs / p, (unsigned long long) g_stats.resumes, (unsigned long long) g_stats.collectives,
				(double) g_stats.collMembers / std::max(1.0, (double) g_stats.collectives), g_stats.collectives / p);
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
		if (f->slot != nullptr)
			H8_CK(cudaFreeHost(f->slot));
		size_t c = 4096;
		while (c < n)
			c <<= 1;
		if (cudaHostAlloc(&f->slot, c, cudaHostAllocPortable) != cudaSuccess)
		{
			cudaGetLastError();
			f->slot = nullptr;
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
	const size_t page = (size_t) sysconf(_SC_PAGESIZE);
	for (int i = 0; i < n; i++)
	{
		Fiber &x = f[i];
		x.group = this;
		x.id = i;
		x.userState = states[i];
		x.stackBytes = stackBytes();
		x.stack = mmap(nullptr, x.stackBytes, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE | MAP_STACK, -1, 0);
		if (x.stack == MAP_FAILED)
		{
			std::perror("H8 fiber stack mmap");
			std::abort();
		}
		mprotect(x.stack, page, PROT_NONE);   // guard page at the low end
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
	// Every fiber is suspended at the end of its entry loop (DONE): no live objects on its stack.
	for (int i = 0; i < n; i++)
	{
		Fiber &x = f[i];
		for (Fiber::Fls &e : x.fls)
			e.del(e.p);
		x.fls.clear();
		if (x.slot != nullptr)
			cudaFreeHost(x.slot);
		if (x.stack != nullptr)
			munmap(x.stack, x.stackBytes);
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
}

void Group::run(Next next, Body b, void *ctx)
{
	body = b;
	bodyCtx = ctx;
	stats().jobs++;
	std::exception_ptr first;
	for (;;)
	{
		int active = 0;
		for (int i = 0; i < n; i++)
		{
			long t = -1;
			if (!next(ctx, &t))
				break;
			f[i].task = t;
			f[i].state = Fiber::READY;
			active++;
		}
		if (active == 0)
			break;
		stats().waves++;
		stats().particles += active;
		while (active > 0)
		{
			int parked = 0;
			for (int i = 0; i < n; i++)
			{
				Fiber &x = f[i];
				if (x.state != Fiber::READY)
					continue;
				tl_fiber = &x;
				stats().resumes++;
				swapcontext(&sched, &x.ctx);
				tl_fiber = nullptr;
				if (x.state == Fiber::DONE)
				{
					active--;
					if (x.exc && !first)
						first = x.exc;
					x.exc = nullptr;
				}
				else if (x.state == Fiber::PARKED)
					parked++;
			}
			// Collectives first (no synchronisation needed): the released fibers run on in the next pass. Parked
			// fibers wait until no fiber can continue, so one synchronisation serves them all.
			if (flushCollectives() > 0)
				continue;
			parked = 0;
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
		for (int i = 0; i < n; i++)
			f[i].state = Fiber::IDLE;
		if (first)
			std::rethrow_exception(first);
	}
}

} // namespace h8
