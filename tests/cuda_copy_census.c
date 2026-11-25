// I53/Q5b diagnostic: LD_PRELOAD census of CUDA copies and event records by call stack.
// Testbed only (never linked into RELION). Intercepts the per-thread-default-stream entry points
// that RELION calls when built with --default-stream per-thread (see EXP-P1 API names), plus the
// legacy names. Writes <CENSUS_DIR>/census-<pid>.tsv and maps-<pid>.txt at exit.
//
// Build: gcc -O2 -shared -fPIC -o libcuda_census.so cuda_copy_census.c -ldl -lpthread
// Run:   CENSUS_DIR=/path LD_PRELOAD=/path/libcuda_census.so relion_refine_mpi ...
#define _GNU_SOURCE
#include <dlfcn.h>
#include <execinfo.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define DEPTH 8
#define SLOTS (1 << 16)

typedef int (*memcpy_async_t)(void *, const void *, size_t, int, void *);
typedef int (*memcpy_t)(void *, const void *, size_t, int);
typedef int (*event_record_t)(void *, void *);

struct slot {
	uint64_t hash;
	int op;            // 1 H2D, 2 D2H, 3 D2D, 4 other copy, 10 event record
	int small;         // bytes < 4096
	uint64_t count, bytes;
	void *frames[DEPTH];
	int nframes;
};

static struct slot table[SLOTS];
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static uint64_t dropped;

static void record(int op, size_t bytes)
{
	void *fr[DEPTH + 2];
	int n = backtrace(fr, DEPTH + 2);
	// fr[0] = record, fr[1] = interposer; keep caller frames
	void **f = fr + 2;
	n = n > 2 ? n - 2 : 0;
	if (n > DEPTH) n = DEPTH;
	uint64_t h = 1469598103934665603ull ^ (uint64_t)op ^ ((uint64_t)(bytes < 4096) << 8);
	for (int i = 0; i < n; ++i) { h ^= (uint64_t)(uintptr_t)f[i]; h *= 1099511628211ull; }
	pthread_mutex_lock(&lock);
	for (uint64_t i = 0; i < SLOTS; ++i)
	{
		struct slot *s = &table[(h + i) & (SLOTS - 1)];
		if (s->count == 0)
		{
			s->hash = h; s->op = op; s->small = bytes < 4096; s->nframes = n;
			memcpy(s->frames, f, n * sizeof(void *));
		}
		if (s->hash == h)
		{
			s->count++; s->bytes += bytes;
			pthread_mutex_unlock(&lock);
			return;
		}
	}
	dropped++;
	pthread_mutex_unlock(&lock);
}

static int kind_op(int kind) { return kind == 1 ? 1 : kind == 2 ? 2 : kind == 3 ? 3 : 4; }

#define ASYNC(name) \
	int name(void *d, const void *s, size_t n, int k, void *st) \
	{ \
		static memcpy_async_t real; \
		if (!real) real = (memcpy_async_t)dlsym(RTLD_NEXT, #name); \
		record(kind_op(k), n); \
		return real(d, s, n, k, st); \
	}
ASYNC(cudaMemcpyAsync)
ASYNC(cudaMemcpyAsync_ptsz)

#define SYNC(name) \
	int name(void *d, const void *s, size_t n, int k) \
	{ \
		static memcpy_t real; \
		if (!real) real = (memcpy_t)dlsym(RTLD_NEXT, #name); \
		record(kind_op(k), n); \
		return real(d, s, n, k); \
	}
SYNC(cudaMemcpy)
SYNC(cudaMemcpy_ptds)

#define EVREC(name) \
	int name(void *e, void *st) \
	{ \
		static event_record_t real; \
		if (!real) real = (event_record_t)dlsym(RTLD_NEXT, #name); \
		record(10, 0); \
		return real(e, st); \
	}
EVREC(cudaEventRecord)
EVREC(cudaEventRecord_ptsz)

__attribute__((destructor)) static void dump(void)
{
	const char *dir = getenv("CENSUS_DIR");
	if (!dir) return;
	char path[4096];
	snprintf(path, sizeof path, "%s/census-%d.tsv", dir, (int)getpid());
	FILE *o = fopen(path, "w");
	if (!o) return;
	fprintf(o, "# op\tsmall\tcount\tbytes\tframes (dropped=%llu)\n", (unsigned long long)dropped);
	for (int i = 0; i < SLOTS; ++i)
	{
		struct slot *s = &table[i];
		if (!s->count) continue;
		fprintf(o, "%d\t%d\t%llu\t%llu", s->op, s->small, (unsigned long long)s->count, (unsigned long long)s->bytes);
		for (int j = 0; j < s->nframes; ++j) fprintf(o, "\t%p", s->frames[j]);
		fputc('\n', o);
	}
	fclose(o);
	snprintf(path, sizeof path, "%s/maps-%d.txt", dir, (int)getpid());
	FILE *m = fopen("/proc/self/maps", "r"), *w = fopen(path, "w");
	if (m && w) { char buf[8192]; size_t r; while ((r = fread(buf, 1, sizeof buf, m)) > 0) fwrite(buf, 1, r, w); }
	if (m) fclose(m);
	if (w) fclose(w);
}
