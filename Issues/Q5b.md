---
type: "issue"
id: "Q5b"
title: "Retire remaining per-particle CUDA transfers and workspace overhead"
aliases: []
area: "runtime"
state: "active"
decision: "pending"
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
Evidence: [[EXP-P1]]
<!-- relopt:end evidence-links -->

<!-- relopt:begin status -->
**Status (2026-11-25): paused at the user's request**; they will enable perf and nsys backtraces in the container.

State to resume from:
- **Census tool:** `wp/I53-host-api` @ `dea685ea`: LD_PRELOAD shim `tests/cuda_copy_census.c`, resolver `tests/census_report.py` (`--lines` gives file:line on `-g` builds), runner `tests/census_l3.sh`, debug-info build script `tests/build_debuginfo.sh`.
- **`runs/I53/census-1`** (`builds/I52`, function-level): per particle-pass 21.5 tiny H2D, 14.9 tiny D2H and 79 event records. Main sources: AccPtr destructors in the coarse path (45.7 event records), `storeWeightedSums` uploads (13.2 tiny; some are image-sized arrays that are only tiny at small `current_size`), and `getFourierTransformsAndCtfs` readbacks (8.6 tiny). Inlining makes this attribution approximate: `runs/I53/census-1/census-report.md`.
- **`runs/I53/census-2`**: collected on the debug-info build `builds/I52-g` (src = tested I52), **not yet resolved**. Run `census_report.py census --passes 47859 --lines` (drop the leader's near-empty TSV).
- **With perf and nsys backtraces available:** attribute host time (not just call counts) per call site, then pick the first packing slice. No RELION code has been changed for Q5b yet.
<!-- relopt:end status -->

