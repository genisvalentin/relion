#ifndef CUDA_ML_OPTIMISER_H_
#define CUDA_ML_OPTIMISER_H_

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
		//Delete this lastly
		delete allocator;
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
	// H7-S1 (RELION_H7_BPSTREAM=1): per-instance stream for the back-projection kernels of storeWeightedSums.
	// BP of particle n then overlaps the scoring of particle n+1; the end-of-particle join waits for wavg only.
	// NULL when disabled. evBp: per-class events ordering bpStream after the class streams.
	cudaStream_t bpStream;
	std::vector< cudaEvent_t > evBp;
	static bool bpStreamRequested()
	{
		static const bool on = [] { const char *e = std::getenv("RELION_H7_BPSTREAM"); return e != nullptr && e[0] == '1'; }();
		return on;
	}
	// bpStream waits for everything enqueued so far on class stream k
	void bpWaitForClass(unsigned long k)
	{
		HANDLE_ERROR(cudaEventRecord(evBp[k], classStreams[k]));
		HANDLE_ERROR(cudaStreamWaitEvent(bpStream, evBp[k], 0));
	}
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
			prepStream(cudaStreamPerThread),
			bpStream(NULL)
	{};

	static bool prepPriorityEnabled()
	{
		static const bool on = [] { const char *e = std::getenv("RELION_PREP_PRIORITY"); return e != nullptr && e[0] == '1'; }();
		return on;
	}

	void resetData();

	// Q5-2: make all pending per-thread-stream work visible to every class stream (fork)
	void forkToClassStreams(unsigned long iclass_min, unsigned long iclass_max)
	{
		HANDLE_ERROR(cudaEventRecord(evFork, cudaStreamPerThread));
		for (unsigned long k = iclass_min; k <= iclass_max; k++)
			HANDLE_ERROR(cudaStreamWaitEvent(classStreams[k], evFork, 0));
	}

	// Q5-2: make class-stream work visible to the per-thread stream (join)
	void joinFromClassStreams(unsigned long iclass_min, unsigned long iclass_max)
	{
		for (unsigned long k = iclass_min; k <= iclass_max; k++)
		{
			HANDLE_ERROR(cudaEventRecord(evJoin[k], classStreams[k]));
			HANDLE_ERROR(cudaStreamWaitEvent(cudaStreamPerThread, evJoin[k], 0));
		}
	}

	void doThreadExpectationSomeParticles(int thread_id);

	~MlOptimiserCuda()
	{
		for (int i = 0; i < classStreams.size(); i++)
			if (classStreams[i] != NULL)
				HANDLE_ERROR(cudaStreamDestroy(classStreams[i]));
		if (evFork != NULL)
			HANDLE_ERROR(cudaEventDestroy(evFork));
		for (size_t i = 0; i < evJoin.size(); i++)
			if (evJoin[i] != NULL)
				HANDLE_ERROR(cudaEventDestroy(evJoin[i]));
		if (bpStream != NULL)
		{
			HANDLE_ERROR(cudaStreamSynchronize(bpStream));
			HANDLE_ERROR(cudaStreamDestroy(bpStream));
		}
		for (size_t i = 0; i < evBp.size(); i++)
			if (evBp[i] != NULL)
				HANDLE_ERROR(cudaEventDestroy(evBp[i]));
		if (devScalars != NULL)
			HANDLE_ERROR(cudaFree(devScalars));
		if (a2thread != NULL)
			a2ReleaseThread();
		if (prepStream != cudaStreamPerThread)
		{
			// transformer1 is a member and is destroyed after this body; release its buffers (their deferred
			// frees record events on prepStream) while the stream still exists, then destroy the stream.
			HANDLE_ERROR(cudaStreamSynchronize(prepStream));
			transformer1.clear();
			transformer1.setStream(cudaStreamPerThread);
			HANDLE_ERROR(cudaStreamDestroy(prepStream));
			prepStream = cudaStreamPerThread;
		}
	}

	CudaCustomAllocator *getAllocator()	
	{
		return (bundle->allocator);
	};
	
};

#endif
