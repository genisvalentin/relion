#ifndef CUDA_SETTINGS_H_
#define CUDA_SETTINGS_H_

#include <signal.h>
#include <fstream>
#include <iostream>
#include <vector>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

#include "src/macros.h"
#include "src/error.h"

#include <curand.h>

// Required compute capability
#define CUDA_CC_MAJOR 3
#define CUDA_CC_MINOR 5

#define LAUNCH_CHECK
#define CUDA_BENCHMARK_OLD true

// Error handling ----------------------

#ifdef LAUNCH_CHECK
#define LAUNCH_HANDLE_ERROR( err ) (LaunchHandleError( err, __FILE__, __LINE__ ))
#define LAUNCH_PRIVATE_ERROR(func, status) {  \
                       (status) = (func); \
                       LAUNCH_HANDLE_ERROR(status); \
                   }
#else
#define LAUNCH_HANDLE_ERROR( err ) (err) //Do nothing
#define LAUNCH_PRIVATE_ERROR( err ) (err) //Do nothing
#endif

#ifdef DEBUG_CUDA
#define DEBUG_HANDLE_ERROR( err ) (HandleError( err, __FILE__, __LINE__ ))
#define DEBUG_PRIVATE_ERROR(func, status) {  \
                       (status) = (func); \
                       DEBUG_HANDLE_ERROR(status); \
                   }
#else
#define DEBUG_HANDLE_ERROR( err ) (err) //Do nothing
#define DEBUG_PRIVATE_ERROR( err ) (err) //Do nothing
#endif

#define HANDLE_ERROR( err ) (HandleError( err, __FILE__, __LINE__ ))
#define PRIVATE_ERROR(func, status) {  \
                       (status) = (func); \
                       HANDLE_ERROR(status); \
                   }

static void HandleError( cudaError_t err, const char *file, int line )
{

    if (err != cudaSuccess)
    {
    	fprintf(stderr, "ERROR: %s in %s at line %d (error-code %d)\n",
						cudaGetErrorString( err ), file, line, err );
		fflush(stdout);
#ifdef DEBUG_CUDA
		raise(SIGSEGV);
#else
		CRITICAL(ERRGPUKERN);
#endif
    }
}

#ifdef LAUNCH_CHECK
static void LaunchHandleError( cudaError_t err, const char *file, int line )
{

    if (err != cudaSuccess)
    {
        printf( "KERNEL_ERROR: %s in %s at line %d (error-code %d)\n",
                        cudaGetErrorString( err ), file, line, err );
        fflush(stdout);
        CRITICAL(ERRGPUKERN);
    }
}
#endif


// GENERAL -----------------------------
#define MAX_RESOL_SHARED_MEM 		32
#define BLOCK_SIZE  				128
// -------------------------------------


// COARSE DIFF -------------------------
#define D2C_BLOCK_SIZE_2D 			512
#define D2C_EULERS_PER_BLOCK_2D 	4

#define D2C_BLOCK_SIZE_REF3D 		128
#define D2C_EULERS_PER_BLOCK_REF3D 	16

#define D2C_BLOCK_SIZE_DATA3D 		64
#define D2C_EULERS_PER_BLOCK_DATA3D 32
// -------------------------------------


// FINE DIFF ---------------------------
#define D2F_BLOCK_SIZE_2D 			256
#define D2F_CHUNK_2D 				7

#define D2F_BLOCK_SIZE_REF3D 		256
#define D2F_CHUNK_REF3D 			7

#define D2F_BLOCK_SIZE_DATA3D 		512
#define D2F_CHUNK_DATA3D			4
// -------------------------------------


// WAVG --------------------------------
#define WAVG_BLOCK_SIZE_DATA3D	 	512
#define WAVG_BLOCK_SIZE 	 		256
// -------------------------------------


// MISC --------------------------------
#define SUMW_BLOCK_SIZE 	  	32
#define SOFTMASK_BLOCK_SIZE 	128
#define CFTT_BLOCK_SIZE 	 	128
#define PROBRATIO_BLOCK_SIZE 	128
#define POWERCLASS_BLOCK_SIZE 	128
#define PROJDIFF_CHUNK_SIZE 	14
// -------------------------------------

// RANDOMIZATION -----------------------
#define RND_BLOCK_NUM                   64
#define RND_BLOCK_SIZE                  32
// -------------------------------------


#define BACKPROJECTION4_BLOCK_SIZE 64
#define BACKPROJECTION4_GROUP_SIZE 16
#define BACKPROJECTION4_PREFETCH_COUNT 3
#define BP_2D_BLOCK_SIZE 128
#define BP_REF3D_BLOCK_SIZE 128
#define BP_DATA3D_BLOCK_SIZE 640


#define REF_GROUP_SIZE 3			// -- Number of references to be treated per block --
									// This applies to wavg and reduces global memory
									// accesses roughly proportionally, but scales shared
									// memory usage by allocating
									// ( 6*REF_GROUP_SIZE + 4 ) * BLOCK_SIZE XFLOATS. // DEPRECATED

#define NR_CLASS_MUTEXES 5

//The approximate minimum amount of memory each process occupies on a device (in MBs)
// H8-S3: device memory reserved outside the allocator pool for each worker thread (cuFFT plans, cuBLAS handles and
// other per-thread objects created during the particle loop). Upstream reserved 200 MB per thread, i.e. 3.2 GB of an
// 8 GB card for two followers at --j 8 and 6.4 GB at --j 16, where the pools shrank to 0.7 GB and the A2 projection
// matrices were never admitted. Measured on FIX-BG-L3 (RELION_H8_MEMPROBE=1): the worker threads allocate about
// 8 MB each outside the pool during an iteration (128 MB for 2 x 8 threads, 260 MB for 2 x 16). Default 32 MB per
// thread with a floor of 1 GB per process: the floor leaves room for other users of the device that grow after the
// pool is set up (a 256 MB floor made an nsys-traced run fail to create CUDA events once CUPTI's device buffers had
// grown). RELION_GPU_THREAD_OVERHEAD_MB overrides the per-thread amount (200 restores the upstream reservation; no
// floor is applied then).
#define GPU_THREAD_MEMORY_OVERHEAD_MB_DEFAULT 32
#define GPU_PROCESS_MEMORY_RESERVE_MIN_MB 1024
inline size_t gpuThreadMemoryOverheadMB()
{
	static const size_t v = [] {
		const char *e = getenv("RELION_GPU_THREAD_OVERHEAD_MB");
		return (size_t) ((e != NULL && *e) ? atoi(e) : GPU_THREAD_MEMORY_OVERHEAD_MB_DEFAULT);
	}();
	return v;
}
// bytes to keep free outside the pool for a process running `threads` worker threads on the device
inline size_t gpuThreadMemoryReserveBytes(size_t threads)
{
	const char *e = getenv("RELION_GPU_THREAD_OVERHEAD_MB");
	size_t mb = gpuThreadMemoryOverheadMB() * threads;
	if (!(e != NULL && *e) && mb < GPU_PROCESS_MEMORY_RESERVE_MIN_MB)
		mb = GPU_PROCESS_MEMORY_RESERVE_MIN_MB;
	return mb * 1000 * 1000;
}
#define GPU_THREAD_MEMORY_OVERHEAD_MB (gpuThreadMemoryOverheadMB())

#endif /* CUDA_SETTINGS_H_ */
