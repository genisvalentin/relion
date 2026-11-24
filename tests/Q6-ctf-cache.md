# Q6 opt-in CTF coefficient cache

- `RELION_CTF_CACHE=1` enables it for the audited accelerated 2D CTF path. Unset, empty, and all other values keep the original path. The MPI leader never owns a store. Each follower (or the non-MPI frontend) owns one store for `iterate()`; it is destroyed after worker teardown.
- The shared audit predicate and exact 20-word key are in `src/acc/acc_ml_optimiser_impl.h`. Unsupported geometry and correction modes use the original path. The cache retains at most 1,024 keys and 64 MiB of coefficient bytes per store, with no eviction. Hits copy into the caller's array. A cap, failed allocation, or unexpected size uses fresh bytes, without disturbing prior entries. Concurrent misses may recompute: one wins insertion, and the others keep their fresh result. No producer runs while holding the cache mutex.
- A nonempty `RELION_CTF_BYTE_PARITY_DIR` or `RELION_CTF_TRACE_DIR` takes precedence over the cache. To diagnose the cache itself, enable it and set `RELION_CTF_CACHE_DIAGNOSTICS_DIR` to a fresh, existing directory. This counts each eligible call as a hit, insertion, concurrent miss, or fallback, and independently recomputes every hit into the caller's array before comparing all bytes to the immutable entry. A mismatch is logged and the caller keeps the fresh output. Reports are `cache-rank<N>.txt`; there are no reports or verification in timed runs.

## Untimed live grid-capacity diagnostics

Set `RELION_CTF_CACHE=1` and `RELION_CTF_CACHE_GRID_STATS_DIR` to a fresh, existing directory. Leave `RELION_CTF_CACHE_DIAGNOSTICS_DIR`, `RELION_CTF_BYTE_PARITY_DIR` and `RELION_CTF_TRACE_DIR` unset; those existing modes take precedence. The grid mode copies cached hits as usual, without recomputing them. Do not use this mode for timing.

Each producer rank writes one `cache-grid-rank<N>.tsv` (`N=0` only in non-MPI). Its `grid` rows identify the original CTF box, exact Fourier array shape, and zero-based optics group using fields of the live key. Each eligible call has one outcome: hit, insert, raced miss, key-cap rejection, byte-cap rejection, allocation failure, or size mismatch. A rejection counts a **call**, not a unique rejected key. When both caps apply, the key cap is checked first. Excluded calls are counted separately by reason at rank/iteration scope and have no eligible key.

At most 32 geometries are tracked per rank/iteration; extra geometries contribute to `grid_overflow`, not dropped calls. `iteration` rows combine grid rows, overflow, and exclusions and include end-of-expectation retained keys and payload bytes. Counters are drained once each expectation finishes; the cache is never reset by the drain. Prior completed iterations may be read while a run is active. The `complete` footer marks normal iterate completion; without it, the last expectation may be missing or incomplete. The cache policy and existing hit-verification report are unchanged.

## I47 active-grid retention (opt-in)

`RELION_CTF_CACHE_RETENTION=active` (with `RELION_CTF_CACHE=1`) retires, after each expectation, every entry that no eligible call looked up or inserted during that expectation. Unset, empty or `all` keeps the original job-lifetime retention; any other value is reported on stderr and keeps it. Keys, eligibility, the 1,024-key and 64 MiB caps, hit copies and the uncached fallback are unchanged. Retirement runs from `iterate()` on the controlling thread after `expectation()` has joined all particle workers, so no worker can hold a hit pointer; nothing is evicted during an expectation. Diagnostic reports add `retention_active`, `retired_keys` and `retired_bytes`; grid-stats files add one `retired` row per expectation (retired keys/bytes, then retained keys/bytes after retirement) following its `iteration` row, whose retained counts are from before retirement.

## Tests

```sh
c++ -std=c++17 -O2 -Wall -Wextra -Werror -pthread \
  -Wl,--wrap=_Znam,--wrap=_Znwm -I. tests/acc_ctf_cache.cpp -o /tmp/q6-ctf-cache-test
timeout 30 /tmp/q6-ctf-cache-test
timeout 30 /tmp/q6-ctf-cache-test "$(mktemp -d)"
python3 -B tests/test_live_ctf_trace.py -v
```

In the prepared testbed, build `refine` and `refine_mpi` under `/tmp/relion-opt-build-or-bench.lock` in `builds/Q6-ctf-cache` using the Benchmarking configuration (`CUDA=ON`, `CUDA_ARCH=89`, CPU double, ACC single, GUI/weights off, CUDA flags `--default-stream per-thread -Xcompiler -fopenmp -DTIMING -DCUDA_BENCHMARK`). Check `cuobjdump --list-elf` for `sm_89` in both executables, record their absolute paths and hashes in the run's `executables.sha256`, then mark the native gate with `native.pass`. Qualify under both locks via:

```sh
bash tests/qualify_ctf_cache.sh smoke /opt/relion-opt-tools/testbed/runs/Q6-ctf-cache/qualification.RUN
bash tests/qualify_ctf_cache.sh l3 /opt/relion-opt-tools/testbed/runs/Q6-ctf-cache/qualification.RUN
```

Smoke requires both GPU followers and the expected 200 calls, with uncached/on/diagnostic/no-CTF/audit-precedence runs. `--pad_ctf` is rejected by this RELION branch at option parsing; padded scope bypass is tested on host. L3 pins the prior beta-gal input manifest and the executable hashes. It warms/screens both modes with diagnostics off and, only if either wall or summed printed E-step improves at least 1%, runs three alternating-order pairs. Both corrected masked FSC crossings must be within 0.10 Å, against the matched disabled run and pinned reference. The final (21st) expectation has no printed E-step timer, so the summed E-step compares the first 20 only. Passing these gates does not change the default.
