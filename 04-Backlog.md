# Issues

**One live decision per issue and one owning issue per work package.** Use Bases to browse state, priority and prerequisites. If two issues share a deliverable, merge them or assign its package to one owner and link its consumers. Sharing only an experiment creates no implementation dependency.

New issue: use [[Issue-template]]; add a legacy pointer if replacing a historical ID. `tracking` = non-dispatchable portfolio. `ready` = actionable handoff, not permission to allocate compute. `closed` = decision recorded, not necessarily shipped. Assigned agents update their own issue and evidence records; the integrator owns releases.

For the coordinated scoring work, start at [[02-Roadmap#Scoring portfolio — decision sequence against K1–K3]]. The issue records distinguish standalone entry gates from cross-particle integration requirements; no performance decision was closed by the design update.

For iteration reduction, start with [[D0]] and see [[02-Roadmap#Next research — fewer full map updates at matched quality]]: [[D4]] owns paired particle monitoring and [[D4-Statistical-Policy]]; [[D2]] and [[D3]] are closed, [[D1]] remains parked.

[[D5]] owns the two per-particle `adaptive_fraction` decisions: which parents enter pass 2, and which fine samples enter M-step sums. Compare each selector alone and both together at matched quality. No compute dispatch or default change.

[[H5]] is closed on a qualified branch for narrow order-8+ C1/D2 local priors. See [[EXP-H5-BLOCK-TREE]] for the host-stage gain and live quality coverage. It is outside the v11 tag and does not count toward the beta-gal 10× result. The [[EXP-H5-ORDER7|order-7 branch]] remains experimental: it helps tight priors, but the width screen did not establish reliable payoff near the cap limit. Keep the qualified order-8+ policy and flat BB1 below it. No release or 10× ledger change.

- [[I60]] — completed: log the actual coarse and fine Fourier windows per iteration and optics group. [[EXP-I60-FOURIER-BOX-LOG]] verifies serial CPU/CUDA, mixed optics and all 21 MPI beta-gal updates.
- [[I61]] — separate backlog item: an inherited CUDA abort with zero oversampling on the small likelihood fixture.

### Multi-body ribosome refinement

The accepted [[FIX-RIB-MB6K|6k three-body ribosome fixture]] and two native baseline repeats are in [[I62]] and [[EXP-I62-BASELINE-288]]. Next is [[I63|the stage and dispatch census]]; the numbers in [[03-Results]] for consensus refinement are not a multi-body baseline. The source reviewed is `relion-opt-v11` (`3701edcc`), except for the separate I60 logging branch and H5 donor explicitly named in their issues.

- **Already eligible; qualify rather than re-port:** [[I64|BB7/BP8]] and [[I65|FD3 and related fine-path policies]]. [[I70|I60 logging]] needs a multi-body regression test; [[I71|thread and split crossover]] needs its own measured settings.
- **Needs body-aware work:** [[I66|BB1/H5 for body priors]], [[I67|I49-S2 reference preparation]], [[I68|H7-S10 scoring-input residency]] and [[I69|H14 raw-image reuse]]. [[I74|A2 batching]] and [[I76|I59 accuracy overlap]] keep current fallbacks unless the census justifies revisiting them.
- **New subtraction work:** [[I72|CUDA ordered subtraction]], [[I73|exact within-particle slice reuse]] and [[I75|omit GPU uploads of host-only overlap variants]]. The issues preserve the stock in-place target-body order and `pointer_body_overlap` semantics; none has been benchmarked.

![[Issues.base]]
