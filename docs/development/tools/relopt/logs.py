"""Parse relion_refine / relion_refine_mpi stdout (as captured by the testbed fixtures).

The format is the plain RELION 5.1 text output plus the testbed wrapper lines
``HOST_LOADAVG ...``, ``WALL_SECONDS x`` and ``EXIT_CODE n``. Progress bars use
carriage returns; they are ignored. With ``-DTIMING`` RELION prints one timer
table per iteration after the M-step (``Timer::printTimes``, counters reset after
printing), so each table belongs to the iteration that precedes it.
"""
import re
from pathlib import Path

_TIMER = re.compile(r'^(?P<label>.+?)\s*: (?P<sec>-?[0-9.]+(?:e[-+]?\d+)?) sec \((?P<us>-?\d+) microsec/operation\)\s*$')
_PATTERNS = {
    'version': re.compile(r'^\s*RELION version:\s+(\S+)'),
    'iteration': re.compile(r'^\s*Expectation iteration (\d+)'),
    'auto_iter': re.compile(r'^\s*Auto-refine: Iteration= (\d+)'),
    'auto_res': re.compile(r'^\s*Auto-refine: Resolution= (\S+) \(no gain for (\d+) iter\)'),
    'changes': re.compile(r'^\s*Auto-refine: Changes in angles= (\S+) degrees; and in offsets= (\S+) Angstroms \(no gain for (\d+) iter\)'),
    'accuracy': re.compile(r'^\s*Auto-refine: Estimated accuracy angles= (\S+) degrees; offsets= (\S+) Angstroms'),
    'angular_step': re.compile(r'^\s*Auto-refine: Angular step= (\S+) degrees; local searches= (\w+)'),
    'offset_range': re.compile(r'^\s*Auto-refine: Offset search range= (\S+) Angstroms; offset step= (\S+) Angstroms'),
    'current_res': re.compile(r'^\s*CurrentResolution= (\S+) Angstroms'),
    'oversampling': re.compile(r'^\s*Oversampling= (\d+) NrHiddenVariableSamplingPoints= (\d+)'),
    'orient': re.compile(r'^\s*OrientationalSampling= (\S+) NrOrientations= (\d+)'),
    'trans': re.compile(r'^\s*TranslationalSampling= (\S+) NrTranslations= (\d+)'),
    'fourier': re.compile(r'^\s*FourierBoxSize: iteration=(\d+) optics_group=(\d+) coarse=(\d+) fine=(\d+|n/a) Fourier_pixels\b'),
    'i82_used': re.compile(r'^\s*I82_FINE_JOBS_USED rank=(\d+) iter=(\d+)\b'),
    'i85_used': re.compile(r'^\s*I85_NOISE_GRID rank=(\d+) iter=(\d+) grids=\d+ bytes=\d+ used=1\b'),
    'mpi': re.compile(r'^\s*\+ Number of MPI processes\s*= (\d+)'),
    'threads': re.compile(r'^\s*\+ Number of threads per MPI process\s*= (\d+)'),
    'mapped': re.compile(r'^\s*Thread (\d+) on follower (\d+) mapped to device (\d+)'),
    'mapped_serial': re.compile(r'^\s*Thread (\d+) mapped to device (\d+)'),
    'final_res': re.compile(r'Final resolution \(without masking\) is: (\S+)'),
    'wall': re.compile(r'^WALL_SECONDS (\S+)'),
    'exit': re.compile(r'^EXIT_CODE (-?\d+)'),
    'loadavg': re.compile(r'^HOST_LOADAVG (\S+) (\S+) (\S+)'),
}


def _f(x):
    try:
        return float(x)
    except ValueError:
        return None


def parse_refine_log(path_or_text):
    """Return a JSON-serialisable summary (schema: run-summary.schema.json, key ``log``)."""
    text = str(path_or_text) if isinstance(path_or_text, str) and '\n' in path_or_text else Path(path_or_text).read_text(errors='replace')
    out = {'wall_seconds': None, 'exit_code': None, 'loadavg_start': None, 'mpi_processes': None,
           'threads_per_process': None, 'cuda_mapping': {}, 'iterations': [], 'converged': False,
           'relion_version': None, 'final_resolution_unmasked': None, 'accuracy': [], 'warnings': [], 'errors': []}
    windows, inconsistent_windows = {}, set()
    used_ranks = {'i82_used': {}, 'i85_used': {}}
    pending = {}          # sampling seen since the last expectation header
    cur = None            # current iteration record (timers attach to it)
    for raw in text.splitlines():
        line = raw.split('\r')[-1]   # last segment of a progress-bar line
        m = _TIMER.match(line.strip())
        if m:
            timers = cur.setdefault('timers', {}) if cur is not None else out.setdefault('timers_before_first_iteration', {})
            label = m['label'].strip()
            timers[label] = float(m['sec'])
            continue
        for key, rx in _PATTERNS.items():
            m = rx.search(line)
            if not m:
                continue
            g = m.groups()
            if key == 'version':
                out['relion_version'] = g[0]
            elif key == 'iteration':
                cur = {'iteration': int(g[0]), **pending}
                pending = {}
                out['iterations'].append(cur)
            elif key == 'auto_iter':
                pending['auto_iteration'] = int(g[0])
            elif key == 'auto_res':
                pending['resolution'] = _f(g[0]); pending['resolution_no_gain'] = int(g[1])
            elif key == 'changes':
                pending['changes_angles'] = _f(g[0]); pending['changes_offsets'] = _f(g[1])
            elif key == 'accuracy':
                rec = {'angles': _f(g[0]), 'offsets': _f(g[1]), 'after_iteration': cur['iteration'] if cur else None}
                out['accuracy'].append(rec)
                pending['accuracy_angles'] = rec['angles']; pending['accuracy_offsets'] = rec['offsets']
            elif key == 'angular_step':
                pending['angular_step'] = _f(g[0]); pending['local_searches'] = g[1] == 'true'
            elif key == 'offset_range':
                pending['offset_range'] = _f(g[0]); pending['offset_step'] = _f(g[1])
            elif key == 'current_res':
                pending['current_resolution'] = _f(g[0])
            elif key == 'oversampling':
                pending.setdefault('_os', []).append({'oversampling': int(g[0]), 'hidden_points': int(g[1])})
            elif key == 'orient':
                if pending.get('_os'): pending['_os'][-1].update(orient_sampling=_f(g[0]), n_orientations=int(g[1]))
            elif key == 'trans':
                if pending.get('_os'): pending['_os'][-1].update(trans_sampling=_f(g[0]), n_translations=int(g[1]))
            elif key == 'fourier':
                iteration = int(g[0])
                box = [int(g[2]), None if g[3] == 'n/a' else int(g[3])]
                by_optics = windows.setdefault(iteration, {})
                if by_optics.setdefault(g[1], box) != box:
                    inconsistent_windows.add(iteration)
            elif key in used_ranks:
                used_ranks[key].setdefault(int(g[1]), set()).add(int(g[0]))
            elif key == 'mpi':
                out['mpi_processes'] = int(g[0])
            elif key == 'threads':
                out['threads_per_process'] = int(g[0])
            elif key == 'mapped':
                out['cuda_mapping'].setdefault(g[1], {})[g[0]] = int(g[2])
            elif key == 'mapped_serial':
                out['cuda_mapping'].setdefault('0', {})[g[0]] = int(g[1])
            elif key == 'final_res':
                out['final_resolution_unmasked'] = _f(g[0])
            elif key == 'wall':
                out['wall_seconds'] = _f(g[0])
            elif key == 'exit':
                out['exit_code'] = int(g[0])
            elif key == 'loadavg' and out['loadavg_start'] is None:
                out['loadavg_start'] = [_f(x) for x in g]
            break
        if 'Refinement has converged' in line:
            out['converged'] = True
        if 'ERROR' in line and 'HANDLE_ERROR' not in line:
            out['errors'].append(line.strip()[:300])
        elif 'WARNING' in line:
            out['warnings'].append(line.strip()[:300])
    for it in out['iterations']:
        iteration = it['iteration']
        if iteration in inconsistent_windows:
            it['fourier_windows_conflict'] = True
        elif iteration in windows:
            it['fourier_windows'] = windows[iteration]
        for label, key in [('i82_fine_jobs_ranks', 'i82_used'), ('i85_noise_grid_ranks', 'i85_used')]:
            if iteration in used_ranks[key]:
                it[label] = sorted(used_ranks[key][iteration])
        os_ = it.pop('_os', [])
        it['sampling'] = os_
        if os_:
            it['coarse_hidden_points'] = os_[0].get('hidden_points')
            it['coarse_translations'] = os_[0].get('n_translations')
            it['coarse_orient_sampling'] = os_[0].get('orient_sampling')
        it['expectation_seconds'] = it.get('timers', {}).get('expectation')
    out['n_expectations'] = len(out['iterations'])
    es = [i['expectation_seconds'] for i in out['iterations'] if i['expectation_seconds'] is not None]
    out['expectation_seconds_total'] = round(sum(es), 3) if es else None
    out['timer_totals'] = timer_totals(out['iterations'])
    out['schedule'] = schedule_signature(out['iterations'])
    return out


def timer_totals(iterations):
    tot = {}
    for it in iterations:
        for k, v in it.get('timers', {}).items():
            tot[k] = round(tot.get(k, 0.0) + v, 3)
    return tot


def schedule_signature(iterations):
    """Per-iteration (coarse orientational sampling, coarse translations, current resolution) tuples.

    Two runs whose signatures differ followed different auto-refine trajectories; their
    wall times are not a like-for-like code comparison (see EXP-I52)."""
    return [[it.get('coarse_orient_sampling'), it.get('coarse_translations'), it.get('current_resolution')] for it in iterations]
