---
type: "experiment"
id: "EXP-I66-BODYPRIOR"
title: "I66: exact BB1/H2 direction scan for multi-body body priors"
issues: ["[[I66]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-RIB-MB6K"
policy_id: null
execution_state: "complete"
quality_verdict: "not-scored; per-call bitwise identity, L3 gates in EXP-INT14-MB"
performance_verdict: "faster; U12 -79.0%, J14 -28.8% update wall (same binary, n=2 each)"
provenance: "measured"
source_shas: ["f4901c3dfcee8713fe984b6416e88892cfd15d7e", "86d63121afcbd8c7f559888c31a321b320d1b39d"]
artifact_paths: ["runs/I66/build.sh", "runs/I66/unit-r2.log", "runs/I66/check-r1", "runs/I66/ab-r1/summary.md", "runs/I66/ab-r1/summary.json", "runs/I66/probe/i66_probe.cpp"]
---

# I66: exact body-prior direction selection

## Change

`wp/I66-body-prior` (from v12): body passes (`sigma_tilt_from_ninety > 0`) use the H2/BB1 scan for the residual cap. The body (0,90) cap is then applied to the survivors with the stock arithmetic: nearest mate, prior product, index-order sum and normalisation. An empty result reruns the stock loop for its fallback (`src/healpix_sampling.cpp`).

- **Opt-out:** `RELION_I66_BODYPRIOR=0`.
- **Check mode:** `=2` runs both paths per call and aborts on any bitwise difference in direction/psi indices or priors.

## Receipts

- **Unit test** (`tests/i66_body_prior.cpp`, `runs/I66/unit-r2.log`): 4,800 synthetic body calls (C1/C2/D2, orders 3/4/5/7) covering cap boundaries, empty supports, a body cap excluding all survivors, zero/asymmetric widths and cutoffs ≥ 180°. All identical; 2,627 of the first 4,096 used the fast path and 957 the stock fallback.
  - The first unit run (`unit-r1.vacuous-relax.log`) was vacuous: `HealpixSampling::clear()` sets `fn_sym_relax = "C1"`, which selects the stock relax path. The test now clears it.
- **Live per-call check** (`runs/I66/check-r1`, `RELION_I66_BODYPRIOR=2`, V11 replay points, both followers): every body call identical.

  | point | calls checked | stock fallbacks |
  |---|---:|---:|
  | U1 | 18,000 | 0 |
  | U7 | 12,000 | 0 |
  | U12 | 6,000 | 0 |
  | J14 | 18,000 | 5 |

- **Cost per call** (probe, order 7, warm direction cache): 42 ms stock vs 0.20 ms fast.

## Timing (same binary `builds/I66`, S = `RELION_I66_BODYPRIOR=0`, F = default)

Order: S, F, F, S per point. Native n3/j2 layout with H10 turns at the v11 default. I79 launch rules applied (PTX JIT on; no I49 fallback in any arm). AC power throughout.

| point | S update s | F update s | delta |
|---|---|---|---:|
| U12 | 181.8, 171.6 | 37.0, 37.4 | −139.5 s (−79.0%) |
| J14 | 945.7, 954.1 | 675.3, 676.6 | −273.9 s (−28.8%) |

Host and device memory peaks were unchanged (J14 rank 1 HWM ≈ 6.2 GiB, device 6,085 MiB).

## Conclusion

Exact by construction, and checked per call on every live body query at four trajectory points. The stock body-prior scan was the largest per-particle cost from order 5 on; it is now negligible. Full-trajectory quality gates and the combined head are in [[EXP-INT14-MB]].
