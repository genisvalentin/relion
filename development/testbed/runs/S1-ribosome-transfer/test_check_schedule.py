import unittest
from pathlib import Path
from check_schedule import analyze, parse

ROOT = Path(__file__).resolve().parents[2] / 'runs'

class ScheduleTest(unittest.TestCase):
    def test_same_finest_angle_can_hide_an_earlier_change(self):
        result = analyze(ROOT/'EMPIAR-10028/baseline-30k-r1/refine.log',
                         ROOT/'S2-ribosome-transfer/post-cc-maxsig-r1/refine.log')
        self.assertEqual(result['first_angle_difference'], 12)
        self.assertEqual(result['finest_degrees'], [0.234375, 0.234375])
        self.assertEqual(result['cap_iterations'], [[], [2]])

    def test_combined_historical_screen(self):
        result = analyze(ROOT/'EMPIAR-10028/baseline-30k-r1/refine.log',
                         ROOT/'S1S2-ribosome-transfer/angle-0.5-r1/refine.log')
        self.assertEqual(result['first_angle_difference'], 26)
        self.assertEqual(result['finest_degrees'], [0.234375, 0.46875])
        self.assertEqual(result['iterations'], [29, 27])

    def test_incomplete_input_fails_closed(self):
        with self.assertRaisesRegex(ValueError, 'exit'):
            parse(' Expectation iteration 1\n')
        with self.assertRaisesRegex(ValueError, 'incomplete'):
            parse(' Expectation iteration 1\nEXIT_CODE 0\n')

if __name__ == '__main__': unittest.main()
