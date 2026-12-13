#!/usr/bin/env python3
"""Per-SASS-instruction breakdown of one profiled launch (ncu --set full report, source page).

usage: ncu_sass.py REPORT KERNEL_REGEX [LAUNCH_SKIP]   (LAUNCH_SKIP among the matching launches, default 0)
Prints executed warp instructions, the hot-loop body (instructions executed >= 90% of the per-instruction maximum),
its share of executed instructions and of warp-stall samples, the opcode mix, and executed instructions per hot-loop
iteration (total / max per-instruction count).
"""
import collections, csv, io, re, subprocess, sys

NCU = '/opt/cuda/current/bin/ncu'


def main():
    rep, k = sys.argv[1], sys.argv[2]
    skip = sys.argv[3] if len(sys.argv) > 3 else '0'
    out = subprocess.run([NCU, '-i', rep, '--page', 'source', '--csv', '--print-source', 'sass', '-k', 'regex:' + k,
                          '--launch-skip', skip, '--launch-count', '1'], capture_output=True, text=True, check=True).stdout
    rows = list(csv.reader(io.StringIO(out)))
    kname, hdr, data = rows[0][1], rows[1], rows[2:]
    ia, isrc = hdr.index('Address'), hdr.index('Source')
    ie, iw = hdr.index('Instructions Executed'), hdr.index('Warp Stall Sampling (All Samples)')
    ins = []
    for r in data:
        try:
            ins.append((r[isrc].strip(), int(r[ie]), int(r[iw])))
        except (ValueError, IndexError):
            pass
    tot, totw = sum(x[1] for x in ins), sum(x[2] for x in ins)
    mx = max(x[1] for x in ins)
    loop = [x for x in ins if x[1] >= 0.9 * mx]
    opc = collections.Counter()
    for s, n, _ in ins:
        opc[re.sub(r'^@!?U?P\w+\s+', '', s).split()[0].split('.')[0]] += n
    lop = collections.Counter(re.sub(r'^@!?U?P\w+\s+', '', s).split()[0] for s, _, _ in loop)
    print(kname[:110])
    print(f'executed warp instructions {tot / 1e9:.3f} G; hot-loop iterations (max per instruction) {mx / 1e6:.1f} M; '
          f'instructions per iteration {tot / mx:.1f}')
    print(f'hot loop: {len(loop)} SASS instructions, {100 * sum(x[1] for x in loop) / tot:.1f}% of executed, '
          f'{100 * sum(x[2] for x in loop) / max(totw, 1):.1f}% of stall samples')
    print('opcode mix: ' + ', '.join(f'{o} {100 * n / tot:.1f}%' for o, n in opc.most_common(14)))
    print('hot-loop opcodes: ' + ', '.join(f'{o} x{n}' for o, n in lop.most_common()))


if __name__ == '__main__':
    main()
