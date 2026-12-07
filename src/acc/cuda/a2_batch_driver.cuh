#ifndef A2_BATCH_DRIVER_CUH_
#define A2_BATCH_DRIVER_CUH_
// A2 slice 1 driver: staged expectation for a block of particles handed to one thread (RELION_A2_BATCH=B > 1).
// Included by cuda_ml_optimiser.cu after acc_ml_optimiser_impl.h. Stage A/C are verbatim copies of
// accDoExpectationOneParticle / getAllSquaredDifferencesCoarse (single body, single image, ipass 0 split at the
// coarse kernel); stage B replaces the per-particle coarse kernel by one FP32 SGEMM per class for the whole group.
// The original per-particle functions are not modified; with B <= 1 (or A2 compiled out) this file only defines
// the two release functions.
#include "src/acc/cuda/a2_batch.cuh"

#if A2_COMPILED

namespace a2 {
// Select the owning device for teardown on whatever host thread runs it; returns the previous device.
inline int selectDevice(int dev)
{
	int prev = -1;
	HANDLE_ERROR(cudaGetDevice(&prev));
	if (dev >= 0 && dev != prev)
		HANDLE_ERROR(cudaSetDevice(dev));
	return prev;
}
inline void restoreDevice(int prev, int dev)
{
	if (dev >= 0 && prev >= 0 && dev != prev)
		HANDLE_ERROR(cudaSetDevice(prev));
}
}

// Releases the shared projection matrices. Called explicitly at the end of every expectation (before the
// allocator leak check, ml_optimiser.cpp / ml_optimiser_mpi.cpp) and again (no-op) by ~MlDeviceBundle.
void MlDeviceBundle::a2ReleaseCache()
{
	a2::BundleCache *bc = (a2::BundleCache *) a2cache;
	if (bc == NULL) return;
	const int prev = a2::selectDevice(device_id);
	HANDLE_ERROR(cudaDeviceSynchronize());   // last readers (SGEMMs/rescoring of every thread) have completed
	for (size_t c = 0; c < bc->e.size(); c++)
		if (bc->e[c].alloc != NULL)
		{
			allocator->free(bc->e[c].alloc);
			bc->e[c].alloc = NULL;
		}
	delete bc;
	a2cache = NULL;
	a2::restoreDevice(prev, device_id);
}

void MlOptimiserCuda::a2ReleaseThread()
{
	a2::ThreadState *ts = (a2::ThreadState *) a2thread;
	if (ts == NULL) return;
	const int dev = ts->device >= 0 ? ts->device : device_id;
	const int prev = a2::selectDevice(dev);
	HANDLE_ERROR(cudaDeviceSynchronize());
	if (ts->dstats != nullptr)
	{
		unsigned long long h[4] = {0, 0, 0, 0};
		HANDLE_ERROR(cudaMemcpy(h, ts->dstats, sizeof(h), cudaMemcpyDeviceToHost));
		a2::stats().rescore_entries += h[0];
		a2::stats().rescore_overflow += h[1];
		a2::stats().rescore_entries_total += h[2];
		a2::stats().rescore_negative += h[3];
	}
	if (ts->lt != nullptr)
		cublasLtDestroy(ts->lt);
	if (ts->a0_hcnt != nullptr)
		cudaFreeHost(ts->a0_hcnt);
	if (ts->a0_ev != nullptr)
		cudaEventDestroy(ts->a0_ev);
	if (ts->h != nullptr)
	{
		cublasStatus_t s = cublasDestroy(ts->h);
		if (s != CUBLAS_STATUS_SUCCESS)
			std::fprintf(stderr, "A2: WARNING cublasDestroy returned status %d on device %d\n", (int)s, dev);
	}
	if (ts->ws != nullptr)
		ts->allocator->free(ts->ws);
	delete ts;
	a2thread = NULL;
	a2::restoreDevice(prev, dev);
}

namespace a2 {

static std::mutex g_create_mutex;
static std::atomic<int> g_log_alloc{0}, g_log_cublas{0}, g_log_ws{0}, g_log_mismatch{0}, g_log_geom{0};

inline BundleCache *bundleCache(MlDeviceBundle *bundle, int nr_classes)
{
	std::lock_guard<std::mutex> lk(g_create_mutex);
	if (bundle->a2cache == NULL)
	{
		BundleCache *bc = new BundleCache();
		bc->e.resize(nr_classes);
		bundle->a2cache = (void *) bc;
	}
	return (BundleCache *) bundle->a2cache;
}

inline ThreadState *threadState(MlOptimiserCuda *inst)
{
	if (inst->a2thread == NULL)
	{
		ThreadState *ts = new ThreadState();
		ts->allocator = inst->allocator;
		HANDLE_ERROR(cudaGetDevice(&ts->device));
		inst->a2thread = (void *) ts;
		if (cublasCreate(&ts->h) != CUBLAS_STATUS_SUCCESS)
		{
			ts->h = nullptr;
			ts->failed = true;
		}
		else
		{
			const size_t wsBytes = (size_t)4 << 20;
			// H10: the 4 MB per-thread workspace is admitted with the staging headroom (256 MB). The 1 GB headroom of
			// the shared projection matrices made every thread above about j8 fail here when the other threads'
			// particles held the pool, and those threads then ran the production coarse kernel for the whole
			// expectation (global iterations 21.5 -> 31-40 s at j12-j16 on FIX-BG-L3). RELION_A2_WS_KEEP_FREE_MB
			// overrides.
			static const size_t wsKeep = (size_t) envInt("RELION_A2_WS_KEEP_FREE_MB", (int) (stageKeepFreeBytes() >> 20)) * (size_t) 1048576;
			ts->ws = inst->allocator->tryAlloc(wsBytes + 256, wsKeep);
			if (ts->ws == nullptr ||
					cublasSetStream(ts->h, cudaStreamPerThread) != CUBLAS_STATUS_SUCCESS ||
					cublasSetMathMode(ts->h, CUBLAS_DEFAULT_MATH) != CUBLAS_STATUS_SUCCESS ||   // FP32, no TF32
					cublasSetWorkspace(ts->h, ts->ws->getPtr(), wsBytes) != CUBLAS_STATUS_SUCCESS)
				ts->failed = true;
			else
			{
				ts->dstats = reinterpret_cast<unsigned long long *>(ts->ws->getPtr() + wsBytes);
				HANDLE_ERROR(cudaMemsetAsync(ts->dstats, 0, 4 * sizeof(unsigned long long), cudaStreamPerThread));
				if (a7::enabled() && cublasLtCreate(&ts->lt) != CUBLAS_STATUS_SUCCESS)
					ts->lt = nullptr;   // A7 off for this thread: default GEMM
			}
		}
		if (ts->failed)
			logOnce(g_log_cublas, "cuBLAS handle/workspace setup failed; using the production coarse kernel");
	}
	return (ThreadState *) inst->a2thread;
}

// Geometry the batched path supports: cuBLAS takes int dimensions/leading dimensions; keep every matrix's element
// count within INT_MAX as well. Checked before any allocation.
inline bool geometryOk(long O, long P, long N)
{
	return O > 0 && P > 0 && N > 0 &&
			(size_t)O * 2 * (size_t)P <= (size_t)INT_MAX &&
			(size_t)O * (size_t)N <= (size_t)INT_MAX &&
			(size_t)2 * P * (size_t)N <= (size_t)INT_MAX &&
			(size_t)O * (size_t)N <= (size_t)UINT_MAX;   // rescoring list holds 32-bit entry indices (O*T <= O*N)
}

// Kept-column set of the compact K dimension (slice 2a). Structural, derived from the pixel table, the projector's
// radius test and the Euler set only (never from map content):
//   project3D_bf_deferred returns exactly (+0, +0) unless r2 = (int) fl(|M (x,y,0)|^2 pad^2) <= maxR2_padded, where
//   M (x,y,0) uses the Euler columns a = (e0,e3,e6), b = (e1,e4,e7). Exactly, |M v|^2 >= lmin |v|^2 with lmin the
//   smallest Gram eigenvalue over the orientation set (euler_gram_kernel). The FP32 evaluation (3 roundings per
//   coordinate, 3 in the sum) perturbs r2 by at most ~10 u pad^2 |v|^2 F with F = max |a|^2 + |b|^2 (2 for a
//   rotation); a margin of 1e-4 F pad^2 |v|^2 covers it ~800-fold. A pixel is dropped only if
//       pad^2 (x^2 + y^2) (lmin - 1e-4 F) >= maxR2_padded + 1,
//   i.e. its computed r2 is > maxR2_padded for every orientation and its projection is +0 in all of them.
// For rotations (lmin = 1, F = 2) this keeps the half-disc x^2 + y^2 <= maxR^2 plus, at pad 1, the ring x^2 + y^2 =
// maxR^2 + 1 (the int truncation of r2 lets some orientations through there). Anisotropic magnification (lmin < 1)
// keeps more. Returns false (no compaction) if the bound is unusable.
inline bool keptPixels(const AccProjectorKernel &pk, long P, float lmin, float F, std::vector<int> &kept)
{
	kept.clear();
	const double s = (double)lmin - 1e-4 * (double)F;
	if (!(s > 0.) || !std::isfinite(s))
		return false;
	const double pad2 = (double)pk.padding_factor * (double)pk.padding_factor;
	const double lim = (double)pk.maxR2_padded + 1.;
	for (long p = 0; p < P; p++)
	{
		long x = p % pk.imgX;
		long y = p / pk.imgX;
		if (y > pk.maxR)
			y -= pk.imgY;
		if (pad2 * (double)(x * x + y * y) * s < lim)
			kept.push_back((int)p);
	}
	return true;
}

// Diagnostics (RELION_A2_KCHECK): project all P pixels for all orientations; returns the number of dropped pixels with
// a nonzero Re or Im (must be 0) and reports the real dims that are identically zero.
inline long kcheckBuild(MlOptimiserCuda *inst, int c, const ProjKey &key, const XFLOAT *d_eulers, AccProjectorKernel pk,
		const std::vector<int> &kmap, long kept, float lmin, float F)
{
	cudaStream_t st = cudaStreamPerThread;
	const int P = (int)key.P;
	unsigned int *d_f = nullptr;
	HANDLE_ERROR(cudaMalloc(&d_f, sizeof(unsigned int) * 2 * P));
	HANDLE_ERROR(cudaMemsetAsync(d_f, 0, sizeof(unsigned int) * 2 * P, st));
	const int pBlocks = (P + 127) / 128;
	const long chunk = std::max(1L, std::min((long)projChunk(), (long)(INT_MAX / pBlocks)));
	for (long o0 = 0; o0 < key.O; o0 += chunk)
	{
		const int nO = (int)std::min(chunk, key.O - o0);
		kcheck_kernel<<<(unsigned)((long)nO * pBlocks), 128, 0, st>>>(pk, d_eulers, d_f, o0, nO, P, pBlocks);
	}
	LAUNCH_HANDLE_ERROR(cudaGetLastError());
	std::vector<unsigned int> f(2 * (size_t)P);
	HANDLE_ERROR(cudaMemcpyAsync(f.data(), d_f, sizeof(unsigned int) * 2 * P, cudaMemcpyDeviceToHost, st));
	HANDLE_ERROR(cudaStreamSynchronize(st));
	HANDLE_ERROR(cudaFree(d_f));
	long nzDims = 0, nzPix = 0, droppedNz = 0, keptZeroPix = 0, imZeroKept = 0;
	for (int p = 0; p < P; p++)
	{
		const bool nz = f[2 * p] || f[2 * p + 1];
		nzDims += (f[2 * p] != 0) + (f[2 * p + 1] != 0);
		nzPix += nz;
		if (kmap[p] < 0 && nz) droppedNz++;
		if (kmap[p] >= 0 && !nz) keptZeroPix++;
		if (kmap[p] >= 0 && f[2 * p] && !f[2 * p + 1]) imZeroKept++;
	}
	std::fprintf(stderr, "A2_KCHECK device=%d class=%d O=%ld P=%d imgX=%ld imgY=%ld maxR=%ld maxR2_padded=%ld pad=%g lmin=%.9g F=%.9g "
			"kept_pixels=%ld nonzero_pixels=%ld nonzero_real_dims=%ld of %d dropped_nonzero=%ld kept_allzero_pixels=%ld kept_imag_allzero=%ld\n",
			inst->device_id, c, key.O, P, key.imgX, key.imgY, key.maxR, key.maxR2_padded, (double)pk.padding_factor, lmin, F,
			kept, nzPix, nzDims, 2 * P, droppedNz, keptZeroPix, imZeroKept);
	stats().kcheck_builds++;
	stats().kcheck_dropped_nonzero += droppedNz;
	return droppedNz;
}

// Returns the shared projection matrix for class c, building it if this is the first request in the expectation.
// NULL => caller falls back to the production kernel.
inline ProjEntry *getProj(MlOptimiserCuda *inst, int c, int nr_classes, const ProjKey &key, const XFLOAT *d_eulers,
		AccProjectorKernel pk)
{
	BundleCache *bc = bundleCache(inst->bundle, nr_classes);
	std::lock_guard<std::mutex> lk(bc->m);
	ProjEntry &e = bc->e[c];
	if (e.valid)
	{
		if (e.key == key) return &e;
		logOnce(g_log_mismatch, "orientation set / pixel table differs from the cached projection matrix; those particles use the production kernel");
		return nullptr;
	}
	if (e.failed) return nullptr;
	cudaStream_t st = cudaStreamPerThread;
	const int P = (int)key.P;

	// kept-column set (slice 2a); identity when compaction is off or not applicable
	std::vector<int> kept;
	float lmin = 0.f, F = 0.f;
	bool compact = false;
#ifndef PROJECTOR_NO_TEXTURES
	if (kcompactOn())
	{
		unsigned int *d_g = nullptr, hg[2] = {0u, 0u};
		HANDLE_ERROR(cudaMalloc(&d_g, 2 * sizeof(unsigned int)));
		HANDLE_ERROR(cudaMemsetAsync(d_g, 0xff, sizeof(unsigned int), st));
		HANDLE_ERROR(cudaMemsetAsync(d_g + 1, 0, sizeof(unsigned int), st));
		euler_gram_kernel<<<64, 256, 0, st>>>(d_eulers, key.O, d_g);
		LAUNCH_HANDLE_ERROR(cudaGetLastError());
		HANDLE_ERROR(cudaMemcpyAsync(hg, d_g, sizeof(hg), cudaMemcpyDeviceToHost, st));
		HANDLE_ERROR(cudaStreamSynchronize(st));
		HANDLE_ERROR(cudaFree(d_g));
		std::memcpy(&lmin, &hg[0], sizeof(float));
		std::memcpy(&F, &hg[1], sizeof(float));
		compact = keptPixels(pk, key.P, lmin, F, kept);
	}
#endif
	std::vector<int> kmap((size_t)P, -1);
	if (compact && kcheck())
	{
		for (size_t j = 0; j < kept.size(); j++) kmap[kept[j]] = (int)j;
		if (kcheckBuild(inst, c, key, d_eulers, pk, kmap, (long)kept.size(), lmin, F) != 0)
		{
			compact = false;   // never observed; keeps the matrix exact if the structural bound were ever violated
			std::fprintf(stderr, "A2: WARNING dropped pixels with nonzero projection (class %d); compaction disabled for this matrix\n", c);
		}
	}
	if (!compact)
	{
		kept.resize((size_t)P);
		for (int p = 0; p < P; p++) kept[p] = p;
	}
	const long nkept = (long)kept.size();
	// GEMM columns: kept pixels padded with zero columns to a multiple of 4 (2Pk floats = 32-byte multiple ld)
	const long Pk = compact ? ((nkept + 3) / 4) * 4 : (long)P;
	std::vector<int> idx((size_t)Pk, -1);
	std::fill(kmap.begin(), kmap.end(), -1);
	for (long j = 0; j < nkept; j++) { idx[j] = kept[j]; kmap[kept[j]] = (int)j; }

	auto al = [](size_t b) { return ((b + 255) / 256) * 256; };
	const size_t OPk = (size_t)key.O * (size_t)Pk;
	const size_t b_proj = al(OPk * sizeof(float2)), b_q = al(OPk * sizeof(XFLOAT)), b_idx = al((size_t)Pk * sizeof(int));
	const size_t bytes = b_proj + b_q + b_idx + al((size_t)P * sizeof(int));
	e.alloc = inst->allocator->tryAlloc(bytes, keepFreeBytes());
	if (e.alloc == nullptr)
	{
		e.failed = true;
		stats().proj_alloc_fail++;
		char msg[256];
		std::snprintf(msg, sizeof(msg), "projection matrix allocation (%.1f MB, keep-free %.0f MB, allocator %.1f MB) failed; using the production coarse kernel",
				bytes / 1e6, keepFreeBytes() / 1e6, inst->allocator->getTotalSize() / 1e6);
		logOnce(g_log_alloc, msg);
		return nullptr;
	}
	e.proj = reinterpret_cast<float2 *>(e.alloc->getPtr());
	e.q = reinterpret_cast<XFLOAT *>(e.alloc->getPtr() + b_proj);
	e.idx = reinterpret_cast<int *>(e.alloc->getPtr() + b_proj + b_q);
	e.kmap = reinterpret_cast<int *>(e.alloc->getPtr() + b_proj + b_q + b_idx);
	e.Pk = Pk;
	e.kept = nkept;
	HANDLE_ERROR(cudaMemcpyAsync(e.idx, idx.data(), (size_t)Pk * sizeof(int), cudaMemcpyHostToDevice, st));
	HANDLE_ERROR(cudaMemcpyAsync(e.kmap, kmap.data(), (size_t)P * sizeof(int), cudaMemcpyHostToDevice, st));
	cudaEvent_t e0, e1;
	HANDLE_ERROR(cudaEventCreate(&e0));
	HANDLE_ERROR(cudaEventCreate(&e1));
	HANDLE_ERROR(cudaEventRecord(e0, st));
	// 1D grid over (orientation, column chunk), launched in orientation chunks: no grid.y limit on O
	const int pBlocks = (int)((Pk + 127) / 128);
	const long chunk = std::max(1L, std::min((long)projChunk(), (long)(INT_MAX / pBlocks)));
	int launches = 0;
	for (long o0 = 0; o0 < key.O; o0 += chunk, launches++)
	{
		const int nO = (int)std::min(chunk, key.O - o0);
		build_proj_kernel<<<(unsigned)((long)nO * pBlocks), 128, 0, st>>>(pk, d_eulers, e.idx, e.proj, e.q, o0, nO, (int)Pk, pBlocks);
	}
	LAUNCH_HANDLE_ERROR(cudaGetLastError());
	HANDLE_ERROR(cudaEventRecord(e1, st));
	HANDLE_ERROR(cudaEventSynchronize(e1));   // other threads read the matrix after the mutex is released; also retires the pageable idx/kmap uploads
	float ms = 0.f;
	HANDLE_ERROR(cudaEventElapsedTime(&ms, e0, e1));
	HANDLE_ERROR(cudaEventDestroy(e0));
	HANDLE_ERROR(cudaEventDestroy(e1));
	e.bytes = bytes;
	e.build_ms = ms;
	e.key = key;
	e.valid = true;
	stats().proj_builds++;
	stats().proj_bytes += bytes;
	stats().proj_build_us += (unsigned long long)(ms * 1000.f);
	stats().proj_P_total += (unsigned long long)P;
	stats().proj_Pk_total += (unsigned long long)Pk;
	if (verbose())
	{
		// content hash of [Proj | Q] (diagnostics: chunked and unchunked builds must agree bit for bit)
		unsigned long long *d_h = nullptr, h = 0;
		HANDLE_ERROR(cudaMalloc(&d_h, sizeof(unsigned long long)));
		HANDLE_ERROR(cudaMemsetAsync(d_h, 0, sizeof(unsigned long long), st));
		hash_kernel<<<256, 256, 0, st>>>(reinterpret_cast<const XFLOAT *>(e.proj), OPk * 2, d_h);
		hash_kernel<<<256, 256, 0, st>>>(e.q, OPk, d_h);
		LAUNCH_HANDLE_ERROR(cudaGetLastError());
		HANDLE_ERROR(cudaMemcpyAsync(&h, d_h, sizeof(h), cudaMemcpyDeviceToHost, st));
		HANDLE_ERROR(cudaStreamSynchronize(st));
		HANDLE_ERROR(cudaFree(d_h));
		std::fprintf(stderr, "A2_PROJ device=%d class=%d O=%ld P=%ld imgX=%ld imgY=%ld maxR=%ld maxR2_padded=%ld pad=%g hash=%016llx "
				"kcompact=%d lmin=%.9g F=%.9g kept=%ld Pk=%ld bytes=%zu build_ms=%.3f "
				"launches=%d chunk=%ld proj_content_hash=%016llx allocator_total=%zu allocator_free_after=%zu\n",
				inst->device_id, c, key.O, key.P, key.imgX, key.imgY, key.maxR, key.maxR2_padded, (double)pk.padding_factor, key.hash,
				(int)compact, lmin, F, nkept, Pk, bytes, ms, launches, chunk, h,
				inst->allocator->getTotalSize(), inst->allocator->getTotalFreeSpace());
	}
	return &e;
}

// ---------------------------------------------------------------- per-particle staged state
struct Member
{
	unsigned long part_id_sorted;
	long int part_id;
	SamplingParameters sp;
	OptimisationParamters op;
	IndexedDataArray CoarsePassWeights;
	IndexedDataArray FinePassWeights;
	std::vector <IndexedDataArrayMask > FinePassClassMasks;
	ProjectionParams FineProjectionData;
	AccPtr<XFLOAT> Mweight;
	std::vector< AccProjectorPlan > projectorPlans;
	AccPtr<XFLOAT> allWeights, Fimg_, trans_xyz, corr_img, d2c_scratch;
	size_t d2c_per_class = 0;
	unsigned long translation_num = 0, image_size = 0;
	unsigned long weightsPerPart = 0;
	size_t allWeights_size = 0;
	XFLOAT seed = 0;
	std::vector<size_t> classPos;      // offset of each class in allWeights
	std::vector<char> pending;         // class coarse kernel not yet issued (GEMM candidate)
	std::vector<int> hashSlot;         // per class: index into the block's hash array
	bool gemmCapable = false;
	bool usedGemm = false;             // at least one class scored by the batched GEMM
	bool usedV3 = false;               // at least one class scored by the production kernel

	Member(AccPtrFactory &ptrFactory, unsigned long part_id_sorted, long int part_id, unsigned nr_images, bool is_tomo,
			int nr_classes, CudaCustomAllocator *allocator):
		part_id_sorted(part_id_sorted), part_id(part_id),
		op(nr_images, part_id, is_tomo),
		CoarsePassWeights(ptrFactory),
		FinePassWeights(ptrFactory),
		FinePassClassMasks(std::vector <IndexedDataArrayMask >(nr_classes, ptrFactory)),
		FineProjectionData(nr_classes),
		Mweight(ptrFactory.make<XFLOAT>()),
		projectorPlans(0, allocator),
		allWeights(ptrFactory.make<XFLOAT>((size_t)0)),
		Fimg_(ptrFactory.make<XFLOAT>((size_t)0)),
		trans_xyz(ptrFactory.make<XFLOAT>((size_t)0)),
		corr_img(ptrFactory.make<XFLOAT>((size_t)0)),
		d2c_scratch(ptrFactory.make<XFLOAT>((size_t)0)),
		classPos(nr_classes, 0), pending(nr_classes, 0), hashSlot(nr_classes, -1)
	{}

	// Coarse-only inputs: last consumer is the coarse scoring (stage B or the production kernel in stage A/B).
	void releaseCoarseInputs()
	{
		d2c_scratch.freeIfSet();
		Fimg_.freeIfSet();
		trans_xyz.freeIfSet();
		corr_img.freeIfSet();
	}
};

template <class MlClass>
inline AccProjectorKernel makeProjKernel(MlClass *accMLO, Member &m, int iclass)
{
	return AccProjectorKernel::makeKernel(
			accMLO->bundle->projectors[iclass],
			m.op.local_Minvsigma2.xdim,
			m.op.local_Minvsigma2.ydim,
			m.op.local_Minvsigma2.zdim,
			m.op.local_Minvsigma2.xdim-1);
}

// Cross-correlation scoring in this iteration (--firstiter_cc iteration 1, or --always_cc)
inline bool ccIteration(const MlOptimiser *b) { return (b->iter == 1 && b->do_firstiter_cc) || b->do_always_cc; }

// Production coarse kernel (exactly the call getAllSquaredDifferencesCoarse makes) for the listed classes.
template <class MlClass>
void runProductionCoarse(MlClass *accMLO, Member &m, const std::vector<int> &classes)
{
	SamplingParameters &sp = m.sp;
	OptimisationParamters &op = m.op;
	const size_t trans_x_offset = 0, trans_y_offset = m.translation_num, trans_z_offset = 2 * (size_t)m.translation_num;
	const size_t img_re_offset = 0, img_im_offset = m.image_size;
	accMLO->forkToClassStreams(sp.iclass_min, sp.iclass_max);
	for (int iclass : classes)
	{
		AccProjectorKernel projKernel = makeProjKernel(accMLO, m, iclass);
		runDiff2KernelCoarse(
				projKernel,
				&(~m.trans_xyz)[trans_x_offset],
				&(~m.trans_xyz)[trans_y_offset],
				&(~m.trans_xyz)[trans_z_offset],
				~m.corr_img,
				&(~m.Fimg_)[img_re_offset],
				&(~m.Fimg_)[img_im_offset],
				~m.projectorPlans[iclass*sp.nr_images + 0].eulers,
				&(~m.allWeights)[m.classPos[iclass]],
				(XFLOAT) op.local_sqrtXi2[0],
				m.projectorPlans[iclass*sp.nr_images + 0].orientation_num,
				m.translation_num,
				m.image_size,
				accMLO->classStreams[iclass],
				ccIteration(accMLO->baseMLO),   // do_CC (A9: CC iterations can reach the driver)
				accMLO->dataIs3D,
				m.d2c_scratch.getSize() ? ~m.d2c_scratch + m.d2c_per_class * (size_t)(iclass - sp.iclass_min) : nullptr);
		m.pending[iclass] = 0;
		m.usedV3 = true;
		stats().class_slices_v3++;
	}
	accMLO->joinFromClassStreams(sp.iclass_min, sp.iclass_max);
}

// ---------------------------------------------------------------- stage A
// Everything of accDoExpectationOneParticle up to (and including) the coarse preparation of
// getAllSquaredDifferencesCoarse, for one image, one body, ipass 0. Leaves the coarse kernel pending.
// Split in two so the block can admit (or defer) a member before its dense device buffers are allocated:
//   stageAPrepare: host-side work (FT/CTF, sampling, shifted images, projector plans) and the buffer sizes;
//   stageAAlloc:   the member's coarse device buffers, uploads and seeds.
template <class MlClass>
void stageAPrepare(MlClass *myInstance, Member &m, int thread_id, AccPtrFactory ptrFactory, size_t &stageBytes, int &stageAllocs)
{
	MlOptimiser *baseMLO = myInstance->baseMLO;
	MlClass *accMLO = myInstance;
	SamplingParameters &sp = m.sp;
	OptimisationParamters &op = m.op;
	const int ibody = 0;
	sp.nr_images = 1;
	if (baseMLO->mydata.is_3D)
		op.FstMulti.resize(sp.nr_images);

	sp.iclass_min = 0;
	sp.iclass_max = baseMLO->mymodel.nr_classes - 1;
	if (baseMLO->do_generate_seeds)
	{
		if (baseMLO->do_firstiter_cc && baseMLO->iter == 1)
		{
			sp.iclass_min = sp.iclass_max = 0;
		}
		else if ( (baseMLO->do_firstiter_cc && baseMLO->iter == 2) ||
				(!baseMLO->do_firstiter_cc && baseMLO->iter == 1))
		{
			long int idx = m.part_id_sorted - baseMLO->exp_my_first_part_id;
			if (idx >= baseMLO->exp_random_class_some_particles.size())
				REPORT_ERROR("BUG: expectationOneParticle idx>random_class_some_particles.size()");
			sp.iclass_min = sp.iclass_max = baseMLO->exp_random_class_some_particles[idx];
		}
	}

	for (long int iori = baseMLO->exp_my_first_part_id; iori <= baseMLO->exp_my_last_part_id; iori++)
	{
		if (iori == m.part_id_sorted) break;
		op.metadata_offset += 1;
	}

	ACC_STAGE(FT_CTF, getFourierTransformsAndCtfsStaged<MlClass>(m.part_id, op, sp, baseMLO, myInstance, ptrFactory, ibody));

	sp.itrans_min = 0;
	sp.itrans_max = baseMLO->sampling.NrTranslationalSamplings() - 1;
	sp.idir_min = sp.ipsi_min = 0;
	sp.idir_max = baseMLO->sampling.NrDirections(0, &op.pointer_dir_nonzeroprior) - 1;
	sp.ipsi_max = baseMLO->sampling.NrPsiSamplings(0, &op.pointer_psi_nonzeroprior ) - 1;

	op.significant_weight = -1.;

	// ---- ipass 0 setup (as in accDoExpectationOneParticle)
#ifdef TIMING
	if (thread_id == 0)
		baseMLO->timer.tic(baseMLO->TIMING_ESP_DIFF2_B);
#endif
	sp.current_oversampling = 0;
	sp.nr_dir = baseMLO->sampling.NrDirections(0, &op.pointer_dir_nonzeroprior);
	sp.nr_psi = baseMLO->sampling.NrPsiSamplings(0, &op.pointer_psi_nonzeroprior);
	sp.nr_trans = baseMLO->sampling.NrTranslationalSamplings();
	sp.nr_oversampled_rot = baseMLO->sampling.oversamplingFactorOrientations(sp.current_oversampling);
	sp.nr_oversampled_trans = baseMLO->sampling.oversamplingFactorTranslations(sp.current_oversampling);
#ifdef TIMING
	if (thread_id == 0)
		baseMLO->timer.toc(baseMLO->TIMING_ESP_DIFF2_B);
#endif
	op.min_diff2 = 0.;

	m.weightsPerPart = baseMLO->mymodel.nr_classes * sp.nr_dir * sp.nr_psi * sp.nr_trans * sp.nr_oversampled_rot * sp.nr_oversampled_trans;
	op.Mweight.resizeNoCp(1,1,1, m.weightsPerPart);

	acc_stage_timer::Scope _acc_stage_scope(acc_stage_timer::D2_COARSE);
	// ---- getAllSquaredDifferencesCoarse, up to the kernel
#ifdef TIMING
	if (op.part_id == baseMLO->exp_my_first_part_id)
		baseMLO->timer.tic(baseMLO->TIMING_ESP_DIFF1);
#endif
	CUSTOM_ALLOCATOR_REGION_NAME("DIFF_COARSE");

	std::vector<MultidimArray<Complex > > dummy;
	std::vector<std::vector<MultidimArray<Complex > > > dummy2;
	MultidimArray<RFLOAT> dummyRF;
	baseMLO->precalculateShiftedImagesCtfsAndInvSigma2s(false, false, op.part_id, sp.current_oversampling, op.metadata_offset,
			sp.itrans_min, sp.itrans_max, op.Fimg, dummy, op.Fctf, op.old_offset, dummy2, dummy2,
			op.local_Fctf, op.local_sqrtXi2, op.local_Minvsigma2, op.FstMulti, dummyRF);

	int optics_group = baseMLO->mydata.getOpticsGroup(op.part_id);

	if (accMLO->generateProjectionPlanOnTheFly)
	{
		m.projectorPlans.resize(baseMLO->mymodel.nr_classes * sp.nr_images, (CudaCustomAllocator *)accMLO->getAllocator());
		for (unsigned long iclass = sp.iclass_min; iclass <= sp.iclass_max; iclass++)
		{
			if (baseMLO->mymodel.pdf_class[iclass] > 0.)
			{
				for (unsigned long img_id = 0; img_id < sp.nr_images; img_id++)
				{
					Matrix2D<RFLOAT> MBL, MBR;
					Matrix2D<RFLOAT> mag;
					mag.initIdentity(3);
					mag = baseMLO->mydata.obsModel.applyAnisoMag(mag, optics_group);
					mag = baseMLO->mydata.obsModel.applyScaleDifference(mag, optics_group, baseMLO->mymodel.ori_size, baseMLO->mymodel.pixel_size);
					if (!mag.isIdentity())
					{
						if (MBL.mdimx == 3 && MBL.mdimx ==3) MBL = mag * MBL;
						else MBL = mag;
					}
					m.projectorPlans[iclass*sp.nr_images + img_id].setup(
							baseMLO->sampling,
							op.directions_prior,
							op.psi_prior,
							op.pointer_dir_nonzeroprior,
							op.pointer_psi_nonzeroprior,
							NULL, //Mcoarse_significant
							baseMLO->mymodel.pdf_class,
							baseMLO->mymodel.pdf_direction,
							sp.nr_dir,
							sp.nr_psi,
							sp.idir_min,
							sp.idir_max,
							sp.ipsi_min,
							sp.ipsi_max,
							sp.itrans_min,
							sp.itrans_max,
							0, //current_oversampling
							1, //nr_oversampled_rot
							iclass,
							true, //coarse
							!IS_NOT_INV,
							baseMLO->do_skip_align,
							baseMLO->do_skip_rotate,
							baseMLO->mymodel.orientational_prior_mode,
							MBL,
							MBR
							);
				}
			}
		}
	}
	else
		m.projectorPlans = accMLO->bundle->coarseProjectionPlans;

	m.allWeights_size = 0;
	for (int exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
		m.allWeights_size += m.projectorPlans[exp_iclass*sp.nr_images + 0].orientation_num * sp.nr_trans*sp.nr_oversampled_trans;

	m.translation_num = (sp.itrans_max - sp.itrans_min + 1) * sp.nr_oversampled_trans;
	m.image_size = op.local_Minvsigma2.nzyxdim;
	if (!accMLO->dataIs3D && d2c_tiled::impl() > 0)
		m.d2c_per_class = d2c_tiled::scratchFloats(m.translation_num, m.image_size);   // 16 B-aligned per-class stride (I57)

	// device bytes stageAAlloc will take from the allocator (Mweight, allWeights, Fimg_, trans_xyz, corr_img, scratch)
	stageBytes = sizeof(XFLOAT) * ((size_t)m.weightsPerPart + m.allWeights_size + 2 * (size_t)m.image_size + 3 * (size_t)m.translation_num +
			(size_t)m.image_size + m.d2c_per_class * (size_t)(sp.iclass_max - sp.iclass_min + 1));
	stageAllocs = 6;
}

template <class MlClass>
void stageAAlloc(MlClass *myInstance, Member &m, int thread_id)
{
	MlOptimiser *baseMLO = myInstance->baseMLO;
	MlClass *accMLO = myInstance;
	SamplingParameters &sp = m.sp;
	OptimisationParamters &op = m.op;
	acc_stage_timer::Scope _acc_stage_scope(acc_stage_timer::D2_COARSE);

	m.Mweight.setSize(m.weightsPerPart);
	m.Mweight.setHostPtr(op.Mweight.data);
	m.Mweight.deviceAlloc();
	deviceInitValue<XFLOAT>(m.Mweight, std::numeric_limits<XFLOAT>::lowest());

	int optics_group = baseMLO->mydata.getOpticsGroup(op.part_id);
	long int group_id = baseMLO->mydata.getGroupId(op.part_id);
	RFLOAT my_pixel_size = baseMLO->mydata.getImagePixelSize(op.part_id);

	m.allWeights.setSize(m.allWeights_size);
	m.allWeights.accAlloc();
	deviceInitValue<XFLOAT>(m.allWeights, 0);

	const unsigned long translation_num = m.translation_num, image_size = m.image_size;

	size_t trans_x_offset = 0*(size_t)translation_num;
	size_t trans_y_offset = 1*(size_t)translation_num;
	size_t trans_z_offset = 2*(size_t)translation_num;
	size_t img_re_offset = 0*(size_t)image_size;
	size_t img_im_offset = 1*(size_t)image_size;

	m.Fimg_.setSize((size_t)image_size*2);
	m.trans_xyz.setSize((size_t)translation_num*3);
	m.corr_img.setSize((size_t)image_size);
	m.Fimg_.allAlloc();
	m.trans_xyz.allAlloc();
	m.corr_img.allAlloc();

	if (m.d2c_per_class > 0)
	{
		m.d2c_scratch.setSize(m.d2c_per_class * (size_t)(sp.iclass_max - sp.iclass_min + 1));
		m.d2c_scratch.deviceAlloc();
	}

	{
		const unsigned long img_id = 0;
		std::vector<RFLOAT> oversampled_translations_x, oversampled_translations_y, oversampled_translations_z;
		for (long int itrans = 0; itrans < translation_num; itrans++)
		{
			baseMLO->sampling.getTranslationsInPixel(itrans, 0, my_pixel_size, oversampled_translations_x,
					oversampled_translations_y, oversampled_translations_z,
					(baseMLO->do_helical_refine) && (! baseMLO->ignore_helical_symmetry));

			RFLOAT xshift = 0., yshift = 0., zshift = 0.;
			xshift = oversampled_translations_x[0];
			yshift = oversampled_translations_y[0];
			if (accMLO->shiftsIs3D)
				zshift = oversampled_translations_z[0];

			m.trans_xyz[trans_x_offset+itrans] = -2 * PI * xshift / (double)baseMLO->image_full_size[optics_group];
			m.trans_xyz[trans_y_offset+itrans] = -2 * PI * yshift / (double)baseMLO->image_full_size[optics_group];
			m.trans_xyz[trans_z_offset+itrans] = -2 * PI * zshift / (double)baseMLO->image_full_size[optics_group];
		}

		XFLOAT scale_correction = baseMLO->do_scale_correction ? baseMLO->mymodel.scale_correction[group_id] : 1;

		int exp_current_image_size = (baseMLO->strict_highres_exp > 0.|| baseMLO->adaptive_oversampling > 0) ?
				baseMLO->image_coarse_size[optics_group] : baseMLO->image_current_size[optics_group];
		// H7-S10: device-built Fimg_/corr_img when s10minv != NULL (same factory stream as the particle's device data);
		// host arrays only for the fallback or the check mode
		XFLOAT *s10minv = h7s10PassMinv(accMLO, op, m.Fimg_, image_size, exp_current_image_size, optics_group);
		const bool s10host = (s10minv == NULL) || h7s10::checking();
		if (s10host)
			h7s10EnsureHost(op);
		MultidimArray<Complex > Fimg;
		if (s10host)
			windowFourierTransform(op.Fimg[img_id], Fimg, exp_current_image_size);

		for (unsigned long i = 0; s10host && i < image_size; i ++)
		{
			XFLOAT pixel_correction = 1.0/scale_correction;
			if (baseMLO->do_ctf_correction && fabs(op.local_Fctf[img_id].data[i]) > 1e-8)
			{
				if (baseMLO->refs_are_ctf_corrected)
				{
					pixel_correction /= op.local_Fctf[img_id].data[i];
				}
			}
			m.Fimg_[img_re_offset+i] = Fimg.data[i].real * pixel_correction;
			m.Fimg_[img_im_offset+i] = Fimg.data[i].imag * pixel_correction;
		}

		m.trans_xyz.cpToDevice();
		if (s10host)
			buildCorrImage(baseMLO,op,m.corr_img,img_id,group_id);
		if (s10minv != NULL)
			h7s10PassLaunch(baseMLO, accMLO, op, s10minv, m.Fimg_, m.corr_img, image_size, exp_current_image_size,
					group_id, scale_correction);
		else
		{
			m.Fimg_.cpToDevice();
			m.corr_img.cpToDevice();
		}

		// seed: Xi2/2; none for CC (production: "do_CC does not seed Xi2 in the input allWeights")
		if (ccIteration(baseMLO))
			m.seed = (XFLOAT)0;
		else
		{
			m.seed = (XFLOAT) (op.highres_Xi2_img[img_id] / 2.);
			AccUtilities::add<XFLOAT>(
				BLOCK_SIZE,
				m.allWeights.getStream(),
				(XFLOAT*)~m.allWeights,
				m.seed,
				m.allWeights.getSize()
			);
		}
	}

	// class offsets and pending coarse kernels
	std::vector<int> classes;
	for (unsigned long iclass = sp.iclass_min, allWeights_pos=0; iclass <= sp.iclass_max; iclass++)
	{
		m.classPos[iclass] = allWeights_pos;
		if (m.projectorPlans[iclass*sp.nr_images + 0].orientation_num > 0)
		{
			m.pending[iclass] = 1;
			classes.push_back((int)iclass);
			allWeights_pos += m.projectorPlans[iclass*sp.nr_images + 0].orientation_num*translation_num;
		}
	}
	stats().members_total++;
	if (classes.size() > 1)
		stats().members_multiclass++;

	m.gemmCapable = m.d2c_scratch.getSize() > 0 && d2c_tiled::impl() == 1 && !d2c_tiled::dbgMode() && !d2c_tiled::checkMode();
	for (int iclass : classes)
		if (makeProjKernel(accMLO, m, iclass).mdlZ == 0)
			m.gemmCapable = false;
	if (!m.gemmCapable)
	{
		stats().fb_ineligible++;
		runProductionCoarse(accMLO, m, classes);
	}
}

// Diagnostics (RELION_A2_DUMP_DIR): write one batched coarse diff2 class slice to disk (synchronous).
static std::atomic<int> g_dump_count{0};
inline void dumpSlice(int iter, long part_id, int c, const XFLOAT *d_out, size_t n, cudaStream_t st)
{
	if (g_dump_count.fetch_add(1) >= dumpMax()) return;
	std::vector<XFLOAT> h(n);
	HANDLE_ERROR(cudaMemcpyAsync(h.data(), d_out, n * sizeof(XFLOAT), cudaMemcpyDeviceToHost, st));
	HANDLE_ERROR(cudaStreamSynchronize(st));
	char fn[1024];
	std::snprintf(fn, sizeof(fn), "%s/it%03d_p%07ld_c%02d.f32", dumpDir(), iter, part_id, c);
	FILE *f = std::fopen(fn, "wb");
	if (f) { std::fwrite(h.data(), sizeof(XFLOAT), n, f); std::fclose(f); }
	else std::fprintf(stderr, "A2: WARNING cannot write %s\n", fn);
}

// ---------------------------------------------------------------- stage B
template <class MlClass>
void stageB(MlClass *accMLO, std::vector<std::unique_ptr<Member>> &M, AccPtrFactory ptrFactory)
{
	MlOptimiser *baseMLO = accMLO->baseMLO;
	const int nr_classes = baseMLO->mymodel.nr_classes;
	cudaStream_t st = cudaStreamPerThread;

	// 1. hash each distinct Euler buffer once (order-independent 64-bit hash, one sync for the block)
	std::vector<const XFLOAT *> ptrs;
	std::vector<size_t> sizes;
	for (auto &mp : M)
	{
		Member &m = *mp;
		if (!m.gemmCapable) continue;
		for (int c = 0; c < nr_classes; c++)
		{
			if (!m.pending[c]) continue;
			AccProjectorPlan &pl = m.projectorPlans[c * m.sp.nr_images + 0];
			const XFLOAT *p = ~pl.eulers;
			size_t k = 0;
			for (; k < ptrs.size(); k++) if (ptrs[k] == p) break;
			if (k == ptrs.size()) { ptrs.push_back(p); sizes.push_back(pl.orientation_num * 9); }
			m.hashSlot[c] = (int)k;
		}
	}
	if (ptrs.empty()) return;
	AccPtr<unsigned long long> hashes = ptrFactory.make<unsigned long long>(ptrs.size());
	hashes.allAlloc();
	HANDLE_ERROR(cudaMemsetAsync(~hashes, 0, ptrs.size() * sizeof(unsigned long long), st));
	for (size_t k = 0; k < ptrs.size(); k++)
		hash_kernel<<<64, 256, 0, st>>>(ptrs[k], sizes[k], &(~hashes)[k]);
	LAUNCH_HANDLE_ERROR(cudaGetLastError());
	hashes.cpToHost();
	hashes.streamSync();

	ThreadState *ts = threadState(accMLO);

	for (int c = 0; c < nr_classes; c++)
	{
		std::vector<Member *> group, fallback;
		for (auto &mp : M)
			if (mp->gemmCapable && mp->pending[c])
				group.push_back(mp.get());
		if (group.empty()) continue;

		// 2. one key per group (first member); members that differ use the production kernel
		auto keyOf = [&](Member &m) {
			ProjKey k;
			AccProjectorKernel pk = makeProjKernel(accMLO, m, c);
			k.O = (long)m.projectorPlans[c * m.sp.nr_images + 0].orientation_num;
			k.P = (long)m.image_size;
			k.imgX = pk.imgX; k.imgY = pk.imgY; k.maxR = pk.maxR; k.maxR2_padded = pk.maxR2_padded;
			std::memcpy(&k.padBits, &pk.padding_factor, sizeof(k.padBits));
			k.hash = hashes[m.hashSlot[c]];
			return k;
		};
		const ProjKey key = keyOf(*group[0]);
		std::vector<Member *> batch;
		for (Member *m : group)
		{
			if (keyOf(*m) == key && m->translation_num == group[0]->translation_num)
				batch.push_back(m);
			else
			{
				stats().fb_mismatch++;
				fallback.push_back(m);
			}
		}

		const int B = (int)batch.size();
		const long O = key.O, P = key.P, T = (long)group[0]->translation_num;
		const size_t N = (size_t)T * B;
		bool ok = B >= std::max(1, minGroup());
		if (!ok) stats().fb_small_group += batch.size();
		if (ok && !geometryOk(O, P, (long)N))
		{
			ok = false;
			stats().fb_geometry += batch.size();
			char msg[200];
			std::snprintf(msg, sizeof(msg), "unsupported batched geometry (O=%ld P=%ld N=%zu exceeds 32-bit cuBLAS/index limits); using the production coarse kernel", O, P, N);
			logOnce(g_log_geom, msg);
		}
		ProjEntry *pe = nullptr;
		if (ok && ts->failed) { ok = false; stats().fb_cublas += batch.size(); }
		if (ok)
		{
			pe = getProj(accMLO, c, nr_classes, key, ~group[0]->projectorPlans[c * group[0]->sp.nr_images + 0].eulers,
					makeProjKernel(accMLO, *group[0], c));
			if (pe == nullptr) { ok = false; stats().fb_no_proj += batch.size(); }
		}

		Workspace ws;
		if (ok)
		{
			// A9: CC batches use their own combine, no rescoring, FP32 unless RELION_A9_CC_TF32=1
			const bool cc = ccIteration(baseMLO);
			const bool rescore = rescoreOn() != 0 && !cc;
			const int cap = rescoreCap();
			// A0: TF32 cross term needs the exact rescoring window; speed policy on the previous TF32 batch (see ThreadState)
			int tf = cc ? (a9CcTf32() ? 1 : 0) : ((rescore && a0Tf32() && B <= kA0MaxB) ? 1 : 0);
			if (tf && rescore)
			{
				if (ts->a0_pendingB > 0)
				{
					HANDLE_ERROR(cudaEventSynchronize(ts->a0_ev));
					int ovf = 0;
					for (int b = 0; b < ts->a0_pendingB; b++) ovf += ts->a0_hcnt[b] > (unsigned int)ts->a0_pendingCap;
					ts->a0_pendingB = 0;
					if (ovf >= 2) { ts->a0_fp32Left = a0FallbackBatches(); stats().a0_overflow_switches++; }
				}
				if (ts->a0_fp32Left > 0) { ts->a0_fp32Left--; tf = 0; stats().a0_fp32_policy++; }
				else if (ts->a0_hcnt == nullptr &&
				         (cudaMallocHost((void **)&ts->a0_hcnt, kA0MaxB * sizeof(unsigned int)) != cudaSuccess ||
				          cudaEventCreateWithFlags(&ts->a0_ev, cudaEventDisableTiming) != cudaSuccess))
				{
					ts->a0_hcnt = nullptr; tf = 0;   // no policy state: FP32 path
					cudaGetLastError();
				}
			}
			auto al = [](size_t floats) { return ((floats + 63) / 64) * 64; };   // 256-byte aligned sub-buffers
			const long Pk = pe->Pk;   // compact K (slice 2a); Pk == P without compaction
			const size_t f_rhs = al(2 * (size_t)Pk * N), f_w = al((size_t)Pk * B), f_X = al(N * O), f_R = al((size_t)B * O), f_I = al(N);
			const size_t f_u = rescore ? al(B) : 0, f_c = rescore ? al(B) : 0, f_l = rescore ? al((size_t)B * cap) : 0;
			if (!ws.get(accMLO->allocator, (f_rhs + f_w + f_X + f_R + f_I + f_u + f_c + f_l) * sizeof(XFLOAT), keepFreeBytes() / 4, st))
			{
				ok = false;
				stats().fb_workspace += batch.size();
				logOnce(g_log_ws, "batch workspace allocation failed; using the production coarse kernel for that block");
			}
			else
			{
				XFLOAT *base = ws.ptr<XFLOAT>();
				float2 *d_rhs = reinterpret_cast<float2 *>(base);
				XFLOAT *d_w = base + f_rhs;
				XFLOAT *d_X = d_w + f_w;
				XFLOAT *d_R = d_X + f_X;
				XFLOAT *d_I = d_R + f_R;
				unsigned int *d_u = rescore ? reinterpret_cast<unsigned int *>(d_I + f_I) : nullptr;
				unsigned int *d_cnt = rescore ? d_u + f_u : nullptr;
				unsigned int *d_list = rescore ? d_cnt + f_c : nullptr;
				for (int b = 0; b < B; b++)
				{
					Member &m = *batch[b];
					AccProjectorKernel pk = makeProjKernel(accMLO, m, c);
					XFLOAT *scr = ~m.d2c_scratch + m.d2c_per_class * (size_t)(c - m.sp.iclass_min);
					d2c_tiled::prepare(scr, &(~m.trans_xyz)[0], &(~m.trans_xyz)[m.translation_num],
							&(~m.Fimg_)[0], &(~m.Fimg_)[m.image_size], ~m.corr_img, (int)T, (int)P, pk, st, false);
					const float2 *img_t = reinterpret_cast<const float2 *>(scr);
					const XFLOAT *fp = scr + 2 * (size_t)T * P + 2 * (size_t)P;
					build_rhs_kernel<<<(unsigned)((Pk + 127) / 128), 128, 0, st>>>(img_t, fp, pe->idx, d_rhs, d_w, (int)T, (int)Pk, b);
					if (!cc)
						image_norm_kernel<<<T, 256, 0, st>>>(img_t, d_I, (int)T, (int)P, b);
				}
				LAUNCH_HANDLE_ERROR(cudaGetLastError());
				// A7 slice 1: same two GEMMs; a shape-tuned cuBLASLt kernel with bitwise-identical output may replace
				// CUBLAS_GEMM_DEFAULT (a7_lt.cuh). Scratch for the one tuning call per shape comes from the pool.
				const a7::Key k1{(int)N, (int)O, (int)(2 * Pk), (int)(2 * Pk), (int)(2 * Pk), (int)N};
				const a7::Key k2{B, (int)O, (int)Pk, (int)Pk, (int)Pk, B};
				const size_t a7ws = (size_t)4 << 20;   // the handle's workspace (threadState), same stream
				auto a7gemm = [&](const a7::Key &k, const float *A, const float *Bm, float *C) {
					a7::Entry *en = nullptr, *ex = nullptr;
					const a7::Plan p = ts->lt == nullptr ? a7::Plan::Default : a7::plan(k, en, ex);
					switch (p)
					{
					case a7::Plan::Lt:
						return a7::gemmLt(ts->h, ts->lt, en, k, A, Bm, C, ts->ws->getPtr(), a7ws, st);
					case a7::Plan::Tune:
					case a7::Plan::Verify:
					{
						CudaCustomAllocator::Alloc *scr = ts->allocator->tryAlloc(((size_t)k.ldc * k.n + 1) * sizeof(float), keepFreeBytes());
						float *sp = scr ? reinterpret_cast<float *>(scr->getPtr()) : nullptr;
						cublasStatus_t s = (p == a7::Plan::Tune) ?
								a7::gemmTune(ts->h, ts->lt, en, ex, k, A, Bm, C, ts->ws->getPtr(), a7ws, st, sp) :
								a7::gemmVerify(ts->h, ts->lt, en, ex, k, A, Bm, C, ts->ws->getPtr(), a7ws, st, sp);
						if (scr) ts->allocator->free(scr);
						return s;
					}
					default:
						a7::reg().callsDef += (ts->lt != nullptr);
						return a7::gemmDefault(ts->h, k, A, Bm, C);
					}
				};
				cublasStatus_t s1;
				if (tf)
				{
					const float one = 1.f, zero = 0.f;
					s1 = cublasGemmEx(ts->h, CUBLAS_OP_T, CUBLAS_OP_N, k1.m, k1.n, k1.k, &one, d_rhs, CUDA_R_32F, k1.lda,
							pe->proj, CUDA_R_32F, k1.ldb, &zero, d_X, CUDA_R_32F, k1.ldc, CUBLAS_COMPUTE_32F_FAST_TF32, CUBLAS_GEMM_DEFAULT);
					stats().a0_tf32_gemms++;
				}
				else
					s1 = a7gemm(k1, reinterpret_cast<const float *>(d_rhs), reinterpret_cast<const float *>(pe->proj), d_X);
				cublasStatus_t s2 = (s1 == CUBLAS_STATUS_SUCCESS) ? a7gemm(k2, d_w, pe->q, d_R) : s1;
				if (s1 != CUBLAS_STATUS_SUCCESS || s2 != CUBLAS_STATUS_SUCCESS)
				{
					ok = false;   // allWeights still hold the seeds: the production kernel below gives the exact v3 result
					stats().fb_cublas += batch.size();
					logOnce(g_log_cublas, "cublasGemmEx failed; using the production coarse kernel for that block");
				}
				else
				{
					const size_t OT = (size_t)O * T;
					const unsigned grid = (unsigned)((OT + 255) / 256);
					if (rescore)
					{
						HANDLE_ERROR(cudaMemsetAsync(d_u, 0xff, sizeof(unsigned int) * B, st));
						HANDLE_ERROR(cudaMemsetAsync(d_cnt, 0, sizeof(unsigned int) * B, st));
					}
					for (int b = 0; b < B; b++)
					{
						Member &m = *batch[b];
						XFLOAT *out = &(~m.allWeights)[m.classPos[c]];
						if (cc)
							combine_cc_kernel<<<grid, 256, 0, st>>>(d_X, d_R, out, (int)O, (int)T, B, b, (XFLOAT)D2C_BLOCK_SIZE_REF3D);
						else
							combine_kernel<<<grid, 256, 0, st>>>(d_X, d_R, d_I, out, (int)O, (int)T, B, b, (int)P, m.seed, d_u, tf);
						static const bool margin_capture = std::getenv("RELION_I50_CAPTURE") != nullptr;
						i07::Capture scores = margin_capture && tf && rescore && nr_classes == 1 && sizeof(unsigned long) == 8
							? i07::Capture(true, m.part_id, baseMLO->iter, baseMLO->mydata.getRandomSubset(m.part_id))
							: i07::Capture();
						if (scores)
						{
							scores.device("i50-tf32.f32", out, OT, st);
							scores.device("i50-r.f32", d_R, (size_t)O * B, st);
							scores.device("i50-i.f32", d_I + b*T, T, st);
							scores.device("i50-upper.u32", d_u + b, 1, st);
							auto &plan = m.projectorPlans[c * m.sp.nr_images];
							scores.device("i50-orient.u64", ~plan.iorientclasses, O, st);
							std::ostringstream metadata;
							metadata << std::setprecision(17) << O << ' ' << T << ' ' << P << ' ' << B << ' ' << b
									 << ' ' << m.seed << ' ' << std::max(rescoreWindow(), a0Window());
							const auto text = metadata.str();
							scores.host("i50-geometry", text.data(), text.size());
						}
						if (rescore)
						{
							const XFLOAT *scr = ~m.d2c_scratch + m.d2c_per_class * (size_t)(c - m.sp.iclass_min);
							const float2 *img_t = reinterpret_cast<const float2 *>(scr);
							const XFLOAT *fp = scr + 2 * (size_t)T * P + 2 * (size_t)P;
							rescore_select_kernel<<<grid, 256, 0, st>>>(d_R, d_I, out, (int)O, (int)T, B, b, (int)P, m.seed,
									tf ? std::max(rescoreWindow(), a0Window()) : rescoreWindow(), d_u, d_cnt, d_list, cap, ts->dstats, tf);
							rescore_kernel<<<128, 256, 0, st>>>(pe->proj, pe->kmap, (int)Pk, img_t, fp, out, (int)O, (int)T, (int)P, b, m.seed,
									d_cnt, d_list, cap, ts->dstats);
						if (scores)
						{
							// Whole-slice direct form, using the identical projections and
							// prepared image. Never touch the production scores or counters.
							Workspace probe;
							const size_t align2 = (OT + 1) & ~size_t(1);
							const size_t count2 = (size_t(B) + 1) & ~size_t(1);
							if (!probe.get(ts->allocator,
									align2*sizeof(XFLOAT) + count2*sizeof(unsigned int) + 4*sizeof(unsigned long long), 0, st))
								REPORT_ERROR("I50 cannot allocate whole-slice diagnostic output");
							auto *exact = probe.ptr<XFLOAT>();
							auto *all_count = reinterpret_cast<unsigned int *>(exact + align2);
							auto *probe_stats = reinterpret_cast<unsigned long long *>(all_count + count2);
							HANDLE_ERROR(cudaMemsetAsync(all_count, 0xff, sizeof(unsigned int) * B, st));
							HANDLE_ERROR(cudaMemsetAsync(probe_stats, 0, 4 * sizeof(unsigned long long), st));
							rescore_kernel<<<128, 256, 0, st>>>(pe->proj, pe->kmap, (int)Pk, img_t, fp, exact,
									(int)O, (int)T, (int)P, b, m.seed, all_count, nullptr, cap, probe_stats);
							LAUNCH_HANDLE_ERROR(cudaGetLastError());
							scores.device("i50-exact.f32", exact, OT, st);
						}
						}
						if (dumpDir())
							dumpSlice(baseMLO->iter, m.part_id, c, out, (size_t)O * T, st);
						m.pending[c] = 0;
						m.usedGemm = true;
					}
					if (cc)
					{
						stats().a9_cc_groups++;
						if (tf) stats().a9_cc_tf32++;
					}
					if (tf && rescore)
					{
						HANDLE_ERROR(cudaMemcpyAsync(ts->a0_hcnt, d_cnt, sizeof(unsigned int) * B, cudaMemcpyDeviceToHost, st));
						HANDLE_ERROR(cudaEventRecord(ts->a0_ev, st));
						ts->a0_pendingB = B;
						ts->a0_pendingCap = cap;
					}
					LAUNCH_HANDLE_ERROR(cudaGetLastError());
					stats().groups++;
					stats().gemm_calls += 2;
					stats().class_slices_gemm += B;
				}
			}
		}
		if (!ok)
			for (Member *m : batch) fallback.push_back(m);
		for (Member *m : fallback)
			runProductionCoarse(accMLO, *m, std::vector<int>(1, c));
	}
}

// ---------------------------------------------------------------- stage C
// Remainder of getAllSquaredDifferencesCoarse (map + min) and of accDoExpectationOneParticle (unchanged). Coarse
// buffers are released right after their last consumer, as in production (allWeights after the min, the device
// Mweight after the coarse weight conversion).
template <class MlClass>
void stageC(MlClass *myInstance, Member &m, int thread_id, AccPtrFactory ptrFactory)
{
	MlOptimiser *baseMLO = myInstance->baseMLO;
	MlClass *accMLO = myInstance;
	SamplingParameters &sp = m.sp;
	OptimisationParamters &op = m.op;
	const int ibody = 0;
	{
		acc_stage_timer::Scope _acc_stage_scope(acc_stage_timer::D2_COARSE);
		accMLO->forkToClassStreams(sp.iclass_min, sp.iclass_max);
		for (unsigned long iclass = sp.iclass_min; iclass <= sp.iclass_max; iclass++)
		{
			if (m.projectorPlans[iclass*sp.nr_images + 0].orientation_num > 0)
				mapAllWeightsToMweights(
						~m.projectorPlans[iclass*sp.nr_images + 0].iorientclasses,
						&(~m.allWeights)[m.classPos[iclass]],
						&(~m.Mweight)[0],
						m.projectorPlans[iclass*sp.nr_images + 0].orientation_num,
						m.translation_num,
						accMLO->classStreams[iclass]
						);
		}
		accMLO->joinFromClassStreams(sp.iclass_min, sp.iclass_max);
		AccUtilities::minToDevice<XFLOAT>(m.allWeights, &(accMLO->devScalars->min_c));
		cuda_kernel_set_min_diff2<<<1,1,0,cudaStreamPerThread>>>(&(accMLO->devScalars->min_c), &(accMLO->devScalars->min_diff2));
		m.allWeights.freeIfSet();
#ifdef TIMING
		if (op.part_id == baseMLO->exp_my_first_part_id)
			baseMLO->timer.toc(baseMLO->TIMING_ESP_DIFF1);
#endif
	}
	ACC_STAGE(W_COARSE, convertAllSquaredDifferencesToWeights<MlClass>(0, op, sp, baseMLO, myInstance, m.CoarsePassWeights, m.FinePassClassMasks, m.Mweight, ptrFactory, ibody));
	m.Mweight.freeDeviceIfSet();

	// ---- ipass 1 (verbatim)
	{
		const int ipass = 1;
#ifdef TIMING
		if (thread_id == 0)
			baseMLO->timer.tic(baseMLO->TIMING_ESP_DIFF2_B);
#endif
		sp.current_oversampling = baseMLO->adaptive_oversampling;
		sp.nr_dir = (baseMLO->do_skip_align || baseMLO->do_skip_rotate) ? 1 : baseMLO->sampling.NrDirections(0, &op.pointer_dir_nonzeroprior);
		sp.nr_psi = (baseMLO->do_skip_align || baseMLO->do_skip_rotate) ? 1 : baseMLO->sampling.NrPsiSamplings(0, &op.pointer_psi_nonzeroprior);
		sp.nr_trans = (baseMLO->do_skip_align) ? 1 : baseMLO->sampling.NrTranslationalSamplings();
		sp.nr_oversampled_rot = baseMLO->sampling.oversamplingFactorOrientations(sp.current_oversampling);
		sp.nr_oversampled_trans = baseMLO->sampling.oversamplingFactorTranslations(sp.current_oversampling);
#ifdef TIMING
		if (thread_id == 0)
			baseMLO->timer.toc(baseMLO->TIMING_ESP_DIFF2_B);
#endif
		op.min_diff2 = 0.;
#ifdef TIMING
		if (thread_id == 0)
			baseMLO->timer.tic(baseMLO->TIMING_ESP_DIFF2_D);
#endif
		m.FineProjectionData.orientationNumAllClasses = 0;
		for (int exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
		{
			if (exp_iclass > 0)
				m.FineProjectionData.class_idx[exp_iclass] = m.FineProjectionData.rots.size();
			m.FineProjectionData.class_entries[exp_iclass] = 0;
			m.FineProjectionData.orientationNumAllClasses += generateProjectionSetupFine(
					op,
					sp,
					baseMLO,
					exp_iclass,
					m.FineProjectionData);
		}
		size_t dataSize = m.FineProjectionData.orientationNumAllClasses*sp.nr_trans*sp.nr_oversampled_trans;
		m.FinePassWeights.setDataSize(dataSize);
		m.FinePassWeights.dual_alloc_all();
#ifdef TIMING
		if (thread_id == 0)
			baseMLO->timer.toc(baseMLO->TIMING_ESP_DIFF2_D);
#endif
		ACC_STAGE(D2_FINE, getAllSquaredDifferencesFine<MlClass>(ipass, op, sp, baseMLO, myInstance, m.FinePassWeights, m.FinePassClassMasks, m.FineProjectionData, ptrFactory, ibody));
		AccPtr<XFLOAT> Mweight = ptrFactory.make<XFLOAT>(); //DUMMY
		ACC_STAGE(W_FINE, convertAllSquaredDifferencesToWeights<MlClass>(ipass, op, sp, baseMLO, myInstance, m.FinePassWeights, m.FinePassClassMasks, Mweight, ptrFactory, ibody));
	}
#ifdef TIMING
	if (thread_id == 0)
		baseMLO->timer.tic(baseMLO->TIMING_ESP_DIFF2_E);
#endif
	sp.current_image_size = baseMLO->mymodel.current_size;
	AccPtrBundle bundleSWS(ptrFactory.makeBundle());
	bundleSWS.setSize(2*(m.FineProjectionData.orientationNumAllClasses)*sizeof(unsigned long));
	bundleSWS.allAlloc();
#ifdef TIMING
	if (thread_id == 0)
		baseMLO->timer.toc(baseMLO->TIMING_ESP_DIFF2_E);
#endif
	ACC_STAGE(STORE_WSUMS, storeWeightedSums<MlClass>(op, sp, baseMLO, myInstance, m.FinePassWeights, m.FineProjectionData, m.FinePassClassMasks, ptrFactory, ibody, bundleSWS));
	m.FinePassWeights.dual_free_all();
}

// Production per-particle call, exactly as the thread loop makes it.
template <class MlClass>
inline void productionParticle(MlClass *inst, size_t ipart, int thread_id)
{
	MlOptimiser *baseMLO = inst->baseMLO;
#ifdef TIMING
	if (thread_id == 0)
		baseMLO->timer.tic(baseMLO->TIMING_ESP_DIFF2_A);
#endif
	AccPtrFactory ptrFactory(inst->allocator, cudaStreamPerThread);
	accDoExpectationOneParticle<MlClass>(inst, baseMLO->exp_my_first_part_id + ipart, thread_id, ptrFactory);
}

// Whole-block eligibility (per-iteration conditions); per-member/per-class conditions are checked in stage A/B.
template <class MlClass>
inline bool blockEligible(MlClass *inst)
{
	MlOptimiser *b = inst->baseMLO;
	return (!ccIteration(b) || a9CcBatch()) && b->mymodel.nr_bodies == 1 && inst->refIs3D && !inst->dataIs3D && b->mymodel.data_dim == 2 &&
			b->mymodel.orientational_prior_mode == NOPRIOR && !b->mydata.is_tomo && !b->do_helical_refine &&
			!b->do_skip_align && !b->do_skip_rotate && !b->do_only_sample_tilt &&
			d2c_tiled::impl() == 1 && !d2c_tiled::dbgMode() && !d2c_tiled::checkMode();
}

template <class MlClass>
void doBlock(MlClass *inst, size_t first_ipart, size_t last_ipart, int thread_id)
{
	MlOptimiser *baseMLO = inst->baseMLO;
	// Same validation as accDoExpectationOneParticle, ahead of dispatch, so the outcome does not depend on whether a
	// particle lands in a staged block.
	if (baseMLO->adaptive_oversampling == 0 && (baseMLO->do_firstiter_cc || baseMLO->do_always_cc) )
		REPORT_ERROR("ERROR-SHWS23sep2022: GPU code will not work for maxCC without oversampling...");
	stats().blocks++;
	if (!blockEligible(inst))
	{
		for (size_t ipart = first_ipart; ipart <= last_ipart; ipart++)
			productionParticle(inst, ipart, thread_id);
		stats().particles_full_fallback += last_ipart - first_ipart + 1;
		return;
	}
	AccPtrFactory ptrFactory(inst->allocator, cudaStreamPerThread);
	std::unique_ptr<Member> carry;   // prepared member whose staging was not admitted into the previous sub-block
	size_t ipart = first_ipart;
	while (ipart <= last_ipart || carry)
	{
		std::vector<std::unique_ptr<Member>> M;
		// stage A with admission control: a member's dense coarse buffers are allocated only if the allocator can
		// serve them and keep RELION_A2_STAGE_KEEP_FREE_MB free; otherwise the sub-block is closed (scored and
		// released) and the member opens the next one. The first member of a sub-block is always admitted (it needs
		// exactly what the production path allocates for that particle).
		if (carry)
		{
			acc_stage_timer::Scope _acc_stage_total(acc_stage_timer::ONE_PARTICLE);
			stageAAlloc(inst, *carry, thread_id);
			M.push_back(std::move(carry));
		}
		while (ipart <= last_ipart && (int)M.size() < batchSize())
		{
			unsigned long part_id_sorted = baseMLO->exp_my_first_part_id + ipart;
			long int part_id = baseMLO->mydata.sorted_idx[part_id_sorted];
			const unsigned nr_images = baseMLO->mydata.numberOfImagesInParticle(part_id);
			if (nr_images != 1)
			{
				productionParticle(inst, ipart, thread_id);
				stats().particles_full_fallback++;
				ipart++;
				continue;
			}
			std::unique_ptr<Member> mp(new Member(ptrFactory, part_id_sorted, part_id, nr_images, baseMLO->mydata.is_tomo,
					baseMLO->mymodel.nr_classes, (CudaCustomAllocator *) inst->getAllocator()));
			size_t bytes = 0;
			int nallocs = 0;
			{
				acc_stage_timer::Scope _acc_stage_total(acc_stage_timer::ONE_PARTICLE);
				stageAPrepare(inst, *mp, thread_id, ptrFactory, bytes, nallocs);
			}
			ipart++;
			if (!M.empty() && !inst->allocator->canServe(bytes, nallocs, stageKeepFreeBytes()))
			{
				stats().admission_splits++;
				if (verbose())
					std::fprintf(stderr, "A2_ADMISSION split after %zu members (member needs %zu B in %d allocs, keep-free %zu B, allocator free %zu B)\n",
							M.size(), bytes, nallocs, stageKeepFreeBytes(), inst->allocator->getTotalFreeSpace());
				carry = std::move(mp);
				break;
			}
			{
				acc_stage_timer::Scope _acc_stage_total(acc_stage_timer::ONE_PARTICLE);
				stageAAlloc(inst, *mp, thread_id);
			}
			M.push_back(std::move(mp));
		}
		if (M.empty())
			continue;
		stats().subblocks++;
		// stage B
		{
			acc_stage_timer::Scope _acc_stage_scope(acc_stage_timer::D2_COARSE);
			stageB(inst, M, ptrFactory);
			for (auto &mp : M)
				mp->releaseCoarseInputs();
		}
		// stage C
		for (auto &mp : M)
		{
			if (mp->usedGemm && !mp->usedV3) stats().particles_batched++;
			else stats().particles_v3_in_block++;
			{
				acc_stage_timer::Scope _acc_stage_total(acc_stage_timer::ONE_PARTICLE);
				stageC(inst, *mp, thread_id, ptrFactory);
			}
			mp.reset();
		}
	}
}

} // namespace a2

#else // !A2_COMPILED: A2 compiled out (no cuBLAS / CUDA < 11.1 / DoublePrec_ACC); nothing to release

void MlDeviceBundle::a2ReleaseCache() {}
void MlOptimiserCuda::a2ReleaseThread() {}

#endif // A2_COMPILED

#endif
