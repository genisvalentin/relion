# Issues

### README performance overview — completed and verified

- Owning issue: https://github.com/genisvalentin/relion/issues/146; `genisvalentin` / `lead-readme-performance`. README-only scope, based on `e57e23e952ff41d8d67e07726b9ca345a365cfa5`.
- Add a brief scoped v16 performance table and links to implemented changes, strategies/lessons, benchmarks, `AGENTS.md` and `CONTRIBUTING.md`; fix the stale v11 build-guide label. Preserve donor versus release-smoke, cross-session classification and stage-only CPU-polishing limits. No new measurements or production code changes.
- Published in https://github.com/genisvalentin/relion/pull/147: source `78363a6782be77a769e82e4ad8358b40db19e871`, merged `25c32a74a4b35529986cff885dc0e5ab14360795`. Only README.md changed; its remote blob `a62f13493bef4daad0f81437e2d8ea00601ff33a` matches the fetched merged tree. Links/offline checks and 16 tests pass. Independent numeric fact-check plus parent verification corrected a blanket execution-layout claim, disclosed BG n3/j4→n3/j8 accounting, and labeled multi-body 2.24× as a single-run observation, not a repeated timing claim. Issue #146 is closed/accept. No new benchmark or CI-green claim.


### Collaborative developer contract — completed and verified

- Owning GitHub issue: https://github.com/genisvalentin/relion/issues/143; accountable login/agent: `genisvalentin` / `lead-collaboration-handbook`.
- Scope: portable contributor/agent instructions, fixture identity/access catalog, ownership/claim/dependency and branch/PR/handoff rules, scientific/evidence/review/integration/release policy, issue/PR templates and lightweight offline checks. No production science code, raw-data publication or compute campaign.
- Source branch: `docs/143-collaboration-contract`, based on `e541443038cdc61dc600071d8f38edc970194a6c`; isolated checkout `collaboration-handbook/`.
- Published through https://github.com/genisvalentin/relion/pull/145; source commit `525f8865da8250ff2af6d9dee19bafbe404313fb`, merge `e57e23e952ff41d8d67e07726b9ca345a365cfa5` on `relion-opt`. All 28 changed remote blob IDs match. Offline checks and 16 stdlib regression tests pass on the fetched merged tree; scoped independent review passed after fixes. Legacy threshold JSONs match original bytes/hashes. Production source/build/scientific tests/archived receipts are unchanged. Issue #143 is closed/accept; full decisions and verification in [[09-Collaboration-Contract]].
- Explicit source-policy conflict: the index uses absolute 0.10 Å crossings, while older POL-GATES/roadmap use a one-sided limit. New collaborative policy states the conservative absolute envelope, keeps old verdicts separate and leaves archived scorers/results unchanged. Integration run budget remains one.
- Canonical raw bundles/complete public manifests are not in GitHub; separately tracked, blocked/unassigned at https://github.com/genisvalentin/relion/issues/144. Do not invent fixture hashes or treat catalog definitions as distributed inputs.


### GitHub publication — completed and verified

- Requested: fork original RELION and publish the full local development history, issues and releases, preserving existing commits and authorship.
- Access verified: normal HTTPS HTTP 200, SSH account `genisvalentin`, API login `genisvalentin`; fork https://github.com/genisvalentin/relion verified with parent `3dem/relion` and push/admin permissions. Issues enabled. Fork Actions disabled during the historical import to avoid launching obsolete workflows.
- Inventory: 142 live issue notes and 16 local release records. Preserve live and retired audit vault Git histories as separate branches and include their documentation snapshots. Preserve source work-package/integration branches and exact annotated release tags. Leave upstream `master` untouched.
- New publication-only commits use the verified account identity `Genis Valentin <78228920+genisvalentin@users.noreply.github.com>`; historical authors and SHAs remain unchanged. No source code is modified or newly qualified by this publication.
- Security preflight: scanned 2,776 development/documentation blobs outside upstream ancestry; no high-confidence credential patterns or >50 MiB blobs found. Git object integrity check passed.
- Migration caveat: the dirty live E1 frontmatter contains `state: "[[Issues.base]]"`; preserve the source verbatim, use its committed `backlog` state for the GitHub issue, and disclose that mapping. Do not overwrite unrelated working-tree edits.
- Completed: all 164 source branches/41 source tags verified at original SHAs (local master explicitly mapped); 25 dangling commits and 2 obsolete tag objects recovered. Imported/read back 142 issues (11 open, 131 closed), 16 releases and 12 release assets; full split-issue content reassembled/hash-verified, assets downloaded/hash-verified. Fresh clone toolkit self-test 19/19 PASS. Source code is unchanged. Full crosswalk, limitations and verification: [[08-GitHub-Publication]] and `github-migration.json`.

**One live decision per issue and one owning issue per work package.** Use Bases to browse state, priority and prerequisites. If two issues share a deliverable, merge them or assign its package to one owner and link its consumers. Sharing only an experiment creates no implementation dependency.

New issue: use [[Issue-template]]; add a legacy pointer if replacing a historical ID. `tracking` = non-dispatchable portfolio. `ready` = actionable handoff, not permission to allocate compute. `closed` = decision recorded, not necessarily shipped. Assigned agents update their own issue and evidence records; the integrator owns releases.

For the coordinated scoring work, start at [[02-Roadmap#Scoring portfolio — decision sequence against K1–K3]]. The issue records distinguish standalone entry gates from cross-particle integration requirements; no performance decision was closed by the design update.

For iteration reduction, start with [[D0]] and see [[02-Roadmap#Next research — fewer full map updates at matched quality]]: [[D4]] owns paired particle monitoring and [[D4-Statistical-Policy]]; [[D2]] and [[D3]] are closed, [[D1]] remains parked. [[I80]] is a narrowly scoped follow-up on rebounds that delay costly global-order advances; [[EXP-I80-GLOBAL-STALL]] records the user log and shadow diagnosis. No reopening of the broader schedule policies or change to local entry/final convergence.

[[D5]] owns the two per-particle `adaptive_fraction` decisions: which parents enter pass 2, and which fine samples enter M-step sums. Compare each selector alone and both together at matched quality. No compute dispatch or default change.

[[H5]] is closed on a qualified branch for narrow order-8+ C1/D2 local priors. See [[EXP-H5-BLOCK-TREE]] for the host-stage gain and live quality coverage. It is outside the v11 tag and does not count toward the beta-gal 10× result. The [[EXP-H5-ORDER7|order-7 branch]] remains experimental: it helps tight priors, but the width screen did not establish reliable payoff near the cap limit. Keep the qualified order-8+ policy and flat BB1 below it. No release or 10× ledger change.

- [[I60]] — completed: log the actual coarse and fine Fourier windows per iteration and optics group. [[EXP-I60-FOURIER-BOX-LOG]] verifies serial CPU/CUDA, mixed optics and all 21 MPI beta-gal updates.
- [[I61]] — closed (accept): the inherited `--oversampling 0` abort was a stock one-past-the-end write in `makeJobsForDiff2Fine`. One spare job slot fixes it (`wp/I61-jobs`, in `opt/int20`).

- [[I92]] — closed (accept): the broad-posterior kernel work done for the multi-body head ([[I86]] shift tables, BP8 runs, grouped wavg) engages exactly in beta-gal iteration 2 (it2 −11%). Integrated with v13 as `opt/int21` (−1.1 s against same-session v13 in four pairs). Design 2 (a BP8 column at T = 84) was measured slower offline and closed.

- [[I93]] — closed (accept): exact start-up and transfer savings, merged default-on in **`opt/int22`** @ `b1607906`: S1 overlaps rank 1's initial low-pass with the noise estimate, S2 reads only each follower's half on 8 threads, S4 removes a `sleep(1)` from the MPI host listing (every MPI program), V1 packs Fourier-volume transfers. FIX-BG-L3 59.5 s twice (**10.10×** vs pinned 601.0 s; −2.8% vs `opt/int21`, −4.6% vs v13 in the same session) with strict FSC; L3-MBRIB transfer passes ([[EXP-I93-QUAL]]). P1-BP8 and the P2 hybrid column were parked on measurement; S3 failed its gate ([[EXP-I93-SLICES]]).

  **Extension → `opt/int23` @ `ad90b6dc`** ([[EXP-I93-EXT]]):
  - active-pixel lists for the tiled coarse diff2 and the wavg (kernel time −22% / −18%), plus their thread-publication fix;
  - a packed projector-map download.

  FIX-BG-L3 57.8 / 57.6 s, **10.42×**; same session −2.4% against `opt/int22`. S5 (power-spectrum skip) was parked: it does not engage on beta-gal.

  **S1 crash fix → `opt/int24` @ `80eba324`** ([[EXP-I95-PROBE]]): a deferred `fftw_cleanup()` while the overlap thread holds plans. CPU-path runs segfaulted on `opt/int22`/`opt/int23`. Exact; beta-gal L3 strict PASS.
- [[I94]] — closed (parked): accelerate the in-run FSC and the solvent-corrected phase randomisation.
  - **Slice 1** ([[EXP-I94-S1]]): the followers compute the transforms. Exact (bitwise curves), but saves only 7.1 s per multi-body run (−0.9%).
  - **Multi-body:** the leader still does 9.25 s of FFT/FSC work per three-body update while both followers wait. Estimated 11–12% of an L3-MBRIB run (UNVERIFIED).
  - **Beta-gal:** `compareTwoHalves` costs 1.3 s per run.
  - **Designs:** move the exact transforms to the followers, then optionally cuFFT.
- [[I95]] — active: GPU 3D classification without alignment (`--skip_align`, CPU-only in RELION).
  - **Probe on FIX-RIB-CLS** (FIX-RIB-MB6K particles with the user's LSU mask, K = 4): native 25 s, `opt/int24` 18.5 s per iteration.
  - **Split:** about 75% volume work (projector set-up, reconstruction), 3 s particle loop.
  - **Plan:** Phase 1 runs the volume work through existing GPU code; Phase 2 is a batched particle E-step (not GEMM-shaped: one pose per particle).
  - **[[EXP-I95-GPU1]]:** the stock CUDA pipeline plus three `--skip_align` fixes (`wp/I95` @ `96888b50`, opt-in `RELION_I95_SKIPALIGN_GPU=1`). 240 s vs 502 s CPU vs 747 s native; gates pass.
  - **Projector fix completed/accepted locally:** [[EXP-I95-PROJECTOR]], `wp/I95-projector` @ `844ae2e7`: same-binary off 247.6/248.7 → on 192.2/190.5 s (**−22.89%**), 100% candidate/control final class agreement, native gates PASS. j12/j16 do not beat j8. BG strict FSC and L2-MBSMOKE PASS; small-projector concurrency retained. **Shipped in [[06-Releases#v16 — relion-opt-v16|v16]]** after combining with v15: archive default classification 190.6 s/native gates PASS, normal `--skip_align --gpu` needs no opt-in, rollback tests PASS ([[EXP-I95-V16-RELEASE]]). Remaining I95 scope is the separate unimplemented batching proposal and CPU/native minor-class diagnosis.

### CPU Bayesian polishing

Separate from the CUDA speedup ledger: [[POL-M01]] (streamed-frame extraction), [[POL-M02]] (STAR/PDF finalization), [[POL-M03]] (native TIFF decoding) and [[POL-M04]] (reference FFTs and resume). [[POL-M05]] tracks the per-rank memory budget and the reported v14 run at four ranks/node; [[POL-M06]] records the overlap test and when to reconsider physical tiling. [[POL-M07]] tracks deduplicating and parallelizing FCC/B/k-factor fitting; [[POL-M08]] tracks inherited streamed-frame indexing when `--first_frame > 1`. See [[FIX-POL-CPU-922371]] for the local fixture and test entry points. The running cluster job has not been changed.

### Haswell/P100: unchanged iteration time despite lower GEMM utilization

[[I85|Inverse-noise grid reuse]] shipped in [[06-Releases#v12 — relion-opt-v12]] after three strict local FSC passes and a 600 px extraction smoke. [[I81|Production-only handoff]] is the normal 600 px, ~500k-particle ribosome refinement on P100; [[EXP-I81-CLUSTER-WALL]] records the two completed jobs on different allocations and v12 queued. No separate cluster profiling is required. [[I82|Ordered bitmap fine-job setup]] and [[I60|actual Fourier-window logging]] shipped in [[06-Releases#v13 — relion-opt-v13]] after exact live parity and local scientific qualification; no crop change or credible wall gain claimed. [[A7]] owns exact packing/layout tuning; [[I87]] tracks a separate bounded coarse snap-down only if a measured batching crossover justifies changing bandwidth. Defer [[I84|device CTF]] and [[I83|device coarse-to-fine handoff]] until the stage evidence justifies them. Keep GEMM, rescoring, sampling and layout fixed during comparisons. [[C1]] owns portability.

### Multi-body ribosome refinement

The accepted [[FIX-RIB-MB6K|6k three-body ribosome fixture]] and two native baseline repeats are in [[I62]] and [[EXP-I62-BASELINE-288]]. The [[I63|stage and dispatch census]] is complete ([[EXP-I63-MB-CENSUS]]); the numbers in [[03-Results]] for consensus refinement are not a multi-body baseline. The I62 timing receipts used CPU fallback reconstructions ([[I79]]). The source reviewed is `relion-opt-v11` (`3701edcc`), except for the separate I60 logging branch and H5 donor explicitly named in their issues.

- **Current candidate: `opt/int20`** (`51eaff78`, [[EXP-INT20-MB]]) = `opt/int19` + [[I72]] G1 (other-body sum on the GPU, default) + [[I91]] (one projector copy) + [[I61]].
  - L3-MBRIB v3: 763.8 s against 1,715.2 s for the control (2.25×) and 798.1 s for `opt/int19`.
  - Every per-body gate passes against both, and every same-call check is clean.
  - The joined pass is 425 of 764 s and device-saturated.
- **Lineage, each qualified on L3-MBRIB:**
  - `opt/int15`: 1.91×;
  - `opt/int17`: 2.07–2.09× ([[EXP-INT17-MB]]);
  - `opt/int18`: 2.15–2.26× ([[EXP-INT18-MB]]);
  - `opt/int19`: 2.15× on v3 ([[EXP-INT19-MB]]; [[I86]] slices 2–6).
  - The [[I88]] dispatch guard and the slice-2 shared-memory guard are included.
- **Closed 2026-12-10 (roadmap completion pass):**
  - Accepted:
    - [[I72]] G1. The G2 device tail stays opt-in: it is neutral on the Ada, where double cuFFT competes with the other follower.
    - [[I91]]: the 288 px two-follower run that ran out of memory now completes.
    - [[I61]].
    - [[I65]]: FD3 check 0 mismatches in 130 M scores, and no policy moves a pose beyond the repeat floor.
    - [[I70]]: I60 logging is correct in multi-body.
  - Rejected:
    - [[I75]]: the overlap variants are now read by I72-G1 on the device.
    - [[I90]]: smaller per-body boxes lose up to 0.5–0.6 Å under a matched scorer.
  - Parked on measured ceilings:
    - [[I68]]: ≤ 2% of L3;
    - [[I84]]: CTF preparation ≤ 1%;
    - [[I73]], [[I69]], [[I74]], [[I76]]: no benefit on this fixture.
- **Waiting for the user:**
  - [[I81]], [[I83]], [[I87]] need the P100/Haswell cluster: a native profile, or production logs. [[I72]] G2 should be re-evaluated there (FP64-strong).
  - [[I80]] needs the cluster job files of the expensive beta-gal/ribosome runs: locally, each trajectory has at most one cheap rebound update.
  - [[I89]] needs a scientific decision. Per-body sampling would keep the head at order 4 (est. −10% of L3), but its effect on quality is unknown.
- Fixture and baselines: [[I62]], [[EXP-I62-BASELINE-288]], v3 restart [[EXP-I62-RESTART-V3]]; census [[EXP-I63-MB-CENSUS]]. All subtraction work preserves the stock in-place target-body order and `pointer_body_overlap` semantics.

![[Issues.base]]
