#!/usr/bin/env bash
# FD1 screen: same binary, RELION_FD1 on/off (BP8 on in both); E-step + data.star identity
cd /opt/relion-opt-tools/testbed/runs/BP8
bash build.sh > build4.out 2>&1 || { cat build4.out; exit 1; }; tail -1 build4.out
R=/opt/relion-opt-tools/testbed/runs/TRPV5P/replay.sh
rm -rf ab4; FINAL=0 CKPT=17 KEEP=1 bash $R ab4/fd1 BP8 plain
FINAL=0 CKPT=17 KEEP=1 bash $R ab4/nofd1 BP8 plain RELION_FD1=0
for a in fd1 nofd1; do echo -n "$a "; tr '\r' '\n' < ab4/$a/run.log | grep -a "mpiFollowerWorking" | head -1; done
python3 - <<'E'
a=[l for l in open('ab4/fd1/run_it018_data.star') if '@' in l]; b=[l for l in open('ab4/nofd1/run_it018_data.star') if '@' in l]
print('data rows', len(a), len(b), 'identical lines', sum(x==y for x,y in zip(a,b)))
E
