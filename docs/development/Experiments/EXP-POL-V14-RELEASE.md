---
type: experiment
id: EXP-POL-V14-RELEASE
title: Build and exercise the v14 source archive
issues: ["[[POL-M04]]", "[[POL-M05]]"]
kind: qualification
test_layer: source archive integration
fixture_id: FIX-POL-CPU-922371
execution_state: complete
quality_verdict: Exact compared outputs from installed serial and MPI polishing; no production FSC test
performance_verdict: Not scored; separate donor-stage experiments carry the timings
provenance: Non-Git source archive; fresh headless CMake build, standard full install, installed binary hashes
source_shas:
  - "5119645236dad3e59ba3e5432452261801a40655"
  - "40481766e428415c70441417dc0f252c74285eb7"
---

# EXP-POL-V14-RELEASE — Source release gate

The v14 commit `40481766e428415c70441417dc0f252c74285eb7` is v13 (`5119645236dad3e59ba3e5432452261801a40655`) plus the verified CPU polishing source delta between `afdd81670886e26362bd9d6d006f3e06ab481765` and `fa76a8dfcb8ce79c18251b373b7335edabc5bec9`, the display version and README. The accelerator sources and CUDA scoring defaults are unchanged. Movie tiling was not shipped ([[POL-M06]]).

Artifacts relative to [[FIX-POL-CPU-922371]] campaign root: `runs/v14-archive/{source.sha,relion-opt-v14.tar.gz.sha256,configure.log,build.log,install.log,version.txt,ldd.txt,executables.sha256,verified.txt}` and `runs/v14-archive/logs/`. Source archive SHA-256 `6ab185a528a4e3156d8eb40782b5a8711480f03c74937ff3425b2aa5a20eda6e`. `build-v14-archive.sh` extracted a clean non-Git archive, fully built/installed the enabled CPU/headless suite (GCC 14.2, Open MPI 5.0.7, system double FFTW with threads, CMake 3.26.4) and exercised the installed binaries. Both checked local launchers are in `bin/v14`; `--version` reports `5.1.1-relion-opt-v14`. The initial targeted-build preflight linked all selected apps but `cmake --install` failed on the first unrelated unbuilt app (`relion_align_symmetry`). The final README and gate use the full build before install; the targeted-build alternative runs directly from `build-polish/bin/`. Failed receipt retained at `runs/v14-install-preflight/`.

- Native 8192² TIFF resume at a 300 px output box: installed 1 rank/j8 and 2 ranks/j8 matched stack planes, geometry, both STARs and frame B-factors exactly against the previously qualified TIFF build ([[EXP-POL-TIFF]]). Both skipped unused reference projectors. Two-rank coverage is correctness, not two-movie scaling.
- Empty resume: installed candidate built masked 256³ projectors with eight FFT threads and produced identical fitted tracks and all three FCC payloads to the low-RAM donor ([[EXP-POL-RAM]]). Serial FFTW fallback was qualified on the donor path ([[EXP-POL-REFERENCE-FALLBACK]]), not rebuilt as a separate v14 variant.
- Report spy: installed `shiny.star` was present at report entry; `--skip_log_pdf` made no report call and produced exact cropped particle outputs. Real PDF rendering not tested.
- `cuda-configure.log`: same archive configured under CUDA 13.2 for `sm_89` and generated expected CUDA links. This is configure-only; no v14 native Pascal build, GPU refinement run, 1600³ production transform, 40-core throughput, production FSC or full-node memory measurement. No target-cluster process or installed v13 executable was changed.
