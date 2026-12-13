---
type: "experiment"
id: "EXP-I62-MASK-SMOKE"
title: "I62: ribosome body-mask intake and native MPI smoke"
issues: ["[[I62]]"]
kind: "qualification"
test_layer: "L2"
fixture_id: null
policy_id: null
execution_state: "complete"
quality_verdict: "not-scored; native three-body execution and output checks pass"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["5897ed9d0039444a38ad37890d32153539950e64"]
artifact_paths: ["runs/I62/intake_masks.py", "runs/I62/mask-intake-r1/intake.json", "runs/I62/mask-intake-r1/inputs.sha256", "runs/I62/mask-intake-r1/bodies.star", "runs/I62/mask-intake-r1/overlay.png", "runs/I62/smoke.py", "runs/I62/smoke-r1/restart.sha256", "runs/I62/smoke-r1/consensus/argv.json", "runs/I62/smoke-r1/consensus/run.log", "runs/I62/smoke-r1/multibody/argv.json", "runs/I62/smoke-r1/multibody/run.log", "runs/I62/smoke-r1/smoke.json", "builds/V11-Ada/executables.sha256"]
---

# Ribosome body-mask intake and native MPI smoke

## Plan

Intake the user's three MRC masks without modifying the originals. Check geometry, range, nonempty soft support, overlap and the overlay on the exact labelled consensus map. Create a local smoke checkpoint rather than filling a missing `_itNNN` map with the final unfiltered half. This is an execution gate only; no comparative timing or final map-quality gate.

## Run receipts

- Input masks from `/workspace/projects/RELION-opt`: `mask_lsu.mrc`, `mask_ssu_body.mrc`, `mask_ssu_head.mrc`. Frozen copies and STAR in `runs/I62/mask-intake-r1/`; all SHA-256 entries verified. The `360³` float32 masks match the D4 consensus map header at 1.34 Å/px in XYZ order with zero starts/origin; payloads are finite in `[0,1]` and the overlay shows no obvious gross displacement or cropping on the inspected slices.
- Soft-mask intersections (two nonzero supports): LSU–SSU body 29,872 voxels, LSU–SSU head 1,392, SSU body–head 15,887. Body-relative-to indexes in this order: `2, 1, 2`, angle/translation prior widths 10°/2.7 Å. No mask normalization or custom reference map per body.
- Native `builds/V11-Ada` build receipt: `5897ed9d0039444a38ad37890d32153539950e64`, not the peeled v11 tag. The tag delta is limited to Pascal opt-in/build/docs/test changes; the standard Ada profile is unaffected. Executables verified, native `sm_89` cubins present, PTX JIT disabled. Common lock then GPU lock; AC online, EPP performance; no MPS; n3/j2 with both followers on device 0, inherited `RELION_*` tuning environment cleared.
- Smoke sampled 120 particle identities from each existing half of the D4 consensus particle STAR (seed 6200), resolving indexed images through the frozen 30k stack. The D4 consensus map was a shared 30-Å low-pass smoke start. One native consensus update wrote a complete numbered split-half checkpoint in the smoke directory. A different MPI launch continued from it with the frozen `bodies.star`, one update, with `--reconstruct_subtracted_bodies --solvent_correct_fsc`. The two launches exited 0; `restart.sha256` and the six map hashes were verified. Original half labels and particle identities matched both outputs. Both followers reported 120 direct-scored particles and no A2 batches, and all three body tables and six distinct finite nonconstant body maps were present.

## Comparison and conclusion

Mask intake and native three-body smoke **pass**. The tiny smoke's SSU-body in-run FSC dipped below 0.5 and rose again; do not interpret the selected crossing as quality evidence or assume the mask is too tight from this one low-resolution smoke. Inspect corrected per-body curves on a representative baseline before deciding whether mask or recipe changes are needed. No full-refinement quality, timing or subtraction-cost claims. The representative split-half checkpoint and baseline required by [[I62]] remain open.
