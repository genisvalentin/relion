#ifndef CUDA_ML_OPTIMISER_H_
#define CUDA_ML_OPTIMISER_H_

#include <memory>
#include "src/mpi.h"
#include "src/ml_optimiser.h"
#include "src/acc/cuda/cuda_mem_utils.h"
#include "src/acc/acc_projector_plan.h"
#include "src/acc/acc_projector.h"
#include "src/acc/acc_backprojector.h"
#include "src/acc/cuda/cuda_fft.h"
#include "src/acc/cuda/cuda_benchmark_utils.h"
#include "src/acc/cuda/a2_prior_cache.h"
#include <stack>
//#include <cufft.h>

#include "src/acc/acc_ml_optimiser.h"
#include "src/acc/acc_ptr.h"

class MlDeviceBundle
{
	// A cached block may still name a worker's stream during another worker's
	// teardown. Keep explicit streams alive until the shared allocator is gone.
	std::vector<cudaStream_t> workerStreams;

public:

	//The CUDA accelerated projector set
	std::vector< AccProjector > projectors;

	//The CUDA accelerated back-projector set
	std::vector< AccBackprojector > backprojectors;

	//Used for precalculations of projection setup
	CudaCustomAllocator *allocator;

	//Used for precalculations of projection setup
	bool generateProjectionPlanOnTheFly;
	std::vector< AccProjectorPlan > coarseProjectionPlans;

	MlOptimiser *baseMLO;

	int device_id;
	int compute_capability_major = 0; // Set up before any worker can submit.

	int rank_shared_count;

	bool haveWarnedRefinementMem;

	// A2 (RELION_A2_BATCH): per-iteration shared projection matrices (a2::BundleCache); NULL unless batching ran
	void *a2cache;
	void a2ReleaseCache();

	MlDeviceBundle(MlOptimiser *baseMLOptimiser):
			a2cache(NULL),
			baseMLO(baseMLOptimiser),
			generateProjectionPlanOnTheFly(false),
			rank_shared_count(1),
			device_id(-1),
			haveWarnedRefinementMem(false),
			allocator(NULL)
	{};

	void setDevice(int did)
	{
		device_id = did;
	}

	// Called during the serial optimiser setup, with this bundle's device current.
	cudaStream_t makeWorkerStream()
	{
		workerStreams.push_back(nullptr);
		HANDLE_ERROR(cudaStreamCreate(&workerStreams.back()));
		return workerStreams.back();
	}

	cudaStream_t makePriorityWorkerStream(int priority)
	{
		workerStreams.push_back(nullptr);
		HANDLE_ERROR(cudaStreamCreateWithPriority(&workerStreams.back(), cudaStreamDefault, priority));
		return workerStreams.back();
	}

	size_t checkFixedSizedObjects(int shares);
	void setupFixedSizedObjects();
	void setupTunableSizedObjects(size_t allocationSize);

	void syncAllBackprojects()
	{
		DEBUG_HANDLE_ERROR(cudaDeviceSynchronize());
	}


	~MlDeviceBundle()
	{
		projectors.clear();
		backprojectors.clear();
		coarseProjectionPlans.clear();
		if (a2cache != NULL)
			a2ReleaseCache();
		// All stream users and the allocator must retire before the streams.
		delete allocator;
		for (auto stream : workerStreams)
			if (stream != nullptr)
				HANDLE_ERROR(cudaStreamDestroy(stream));
	}

};
// Q5-4: persistent device-resident reduction scalars (one per host thread)
struct DevScalars
{
	XFLOAT mask_sum;      // soft-mask normalisation sum
	XFLOAT mask_sum_bg;   // soft-mask background sum
	XFLOAT min_c;         // min diff2 (XFLOAT; coarse then fine)
	XFLOAT max_c;         // coarse max weight
	double min_diff2;     // running double min_diff2
	alignas(16) unsigned char sigfinal[64]; // SigFinalResult (cuda_sigfinal.cuh), Q5b slice 1
	XFLOAT fine_wmax;     // fine-pass weight maximum (single active class), Q5b slice 2
};

class MlOptimiserCuda
{
public:
	// transformer as holder for reuse of fftw_plans
	FourierTransformer transformer;

	// H7-S10: float Minvsigma2 arrays per optics group and image size for this E-step (h7s10::MinvCache)
	std::shared_ptr<void> s10minv;
	// H14-S2: resolution-shell maps per optics group and image size for this E-step (h14::ShellMapCache)
	std::shared_ptr<void> h14shells;
	std::shared_ptr<void> i72Masks; // device mask cache, released before the bundle is destroyed

   //Class streams ( for concurrent scheduling of class-specific kernels)
	std::vector< cudaStream_t > classStreams;
	// Q5-2: event fork/join replacing cross-stream host synchronisations
	cudaEvent_t evFork;
	std::vector< cudaEvent_t > evJoin;
	DevScalars *devScalars;
	cudaError_t errorStatus;
	// A2 (RELION_A2_BATCH): per-thread cuBLAS state (a2::ThreadState); NULL unless batching ran
	void *a2thread;
	void a2ReleaseThread();
	// I56: high-priority stream for the per-particle image preparation (getFourierTransformsAndCtfs).
	// Its small FFTs/copies otherwise queue behind other threads' long scoring kernels (same results,
	// scheduling only). Equals cudaStreamPerThread when disabled (RELION_PREP_PRIORITY=0).
	cudaStream_t prepStream;
	// A2 slice 2b-1: orientation-prior arrays shared by all particles/passes of an iteration (a2_prior_cache.h)
	A2PriorCache priorCache;

	CudaFFT transformer1;
	CudaFFT transformer2;

	MlOptimiser *baseMLO;

	bool refIs3D;
	bool dataIs3D;
    bool shiftsIs3D;

	int device_id;

	MlDeviceBundle *bundle;

	//Used for precalculations of projection setup
	CudaCustomAllocator *allocator;

	//Used for precalculations of projection setup
	bool generateProjectionPlanOnTheFly;


#ifdef TIMING_FILES
	relion_timer timer;
#endif

	MlOptimiserCuda(MlOptimiser *baseMLOptimiser, MlDeviceBundle* bundle, const char * timing_fnm) :
			baseMLO(baseMLOptimiser),
			transformer1(cudaStreamPerThread, bundle->allocator, baseMLOptimiser->mymodel.data_dim),
			transformer2(cudaStreamPerThread, bundle->allocator, baseMLOptimiser->mymodel.data_dim),
			refIs3D(baseMLO->mymodel.ref_dim == 3),
			dataIs3D(baseMLO->mymodel.data_dim == 3),
            shiftsIs3D(baseMLO->mymodel.data_dim == 3 || baseMLO->mydata.is_tomo),
			bundle(bundle),
			device_id(bundle->device_id),
#ifdef TIMING_FILES
			timer(timing_fnm),
#endif
			errorStatus((cudaError_t)0),
			allocator(bundle->allocator),
			generateProjectionPlanOnTheFly(bundle->generateProjectionPlanOnTheFly),
			evFork(NULL),
			devScalars(NULL),
			a2thread(NULL),
			prepStream(cudaStreamPerThread)
	{
		transformer1.cachePlans = true;   // per-thread cuFFT plan cache (RELION_H7_FFTCACHE=0 disables)
		transformer2.cachePlans = true;
	};

	static bool prepPriorityEnabled()
	{
		static const bool on = [] { const char *e = std::getenv("RELION_PREP_PRIORITY"); return e != nullptr && e[0] == '1'; }();
		return on;
	}

	void resetData();

	// Q5-2: make all pending per-thread-stream work visible to every class stream (fork)
	void forkToClassStreams(unsigned long iclass_min, unsigned long iclass_max)
	{
		HANDLE_ERROR(h7s7EventRecord(evFork, cudaStreamPerThread));   // H7-S7
		for (unsigned long k = iclass_min; k <= iclass_max; k++)
			HANDLE_ERROR(cudaStreamWaitEvent(classStreams[k], evFork, 0));
	}

	// Q5-2: make class-stream work visible to the per-thread stream (join)
	void joinFromClassStreams(unsigned long iclass_min, unsigned long iclass_max)
	{
		for (unsigned long k = iclass_min; k <= iclass_max; k++)
		{
			HANDLE_ERROR(h7s7EventRecord(evJoin[k], classStreams[k]));   // H7-S7
			HANDLE_ERROR(cudaStreamWaitEvent(cudaStreamPerThread, evJoin[k], 0));
		}
	}

	void doThreadExpectationSomeParticles(int thread_id);

	~MlOptimiserCuda()
	{
		if (evFork != NULL)
			HANDLE_ERROR(cudaEventDestroy(evFork));
		for (size_t i = 0; i < evJoin.size(); i++)
			if (evJoin[i] != NULL)
				HANDLE_ERROR(cudaEventDestroy(evJoin[i]));
		if (devScalars != NULL)
			HANDLE_ERROR(cudaFree(devScalars));
		if (a2thread != NULL)
			a2ReleaseThread();
		if (prepStream != cudaStreamPerThread)
		{
			// Release transformer1's buffers on the stream that last used them.
			// The bundle keeps the stream live for allocator cache eviction.
			HANDLE_ERROR(cudaStreamSynchronize(prepStream));
			transformer1.clear();
		}
	}

	CudaCustomAllocator *getAllocator()	
	{
		return (bundle->allocator);
	};
	
};

#endif
