---
type: experiment
id: EXP-POL-FINALIZE
title: Check particle STAR availability at report entry
issues: ["[[POL-M02]]"]
kind: parity
test_layer: CPU stage
fixture_id: FIX-POL-CPU-922371
execution_state: complete
quality_verdict: Exact stacks and STARs with report requested vs skipped; real PDF not verified
performance_verdict: Not a PDF benchmark
provenance: Real STAR and recombination with a non-rendering Ghostscript test double
---

# EXP-POL-FINALIZE — Publish particles before the report

## Plan

Use a spy called as `gs` only in this subprocess's PATH. At `gs` entry check whether real `shiny.star` (including `data_particles`) already exists; check no invocation when opting out, and compare outputs. Do not claim actual PDF rendering.

## Run receipts

`finalize_test.py` and `runs/{report-red,report-green}/logs` under [[FIX-POL-CPU-922371]]. RED `79f902a4b5f042f136962b7c68221c7da2c4cb04`, GREEN `62a3f77c2e00a931c73854b2519dfd856268c1cc`, both 1 rank/j4, 160 px output on crop. RED saw the STAR missing when the report process entered. GREEN saw it present; `--skip_log_pdf` did not call the spy. Binary hashes in `bin/{threads,candidate}/executables.sha256`.

## Comparison and conclusion

The opt-out delivers matched stacks, STARs and frame weights without waiting for a final PDF. Default keeps the report but writes the particle STAR first. Local Ghostscript is absent; package fetch timed out, and the spy deliberately renders no PDF. This is evidence for result availability only, not metadata or report throughput at production count.
