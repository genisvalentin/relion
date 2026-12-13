#!/usr/bin/env bash
set -euo pipefail
cd /opt/relion-opt-tools/testbed
T=$PWD; R=$T/runs/Q5-correctness; S=$T/src/wt/Q5-correctness; B=$T/builds/Q5-correctness; C=$T/builds/Q5-integration-native
P=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
PIN=$T/runs/Q6-ctf-parity/qualification.0JUlS0/provenance.txt
LOCK=/tmp/relion-opt-build-or-bench.lock
[[ $(git -C "$S" rev-parse --short HEAD) == d85bcfdf && -z $(git -C "$S" status --porcelain) && ! -e $B/CMakeCache.txt ]]
for k in ${!RELION_@}; do unset "$k"; done
unset NRANKS NTHREADS POOL PREREAD LOCAL_ORDER RANK_WRAPPER EXTRA_FLAGS GPU_LOCK_ALLOW_BUSY CUDA_VISIBLE_DEVICES
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-} OPENBLAS_NUM_THREADS=1 PYTHONPATH=$T/runs/A1/pydeps CUDA_MPS_PIPE_DIRECTORY=$R/no-mps
(cd "$P"; grep -E '^[a-f0-9]{64}  ' "$PIN" | sha256sum -c -) > "$R/input-pin.log"
echo INPUTS_VERIFIED
flock "$LOCK" bash -euc 'cmake -S "$1" -B "$2" -DCUDA=ON -DCUDA_ARCH=89 -DCMAKE_CUDA_ARCHITECTURES=89 -DCMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc -DCUDAToolkit_ROOT=/opt/cuda/current -DCMAKE_BUILD_TYPE=Benchmarking -DGUI=OFF -DFETCH_WEIGHTS=OFF -DRELION_NVCC_FLAGS_BENCHMARKING="--default-stream per-thread -Xcompiler -fopenmp -DTIMING -DCUDA_BENCHMARK"; cmake --build "$2" --parallel 6 --target refine refine_mpi' _ "$S" "$B" > "$R/native-build.log" 2>&1
for e in "$B/bin/relion_refine" "$B/bin/relion_refine_mpi" "$C/bin/relion_refine_mpi"; do
 tag=$(basename "$(dirname "$(dirname "$e")")")-$(basename "$e")
 /opt/cuda/current/bin/cuobjdump --list-elf "$e" > "$R/$tag.cubins.txt"; grep -q sm_89 "$R/$tag.cubins.txt"
 "$e" --version | tee "$R/$tag.version.txt"; grep -Fq 'CUDA-ACC=single' "$R/$tag.version.txt"
 sha256sum "$e" | tee -a "$R/native-build.log"
done
echo BUILD_EXIT=0 >> "$R/native-build.log"
echo BUILD_VERIFIED
for m in control fixed; do
 out=$R/$m; mkdir "$out"
 bin=$C/bin; [[ $m == control ]] || bin=$B/bin
 flock "$LOCK" "$T/gpu_lock.sh" env OUTDIR="$out" RELION_BIN="$bin" bash "$T/fixtures/L3.sh" > "$out/refine.log" 2>&1
 grep -Fxq 'EXIT_CODE 0' "$out/refine.log"
 for h in 1 2; do
  grep -Fq "Thread 0 on follower $h mapped to device 0" "$out/refine.log"
  test -s "$out/run_half${h}_class001_unfil.mrc"
 done
 flock "$LOCK" bash "$T/tools/postproc.sh" "$out" > "$out/postproc.log" 2>&1
done
python3 - "$R" <<'VERIFY'
import shlex,sys
from pathlib import Path
r=Path(sys.argv[1]); expected=None
for p in (r.parent/'Q5-integration/native/L3',r/'control',r/'fixed'):
 a=shlex.split((p/'run_it001_optimiser.star').read_text().splitlines()[1][2:]); assert a[a.index('--o')+1]==str(p/'run'); a[a.index('--o')+1]='OUT'
 if expected is None: expected=a
 else: assert a==expected, (p,a)
VERIFY
sha256sum -c <(grep -E '^[a-f0-9]{64}  ' "$R/native-build.log")
python3 tools/fsc_metrics.py --gate "$R/control" "$R/fixed" | tee "$R/fsc-paired.txt"
python3 tools/fsc_metrics.py --gate runs/L3/baseline_pad1 "$R/control" "$R/fixed" | tee "$R/fsc-pinned.txt"
echo L3_GATE_PASS
OPENBLAS_NUM_THREADS=1 python3 "$R/helical_smoke.py" | tee "$R/helical-smoke.log"
echo QUALIFICATION_EXIT=0
