// I53 focused test: replay one follower thread's per-particle-pass CUDA call pattern (EXP-P1)
// untraced, to size the host cost of each overhead class. Not RELION code; no RELION headers.
//
// Usage: host_api_bench ARM THREADS PASSES
//   ARM: base | pinned | noevents | nocopies | kernels | nosmall | batched
// Prints: arm threads passes wall_s us_per_pass_per_thread
// Build: nvcc -O2 -std=c++17 --default-stream per-thread -arch=sm_89 -Xcompiler -fopenmp
#include <cuda_runtime.h>
#include <omp.h>
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <random>
#include <string>
#include <vector>

#define CK(x) do { cudaError_t e_ = (x); if (e_ != cudaSuccess) { fprintf(stderr, "%s:%d %s\n", __FILE__, __LINE__, cudaGetErrorString(e_)); exit(2); } } while (0)

__global__ void spin(long long cycles, float *sink)
{
	long long t0 = clock64();
	while (clock64() - t0 < cycles) {}
	if (threadIdx.x == 0 && sink) sink[blockIdx.x] = 1.f;
}

enum Op { H2D_S, H2D_M, H2D_L, D2H_S, D2H_M, D2H_L, K_SMALL, K_BIG0, K_BIG1, K_BIG2, K_BIG3, MEMSET, SYNC, FREE_EV };

// Allocator stand-in: deferred frees record an event; each "alloc" queries pending events under one mutex.
struct Pending { std::mutex m; std::vector<cudaEvent_t> list, pool; };

int main(int argc, char **argv)
{
	if (argc < 4) { fprintf(stderr, "usage: %s ARM THREADS PASSES\n", argv[0]); return 1; }
	const std::string arm = argv[1];
	const int threads = atoi(argv[2]), passes = atoi(argv[3]);
	// nosmall: drop the <4 KB copies (22 H2D + 15 D2H per pass), as if packed into the remaining ones.
	// batched: pinned buffers, D2H without a per-copy wait; one stream sync per pass (upper bound for batching).
	const bool batched = arm == "batched", pinned = arm == "pinned" || batched,
	           events = arm != "noevents" && arm != "kernels",
	           copies = arm != "nocopies" && arm != "kernels", small = arm != "nosmall";
	int clk_khz = 0; CK(cudaDeviceGetAttribute(&clk_khz, cudaDevAttrClockRate, 0));
	auto cyc = [&](double us) { return (long long)(us * clk_khz / 1000.0); };
	// Per-pass op multiset from EXP-P1 (rank 1, 47,859 particle-passes); fractional counts rounded.
	std::vector<Op> ops;
	auto add = [&](Op o, int n) { for (int i = 0; i < n; ++i) ops.push_back(o); };
	add(H2D_S, 22); add(H2D_M, 8); add(H2D_L, 5); add(D2H_S, 15); add(D2H_M, 1); add(D2H_L, 3);
	add(K_SMALL, 54); add(K_BIG0, 1); add(K_BIG1, 1); add(K_BIG2, 1); add(K_BIG3, 1);
	add(MEMSET, 6); add(SYNC, 17); add(FREE_EV, 72);
	std::mt19937 rng(53); std::shuffle(ops.begin(), ops.end(), rng);
	const size_t sz[] = {640, 17 * 1024, 168 * 1024, 170, 22 * 1024, 151 * 1024};
	Pending pend;
	CK(cudaFree(0));
	std::vector<double> per_thread(threads);
	auto t0 = std::chrono::steady_clock::now();
#pragma omp parallel num_threads(threads)
	{
		const int tid = omp_get_thread_num();
		cudaStream_t st = cudaStreamPerThread;
		unsigned char *dev; CK(cudaMalloc(&dev, 4 << 20));
		float *sink; CK(cudaMalloc(&sink, 1024 * sizeof(float)));
		std::vector<unsigned char *> host(6);
		for (int i = 0; i < 6; ++i)
		{
			if (pinned) CK(cudaMallocHost(&host[i], sz[i]));
			else { host[i] = (unsigned char *)aligned_alloc(64, (sz[i] + 63) / 64 * 64); }
			memset(host[i], 1, sz[i]);
		}
		auto ts = std::chrono::steady_clock::now();
		for (int p = 0; p < passes; ++p)
		{
			for (Op o : ops)
			{
				switch (o)
				{
				case H2D_S: case H2D_M: case H2D_L:
					if (copies && (small || o != H2D_S)) CK(cudaMemcpyAsync(dev, host[o], sz[o], cudaMemcpyHostToDevice, st));
					break;
				case D2H_S: case D2H_M: case D2H_L:
					if (copies && (small || o != D2H_S))
					{
						CK(cudaMemcpyAsync(host[o], dev, sz[o], cudaMemcpyDeviceToHost, st));
						if (pinned && !batched) CK(cudaStreamSynchronize(st));   // keep pageable semantics: host reads after return
					}
					break;
				case K_SMALL: spin<<<4, 128, 0, st>>>(cyc(4), sink); break;
				case K_BIG0: spin<<<24, 256, 0, st>>>(cyc(185), sink); break;
				case K_BIG1: spin<<<24, 256, 0, st>>>(cyc(154), sink); break;
				case K_BIG2: spin<<<24, 256, 0, st>>>(cyc(180), sink); break;
				case K_BIG3: spin<<<24, 256, 0, st>>>(cyc(30), sink); break;
				case MEMSET: CK(cudaMemsetAsync(dev, 0, 4096, st)); break;
				case SYNC: if (!batched) CK(cudaStreamSynchronize(st)); break;
				case FREE_EV:
					if (events)
					{
						cudaEvent_t e;
						{
							std::lock_guard<std::mutex> g(pend.m);
							if (pend.pool.empty()) CK(cudaEventCreateWithFlags(&e, cudaEventDisableTiming));
							else { e = pend.pool.back(); pend.pool.pop_back(); }
						}
						CK(cudaEventRecord(e, st));
						std::lock_guard<std::mutex> g(pend.m);
						pend.list.push_back(e);
						// "alloc": scan pending frees (RELION queries ~3 per alloc on average)
						for (size_t i = 0; i < pend.list.size();)
							if (cudaEventQuery(pend.list[i]) == cudaSuccess) { pend.pool.push_back(pend.list[i]); pend.list[i] = pend.list.back(); pend.list.pop_back(); }
							else ++i;
					}
					break;
				}
			}
			if (batched) CK(cudaStreamSynchronize(st));   // the single wait per pass
		}
		CK(cudaStreamSynchronize(st));
		per_thread[tid] = std::chrono::duration<double>(std::chrono::steady_clock::now() - ts).count();
	}
	const double wall = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
	double mx = *std::max_element(per_thread.begin(), per_thread.end());
	printf("%s %d %d %.3f %.1f\n", arm.c_str(), threads, passes, wall, 1e6 * mx / passes);
	return 0;
}
