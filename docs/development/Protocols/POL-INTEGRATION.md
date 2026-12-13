# Integration policy — measured local speedups count

**Prefer merging a change with a credible measured speedup in any relevant experiment, even when the available full-refinement wall-clock result is flat or only minimally better.** A real kernel, stage, or execution-path improvement can matter when a different dataset or GPU spends more time there. Flat wall time alone is not a reason to keep the change permanently opt-in or park it.

- **Evidence:** Name the workload, GPU, path actually exercised, control, timing scope, and variability. Compare like with like. A repeatable profile or targeted benchmark can qualify; a hotspot, reduced operation count, modeled gain or noisy one-off alone cannot. For instrumentation-sensitive timings, retain the unprofiled A/B where available and state what each measures.
- **Integration:** Require the applicable scientific/correctness gates, a safe fallback or guarded dispatch outside qualified modes when needed, and review of known material regressions, resource costs and maintenance risk. Qualify the combined/default path before shipping it. Lack of a full-runtime improvement is not a regression. Keep opt-in only for a concrete unresolved risk or coverage gap, not simply because the headline wall time did not move.
- **Reporting:** Merge eligibility, enabled scope, release inclusion and wall-clock credit are separate decisions. Record the measured local gain and the current wall-clock verdict side by side; do not claim a benefit on untested datasets or hardware. See [[POL-GATES]] for scoring and [[06-Releases#v1 — relion-opt-v1|REL-v1]] for the historical accounting convention.

## Default-on rule (user direction, 2026-11-25)

- **Changes that pass the correctness and quality gates go in by default** when their measured gain is modest or not established but they could pay on other datasets or hardware, and no material regression is measured. Examples: [[I55]] host CPU tuning; [[Q5b]] slice 2.
- **One dataset is sufficient payoff.** A qualified gain on one fixture justifies default-on even if other fixtures show no gain (e.g. [[Q6]]).
- Keep an opt-out (env var or CMake option) for every default-on change, and qualify the **combined** default path before shipping it.
