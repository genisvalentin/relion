#!/usr/bin/env python3
"""Source-level default-safety gate; runtime parity is checked separately."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]


class NeonCpuPolicy(unittest.TestCase):
    def test_workers_default_off_and_crop_auto(self):
        # v20 (POL-M11): concurrent workers stay opt-in; the correlation crop is
        # automatic (64 px on the qualified fast path, full maps otherwise).
        source = (ROOT / 'src/jaz/single_particle/motion/motion_estimator.cpp').read_text()
        self.assertIn('"--mg_workers", "Concurrent micrograph worker pools per rank (0 = auto, 1 = off)", "1"', source)
        self.assertIn('"--cc_crop_radius", "Half-width [px] of cropped correlation maps around initial tracks (0 = full, -1 = auto: 64 on the fast path, full otherwise)", "-1"', source)
        self.assertIn('const int fastCropRadius = reqCropRadius < 0 ? 64 : reqCropRadius;', source)
        self.assertIn('if (reqCropRadius < 0) reqCropRadius = 0;', source)

    def test_tiff_session_uses_caller_session_in_parallel_region(self):
        # thread_local resolves per OpenMP thread; workers must use the caller's
        # session pointer, or non-master strips are silently left undecoded.
        source = (ROOT / 'src/jaz/single_particle/movie_loader.cpp').read_text()
        body = source.split('MovieLoader::readStreamingTiffFrame', 1)[1]
        region = body.split('#pragma omp parallel for', 1)[1]
        self.assertIn('TiffSession* const s = &owned;', body)
        self.assertNotIn('owned', region)

    def test_makedir_does_not_fork_and_workers_do_not_terminate(self):
        # system("mkdir -p") forks the whole rank; under memory pressure fork fails
        # and an exception escaping a std::thread aborts via std::terminate.
        zio = (ROOT / 'src/jaz/util/zio.cpp').read_text()
        body = zio.split('void ZIO::makeDir', 1)[1].split('\n}\n', 1)[0]
        code = '\n'.join(l.split('//', 1)[0] for l in body.splitlines())
        self.assertNotIn('system(', code)
        est = (ROOT / 'src/jaz/single_particle/motion/motion_estimator.cpp').read_text()
        self.assertIn('std::rethrow_exception(workerError)', est)


if __name__ == '__main__':
    unittest.main()
