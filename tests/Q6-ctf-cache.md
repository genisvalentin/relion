# Q6 opt-in CTF coefficient cache

- `RELION_CTF_CACHE=1` enables it for the audited accelerated 2D CTF path. Unset, empty, and all other values keep the original path. The MPI leader never owns a store. Each follower (or the non-MPI frontend) owns one store for `iterate()`; it is destroyed after worker teardown.
- The shared audit predicate and exact 20-word key are in `src/acc/acc_ml_optimiser_impl.h`. Unsupported geometry and correction modes use the original path. The cache retains at most 1,024 keys and 64 MiB of coefficient bytes per store, with no eviction. Hits copy into the caller's array. A cap, failed allocation, or unexpected size uses fresh bytes, without disturbing prior entries. Concurrent misses may recompute: one wins insertion, and the others keep their fresh result. No producer runs while holding the cache mutex.
- A nonempty `RELION_CTF_BYTE_PARITY_DIR` or `RELION_CTF_TRACE_DIR` takes precedence over the cache. To diagnose the cache itself, enable it and set `RELION_CTF_CACHE_DIAGNOSTICS_DIR` to a fresh, existing directory. This counts each eligible call as a hit, insertion, concurrent miss, or fallback, and independently recomputes every hit into the caller's array before comparing all bytes to the immutable entry. A mismatch is logged and the caller keeps the fresh output. Reports are `cache-rank<N>.txt`; there are no reports or verification in timed runs.

## Tests

```sh
c++ -std=c++17 -O2 -Wall -Wextra -Werror -pthread \
  -Wl,--wrap=_Znam,--wrap=_Znwm -I. tests/acc_ctf_cache.cpp -o /tmp/q6-ctf-cache-test
timeout 30 /tmp/q6-ctf-cache-test
python3 -B tests/test_live_ctf_trace.py -v
```

In the prepared testbed, build `refine` and `refine_mpi` under `/tmp/relion-opt-build-or-bench.lock` in `builds/Q6-ctf-cache` using the Benchmarking configuration (`CUDA=ON`, `CUDA_ARCH=89`, CPU double, ACC single, GUI/weights off, CUDA flags `--default-stream per-thread -Xcompiler -fopenmp -DTIMING -DCUDA_BENCHMARK`). Check `cuobjdump --list-elf` for `sm_89` in both executables, record their absolute paths and hashes in the run's `executables.sha256`, then mark the native gate with `native.pass`. Qualify under both locks via:

```sh
bash tests/qualify_ctf_cache.sh smoke /opt/relion-opt-tools/testbed/runs/Q6-ctf-cache/qualification.RUN
bash tests/qualify_ctf_cache.sh l3 /opt/relion-opt-tools/testbed/runs/Q6-ctf-cache/qualification.RUN
```

Smoke requires both GPU followers and the expected 200 calls, with uncached/on/diagnostic/no-CTF/audit-precedence runs. `--pad_ctf` is rejected by this RELION branch at option parsing; padded scope bypass is tested on host. L3 pins the prior beta-gal input manifest and the executable hashes. It warms/screens both modes with diagnostics off and, only if either wall or summed printed E-step improves at least 1%, runs three alternating-order pairs. Both corrected masked FSC crossings must be within 0.10 Å, against the matched disabled run and pinned reference. The final (21st) expectation has no printed E-step timer, so the summed E-step compares the first 20 only. Passing these gates does not change the default.
