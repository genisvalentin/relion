#!/bin/bash
# H8-S3 chain 4: build builds/H8S3 (opt/int8 + MEMPROBE + configurable per-thread reservation).
# Probe: device memory the worker threads use outside the pool (H8_MEMPROBE) at j8 and j16 with the upstream
# 200 MB/thread reservation, plus A2_STATS (j16 = A2 starved today). Diagnostic arms only (GATES=0).
set -u
T=/opt/relion-opt-tools/testbed
mkdir -p $T/runs/H8S3; cd $T/runs/H8S3
echo "== build $(date +%T)"
bash $T/runs/X10/wp/build_wp.sh H8S3 > build.out 2>&1; tail -1 build.out
grep -q BUILD_OK build.out || { echo BUILD_FAILED; grep -m5 -B2 -A8 " error" $T/builds/H8S3/build.log | head -60; exit 1; }
echo "== probe $(date +%T)"
GATES=0 B=H8S3 O=$T/runs/H8S3/probe ARMS="m16:NTHREADS=16,RELION_H8_MEMPROBE=1 m8:NTHREADS=8,RELION_H8_MEMPROBE=1" bash $T/runs/H10/ab.sh > probe.out 2>&1
sed -n '/^arm /,$p' probe.out | head -6
for a in m16 m8; do
  echo "-- $a"
  grep -a "H8_MEMPROBE" probe/$a/run.log | awk '{for(i=1;i<=NF;i++){if($i=="used_outside_pool_MB")u=$(i+1); if($i=="pool_MB")p=$(i+1); if($i=="free_after_setup_MB")f=$(i+1)}; print $2, $3, "pool", p, "free_after_setup", f, "outside", u}' | sort -t= -k3 -n | awk '{print}' | head -50
  grep -a "A2_STATS" probe/$a/run.log | cut -c1-140
  grep -a "^A2:" probe/$a/run.log | sort | uniq -c | head -5
done
echo "CHAIN4_DONE $(date +%T)"
