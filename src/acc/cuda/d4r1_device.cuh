#ifndef RELION_D4R1_DEVICE_CUH
#define RELION_D4R1_DEVICE_CUH
// D4-R1 device-side reduction of the coarse (pass-1) posterior to the per-particle competing-direction mass
// (comp_dir_mass, definition in src/d4_trace.cpp). Replaces the host path's copy of the full coarse weight array
// (O x T floats per particle) by two small kernels on the particle's stream and a copy-back of one double.
//   kernel 1 (one block per direction d): dm[d] = sum over classes, psi, translations of the weights w > 0 and finite
//   kernel 2 (one block): tot = sum dm, top = first argmax dm, comp = max dm[d]/tot over d != top with dm[d] > 0 and
//            min_j acos(v_top . u_{j,d}) >= 30 deg, where v = row 2 of Euler(rot, tilt, 0) and u_{j,d} = row 2 of
//            L_j Euler(rot_d, tilt_d, 0) R_j (sampling symmetry operators) -- the host analyse()'s dirDist.
// The direction table (v, u) depends only on the sampling (order, direction subset, symmetry), so it is built once per
// distinct table on the host and kept in a small raw device allocation (<= nsym*nr_dir*3 doubles); if that allocation
// fails the caller falls back to the host path.
#include <cuda_runtime.h>
#include <mutex>
#include <vector>
#include <memory>
#include "src/d4_trace.h"
#include "src/healpix_sampling.h"

namespace d4r1dev
{
static const int kThreads = 256;

template <typename T>
__global__ void dirMassKernel(const T *__restrict__ w, int nr_classes, size_t per_class, int n_per_dir, double *dm)
{
	__shared__ double sh[kThreads];
	const int d = blockIdx.x;
	double acc = 0.;
	for (int c = 0; c < nr_classes; c++)
	{
		const T *base = w + (size_t)c * per_class + (size_t)d * n_per_dir;
		for (int i = threadIdx.x; i < n_per_dir; i += blockDim.x)
		{
			const double x = (double)base[i];
			if (x > 0. && isfinite(x)) acc += x;
		}
	}
	sh[threadIdx.x] = acc;
	__syncthreads();
	for (int s = blockDim.x / 2; s > 0; s >>= 1)
	{
		if (threadIdx.x < s) sh[threadIdx.x] += sh[threadIdx.x + s];
		__syncthreads();
	}
	if (threadIdx.x == 0) dm[d] = sh[0];
}

__global__ void compKernel(const double *__restrict__ dm, int nr_dir, const double *__restrict__ v,
		const double *__restrict__ u, int nsym, double *out, double *acc_sum)
{
	__shared__ double shv[kThreads];
	__shared__ int shi[kThreads];
	__shared__ double tot_s;
	__shared__ int top_s;
	const int tid = threadIdx.x;
	// total mass and first argmax
	double s = 0., best = -1.;
	int bi = 0x7fffffff;
	for (int d = tid; d < nr_dir; d += blockDim.x)
	{
		const double x = dm[d];
		s += x;
		if (x > best) { best = x; bi = d; }  // d increases within a thread: keeps the first index on ties
	}
	shv[tid] = s;
	__syncthreads();
	for (int k = blockDim.x / 2; k > 0; k >>= 1)
	{
		if (tid < k) shv[tid] += shv[tid + k];
		__syncthreads();
	}
	if (tid == 0) tot_s = shv[0];
	__syncthreads();
	shv[tid] = best; shi[tid] = bi;
	__syncthreads();
	for (int k = blockDim.x / 2; k > 0; k >>= 1)
	{
		if (tid < k)
		{
			const double o = shv[tid + k]; const int oi = shi[tid + k];
			if (o > shv[tid] || (o == shv[tid] && oi < shi[tid])) { shv[tid] = o; shi[tid] = oi; }
		}
		__syncthreads();
	}
	if (tid == 0) top_s = shi[0];
	__syncthreads();
	const double tot = tot_s;
	const int top = top_s;
	double comp = 0.;
	if (tot > 0.)
	{
		const double v0 = v[top * 3], v1 = v[top * 3 + 1], v2 = v[top * 3 + 2];
		for (int d = tid; d < nr_dir; d += blockDim.x)
		{
			const double p = dm[d] / tot;
			if (d == top || p <= 0. || p <= comp) continue;
			double a = 1e9;
			for (int j = 0; j < nsym; j++)
			{
				const double *uj = u + ((size_t)j * nr_dir + d) * 3;
				double c = v0 * uj[0] + v1 * uj[1] + v2 * uj[2];
				c = fmax(-1., fmin(1., c));
				a = fmin(a, acos(c) * 180. / M_PI);
			}
			if (a >= 30.) comp = p;
		}
	}
	__syncthreads();
	shv[tid] = comp;
	__syncthreads();
	for (int k = blockDim.x / 2; k > 0; k >>= 1)
	{
		if (tid < k) shv[tid] = fmax(shv[tid], shv[tid + k]);
		__syncthreads();
	}
	if (tid == 0)
	{
		out[0] = shv[0]; out[1] = tot;
		if (acc_sum) atomicAdd(acc_sum, shv[0]);
	}
}

// Per-device running sum of comp_dir_mass (one double, raw allocation), drained by d4r1::take via drainAll().
struct DevSum { int device; double *d; };
static std::mutex &sumMutex() { static std::mutex m; return m; }
static std::vector<DevSum> &sums() { static std::vector<DevSum> v; return v; }

inline double drainAll()
{
	std::lock_guard<std::mutex> g(sumMutex());
	double total = 0.;
	int cur = 0;
	cudaGetDevice(&cur);
	for (DevSum &x : sums())
	{
		cudaSetDevice(x.device);
		cudaDeviceSynchronize();
		double h = 0., z = 0.;
		cudaMemcpy(&h, x.d, sizeof(double), cudaMemcpyDeviceToHost);
		cudaMemcpy(x.d, &z, sizeof(double), cudaMemcpyHostToDevice);
		total += h;
	}
	cudaSetDevice(cur);
	return total;
}

// Device accumulator of the current device (created zeroed on first use), or nullptr if the allocation failed.
inline double *getSum()
{
	int dev = 0;
	cudaGetDevice(&dev);
	std::lock_guard<std::mutex> g(sumMutex());
	for (DevSum &x : sums()) if (x.device == dev) return x.d;
	double *d = nullptr, z = 0.;
	if (cudaMalloc((void **)&d, sizeof(double)) != cudaSuccess) { cudaGetLastError(); return nullptr; }
	if (cudaMemcpy(d, &z, sizeof(double), cudaMemcpyHostToDevice) != cudaSuccess) { cudaGetLastError(); cudaFree(d); return nullptr; }
	sums().push_back({dev, d});
	d4r1::setDeviceDrain(&drainAll);
	return d;
}

struct Table
{
	int device = -1, order = -1, nr_dir = 0, nsym = 0;
	std::vector<int> map;
	double *dv = nullptr, *du = nullptr;
};

// Returns the device direction table for this sampling/direction subset on the current device (built on first use),
// or nullptr if the device allocation failed (caller uses the host path).
inline const Table *getTable(HealpixSampling &sampling, const std::vector<int> &dir_map, int nr_dir)
{
	static std::mutex m;
	static std::vector<std::unique_ptr<Table>> tables;
	int dev = 0;
	cudaGetDevice(&dev);
	std::lock_guard<std::mutex> g(m);
	for (auto &t : tables)
		if (t->device == dev && t->order == sampling.healpix_order && t->nr_dir == nr_dir &&
				t->nsym == (int)std::max<size_t>(1, sampling.R_repository.size()) && t->map == dir_map)
			return t->dv ? t.get() : nullptr;
	std::unique_ptr<Table> t(new Table());
	t->device = dev; t->order = sampling.healpix_order; t->nr_dir = nr_dir; t->map = dir_map;
	std::vector<double> v, u;
	t->nsym = d4trace::buildDirTable(sampling, dir_map, nr_dir, v, u);
	if (cudaMalloc((void **)&t->dv, (v.size() + u.size()) * sizeof(double)) != cudaSuccess)
	{
		cudaGetLastError();
		t->dv = nullptr;
	}
	else
	{
		t->du = t->dv + v.size();
		if (cudaMemcpy(t->dv, v.data(), v.size() * sizeof(double), cudaMemcpyHostToDevice) != cudaSuccess ||
				cudaMemcpy(t->du, u.data(), u.size() * sizeof(double), cudaMemcpyHostToDevice) != cudaSuccess)
		{
			cudaGetLastError();
			cudaFree(t->dv);
			t->dv = t->du = nullptr;
		}
	}
	tables.emplace_back(std::move(t));
	return tables.back()->dv ? tables.back().get() : nullptr;
}
}

#endif
