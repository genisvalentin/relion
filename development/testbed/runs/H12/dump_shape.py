#!/usr/bin/env python3
"""Shape of captured BP8 calls (RELION_BP8_DUMP files): image size, fine-pass candidates and significant pairs per call,
BP8 grid under the current and alternative orientation splits, and the number of fine diff2 jobs (= projections) under the
upstream run-based job builder (consecutive translations, chunk 4/7/8) vs grouping all candidate translations of an
orientation (cap 8/16/32). Usage: dump_shape.py DUMP..."""
import sys, numpy as np
LOW = np.finfo(np.float32).min

def jobs(idx, chunk, consecutive):
    n = 0; tk = 0; prev = None
    for j in idx:
        if tk >= chunk or (consecutive and prev is not None and j != prev + 1 and tk > 0):
            n += 1; tk = 0
        tk += 1; prev = j
    return n + (1 if tk > 0 else 0)

rows = []
for f in sys.argv[1:]:
    b = open(f, 'rb').read()
    hdr = np.frombuffer(b[:96], dtype=np.int64); sc = np.frombuffer(b[96:108], dtype=np.float32)
    imgX, imgY, T, O = (int(v) for v in hdr[:4]); npx = imgX * imgY
    a = np.frombuffer(b[108:], dtype=np.float32)
    o = 4 * npx + 2 * T; w = a[o:o + O * T].reshape(O, T)
    cand = w > LOW; sig = w >= sc[0]
    live = sig.any(1)
    npxb = (npx + 127) // 128
    ny_def = max(1, min(4, (600 + npxb - 1) // npxb))
    J = {}
    for name, ch, cons in (("c4", 4, True), ("c7", 7, True), ("c8", 8, True), ("g8", 8, False), ("g16", 16, False), ("g32", 32, False)):
        J[name] = sum(jobs(np.nonzero(cand[i])[0], ch, cons) for i in range(O) if cand[i].any())
    rows.append((f.split('/')[-1], imgX, imgY, T, O, int(cand.sum()), int(sig.sum()), int(live.sum()), npxb, ny_def, J))
    print(f"{rows[-1][0]:16s} img {imgX}x{imgY} T={T} O={O} cand={cand.sum()} sig_pairs={sig.sum()} live_ori={live.sum()} "
          f"sig/live={sig.sum()/max(1,live.sum()):.1f} npxb={npxb} ny_def={ny_def} jobs " +
          " ".join(f"{k}={v}" for k, v in J.items()))
tot = {k: sum(r[10][k] for r in rows) for k in rows[0][10]}
print("TOTAL jobs", " ".join(f"{k}={v} ({tot['c4']/v:.2f}x fewer)" for k, v in tot.items()))
print("TOTAL cand", sum(r[5] for r in rows), "sig pairs", sum(r[6] for r in rows), "live ori", sum(r[7] for r in rows), "O", sum(r[4] for r in rows))
