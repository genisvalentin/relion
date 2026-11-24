"""Host-only regression for recorder + offline reader (no CUDA build required)."""
import os
from pathlib import Path
import struct
import subprocess
import tempfile
import unittest

from summarize_live_ctf_trace import read_trace, summarize

ROOT = Path(__file__).resolve().parents[1]


class TraceTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(tmp.cleanup)
        cls.tmp = Path(tmp.name)
        cls.exe = cls.tmp / 'probe'
        subprocess.run([os.environ.get('CXX', 'c++'), '-std=c++17', '-pthread',
                        '-Wall', '-Wextra', '-Werror', '-I', ROOT,
                        ROOT / 'tests/acc_live_ctf_trace.cpp', '-o', cls.exe], check=True)

    def run_probe(self, mode, enabled):
        with tempfile.TemporaryDirectory(dir=self.tmp) as d:
            env = dict(os.environ, RELION_CTF_TRACE_MAX_RECORDS='2')
            env.pop('RELION_CTF_TRACE_DIR', None)
            if enabled:
                env['RELION_CTF_TRACE_DIR'] = d
            subprocess.run([self.exe, mode], env=env, check=True)
            files = list(Path(d).glob('*'))
            if mode != 'record':
                self.assertEqual(files, [])
                return
            self.assertEqual([p.name for p in files], ['ctf-rank7.bin'])
            self.assertEqual(files[0].stat().st_size, 64 + 2 * 120)
            trace = read_trace(files[0])
            with files[0].open('ab') as out:
                out.write(b'!')
            with self.assertRaisesRegex(ValueError, 'length'):
                read_trace(files[0])
            return trace

    def test_disabled_and_ineligible_do_not_create_files(self):
        self.run_probe('off', False)
        self.run_probe('no', True)

    def test_bounded_parallel_capture_preserves_exact_bits(self):
        trace = self.run_probe('record', True)
        self.assertEqual((trace.rank, trace.cap, trace.calls, trace.value_bytes), (7, 2, 3, 8))
        self.assertEqual({r[0] for r in trace.records}, {19, 20})
        for row in trace.records:
            self.assertGreater(row[1], 0)
            self.assertGreater(row[2], 0)
            self.assertEqual(row[3:10], struct.unpack('=7Q', struct.pack('=7d', 1.244, -0., 0., 45., 0., 1., 5.)))
            self.assertEqual(row[10:], (2, 256, 256, 33, 64, 1, 1, 0, 0, 8))

    def test_same_particle_changed_grid_is_not_a_key_hit(self):
        trace = self.run_probe('record', True)
        a, b = sorted(trace.records)
        # First iteration shares a key; second iteration reuses one and changes the other grid.
        c = a[:10] + (3,) + a[11:]
        d = b[:10] + (3,) + b[11:13] + (65, 128) + b[15:]
        trace.records = [d, a, c, b]  # arrival order is not analysed as a cache order
        result = summarize(trace)
        self.assertEqual(result['prior_iteration_particle_calls'], 2)
        self.assertEqual(result['prior_iteration_particle_exact_calls'], 1)
        self.assertEqual(result['prior_iteration_exact_key_calls'], 1)
        self.assertEqual(result['within_iteration_duplicate_key_calls'], 1)
        self.assertEqual(result['retain_all_exact_key_payload_bytes'], 8 * (33 * 64 + 65 * 128))
        self.assertEqual(result['one_max_grid_per_particle_payload_bytes'], 8 * (33 * 64 + 65 * 128))


if __name__ == '__main__':
    unittest.main()
