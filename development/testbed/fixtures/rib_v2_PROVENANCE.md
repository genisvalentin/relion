# Ribosome L2 regime fixture v2 (2026-12-02)
Reason: v1 inputs were lost in the accidental deletion of 2026-11-27 (runs/EMPIAR-10028/baseline-30k-r1/run_class001.mrc, fixtures/rib_it001_half1.mrc); not bitwise rebuildable.
- rib_ref_v2.mrc (RG3 and other common_rib.sh regimes): byte copy of runs/D4/global/trunk/rib/run/run_class001.mrc = native RIB-30K auto-refine final map ("native-trunk3", builds/D4P3g, masked 0.143 = 3.779 A).
- rib_it001_half1_v2.mrc (RE2): run_it001_half1_class001.mrc of a native RIB-30K auto-refine (builds/I56, source 8eba9985, src = opt/int3 e0e71826), stopped after it001; command: runs/A2w/fixture_v2/run_auto.sh (flags.txt alongside), driver make_rib_v2.sh.
- sha256: rib_v2.sha256. Results on v2 are not comparable with v1 head-golden/replay numbers.
