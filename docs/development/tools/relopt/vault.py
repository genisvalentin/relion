"""Obsidian vault access for the RELION-CUDA-Development vault.

Frontmatter grammar (enforced by tools/check_vault.py): flat ``key: value`` lines whose values
are JSON scalars, inline JSON lists, or ``- item`` blocks. Writes keep key order and unrelated
lines intact and serialise values as JSON (the existing vault style).

Generated content lives between ``<!-- relopt:begin NAME -->`` and ``<!-- relopt:end NAME -->``
markers, so regenerating a report replaces only that block, never hand-written analysis.

Obsidian Bases (``*.base``) are block YAML; a small reader/writer for the subset Bases use
(maps, lists, scalars, quoted strings) lets views and columns be edited safely.
Note: Hermes' write_file tool misreports hash mismatches in this vault; this module writes
with plain Python I/O.
"""
import json
import re
from pathlib import Path

VAULT = Path(__file__).resolve().parents[2]


# ------------------------------------------------------------------ frontmatter
def _scalar(v):
    v = v.strip()
    if v == '' or v == '~':
        return None
    try:
        return json.loads(v)
    except ValueError:
        if len(v) >= 2 and v[0] == v[-1] == "'":
            return v[1:-1].replace("''", "'")
        return v


def split(text):
    """Return (frontmatter_block or None, body)."""
    if not text.startswith('---\n'):
        return None, text
    end = text.index('\n---', 4)
    return text[4:end], text[end + 4:].lstrip('\n')


def parse_frontmatter(block):
    out, key = {}, None
    for line in block.splitlines():
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        m = re.fullmatch(r'\s*- (.*)', line)
        if m and key is not None:
            out[key] = (out[key] or []) + [_scalar(m[1])]
            continue
        m = re.fullmatch(r'([A-Za-z][A-Za-z_0-9]*): *(.*)', line)
        if not m:
            raise ValueError(f'unsupported frontmatter line: {line!r}')
        key, out[key] = m[1], _scalar(m[2])
    return out


def _dump(v):
    return json.dumps(v, ensure_ascii=False)


class Note:
    """A Markdown note with flat frontmatter: ``Note(path).set(k=v).save()``."""

    def __init__(self, path):
        self.path = Path(path)
        fm, self.body = split(self.path.read_text())
        self._lines = fm.splitlines() if fm is not None else []
        self.props = parse_frontmatter(fm) if fm is not None else {}

    def set(self, **kv):
        for k, v in kv.items():
            self.props[k] = v
            new = f'{k}: {_dump(v)}'
            for i, line in enumerate(self._lines):
                if re.match(rf'{re.escape(k)}:', line):
                    j = i + 1  # drop "- item" continuation lines of the old value
                    while j < len(self._lines) and re.match(r'\s*- ', self._lines[j]):
                        j += 1
                    self._lines[i:j] = [new]
                    break
            else:
                self._lines.append(new)
        return self

    def unset(self, *keys):
        for k in keys:
            self.props.pop(k, None)
            self._lines = [l for l in self._lines if not re.match(rf'{re.escape(k)}:', l)]
        return self

    def section(self, heading):
        """Text under ``## heading`` up to the next ``## `` heading (None if absent)."""
        m = re.search(rf'^## {re.escape(heading)}[^\n]*\n(.*?)(?=^## |\Z)', self.body, re.M | re.S)
        return m[1] if m else None

    def put_generated(self, name, content, heading=None):
        """Replace generated block NAME, else insert it at the end of section ``heading`` (or of the note)."""
        block = f'<!-- relopt:begin {name} -->\n{content.rstrip()}\n<!-- relopt:end {name} -->'
        rx = re.compile(rf'<!-- relopt:begin {re.escape(name)} -->.*?<!-- relopt:end {re.escape(name)} -->', re.S)
        if rx.search(self.body):
            self.body = rx.sub(lambda _: block, self.body)
            return self
        m = re.search(rf'^## {re.escape(heading)}[^\n]*\n(.*?)(?=^## |\Z)', self.body, re.M | re.S) if heading else None
        if m:
            at = m.end(1)
            self.body = self.body[:at].rstrip('\n') + '\n\n' + block + '\n\n' + self.body[at:].lstrip('\n')
        else:
            self.body = self.body.rstrip('\n') + '\n\n' + block + '\n'
        return self

    def replace_in_section(self, heading, old, new):
        """Replace the first ``old`` inside section ``heading`` (KeyError if absent)."""
        m = re.search(rf'^## {re.escape(heading)}[^\n]*\n(.*?)(?=^## |\Z)', self.body, re.M | re.S)
        if not m or old not in m[1]:
            raise KeyError(f'{old!r} not in section {heading!r}')
        self.body = self.body[:m.start(1)] + m[1].replace(old, new, 1) + self.body[m.end(1):]
        return self

    def generated(self, name):
        m = re.search(rf'<!-- relopt:begin {re.escape(name)} -->\n(.*?)\n<!-- relopt:end {re.escape(name)} -->', self.body, re.S)
        return m[1] if m else None

    def text(self):
        return '---\n' + '\n'.join(self._lines) + '\n---\n\n' + self.body.lstrip('\n')

    def save(self):
        self.path.write_text(self.text())
        return self


def notes(kind, vault=VAULT):
    folder = {'issue': 'Issues', 'experiment': 'Experiments'}[kind]
    return {p.stem: Note(p) for p in sorted((Path(vault) / folder).glob('*.md'))}


def new_experiment(exp_id, title, issues, *, kind='comparison', test_layer=None, fixture_id=None,
                   policy_id='POL-GATES', provenance='measured', plan='', vault=VAULT):
    """Create Experiments/<exp_id>.md in the template shape; refuses to overwrite."""
    p = Path(vault) / 'Experiments' / f'{exp_id}.md'
    if p.exists():
        raise FileExistsError(p)
    props = {'type': 'experiment', 'id': exp_id, 'title': title, 'issues': [f'[[{i}]]' for i in issues],
             'kind': kind, 'test_layer': test_layer, 'fixture_id': fixture_id, 'policy_id': policy_id,
             'execution_state': 'planned', 'quality_verdict': 'not-scored', 'performance_verdict': 'not-scored',
             'provenance': provenance, 'source_shas': [], 'harness_shas': [], 'artifact_paths': []}
    fm = '\n'.join(f'{k}: {_dump(v)}' for k, v in props.items())
    links = ' · '.join(f'[[{i}]]' for i in issues)
    body = (f'# {title}\n\n**Issues:** {links}\n\n## Plan (predeclared before any run)\n\n{plan or "Pending."}\n\n'
            '## Run receipts\n\nPending.\n\n## Comparison and conclusion\n\nPending.\n')
    p.write_text(f'---\n{fm}\n---\n\n{body}')
    return Note(p)


def link_experiment_from_issue(issue_id, exp_id, vault=VAULT):
    """Ensure the issue body links the experiment (check_vault backlink rule). Returns True if changed."""
    n = Note(Path(vault) / 'Issues' / f'{issue_id}.md')
    if f'[[{exp_id}]]' in n.body:
        return False
    old = n.generated('evidence-links') or ''
    links = sorted(set(re.findall(r'\[\[EXP-[^\]|#]+\]\]', old)) | {f'[[{exp_id}]]'})
    n.put_generated('evidence-links', 'Evidence: ' + ' · '.join(links), heading='Evidence and decision').save()
    return True


# ------------------------------------------------------------------ Obsidian Bases (block YAML subset)
def _yscalar(v):
    v = v.strip()
    if len(v) >= 2 and v[0] == v[-1] == '"':
        return json.loads(v)
    if len(v) >= 2 and v[0] == v[-1] == "'":
        return v[1:-1].replace("''", "'")
    if re.fullmatch(r'-?\d+', v):
        return int(v)
    if v in ('true', 'false'):
        return v == 'true'
    return v


def _lines(text):
    return [(len(l) - len(l.lstrip(' ')), l.strip()) for l in text.splitlines()
            if l.strip() and not l.lstrip().startswith('#')]


def _parse(lines, i, indent):
    if lines[i][1].startswith('-'):
        out = []
        while i < len(lines) and lines[i][0] == indent and lines[i][1].startswith('-'):
            item = lines[i][1][1:].strip()
            if re.match(r'^[A-Za-z_][\w.]*:( |$)', item):
                sub, j = [(indent + 2, item)], i + 1   # "- k: v" opens a map at indent+2
                while j < len(lines) and lines[j][0] > indent:
                    sub.append(lines[j])
                    j += 1
                v, _ = _parse(sub, 0, indent + 2)
                out.append(v)
                i = j
            else:
                out.append(_yscalar(item))
                i += 1
        return out, i
    out = {}
    while i < len(lines) and lines[i][0] == indent:
        m = re.match(r'^([^:]+?):(?: (.*))?$', lines[i][1])
        if not m:
            raise ValueError(f'unsupported base line: {lines[i][1]!r}')
        k, v = m[1].strip(), m[2]
        if not v:
            if i + 1 < len(lines) and lines[i + 1][0] > indent:
                out[k], i = _parse(lines, i + 1, lines[i + 1][0])
            else:
                out[k], i = None, i + 1
        else:
            out[k], i = _yscalar(v), i + 1
    return out, i


def read_base(path):
    obj, _ = _parse(_lines(Path(path).read_text()), 0, 0)
    return obj


def _yfmt(v):
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, int):
        return str(v)
    s = str(v)
    if re.fullmatch(r'[A-Za-z_][\w.\-]*', s) and s not in ('true', 'false'):
        return s
    if re.fullmatch(r'[A-Za-z_][\w.\- ()!="\'&|<>]*', s) and not s.endswith(' ') and ': ' not in s and not s.startswith(('"', "'")):
        return s      # Bases filter expressions are written unquoted
    return json.dumps(s, ensure_ascii=False)


def dump_base(v, indent=0):
    pad, out = ' ' * indent, []
    if isinstance(v, dict):
        for k, x in v.items():
            if isinstance(x, (dict, list)) and x:
                out.append(f'{pad}{k}:')
                out += dump_base(x, indent + 2)
            elif isinstance(x, list):
                out.append(f'{pad}{k}: []')
            elif x is None:
                out.append(f'{pad}{k}:')
            else:
                out.append(f'{pad}{k}: {_yfmt(x)}')
    else:
        for x in v:
            if isinstance(x, dict):
                sub = dump_base(x, indent + 2)
                sub[0] = f'{pad}- ' + sub[0].lstrip()
                out += sub
            else:
                out.append(f'{pad}- {_yfmt(x)}')
    return out


def write_base(path, obj):
    Path(path).write_text('\n'.join(dump_base(obj)) + '\n')


def base_add_column(path, prop, views=None, after=None):
    """Add ``prop`` to ``order`` of the named views (all if None). Idempotent; returns True if changed."""
    obj = read_base(path)
    changed = False
    for v in obj.get('views', []):
        if views and v.get('name') not in views:
            continue
        order = v.setdefault('order', [])
        if prop not in order:
            order.insert(order.index(after) + 1 if after in order else len(order), prop)
            changed = True
    if changed:
        write_base(path, obj)
    return changed


def base_put_view(path, view):
    """Add or replace (by name) a view in a .base file."""
    obj = read_base(path)
    views = obj.setdefault('views', [])
    names = [v.get('name') for v in views]
    if view['name'] in names:
        views[names.index(view['name'])] = view
    else:
        views.append(view)
    write_base(path, obj)
