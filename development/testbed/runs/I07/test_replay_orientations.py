import unittest

import numpy as np

from replay_orientations import complete_children, orientation_slots


class OrientationSlotTest(unittest.TestCase):
    def test_slot_order_includes_all_children_of_selected_parent_orientations(self):
        mask = np.array([0, 0, 0, 1, 0, 0, 1, 0], np.uint8)
        # Two shifts per coarse orientation; 2 rot and 2 trans children.
        parents, slots = orientation_slots(mask, 2, 2, 2, np.array([27, 12, 13, 15, 24], np.uint64))
        np.testing.assert_array_equal(parents, [1, 3])
        np.testing.assert_array_equal(slots, [3, 0, 0, 1, 2])

    def test_rejects_candidate_of_unselected_parent_translation(self):
        mask = np.array([0, 1, 1, 0], np.uint8)
        with self.assertRaisesRegex(ValueError, 'unselected'):
            orientation_slots(mask, 2, 2, 2, np.array([0], np.uint64))

    def test_duplicate_cannot_mask_a_missing_child(self):
        mask = np.array([1, 0, 1], np.uint8)
        self.assertTrue(complete_children(mask, 2, 2, np.array([3, 2, 1, 0, 8, 9, 10, 11], np.uint64)))
        self.assertFalse(complete_children(mask, 2, 2, np.array([3, 2, 1, 0, 8, 9, 10, 10], np.uint64)))


if __name__ == '__main__':
    unittest.main()
