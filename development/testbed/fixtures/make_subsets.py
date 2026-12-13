"""ENV-1: deterministic, micrograph-stratified particle subsets from job019 run_data.star (keeps converged poses)."""
import sys, os
SRC = "/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults/Refine3D/job019/run_data.star"
lines = open(SRC).read().split("\n")
# locate data_particles block, its loop header and data lines
i0 = next(i for i, l in enumerate(lines) if l.strip() == "data_particles")
hdr_end = i0
cols = []
j = i0 + 1
while j < len(lines) and (lines[j].strip() == "" or lines[j].strip() == "loop_" or lines[j].startswith("_")):
    if lines[j].startswith("_"): cols.append(lines[j].split()[0])
    j += 1
data = [l for l in lines[j:] if l.strip()]
mic = cols.index("_rlnMicrographName"); half = cols.index("_rlnRandomSubset")
data.sort(key=lambda l: (l.split()[mic], l.split()[cols.index("_rlnImageName")]))
def write(n, name):
    sel = [data[int(round(k * len(data) / n))] for k in range(n)] if n < len(data) else data
    out = "\n".join(lines[:j]) + "\n" + "\n".join(sel) + "\n"
    open(name, "w").write(out)
    h = [s.split()[half] for s in sel]
    print(name, len(sel), "particles; half1/half2 =", h.count("1"), h.count("2"),
          "; micrographs =", len({s.split()[mic] for s in sel}))
write(1000, "sub1000.star"); write(200, "sub200.star"); write(len(data), "full.star")
