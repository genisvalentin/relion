"""relopt command line: ``cd <vault>/tools && python3 -m relopt <command> ...``

Commands
  log LOG_OR_RUN_DIR [--iterations] [--json OUT]       parse a RELION log
  run RUN_DIR [--arm NAME] [--json OUT]                run summary (log + FSC + cache), schema-validated
  fsc REF_DIR CAND_DIR...                              pure-Python fsc_metrics gate (0.10 Å + strict)
  itercmp CAND_RUN CTL_RUN [--stage expectation]       iteration-matched stage comparison
  compare --fixture F --control NAME --candidate NAME --pair CTL CAND FIRST [...]
          [--pinned DIR] [--json OUT] [--md OUT]       paired comparison (schema-validated) + Markdown
  nsys SQLITE... [--trace cuda] [--json OUT] [--md OUT] stream-aggregate nsys sqlite exports
  schema list | schema validate NAME FILE.json
  exp new ID --title T --issue I [--issue ...] [--kind K] [--layer L] [--fixture F]
  exp set ID key=JSON [key=JSON ...]                   update frontmatter (Bases read these)
  exp put ID NAME [--heading H] (--file MD | stdin)    replace/insert a generated block
  exp link ID ISSUE                                    add the issue -> experiment backlink
  base show BASE | base add-column BASE PROP [--view V ...] [--after P]
  check [--testbed DIR]                                run tools/check_vault.py
"""
import argparse
import json
import subprocess
import sys
from pathlib import Path

from . import artifacts, logs, nsys, report, schema, stats, vault


def _dump(obj, path=None):
    text = json.dumps(obj, indent=1, default=str)
    if path:
        Path(path).write_text(text + '\n')
        print(f'wrote {path}', file=sys.stderr)
    else:
        print(text)


def _log_path(p):
    p = Path(p)
    return report.find_log(p) if p.is_dir() else p


def cmd_log(a):
    r = logs.parse_refine_log(_log_path(a.path))
    if not a.iterations:
        r = {k: v for k, v in r.items() if k not in ('iterations', 'schedule', 'timer_totals', 'warnings')}
        r['top_timers'] = dict(sorted(logs.parse_refine_log(_log_path(a.path))['timer_totals'].items(), key=lambda kv: -kv[1])[:12])
    _dump(r, a.json)


def cmd_run(a):
    s = report.summarize_run(a.run_dir, a.arm)
    schema.check(s, 'run-summary')
    _dump(s, a.json)


def cmd_fsc(a):
    ref = artifacts.fsc_metrics(a.ref)
    print(f'{Path(a.ref).name:28s} masked0.143 {ref["masked_0143"]:.4f}  masked0.5 {ref["masked_05"]:.4f}  meanFSC {ref["mean_fsc_60_120"]:.5f}')
    ok = True
    for c in a.cand:
        g = artifacts.fsc_gate(a.ref, c)
        ok &= g['pass_010']
        print(f'{Path(c).name:28s} Δ0.143 {g["delta_0143"]:+.5f}  Δ0.5 {g["delta_05"]:+.5f}  ΔmeanFSC {g["delta_mean_fsc"]:+.5f}  '
              f'grid={"match" if g["grid_match"] else "MISMATCH"}  0.10Å={"PASS" if g["pass_010"] else "FAIL"}  strict={"PASS" if g["pass_strict"] else "FAIL"}')
    return 0 if ok else 1


def cmd_itercmp(a):
    _dump(stats.iteration_matched(logs.parse_refine_log(_log_path(a.cand)), logs.parse_refine_log(_log_path(a.ctl)), a.stage))


def cmd_compare(a):
    pairs = [tuple(p) for p in a.pair]
    c = report.build_comparison(pairs, fixture=a.fixture, control=a.control, candidate=a.candidate, pinned=a.pinned)
    schema.check(c, 'paired-comparison')
    if a.json:
        _dump(c, a.json)
    md = report.md_comparison(c)
    if a.md:
        Path(a.md).write_text(md + '\n')
    print(md)
    return 0 if c['quality']['all_pass_010'] else 1


def cmd_nsys(a):
    out = {}
    for p in a.sqlite:
        s = nsys.summarize(p)
        s['trace'] = a.trace
        schema.check(s, 'nsys-summary')
        out[Path(p).stem] = s
    if a.json:
        _dump(out, a.json)
    md = report.md_nsys(out)
    if a.md:
        Path(a.md).write_text(md + '\n')
    print(md)


def cmd_schema(a):
    if a.action == 'list':
        print('\n'.join(schema.available()))
        return 0
    errs = schema.validate(json.loads(Path(a.file).read_text()), schema.load(a.name))
    print('\n'.join(errs) or 'valid')
    return 1 if errs else 0


def _exp(exp_id):
    return vault.Note(vault.VAULT / 'Experiments' / f'{exp_id}.md')


def cmd_exp(a):
    if a.action == 'new':
        n = vault.new_experiment(a.id, a.title, a.issue, kind=a.kind, test_layer=a.layer, fixture_id=a.fixture)
        for i in a.issue:
            vault.link_experiment_from_issue(i, a.id)
        print(n.path)
    elif a.action == 'set':
        kv = {}
        for item in a.kv:
            k, _, v = item.partition('=')
            try:
                kv[k] = json.loads(v)
            except ValueError:
                kv[k] = v
        n = _exp(a.id).set(**kv)
        errs = schema.validate(n.props, schema.load('experiment-frontmatter'))
        if errs:
            raise SystemExit('refusing to save: ' + '; '.join(errs))
        n.save()
        print({k: n.props[k] for k in kv})
    elif a.action == 'put':
        content = Path(a.file).read_text() if a.file else sys.stdin.read()
        _exp(a.id).put_generated(a.name, content, heading=a.heading).save()
        print(f'{a.id}: block {a.name} updated')
    elif a.action == 'link':
        print('linked' if vault.link_experiment_from_issue(a.issue, a.id) else 'already linked')


def cmd_base(a):
    if a.action == 'show':
        o = vault.read_base(a.base)
        for v in o.get('views', []):
            print(f'- {v.get("name")}: {", ".join(v.get("order", []))}' + (f'  [filter: {v["filters"]}]' if 'filters' in v else ''))
    else:
        print('changed' if vault.base_add_column(a.base, a.prop, views=a.view, after=a.after) else 'unchanged')


def cmd_check(a):
    argv = [sys.executable, str(vault.VAULT / 'tools' / 'check_vault.py')] + (['--testbed', a.testbed] if a.testbed else [])
    return subprocess.call(argv)


def main(argv=None):
    p = argparse.ArgumentParser(prog='relopt', description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest='cmd', required=True)
    s = sub.add_parser('log'); s.add_argument('path'); s.add_argument('--iterations', action='store_true'); s.add_argument('--json'); s.set_defaults(f=cmd_log)
    s = sub.add_parser('run'); s.add_argument('run_dir'); s.add_argument('--arm'); s.add_argument('--json'); s.set_defaults(f=cmd_run)
    s = sub.add_parser('fsc'); s.add_argument('ref'); s.add_argument('cand', nargs='+'); s.set_defaults(f=cmd_fsc)
    s = sub.add_parser('itercmp'); s.add_argument('cand'); s.add_argument('ctl'); s.add_argument('--stage', default='expectation'); s.set_defaults(f=cmd_itercmp)
    s = sub.add_parser('compare'); s.add_argument('--fixture', required=True); s.add_argument('--control', required=True)
    s.add_argument('--candidate', required=True); s.add_argument('--pair', nargs=3, action='append', required=True, metavar=('CTL', 'CAND', 'FIRST'))
    s.add_argument('--pinned'); s.add_argument('--json'); s.add_argument('--md'); s.set_defaults(f=cmd_compare)
    s = sub.add_parser('nsys'); s.add_argument('sqlite', nargs='+'); s.add_argument('--trace', default=None); s.add_argument('--json'); s.add_argument('--md'); s.set_defaults(f=cmd_nsys)
    s = sub.add_parser('schema'); s.add_argument('action', choices=['list', 'validate']); s.add_argument('name', nargs='?'); s.add_argument('file', nargs='?'); s.set_defaults(f=cmd_schema)
    s = sub.add_parser('exp'); es = s.add_subparsers(dest='action', required=True)
    e = es.add_parser('new'); e.add_argument('id'); e.add_argument('--title', required=True); e.add_argument('--issue', action='append', required=True)
    e.add_argument('--kind', default='comparison'); e.add_argument('--layer'); e.add_argument('--fixture')
    e = es.add_parser('set'); e.add_argument('id'); e.add_argument('kv', nargs='+')
    e = es.add_parser('put'); e.add_argument('id'); e.add_argument('name'); e.add_argument('--heading'); e.add_argument('--file')
    e = es.add_parser('link'); e.add_argument('id'); e.add_argument('issue')
    s.set_defaults(f=cmd_exp)
    s = sub.add_parser('base'); bs = s.add_subparsers(dest='action', required=True)
    b = bs.add_parser('show'); b.add_argument('base')
    b = bs.add_parser('add-column'); b.add_argument('base'); b.add_argument('prop'); b.add_argument('--view', action='append'); b.add_argument('--after')
    s.set_defaults(f=cmd_base)
    s = sub.add_parser('check'); s.add_argument('--testbed'); s.set_defaults(f=cmd_check)
    a = p.parse_args(argv)
    return a.f(a) or 0


if __name__ == '__main__':
    raise SystemExit(main())
