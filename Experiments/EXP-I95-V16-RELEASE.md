---
type: "experiment"
id: "EXP-I95-V16-RELEASE"
title: "v16: integrate I95 with v15 and qualify the source archive"
issues: ["[[I95]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "running"
quality_verdict: "Archive/default/rollback qualification running; no release verdict yet."
performance_verdict: "Release checks are not a fresh performance campaign. Donor classification: 191.35 s, 3.90x vs earlier native; projector same-session code-only gain -22.89%."
provenance: "measured"
source_shas: ["8f018c20d92e7fe0c6af5e0f30de6bcd22a021cc", "844ae2e7663fca59d60720e5f168a4a3e1316083", "8fd32445bd98e47bb8c6f15a1062746e25c9034f"]
artifact_paths: ["runs/REL16/stage-v16.sh", "runs/REL16/classify.py", "runs/REL16/stage.out", "runs/REL16/stage/source.sha", "runs/REL16/stage/artifact.sha256", "runs/REL16/stage/configure.log", "runs/REL16/stage/build.log"]
---

# v16 integration and release qualification

User authorized integrating I95 and creating a new release. Candidate `release/relion-opt-v16` @ `8f018c20d92e7fe0c6af5e0f30de6bcd22a021cc` (worktree `src/wt/REL16`) merges all I95 changes through `844ae2e7` into v15 `8fd32445`, retaining CPU polishing and release logs. Source committed before archive/build.

## Change and default scope

- GPU no-alignment class scoring, weight normalization and fixed per-particle pose/shift indexing, plus capacity-aware projector admission ([[EXP-I95-GPU1]], [[EXP-I95-PROJECTOR]]).
- No-alignment CUDA now defaults on **only when the user requests `--gpu`**, for single-body non-helical SPA classification with 2D particles and 3D references. Explicit `RELION_I95_SKIPALIGN_GPU=0` keeps the stock CPU path; missing `--gpu`, other backends, `--skip_rotate`, unsupported geometries and multi-body/helical jobs remain CPU.
- Geometry is checked after reading references and body metadata; dimensions are unknown at the earlier accelerator check in fresh jobs. Logs report `I95_GPU rank=... enabled=1 mode=1 ref_dim=3 data_dim=2` per participating rank. This is the existing CUDA pipeline, not a new batched-particle/GEMM driver.
- `RELION_I95_PROJECTOR_ADMISSION=0` restores old projector admission; true-capacity fallback remains. No new dependencies or Pascal GEMM/profile change.
- Version suffix `5.1.1-relion-opt-v16`, source README with standard CMake recipes, measured gains, opt-outs and limitations.

## Execution

`runs/REL16/stage-v16.sh`, shared build/benchmark lock held across the fixed recipe; each run also takes the GPU lock. Preflight resolves classification inputs/control final maps, BG inputs and multibody fixture/restart checksums before building.

Fresh Git archive extraction without `.git`; CUDA 12.9.1 full CMake build and install, Release/Haswell, `CUDA_ARCH=60;89`, **completed**. Configure matrix and Pascal-default configuration passed: `CUDA_ARCH=60` gives A2_BATCH=OFF, mixed gives A2_BATCH=ON with PASCAL_FP32_GEMM=OFF. Both refinement binaries contain sm_60/sm_89 images and report `5.1.1-relion-opt-v16`. Archive SHA-256: `94dfb2f65a5cafd719b994706d81e10459f4c8f181bd2698d99c311d4a231880`.

Installed-default BG L3 completed in 57.9 s: corrected masked crossings 3.0081/3.4943 Å; strict PASS vs pinned baseline (deltas -0.00059/-0.00080 Å) and earlier native q10/NAT.1 (+0.00729/-0.00684 Å). 21 Fourier-box records and normal release/device/override logs pass. Installed L2-MBSMOKE passes with zero I49 fallback lines. Full classification and rollback checks are still running; build completion alone is not release qualification.

Before tagging, require both refinement binaries' native sm_60/sm_89 images and archive version, ordinary release-log checks, installed default BG L3 strict FSC, L2-MBSMOKE, full installed default FIX-RIB-CLS native floor gates and comparison to earlier GPU control, positive GPU/default/projector engagement, and explicit CPU opt-out/no-GPU/skip-rotate/old-admission rollback checks. Generate per-iteration reports and delete scored maps; clean archive-build intermediates after recording receipts.

## Performance accounting

Donor n3/j8 FIX-RIB-CLS, K4/25 iterations/6000 particles/288 px/LSU mask:

| reference | mean wall s | reference / donor GPU | wall reduction |
|---|---:|---:|---:|
| earlier native CPU (749.1/744.8) | 746.95 | 3.9036x | 74.38% |
| earlier optimized CPU (502.3/502.6) | 502.45 | 2.6258x | 61.92% |
| donor I95 GPU (192.2/190.5) | 191.35 | 1x | — |

CPU/native references span sessions; do not call these same-session code-only effects. The projector policy alone has same-session interleaved means 248.15 -> 191.35 s, -22.89%, 1.297x. Full donor gates pass; no P100 runtime/classification speed claim. Archive validation wall will be reported as an integration observation, not a new controlled speedup.

## Status

No tag or delivered artifact yet. Await actual archive build/install and scientific/rollback receipts before release.
