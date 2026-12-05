#ifndef CUDA_FFT_H_
#define CUDA_FFT_H_

#include "src/acc/cuda/cuda_settings.h"
#include "src/acc/cuda/cuda_mem_utils.h"
#include <cuda_runtime.h>
#include <cufft.h>
#include <array>
#include <cstdint>
#include <cstdlib>
#include <map>
#include <mutex>

#ifdef DEBUG_CUDA
#define HANDLE_CUFFT_ERROR( err ) (CufftHandleError( err, __FILE__, __LINE__ ))
#else
#define HANDLE_CUFFT_ERROR( err ) (err) //Do nothing
#endif
static void CufftHandleError( cufftResult err, const char *file, int line )
{
    if (err != CUFFT_SUCCESS)
    {
        fprintf(stderr, "Cufft error in file '%s' in line %i : %s.\n",
                __FILE__, __LINE__, "error" );
#ifdef DEBUG_CUDA
		raise(SIGSEGV);
#else
		CRITICAL(ERRGPUKERN);
#endif
    }
}

namespace h8 { void ungateAll(); }   // h8_lockstep.cu: release every armed lockstep gate before a blocking call

// H7-S8 (exact): cuFFT plans of the particle transformers are cached per OS thread and stream, their work-size
// estimates per process. Each MlOptimiserCuda instance (one per worker thread and iteration, B per worker in lockstep
// groups) used to create its own plans, and every plan creation and estimate loads cuFFT modules (cuModuleLoadData,
// context-wide). A thread's transformers share a plan only on one stream, where executions are ordered, so the
// shared work area is never used concurrently. Same plan parameters give the same kernels: results are unchanged.
// RELION_H7_FFTCACHE=0 restores per-instance plans.
namespace h7fft {
inline bool enabled()
{
	static const bool on = [] {
		const char *e = std::getenv("RELION_H7_FFTCACHE");
		return e == nullptr || *e == 0 || std::atoi(e) != 0;
	}();
	return on;
}
typedef std::array<long long, 17> Key;
inline Key key(cufftType type, int dim, const int *n, const int *inembed, int istride, int idist, const int *onembed,
		int ostride, int odist, int batch, cudaStream_t s)
{
	return Key{{(long long) type, dim, n[0], dim > 1 ? n[1] : 0, dim > 2 ? n[2] : 0, inembed[0], dim > 1 ? inembed[1] : 0,
			dim > 2 ? inembed[2] : 0, istride, idist, onembed[0], dim > 1 ? onembed[1] : 0, dim > 2 ? onembed[2] : 0, ostride,
			odist, batch, (long long) (intptr_t) s}};
}
inline size_t estimate(int dim, int *n, int *inembed, int istride, int idist, int *onembed, int ostride, int odist,
		cufftType type, int batch)
{
	static std::mutex m;
	static std::map<Key, size_t> c;
	const Key k = key(type, dim, n, inembed, istride, idist, onembed, ostride, odist, batch, 0);
	{
		std::lock_guard<std::mutex> l(m);
		auto it = c.find(k);
		if (it != c.end())
			return it->second;
	}
	h8::ungateAll();
	size_t w = 0;
	HANDLE_CUFFT_ERROR(cufftEstimateMany(dim, n, inembed, istride, idist, onembed, ostride, odist, type, batch, &w));
	std::lock_guard<std::mutex> l(m);
	c[k] = w;
	return w;
}
inline cufftHandle plan(int dim, int *n, int *inembed, int istride, int idist, int *onembed, int ostride, int odist,
		cufftType type, int batch, cudaStream_t s)
{
	static thread_local std::map<Key, cufftHandle> c;   // never destroyed: plans live as long as the thread
	const Key k = key(type, dim, n, inembed, istride, idist, onembed, ostride, odist, batch, s);
	auto it = c.find(k);
	if (it != c.end())
		return it->second;
	h8::ungateAll();
	cufftHandle p = 0;
	HANDLE_CUFFT_ERROR(cufftPlanMany(&p, dim, n, inembed, istride, idist, onembed, ostride, odist, type, batch));
	HANDLE_CUFFT_ERROR(cufftSetStream(p, s));
	c[k] = p;
	return p;
}
}

class CudaFFT
{
	bool planSet;
	bool cachedPlans = false;   // the current plans belong to the h7fft cache (never destroyed here)
public:
	bool cachePlans = false;    // set by owners whose transformers run on one stream per thread (MlOptimiserCuda)
private:
public:
#ifdef ACC_DOUBLE_PRECISION
	AccPtr<cufftDoubleReal> reals;
	AccPtr<cufftDoubleComplex> fouriers;
#else
	AccPtr<cufftReal> reals;
	AccPtr<cufftComplex> fouriers;
#endif
	cufftHandle cufftPlanForward, cufftPlanBackward;
	int direction;
	int dimension, idist, odist, istride, ostride;
	int inembed[3];
	int onembed[3];
	size_t xSize,ySize,zSize,xFSize,yFSize,zFSize;
	std::vector< int >  batchSize;
	CudaCustomAllocator *CFallocator;
	int batchSpace, batchIters, reqN;

	CudaFFT(cudaStream_t stream, CudaCustomAllocator *allocator, int transformDimension = 2):
		reals(stream, allocator),
		fouriers(stream, allocator),
		cufftPlanForward(0),
		cufftPlanBackward(0),
		direction(0),
		dimension((int)transformDimension),
	    idist(0),
	    odist(0),
	    istride(1),
	    ostride(1),
		inembed(),
		onembed(),
		planSet(false),
		xSize(0), ySize(0), zSize(0),
		xFSize(0), yFSize(0), zFSize(0),
		batchSize(1,1),
		reqN(1),
		CFallocator(allocator)
	{};

	// I56: re-point the transformer (buffers and any existing cuFFT plans) to another stream.
	void setStream(cudaStream_t s)
	{
		if (planSet && cachedPlans)
			clear();   // cached plans are keyed by stream; the next setSize takes the new stream's plans
		reals.setStream(s);
		fouriers.setStream(s);
		if (planSet)
		{
			if (direction <= 0) HANDLE_CUFFT_ERROR(cufftSetStream(cufftPlanForward, s));
			if (direction >= 0) HANDLE_CUFFT_ERROR(cufftSetStream(cufftPlanBackward, s));
		}
	}

	void setAllocator(CudaCustomAllocator *allocator)
	{
		reals.setAllocator(allocator);
		fouriers.setAllocator(allocator);
		CFallocator = allocator;
	}

	size_t estimate(int batch)
	{
		size_t needed(0);

	    size_t biggness(0);

#ifdef ACC_DOUBLE_PRECISION
	    if(direction<=0)
	    {
			HANDLE_CUFFT_ERROR( cufftEstimateMany(dimension, inembed, inembed, istride, idist, onembed, ostride, odist, CUFFT_D2Z, batch, &biggness));
			needed += biggness;
	    }
		if(direction>=0)
		{
			HANDLE_CUFFT_ERROR( cufftEstimateMany(dimension, inembed, onembed, ostride, odist, inembed, istride, idist, CUFFT_Z2D, batch, &biggness));
			needed += biggness;
		}
#else
		const bool c = cachePlans && h7fft::enabled();
		if(direction<=0)
		{
			if (c)
				biggness = h7fft::estimate(dimension, inembed, inembed, istride, idist, onembed, ostride, odist, CUFFT_R2C, batch);
			else
				HANDLE_CUFFT_ERROR( cufftEstimateMany(dimension, inembed, inembed, istride, idist, onembed, ostride, odist, CUFFT_R2C, batch, &biggness));
			needed += biggness;
		}
		if(direction>=0)
		{
			if (c)
				biggness = h7fft::estimate(dimension, inembed, onembed, ostride, odist, inembed, istride, idist, CUFFT_C2R, batch);
			else
				HANDLE_CUFFT_ERROR( cufftEstimateMany(dimension, inembed, onembed, ostride, odist, inembed, istride, idist, CUFFT_C2R, batch, &biggness));
			needed += biggness;
		}
#endif
		size_t res = needed + (size_t)odist*(size_t)batch*sizeof(XFLOAT)*(size_t)2 + (size_t)idist*(size_t)batch*sizeof(XFLOAT);

		return res;
	}

	void setSize(size_t x, size_t y, size_t z, int batch = 1, int setDirection = 0)
	{

		/* Optional direction input restricts transformer to
		 * forwards or backwards tranformation only,
		 * which reduces memory requirements, especially
		 * for large batches of simulatanous transforms.
		 *
		 * FFTW_FORWARDS  === -1
		 * FFTW_BACKWARDS === +1
		 *
		 * The default direction is 0 === forwards AND backwards
		 */

		int checkDim;
		if(z>1)
			checkDim=3;
		else if(y>1)
			checkDim=2;
		else
			checkDim=1;
		if(checkDim != dimension)
			CRITICAL(ERRCUFFTDIM);

		if( !( (setDirection==-1)||(setDirection==0)||(setDirection==1) ) )
		{
			std::cerr << "*ERROR : Setting a cuda transformer direction to non-defined value" << std::endl;
			CRITICAL(ERRCUFFTDIR);
		}

		direction = setDirection;

		if (x == xSize && y == ySize && z == zSize && batch == reqN && planSet)
			return;

		clear();

		batchSize.resize(1);
		batchSize[0] = batch;
		reqN = batch;

		xSize = x;
		ySize = y;
		zSize = z;

		xFSize = x/2 + 1;
		yFSize = y;
		zFSize = z;

	    idist = zSize*ySize*xSize;
	    odist = zSize*ySize*(xSize/2+1);
	    istride = 1;
	    ostride = 1;

	    if(dimension==3)
	    {
	    	inembed[0] =  zSize;
			inembed[1] =  ySize;
			inembed[2] =  xSize;
			onembed[0] =  zFSize;
			onembed[1] =  yFSize;
			onembed[2] =  xFSize;
	    }
	    else if(dimension==2)
	    {
			inembed[0] =  ySize;
			inembed[1] =  xSize;
			onembed[0] =  yFSize;
			onembed[1] =  xFSize;
	    }
	    else
	    {
			inembed[0] =  xSize;
			onembed[0] =  xFSize;
	    }

		size_t needed, avail, total;
		needed = estimate(batchSize[0]);
		DEBUG_HANDLE_ERROR(cudaMemGetInfo( &avail, &total ));

//		std::cout << std::endl << "needed = ";
//		printf("%15zu\n", needed);
//		std::cout << "avail  = ";
//		printf("%15zu\n", avail);

		// Check if there is enough memory
		//
		//    --- TO HOLD TEMPORARY DATA DURING TRANSFORMS ---
		//
		// If there isn't, find how many there ARE space for and loop through them in batches.

		if(needed>avail)
		{
			batchIters = 2;
			batchSpace = CEIL((double) batch / (double)batchIters);
			needed = estimate(batchSpace);

			while(needed>avail && batchSpace>1)
			{
				batchIters++;
				batchSpace = CEIL((double) batch / (double)batchIters);
				needed = estimate(batchSpace);
			}

			if(batchIters>1)
			{
				batchIters = (int)((float)batchIters*1.1 + 1);
				batchSpace = CEIL((double) batch / (double)batchIters);
				needed = estimate(batchSpace);
			}

			batchSize.assign(batchIters,batchSpace); // specify batchIters of batches, each with batchSpace orientations
			batchSize[batchIters-1] = batchSpace - (batchSpace*batchIters - batch); // set last to care for remainder.

			if(needed>avail)
				CRITICAL(ERRFFTMEMLIM);

//			std::cerr << std::endl << "NOTE: Having to use " << batchIters << " batches of orientations ";
//			std::cerr << "to achieve the total requested " << batch << " orientations" << std::endl;
//			std::cerr << "( this could affect performance, consider using " << std::endl;
//			std::cerr << "\t higher --ang" << std::endl;
//			std::cerr << "\t harder --shrink" << std::endl;
//			std::cerr << "\t higher --lopass with --shrink 0" << std::endl;

		}
		else
		{
			batchIters = 1;
			batchSpace = batch;
		}

		reals.setSize(idist*batchSize[0]);
		reals.deviceAlloc();
		reals.hostAlloc();

		fouriers.setSize(odist*batchSize[0]);
		fouriers.deviceAlloc();
		fouriers.hostAlloc();

//		DEBUG_HANDLE_ERROR(cudaMemGetInfo( &avail, &total ));
//		needed = estimate(batchSize[0], fudge);

//		std::cout << "after alloc: " << std::endl << std::endl << "needed = ";
//		printf("%15li\n", needed);
//		std::cout << "avail  = ";
//		printf("%15li\n", avail);

#ifdef ACC_DOUBLE_PRECISION
	    if(direction<=0)
	    {
	    	HANDLE_CUFFT_ERROR( cufftPlanMany(&cufftPlanForward,  dimension, inembed, inembed, istride, idist, onembed, ostride, odist, CUFFT_D2Z, batchSize[0]));
	   		HANDLE_CUFFT_ERROR( cufftSetStream(cufftPlanForward, fouriers.getStream()));
	    }
	    if(direction>=0)
	    {
	    	HANDLE_CUFFT_ERROR( cufftPlanMany(&cufftPlanBackward, dimension, inembed, onembed, ostride, odist, inembed, istride, idist, CUFFT_Z2D, batchSize[0]));
			HANDLE_CUFFT_ERROR( cufftSetStream(cufftPlanBackward, reals.getStream()));
	    }
		planSet = true;
	}

	void forward()
	{ HANDLE_CUFFT_ERROR( cufftExecD2Z(cufftPlanForward, ~reals, ~fouriers) ); }

	void backward()
	{ HANDLE_CUFFT_ERROR( cufftExecZ2D(cufftPlanBackward, ~fouriers, ~reals) ); }

	void backward(AccPtr<cufftDoubleReal> &dst)
		{ HANDLE_CUFFT_ERROR( cufftExecZ2D(cufftPlanBackward, ~fouriers, ~dst) ); }
#else
		cachedPlans = cachePlans && h7fft::enabled();
	 	if(direction<=0)
	 	{
			if (cachedPlans)
				cufftPlanForward = h7fft::plan(dimension, inembed, inembed, istride, idist, onembed, ostride, odist, CUFFT_R2C, batchSize[0], fouriers.getStream());
			else
			{
	 		HANDLE_CUFFT_ERROR( cufftPlanMany(&cufftPlanForward,  dimension, inembed, inembed, istride, idist, onembed, ostride, odist, CUFFT_R2C, batchSize[0]));
	 		HANDLE_CUFFT_ERROR( cufftSetStream(cufftPlanForward, fouriers.getStream()));
			}
	 	}
	 	if(direction>=0)
	 	{
			if (cachedPlans)
				cufftPlanBackward = h7fft::plan(dimension, inembed, onembed, ostride, odist, inembed, istride, idist, CUFFT_C2R, batchSize[0], reals.getStream());
			else
			{
	 		HANDLE_CUFFT_ERROR( cufftPlanMany(&cufftPlanBackward, dimension, inembed, onembed, ostride, odist, inembed, istride, idist, CUFFT_C2R, batchSize[0]));
	 		HANDLE_CUFFT_ERROR( cufftSetStream(cufftPlanBackward, reals.getStream()));
			}
	 	}
		planSet = true;
	}

	void forward()
	{
		if(direction==1)
		{
			std::cout << "trying to execute a forward plan for a cudaFFT transformer which is backwards-only" << std::endl;
			CRITICAL(ERRCUFFTDIRF);
		}
		HANDLE_CUFFT_ERROR( cufftExecR2C(cufftPlanForward, ~reals, ~fouriers) );
	}

	void backward()
	{
		if(direction==-1)
		{
			std::cout << "trying to execute a backwards plan for a cudaFFT transformer which is forwards-only" << std::endl;
			CRITICAL(ERRCUFFTDIRR);
		}
		HANDLE_CUFFT_ERROR( cufftExecC2R(cufftPlanBackward, ~fouriers, ~reals) );
	}

#endif

	void clear()
	{
		if(planSet)
		{
			reals.freeIfSet();
			fouriers.freeIfSet();
			if (!cachedPlans)
			{
				if(direction<=0)
					HANDLE_CUFFT_ERROR(cufftDestroy(cufftPlanForward));
				if(direction>=0)
					HANDLE_CUFFT_ERROR(cufftDestroy(cufftPlanBackward));
			}
			cachedPlans = false;
			planSet = false;
		}
	}

	~CudaFFT()
	{clear();}
};

#endif
