---
tags: [relion, cuda, optimization, architecture]
status: proposed
impact: high
risk: low
files:
  - src/ml_optimiser_mpi.cpp
  - src/ml_optimiser.cpp
  - src/acc/acc_ml_optimiser_impl.h
  - src/acc/cuda/cuda_ml_optimiser.cu
  - src/acc/cuda/cuda_ml_optimiser.h
  - src/acc/cuda/custom_allocator.cuh
  - src/acc/acc_projector.h
  - src/acc/acc_backprojector.h
---

# 01 — Architecture and Call Graph: `relion_refine_mpi` GPU/MPI Execution

> [!warning] Revision round 6 (2026-11-21)
> In CUDA builds `combineAllWeightedSums` uses the ring reduction (`ml_optimiser_mpi.cpp:2066-2160`). The `MPI_Allreduce` shown below compiles only with `USE_MPI_COLLECTIVE` (SYCL/ALTCPU). See [[04-Revision-Round-6]].


> Audited against RELION `3dem/relion` @ `afdd81670886e26362bd9d6d006f3e06ab481765` (2026-10-15).

## Execution Flow

### 1. Entry point → iterate → expectation

`main()` constructs `MlOptimiserMpi`, calls `iterate()`:

```cpp
// src/ml_optimiser_mpi.cpp:3928
expectation();
```

`MlOptimiserMpi::iterate()` is at `src/ml_optimiser_mpi.cpp:3852`. Each iteration calls `expectation()` then `maximization()`. The barrier at line 3879 (`MPI_Barrier(MPI_COMM_WORLD)`) ensures all ranks synchronise before each new iteration.

### 2. `MlOptimiserMpi::expectation()` — leader/follower dispatch loop

**Signature** (`src/ml_optimiser_mpi.cpp:988`):
```cpp
void MlOptimiserMpi::expectation()
```

Setup phases (all followers only):
- **Line 1020** `MlOptimiser::expectationSetup()` — builds pre-computed projector (PPref) Fourier transforms, initialises `wsum_model`. The leader skips this to save memory.
- **Line 1142** `MlOptimiser::expectationSetupCheckMemory()` — verifies particle pool fits in RAM.
- **Lines 1159–1680** — the on-demand leader/follower work-distribution loop.

GPU memory setup (followers only, `_CUDA_ENABLED` / `_HIP_ENABLED`, lines 1197–1265):
```cpp
// src/ml_optimiser_mpi.cpp:1203-1208
MlDeviceBundle *b = new MlDeviceBundle(this);
b->setDevice(gpuDevices[i]);
b->setupFixedSizedObjects();      // allocates projectors/backprojectors
accDataBundles.push_back((void*)b);
// ... then:
b->setupTunableSizedObjects(allocationSize); // resizes pool allocator
```
`allocationSize = free_GPU_memory - required_free` (line 1241).

### 3. On-demand leader/follower particle dispatch

**Leader (rank 0), `src/ml_optimiser_mpi.cpp:1337–1540`:**
```cpp
while (nr_followers_done < node->size - 1) {
    node->relion_MPI_Recv(..., MPITAG_JOB_REQUEST, ...);
    node->relion_MPI_Send(..., MPITAG_JOB_REPLY, ...);
    // If JOB_NIMG==0 -> follower is done, increment nr_followers_done
}
```
The leader holds **only metadata** — it never calls `expectationSomeParticles`.

**Followers (ranks 1..N), `src/ml_optimiser_mpi.cpp:1555–1680`:**
```cpp
node->relion_MPI_Send(..., MPITAG_JOB_REQUEST, ...);
while (true) {
    node->relion_MPI_Recv(..., MPITAG_JOB_REPLY, ...);
    if (JOB_NIMG <= 0) break;
    node->relion_MPI_Recv(..., MPITAG_METADATA, ...);
    expectationSomeParticles(JOB_FIRST, JOB_LAST);  // line 1680
    node->relion_MPI_Send(..., MPITAG_JOB_REQUEST, ...);
}
```

### 4. `MlOptimiser::expectationSomeParticles()` → OpenMP thread fan-out

**Signature** (`src/ml_optimiser.cpp:4146`):
```cpp
void MlOptimiser::expectationSomeParticles(long int my_first_part_id,
                                            long int my_last_part_id)
```

GPU/CPU branch (`src/ml_optimiser.cpp:4296–4303`):
```cpp
exp_ipart_ThreadTaskDistributor->resize(last - first + 1, 1);
exp_ipart_ThreadTaskDistributor->reset();
#pragma omp parallel for num_threads(nr_threads)
for (int thread_id = 0; thread_id < nr_threads; thread_id++)
    globalThreadExpectationSomeParticles(this, thread_id);
```
`nr_threads` is set from `--j` CLI flag (`src/ml_optimiser.cpp:472`). One `MlOptimiserAccGPU` (alias: `MlOptimiserCuda`) is created per thread at setup time (`src/ml_optimiser.cpp:3611`).

### 5. `globalThreadExpectationSomeParticles` dispatch shim

**Location** `src/ml_optimiser.cpp:80–96`:
```cpp
static void globalThreadExpectationSomeParticles(void *self, int thread_id) {
    MlOptimiser *MLO = (MlOptimiser*)self;
#if defined _CUDA_ENABLED || defined _HIP_ENABLED || defined _SYCL_ENABLED
    if (MLO->do_gpu || MLO->do_sycl)
        ((MlOptimiserAccGPU*) MLO->gpuOptimisers[thread_id])
            ->doThreadExpectationSomeParticles(thread_id);  // line 86
    else
#endif
        MLO->doThreadExpectationSomeParticles(thread_id);   // line 89
}
```
`MlOptimiserAccGPU` is a typedef for `MlOptimiserCuda` (CUDA build) or `MlOptimiserHip` / `MlOptimiserSYCL` for other backends.

### 6. `MlOptimiserCuda::doThreadExpectationSomeParticles`

**Signature** (`src/acc/cuda/cuda_ml_optimiser.cu:250`):
```cpp
void MlOptimiserCuda::doThreadExpectationSomeParticles(int thread_id)
```

Core loop (`src/acc/cuda/cuda_ml_optimiser.cu:280–295`):
```cpp
while (baseMLO->exp_ipart_ThreadTaskDistributor->getTasks(first_ipart, last_ipart)) {
    for (long unsigned ipart = first_ipart; ipart <= last_ipart; ipart++) {
        AccPtrFactory ptrFactory(allocator, cudaStreamPerThread);
        accDoExpectationOneParticle<MlOptimiserCuda>(
            this, baseMLO->exp_my_first_part_id + ipart, thread_id, ptrFactory);
    }
}
```
`accDoExpectationOneParticle` is the templated kernel-dispatch function in `src/acc/acc_ml_optimiser_impl.h`.

### 7. GPU kernel dispatch inside `accDoExpectationOneParticle`

**Location**: `src/acc/acc_ml_optimiser_impl.h`

**Coarse pass** (line 1322): `AccProjectorKernel::makeKernel()` launches the diff2 kernel on `classStreams[exp_iclass]`; synchronise at line 1372.

**Fine pass** (line 1783): projection → diff2 → weight normalisation on `classStreams[iclass]`; synchronise at line 1847.

**Weighted average + backprojection** (lines 3290–3422): `wavg` kernel on `classStreams[iclass]`, then `accMLO->bundle->backprojectors[iproj + iproj_offset].backproject(...)` at line 3399.

### 8. GPU→CPU data transfer and MPI collective

After `expectationSomeParticles` returns, followers copy backprojector volumes from GPU to CPU (`src/ml_optimiser_mpi.cpp:1712–1725`):
```cpp
b->backprojectors[j].getMdlData(reals, imags, weights);
for (unsigned long n = 0; n < s; n++) {
    wsum_model.BPref[j].data.data[n].real += (RFLOAT) reals[n];
    wsum_model.BPref[j].data.data[n].imag += (RFLOAT) imags[n];
    wsum_model.BPref[j].weight.data[n]    += (RFLOAT) weights[n];
}
```

Then `MlOptimiserMpi::combineAllWeightedSums()` (`src/ml_optimiser_mpi.cpp:2028`) collects across all ranks:
```cpp
// src/ml_optimiser_mpi.cpp:2056
wsum_model.pack(Mpack);
node->relion_MPI_Allreduce(MULTIDIM_ARRAY(Mpack), MULTIDIM_ARRAY(Msum),
    MULTIDIM_SIZE(Mpack), MY_MPI_DOUBLE, MPI_SUM, node->splitC /* or followerC */);
wsum_model.unpack(Msum);
```

## MPI Rank & Thread Model

### MPI topology

| Rank | Role | Key behaviour |
|------|------|---------------|
| 0 | **Leader** | Maintains particle metadata table; dispatches `[JOB_FIRST, JOB_LAST]` batches on demand via point-to-point MPI; never runs expectation computation. `node->isLeader()` → `true` (`src/ml_optimiser_mpi.cpp:1016`). |
| 1..N | **Followers** | Receive particle batches, run full E-step computation (CPU+GPU), send metadata back. With `do_split_random_halves`: odd ranks → halfset 1, even ranks → halfset 2 (`src/ml_optimiser_mpi.cpp:1424`). |

MPI communicators used:
- `MPI_COMM_WORLD` — all ranks, barriers and leader↔follower messages.
- `node->followerC` — follower-only communicator for PPref Bcast and `Allreduce`.
- `node->splitC` — per-halfset communicator when `do_split_random_halves`.

### Host thread model

Each follower rank spawns `nr_threads` (from `--j`) OpenMP threads via `#pragma omp parallel for` (`src/ml_optimiser.cpp:4300`). Shared-state access is serialised with:
- `omp_lock_t global_mutex` — coarse lock for particle task distributor and metadata (`src/ml_optimiser.cpp:73`).
- `omp_lock_t global_mutex2[NR_CLASS_MUTEXES]` — fine-grained per-class locks for accumulating wsum contributions (`src/ml_optimiser.cpp:74`).

One `MlOptimiserCuda` object (wrapping a device context, `classStreams`, and an `AccPtrFactory` backed by the shared `CudaCustomAllocator`) is created per thread:
```cpp
// src/ml_optimiser.cpp:3611
MlOptimiserAccGPU *b = new MlOptimiserAccGPU(
    this, (MlDeviceBundle*) accDataBundles[gpuOptimiserDeviceMap[i]],
    didSs.str().c_str());
gpuOptimisers.push_back((void*)b);
```
Multiple threads can share one `MlDeviceBundle` (and hence its `CudaCustomAllocator`) when `gpuOptimiserDeviceMap[i]` maps several threads to the same GPU.

## CUDA Stream & Allocator Model

### Stream hierarchy

| Stream | Defined at | Granularity | Purpose |
|--------|-----------|-------------|---------|
| `classStreams[iclass]` | `src/acc/cuda/cuda_ml_optimiser.cu:243` | 1 per class per thread | Serialises projection + diff2 + wavg + backprojection for a given class; allows different classes to overlap |
| `cudaStreamPerThread` | implicit per-thread stream, `src/acc/cuda/cuda_ml_optimiser.h:113` | 1 per host thread | Used for FFT transforms (`transformer1`, `transformer2`) and `AccPtrFactory` default allocations |

Stream creation (`src/acc/cuda/cuda_ml_optimiser.cu:240–244`):
```cpp
classStreams.resize(nr_classes, 0);
for (int i = 0; i < nr_classes; i++)
    HANDLE_ERROR(cudaStreamCreate(&classStreams[i]));
```
All class streams are synchronised before the next particle (`src/acc/acc_ml_optimiser_impl.h:1372`):
```cpp
HANDLE_ERROR(cudaStreamSynchronize(accMLO->classStreams[exp_iclass]));
HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));
```

### `CudaCustomAllocator` — pool allocator with deferred free

**File**: `src/acc/cuda/custom_allocator.cuh`

1. **Single upfront `cudaMalloc`**: one contiguous GPU buffer of `totalSize` bytes allocated; a single `Alloc` node (`first`) covering the whole buffer seeds the free list.
2. **First-fit with alignment** (`alloc()`, ~line 505): size rounded to `alignmentSize` (queried from `cudaDevAttrTextureAlignment`, `src/acc/cuda/cuda_ml_optimiser.cu:149`), then first-fit search.
3. **Split on allocation** (~line 540): larger free blocks are split; remainder stays free.
4. **Coalescing on free** (`_free()`, ~line 400): adjacent free neighbours merge on both sides.
5. **Deferred free**: a `cudaEvent_t` can be recorded and the block marked `freeWhenReady`; `_freeReadyAllocs()` polls via `cudaEventQuery` on each `alloc()`; `_syncReadyEvents()` forces a sync wait on retry (~line 530).
6. **OOM retry**: up to `ALLOC_RETRY = 500` attempts with 10 ms sleeps, draining deferred frees each time before `CRITICAL(ERRGPUCAOOM)`.
7. **Fallback (non-cache mode)**: when `totalSize == 0` at construction (as at `src/acc/cuda/cuda_ml_optimiser.cu:151`), `cache = false` and each `alloc()`/`free()` calls `cudaMalloc`/`cudaFree` directly; resized to the full pool via `allocator->resize(allocationSize)` at `src/acc/cuda/cuda_ml_optimiser.cu:174`.

**Thread safety**: every public method locks `omp_lock_t mutex` via RAII `Lock`.

```cpp
// src/acc/cuda/custom_allocator.cuh:35-90 (structure)
class CudaCustomAllocator {
    struct Alloc {
        Alloc *prev, *next;
        BYTE  *ptr;
        size_t size;
        bool   free;
        cudaEvent_t readyEvent;
        bool   freeWhenReady;
    };
    Alloc  *first;
    size_t  totalSize;
    size_t  alignmentSize;
    bool    cache;
    omp_lock_t mutex;
};
```

## Call Graph Diagram

```
relion_refine_mpi main()
  └─► MlOptimiserMpi::iterate()                       [ml_optimiser_mpi.cpp:3852]
        │  MPI_Barrier(MPI_COMM_WORLD)
        └─► MlOptimiserMpi::expectation()              [ml_optimiser_mpi.cpp:988]
              │
              ├─[rank 0 / Leader]──────────────────────────────────────────────────┐
              │   loop: MPI_Recv(JOB_REQUEST)                                      │
              │         MPI_Send(JOB_REPLY + metadata)                             │
              │         until all followers done                                   │
              │                                                                    │
              └─[ranks 1..N / Followers]                                           │
                  │  expectationSetup() / GPU device init                          │
                  │  loop: MPI_Send(JOB_REQUEST) → MPI_Recv(JOB_REPLY)            │
                  └─► MlOptimiser::expectationSomeParticles(JOB_FIRST,JOB_LAST)   │
                        │                        [ml_optimiser.cpp:4146]           │
                        │  #pragma omp parallel for num_threads(nr_threads)        │
                        └─► globalThreadExpectationSomeParticles(this, thread_id) │
                              │                  [ml_optimiser.cpp:80]             │
                              └─► MlOptimiserCuda::doThreadExpectationSomeParticles│
                                    │            [cuda_ml_optimiser.cu:250]        │
                                    │  while getTasks(first_ipart, last_ipart):    │
                                    └─► accDoExpectationOneParticle<MlOptimiserCuda>
                                          │      [acc_ml_optimiser_impl.h]         │
                                          │                                        │
                                          ├─[coarse pass, classStreams[iclass]]    │
                                          │  AccProjectorKernel::makeKernel()      │
                                          │  → cuda_kernel_diff2_coarse<<<>>>      │
                                          │    [cuda_kernels/diff2.cuh]            │
                                          │  cudaStreamSynchronize(classStream)    │
                                          │                                        │
                                          ├─[fine pass, classStreams[iclass]]      │
                                          │  → cuda_kernel_diff2_fine<<<>>>        │
                                          │  → cuda_kernel_wavg<<<>>>              │
                                          │    [cuda_kernels/wavg.cuh]             │
                                          │  cudaStreamSynchronize(classStream)    │
                                          │                                        │
                                          └─[backprojection, classStreams[iclass]] │
                                             AccBackprojector::backproject()       │
                                             → cuda_kernel_backproject2D/3D<<<>>>  │
                                               [cuda_kernels/BP.cuh]               │
                                                                                   │
              ◄────────────────────────────────────────────────────────────────────┘
              │  (after all followers finish particle loop)
              │  backprojectors[j].getMdlData() → wsum_model.BPref[j]  (GPU→CPU)
              │                    [ml_optimiser_mpi.cpp:1712]
              │
              └─► MlOptimiserMpi::combineAllWeightedSums()
                    │              [ml_optimiser_mpi.cpp:2028]
                    │  wsum_model.pack(Mpack)
                    └─► relion_MPI_Allreduce(Mpack → Msum, MPI_SUM)
                          │        [ml_optimiser_mpi.cpp:2056]
                          └─  wsum_model.unpack(Msum)
                              → maximization() / next iteration
```

## Related Notes

- [[00-MOC-RELION-CUDA-Optimization]]
