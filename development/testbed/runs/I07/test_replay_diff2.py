import unittest
import numpy as np
import replay_diff2 as replay
from replay_diff2 import coords, texture, residual


class FineDiff2Test(unittest.TestCase):
    def test_padded_fourier_coordinates(self):
        x, y = coords(3, 6, 2)
        self.assertEqual(x.reshape(6, 3)[3].tolist(), [2, 2, 2])
        self.assertEqual(y.reshape(6, 3)[:, 0].tolist(), [0, 1, 2, 3, -2, -1])

    def test_texture_clamps_and_quantizes_fractions(self):
        m = np.zeros((2, 2, 2, 2), dtype=np.float32)
        m[..., 0] = np.arange(8).reshape(2, 2, 2)
        p = np.array([[.501, .5, .5], [8., -1., 0.], [.25, .25, .25]], dtype=np.float32)
        np.testing.assert_array_equal(texture(m, p)[:, 0], [3.5, 1., 1.75])

    def test_translation_and_weighted_residual(self):
        x, y = np.array([1, 0]), np.array([0, 1])
        model = np.array([[0, 1], [0, 0]], dtype=np.float64)
        particle = np.array([[1, 0], [0, 2]], dtype=np.float64)
        actual = residual(model, particle, [2, 4], x, y, [np.pi/2, 0], 3)
        self.assertAlmostEqual(actual, 11)

    def test_ada_packed_texture_corner_coefficient(self):
        # Hardware basis probe: p=(15,64,34) quanta gives (157,10,52,3,24,1,8,1).
        m = np.zeros((2, 2, 2, 2), np.float32)
        m[1, 0, 1, 0] = 1
        m[1, 1, 1, 1] = 1
        np.testing.assert_array_equal(replay.ada_texture(m, np.array([[15,64,34]], np.float32)/256),
                                      [[1/256, 1/256]])

    def test_ada_packed_texture_quantization_carries_to_next_texel(self):
        m = np.zeros((2, 2, 2, 2), np.float32)
        m[0, 0, 1, 0] = 1
        m[1, 0, 1, 1] = 1
        p = np.array([[255.75, 74, 64]], np.float32)/256
        np.testing.assert_array_equal(replay.ada_texture(m, p), [[137/256, 46/256]])

    def test_ada_clamps_before_computing_coefficients(self):
        m = np.zeros((2, 2, 2, 2), np.float32)
        m[1, 0, 0, 0] = 1
        m[1, 1, 0, 1] = 1
        p = np.array([[-0.13532242, .9614382, 1.1683775]], np.float32)
        np.testing.assert_array_equal(replay.ada_texture(m, p), [[10/256, 246/256]])


if __name__ == '__main__':
    unittest.main()
