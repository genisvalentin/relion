#!/usr/bin/env bash
cd /opt/relion-opt-tools/testbed/runs/BP8
bash build.sh > build3.out 2>&1 || { cat build3.out; exit 1; }
tail -1 build3.out
R=/opt/relion-opt-tools/testbed/runs/TRPV5P/replay.sh
rm -rf cap; FINAL=0 CKPT=17 bash $R cap BP8 plain RELION_BP8_DUMP=/opt/relion-opt-tools/testbed/runs/BP8/bp.dump RELION_BP8_DUMP_AT=3000
ls -la bp.dump
/tmp/bp8_replay bp.dump
