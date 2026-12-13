// H13 transfer micro-benchmark: pageable cudaMemcpy vs pinned cudaMemcpy vs a pinned two-buffer staging pipeline with
// OpenMP memcpy, for M-step-sized arrays (134 MB = 256^3 doubles, 213 MB = BP data+weight). Prints GB/s.
#include <cuda_runtime.h>
#include <omp.h>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#include <chrono>

static double now() { return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count(); }

static void pmemcpy(void *d, const void *s, size_t n, int nt)
{
	#pragma omp parallel for num_threads(nt) schedule(static)
	for (int t = 0; t < nt; t++)
	{
		const size_t a = n * t / nt, b = n * (t + 1) / nt;
		memcpy((char *)d + a, (const char *)s + a, b - a);
	}
}

struct Stager
{
	size_t chunk; char *buf[2]; cudaEvent_t ev[2]; bool used[2] = {false, false};
	Stager(size_t c) : chunk(c) { for (int i = 0; i < 2; i++) { cudaHostAlloc((void **)&buf[i], c, cudaHostAllocDefault); cudaEventCreateWithFlags(&ev[i], cudaEventDisableTiming); } }
	void h2d(void *dst, const void *src, size_t n, cudaStream_t st, int nt)
	{
		for (size_t off = 0, i = 0; off < n; off += chunk, i++)
		{
			const int b = i & 1; const size_t m = std::min(chunk, n - off);
			if (used[b]) cudaEventSynchronize(ev[b]);
			pmemcpy(buf[b], (const char *)src + off, m, nt);
			cudaMemcpyAsync((char *)dst + off, buf[b], m, cudaMemcpyHostToDevice, st);
			cudaEventRecord(ev[b], st); used[b] = true;
		}
		cudaStreamSynchronize(st);
	}
	void d2h(void *dst, const void *src, size_t n, cudaStream_t st, int nt)
	{
		const size_t nc = (n + chunk - 1) / chunk;
		auto issue = [&](size_t i) { const int b = i & 1; const size_t off = i * chunk, m = std::min(chunk, n - off);
			cudaMemcpyAsync(buf[b], (const char *)src + off, m, cudaMemcpyDeviceToHost, st); cudaEventRecord(ev[b], st); };
		issue(0);
		for (size_t i = 0; i < nc; i++)
		{
			if (i + 1 < nc) issue(i + 1);
			const int b = i & 1; const size_t off = i * chunk, m = std::min(chunk, n - off);
			cudaEventSynchronize(ev[b]);
			pmemcpy((char *)dst + off, buf[b], m, nt);
		}
	}
};

int main(int argc, char **argv)
{
	const int nt = argc > 1 ? atoi(argv[1]) : 8;
	const size_t sizes[2] = { (size_t)256 * 256 * 256 * 8, (size_t)213 << 20 };
	cudaStream_t st; cudaStreamCreateWithFlags(&st, cudaStreamNonBlocking);
	for (size_t n : sizes)
	{
		char *h = (char *)malloc(n); memset(h, 1, n);           // pageable, touched
		char *hp; cudaHostAlloc((void **)&hp, n, cudaHostAllocDefault); memset(hp, 1, n);
		char *d; cudaMalloc(&d, n);
		for (size_t chunk : { (size_t)4 << 20, (size_t)16 << 20 })
		{
			Stager s(chunk);
			for (int rep = 0; rep < 3; rep++)
			{
				double t0 = now(); cudaMemcpy(d, h, n, cudaMemcpyHostToDevice); double t1 = now();
				cudaMemcpy(h, d, n, cudaMemcpyDeviceToHost); double t2 = now();
				cudaMemcpy(d, hp, n, cudaMemcpyHostToDevice); double t3 = now();
				cudaMemcpy(hp, d, n, cudaMemcpyDeviceToHost); double t4 = now();
				s.h2d(d, h, n, st, nt); double t5 = now();
				s.d2h(h, d, n, st, nt); double t6 = now();
				if (rep == 2)
					printf("%4zu MB chunk %2zu MB: pageable H2D %5.1f D2H %5.1f | pinned H2D %5.1f D2H %5.1f | staged(%d thr) H2D %5.1f D2H %5.1f GB/s\n",
						n >> 20, chunk >> 20, n / (t1 - t0) / 1e9, n / (t2 - t1) / 1e9, n / (t3 - t2) / 1e9, n / (t4 - t3) / 1e9, nt,
						n / (t5 - t4) / 1e9, n / (t6 - t5) / 1e9);
			}
		}
		free(h); cudaFreeHost(hp); cudaFree(d);
	}
	return 0;
}
