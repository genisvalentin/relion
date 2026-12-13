// I93 Phase 0: pageable vs pinned vs chunked-pinned-staging transfer rates for 128 MiB (the per-iteration real-space map
// size of FIX-BG-L3) and 66 MiB. Usage: xfer_bench [threads]. Prints GB/s per mode and direction (median of 5).
#include <cuda_runtime.h>
#include <omp.h>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#include <algorithm>
#include <chrono>
#define CK(x) do { cudaError_t e = (x); if (e != cudaSuccess) { std::printf("CUDA %s at %d\n", cudaGetErrorString(e), __LINE__); std::exit(1); } } while (0)
static double now() { return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count(); }
static void pcopy(char *d, const char *s, size_t n, int nt)
{
#pragma omp parallel for num_threads(nt) schedule(static)
	for (int t = 0; t < nt; t++) { size_t a = n * t / nt, b = n * (t + 1) / nt; std::memcpy(d + a, s + a, b - a); }
}
int main(int argc, char **argv)
{
	const int nt = argc > 1 ? std::atoi(argv[1]) : 8;
	const size_t sizes[2] = {(size_t)128 << 20, (size_t)66 << 20};
	const size_t CH = (size_t)8 << 20;
	cudaStream_t st; CK(cudaStreamCreateWithFlags(&st, cudaStreamNonBlocking));
	char *pin[2]; CK(cudaHostAlloc(&pin[0], CH, 0)); CK(cudaHostAlloc(&pin[1], CH, 0));
	cudaEvent_t ev[2]; CK(cudaEventCreateWithFlags(&ev[0], cudaEventDisableTiming)); CK(cudaEventCreateWithFlags(&ev[1], cudaEventDisableTiming));
	for (size_t n : sizes)
	{
		char *h = (char *)std::malloc(n), *h2 = (char *)std::malloc(n), *hp; void *d;
		CK(cudaHostAlloc((void **)&hp, n, 0)); CK(cudaMalloc(&d, n));
		std::memset(h, 1, n); std::memset(h2, 2, n); std::memset(hp, 3, n);
		auto med = [](std::vector<double> v) { std::sort(v.begin(), v.end()); return v[v.size() / 2]; };
		for (int dir = 0; dir < 2; dir++)
		{
			std::vector<double> tp, tq, ts;
			for (int r = 0; r < 5; r++)
			{
				double t0 = now();
				if (dir == 0) CK(cudaMemcpyAsync(d, h, n, cudaMemcpyHostToDevice, st)); else CK(cudaMemcpyAsync(h, d, n, cudaMemcpyDeviceToHost, st));
				CK(cudaStreamSynchronize(st)); tp.push_back(now() - t0);
				t0 = now();
				if (dir == 0) CK(cudaMemcpyAsync(d, hp, n, cudaMemcpyHostToDevice, st)); else CK(cudaMemcpyAsync(hp, d, n, cudaMemcpyDeviceToHost, st));
				CK(cudaStreamSynchronize(st)); tq.push_back(now() - t0);
				// chunked staging through two pinned 8 MiB buffers, host copies on nt threads
				t0 = now();
				const size_t nc = (n + CH - 1) / CH;
				if (dir == 0)
				{
					for (size_t c = 0; c < nc; c++)
					{
						const int b = c & 1; const size_t off = c * CH, len = std::min(CH, n - off);
						if (c >= 2) CK(cudaEventSynchronize(ev[b]));
						pcopy(pin[b], h2 + off, len, nt);
						CK(cudaMemcpyAsync((char *)d + off, pin[b], len, cudaMemcpyHostToDevice, st));
						CK(cudaEventRecord(ev[b], st));
					}
					CK(cudaStreamSynchronize(st));
				}
				else
				{
					CK(cudaMemcpyAsync(pin[0], d, std::min(CH, n), cudaMemcpyDeviceToHost, st)); CK(cudaEventRecord(ev[0], st));
					for (size_t c = 0; c < nc; c++)
					{
						const int b = c & 1; const size_t off = c * CH, len = std::min(CH, n - off);
						if (c + 1 < nc) { const size_t o2 = off + CH, l2 = std::min(CH, n - o2); CK(cudaMemcpyAsync(pin[b ^ 1], (char *)d + o2, l2, cudaMemcpyDeviceToHost, st)); CK(cudaEventRecord(ev[b ^ 1], st)); }
						CK(cudaEventSynchronize(ev[b]));
						pcopy(h2 + off, pin[b], len, nt);
					}
				}
				ts.push_back(now() - t0);
			}
			const double g = n / 1e9;
			std::printf("XFER %s %4zu MiB pageable %5.2f GB/s (%.1f ms)  pinned %5.2f GB/s (%.1f ms)  staged(%d thr) %5.2f GB/s (%.1f ms)\n",
			            dir == 0 ? "H2D" : "D2H", n >> 20, g / med(tp), 1e3 * med(tp), g / med(tq), 1e3 * med(tq), nt, g / med(ts), 1e3 * med(ts));
		}
		std::free(h); std::free(h2); cudaFreeHost(hp); cudaFree(d);
	}
	return 0;
}
