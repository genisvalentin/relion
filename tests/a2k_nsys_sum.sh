#!/usr/bin/env bash
# Kernel-time summary of the A2k nsys runs: per arm/regime, total GPU time of the cuBLAS SGEMM kernels and of the A2
# kernels (build_proj, build_rhs, image_norm, combine, rescore*), from `nsys stats cuda_gpu_kern_sum`.
# Usage: a2k_nsys_sum.sh runs/A2k/nsys
set -euo pipefail
D=$1
for f in "$D"/*/*/prof.nsys-rep; do
  out=${f%.nsys-rep}_kern.csv
  [[ -s $out ]] || /opt/cuda/current/bin/nsys stats --report cuda_gpu_kern_sum --format csv --force-export=true -o "${f%.nsys-rep}" "$f" > /dev/null 2>&1 || true
  csv=$(ls "${f%.nsys-rep}"_cuda_gpu_kern_sum*.csv 2>/dev/null | head -1)
  [[ -n $csv ]] && cp "$csv" "$out"
done
python3 - "$D" <<'EOF'
import csv, glob, os, sys
D = sys.argv[1]
print('| regime | build | SGEMM kernels: calls / total ms | top SGEMM kernel (calls, avg us) | A2 kernels ms (proj build / rhs / norm / combine / rescore) | diff2_coarse v3 ms |')
print('|---|---|---|---|---|---|')
for f in sorted(glob.glob(f'{D}/*/*/prof_kern.csv')):
    R, a = f.split('/')[-3], f.split('/')[-2]
    rows = list(csv.DictReader(open(f)))
    def ns(r): return float(r['Total Time (ns)'])
    gem = [r for r in rows if any(k in r['Name'].lower() for k in ('gemm', 'cutlass', 'sm80_xmma', 'sm90', 'ampere_s', 'xmma'))]
    def tot(pat): return sum(ns(r) for r in rows if pat in r['Name']) / 1e6
    top = max(gem, key=ns) if gem else None
    print(f"| {R} | {a} | {sum(int(r['Instances']) for r in gem)} / {sum(ns(r) for r in gem)/1e6:.2f} | "
          f"{(top['Name'][:60] + ' (' + top['Instances'] + ', ' + str(round(float(top['Avg (ns)'])/1e3,1)) + ')') if top else '-'} | "
          f"{tot('build_proj_kernel'):.2f} / {tot('build_rhs_kernel'):.2f} / {tot('image_norm_kernel'):.2f} / {tot('combine_kernel'):.2f} / {tot('rescore'):.2f} | {tot('diff2_coarse'):.2f} |")
EOF
