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

### MotionCorrection robustness — reported bug (open)

- [[I98]] — reported 2026-12-13: with `--use_own`, one corrupted micrograph aborts the whole MotionCorrection job via `REPORT_ERROR` on the image/gain-size mismatch (`src/motioncorr_runner.cpp:1229`), so no output STAR or `logfile.pdf` is written. Requested fix: skip that micrograph, continue with the rest, and make a warning naming it in the error log; keep a clear fatal error when the gain is globally wrong or needs rotation. Source trace and acceptance criteria are in [[I98]]. No code change, test or run yet — state `backlog`, decision `pending`, verification outstanding. Robustness, not a CUDA speedup or 10× ledger item.

### MPI reference transforms — fixed and verified (v18)

- [[I99]] — reported 2026-12-14: the ` + Transforming references ...` step consumed a lot of memory and jobs with multiple MPI ranks were killed; tested in CTF refine. **Fixed and shipped in [[06-Releases#v18 — relion-opt-v18|v18]]:** only the MPI leader builds the two Fourier projectors and broadcasts them to the followers (`RELION_I99_REF_BCAST=0` restores the old per-rank transform); covers CTF refine and Bayesian polishing, serial programs and recombination-only resumes unchanged. The "already fixed in particle polishing?" check was negative at intake — the v14 patch only skipped projectors on resumes ([[POL-M04]], [[POL-M05]]) — and is now superseded by this fix. Verification: [[EXP-I99-REF-BCAST]] records exact output parity across serial and 2/3/4-rank arms plus the same-binary control and the v17 binary, CTF transform-phase whole-node peak −35.3% at 2/3 ranks (6.398 → 4.139 and 9.597 → 6.207 GiB), CPU/CUDA archive builds, dispatch/engagement, cubin and Ada-regression gates PASS. State `closed`, decision `accept`. Memory/robustness, not a CUDA speedup or 10× ledger item; per-rank projector copies and per-node read-only sharing remain open under [[POL-M05]].

### MPI projector distribution — fixed and verified (v19)

- [[I100]] — reported 2026-12-14: CTF refinement with v18 still OOM-killed on production data (job 680351, 600 px, 64 GB nodes, 10 ranks / 5 per node; `run.err` shows a 512 MiB `RELION_MPI_MAX_SIZE` broadcast chunk failing), at a different step from [[I99]]. Diagnosis: the missing ` + Reference projectors built on rank 0 and broadcast to N ranks.` marker placed the kill in `loadAndDistributeReference`'s distribution loop; each rank holds a 25.96 GiB projector pair at this box size, so even 2 ranks/node plus particle stacks hit the cgroup. **Fixed and shipped in [[06-Releases#v19 — relion-opt-v19|v19]]:** rank 0 builds the two Fourier volumes directly into a cache file next to the postprocess STAR; all ranks map it read-only, so one physical copy per node. `RELION_I100_NODE_SHARE=0` restores v18's per-rank copies; file/mmap failure falls back. Verification: [[EXP-I100-NODE-SHARE]] records a 400³ reproduction where the v18 control was OOM-killed at 4 ranks (23.875 GiB) while v19 stayed flat at 12.141 GiB, exact `particles_ctf_refine.star` / tracks / FCC / polished-stack parity across 1–4 ranks and the v18 binaries, CPU/CUDA archive builds, dispatch/engagement, cubin, Ada-regression and memory gates PASS. State `closed`, decision `accept`. Memory/robustness, not a CUDA speedup or 10× ledger item.

### CPU Bayesian polishing — released in v20; all POL issues closed

**Requested 2026-12-16: 1000 movies/hour in motion fitting on one R430 node — completed and verified on the cluster (user-reported).** The user ran candidate `9cbd788c` on the R430 nodes and reported a **40× speed-up** of the fitting step. Released as [[06-Releases#v20 — relion-opt-v20|v20]] (`relion-opt-v20`, v19 + net POL-M05/M09/M10/M11 change). Design and local evidence: [[POL-M11]], [[EXP-POL-M11-FIT]], [[EXP-POL-M11-REVIEW]], [[EXP-POL-M11-PLACEMENT]].

**Issue closure (2026-12-16 vault cleanup):**
- Accepted and shipped: [[POL-M01]], [[POL-M02]], [[POL-M03]] (v14), [[POL-M04]] (v14, with [[I99]]/[[I100]]), [[POL-M05]], [[POL-M09]], [[POL-M10]] and [[POL-M11]] (v20).
- Parked, not implemented: [[POL-M06]] (tiling), [[POL-M07]] (global FCC/B-factor stage, not limiting) and [[POL-M08]] (non-default `--first_frame` unverified; listed as a v20 limit).
- The job-by-job cluster OOM history (jobs 681896, 682131, 682355, 682619, job030/031, cgroup probe 40248, Slurm accounting) is preserved verbatim in [[Backlog-CPU-Polishing-pre-v20]] and, in part, in [[POL-M05]]. The NEON transfer assessment is in [[NEON-Polishing-Transfer]] and [[POL-M10]].

**Open follow-ups (no issue open):**
- No masked-FSC result for a refinement after v20 polishing was supplied.
- Frame recombination speed is unchanged.
- The GCC 7.4 build outcome was not reported.
- Reopen as a new POL-M ID if any of these become a request.

### Haswell/P100: unchanged iteration time despite lower GEMM utilization

- **Native v16 follow-up ([[I81]]):** [[EXP-I81-V16-P100]] identifies the order-8 local-search cliff at it23, outside GEMM. Next: separate Pascal fine/wavg/scalar BP time from pooled reads, host/CUDA waits and follower idle time on wide iterations. Keep the earlier global GEMM question separate and defer optimization until the measured cost identifies the target.

[[I85|Inverse-noise grid reuse]] shipped in [[06-Releases#v12 — relion-opt-v12]] after three strict local FSC passes and a 600 px extraction smoke. [[I81|Production-only handoff]] is the normal 600 px, ~500k-particle ribosome refinement on P100; [[EXP-I81-CLUSTER-WALL]] records the two completed jobs on different allocations and v12 queued. No separate cluster profiling is required. [[I82|Ordered bitmap fine-job setup]] and [[I60|actual Fourier-window logging]] shipped in [[06-Releases#v13 — relion-opt-v13]] after exact live parity and local scientific qualification; no crop change or credible wall gain claimed. [[A7]] owns exact packing/layout tuning; [[I87]] tracks a separate bounded coarse snap-down only if a measured batching crossover justifies changing bandwidth. Defer [[I84|device CTF]] and [[I83|device coarse-to-fine handoff]] until the stage evidence justifies them. Keep GEMM, rescoring, sampling and layout fixed during comparisons. [[C1]] owns portability. **Hardware consideration (2026-12-13, [[EXP-HW-ROOFLINE]]):** replacing the P100s with RTX 4060 Ti 16 GB (2.37× FP32, 0.39× DRAM bandwidth, 8× L2, TF32 tensor cores) is assessed as likely favourable for the shipped FP32 path because the hot kernels are L1/TEX-, L2-, occupancy- and host-round-trip-bound rather than HBM-bound; the P100 cannot run the sm_89-qualified TF32/BP8/BB7/A7 paths. Risks: 4060 Ti is PCIe 4.0 x8, so in gen3 Haswell nodes it links at gen3 x8 (≈half the P100's gen3 x16), which matters for the round-trip-bound loop; no ECC; 8 GB variant unsafe for ribosome boxes ([[EXP-I95-PROJECTOR]]); cluster CUDA 11.1.1 predates the C1 CUDA 12 Pascal toolchain. Diagnostic assessment only — a matched native A/B on the same fixture/build/flags is still required before a hardware decision; no cross-GPU timing claim.

### Multi-body ribosome refinement

- **Local-search follow-up:** [[I96]] is the Pascal-specific BP8 qualification (v16 diagnostic patch linked into native `sm_60` MPI executable; P100 runtime pending); [[I97]] targets the fine-posterior handoff on both architectures; [[EXP-I97-SHIFT-REPLAY]] rejected converting an already-dense posterior to CSR on Ada, leaving direct handoff from GPU fine weights open. [[EXP-I96-PASCAL-BP8]] records the kernel compile and archived Ada regime split. The [cluster A/B runbook](tools/slurm/v16-p100-bp8-i72-test.md) also covers the independent [[I72]] G2 trial on stock v16 for earlier subtraction-heavy body passes.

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
