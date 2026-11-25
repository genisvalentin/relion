"""Parsers for testbed artifacts other than the RELION log."""
import json, math, re
from pathlib import Path


# ---------------------------------------------------------------- CTF cache report (acc_ctf_cache_job.h flush)
def parse_cache_report(path):
    """``cache-rank<r>.txt``: one ``key integer`` per line (versions 1 and 2)."""
    kv = {}
    for line in Path(path).read_text().splitlines():
        parts = line.split()
        if len(parts) == 2:
            kv[parts[0]] = int(parts[1])
    if kv.get('eligible'):
        kv['hit_fraction'] = kv.get('hits', 0) / kv['eligible']
        kv['bypass_fraction'] = (kv.get('key_cap', 0) + kv.get('byte_cap', 0) + kv.get('allocation', 0)) / kv['eligible']
    return kv


def cache_reports(run_dir):
    return {p.stem.replace('cache-rank', ''): parse_cache_report(p) for p in sorted(Path(run_dir).glob('cache-rank*.txt'))}


# ---------------------------------------------------------------- fsc_metrics.py output
_FSC_ROW = re.compile(r'^(?P<name>\S+)\s+masked0\.143 (?P<m143>\S+)\s+masked0\.5 (?P<m05>\S+)\s+unmasked0\.143 (?P<u143>\S+)\s+meanFSC\[60:120\] (?P<mean>\S+)')
_FSC_GATE = re.compile(r'grid=(?P<grid>\w+)\s+delta A: 0\.143=(?P<d143>\S+) 0\.5=(?P<d05>\S+); mean FSC delta=(?P<dmean>\S+); 0\.10 A=(?P<relaxed>PASS|FAIL); strict=(?P<strict>PASS|FAIL)')


def parse_fsc_gate(path_or_text):
    """Parse ``tools/fsc_metrics.py --gate`` output: first row is the reference, later rows candidates."""
    text = str(path_or_text) if '\n' in str(path_or_text) else Path(path_or_text).read_text()
    rows, gates = [], []
    for line in text.splitlines():
        m = _FSC_ROW.match(line)
        if m:
            rows.append({'name': m['name'], 'masked_0143': float(m['m143']), 'masked_05': float(m['m05']),
                         'unmasked_0143': float(m['u143']), 'mean_fsc_60_120': float(m['mean'])})
            continue
        m = _FSC_GATE.search(line)
        if m:
            gates.append({'candidate': rows[-1]['name'] if rows else None, 'grid_match': m['grid'] == 'match',
                          'delta_0143': float(m['d143']), 'delta_05': float(m['d05']), 'delta_mean_fsc': float(m['dmean']),
                          'pass_010': m['relaxed'] == 'PASS', 'pass_strict': m['strict'] == 'PASS'})
    return {'reference': rows[0] if rows else None, 'rows': rows, 'gates': gates,
            'all_pass_010': bool(gates) and all(g['pass_010'] for g in gates),
            'all_pass_strict': bool(gates) and all(g['pass_strict'] for g in gates)}


# ---------------------------------------------------------------- compare_runs.py text
def parse_compare_runs(path):
    text = Path(path).read_text()
    out = {}
    m = re.search(r'matched particles = (\d+)', text)
    if m: out['matched_particles'] = int(m[1])
    m = re.search(r'geodesic\s*: median (\S+)\s+mean (\S+)\s+p95 (\S+)\s+max (\S+)', text)
    if m: out['geodesic_deg'] = dict(zip(('median', 'mean', 'p95', 'max'), map(float, m.groups())))
    m = re.search(r'Shift difference \(Angstrom\): median (\S+)\s+mean (\S+)\s+p95 (\S+)\s+max (\S+)', text)
    if m: out['shift_A'] = dict(zip(('median', 'mean', 'p95', 'max'), map(float, m.groups())))
    m = re.search(r'Delta rlnMaxValueProbDistribution: median (\S+)\s+max (\S+)', text)
    if m: out['delta_pmax'] = {'median': float(m[1]), 'max': float(m[2])}
    m = re.search(r'Delta rlnLogLikeliContribution: median (\S+)\s+max (\S+)', text)
    if m: out['delta_loglik'] = {'median': float(m[1]), 'max': float(m[2])}
    return out


# ---------------------------------------------------------------- postprocess.star FSC (pure-Python fsc_metrics)
def read_star_loop(path, block):
    """Minimal STAR reader for one ``data_<block>`` loop -> list of dict rows (string values)."""
    cols, rows, inblock, inloop = [], [], False, False
    for raw in Path(path).read_text().splitlines():
        line = raw.strip()
        if not line or line.startswith('#'):
            continue
        if line.startswith('data_'):
            if inblock and rows: break
            inblock, inloop, cols = line[5:] == block, False, []
            continue
        if not inblock:
            continue
        if line.startswith('loop_'):
            inloop = True; continue
        if inloop and line.startswith('_'):
            cols.append(line.split()[0][1:]); continue
        if inloop and cols:
            vals = line.split()
            if len(vals) == len(cols): rows.append(dict(zip(cols, vals)))
    return rows


def _cross(res_inv, f, thr):
    for i in range(1, len(f)):
        if f[i] < thr <= f[i - 1]:
            x = res_inv[i - 1] + (thr - f[i - 1]) * (res_inv[i] - res_inv[i - 1]) / (f[i] - f[i - 1])
            return 1.0 / x
    return math.nan


def fsc_metrics(run_dir):
    """Same quantities and arithmetic as ``testbed/tools/fsc_metrics.py measure()`` (float64)."""
    rows = read_star_loop(Path(run_dir) / 'pp' / 'postprocess.star', 'fsc')
    r = [float(x['rlnResolution']) for x in rows]
    corr = [float(x['rlnFourierShellCorrelationCorrected']) for x in rows]
    unm = [float(x['rlnFourierShellCorrelationUnmaskedMaps']) for x in rows]
    shells = [int(float(x['rlnSpectralIndex'])) for x in rows]
    band = [c for c, s in zip(corr, shells) if 60 <= s <= 120]
    valid = all(map(math.isfinite, r + corr)) and all(b > a for a, b in zip(r, r[1:]))
    return {'masked_0143': _cross(r, corr, 0.143) if valid else math.nan,
            'masked_05': _cross(r, corr, 0.5) if valid else math.nan,
            'unmasked_0143': _cross(r, unm, 0.143),
            'mean_fsc_60_120': sum(band) / len(band) if len(band) == 61 else math.nan,
            'grid': r}


def fsc_gate(reference_dir, candidate_dir, limit=0.10):
    a, b = fsc_metrics(reference_dir), fsc_metrics(candidate_dir)
    d = {k: b[k] - a[k] for k in ('masked_0143', 'masked_05', 'mean_fsc_60_120')}
    grid = a['grid'] == b['grid']
    fin = math.isfinite(d['masked_0143']) and math.isfinite(d['masked_05'])
    return {'reference': str(reference_dir), 'candidate': str(candidate_dir), 'grid_match': grid,
            'delta_0143': d['masked_0143'], 'delta_05': d['masked_05'], 'delta_mean_fsc': d['mean_fsc_60_120'],
            'pass_010': grid and fin and abs(d['masked_0143']) <= limit and abs(d['masked_05']) <= limit,
            'pass_strict': grid and fin and abs(d['masked_0143']) <= 0.02 and abs(d['masked_05']) <= 0.02 and abs(d['mean_fsc_60_120']) <= 0.005}


def load_json(path):
    return json.loads(Path(path).read_text())
