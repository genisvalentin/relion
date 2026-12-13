# Evidence and reproducibility

A queued job, exit-zero wrapper, compilation, faster kernel, scientific pass, merge and release are different facts. Report them independently. Failed and inconclusive experiments are first-class evidence, not deleted history.

## Before spending compute

Record a plan in the owning issue/PR: hypothesis, one intended variable, matched control and independent scientific reference, full revisions, fixture/version and input-manifest identity, claimed execution path, scope/timer boundaries, correctness/quality gates, expected outputs, budget and stopping rule. A new test belongs in its issue until its reusable recipe, fixture, scorer, expected artifacts and qualification are accepted into the catalog.

## Minimum immutable run receipt

Use [the receipt template](../../benchmarks/receipt-template.json) and [schema](../../benchmarks/receipt.schema.json); the template is **not evidence**. Fill all placeholders from actual execution. Store a small receipt under `benchmarks/results/<issue>/<campaign>/` with its evidence summary, or in an immutable accessible artifact store with a checked-in manifest/link. Do not commit raw datasets or gigabytes of output.

Every arm/repeat records:

- Issue, experiment ID, UTC start/end, protocol and fixture versions, execution state and warm-up/scored role.
- Full clean source/base/control SHA; source tree identity when useful; exact build command, flags/CMake cache, compiler/linker/toolkit/MPI/library versions and target architectures. Hash the executed binary, not a similarly named build.
- Every canonical input's logical ID, size and SHA-256; transformed/relocated STAR manifests, particle IDs/order/half labels, references, masks and restart/checkpoint provenance. A file path is not an identity.
- Exact argv as an array, cwd, scientific options, relevant environment/overrides, feature setting and **observed backend/dispatch**. Preserve separate refinement, postprocess and scorer commands, versions/hashes and exit codes; do not infer child success from a parent wrapper's last command.
- CPU/GPU model/architecture/driver, device assignment, allocated cores/RAM, rank/thread counts and binding, scheduler/container, resource contention, clocks/power/throttling and timing order. Redact private hostnames/paths with a documented mapping, not scientific values.
- Real output checks, raw timing samples, excluded runs and reasons, primary estimator/spread, arithmetic parity, both FSC crossings/deltas and strict verdict (or an explicit not-applicable stage-only explanation). Name missing coverage; `not-run`, `blocked`, `failed`, `not-scored`, and `pass` are distinct.
- Artifact paths/URLs plus hashes, retention/cleanup decisions and the responsible owner. A purged checkpoint cannot be advertised as an available replay input.

The receipt schema applies to arms with known source/binary/input identities. If nothing was built/run and those identities are unavailable, record the blocker in the issue instead of inventing fields to make a receipt validate. After filling a real receipt, run `python3 development/collaboration/check.py --receipt /path/to/receipt.json`.

The JSON schema describes structure; it does **not** establish scientific correctness, path engagement, trust, public accessibility or fixture identity by itself. Review the files/outputs. Small original logs and curves are preferred over screenshots of terminal output. A third party must know how to reproduce or why access is blocked.

## Comparisons and claims

Pin the comparator commit and selected execution profile, not `latest`. A scientific reference is not automatically a timing control; a control from another machine/build/load is not a matched measurement. Keep code-only changes separate from hardware/layout/MPS/setup and scientific-policy changes. Report actual measured scope: kernel/stage wins are not end-to-end wins.

A new run/re-score creates a new receipt and links its predecessor. Do not overwrite an old result, alter a failed result into a pass, interpolate missing measurements or backdate GitHub events. If an instrument changes execution, keep its diagnostics separate from unprofiled timing.

## Heterogeneous hardware

Contributors choose their resource profile and launcher. Compare candidate/control on the **same** profile with matched data/flags; do not divide your new runtime by the historical 601 s and call it a local code speedup. Report your own control, ratios and absolute numbers. Native hardware coverage, cross-compiled cubins, PTX/JIT smoke and native runtime measurements are separate coverage rows. Cluster queue time and resource-lock waits are outside refinement wall timing.

If you cannot run the required path, attach the available lower-level checks and ask a named testing partner for the missing row. Their receipt needs its own account, source/binary hashes, data/profile and verdict. Do not relabel an agent's assertion or CI badge as observed scientific output.

## Storage contract

Check quota/free disk and estimate peak output before launch. Give each campaign fresh owned directories and avoid writing into canonical fixture/restart directories (some archived launchers rewrite mask headers). Keep raw reusable inputs and designated independent half-map references/checkpoints read-only. Preserve enough curves, STAR metrics, logs, receipts and scorer identities to recheck verdicts; delete owned maps/stacks, traces, scratch and superseded builds/worktrees after scoring. Do not delete the only reference/restart because it resembles scratch. Publish what was retained, what was removed and which replays are therefore unavailable.
