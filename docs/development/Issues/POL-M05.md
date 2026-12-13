---
type: issue
id: POL-M05
title: Reduce polishing peak RAM for one MPI rank per 20-core socket
area: cpu-polishing
state: active
decision: pending
milestone: now
priority: 1
owner: architect
blocked_by: []
work_packages: []
test_environment: "[[05-Test-Environment]]"
test_ids: []
fixture_id: FIX-POL-CPU-922371
base_sha: afdd81670886e26362bd9d6d006f3e06ab481765
---

# POL-M05 — Two ranks on 64 GB dual-socket nodes

## Rationale

User reports 34.2 GB per rank on a 64 GB node (40 cores, two 20-core sockets). Two ranks need under 32 GB each even without overhead; a 29–30 GB per-rank target leaves 4–6 GB for node overhead in the same units. The phase at which 34.2 GB occurs is not known, nor whether it is a peak or a steady-state scheduler sample. The earlier actual-1600³, pad-2, double estimate in [[POL-M04]] is not this job's measured footprint; find its actual reference geometry, pad, precision and phase before projecting.

## Designs

First test exact reference lifetime savings. `ReferenceMap::load` retains an input mask past applying it, first real half-map past its FFT, and uses a temporary masked copy. Inspect and release only dead buffers, with no change to arithmetic, padding, projector precision or per-particle FFTs. On a recombination-only resume, the bigger earlier win is to skip the projectors entirely ([[POL-M04]]). `FrameRecombiner::process` has separate live full-frame Fourier windows and sums; `MotionEstimator` retains multi-frame Fourier and correlation data. If the cluster peak is in either, measure that phase and target buffer lifetimes there rather than re-counting startup savings.

## Work package

Control `dae44126c96794b4804e2042cd8ec57b132d836c`; `motion/rank-ram` in a separate campaign worktree. Per-process peak RSS on the masked 256³ double/2× fixture in independent invocations (`ru_maxrss` across multiple subprocesses in one Python process would falsely carry a larger previous peak). Require exact tracks and all FCC payloads with same flags, plus native resume outputs unaffected. Compare saved bytes at the measured geometry, not one fixed cluster estimate. For cluster transfer require whole-node/job memory peak with both ranks and one per socket, phase-specific logging, exact job argv and a production check. Do not touch the active job or prescribe oversubscribed cold ranks.

## Evidence and decision

Accept `fa76a8dfcb8ce79c18251b373b7335edabc5bec9` in the isolated low-RAM candidate; [[EXP-POL-RAM]] verifies 3509.36→3253.51 MiB cold (255.85 MiB less) at a 256³, masked, double, pad-2 reference. Tracks and FCCs matched exactly, including MPI; recombination-only skip and particle outputs were unchanged. Stock vs previously patched resume on the same proxy fixture independently peaked at 3.427→0.675 GiB by avoiding unused projectors. That is not a new cold gain. [[EXP-POL-V14-RELEASE]] checks that the same path survives the archive build/install.

## Production observation and next gate

2026-12-10, user report: built and running v14 on the cluster with four MPI ranks per node, 13.7 GB reported memory, and about 400% CPU per rank versus about 100% previously. This is an in-progress observation, not a controlled comparison. The 13.7 GB metric's scope, time, units/accounting and peak versus snapshot are unknown; do not compare it directly with the earlier 34.2 GB/rank. Check the job's `note.txt` and log: `Skipping reference transforms (no motion fitting needed).` confirms that no projectors were allocated on an entirely recombination-only continuation; `Transforming references ...` and `Reference projectors ready.` confirm a full build, with `Reference FFTW threads: N` showing the requested/selected startup FFT path on the reporting rank. Cold v14 still keeps both Fourier projectors on every rank that builds them; the input lifetime savings depend on map geometry and do not remove the fitting or recombination peaks. Confirm whole-job-step peak on each node (scheduler or cgroup, not the largest task’s RSS) and log phase before increasing density or transferring it to a fresh run. The ~400% is consistent with four CPU-equivalents per busy rank, not evidence of a 4× end-to-end wall gain.

Source lifetime clarification: v13’s reference mask is a `ReferenceMap` member, so v14 also releases one unpadded volume that used to remain live during later phases of a masked fresh run (`reference_map.h:51`, `reference_map.cpp:134–151`, and the v13/v14 diff). The larger per-movie fitting/recombination buffers themselves are unchanged. No later-phase production RSS delta is measured.

**Current GUI template:** `MotionRefine-speedup/polish_submission_autobind.sh` supersedes both fixed-layout drafts. Keep the original Additional SBATCH arguments hook (`XXXextra2XXX`), but no Extra 1 or fixed node count. The user supplies `--ntasks-per-node` and `--cpus-per-task=3` in that field. In the GUI set the total MPI ranks and threads per rank, with `--j` at most the allocated CPUs per rank. For eight on one node, choose MPI 8, threads 3 and `--ntasks-per-node=8 --cpus-per-task=3` (24 requested CPUs/node); MPI 16 with the same SBATCH flags uses two such nodes. The template does not add memory or exclusive-node overrides.

Local Open MPI 5.0.7 widened a taskset-only launcher mask even with its binding disabled. The template uses the awarded Slurm task counts and takes one disjoint `--cpu-bind=threads` mask per task in a non-MPI `srun` step, then applies and checks the mask on the matching Open MPI rank. `verify-polish-autobind.py` exercises 4 and 8 ranks/node, varied thread and CPU counts, uniform and partial second nodes, and rejection of undersized or overlapping masks. Real local Open MPI/taskset verified disjoint noncontiguous masks at 4×3 and 8×2 (the container cannot provide 24 distinct CPUs for an 8×3 smoke). Slurm itself and production memory/throughput remain unverified.

**Binding-disabled cluster transfer:** user reported `Polish/job052/run.err`: Slurm lacks CPU binding and the node102 probe returned `0-39` where a rank needed 5 IDs. The original guard stopped before `mpirun`. The same template now has a whole-node fallback: split distinct online CPU IDs only when `SLURM_JOB_CPUS_PER_NODE` grants the entire online set and every local probe sees exactly that set. A broad process mask alone never authorizes pinning a partial allocation. The RED check reproduced the old failure; GREEN tested 8×5 on simulated 40-CPU Slurm, partial-allocation refusal, mixed nodes and ordinary bindings, plus real local MPI/taskset applying four separate five-CPU masks with a simulated scheduler. No change to the CPU/thread guard or memory request; no cluster rerun or evidence of production success yet.

Next RAM screens, conditional on the peak phase (v14 source):

- Recombination: fuse streamed window FFT/shift/dose accumulation to avoid materializing `fullFrame[p][0]` alongside `sumStack` (`motion/frame_recombiner.cpp:318–378`; `spa_extraction.h:132–142`). Keep the exact per-particle frame order; resize scratch per thread instead of per particle. For example, 100 × 1600 × 801 double-complex coefficients are 2.05 GB of current-frame output, before subtracting worker scratch; not a prediction for the cluster. A separate dense weight table is 0.410 GB at `s_out=1600`, 40 frames, double RFLOAT (`damage_helper.cpp:648–689`); explore exact reuse by geometry or radius-squared weights with [[POL-M07]]. The polished real output stack is a different peak candidate (`frame_recombiner.cpp:380–423`).
- Fitting: `micrograph_handler.cpp:441–483` and `movie_loader.h:102–135` retain a corrected raw stack during extraction; `motion_estimator.cpp:406–445` then holds multi-frame Fourier observations and correlation maps. Stream corrected pages through extraction first if that phase peaks; preserve gain/defect handling, whitening, FCC accumulation and the global motion prior. If the peak is later, target the fitting buffer overlap instead. Confirm non-default first-frame semantics before changing the stream ([[POL-M08]]).
- Cold reference build: quantify from actual half-map grid, `--pad`, and CPU precision; only then rank exact FFT scratch reuse versus sharing read-only projectors per node. See [[POL-M06]] for why physical tiling was parked.
