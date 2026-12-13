# D4-R1 schedule rule: implementation, cost, BG live check

Branch `wp/D4-R1` (worktree `src/wt/D4R1`), final commit `203b17f47cfbc285be8da1ff0ad1389580b84d32`, build `builds/D4R1`
(source.sha = that commit; relion_refine dd9e9531…, relion_refine_mpi b6989969…).

## Rule (frozen)
`RELION_D4_R1=1` (exact value "1"); `RELION_D4_R1_TAU` (default 0.002). Auto-refine global searches, update u >= 3, never the
`--firstiter_cc` iteration: mean comp_dir_mass over all particles of both halves < tau -> native grid advance forced in
`updateAngularSampling` of update u+1 (same mechanism as `RELION_D0_FORCE_ADVANCE_ITER`). Log: `D4R1 it= order= mean_comp= n= decision=`.
Diagnostics: `RELION_D4_R1_HOST=1` (host path, full coarse-weight copy), `RELION_D4_R1_CHECK=1` (device vs host per particle).

## Cost (L2, serial relion_refine, j4, sub1000; E-step = RELION `expectation` timer, median (min-max))
| campaign | binary | regime | off | R1 host path | R1 device path |
|---|---|---|---|---|---|
| r1-cost-1 (n=3) | 5d43c013 (host only) | G3 | 2.631 (2.623-2.780) | 2.985 (2.950-3.106) +13.5% | - |
| r1-cost-1 (n=3) | 5d43c013 | RG3 | 2.605 (2.563-2.625) | 3.106 (3.091-3.129) +19.2% | - |
| r1-cost-2 (n=3) | ecdcd926 (device, per-particle sync) | G3 | 2.688 (2.660-2.754) | 2.986 (2.952-3.106) +11.1% | 2.611 (2.599-2.773) -2.9% |
| r1-cost-2 (n=3) | ecdcd926 | RG3 | 2.481 (2.327-2.556) | 3.088 (3.076-3.092) +24.5% | 2.623 (2.408-2.663) +5.7% |
| r1-cost-3 (n=5) | ecdcd926 | G3 | 2.591 (2.511-2.765) | - | 2.628 (2.491-2.714) +1.4% |
| r1-cost-3 (n=5) | ecdcd926 | RG3 | 2.549 (2.492-2.590) | - | 2.601 (2.550-2.655) +2.0% |
| r1-cost-4 (n=5) | 203b17f4 (final: device sum, no sync) | G3 | 2.605 (2.599-2.715) | 3.099 (2.868-3.143) +19.0% | 2.733 (2.577-2.779) +4.9% |
| r1-cost-4 (n=5) | 203b17f4 | RG3 | 2.524 (2.469-2.604) | 3.037 (2.978-3.110) +20.3% | 2.523 (2.496-2.674) -0.0% |

Device-vs-host agreement (RELION_D4_R1_CHECK=1, r1-check-1/2): max |diff| per particle 1.1e-16 (G3), 4.4e-16 / 6.1e-16 (RG3).

## BG L3 live (d0_fork.sh, MPI n3, timed, no trace), reference for FSC deltas = runs/INT3/verify-default-1/default/run
| run | updates | schedule | wall s | 0.143 | 0.5 | mean FSC | d0.143 | d0.5 | dmean | 0.10 gate | strict |
|---|---|---|---|---|---|---|---|---|---|---|---|
| r1a | 15 | 222234445566777 | 133.0 | 3.014 | 3.487 | 0.5010 | +0.0041 | -0.0068 | +0.0039 | PASS | PASS |
| r1b | 15 | 222234445566777 | 133.5 | 3.013 | 3.488 | 0.5006 | +0.0029 | -0.0056 | +0.0036 | PASS | PASS |
| A2k kc-r1 (head ref) | 20 | 22222222334455566777 | 159.7 | 3.008 | 3.495 | 0.4973 | -0.0017 | +0.0018 | +0.0003 | PASS | PASS |
| A2k kc-r2 (head ref) | 20 | 22222222334455566777 | 158.3 | 3.009 | 3.494 | 0.4970 | -0.0008 | +0.0001 | -0.0000 | PASS | PASS |
| D0 fork-bg-1 advance5 | 17 | 22223334445566777 | 154.2 | 3.003 | 3.485 | 0.5016 | -0.0079 | -0.0085 | +0.0044 | PASS | PASS |

D4R1 lines (r1a; r1b identical decisions): it=2 order=2 mean_comp=0.0532389 n=4501 native; it=3 order=2 0.00699341 native;
it=4 order=2 0.000845544 **advance**; it=5 order=3 2.44458e-05 **advance** (-> order 4 = local searches from it06);
it=1 (CC) and it>=6 (local) n=0 native.

## Fix R1b: R1 never forces entry into local searches (commit 56a7bf7a77dcc4c4b7ab3c10053f1d28f4ba136a)
Defect: in r1-bg-1 the rule fired at u5 (order 3) and the forced step went to order 4 = auto_local_healpix_order, i.e. it
entered local searches, bypassing RELION's guard (`healpix_order+1 != auto_local_healpix_order` on the resolution gate).
Fix (diff 203b17f4..56a7bf7a: src/d4_trace.{h,cpp}, src/ml_optimiser.cpp, src/ml_optimiser_mpi.cpp; all changes inside
`RELION_D4_R1=1` code paths — `d4r1::forceAdvanceAt()` returns false when the rule is off, so the off path is unchanged):
- `d4r1::decide(..., local_order=autosampling_hporder_local_searches)`: advance only if mean < tau AND order+1 < local_order;
  if mean < tau but the next order would be local -> `decision=native_local_guard`, no force, native rules decide.
  Log values: advance | native | native_local_guard (line now also prints local_order).
- `updateAngularSampling`: the force is honoured only if ref_dim==3, orientational_prior_mode==NOPRIOR and
  healpix_order+1 < auto_local_healpix_order (otherwise the request is dropped with a "suppressed" log line).
- Assertion after the step-down: if forced, require prior mode NOPRIOR and order < auto_local_healpix_order, log
  "post-advance check", else REPORT_ERROR.
Build `builds/D4R1b`: source.sha 56a7bf7a…; relion_refine d449e87b…, relion_refine_mpi e5a1a7d7… (sm_89 cubin, nvcc -O3).

### BG L3 live, campaign runs/D4/r1b-bg-1 (d0_fork.sh, MPI n3, reference runs/INT3/verify-default-1/default/run)
| run | updates | schedule | wall s | 0.143 | 0.5 | mean FSC | d0.143 | d0.5 | dmean | 0.10 gate | strict |
|---|---|---|---|---|---|---|---|---|---|---|---|
| r1a (R1b) | 17 | 22223334445566777 | 149.8 | 3.007 | 3.483 | 0.5016 | -0.0027 | -0.0105 | +0.0046 | PASS | PASS |
| r1b (R1b) | 17 | 22223334445566777 | 149.9 | 3.004 | 3.482 | 0.5017 | -0.0062 | -0.0114 | +0.0047 | PASS | PASS |
| A2k kc-r1 (head ref) | 20 | 22222222334455566777 | 159.7 | 3.008 | 3.495 | 0.4973 | -0.0017 | +0.0018 | +0.0003 | PASS | PASS |
| A2k kc-r2 (head ref) | 20 | 22222222334455566777 | 158.3 | 3.009 | 3.494 | 0.4970 | -0.0008 | +0.0001 | -0.0000 | PASS | PASS |

D4R1 lines (r1a; r1b same decisions): it=2 order=2 0.0532389 native; it=3 order=2 0.00699342 native; it=4 order=2
0.00084553 **advance** -> "forcing global sampling advance at iteration 5 (order 2 -> 3, auto_local_healpix_order 4)",
"post-advance check: order 2 -> 3, local searches= false (OK)"; it=5/6/7 order=3 2.44e-05/1.68e-05/4.75e-05
**native_local_guard**; RELION's native rules entered local searches at it08 (order 4). No "suppressed"/VIOLATION lines.
Wall vs head refs: -9.2 s / -6.2% (mean 149.85 vs 159.0 s), 3 fewer updates. Schedule equals D0 fork-bg-1 advance5.
Intermediate per-iteration .mrc (run_it*, inventory pp maps) deleted after scoring; finals and pp/ kept.
