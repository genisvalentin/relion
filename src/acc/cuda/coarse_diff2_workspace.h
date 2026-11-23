#ifndef RELION_CUDA_COARSE_DIFF2_WORKSPACE_H
#define RELION_CUDA_COARSE_DIFF2_WORKSPACE_H

#include <cuda_runtime.h>
#include <cstdlib>
#include <vector>
#include "src/acc/cuda/cuda_settings.h"

// One slab per CUDA expectation worker, separate from the shared AccPtr pool.
// Only coarse tiled diff2 uses it. Call acquire on the worker's per-thread
// stream, after all previous class consumers have been joined to that stream.
class CoarseDiff2Workspace
{
public:
	static constexpr size_t maxBytes = 4 * 1024 * 1024;
	struct View { void *ptr; size_t stride; };

	CoarseDiff2Workspace(int device, const std::vector<cudaStream_t> &classStreams)
		: device(device), classStreams(classStreams) {}
	CoarseDiff2Workspace(const CoarseDiff2Workspace &) = delete;
	CoarseDiff2Workspace &operator=(const CoarseDiff2Workspace &) = delete;
	~CoarseDiff2Workspace() { reset(); }

	View acquire(size_t sliceBytes, size_t classes, bool supported)
	{
		if (!supported || !enabled() || allocationFailed || !sliceBytes || sliceBytes > maxBytes || !classes)
			return {nullptr, 0};

		// The kernel aliases each slice's first array as float2. Padding only
		// between class slices keeps its internal layout and arithmetic intact.
		constexpr size_t alignment = alignof(float2);
		const size_t stride = (sliceBytes + alignment - 1) / alignment * alignment;
		if (classes > maxBytes / stride)
			return {nullptr, 0};
		const size_t bytes = stride * classes;
		if (bytes > capacity)
		{
			// Geometry grew. Retire the old slab after the existing class->PT
			// joins; do not hold both allocations or sync on the reuse path.
			if (ptr)
			{
				HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));
				freeSlab();
			}
			void *next = nullptr;
			const cudaError_t status = cudaMalloc(&next, bytes);
			if (status == cudaErrorMemoryAllocation)
			{
				// Leave the original pooled per-particle allocation available.
				(void) cudaGetLastError();
				allocationFailed = true;
				return {nullptr, 0};
			}
			HANDLE_ERROR(status);
			ptr = next;
			capacity = bytes;
		}
		return {ptr, stride};
	}

	// Release before the owning worker destroys class streams. Teardown runs
	// on the caller thread, whose CUDA device and PT stream may differ.
	void reset()
	{
		if (!ptr)
			return;
		int previousDevice;
		HANDLE_ERROR(cudaGetDevice(&previousDevice));
		if (previousDevice != device)
			HANDLE_ERROR(cudaSetDevice(device));
		for (auto stream : classStreams)
			HANDLE_ERROR(cudaStreamSynchronize(stream));
		freeSlab();
		if (previousDevice != device)
			HANDLE_ERROR(cudaSetDevice(previousDevice));
	}

private:
	static bool enabled()
	{
		static const bool value = [] {
			const char *env = std::getenv("RELION_Q5_COARSE_WORKSPACE");
			return env && env[0] == '1' && env[1] == '\0';
		}();
		return value;
	}

	void freeSlab()
	{
		HANDLE_ERROR(cudaFree(ptr));
		ptr = nullptr;
		capacity = 0;
	}

	const int device;
	const std::vector<cudaStream_t> &classStreams;
	void *ptr = nullptr;
	size_t capacity = 0;
	bool allocationFailed = false;
};

#endif
