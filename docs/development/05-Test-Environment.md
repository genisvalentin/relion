# Test environment — subagent quickstart

Read this with the owning issue. Its work package selects fixture, recipe, base/candidate and allowed changes. This page describes known testbed capabilities, not a live resource check or authorization to run.

**Landmarks:** testbed root `/opt/relion-opt-tools/testbed`; source Git `src/relion`; per-issue paths `src/wt/<issue>`, `builds/<issue>`, `runs/<issue>/<campaign>/<arm>`. Shared fixture data and historical outputs are **read-only**. Build only in your assigned fresh directory. Recorded benchmark host: RTX 2000 Ada Laptop (sm_89, 8 GB, driver 595.99.02), Core Ultra 7 165H, container allowance 20 CPUs / 24 GiB; CUDA 13.2 at `/opt/cuda/current`, GCC 14, CMake 3.26, OpenMPI 5.0.7, FFTW 3.3.10. Preflight actual quotas, CUDA dispatch/cubin, free artifact storage and executable hash; do not assume the saved inventory matches your session.

**Fixtures:** [[FIX-BG-L2]] (regime subsets), [[FIX-BG-L3]] (primary code accounting), [[FIX-RIB-30K]] and [[FIX-HA-50K]] (transfer, only where the tested path engages), [[FIX-PFCRT-17K]] (candidate: low-SNR membrane protein, broad posteriors at high resolution). Historical attempts are in [[EXP-FIXTURES]]. Set `TMPDIR` to disk-backed testbed/assigned scratch; set `LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}` for these saved CUDA builds. Pinned code-only layout is n3/j4, no MPS, baseline flags; serial L2 uses j4 unless the issue calls out a separate coverage case.

## Container network (2026-12-03)

The Hermes sandbox container must use the host network: `--network=host` in `terminal.docker_extra_args` of the software-architect profile (next to the GPU/profiler flags). On Podman's default bridge (`10.88.0.0/16`) the container loses all egress while the host's Cisco Secure Client VPN is connected (forwarded traffic is dropped; host programs still work), which blocked [[FIX-PFCRT-17K]] acquisition. The setting only applies to a newly created container: remove the old one (`podman rm -f <id>`) and restart Hermes, never while a run is active. Preflight before any download: `timeout 8 bash -c 'echo > /dev/tcp/1.1.1.1/443'`; with host networking `/proc/net/route` no longer shows the `10.88.0.1` gateway. Fallback without egress: download on the host into the shared `/opt` path; the acquisition scripts accept already-present payloads and verify them locally.

## CPU Bayesian polishing

See [[FIX-POL-CPU-922371]] for the isolated worktree, the streamed-frame, reference and finalization recipes, and their stage-only acceptance checks.

## Available tests

| Test ID | Entry point / recipe relative to testbed | Completion and scoring |
|---|---|---|
| L0-POSTERIOR | `phaseM/h0/README.md` and `phaseM/h0/selfcheck.py` | Pose smoke is not calibrated posterior coverage. See [[I07]] and [[POL-GATES]] before using any M gate. |
| L1-COARSE | `l1bench/README.md`, `l1bench/capture_l2.sh`, `l1bench/replay_diff2.sh` | Saved capture/manifest and reported ≤1e-4 per-output relative tolerance for legacy non-CC coarse only. Integrated capture is separate work; see [[I21]]. |
| L2-G2, L2-G3, L2-L4, L2-L5, L2-RE2 | `fixtures/regimes/{G2,G3,L4,L5,RE2}.sh` with `RELION_BIN` and fresh `OUTDIR`; `tools/run_regime.sh` for supported repeat layouts | Require recorded `EXIT_CODE 0`, expected runtime outputs and actual backend; compare with `tools/compare_runs.py` using `fixtures/thresholds_pad1.json`. Argument patterns in `tools/README.md`; reports name subset, regime and repeats. |
| L2-SMOKE | Focused GPU test: use the issue’s branch-specific qualification recipe, not a universal launcher. For Q6 use the saved diagnostic/smoke scopes in [[EXP-Q6-GRID]] and [[EXP-Q6-PARITY]]; Q5 masks use `runs/Q5-correctness/helical_smoke.py` for reference. | Require intended CUDA path and fallback/controls where applicable. Save CTest/sanitizer or path-specific receipts. No L3 credit. |
| L2-K1-REPLAY | `wp/I21-capture` `tests/i21_build.sh`, then `tests/i21_capture_qualify.sh runs/I21/<fresh>` (G3 serial and L5 MPI sub200; capture on/off/off2 plus replay), or `tests/i21_replay_all.sh` to rescore existing captures | Capture-neutral poses; every capture replays through `d2c_tiled::run` with identical geometry, finite values, identical argmin, and error within `ksplit·2⁻²⁴·|value|`. Qualified for config 50 only ([[EXP-I21]]). |
| L2-MBSMOKE | [[FIX-RIB-MB6K]]: `runs/I62/replay288.py runs/I62/<fresh> --updates 1`; saved 240-particle two-body native smoke in `runs/I62/smoke-two-body-r1/`. | Pin the checkpoint and binary, verify CUDA on both followers, unchanged half labels, body STAR tables and independent half maps. `--unsubtracted-reconstruction` covers the alternate reconstruction route. No final quality/timing credit. |
| L3-MBRIB | [[FIX-RIB-MB6K]]: same frozen 288-grid restart, native n3/j2, `runs/I62/replay288.py runs/I62/<fresh> --updates 45` for a control or issue-specific pinned candidate wrapper. | Native convergence + original half labels + three final independent map pairs; score each body with the same mask and `tools/fsc_metrics.py --gate` against the matching `native-a` body. Report first-crossing rule, recrossings, arithmetic vs quality verdict and exact fixture scope. [[EXP-I62-BASELINE-288]] has the native repeats (scientific control); `runs/I79/control-r1` is the timing control without `CUDA_DISABLE_PTX_JIT` ([[EXP-I79-PTXJIT]]). |
| L3-BG | `fixtures/L3.sh` with `RELION_BIN` and `OUTDIR`; `tools/postproc.sh` | Check MPI child status, CUDA dispatch and both half-maps before scoring. Use matching postprocess/map inputs and `tools/fsc_metrics.py --gate CONTROL CANDIDATE`; score scientific reference separately if called for. |
| L3-TRANSFER | Use the chosen fixture's frozen argv/working directory, and use per-arm postprocessing from its documented recipe. For Q6 ribosome use the saved `runs/Q6-ctf-transfer/plan.json` as the exact argv/env/postprocess template and `runner.py` as reference; **do not launch in the saved directory**. See [[FIX-RIB-30K]]. | Preserve fixture, assignments, mask and launch layout. Write fresh arms, check exit/dispatch/final half-maps, score against matched control and pinned reference. Confirm targeted feature engages. |
| CPU-REF-MPI | [[I99]]: `runs/I99/ctf_acceptance.py` (small beta-gal CTF refine fixture root `runs/I99/fixture-ctf`, 1–4 ranks, `--parity`) plus the campaign `bench.py --cold` / `--expect-skip` on [[FIX-POL-CPU-922371]]; same-binary controls `RELION_I99_REF_BCAST=0`, `RELION_I100_NODE_SHARE=0`. [[I100]] adds `runs/I100/reproduce.py` with the synthetic 400³ pad-2 fixture `runs/I100/fixture400` for 1–4 rank memory/cgroup reproduction. | Exact normalized `particles_ctf_refine.star`, `tracks.star`, three FCC maps and polished-stack pixels/header/STARs across all arms; per-rank `VmHWM` and transform-phase whole-node peak receipts; leader-only / shared-read-only engagement markers; serial path and recombination-only skip unchanged. Qualified in [[EXP-I99-REF-BCAST]] for v18 and [[EXP-I100-NODE-SHARE]] for v19. CPU-stage memory/parity only, no L3/FSC credit. |

**Lock order:** heavy builds and scored benchmarks take `/tmp/relion-opt-build-or-bench.lock` first (e.g. `flock /tmp/relion-opt-build-or-bench.lock …`); GPU work uses `gpu_lock.sh` inside that lock. Do not bypass busy detection or time concurrent builds/CPU-heavy jobs. Keep lock wait out of wall timing. Existing helpers may already acquire the GPU lock; do not acquire it twice. Use `cuobjdump`, Compute Sanitizer, Nsight Systems/Compute and `tools/README.md` as applicable; diagnostic/profile runs are not scored timing. Preserve separate refinement, postprocess and scorer exits; `L3.sh` and the L2 wrappers printing `EXIT_CODE` does not guarantee the shell’s exit is the child’s exit.

**Capture gaps:** `L1-COARSE` is the legacy test ID. Integrated K1 capture/replay is registered as `L2-K1-REPLAY` ([[I21]], [[EXP-I21]]; config 50 only); [[I23]] owns its consumer acceptance. Stage-matched fine capture belongs to [[A5]], and weighted-sum/BP capture to [[I51]]. Use their pinned recipes once available, not the legacy coarse entry.

**Add a new test:** specify the missing coverage in the issue, and keep first-use diagnostics in the experiment. Add a stable test ID here only after recording the reusable launcher, fixture, expected artifacts, scorer and qualification; update the protocol version if semantics change. Do not rewrite an old receipt to point to a revised test. See [[Experiment-template]] and [[POL-GATES]].

See [[POL-INTEGRATION]] when a measured local speedup does not change full-refinement wall time.

## Storage and retention (cleanup 2026-11-24)

At the user's request, `/opt/relion-opt-tools` was cleaned from 98% to 72% full: 492 GB freed. Manifest and script: `testbed/reports/cleanup-2026-11-24/{cleanup.py,manifest.tsv,apply.log}`.

- **Run maps:** all `.mrc`/`.mrcs` in `testbed/runs` were removed. Star files, logs, JSON receipts and `pp/postprocess.star` remain, so FSC gates and earlier experiment numbers stay checkable. **Kept:** the final maps (`run_half{1,2}_class001_unfil.mrc`, `run_class001.mrc`, `pp/*.mrc`) of the pinned references `runs/L3/baseline_pad1`, `runs/EMPIAR-10028/baseline-30k-r1` and `runs/EMPIAR-10097/baseline-50k-r1`. Going forward, delete a campaign's maps once it has been scored.
- **I62 retention exception** (v1 restart halves and replay checkpoints lost on 2026-12-09, see Disk hygiene rule): keep [[FIX-RIB-MB6K]] inputs, the complete numbered split-half restart, both final independent pairs for every body, and the numbered checkpoints needed for I63 early/late replay. Do not sweep this fixture/campaign as ordinary scratch.
- **Datasets:** removed the retired EMPIAR-10256 ([[EXP-FIXTURES]]) and EMPIAR-13510 ([[I32]]) together with their runs. Also removed superseded parent subsets (10k for both, 10097 30k) and download fragments (`ranges/`). The fixture stacks `EMPIAR-10028/30k/subset.mrcs` ([[FIX-RIB-30K]]) and `EMPIAR-10097/50k/subset.mrcs` ([[FIX-HA-50K]]) are self-contained and hash-verified after cleanup; provenance manifests stay.
- **Builds kept:** `I52` (active), `INT3` (`opt/int3`), `INT2-bench` (`opt/int2`, [[06-Releases#v1 — relion-opt-v1|REL-v1]]), `I21-capture` (`L2-K1-REPLAY`), `baseline-bench` and `baseline-prof` (pristine upstream). The postprocess tool `relion-fixed` and its build tree are also kept. 32 deprecated work-package builds were removed; worktrees and branches are untouched, so any of them can be rebuilt from git.

## Storage cleanup: build intermediates and recovery scratch

Removed 15,862 files (8.44 GiB of allocated blocks) under the testbed lock: CMake objects, static link archives and compiler probes; duplicate build-tree tools already present in the v11 Ada/Pascal installs; and scratch MRCs from the completed reference recovery. No run maps, checkpoint pairs, source trees, or toolkit files were removed. Manifest and removal receipt: `testbed/reports/cleanup-latest/{manifest.json,removed.jsonl,apply.log}`.

All 60 recorded build/install binary hashes still match, as do the v11 archive, canonical ribosome/HA reference receipts and I07/I50 artifact receipts. Use the installed v11 trees for ancillary tools; the pared-down build trees retain the benchmark binaries and receipts but must regenerate removed intermediates before a fresh install.

## Disk hygiene rule (2026-12-09)

The shared disk filled and the host crashed. The user deleted files to recover, among them the [[FIX-RIB-MB6K]] v1 restart half maps and the native-a replay checkpoints. The follow-up cleanup took `testbed/` from 374 GB to 18 GB:
- **Run intermediates:** 272.5 GB of maps, particle STARs, traces and `tmp/` dirs, then 13.9 GB of per-iteration model and sampling STARs (`tools/clean_runs.py`).
- **Closed issues:** 7.4 GB of non-script data in run dirs of closed issues; manifest `runs/cleanup_manifest_20261209_closed_issues.txt`.
- **Code and builds:** 119 clean worktrees of decided work packages (`tools/prune_worktrees.sh`; branches kept) and 44 superseded builds pared to their receipts (3.8 GB).

Kept: scripts, text receipts, vault `artifact_paths`, files named in input manifests, `fixtures/`, `datasets/`, and directories marked with a `KEEP` file (L3 baselines, D4 trunks, the TRPV5-50K trunk, I62). `check_vault.py` passes afterwards.

**Rule (user, standing): every test job deletes its intermediates once it is scored.**
- **Harnesses clean automatically.** `runs/I63/census.py` and `runs/I66/l3.py` sweep each finished run with `tools/clean_runs.py`, and `runs/H10/ab.sh` and `runs/TRPV5P/replay.sh` already cleaned. `KEEP_OUTPUTS=1` keeps everything; traced census arms keep the nsys sqlite until the campaign's trace analysis, then the campaign is swept.
- **Disk guards.** Census runs refuse to start below 40 GB free, L3 runs below 60 GB.
- **Checkpoints.** Runs that must keep checkpoints keep only the iterations a planned replay reads, never a whole trajectory.
- **Decided work packages.** Remove the worktree and pare the build to `source.sha` and `executables.sha256`.

## One driver per testbed (2026-12-09)

On 2026-12-09 the testbed owner misattributed its own work (verified from the process registry, session history and Git):
- **A second run of the owner's turn:** between 16:50:53 and 16:51:41 a second run under the owner's session ID handled the same user message. It:
  - opened [[I89]] (`377aff0`);
  - committed the owner's uncommitted [[I86]] slice-3 change (`3ff72844`);
  - recorded INT17 L3 r1 and the smoke fix (`97998c2`);
  - queued the smoke re-run (`proc_c25975ee493a`).

  The process registry lists the owner's session as that process's owner, but none of these messages are in the session's saved history. The owner took the work for another session's and stopped the waiter; the smoke was re-queued and passed.
- **The separate session:** in that window it only committed the [[I81]] cluster templates (`f18415e`, `8b516cd`). Earlier that day it ran three ~10 s GPU census runs for [[I87]] (`runs/I87/rg3-census-r1`, 14:12:56–14:13:25) under both locks. They ran between the I86-S2 build and its U1 runs, so no measurement overlapped.
- **Locks hold across sessions:** `gpu_lock.sh` locks `testbed/gpu.lock` on the shared `/opt` and refuses to start while another compute process is on the GPU.

**Rule (user, standing): one session drives the testbed.** That covers the GPU queue, builds, worktrees and harness scripts. The current owner is named in `testbed/OWNER.md`.
- **Other sessions:** they report proposed testbed actions to the user instead of acting, and change the vault only for their own topic, in atomic commits.
- **Before queuing or committing:** check `ps` for queues you did not launch and `git log` here for commits you did not make. If either appears, stop and ask the user.

## Test policy (user, 2026-12-09)

- **Integration runs: one.** An integration candidate gets a single L3 run to catch problems: gates against the control, check modes in the smoke. No brackets and no repeats. Each issue's own benchmark carries its speed claim.
  - **Earlier runs:** INT17 (two runs plus a native bracket) and INT18 (two runs plus an INT17 bracket) used more; they stand as recorded.
- **No re-runs of completed benchmarks.** v2 results stand as recorded.
- **Future jobs use FIX-RIB-MB6K v3** (the user's new body masks; [[FIX-RIB-MB6K]]).

## Cleanup audit (2026-12-09)

- **Whole-testbed sweep:** `clean_runs.py` over every `runs/*/` except the live `runs/INT18`. Only the completed, shipped [[I82]] campaign still held intermediates.
  - **Deleted:** 1,486 files, 27.5 GB (maps and `*_data.star` in `qual-r1`, `v13-stage`, `screen-r1`), plus the 1.9 GB CMake tree `v13-stage/build/`.
  - **Kept:** `install/` (pinned by `executables.sha256`), `export/`, and every vault-pinned or `*.sha256`-listed file. The manifest is `runs/I82/DELETED_PATHS.txt`.
  - **Result:** 512 GB free.
- **Worktrees:** the clean worktrees of decided or superseded packages were removed (I72, I78, I86d/e/f, I88, INT16, RELV3, RELV4); their branches stay.
  - **Kept:** the release sources (I82 = v13, I85 = v12, Release11 = v11), INT17 and INT18.
- **Builds:** I86, I86b, I86c, I86d, I86e, I86f and INT16 were cut to `source.sha` and `executables.sha256`. Kept: V11-Ada (head control), INT17 (qualified, INT18 bracket) and INT18.
- **Fixture finding:** the restart fixture `runs/I62/baseline-288-r2/native-a` has its `run_body00{1,2,3}_mask.mrc` rewritten when a J14 replay starts.
  - **Content unchanged:** the payload is byte-identical to the masks a fresh L3 run writes; only the header's write time (bytes 248–251) differs.
  - **Not detected by receipts:** neither `restart.sha256` nor `checkpoints.sha256` lists the masks, so a different mask would go unnoticed.
  - **Follow-up (low priority):** add payload hashes of the masks to the restart receipt, or stop replays from writing into the fixture.

## Screening vs claims (2026-11-25)

[[FIX-BG-L3]] run-to-run spread on the current head is low: identical-config arms within ~0.4% ([[EXP-J8]]). **Screen a change with 1–2 alternating pairs** using `tests/l3_pairs.sh` (branch `bench/harness`: env/thread arms on one build, relopt scoring, maps removed after scoring). Extend to ≥ 3 pairs only for a performance claim ([[POL-GATES]]) or when the screen is within the spread. Quality gates apply to every run.

## Analysis tools (2026-11-27)

Read-only reporting over finished runs; neither tool writes into a run directory.

| tool | entry point | what it does |
|---|---|---|
| `refine_report.py` | `testbed/tools/refine_report.py` (docstring = usage; stdlib + numpy) | `table RUN [--md] [--json] [--log-kv TAG]` — one row per iteration: `res_A`, `img`, `hp`, `ang_deg`, `local`, offsets, `d_ang`/`d_off`, no-gain counters, `pmax`, `wall_s`, `cum_s`, `ac`, `sm_mhz`; ladder runs add `stage`. `fsc CURVE... --svg OUT.svg [--md] [--title] [--diff]` — FSC overlays with 0.143/0.5 crossings; `CURVE = [label=]RUN[@final|@final:corrected|@final:masked|@final:unmasked|@final:phase|@gold|@itN|@all]`. `compare RUN... [--from-iter K] [--md] [--json]` — own updates, HEALPix schedule, wall, crossings and Δ vs the first run, AC/clock status. Plots are standalone SVG; gates are **not** recomputed (`gates.py` / `d4p3_fork.sh` scoring owns them). |
| `runmon.sh` | `testbed/tools/runmon.sh OUT.csv PID [STACK...]` | 10 s sampler started by `d4p3_fork.sh`: host load/CPU MHz, cgroup usage/throttle/file cache, GPU SM+mem clock, power, temperature, utilisation, clock-throttle reasons, compute-process count and per-stack residency, plus `ac_online`. `compare`'s `ac` column comes from it. |

- **Fork layout:** `refine_report.py` takes the harness layout (`DIR/run/run_it*_*.star`, `run.log`, `runmon.csv`, `run/pp/postprocess.star`) or a bare RELION output directory. Prefix iterations of a `--continue` fork are symlinks to the origin: marked `prefix:<origin>`, and their wall is taken from the origin's file times. The restart checkpoint is the first regular file after the symlinks.
- **Wall scope:** `startup_s` (launch → checkpoint rewrite) is excluded from `wall_own_s`; `wall_from_K_s` counts from the common fork iteration K.
- **AC enforcement:** `d4p3_fork.sh` refuses to start a timed run unless `/sys/class/power_supply/AC/online` is 1; `ALLOW_BATTERY=1` overrides it and is recorded, so a battery-measured wall is invalid as evidence.

## Profiling: nsys and perf (2026-11-25)

CPU sampling (perf, `nsys --sample`) and CUDA call stacks (`nsys --cudabacktrace`) work in the testbed sandbox once the host and container are set up as below. All four container settings are required; each one was found missing the hard way.

### Host setup (one time, Podman on Ubuntu 26.04)

1. **GPU through CDI:** `sudo nvidia-ctk cdi generate --output=/etc/cdi/nvidia.yaml`. Check with `podman run --rm --device nvidia.com/gpu=all --security-opt=label=disable <image> nvidia-smi -L`.
2. **Container flags** (Hermes: `hermes --profile <profile> config set terminal.docker_extra_args '[...]'`; plain Podman: add them to `podman run`):

   | Flag | Why |
   |---|---|
   | `--device nvidia.com/gpu=all`, `--security-opt=label=disable` | GPU in the container. `--gpus=all` silently does nothing under Podman. |
   | `--cap-add=PERFMON` | Allows `perf_event_open`. It also bypasses `kernel.perf_event_paranoid`, so the host can stay at 4. |
   | `--security-opt=seccomp=unconfined` | Podman's default seccomp profile blocks `perf_event_open` (EPERM) **even with PERFMON**. |
   | `--security-opt=apparmor=unconfined` | Ubuntu 26.04 stacks a `crun` AppArmor profile that denies signals between container processes (`kill` → EACCES). nsys starts its target suspended and resumes it with a signal, so **every** `nsys profile` fails with `Failed to resume the process`. `label=disable` only affects SELinux. |

   `SYS_PTRACE` is not needed. After changing the flags, restart Hermes completely (it reads the flags only at startup) and remove the old sandbox container so a new one is created.
3. **Optional:** `sudo sysctl -w kernel.kptr_restrict=0` (kernel symbol addresses). Kernel frames still show as raw addresses in the sandbox; RELION's host time is in user space, so this does not matter here.
4. **perf binary.** The sandbox image (Debian 13) has no perf, and the host's Ubuntu perf needs a newer glibc. Install Debian's perf from a throwaway container of the same image into the shared `/opt`, with its libraries and a wrapper:

   ```bash
   P=podman   # or the Hermes podman shim
   IMG=nousresearch/hermes-sandbox:desktop
   DEST=/opt/relion-opt-tools/perf
   sudo rm -rf $DEST && sudo mkdir -p $DEST
   $P run --rm -u 0 -v /opt:/opt $IMG bash -ec '
     apt-get update -qq && apt-get install -y linux-perf | tail -2
     BIN=/usr/bin/perf                      # trixie ships the ELF here, not perf_<ver>
     D='"$DEST"'; mkdir -p $D/bin $D/lib
     cp -L $BIN $D/bin/perf.real
     ldd $BIN | awk "/=> \\//{print \$3}" | grep -vE "/(libc|libm|libpthread|libdl|librt|ld-linux)[.-]" | xargs -r -I{} cp -L {} $D/lib/
     for x in /usr/libexec/perf-core /usr/lib/perf-core; do [ -d $x ] && cp -r $x $D/perf-core && break; done
     printf "#!/bin/sh\nD=\$(dirname \"\$(readlink -f \"\$0\")\")/..\nLD_LIBRARY_PATH=\$D/lib\${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH} PERF_EXEC_PATH=\$D/perf-core exec \$D/bin/perf.real \"\$@\"\n" > $D/bin/perf
     chmod +x $D/bin/perf && $D/bin/perf --version'
   ```

   Installed: perf 6.12.118 at `/opt/relion-opt-tools/perf/bin/perf`. An older perf than the kernel is fine for user-space sampling.

### After a container rebuild: restore the toolchain

Packages installed outside `/opt` do not survive a sandbox rebuild. After the profiling reconfiguration, the new container lacked OpenMPI (`relion_refine_mpi`: `libmpi.so.40 => not found`) and CMake. Run `bash /opt/relion-opt-tools/testbed/tools/bootstrap-container.sh` first in any new container. It is idempotent, reinstalls the recorded versions (OpenMPI 5.0.7 from Debian, CMake 3.26 via pip), and fails if a saved build still has unresolved libraries. Then check the saved builds' executable hashes before using them.

### Preflight inside the sandbox (seconds; run before planning a profile)

```bash
grep -E "CapEff|Seccomp:" /proc/self/status   # Seccomp: 0; CapEff includes bit 38 (PERFMON), e.g. 00000040000000cb
cat /proc/self/attr/current                    # must not show a stacked containers-default//&crun profile
nvidia-smi -L                                  # GPU visible
/opt/cuda/current/bin/nsys status -e           # "perf_event_open syscall available: OK", process-tree OK
/opt/relion-opt-tools/perf/bin/perf --version
```

A sandbox reconfiguration can silently drop flags: if any line fails, fix the host rather than working around it.

### Recipes

- **nsys with CPU samples and CUDA call stacks:**
  `nsys profile -t cuda,osrt --sample=process-tree --backtrace=fp --cpuctxsw=process-tree --cudabacktrace=all:0 -o <out> <cmd>`.
  `--backtrace=dwarf` is reported unsupported in the sandbox and then disables all sampling; use `fp`. Export with `SQLITE_TMPDIR=<disk dir> nsys export -t sqlite …` (`/tmp` is a 512 MB tmpfs). The sqlite contains `SAMPLING_CALLCHAINS`, `SCHED_EVENTS` and `CUDA_CALLCHAINS` (runtime calls carry `callchainId`).
- **Frame-pointer stacks need frame pointers:** build diagnostic RELION builds with `-fno-omit-frame-pointer` (host C++ and `-Xcompiler` for nvcc) and `-g` for file:line. Keep these builds out of timed comparisons.
- **perf:** `/opt/relion-opt-tools/perf/bin/perf record -g -F 999 -o <out>/perf.data <cmd>`; `perf report -i … --stdio --no-children`.
- **MPI:** wrap each rank (`RANK_WRAPPER="nsys profile … -o <dir>/r%q{OMPI_COMM_WORLD_RANK}"`) and set `TMPDIR` to disk. Tracing roughly doubles L3 wall time; profiles are diagnostic only, never timing evidence.
- **nsys debug log** when a capture fails without a clear error: copy `/opt/nvidia/nsight-systems/2025.6.3/target-linux-x64/nvlog.config.template`, point its `$` line to a file, and run with `NVLOG_CONFIG_FILE=<copy>`. This is how the AppArmor `kill` → EACCES cause was found.
- **Without sampling** (e.g. a host where the flags cannot be granted): the LD_PRELOAD copy/event census on `wp/I53-host-api` (`tests/cuda_copy_census.c`, `census_report.py --lines`) attributes CUDA call *counts* per source line at ~3% overhead.

## Build recipe change (2026-11-25, [[I54]])

From `opt/int3` @ `452f70e3` on, **do not pass `-DRELION_NVCC_FLAGS_BENCHMARKING=...`** when configuring. The CMake default now includes `-O3` for nvcc host code (plus `-DTIMING -DCUDA_BENCHMARK`). The old explicit string had no `-O` and would silently rebuild the unoptimised host code.

Check `src/apps/CMakeFiles/relion_gpu_util.dir/flags.make`: `CUDA_FLAGS` must contain `-O3`.

Builds before this date (`builds/I52`, `builds/Q5b`, …) all have `-O0` host code in their `.cu` units. They are valid relative to each other, but not as controls for post-I54 work.

## CUDA architecture build matrix

For [[C1]], use a fresh build directory for each toolkit. Pass `CUDA_ARCH` as one quoted CMake list; it supplies CMake's per-target CUDA device images before compiler configuration. Do not set a second, conflicting architecture list in `CMAKE_CUDA_ARCHITECTURES`.

| Toolkit | `CUDAToolkit_ROOT` | `CUDA_ARCH` |
|---|---|---|
| CUDA 12.9.1 (Pascal-only offline handoff) | `/opt/relion-opt-tools/testbed/toolchains/cuda-12.9.1-glibc241` | `60` |
| CUDA 12.9.1 (Pascal/Turing, local glibc 2.41 compatibility copy) | `/opt/relion-opt-tools/testbed/toolchains/cuda-12.9.1-glibc241` | `60;61;75` |
| CUDA 13.2 (Turing/Ampere/Ada) | `/opt/cuda/current` | `75;86;89` |

Build with `cmake -S "$source" -B "$build" -DCUDAToolkit_ROOT="$toolkit" -DCUDA_ARCH="$arches" -DCMAKE_BUILD_TYPE=Benchmarking -DALTCPU=OFF -DDoublePrec_ACC=OFF -DFETCH_WEIGHTS=OFF`, then `cmake --build "$build" --target refine refine_mpi`. The testbed `runs/C1/build-matrix-entry.sh` takes the benchmark lock and records source and executable receipts. The CUDA 12 recipe uses NVIDIA's pinned redistributables (`runs/C1/stage-cuda-12.py`) without changing the driver or `/opt/cuda/current`. Check both executables' cubins and the actual BB7 instructions with `runs/C1/check-bb7-codegen.py`. Native execution and scientific qualification must still run on the corresponding GPU, not just on a newer GPU with PTX JIT.

For a dedicated v11 P100 build use `CUDA_ARCH=60`; for older host CPUs select a toolchain-compatible host target or `-DRELION_NATIVE_ARCH=OFF` (as in the offline package). The v11 default config prints the legacy profile and compiles the A2 batched scorer out. For a separate experiment, `-DPASCAL_FP32_GEMM=ON` compiles FP32 batched likelihood scoring with near-minimum direct-form rescoring and FP32 batched CC without rescoring; it does not enable TF32 or Volta-only backprojection. The explicit profile caps device dispatch even when tested via PTX on Ada. Mixed builds use actual device capability within the build's maximum profile. [[EXP-C1-PASCAL60]] documents the earlier offline package, which used FP32 GEMM by default; [[EXP-V11-RELEASE]] documents the released opt-in and its verification.

Unmodified CUDA 12.9.1 fails compiler identification on this Debian/glibc 2.41 host: four new C23 `sinpi`/`cospi` declarations disagree with its CUDA headers. `runs/C1/prepare-glibc241.py` creates a distinct, checksum-checked test copy matching those four host exception specifiers, leaving the NVIDIA archives, stock headers and all library binaries unchanged. The redistributable `lib/` also needs the local `lib64` alias expected by nvcc's link recipe. Prefer stock CUDA 12 on an NVIDIA-supported host distribution for actual deployment.

## Ribosome regime fixture v2 (2026-12-02)
The v1 inputs of `fixtures/regimes/common_rib.sh` (reference `runs/EMPIAR-10028/baseline-30k-r1/run_class001.mrc`) and `RE2.sh` (`fixtures/rib_it001_half1.mrc`) were lost on 2026-11-27 and are not bitwise rebuildable. v2: `fixtures/rib_ref_v2.mrc` (byte copy of the native RIB-30K final map `runs/D4/global/trunk/rib`, builds/D4P3g, 3.779 Å) and `fixtures/rib_it001_half1_v2.mrc` (it001 half-1 of a native RIB-30K auto-refine on builds/I56 = `opt/int3` src, `runs/A2w/fixture_v2`). sha256 in `fixtures/rib_v2.sha256`, provenance `fixtures/rib_v2_PROVENANCE.md`. Ribosome regime numbers on v2 are not comparable with v1 head-golden/replay numbers.
