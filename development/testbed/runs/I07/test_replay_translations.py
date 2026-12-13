import math
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

import numpy as np

from replay_translations import from_sampling_star, phase_grid


class PhaseGridTest(unittest.TestCase):
    def test_disk_matches_relion_rounding_guard(self):
        self.assertEqual(phase_grid(1., math.sqrt(.9995), 0., 1., 16, 0).shape, (5, 2))

    def test_parent_disk_and_child_order(self):
        # Parent (-1, 0) precedes (0, -1); oversampled y is the inner index.
        grid = phase_grid(1., 1., 0., 1., 16, 1)
        self.assertEqual(grid.shape, (20, 2))
        np.testing.assert_allclose(grid[:5], -2*math.pi/16 * np.array([
            [-1.25, -.25], [-1.25, .25], [-.75, -.25], [-.75, .25], [-.25, -1.25]]), rtol=1e-7)

    def test_reads_sampling_star_and_applies_perturbation_to_both_axes(self):
        with TemporaryDirectory() as tmp:
            f = Path(tmp)/'sampling.star'
            f.write_text('data_sampling_general\n_rlnIs3DTranslationalSampling 0\n'
                         '_rlnHelicalOffsetStep -1\n_rlnOffsetStep 2\n_rlnOffsetRange 0\n'
                         '_rlnSamplingPerturbInstance -0.125\ndata_sampling_directions\n')
            grid = from_sampling_star(f, pixel_size=2., box=16, oversampling=0)
            np.testing.assert_allclose(grid, [[math.pi/64, math.pi/64]], rtol=1e-7)
            f.write_text(f.read_text().replace('Sampling 0', 'Sampling 1'))
            with self.assertRaisesRegex(ValueError, '2D'):
                from_sampling_star(f, pixel_size=2., box=16, oversampling=0)


if __name__ == '__main__':
    unittest.main()
