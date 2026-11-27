#!/usr/bin/env python3
"""Static validation for the RELION vault; never runs builds, launchers or scorers."""
from pathlib import Path
from collections import Counter
import argparse
import json
import re
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--testbed', type=Path, help='also check artifact paths and saved Git refs')
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
paths = [p for p in root.rglob('*') if p.suffix in ('.md', '.base') and '.git' not in p.parts]
lookup = {p.stem for p in paths} | {p.name for p in paths}
# attachments (figures) may be linked or embedded by file name: ![[name.svg]]
lookup |= {a.name for a in root.rglob('*') if a.suffix.lower() in ('.svg', '.png', '.jpg', '.jpeg', '.pdf') and '.git' not in a.parts}
errors = []

def check(value, message):
    if not value:
        errors.append(message)

def scalar(value):
    value = value.strip()
    if not value or value == '~':
        return None
    try:
        return json.loads(value)
    except ValueError:
        if value.startswith("'") and value.endswith("'"):
            return value[1:-1].replace("''", "'")
        return value

def fields(block):
    result = {}
    key = None
    for line in block.splitlines():
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        item = re.fullmatch(r'\s*- (.*)', line)
        if item and key is not None and (result[key] is None or isinstance(result[key], list)):
            result[key] = (result[key] or []) + [scalar(item[1])]
            continue
        m = re.fullmatch(r'([a-z][a-z_0-9]*): *(.*)', line)
        if not m:
            raise ValueError(f'unsupported property layout: {line!r}')
        key = m[1]
        result[key] = scalar(m[2])
    return result

def props(p):
    text = p.read_text()
    if not text.startswith('---\n'):
        return {}
    try:
        return fields(text.split('---', 2)[1].strip())
    except (ValueError, TypeError) as exc:
        errors.append(f'{p.name}: expected flat scalar/list frontmatter ({exc})')
        return {}

def target(w):
    m = re.fullmatch(r'\[\[([^\]|#]+)\]\]', w or '')
    return m[1] if m else None

issues = {p.stem: props(p) for p in (root/'Issues').glob('*.md')}
exps = {p.stem: props(p) for p in (root/'Experiments').glob('*.md')}
ids = set(issues)|set(exps)
check(len(ids) == len(issues)+len(exps), 'ID appears twice')
check(len({p.stem for p in paths}) == len(paths), 'Ambiguous note/base basename')
for p in paths:
    for lnk in re.findall(r'\[\[([^\]|#]+)', p.read_text()):
        check(lnk in lookup, f'{p.name}: unresolved {lnk}')

env = (root/'05-Test-Environment.md').read_text()
tests = {t for l in env.splitlines() if l.startswith('| L') for t in re.findall(r'L[0-3]-[A-Z0-9]+', l.split('|')[1])}
work = Counter()
legacy = re.findall(r'^\| `([^`]+)` \| \[\[([^\]]+)\]\] \|', (root/'Archive/Legacy-IDs.md').read_text(),re.M)
index = dict(legacy)
check(len(index)==len(legacy), 'Duplicate legacy crosswalk code')
for f in [f'F{k:02d}' for k in range(1,30)]:
    check(f in index, f'Unmapped historical finding: {f}')
source = (root/'Archive/Source/SRC-04-Backlog.md').read_text()
for i in set(re.findall(r'^\| (I\d{2})\s*\|',source,re.M)):
    check(i in index,f'Unmapped historical backlog item: {i}')
for id,m in issues.items():
    p = root/'Issues'/(id+'.md')
    check(m.get('id')==id and m.get('type')=='issue', f'{id}: identity mismatch')
    check(m.get('state') in {'backlog','tracking','ready','active','review','closed'},f'{id}: invalid state')
    check((m.get('state')=='closed')==(m.get('decision') in {'accept','reject','park','supersede'}),f'{id}: invalid decision/state pair')
    check(m.get('test_environment')=='[[05-Test-Environment]]', f'{id}: missing test environment')
    for h in ('Rationale','Designs','Work package','Evidence and decision'):
        check('\n## '+h+'\n' in p.read_text(), f'{id}: missing {h}')
    for d in m.get('blocked_by',[]) + [m[k] for k in ('parent','discovered_in') if m.get(k)]:
        check(target(d) in issues and target(d)!=id,f'{id}: invalid issue relation {d}')
    for t in m.get('test_ids',[]):
        check(t in tests,f'{id}: unknown test ID {t}')
    if m.get('fixture_id'):
        check((root/'Protocols'/(m['fixture_id']+'.md')).is_file(),f'{id}: missing fixture')
    if m.get('state')=='ready':
        check(m.get('base_sha') and m.get('fixture_id') and m.get('test_ids'),f'{id}: incomplete Ready handoff anchors')
        check(not m.get('blocked_by'),f'{id}: Ready but has outstanding prerequisites')
    for w in m.get('work_packages',[]):
        work[w]+=1
        check(index.get(w)==id,f'{id}: owning issue differs from crosswalk for {w}')
for w,n in work.items():check(n==1,f'{w}: {n} owning issues')
for relation in ('blocked_by','parent'):
    def visit(i,trail):
        if i in trail:
            errors.append(f'{relation} cycle via {i}: {trail}')
            return
        ds=issues[i].get(relation)
        for w in (ds or [] if relation=='blocked_by' else [ds] if ds else []):
            d=target(w)
            if d in issues: visit(d,trail+[i])
    for i in issues: visit(i,[])

for id,m in exps.items():
    check(m.get('id')==id and m.get('type')=='experiment',f'{id}: identity mismatch')
    for w in m.get('issues',[]):
        k=target(w)
        check(k in issues,f'{id}: missing issue {w}')
        if k in issues: check(f'[[{id}]]' in (root/'Issues'/(k+'.md')).read_text(),f'{id}: missing backlink from issue {k}')
    if 'wall_delta_pct' in m:
        check(m.get('kind')=='comparison' and m.get('paired_n',0)>0,f'{id}: metric without comparison scope')
    if m.get('fixture_id'):
        check((root/'Protocols'/(m['fixture_id']+'.md')).is_file(),f'{id}: missing fixture')
    if args.testbed:
        for pin in m.get('artifact_paths',[]):
            check(not Path(pin).is_absolute() and (args.testbed/pin).exists(),f'{id}: missing artifact {pin}')
def bases_shape(text):
    """Read just the filter/view shape from JSON or Obsidian's block YAML output."""
    if text.lstrip().startswith('{'):
        return json.loads(text)
    sections = re.split(r'^(filters|views):\s*$', text, flags=re.M)
    parsed = dict(zip(sections[1::2], sections[2::2]))
    if 'filters' not in parsed or 'views' not in parsed:
        raise ValueError('expected block filters and views')
    conjunction = bool(re.search(r'^  and:\s*\n    - ', parsed['filters'], re.M))
    views = []
    for block in re.split(r'(?=^  - type: )', parsed['views'], flags=re.M):
        kind = re.search(r'^  - type: (.*)$', block, re.M)
        if kind:
            name = re.search(r'^    name: (.*)$', block, re.M)
            order = re.search(r'^    order:\s*\n      - ', block, re.M)
            views.append({'type': scalar(kind[1]), 'name': scalar(name[1]) if name else None,
                          'order': bool(order)})
    return {'filters': {'and': conjunction}, 'views': views}

for p in (root/'Views').glob('*.base'):
    try:
        obj = bases_shape(p.read_text())
    except ValueError as exc:
        errors.append(f'{p.name}: {exc}')
        continue
    check(bool(obj.get('filters',{}).get('and')),f'{p.name}: missing folder/type filters')
    names=[]
    for v in obj.get('views',[]):
        names.append(v['name'])
        check(v.get('type')=='table' and v.get('name') and v.get('order'),f'{p.name}: invalid view shape')
    check(bool(names) and len(names)==len(set(names)),f'{p.name}: missing/duplicate view')
check(json.loads((root/'.obsidian/core-plugins.json').read_text()).get('bases') is True, 'Bases disabled')
if args.testbed:
    git=lambda *a: subprocess.run(['git','-C',str(args.testbed/'src/relion'),*a],capture_output=True,text=True)
    shas={m['base_sha'] for m in issues.values() if m.get('base_sha')}|{s for m in exps.values() for s in m.get('source_shas',[])}
    for sha in shas:
        check(re.fullmatch(r'[0-9a-f]{40}',sha) and git('cat-file','-e',sha+'^{commit}').returncode==0,f'invalid commit pointer: {sha}')
    # 06-Releases.md table rows: | vN | `tag` | `sha` | date | headline |
    rows=re.findall(r'^\| (v\d+) \| `([^`]+)` \| `([0-9a-f]{40})` \|',(root/'06-Releases.md').read_text(),re.M)
    check(bool(rows),'06-Releases.md: no release rows')
    for name,tag,sha in rows:
        check(git('rev-parse',tag+'^{}').stdout.strip()==sha,f'{name}: release tag {tag} does not match pinned commit {sha}')
    release={'source_sha': dict((n,s) for n,_,s in rows).get('v1','')}
    check(git('merge-base','--is-ancestor','d85bcfdf',release['source_sha']).returncode==1,'Q5 correctness unexpectedly reported as v1 ancestor')
    for anchor in ('b4e46964','aa1667db','c5ef9043','714672e9','1b74b07d','d21609cc'):
        check(git('merge-base','--is-ancestor',anchor,release['source_sha']).returncode==0, f'accepted v1 anchor not in release: {anchor}')
# JSON-schema conformance of frontmatter (tools/relopt/schemas); same files the Bases read.
import sys as _sys
_sys.path.insert(0, str(Path(__file__).resolve().parent))
from relopt import schema as _schema
for _kind, _name, _notes in (('issue', 'issue-frontmatter', issues), ('experiment', 'experiment-frontmatter', exps)):
    _sch = _schema.load(_name)
    for _id, _m in _notes.items():
        for _e in _schema.validate(_m, _sch):
            errors.append(f'{_id}: frontmatter schema {_e}')
if errors:
    raise SystemExit('\n'.join(errors))
print(f'PASS: {len(issues)} issues, {len(work)} uniquely owned packages, {len(exps)} evidence records, {len(legacy)} legacy IDs, '
      f'{sum(p.suffix==".base" for p in paths)} Bases; link, schema, dependency and crosswalk checks' +
      (' plus artifact paths and Git refs' if args.testbed else '') + '.')