---
type: "experiment"
id: "EXP-I99-REF-BCAST"
title: "Single-rank reference transform: MPI memory and exact-output qualification"
issues: ["[[I99]]"]
kind: "qualification"
test_layer: "CPU stage"
fixture_id: null
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "Exact parity of particles_ctf_refine.star, tracks.star, three FCC maps and polished-stack pixels/header/STARs across serial, 2/3/4-rank candidate and =0 same-binary control; v17-vs-v18 CTF output identical; no masked-FSC/final-map gate run or claimed"
performance_verdict: "Memory/robustness, not a speedup: CTF transform-phase whole-node peak 6.398 -> 4.139 GiB at 2 ranks and 9.597 -> 6.207 GiB at 3 ranks (-35.3%); polishing cold total CPU 54.66 -> 31.24 s at 4 ranks (-42.8%) from removing duplicate FFT work; no wall-time or 10x credit"
provenance: "Committed wp/I99 7b908952 and 0e985efc, cherry-picked to release/relion-opt-v18 (ceb0f9c6, 63cf6e02) plus release docs dccc9bdd; CPU/CUDA archive builds from the exported git archive; same-binary RELION_I99_REF_BCAST=0 control"
source_shas: ["175731e2c0a38e9e76fa0eef8e1e191578b94fa2", "7b908952dec791ab4370ed3ee1faa373b47aff7a", "0e985efc0ef4bb364a63d0ff0c37212e54fa58b1", "dccc9bdd11e227147172ffc1811a5fadaa61bb05"]
artifact_paths: ["runs/I99/ctf-accept/all-receipts.json", "runs/I99/ctf-final/all-receipts.json", "runs/I99/ctf_acceptance.py", "runs/I99/bin/executables.sha256", "runs/I99/source.sha", "runs/REL18/source.sha", "runs/REL18/relion-opt-v18.tar.gz.sha256", "runs/REL18/cpu-version.txt", "runs/REL18/cuda-version.txt", "runs/REL18/cubins.txt", "runs/REL18/gates.log", "runs/REL18/gates.sh", "runs/REL18/ctf-archive/all-receipts.json", "runs/REL18/engagement/default/run.log", "runs/REL18/engagement/optout/run.log", "runs/REL18/regress/v17/run.log", "runs/REL18/regress/v18/run.log", "runs/REL18/bin/executables.sha256", "runs/REL18/bin-cuda/executables.sha256"]
---

# I99 single-rank reference transform — qualification

## Plan

One allowed variable: whether `ReferenceMap::load` builds the two padded Fourier projectors on every MPI rank (v17 and earlier) or only on the leader with the resulting Fourier volumes broadcast to followers (I99 candidate). Control = same binary with `RELION_I99_REF_BCAST=0`; independent reference = the v17 release CPU binaries. Two fixtures, both 256³ double precision, pad 2: the beta-gal CTF refine inputs (`Refine3D/job019/run_data.star`, `PostProcess/job021/postprocess.star`, half maps and mask; beamtilt + aberration fits) and the [[FIX-POL-CPU-922371]] polishing cold and recombination-only resume fixture. Rank/thread layout 1/2/3/4 MPI ranks, `--j 4` (CTF) or 8 (polishing), Open MPI 5.0.7, no GPU.

Primary metric: whole-node peak RSS summed over live `relion_*` processes during the ` + Transforming references ...` phase, plus per-rank `VmHWM`. The harness `runs/I99/ctf_acceptance.py` reads stdout line-buffered for phase markers and samples `/proc/<pid>/status` every 20 ms; `bench.py` records total CPU and exact normalized output hashes. Stopping rule: ship only if all arms exit 0, every output is byte-identical across arms, the serial path is unchanged, and the whole-node transform peak no longer scales at ~3.2 GiB per rank.

## Run receipts

- Candidate: `wp/I99` @ `7b908952` then `0e985efc` (CPU-only CMake build, `CUDA=OFF`, `DoublePrec_CPU=ON`, targets `ctf_refine ctf_refine_mpi motion_refine motion_refine_mpi`); `runs/I99/source.sha`, `runs/I99/bin/executables.sha256`. Qualified commits cherry-picked into `release/relion-opt-v18` as `ceb0f9c6`, `63cf6e02`, plus version/docs `dccc9bdd` (= tag `relion-opt-v18`).
- CTF campaign `runs/I99/ctf-accept/all-receipts.json`: 7 arms (opt-out 1/2/3 ranks; candidate 1/2/3/4 ranks). Exact `particles_ctf_refine.star` digest `7d54ae5fa05df4b1087388ad15271ccacdc1671f8ebbf3c04b5083c35d3f73c7` in all 7. `runs/I99/ctf-final/all-receipts.json` repeats 1/4-rank candidate and 3-rank opt-out on the final build with the same digest.
- Polishing cold `runs/i99-polish/logs/*.json` (campaign tree): 7 arms; `tracks.star`, `FCC_cc.mrc`, `FCC_w0.mrc`, `FCC_w1.mrc` each have one distinct hash across all arms. Resume `runs/i99-polish-resume`: exact stack pixels/header, matched STARs and frame B factors at 1/2/4 ranks with `Skipping reference transforms (no motion fitting needed).` ([[POL-M04]] path preserved).
- Installed v18 archive executables (`runs/REL18/bin/executables.sha256`): `runs/REL18/ctf-archive/all-receipts.json` repeats 1/3-rank candidate and 3-rank opt-out with the same digest; `runs/rel18-polish` repeats cold/resume with hashes equal to the candidate receipts.
- `runs/REL18/gates.log`: dispatch mode test (default + `=0`), engagement counters on installed binaries (`transforms=1 bcast_markers=1` default vs `transforms=1 bcast_markers=0` opt-out; followers are `verb=0` so per-rank VmHWM is the engagement counter), v17-vs-v18 Ada refinement regression (identical `CurrentResolution=` and Angstrom lines, last resolution 8.31724 Å), v17-vs-v18 CTF refine parity (same digest), and installed-archive memory/parity gate. Exit 0.
- Archive builds: clean non-Git CPU build/install reports `5.1.1-relion-opt-v18` with no commit suffix, four CPU tools plus `refine`/`refine_mpi` installed, `--reference_threads`/`--skip_log_pdf` intact, FFTW threads linked (`runs/REL18/cpu-version.txt`, `cpu-ldd.txt`). Clean non-Git CUDA build with `CUDA_ARCH=60;89`, CUDA 12.9.86 and `PASCAL_FP32_GEMM=ON` reports `5.1.1-relion-opt-v18` and 7 `sm_60` + 7 `sm_89` cubins (`runs/REL18/cuda-version.txt`, `cubins.txt`).

## Comparison and conclusion

| CTF transform-phase whole-node peak | 1 rank | 2 ranks | 3 ranks | 4 ranks |
|---|---:|---:|---:|---:|
| v17 / `=0` control | 3.187 GiB | 6.398 GiB | 9.597 GiB | (13.4 GiB linear) |
| I99 candidate | 3.187 GiB | 4.139 GiB | 6.207 GiB | 8.276 GiB |

−35.31% at 2 ranks and −35.33% at 3 ranks. Per-rank `VmHWM`: 3.199 GiB on the leader (padded real/complex FFT scratch plus two projectors) versus 2.456–2.458 GiB on each follower (projectors only, no FFTW plans or scratch); the control has 3.199 GiB on every rank. The leader log prints ` + Transforming references ...` once and ` + Reference projectors built on rank 0 and broadcast to N ranks.` once.

Polishing cold fixture, total CPU across ranks (work deduplication, not wall time): 4 ranks 54.66 s (control) → 31.24 s (candidate), −42.8%; 3 ranks 36.80 → 21.50 s; 2 ranks 21.64 → 14.61 s. Cold `reference_transform_s` 5.65 → 3.66 s on the installed 4-rank arm. Wall times are similar (4-rank cold 7.09 vs 6.62 s); the broadcast adds a small startup cost and the memory gain is the deliverable, so no performance or 10× ledger credit is taken. FSC/quality: output parity is exact on these fixtures; no masked-FSC crossing, final-map or production 1600³/P100 measurement was run, and [[POL-GATES]] performance decisions do not apply beyond scientific parity.

**Limits.** Each rank still holds its own copy of both Fourier projectors for prediction, so steady-state projector memory still scales with rank count; per-node read-only sharing ([[I99]] design 2, [[POL-M05]]) remains open. On a node with many ranks the transform-phase saving is ~35% under this 256³ pad-2 mixture; the production 1600³ pad-2 mixture has a larger scratch/projector ratio, but that was not measured. Broadcast uses `MpiNode::relion_MPI_Bcast` chunking; no new dependency or user-facing flag. Serial programs, recombination-only resumes and CUDA refinement/classification paths are unchanged.
