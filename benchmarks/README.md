# Benchmark fixtures and access

A fixture is a **versioned scientific identity**, not a dataset nickname, an old directory path, or a hardware allocation. [fixtures.json](fixtures.json) is the machine-readable index. The archived protocol notes and recipes are provenance; they contain workstation paths and sometimes missing external dependencies. **They are not a portable one-command test suite.**

## What is distributed

Git includes the definitions, source recipes, legacy parity tables, evidence templates and historical notes. Canonical bundle distribution is tracked in [issue #144](https://github.com/genisvalentin/relion/issues/144). **Raw particle stacks/maps/movies, user masks, canonical restart half-maps and many original hash-manifest files are not distributed in this checkout.** An EMPIAR accession alone cannot reproduce the frozen curated subset. Some historical checkpoints were intentionally deleted. The catalog labels these access gaps instead of inventing digests/downloads.

Before claiming a canonical-fixture result, obtain an authorized complete bundle and a maintainer-confirmed immutable manifest (logical file IDs, byte sizes and SHA-256, original selection/order/halves, references, masks, scientific argv and scorer). Ask through the fixture/access issue template if unavailable. Do not replace a missing bundle with a similar dataset under the same fixture/version name. Public source access and permission to redistribute derived/user data are separate questions.

You may develop with your own data or a smaller synthetic case; register it as a **new/derived fixture** and label its limited claims. Keep raw data outside Git and choose any local storage layout. Do not execute acquisition scripts blindly or start expensive downloads without local authorization.

## Fixture catalog

| Fixture | Contract and intended scope | Access/limitations |
|---|---|---|
| FIX-BG-L2 | Named G2/G3/L4/L5/RE2 regime inputs, default sub1000 (sub200 only when declared), pad 1; cheap beta-gal stage/parity coverage. | Exact tutorial/subset references and metadata need an external manifest; published wrappers contain historical paths. |
| FIX-BG-L3 | 4,501 particles, 256 px, 1.244 Å/px, D2; job019 inputs, job020 mask, pad 1, seed 1. Primary code-accounting refinement. | Obtain the frozen beta-gal bundle; make a matched local control. Old timings are not your control. |
| FIX-RIB-30K | EMPIAR-10028 frozen 30,000-particle subset; 1.34 Å/px, fixed reference/mask/halves, pad 1 and 60 Å start. Consensus transfer. | Subset/plan and postprocessing identity matter; beta-gal postprocessing is wrong here. |
| FIX-HA-50K | EMPIAR-10097 frozen 50,000-particle subset; original halves/mask/reference, fresh 30 Å start. | Expensive transfer only with justification. Exact frozen bundle is not present. |
| FIX-TRPV5-20K | EMPIAR-10256/EMD-0607; 19,998 particles, 256 px, 1.059 Å/px, C1; adopted solvent-mask/FSC recipe. Broad local posterior. | Frozen subset identity matters; rebuilding richest-first subsets is not stable. Not “C4 refinement.” |
| FIX-TRPV5-50K | Same source/geometry, **49,988**, not 50,000 particles; frozen curated STAR/stack with corrupt-image exclusions. | Same data-access gap; replay requires the specific retained checkpoint/half pair, not only full-run input. |
| FIX-RIB-MB6K **v3** | 6,000 particles, 288 px, 1.675 Å/px, three bodies (LSU, SSU body/head); original 3,000/3,000 halves, v3 masks/restart. | User-derived masks/restart require permission/manifest. v1 restart is lost; v2/v3 results are not comparable. No high-resolution/production-size claim. |
| FIX-RIB-CLS | Derived from the 6k ribosome fixture with the user's LSU mask; K4, 25 iterations, seed 9500, fixed alignment, pad 2. | Access through the derived bundle; use I95 native-repeat/class-permutation gates, not refinement FSC alone. |
| FIX-POL-CPU-922371 | One supplied 40-frame 8192² 8-bit LZW TIFF; reusable 4096² Fourier crop, 0.799 Å/px, repaired defects and proxy metadata. | Privately supplied movie/proxies, no gain/original particle-input STAR. Exact executed-output checks only, not production FSC. |
| FIX-PFCRT-17K | EMPIAR-10330/EMD-20806; 16,905 particles, 300 px, 1.035 Å/px, C1, corrected map-axis order. | **Candidate, not an accepted high-resolution broad-posterior benchmark.** From-scratch recipe failed to reach the intended regime; do not use it as a passed H6 fixture. |

See the catalog's source-note and recipe links for exact scope, frozen parameters and historical restrictions. No archival runtime is a universal acceptance target.

## Canonical identity versus execution profile

The canonical bundle fixes particle IDs/order/half labels, image pixels/optics/CTF/geometry, references/masks and mask provenance, padding/seeds/priors/sampling/convergence, restart dependencies and postprocessing/scorer protocol. The contributor chooses machine/toolchain, valid ranks/threads/devices and scheduler; record them in a separate execution profile and hold them matched across the comparison. Do not change scientific settings to make a small GPU fit and still claim the original fixture.

Keep original manifests immutable. If paths must move, preserve original bytes and record a sidecar of relocated files/hashes plus a metadata-equivalence check proving only paths changed (no reordering/half reassignment/numeric edits). Separate data, build, run and evidence roots; no universal environment variable or historical absolute path is required.

## Registering or changing a fixture/test

1. Open a fixture/test proposal: missing coverage, intended regime/engagement, data source/license/permission, acquisition plan/size, cost and scientific hazards.
2. Freeze a bundle and input manifest before comparisons. Validate MRC geometry/axis order, finite pixels, STAR identity joins/CTF/units, particle/half counts, mask/reference provenance and restart dependencies. Keep independent half maps independent.
3. Establish a native/control result and repeat floor where required. A download or plausible map does not qualify the intended workload. Prove the relevant dispatch/posterior/geometry regime is exercised.
4. Publish the reusable recipe, expected outputs, scorer/threshold identities, access/retention plan and constraints; use a **new version** for changed content/selection/masks/recipe semantics. Do not relabel old results. An unavailable canonical input is a blocker.
5. Review/merge catalog and test-ID registration separately from a performance claim. Preserve test IDs (L2-G3, L3-BG, L2-MBSMOKE, L3-MBRIB etc.) and scope; issue-specific diagnostics are not universal qualified tests.

[Testing/gates](../docs/contributing/TESTING.md) and [evidence requirements](../docs/contributing/EVIDENCE.md) complete this contract. Metadata validation below is offline and never downloads data or launches RELION:

```sh
python3 development/collaboration/check.py
python3 -m unittest discover -s development/collaboration/tests -v
```
