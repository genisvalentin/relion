# Bounded CTF cache: generation eviction (Q6 / I52)

`RELION_CTF_CACHE=1` enables the job/follower-local cache of ordinary 2D CTF
coefficient arrays (`src/acc/acc_ctf_cache.h`). I52 changes its capacity policy:

* **Cap:** 512 MiB payload per follower (was 64 MiB); key cap unchanged (1024).
  One late ribosome working grid is 47–67 MB (EXP-I47), so the old cap could not
  hold the outgoing and incoming grids during a grid change.
* **Generation:** the controlling thread calls `Job::end_expectation()` after each
  `expectation()` (workers joined). Every hit or insert stamps the entry with the
  current generation.
* **Eviction:** when an insert would exceed either cap, entries are removed oldest
  generation first until it fits. Entries used in the current generation are never
  evicted; if they alone fill the cap, the call falls back to recomputation
  (`byte_cap`/`key_cap` counted), so a too-large working set cannot thrash.
* **Lifetime:** a hit copies a `shared_ptr` under the mutex and reads after unlocking,
  so eviction by another worker cannot free bytes that are being read.

Reports (written at job end to `<dir>/cache-rank<r>.txt`, format version 2):

| Variable | Behaviour |
|---|---|
| `RELION_CTF_CACHE_DIAGNOSTICS_DIR` | recompute every hit and byte-compare (slow; correctness only) |
| `RELION_CTF_CACHE_STATS_DIR` | counters only; cache behaves exactly as in production (usable in timed runs) |

Unit tests (`tests/acc_ctf_cache.cpp`, run with and without ASan/UBSan): eviction order,
current-generation protection, key-cap eviction, readers concurrent with eviction,
a hit reference outliving eviction of its own entry (a negative control with a raw
pointer reports heap-use-after-free), and a ribosome-like grid-churn simulation with
zero cap bypasses.
