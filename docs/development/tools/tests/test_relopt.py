"""Tests for tools/relopt. Run: cd <vault>/tools && python3 -m unittest discover -s tests -v

Synthetic fixtures cover the parsers' edge cases; tests marked `real` read testbed artifacts and
skip when those are absent (e.g. after a retention cleanup)."""
import json
import math
import os
import shutil
import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from relopt import artifacts, logs, nsys, report, schema, stats, vault  # noqa: E402

TB = Path('/opt/relion-opt-tools/testbed/runs')
BG = TB / 'I52/bg-1'
RIB = TB / 'I52/rib-1'

LOG = """HOST_LOADAVG 1.00 2.00 3.00 1/1 1
 + Number of MPI processes                 = 3
 + Number of threads per MPI process       = 2
 Thread 0 on follower 1 mapped to device 0
 Thread 1 on follower 1 mapped to device 0
 Thread 0 on follower 2 mapped to device 0
 Auto-refine: Iteration= 1
 Auto-refine: Resolution= 53.0773 (no gain for 0 iter) 
 CurrentResolution= 53.0773 Angstroms, which requires orientationSampling of at least 30 degrees
 Oversampling= 0 NrHiddenVariableSamplingPoints= 24192
 OrientationalSampling= 15 NrOrientations= 1152
 TranslationalSampling= 2.488 NrTranslations= 21
 Oversampling= 1 NrHiddenVariableSamplingPoints= 774144
 OrientationalSampling= 7.5 NrOrientations= 9216
 TranslationalSampling= 1.244 NrTranslations= 84
 Expectation iteration 1
000/??? sec ~~(,_,">        [oo]\r   1/   1 sec ......~~(,_,"> yum!
expectation                        : 5.856 sec (5856132 microsec/operation)
 - EOP: getD2: D                   : 0.05 sec (88 microsec/operation)
 Auto-refine: Iteration= 2
 Auto-refine: Estimated accuracy angles= 17.08 degrees; offsets= 5.53194 Angstroms
 Auto-refine: Angular step= 7.5 degrees; local searches= false
 Auto-refine: WARNING: Iter = 2 The angular accuracy is worse than 10 degrees
 CurrentResolution= 40 Angstroms, which requires orientationSampling of at least 20 degrees
 Oversampling= 0 NrHiddenVariableSamplingPoints= 9
 OrientationalSampling= 7.5 NrOrientations= 3
 TranslationalSampling= 1.0 NrTranslations= 3
 Expectation iteration 2
expectation                        : 1e-3 sec (1000 microsec/operation)
 Auto-refine: Refinement has converged, stopping now... 
 Auto-refine: + Final resolution (without masking) is: 3.74664
WALL_SECONDS 227.3
EXIT_CODE 0
"""


def write(d, name, text):
    p = Path(d) / name
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text)
    return p


def postprocess_star(d, shift=0.0):
    """Synthetic pp/postprocess.star: 130 shells, FSC = 1 - shell/130 (+shift)."""
    rows = []
    for s in range(130):
        r = (s + 1) / 300.0
        f = max(0.0, 1.0 - s / 130.0 + shift)
        rows.append(f'{s} {r:.8f} {f:.6f} {f:.6f}')
    write(d, 'pp/postprocess.star', 'data_general\n\n_rlnFinalResolution 3.0\n\ndata_fsc\n\nloop_\n'
          '_rlnSpectralIndex #1\n_rlnResolution #2\n_rlnFourierShellCorrelationCorrected #3\n'
          '_rlnFourierShellCorrelationUnmaskedMaps #4\n' + '\n'.join(rows) + '\n')


class TestLogs(unittest.TestCase):
    def test_version_and_diagnostics_attach_by_explicit_iteration(self):
        source = 'RELION version: 5.1.1-relion-opt-v13 \n' + LOG
        source = source.replace(' Expectation iteration 1\n',
            ' FourierBoxSize: iteration=1 optics_group=2 coarse=20 fine=80 Fourier_pixels\n'
            ' FourierBoxSize: iteration=1 optics_group=1 coarse=16 fine=n/a Fourier_pixels\n'
            ' Expectation iteration 1\n')
        source += ('I82_FINE_JOBS_USED rank=2 iter=1\n'
                   'I82_FINE_JOBS_USED rank=2 iter=1\n'
                   'I85_NOISE_GRID rank=1 iter=2 grids=1 bytes=24 used=1 audited=0\n'
                   'I85_NOISE_GRID rank=2 iter=2 grids=1 bytes=24 used=0 audited=0\n')
        r = logs.parse_refine_log(source)
        self.assertEqual(r['relion_version'], '5.1.1-relion-opt-v13')
        a, b = r['iterations']
        self.assertEqual(a['fourier_windows'], {'1': [16, None], '2': [20, 80]})
        self.assertEqual(a['i82_fine_jobs_ranks'], [2])
        self.assertEqual(b['i85_noise_grid_ranks'], [1])
        self.assertNotIn('fourier_windows', b)

        conflict = logs.parse_refine_log(source +
            ' FourierBoxSize: iteration=1 optics_group=2 coarse=22 fine=80 Fourier_pixels\n')
        self.assertTrue(conflict['iterations'][0]['fourier_windows_conflict'])
        self.assertNotIn('fourier_windows', conflict['iterations'][0])
        self.assertEqual(stats.iteration_matched(r, conflict)['first_fourier_conflict_iteration'], 1)

    def test_synthetic(self):
        r = logs.parse_refine_log(LOG)
        self.assertEqual((r['wall_seconds'], r['exit_code'], r['mpi_processes'], r['threads_per_process']), (227.3, 0, 3, 2))
        self.assertEqual(r['cuda_mapping'], {'1': {'0': 0, '1': 0}, '2': {'0': 0}})
        self.assertEqual(r['n_expectations'], 2)
        it1, it2 = r['iterations']
        self.assertEqual(it1['timers']['expectation'], 5.856)
        self.assertEqual(it1['timers']['- EOP: getD2: D'], 0.05)
        self.assertEqual(it2['timers']['expectation'], 0.001)          # exponent form
        self.assertEqual((it1['coarse_translations'], it1['coarse_orient_sampling']), (21, 15.0))
        self.assertEqual(len(it1['sampling']), 2)
        self.assertEqual(it2['accuracy_angles'], 17.08)
        self.assertFalse(it2['local_searches'])
        self.assertTrue(r['converged'])
        self.assertEqual(r['final_resolution_unmasked'], 3.74664)
        self.assertEqual(r['expectation_seconds_total'], 5.857)
        self.assertEqual(r['schedule'][1], [7.5, 3, 40.0])
        self.assertEqual(len(r['warnings']), 1)

    def test_schema(self):
        self.assertEqual(schema.validate({'run_dir': 'x', 'log': logs.parse_refine_log(LOG)}, schema.load('run-summary')), [])

    @unittest.skipUnless((BG / 'pair1-on/run.log').exists(), 'real')
    def test_real_l3(self):
        r = logs.parse_refine_log(BG / 'pair1-on/run.log')
        self.assertEqual(r['n_expectations'], 21)
        self.assertTrue(r['converged'])
        self.assertEqual(len(r['cuda_mapping']), 2)
        self.assertAlmostEqual(r['expectation_seconds_total'], 182.625, places=3)


class TestStats(unittest.TestCase):
    def test_geometry_mismatch_and_missing_timer_do_not_create_false_match(self):
        a = logs.parse_refine_log(LOG)
        b = logs.parse_refine_log(LOG)
        a['iterations'][0]['fourier_windows'] = {'1': [16, 76]}
        b['iterations'][0]['fourier_windows'] = {'1': [16, 74]}
        self.assertEqual(stats.iteration_matched(a, b)['first_fourier_mismatch_iteration'], 1)
        del b['iterations'][0]['fourier_windows']
        del a['iterations'][0]['timers']['expectation']
        del b['iterations'][1]['timers']['expectation']
        r = stats.iteration_matched(a, b)
        self.assertEqual(r['matched_iterations'], 2)
        self.assertEqual(r['fourier_windows_compared'], 0)
        self.assertEqual(r['matched_timed_iterations'], 0)
        self.assertIsNone(r['matched_delta_pct'])

    def test_restart_reports_iteration_number_at_sampling_split(self):
        text = LOG.replace('Expectation iteration 1', 'Expectation iteration 12').replace(
            'Expectation iteration 2', 'Expectation iteration 13')
        a, b = logs.parse_refine_log(text), logs.parse_refine_log(text.replace('NrTranslations= 3', 'NrTranslations= 5'))
        self.assertEqual(stats.iteration_matched(a, b)['first_divergent_iteration'], 13)

    def test_paired(self):
        p = [{'c': {'wall': 100}, 'x': {'wall': 95}, 'first': 'c'}, {'c': {'wall': 100}, 'x': {'wall': 97}, 'first': 'x'},
             {'c': {'wall': 100}, 'x': {'wall': 96}, 'first': 'c'}]
        w = stats.paired_wall(p, 'c', 'x')
        self.assertAlmostEqual(w['median_pct'], -4.0)
        self.assertTrue(w['all_same_sign'] and w['order_balanced'])
        p.append({'c': {'wall': 100}, 'x': {'wall': 101}, 'first': 'c'})
        self.assertFalse(stats.paired_wall(p, 'c', 'x')['all_same_sign'])

    def test_divergence(self):
        a, b = logs.parse_refine_log(LOG), logs.parse_refine_log(LOG.replace('NrTranslations= 3', 'NrTranslations= 5'))
        m = stats.iteration_matched(a, b)
        self.assertFalse(m['schedules_identical'])
        self.assertEqual((m['first_divergent_iteration'], m['matched_iterations']), (2, 1))
        self.assertTrue(stats.iteration_matched(a, a)['schedules_identical'])

    @unittest.skipUnless((RIB / 'on/refine.log').exists(), 'real')
    def test_real_ribosome_divergence(self):
        m = stats.iteration_matched(logs.parse_refine_log(RIB / 'on/refine.log'), logs.parse_refine_log(RIB / 'off/refine.log'))
        self.assertEqual(m['first_divergent_iteration'], 14)
        self.assertAlmostEqual(m['matched_delta_pct'], -2.185, places=2)


class TestArtifacts(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()

    def tearDown(self):
        shutil.rmtree(self.d)

    def test_cache_report(self):
        p = write(self.d, 'cache-rank1.txt', 'version 2\nrank 1\neligible 100\nhits 90\nkey_cap 2\nbyte_cap 3\nallocation 0\ncomplete 1\n')
        r = artifacts.parse_cache_report(p)
        self.assertAlmostEqual(r['hit_fraction'], 0.9)
        self.assertAlmostEqual(r['bypass_fraction'], 0.05)
        self.assertEqual(list(artifacts.cache_reports(self.d)), ['1'])

    def test_fsc_gate_text(self):
        t = ('a                            masked0.143 3.0100  masked0.5 3.4940  unmasked0.143 3.9431  meanFSC[60:120] 0.49709\n'
             'b                            masked0.143 3.0099  masked0.5 3.4939  unmasked0.143 3.9430  meanFSC[60:120] 0.49709\n'
             '  grid=match  delta A: 0.143=-0.00002 0.5=-0.00004; mean FSC delta=+0.00000; 0.10 A=PASS; strict=FAIL\n')
        g = artifacts.parse_fsc_gate(t)
        self.assertEqual(g['reference']['name'], 'a')
        self.assertTrue(g['all_pass_010'])
        self.assertFalse(g['all_pass_strict'])
        self.assertEqual(g['gates'][0]['candidate'], 'b')

    def test_fsc_metrics_and_gate(self):
        a, b = Path(self.d) / 'a', Path(self.d) / 'b'
        postprocess_star(a)
        postprocess_star(b, shift=0.001)
        m = artifacts.fsc_metrics(a)
        # FSC = 1 - s/130 crosses 0.5 at s = 65 -> res_inv = 66/300
        self.assertAlmostEqual(m['masked_05'], 300 / 66.0, places=6)
        g = artifacts.fsc_gate(a, b)
        self.assertTrue(g['grid_match'] and g['pass_010'])
        self.assertLess(g['delta_05'], 0)            # higher FSC -> finer (smaller) resolution

    @unittest.skipUnless((BG / 'pair1-on/pp/postprocess.star').exists(), 'real')
    def test_matches_fsc_metrics_output(self):
        ref = artifacts.parse_fsc_gate(BG / 'fsc-pair1.txt')
        for row in ref['rows']:
            m = artifacts.fsc_metrics(BG / row['name'])
            self.assertAlmostEqual(m['masked_0143'], row['masked_0143'], places=4)
            self.assertAlmostEqual(m['masked_05'], row['masked_05'], places=4)
            self.assertAlmostEqual(m['mean_fsc_60_120'], row['mean_fsc_60_120'], places=5)


class TestNsys(unittest.TestCase):
    def test_summarize_synthetic(self):
        d = tempfile.mkdtemp()
        try:
            p = Path(d) / 'r.sqlite'
            c = sqlite3.connect(p)
            c.executescript("""
            create table StringIds(id integer, value text);
            create table CUPTI_ACTIVITY_KIND_KERNEL(start int, end int, shortName int);
            create table CUPTI_ACTIVITY_KIND_MEMCPY(start int, end int, bytes int, copyKind int, srcKind int, dstKind int, correlationId int);
            create table CUPTI_ACTIVITY_KIND_RUNTIME(start int, end int, nameId int, correlationId int);
            insert into StringIds values (1,'k1'),(2,'k2'),(3,'cudaMemcpyAsync');
            insert into CUPTI_ACTIVITY_KIND_KERNEL values (0,1000000000,1),(500000000,1500000000,2),(3000000000,4000000000,1);
            insert into CUPTI_ACTIVITY_KIND_MEMCPY values (0,10,100,1,0,2,7),(0,10,50,2,2,0,8);
            insert into CUPTI_ACTIVITY_KIND_RUNTIME values (0,2000,3,7),(0,4000,3,8);
            """)
            c.commit(); c.close()
            s = nsys.summarize(p)
            self.assertAlmostEqual(s['span_s'], 4.0)
            self.assertAlmostEqual(s['gpu_busy_kernels_s'], 2.5)      # union, overlap counted once
            self.assertEqual(s['top_kernels'][0]['name'], 'k1')
            self.assertEqual({(m['copy'], m['src']) for m in s['memcpy']}, {('HtoD', 'pageable'), ('DtoH', 'device')})
            self.assertEqual({m['host_kind'] for m in s['memcpy_api_by_kind']}, {'pageable'})
            self.assertEqual(schema.validate(s, schema.load('nsys-summary')), [])
            self.assertFalse((Path(d) / '.sqltmp').exists())          # temp store cleaned up
        finally:
            shutil.rmtree(d)


class TestSchema(unittest.TestCase):
    def test_validator(self):
        s = {'type': 'object', 'required': ['a'], 'properties': {'a': {'type': 'integer', 'minimum': 1},
             'b': {'enum': ['x']}, 'c': {'type': 'array', 'items': {'type': 'string', 'pattern': '^[0-9a-f]+$'}}},
             'additionalProperties': False}
        self.assertEqual(schema.validate({'a': 1, 'b': 'x', 'c': ['ab']}, s), [])
        e = schema.validate({'a': 0, 'b': 'y', 'c': ['zz'], 'd': 1}, s)
        self.assertEqual(len(e), 4)
        self.assertEqual(schema.validate({'b': 'x'}, s), ["$: missing required 'a'"])
        self.assertTrue(schema.validate(True, {'type': 'integer'}))   # bool is not an integer

    def test_project_schemas_load(self):
        for n in schema.available():
            self.assertIn('type', schema.load(n))

    def test_vault_frontmatter_conforms(self):
        for kind, name in (('issue', 'issue-frontmatter'), ('experiment', 'experiment-frontmatter')):
            sch = schema.load(name)
            for k, n in vault.notes(kind).items():
                self.assertEqual(schema.validate(n.props, sch), [], f'{k}')


class TestVault(unittest.TestCase):
    def setUp(self):
        self.d = Path(tempfile.mkdtemp())
        for sub in ('Issues', 'Experiments'):
            (self.d / sub).mkdir()
        write(self.d, 'Issues/I99.md', '---\ntype: "issue"\nid: "I99"\nblocked_by:\n  - "[[I01]]"\nstate: "active"\n---\n\n# I99\n\n## Evidence and decision\n\nNone yet.\n\n## Other\n\nx\n')

    def tearDown(self):
        shutil.rmtree(self.d)

    def test_note_roundtrip_and_set(self):
        p = self.d / 'Issues/I99.md'
        original = p.read_text()
        n = vault.Note(p)
        self.assertEqual(n.text(), original)
        self.assertEqual(n.props['blocked_by'], ['[[I01]]'])
        n.set(state='closed', blocked_by=[], decision='accept').save()
        t = p.read_text()
        self.assertIn('state: "closed"', t)
        self.assertIn('blocked_by: []', t)
        self.assertNotIn('[[I01]]', t.split('---')[1])
        self.assertLess(t.index('blocked_by'), t.index('state'))     # order preserved, new key appended
        self.assertTrue(t.split('---')[1].rstrip().endswith('decision: "accept"'))

    def test_generated_blocks_idempotent(self):
        p = self.d / 'Issues/I99.md'
        vault.Note(p).put_generated('x', 'one', heading='Evidence and decision').save()
        vault.Note(p).put_generated('x', 'two', heading='Evidence and decision').save()
        t = p.read_text()
        self.assertEqual(t.count('relopt:begin x'), 1)
        self.assertIn('two', t)
        self.assertLess(t.index('relopt:begin x'), t.index('## Other'))

    def test_replace_in_section(self):
        p = self.d / 'Issues/I99.md'
        vault.Note(p).replace_in_section('Evidence and decision', 'None yet.', 'Done.').save()
        t = p.read_text()
        self.assertIn('Done.', t)
        self.assertIn('\nx\n', t)
        with self.assertRaises(KeyError):
            vault.Note(p).replace_in_section('Other', 'None yet.', 'y')

    def test_new_experiment_and_backlink(self):
        n = vault.new_experiment('EXP-T', 'T', ['I99'], fixture_id='FIX-BG-L3', test_layer='L3', vault=self.d)
        self.assertEqual(schema.validate(n.props, schema.load('experiment-frontmatter')), [])
        self.assertTrue(vault.link_experiment_from_issue('I99', 'EXP-T', vault=self.d))
        self.assertFalse(vault.link_experiment_from_issue('I99', 'EXP-T', vault=self.d))
        with self.assertRaises(FileExistsError):
            vault.new_experiment('EXP-T', 'T', ['I99'], vault=self.d)

    def test_bases_roundtrip_and_add_column(self):
        for p in sorted((vault.VAULT / 'Views').glob('*.base')):
            self.assertEqual('\n'.join(vault.dump_base(vault.read_base(p))) + '\n', p.read_text(), p.name)
        b = self.d / 'x.base'
        shutil.copy(vault.VAULT / 'Views/Experiments.base', b)
        self.assertTrue(vault.base_add_column(b, 'zz_test_prop', views=['All evidence'], after='fixture_id'))
        self.assertFalse(vault.base_add_column(b, 'zz_test_prop', views=['All evidence'], after='fixture_id'))
        o = vault.read_base(b)
        order = o['views'][0]['order']
        self.assertEqual(order[order.index('fixture_id') + 1], 'zz_test_prop')
        self.assertNotIn('zz_test_prop', o['views'][1]['order'])


class TestReport(unittest.TestCase):
    @unittest.skipUnless((BG / 'pair3-on/pp/postprocess.star').exists(), 'real')
    def test_real_comparison(self):
        pairs = [(BG / f'pair{i}-off', BG / f'pair{i}-on', 'off' if i % 2 else 'on') for i in (1, 2, 3)]
        c = report.build_comparison(pairs, fixture='FIX-BG-L3', control='off', candidate='on')
        self.assertEqual(schema.validate(c, schema.load('paired-comparison')), [])
        self.assertTrue(c['quality']['all_pass_010'])
        self.assertLess(c['wall']['median_pct'], -3.5)
        md = report.md_comparison(c)
        self.assertIn('| 3 | off |', md)


if __name__ == '__main__':
    unittest.main()
