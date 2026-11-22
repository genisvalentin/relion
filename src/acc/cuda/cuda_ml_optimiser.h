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
#include <stack>
#include <mutex>
#include <memory>
//#include <cufft.h>
class AccProjectorKernel;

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

	// K1b: per-class projection-library cache for the exhaustive (global) coarse search.
	// The bundle is (re)created every iteration, so entries are naturally invalidated per iteration.
	struct ProjLibEntry
	{
		std::mutex mtx;
		void *ptr = nullptr;             // device buffer (float2 or __half2), cudaMalloc'd
		int fmt = 0;                     // 0 = none, 1 = fp32, 2 = fp16
		size_t O = 0, P = 0;
		int imgX = 0, imgY = 0, maxR = 0;
		XFLOAT padding_factor = 0;
		unsigned long long mdlCplx = 0;
		bool built = false;
		cudaEvent_t evBuild = nullptr;
	};
	std::vector< std::unique_ptr< ProjLibEntry > > projLibs;

	// K1b: get-or-build the projection library for a class; returns device pointer (or nullptr on fallback),
	// sets *fmt_out (0/1/2) and makes `stream` wait for any in-flight build. Thread-safe (shared across particles).
	void *projLibFor(int iclass, const AccProjectorKernel &pk, const XFLOAT *eulers, int O, int P, int *fmt_out, cudaStream_t stream);

	MlOptimiser *baseMLO;

	int device_id;

	int rank_shared_count;

	bool haveWarnedRefinementMem;

	MlDeviceBundle(MlOptimiser *baseMLOptimiser):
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
		for (auto &e : projLibs)
		{
			if (e->ptr) cudaFree(e->ptr);
			if (e->evBuild) cudaEventDestroy(e->evBuild);
		}
		projLibs.clear();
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
			devScalars(NULL)
	{};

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
		if (devScalars != NULL)
			HANDLE_ERROR(cudaFree(devScalars));
	}

	CudaCustomAllocator *getAllocator()	
	{
		return (bundle->allocator);
	};
	
};

#endif
