# A2w — A2 slice 2b-1 (per-worker orientation-prior cache)

- Source: `src/wt/A2w`, branch `wp/A2-weights` @ `18f23ed400791b266300a85e4bfc305956ffcd02`
- Build: `runs/A2w/build_a2w.sh` -> `builds/A2w` (`build_a2w.out`: `-O3`, `-march=x86-64-v3`, 0 errors)
- L2 parity: `runs/A2w/parity` (`campaign.sh`, `score.md`, `results.tsv`, `timers/`)
  - off = `RELION_A2_PRIOR_CACHE=0`; on = `RELION_A2_PRIOR_CACHE_STATS=1` (cache on + per-worker counters)
  - G3, L5: PASS (on-vs-off at the same-arm floor, 8/8 exit 0)
  - RG3, RE2: **not run** — pinned inputs missing (`BLOCKED_RG3_RE2.txt`, verbatim errors)
- Stage timers: `runs/A2w/parity/timers/G3/{off,on}/rep1/regime.log`
- BG L3: `runs/A2w/l3` (`summary.md`, `table.md`); order base-r1, a2w-r1, a2w-r2, base-r2
  - mean wall 208.9 s (a2w) vs 211.1 s (base), -1.04%; base spread 1.09% -> inside spread, no wall claim
  - 168 per-iteration maps removed after scoring (`runs/A2w/deleted_files.txt`)
