# Testing contract: fixed science, portable execution

**You choose how and where to execute tests.** Local processes, containers, batch schedulers and remote/testing partners are all valid. A particular laptop, GPU, driver, rank/thread count, filesystem path or lock file is not the project contract. [Fixture identity](../../benchmarks/README.md), applicable scientific gates and honest [run receipts](EVIDENCE.md) are.

## Select coverage before running

| Layer | Question and required evidence |
|---|---|
| Documentation/contract | Offline link/catalog/schema checks; no raw data, GPU, credentials or network required. |
| Build/unit | Build and **link** the affected target/backend; execute its real unit tests. Compile-only, architecture-image inspection and runtime are distinct. |
| L1 replay/targeted | Does the actual modified kernel/stage preserve its invariants and improve its declared scope? Use the right captured geometry; old coarse replay is not integrated fine/backprojection coverage. |
| L2 parity/smoke | Correct dispatched path, indices/poses/weights/outputs and guarded fallbacks on named regime/subset. A smoke is not full-map quality or runtime credit. |
| L3 full refinement | Same immutable input/half assignments, scientific settings and postprocessing; applicable final independent-map gates. |
| Transfer | Another fixture/hardware where the changed path actually engages. Report its coverage separately, not as a universal speedup. |

Use beta-gal L2 for cheap screens and FIX-BG-L3 as the first full-refinement fixture when it can exercise the mechanism. Multi-body, classification and polishing have their own contracts. Expensive HA runs require a written reason that cheaper fixtures cannot answer. Test unsupported modes/opt-outs and resource fallback when dispatch changes. A missing test capability is a named blocker, not a reason to relabel a planned test as passed.

## Portable CPU example (optional)

Install RELION's prerequisites for your system; see [README-opt.md](../../README-opt.md). Choose a fresh build directory and appropriate parallelism. This example is CPU-only and does **not** qualify CUDA:

```sh
BUILD="$HOME/relion-build-cpu"
JOBS=4  # choose for your actual allocation
cmake -S . -B "$BUILD" -DCUDA=OFF -DGUI=OFF -DFETCH_WEIGHTS=OFF   -DRELION_NATIVE_ARCH=OFF -DBUILD_TESTS=ON
cmake --build "$BUILD" --parallel "$JOBS" --target tests
"$BUILD/bin/tests"
```

`BUILD_TESTS` and the `tests` executable are defined by the root/tests CMake files. CTest discovery alone is not proof those tests executed. A full build/install or CUDA/other-backend check is selected separately for the change. GPU users select a toolkit/compiler and explicit architecture supported by their deployment GPU; Pascal needs a supporting toolkit (the release recipe uses CUDA 12, not CUDA 13). Do not infer native P100 runtime from an Ada/PTX or cross-compile check.

## Execution profile versus scientific identity

Within a campaign, keep candidate/control on the same chosen hardware, rank/thread/device layout, compiler/build profile, flags, clock/power and load conditions unless that variable is the declared experiment. Reproduce split-half semantics and mode constraints; a change of machine does not authorize changing particle order, halves, masks, padding, seeds, priors, sampling, convergence or postprocessing. Relocation-only path rewrites need a sidecar proving the scientific metadata/order/halves are unchanged.

Record the chosen profile and local baseline. The old n3/j4 or n3/j8 receipts are historical execution profiles, not required newcomer hardware. Do not compare your new wall time directly to the historical 601.0 s ledger. More ranks/hardware or MPS are setup changes, not code-only credit. Higher `--j` unlocked by code can be measured, but show fixed-`--j` and changed-thread arms separately and name the attribution.

On shared resources, obtain the local resource owner's permission and reserve/serialize contention-sensitive builds and runs (scheduler allocations, locks or another agreed mechanism). The old testbed's one-driver rule applies to **that shared testbed**, not all machines worldwide. Do not nest an existing launcher's GPU lock or measure queue/lock waits as work. Profiling, sanitizer and check-mode runs are diagnostics, not unprofiled timing.

## Scientific quality policy v1: conservative reconciliation

The imported [index](../development/00-Index.md) specifies **absolute** change ≤0.10 Å at each corrected masked FSC crossing. The historical [POL-GATES](../development/Protocols/POL-GATES.md) and roadmap also contain a **one-sided** +0.10 Å rule, plus older repetition budgets. These are not identical. For new collaborative work, policy **`collaboration-v1`** uses the stricter current-index envelope rather than silently choosing the permissive historical interpretation:

- Same fixture/version, reference/half-set/mask provenance, grid, postprocess/scorer and first downward crossing rule at **both 0.143 and 0.5**.
- Report each candidate/reference crossing and Δ = candidate − reference; require **|Δ| ≤0.10 Å independently at both thresholds**. A missing/nonfinite crossing, incompatible grid/mask or invalid reference is a failure, not a null pass. Report recrossings; never choose a later crossing because it looks better.
- Also report the historical strict tier: both **|Δ| ≤0.02 Å**, plus absolute change in mean corrected FSC over the historical shells 60–120 ≤0.005 when that shell window applies. If it does not apply to a new grid/fixture, register a versioned window before scoring; do not silently clip it. A relaxed-only pass is not unchanged/strict quality.
- Report historical one-sided scorer output separately if used. The archived `fsc_metrics.py --gate` does not by itself certify this absolute envelope or verify mask provenance. Manually/reproducibly check the recorded values against this policy and attach both verdicts.
- Apply the gate to **every body** for multi-body, using final **independent half accumulators**, never joined/body-display maps. Native convergence and original particle→half labels are mandatory.
- Stage/kernel parity is a separate contract; final-map tolerance cannot excuse wrong indices, races, lost samples, altered posterior mass or a broken exact path.

This explicit new-work policy does not reinterpret old receipts or modify the scientific scorer. Any proposed alternative must be reviewed as a policy-version change, with the conflict/impact stated before new results are judged.

## L2, classification and polishing

The exact historical [pad-1 thresholds](../../benchmarks/legacy/thresholds_pad1.json) include per-regime floors/limits; the [other legacy table](../../benchmarks/legacy/thresholds.json) is a different scope. They are not interchangeable or universal bounds. Neither legacy JSON table has a RE2 entry; register/use its explicit scoped acceptance contract rather than treating a missing row as a pass. The prose shorthand “identical poses/FSC=1” is stronger than several numeric tolerances in those tables. Record the exact table/hash, regime/subset and issue-specific invariants before running. Exact same-call checks still require the promised equality; do not widen tolerances after seeing a failure. New hardware may need measured native repeat floors, approved without weakening scientific safety.

For FIX-RIB-CLS, preserve fixed input poses/shifts and half/data identity; match classes by a declared permutation and compare per-particle agreement, class occupancies, maps/resolutions and native-repeat floors. The historical I95 recipe has qualified fixture-specific bounds; read the catalog's recipe and evidence instead of treating those bounds as universal class-count thresholds. Minor-class differences and CPU/GPU precision remain explicit limitations.

For CPU polishing, compare executed stack pixels, numeric geometry, particle/joined STARs, tracks/FCC/frame weights and report ordering/opt-outs as appropriate. The supplied proxy-geometry movie fixture is not a production particle reconstruction or final-map FSC qualification.

## Budget and claims

1. Start with the cheapest applicable unit/parity/smoke/targeted test. A hotspot, operation-count estimate or one noisy run is a hypothesis, not a speedup.
2. **Default work-package qualification:** two candidate runs against existing base runs only if fixture, exact control commit, build recipe, execution profile and host conditions still match. New environments need a local control; stale/different controls are not reused as matched timing. Re-run controls if stale or candidate results disagree beyond known spread.
3. **Formal new full-refinement speed claim:** pre-authorize at least three scored alternating/reversed matched pairs and report the paired estimator/spread. A one/two-pair screen or the cheaper default above is labeled as such; do not silently turn a screen into a formal headline claim. Preserve all raw samples/exclusions. Additional runs require a written decision, not automatic repetition.
4. **Integration candidate:** one applicable L3 interaction/quality run by default; issue-level measurements own speed claims. Do not rerun completed old campaigns or obsolete fixture versions just to fill a checklist. [Integration policy](REVIEW-AND-RELEASE.md) permits a real local/stage win even with flat full-runtime timing.
5. Release/transfer checks are selected by the integrator from changed dispatch/scientific scope. No one must run every expensive fixture on every PR. Documentation-only work needs no L3 run.

All jobs preflight free space/quota and clean their owned intermediates after scoring while preserving canonical reference/restart inputs and sufficient receipts. See [retention](EVIDENCE.md#storage-contract).
