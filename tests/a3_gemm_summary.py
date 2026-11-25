#!/usr/bin/env python3
"""Summarise a3_gemm_screen receipts (<OUT>/{RG3,G3}.json) into a Markdown table."""
import json, os, sys

out = sys.argv[1]
src = open(os.path.join(out, 'source.sha')).read().strip()
print(f'# A3 GEMM screen (shared projection matrix + batched FP32 SGEMM) vs production v3\n')
print(f'Source `{src}`; tool `tests/a3_gemm_screen.cu`; build command in `build.cmd`.\n')
for name in ('RG3', 'G3'):
    p = os.path.join(out, name + '.json')
    if not os.path.exists(p):
        continue
    r = json.load(open(p))
    print(f"## {name}: O={r['O']} T={r['T']} P={r['P']} ({len(r['captures'])} distinct particles, {r['device']})\n")
    print(f"- {r['batching']}\n- {r['gemm']}\n- repeats {r['repeats']}; {r['timing']}\n")
    v3 = r['production_v3_ms']
    print(f"Sustained (back-to-back, GPU at its 35 W power cap): proj build {r['proj_build_ms']:.3f} ms; production v3 "
          f"{v3:.3f} ms/particle (isolated {r['production_v3_isolated_ms']:.3f}, of which prep {r['prep_kernel_ms']:.3f}); "
          f"square SGEMM 4096 {r['sgemm4096_tflops']:.2f} TFLOP/s\n")
    print('| B | layout | batch ms | per-particle ms | GEMM-only per particle ms | GEMM TFLOP/s | speedup vs v3 |')
    print('|---|---|---|---|---|---|---|')
    for b in r['batches']:
        print(f"| {b['B']} | {b['layout']} | {b['batch_ms']:.3f} | {b['per_particle_ms']:.3f} | {b['gemm_only_per_particle_ms']:.3f} | "
              f"{b['gemm_xr_tflops']:.2f} | {b['speedup_vs_v3']:.2f}x |")
    d = r['duty_cycled']
    print(f"\nDuty-cycled ({d['gap_ms']} ms idle before each sample, layout 0): proj build {d['proj_build_ms']:.3f} ms; "
          f"production v3 {d['production_v3_ms']:.3f} ms\n")
    print('| B | per-particle ms | speedup vs v3 |')
    print('|---|---|---|')
    for b in d['batches']:
        print(f"| {b['B']} | {b['per_particle_ms']:.3f} | {b['speedup_vs_v3']:.2f}x |")
    m = r['memory_bytes']
    MB = 1 << 20
    print(f"\nMemory: Proj {m['proj']/MB:.1f} MiB + |Proj|^2 {m['absq']/MB:.1f} MiB = {m['proj_plus_absq']/MB:.1f} MiB; "
          f"batch workspace at B=32 {m['batch_workspace_Bmax32']/MB:.1f} MiB (+ prep scratch {m['extra_prep_scratch_Bmax32']/MB:.1f} MiB); "
          f"model textures {m['model_textures']/MB:.1f} MiB\n")
    print(f"Batch(B={len(r['captures'])}) vs B=1 max |diff| per layout: {r['batch_vs_b1_max_abs']}; "
          f"PEDANTIC vs DEFAULT math max |diff|: {r['pedantic_vs_default_math_max_abs']}\n")
    print('| particle | arm | max rel | max abs(score-min) | same, d<30 | argmin | top-1000 rank changed / set missing | top-1000 orient. rank changed / missing |')
    print('|---|---|---|---|---|---|---|---|')
    for n in r['numerics']:
        for arm in ('gemm_l0_vs_golden', 'gemm_l1_vs_golden', 'production_vs_golden', 'gemm_l0_vs_fp64', 'golden_vs_fp64'):
            s = n[arm]
            am = 'same' if s['argmin_match'] else f"DIFF (ref d-min {s['ref_score_minus_min_at_argmin']:.3g})"
            print(f"| {n['part_id']} | {arm} | {s['max_rel']:.2e} | {s['max_abs_score_minus_min']:.2e} | {s['max_abs_score_minus_min_sig30']:.2e} | {am} | "
                  f"{s['top1000_rank_changed']} / {s['top1000_set_missing']} | {s['top1000_orient_rank_changed']} / {s['top1000_orient_set_missing']} |")
    print()
