#undef ALTCPU
#include <sys/time.h>
#include <stdio.h>
#include <time.h>
#include <math.h>
#include <ctime>
#include <vector>
#include <iostream>
#include <atomic>
#include "src/ml_optimiser.h"
#include <cuda_runtime.h>
#include <curand.h>
#include <curand_kernel.h>

#include "src/acc/acc_ptr.h"
#include "src/acc/acc_projector.h"
#include "src/acc/acc_backprojector.h"
#include "src/acc/acc_projector_plan.h"
#include "src/acc/cuda/cuda_benchmark_utils.h"
#include "src/acc/cuda/cuda_kernels/helper.cuh"
#include "src/acc/cuda/cuda_kernels/diff2.cuh"
#include "src/acc/cuda/cuda_kernels/wavg.cuh"
#include "src/acc/cuda/cuda_mem_utils.h"
#include "src/acc/cuda/cuda_fft.h"
#include "src/acc/data_types.h"
#include "src/complex.h"
#include "src/helix.h"
#include "src/error.h"
#include <fstream>
#include "src/parallel.h"
#include <signal.h>
#include <map>

#ifdef CUDA_FORCESTL
#include "src/acc/cuda/cuda_utils_stl.cuh"
#else
#include "src/acc/cuda/cuda_utils_cub.cuh"
#endif

#include "src/acc/utilities.h"
#include "src/acc/cuda/h8_group.h"

// H7-S8 diagnostic (RELION_H7_GPUPAD_US=N, default 0 = off): after every local-search particle, enqueue a kernel that
// occupies every SM for about N us on the per-thread stream (no host wait). Measures how much the particle loop's
// wall grows per microsecond of added exclusive GPU time, i.e. whether GPU time per particle is the critical path.
namespace h7pad {
__device__ __forceinline__ unsigned long long gtimer()
{
	unsigned long long t;
	asm volatile("mov.u64 %0, %%globaltimer;" : "=l"(t));
	return t;
}
__global__ void spinKernel(unsigned long long ns)
{
	const unsigned long long t0 = gtimer();
	while (gtimer() - t0 < ns) { }
}
inline int padUs()
{
	static const int v = [] { const char *e = getenv("RELION_H7_GPUPAD_US"); return e ? atoi(e) : 0; }();
	return v;
}
inline void pad(int device)
{
	static thread_local int grid = 0;
	if (grid == 0)
	{
		int sms = 0, thr = 0;
		HANDLE_ERROR(cudaDeviceGetAttribute(&sms, cudaDevAttrMultiProcessorCount, device));
		HANDLE_ERROR(cudaDeviceGetAttribute(&thr, cudaDevAttrMaxThreadsPerMultiProcessor, device));
		grid = sms * (thr / 256);
	}
	spinKernel<<<grid, 256, 0, cudaStreamPerThread>>>((unsigned long long) padUs() * 1000ull);
	LAUNCH_HANDLE_ERROR(cudaGetLastError());
}
}
#include "src/acc/utilities_impl.h"

#include "src/acc/acc_ml_optimiser.h"
#include "src/acc/cuda/cuda_ml_optimiser.h"
#include "src/acc/acc_helper_functions.h"
#include "src/acc/acc_ml_optimiser_impl.h"
#include "src/acc/cuda/a2_batch_driver.cuh"

// -------------------------------  Some explicit template instantiations
template __global__ void CudaKernels::cuda_kernel_translate2D<XFLOAT>(XFLOAT *,
    XFLOAT*, int, int, int, int, int);

template __global__ void CudaKernels::cuda_kernel_translate3D<XFLOAT>(XFLOAT *,
    XFLOAT *, int, int, int, int, int, int, int);

template __global__ void cuda_kernel_multi<XFLOAT>( XFLOAT *,
	XFLOAT *, XFLOAT, int);

template __global__ void CudaKernels::cuda_kernel_multi<XFLOAT>( XFLOAT *,
	XFLOAT, int);

template __global__ void cuda_kernel_multi<XFLOAT>( XFLOAT *, XFLOAT *,
	XFLOAT *, XFLOAT, int);

// ----------------------------------------------------------------------

// High-level CUDA objects

size_t MlDeviceBundle::checkFixedSizedObjects(int shares)
{
	int devCount;
	size_t BoxLimit;
	HANDLE_ERROR(cudaGetDeviceCount(&devCount));
	if(device_id >= devCount)
		CRITICAL(ERR_GPUID);

	HANDLE_ERROR(cudaSetDevice(device_id));

	size_t free(0), total(0);
	DEBUG_HANDLE_ERROR(cudaMemGetInfo( &free, &total ));
	float margin(1.05);
	BoxLimit = pow(free/(margin*2.5*sizeof(XFLOAT)*((float)shares)),(1/3.0)) / ((float) baseMLO->mymodel.padding_factor);
	//size_t BytesNeeded = ((float)shares)*margin*2.5*sizeof(XFLOAT)*pow((baseMLO->mymodel.ori_size*baseMLO->mymodel.padding_factor),3);

	return(BoxLimit);
}
void MlDeviceBundle::setupFixedSizedObjects()
{
	int devCount;
	HANDLE_ERROR(cudaGetDeviceCount(&devCount));
	if(device_id >= devCount)
	{
		//std::cerr << " using device_id=" << device_id << " (device no. " << device_id+1 << ") which is higher than the available number of devices=" << devCount << std::endl;
		CRITICAL(ERR_GPUID);
	}
	else
		HANDLE_ERROR(cudaSetDevice(device_id));

	//Can we pre-generate projector plan and corresponding euler matrices for all particles
	if (baseMLO->do_skip_align || baseMLO->do_skip_rotate || baseMLO->do_auto_refine || baseMLO->mymodel.orientational_prior_mode != NOPRIOR || baseMLO->mydata.is_tomo)
		generateProjectionPlanOnTheFly = true;
	else
		generateProjectionPlanOnTheFly = false;

    //std::cerr << "DEBUG: setting generateProjectionPlanOnTheFly = true;" << std::endl;
    //generateProjectionPlanOnTheFly = true;

	unsigned nr_proj = baseMLO->mymodel.PPref.size();
	unsigned nr_bproj = baseMLO->wsum_model.BPref.size();

	projectors.resize(nr_proj);
	backprojectors.resize(nr_bproj);

	/*======================================================
	              PROJECTOR AND BACKPROJECTOR
	======================================================*/

	for (int imodel = 0; imodel < nr_proj; imodel++)
	{
		projectors[imodel].setMdlDim(
				baseMLO->mymodel.PPref[imodel].data.xdim,
				baseMLO->mymodel.PPref[imodel].data.ydim,
				baseMLO->mymodel.PPref[imodel].data.zdim,
				baseMLO->mymodel.PPref[imodel].data.yinit,
				baseMLO->mymodel.PPref[imodel].data.zinit,
				baseMLO->mymodel.PPref[imodel].r_max,
				baseMLO->mymodel.PPref[imodel].padding_factor);

		projectors[imodel].initMdl(baseMLO->mymodel.PPref[imodel].data.data);

	}

	for (int imodel = 0; imodel < nr_bproj; imodel++)
	{
		backprojectors[imodel].setMdlDim(
				baseMLO->wsum_model.BPref[imodel].data.xdim,
				baseMLO->wsum_model.BPref[imodel].data.ydim,
				baseMLO->wsum_model.BPref[imodel].data.zdim,
				baseMLO->wsum_model.BPref[imodel].data.yinit,
				baseMLO->wsum_model.BPref[imodel].data.zinit,
				baseMLO->wsum_model.BPref[imodel].r_max,
				baseMLO->wsum_model.BPref[imodel].padding_factor);

		backprojectors[imodel].initMdl();
	}

	/*======================================================
	                    CUSTOM ALLOCATOR
	======================================================*/

	int memAlignmentSize;
	cudaDeviceGetAttribute ( &memAlignmentSize, cudaDevAttrTextureAlignment, device_id );
	allocator = new CudaCustomAllocator(0, memAlignmentSize);
}

void MlDeviceBundle::setupTunableSizedObjects(size_t allocationSize)
{
	unsigned nr_models = baseMLO->mymodel.nr_classes;
	int devCount;
	HANDLE_ERROR(cudaGetDeviceCount(&devCount));
	if(device_id >= devCount)
	{
		//std::cerr << " using device_id=" << device_id << " (device no. " << device_id+1 << ") which is higher than the available number of devices=" << devCount << std::endl;
		CRITICAL(ERR_GPUID);
	}
	else
		HANDLE_ERROR(cudaSetDevice(device_id));

	/*======================================================
	                    CUSTOM ALLOCATOR
	======================================================*/
#ifdef DEBUG_CUDA
	printf("DEBUG: Total GPU allocation size set to %zu MB on device id %d.\n", allocationSize / (1000*1000), device_id);
#endif
#ifndef CUDA_NO_CUSTOM_ALLOCATION
	allocator->resize(allocationSize);
#endif


	/*======================================================
	                    PROJECTION PLAN
	======================================================*/

	coarseProjectionPlans.resize(nr_models, allocator);

	for (int iclass = 0; iclass < nr_models; iclass++)
	{
		//If doing predefined projector plan at all and is this class significant
		if (!generateProjectionPlanOnTheFly && baseMLO->mymodel.pdf_class[iclass] > 0.)
		{
			std::vector<int> exp_pointer_dir_nonzeroprior;
			std::vector<int> exp_pointer_psi_nonzeroprior;
			std::vector<RFLOAT> exp_directions_prior;
			std::vector<RFLOAT> exp_psi_prior;

			long unsigned itrans_max = baseMLO->sampling.NrTranslationalSamplings() - 1;
			long unsigned nr_idir = baseMLO->sampling.NrDirections(0, &exp_pointer_dir_nonzeroprior);
			long unsigned nr_ipsi = baseMLO->sampling.NrPsiSamplings(0, &exp_pointer_psi_nonzeroprior );

			coarseProjectionPlans[iclass].setup(
					baseMLO->sampling,
					exp_directions_prior,
					exp_psi_prior,
					exp_pointer_dir_nonzeroprior,
					exp_pointer_psi_nonzeroprior,
					NULL, //Mcoarse_significant
					baseMLO->mymodel.pdf_class,
					baseMLO->mymodel.pdf_direction,
					nr_idir,
					nr_ipsi,
					0, //idir_min
					nr_idir - 1, //idir_max
					0, //ipsi_min
					nr_ipsi - 1, //ipsi_max
					0, //itrans_min
					itrans_max,
					0, //current_oversampling
					1, //nr_oversampled_rot
					iclass,
					true, //coarse
					!IS_NOT_INV,
					baseMLO->do_skip_align,
					baseMLO->do_skip_rotate,
					baseMLO->mymodel.orientational_prior_mode
					);
		}
	}
};

void MlOptimiserCuda::resetData()
{
	int devCount;
	HANDLE_ERROR(cudaGetDeviceCount(&devCount));
	if(device_id >= devCount)
	{
		//std::cerr << " using device_id=" << device_id << " (device no. " << device_id+1 << ") which is higher than the available number of devices=" << devCount << std::endl;
		CRITICAL(ERR_GPUID);
	}
	else
		HANDLE_ERROR(cudaSetDevice(device_id));

	unsigned nr_classes = baseMLO->mymodel.nr_classes;

	classStreams.resize(nr_classes, 0);
	for (int i = 0; i < nr_classes; i++)
		HANDLE_ERROR(cudaStreamCreate(&classStreams[i])); //HANDLE_ERROR(cudaStreamCreateWithFlags(&classStreams[i],cudaStreamNonBlocking));

	// Q5-2: persistent timing-disabled events for cross-stream fork/join
	HANDLE_ERROR(cudaEventCreateWithFlags(&evFork, cudaEventDisableTiming));
	evJoin.resize(nr_classes);
	for (int i = 0; i < nr_classes; i++)
		HANDLE_ERROR(cudaEventCreateWithFlags(&evJoin[i], cudaEventDisableTiming));

	// Q5-4: persistent device-resident reduction scalars
	HANDLE_ERROR(cudaMalloc((void**)&devScalars, sizeof(DevScalars)));

	transformer1.clear();
	transformer2.clear();

	// I56: per-instance (per-thread) high-priority stream for the image-preparation stage; transformer1 is only
	// used there (normalizeAndTransformImage, makeNoiseImage), so it follows that stream.
	if (prepPriorityEnabled() && prepStream == cudaStreamPerThread)
	{
		int least = 0, greatest = 0;
		HANDLE_ERROR(cudaDeviceGetStreamPriorityRange(&least, &greatest));
		HANDLE_ERROR(cudaStreamCreateWithPriority(&prepStream, cudaStreamDefault, greatest));
		static std::atomic<bool> announced(false);
		if (!announced.exchange(true))
			std::fprintf(stderr, "I56: RELION_PREP_PRIORITY=1, image preparation on a priority-%d stream (range %d..%d)\n",
					greatest, least, greatest);
	}
	transformer1.setStream(prepStream);
};

void MlOptimiserCuda::doThreadExpectationSomeParticles(int thread_id)
{
#ifdef TIMING
	// Only time one thread
	if (thread_id == 0)
		baseMLO->timer.tic(baseMLO->TIMING_ESP_THR);
#endif
//	CTOC(cudaMLO->timer,"interParticle");

	int devCount;
	HANDLE_ERROR(cudaGetDeviceCount(&devCount));
	if(device_id >= devCount)
	{
		//std::cerr << " using device_id=" << device_id << " (device no. " << device_id+1 << ") which is higher than the available number of devices=" << devCount << std::endl;
		CRITICAL(ERR_GPUID);
	}
	else
		DEBUG_HANDLE_ERROR(cudaSetDevice(device_id));
	//std::cerr << " calling on device " << device_id << std::endl;
	//put mweight allocation here
	size_t first_ipart = 0, last_ipart = 0;

	// H7-S8: lockstep fiber group (B particles per worker share every host-device round trip)
	if (h8Wanted())
	{
		h8RunJob(thread_id);
#ifdef TIMING
		if (thread_id == 0)
			baseMLO->timer.toc(baseMLO->TIMING_ESP_THR);
#endif
		return;
	}

	while (baseMLO->exp_ipart_ThreadTaskDistributor->getTasks(first_ipart, last_ipart))
	{
		CTIC(timer,"oneTask");
#if A2_COMPILED
		// A2 (RELION_A2_BATCH=B > 1): staged block driver with a batched global coarse pass
		if (a2::batchSize() > 1)
		{
			if (last_ipart > first_ipart)
			{
				a2::doBlock<MlOptimiserCuda>(this, first_ipart, last_ipart, thread_id);
				CTOC(timer,"oneTask");
				continue;
			}
			// task blocks of one particle (ineligible iterations, block size clamped to the assignment): production path
			a2::stats().particles_singleton_v3 += last_ipart - first_ipart + 1;
		}
#endif
		for (long unsigned ipart = first_ipart; ipart <= last_ipart; ipart++)
		{
#ifdef TIMING
	// Only time one thread
	if (thread_id == 0)
		baseMLO->timer.tic(baseMLO->TIMING_ESP_DIFF2_A);
#endif

			AccPtrFactory ptrFactory(allocator, cudaStreamPerThread);
            accDoExpectationOneParticle<MlOptimiserCuda>(this, baseMLO->exp_my_first_part_id + ipart, thread_id, ptrFactory);
			if (h7pad::padUs() > 0 && baseMLO->mymodel.orientational_prior_mode == PRIOR_ROTTILT_PSI)
				h7pad::pad(device_id);   // H7-S8 diagnostic

		}
		CTOC(timer,"oneTask");
	}

//	CTIC(cudaMLO->timer,"interParticle");
//	exit(0);

#ifdef TIMING
	// Only time one thread
	if (thread_id == 0)
		baseMLO->timer.toc(baseMLO->TIMING_ESP_THR);
#endif
}



// ---------------------------------------------------------------------------------------------------------------
// H7-S8 lockstep fiber groups (vault Issues/H7.md "H7-S8"; runtime in h8_group.h / h8_lockstep.cu)

bool MlOptimiserCuda::h8Wanted() const
{
	if (h8::groupSize() < 2)
		return false;
	// Local-search iterations only; global iterations keep the A2 block path.
	const MlOptimiser *b = baseMLO;
	return b->mymodel.orientational_prior_mode == PRIOR_ROTTILT_PSI && b->mymodel.nr_bodies == 1 &&
			!b->mydata.is_tomo && !b->do_skip_align && !b->do_skip_rotate;
}

namespace {
// The group and its fiber instances (fiber 0 = the worker's own instance).
struct H8State
{
	h8::Group *group = nullptr;
	std::vector<MlOptimiserCuda *> insts;
};

// In a lockstep group every fiber submits to the worker's per-thread stream, class-specific work included, so that a
// collective launch on that stream is ordered with every member's earlier and later work. The class streams of the
// fiber instances are swapped for the per-thread stream during a job (fork/join on one stream are no-ops) and
// restored afterwards (the destructor destroys the instance's own streams).
struct H8ClassStreamSwap
{
	std::vector<MlOptimiserCuda *> &insts;
	std::vector<std::vector<cudaStream_t> > saved;
	explicit H8ClassStreamSwap(std::vector<MlOptimiserCuda *> &i) : insts(i)
	{
		for (MlOptimiserCuda *o : insts)
		{
			saved.push_back(o->classStreams);
			o->classStreams.assign(o->classStreams.size(), cudaStreamPerThread);
		}
	}
	~H8ClassStreamSwap()
	{
		for (size_t k = 0; k < insts.size(); k++)
			insts[k]->classStreams = saved[k];
	}
};
}

void MlOptimiserCuda::h8ReleaseGroup()
{
	if (h8group != NULL)
	{
		H8State *st = (H8State *) h8group;
		delete st->group;   // deletes the other fibers' instances
		delete st;
		h8group = NULL;
	}
}

namespace {
struct H8Job
{
	MlOptimiser *mlo;
	int thread_id, nthr;
	size_t first, last, next;
	bool have;
};

bool h8Next(void *c, long *task)
{
	H8Job *j = (H8Job *) c;
	if (!j->have || j->next > j->last)
	{
		size_t first = 0, last = 0;
		if (!j->mlo->exp_ipart_ThreadTaskDistributor->getTasks(first, last))
		{
			j->have = false;
			return false;
		}
		j->first = first;
		j->last = last;
		j->next = first;
		j->have = true;
	}
	*task = (long) j->next++;
	return true;
}

void h8Body(void *c, void *state, int fid, long task)
{
	H8Job *j = (H8Job *) c;
	MlOptimiserCuda *o = (MlOptimiserCuda *) state;
	// thread_id only selects the thread that feeds RELION's TIMING tables: keep it for fiber 0
	const int tid = (fid == 0) ? j->thread_id : j->thread_id + j->nthr * fid;
	AccPtrFactory ptrFactory(o->allocator, cudaStreamPerThread);
	accDoExpectationOneParticle<MlOptimiserCuda>(o, j->mlo->exp_my_first_part_id + task, tid, ptrFactory);
}

void h8FreeState(void *s)
{
	delete (MlOptimiserCuda *) s;
}
}

void MlOptimiserCuda::h8RunJob(int thread_id)
{
	const int B = h8::groupSize();
	if (h8group == NULL)
	{
		static std::atomic<bool> announced(false);
		if (!announced.exchange(true))
			std::fprintf(stderr, "H7-S8: RELION_H7_LOCKSTEP=%d, lockstep groups of %d particles per worker in local-search iterations\n", B, B);
		H8State *st = new H8State;
		std::vector<void *> states(B);
		states[0] = (void *) this;
		st->insts.push_back(this);
		for (int i = 1; i < B; i++)
		{
			MlOptimiserCuda *o = new MlOptimiserCuda(baseMLO, bundle, "h8fiber");
			o->resetData();
			states[i] = (void *) o;
			st->insts.push_back(o);
		}
		st->group = new h8::Group(states, &h8FreeState);
		h8group = (void *) st;
	}
	H8State *st = (H8State *) h8group;
	H8Job job{baseMLO, thread_id, baseMLO->nr_threads, 0, 0, 0, false};
	H8ClassStreamSwap swap(st->insts);
	st->group->run(&h8Next, &h8Body, &job);
}
