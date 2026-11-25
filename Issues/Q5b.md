---
type: "issue"
id: "Q5b"
title: "Retire remaining per-particle CUDA transfers and workspace overhead"
aliases: []
area: "runtime"
state: "closed"
decision: "accept"
milestone: "now"
priority: 1
owner: "architect"
parent: null
discovered_in: null
blocked_by: []
work_packages: []
test_environment: "[[05-Test-Environment]]"
test_ids: []
fixture_id: "FIX-BG-L3"
base_sha: "c1424c86df508d99f4d008b0228553b6aa442331"
---

# Q5b — Retire remaining per-particle CUDA transfers and workspace overhead

## Rationale

[[Q5]] removed the first sync/copy batch. The remaining runtime inventory has different lifetime and dispatch risks.

Scope: remaining [[Q5]] items: pinned host buffers, persistent device workspace, CTF arrays on the GPU, [[I14]]/[[I16]]/[[I17]].

## Designs

Use `reports/Q5-sync-inventory.md` for original candidate definitions. Preserve separate acceptance for device workspace, host staging, and upload reuse.

### Merged from [[I53]] (2026-11-25)

[[EXP-P1]] made this portfolio actionable: the head on [[FIX-BG-L3]] is host-bound (GPU ~14% busy per follower). Per particle-pass, each follower issues ~58 launches, 35 H2D and 19 D2H copies (all pageable), 72 event records and ~225 event queries. [[EXP-I53-BENCH]] sized the classes untraced:
- **The 37 tiny copies under 4 KB cost ~9% of a pass**, through call count rather than waits.
- **Allocator events cost ~3%.**
- **Pinning with the current wait-after-download semantics is 6.5% *slower*.** This confirms the "no blanket pinning" rule above.

[[EXP-J8]]: more host threads (j8) are slightly slower, so the shared per-call path is the limit, not thread count.

**Step 1 — focused test (this issue defines it):** `tests/host_api_bench.cu` on branch `wp/I53-host-api`. A standalone CUDA program replays one follower's measured per-particle call pattern from EXP-P1:
- 2 processes × 4 threads, each thread on its per-thread default stream;
- per pass: H2D and D2H copies in the measured size buckets (D2H waits as RELION's pageable copies do), 58 short kernels, 72 event records and allocator-style event queries under a shared mutex.

Arms, one variable at a time:
- `base`: pageable copies, events on.
- `pinned`: the same copies from pinned buffers, each D2H followed by a stream sync (preserving RELION's pageable D2H semantics).
- `noevents`: base without event records and queries.
- `nocopies`: base without copies.
- `kernels-only`.

**Metric:** wall time per pass per thread (median of 5 interleaved repeats) compared with the real per-particle-pass time (~15 ms per worker thread on L3). The difference between arms sizes each overhead class untraced.

**Step 2 (only for a class worth ≥ 3% of the E-step):** a RELION change with its own fallback, then L2 smoke and ≥ 3 alternating L3 pairs under [[POL-GATES]]. Known risks:
- Pinned host memory changes D2H semantics: the copy no longer implies a wait, so every host read must be audited for a preceding sync.
- Pinned H2D source buffers must not be reused or freed before the copy completes.
- Q5b's "no blanket pinning" rule stands; any pinning must be scoped and pooled.

Allocator alternative: keep pending deferred frees in their own list, recorded under the allocator lock, so `alloc()` stops rescanning the whole list from the head after each free.

## Work package

- **Test environment:** [[05-Test-Environment]]; primary fixture [[FIX-BG-L3]]; focused test `tests/host_api_bench.{cu,sh}` on `wp/I53-host-api`.
- **Base:** `opt/int3` @ `c1424c86`.
- **Next slice:** pack the tiny per-particle uploads and readbacks, starting from the call-site inventory `runs/I53/tiny-copy-inventory.md`. One change per branch, each with its fallback. Screen with 1–2 L3 pairs (run-to-run spread ~0.4%, [[EXP-J8]]); ≥ 3 pairs before any claim. Then the allocator pending-free list (~3%).
- Stop a slice if it does not beat its bound, or if any quality gate fails.

## Evidence and decision

No new decision in this migration. See linked reports, if any, for existing limitations.

<!-- relopt:begin evidence-links -->
Evidence: [[EXP-DEF1]] · [[EXP-P1]] · [[EXP-Q5B-PROF]] · [[EXP-Q5B-S1]] · [[EXP-Q5B-S2]]
<!-- relopt:end evidence-links -->

<!-- relopt:begin status -->
**Status (2026-11-25): resumed** after profiling was enabled. [[EXP-Q5B-PROF]] (line-level CPU sampling + CUDA call stacks, L5) selects slice 1.

**Slice 1 — fused significance finalisation (design Q5-5 in `testbed/reports/Q5-sync-inventory.md`, never implemented).** Per pass, replace the chain of blocking scalar readbacks in `convertAllSquaredDifferencesToWeights`:
- **Coarse pass:** `sum_weight`, threshold index, significant weight and the unused coarse argmax. Compute them with small device kernels and read back one struct, together with the existing `Mcoarse_significant` copy and its sync.
- **Fine pass:** the same, plus argmax on the device, covered by the existing fine sync.

The filter count stays because cub needs a host `num_items`.
- **Expected:** −8 syncs, −6 D2H, −2 H2D per particle; numerics bitwise (same scan, same `__dmul_rn` threshold product, same argmax).
- **Branch:** `wp/Q5b-sigfinal` from `opt/int3` @ `c1424c86` (v2). Same-binary control: `RELION_SIGFINAL=0` selects the original path.
- **Gates, in order:**
  1. native build;
  2. L2 bitwise: identical `run_it001_data.star` and model files for switch on vs off, on L5, G3, L4 and G2;
  3. untraced census showing the call reduction;
  4. [[FIX-BG-L3]] screen of 1–2 pairs (on vs off), FSC gate;
  5. ≥ 3 pairs before any claim ([[POL-GATES]]).
- **Stop** if parity fails, or if the screen is within the ~0.4% spread (record as no established gain).

Earlier tools (census, profilers) are on `wp/I53-host-api` @ `d3a3a03f`.
<!-- relopt:end status -->

<!-- relopt:begin slice1 -->
**Slice 1 merged (2026-11-25):** fused significance finalisation, [[EXP-Q5B-S1]]. Per particle it removes 6 D2H and 2 H2D copies plus their syncs. [[FIX-BG-L3]] **−3.34% wall vs v2** (3 cross-binary pairs, range −3.25 to −3.85%), quality strict-pass. `opt/int3` @ `0542a97a`; opt-out `RELION_SIGFINAL=0`.

**Next slice candidates**, from [[EXP-Q5B-PROF]], each with a written design in `testbed/reports/Q5-sync-inventory.md`:
- Q5-6 dead/duplicate transfers;
- Q5-8 batched end-of-particle transfers, including the `storeWeightedSums` readback (82 µs traced per particle, the largest single CUDA cost);
- allocator traffic (12.5% of samples).

Re-profile the merged head before choosing.
<!-- relopt:end slice1 -->

<!-- relopt:begin slice2 -->
**Slice 2 parked (2026-11-25):** `min_diff2` fold plus device fine max ([[EXP-Q5B-S2]]). Parity and engagement pass (−2 blocking copies per particle), but the L3 screen was within spread (median −0.45%, 2 pairs). Branch kept: `wp/Q5b-s2-scalars` @ `064384c5`.

**Next:** rank the remaining sites by measured host *wait*, not counts. In particular, test whether the image normalise/transform round trip (:527/:703) and the `spectrumAndXi2` readback block on in-flight GPU work. G3's remaining cost is the GPU-bound coarse scorer ([[A3-SINGLE]] territory).

**Pending (user suggestion):** screen the parked slice 2 on [[FIX-HA-50K]], where it may matter even though it showed nothing on beta-gal.

**Ceiling (MPI L5 profile `runs/Q5b/prof3-L5-mpi`):** under real 2-follower contention each particle has ~23 blocking calls totalling ~0.8 ms of ~31 ms thread time (traced). Waits are 35–87 µs per blocking point (vs ~9 µs serial); the gain comes from collapsing chains of dependent round trips, not from removing single points. The remaining copy/sync work is capped at a percent or two; host compute is the larger lever, leading to [[I54]].
<!-- relopt:end slice2 -->

### Final status (2026-11-25): closed

- **Slice 1** (fused significance finalisation): qualified −3.3% vs v2 ([[EXP-Q5B-S1]]), merged.
- **Slice 2** (`min_diff2` fold, device fine max): parity-exact; within spread on beta-gal. Merged **default-on** under the [[POL-INTEGRATION]] default-on rule, since it may pay on other datasets. Qualified inside the combined default path ([[EXP-DEF1]], −5.4% total). Opt-out: `RELION_SCALAR_BATCH=0`.
- **Remaining** blocking-copy work is capped at ~1–2% (MPI profile). Q5b is closed; the next lever is the GPU-bound coarse scorer, [[A3-SINGLE]].
- The [[FIX-HA-50K]] screen of slice 2 suggested by the user is now moot for the default decision. HA-50K remains the fallback fixture for A3.
