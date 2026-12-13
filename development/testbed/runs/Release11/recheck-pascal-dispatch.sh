#!/usr/bin/env bash
# Recheck v11 Pascal build dispatch and likelihood rescoring. Ada/PTX is not P100 evidence.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
S=$T/src/wt/Release11
TK=$T/toolchains/cuda-12.9.1-glibc241
B=$T/builds/V11-PascalFlag
D=$(realpath -m "${1:?fresh output}")
sha=3701edccc2592562e76692584e1d1fb82933dc52
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
mkdir "$D"
[[ $(git -C "$S" rev-parse HEAD) == "$sha" && -z $(git -C "$S" status --porcelain) ]]
[[ $(git -C "$S" rev-parse HEAD^{tree}) == $(<"$B/source.tree") ]]
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDAARCHS CUDAFLAGS CUDACXX CUDAHOSTCXX CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY GPU_LOCK_ALLOW_BUSY EXTRA_FLAGS LAUNCH SUBSET RELION_EXE
export LD_LIBRARY_PATH="$TK/lib64:${LD_LIBRARY_PATH:-}" OPENBLAS_NUM_THREADS=1
(cd "$B"; sha256sum -c executables.sha256) | tee "$D/build-hashes.log"
for name in relion_refine relion_refine_mpi; do
    "$TK/bin/cuobjdump" --list-elf "$B/bin/$name" > "$D/$name.cubins"
    [[ $(grep -oE 'sm_[0-9]+\.' "$D/$name.cubins" | sort -u) == sm_60. ]]
done
for build in V11-PascalDefault V11-PascalFlag V11-PascalOverride V11-PascalMixedFlag; do
    want=0
    case "$build" in V11-PascalFlag|V11-PascalMixedFlag) want=1 ;; esac
    f=$T/builds/$build/src/apps/CMakeFiles/relion_gpu_util.dir/flags.make
    test -s "$f"
    for macro in RELION_A2_BATCH_ENABLED RELION_PASCAL_FP32_GEMM; do
        actual=0
        if grep -qw -- "-D$macro" "$f"; then actual=1; fi
        [[ $actual == "$want" ]]
    done
    echo "PASCAL_COMPILE_PROFILE $build gemm=$want"
done
cmake -P "$S/tests/cuda-profile.cmake"
for mode in off on; do
    defs=()
    if [[ $mode == on ]]; then defs=(-DRELION_PASCAL_FP32_GEMM); fi
    for major in 0 5 6 7 8; do
        c++ -std=c++17 -I "$S" "${defs[@]}" "-DRELION_CUDA_PROFILE_MAJOR=$major" -fsyntax-only "$S/tests/cuda-profile.cpp"
        c++ -std=c++17 -I "$S" -I "$TK/include" "${defs[@]}" "-DRELION_CUDA_PROFILE_MAJOR=$major" "$S/tests/c1_tf32_dispatch.cpp" -o "$D/tf32-$mode-$major"
        "$D/tf32-$mode-$major"
        rm "$D/tf32-$mode-$major"
    done
done
for mode in default norescore; do
    out=$D/g3-$mode
    mkdir "$out"
    opts=()
    if [[ $mode == norescore ]]; then opts=(RELION_A2_RESCORE=0); fi
    "$T/gpu_lock.sh" env "${opts[@]}" NTHREADS=4 RELION_BIN="$B/bin" OUTDIR="$out/run" bash "$T/fixtures/regimes/G3.sh" > "$out/run.log" 2>&1
    grep -qx 'EXIT_CODE 0' "$out/run.log"
    ! grep -Eq '^A0_TF32 |^A7_LT ' "$out/run.log"
    stats=$(grep '^A2_STATS ' "$out/run.log")
    [[ $stats =~ gemm_calls=([1-9][0-9]*) ]]
    gemms=${BASH_REMATCH[1]}
    [[ $stats =~ [[:space:]]rescored=([0-9]+)[[:space:]] ]]
    count=${BASH_REMATCH[1]}
    if [[ $mode == default ]]; then [[ $count != 0 ]]; else [[ $count == 0 ]]; fi
    echo "G3_ADA_PTX $mode gemms=$gemms rescored=$count"
    test -s "$out/run/run_it001_data.star"
    bash "$T/tools/clean_run.sh" "$out/run" > "$out/cleanup.log"
done
echo PASCAL_DISPATCH_CHECK_PASS
