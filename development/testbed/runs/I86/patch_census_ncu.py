#!/usr/bin/env python3
"""Apply after runs/I86/queue-r1.sh has finished (census.py is re-read by every new census process).
Adds ncu arms to runs/I63/census.py: follower rank 1 runs under ncu (--set full) for NCU_N launches of the kernels
matching NCU_K after NCU_SKIP launches; the leader and rank 2 run plain. Wall is not comparable (diagnostic only)."""
from pathlib import Path

p = Path('/opt/relion-opt-tools/testbed/runs/I63/census.py')
s = p.read_text()
if "'QN'" in s:
    raise SystemExit('already applied')
rep = [
("""    'QD': dict(build='I86', env={'RELION_STAGE_TIMERS': '1', 'RELION_MSTEP_TIMERS': '1'}),
}""",
"""    'QD': dict(build='I86', env={'RELION_STAGE_TIMERS': '1', 'RELION_MSTEP_TIMERS': '1'}),
    # ncu on follower rank 1 (diagnostic; NCU_K kernel regex, NCU_SKIP, NCU_N from the launching environment)
    'QN': dict(build='I86', env={}),
}"""),
("""TRACED = ('T', 'NT', 'HT', 'NX')
""",
"""TRACED = ('T', 'NT', 'HT', 'NX')
NCU_ARMS = ('QN',)
NCU = '/opt/cuda/current/bin/ncu'
"""),
("""def run_one(out, point, arm):""",
"""def write_ncu_wrapper(d):
    w = d / 'ncu_wrap.sh'
    k = os.environ.get('NCU_K', 'wavg_tiled|backproject3D_bp8|diff2_fine')
    skip = os.environ.get('NCU_SKIP', '3000')
    n = os.environ.get('NCU_N', '60')
    w.write_text(f'''#!/bin/bash
# ncu on follower rank 1 only ({n} launches of kernels matching '{k}' after {skip}); other ranks plain
if [ "${{OMPI_COMM_WORLD_RANK:-0}}" = "1" ]; then
  exec {NCU} --target-processes all -k regex:'{k}' --launch-skip {skip} --launch-count {n} --set full -f -o {d}/ncu/rep "$@"
else
  exec "$@"
fi
''')
    w.chmod(0o755)
    return w


def run_one(out, point, arm):"""),
("""    if base_arm(arm) in TRACED:
        (d / 'trace').mkdir()
        pre_cmd.append(str(write_wrapper(d)))
""",
"""    if base_arm(arm) in TRACED:
        (d / 'trace').mkdir()
        pre_cmd.append(str(write_wrapper(d)))
    if base_arm(arm) in NCU_ARMS:
        (d / 'ncu').mkdir()
        pre_cmd.append(str(write_ncu_wrapper(d)))
"""),
("""    limit = POINTS[point]['limit'] * (2 if base_arm(arm) in TRACED else 1)""",
"""    limit = POINTS[point]['limit'] * (2 if base_arm(arm) in TRACED + NCU_ARMS else 1)"""),
("""    if base_arm(arm) in TRACED:
        for r in (1, 2):""",
"""    if base_arm(arm) in NCU_ARMS:
        rep = d / 'ncu/rep.ncu-rep'
        if not rep.exists():
            problems.append('missing ncu report')
        else:
            x = subprocess.run([NCU, '-i', str(rep), '--page', 'details', '--csv'], capture_output=True, text=True)
            (d / 'ncu/details.csv').write_text(x.stdout)
            x = subprocess.run([NCU, '-i', str(rep), '--page', 'raw', '--csv'], capture_output=True, text=True)
            (d / 'ncu/raw.csv').write_text(x.stdout)
    if base_arm(arm) in TRACED:
        for r in (1, 2):"""),
("""                         'OB7', 'OS1', 'OSP', 'OBO', 'Q', 'Q0', 'QS', 'QS0', 'QD') and not i66_fast_line:""",
"""                         'OB7', 'OS1', 'OSP', 'OBO', 'Q', 'Q0', 'QS', 'QS0', 'QD', 'QN') and not i66_fast_line:"""),
]
for a, b in rep:
    assert s.count(a) == 1, a[:70]
    s = s.replace(a, b)
p.write_text(s)
print('census.py: ncu arms added')
