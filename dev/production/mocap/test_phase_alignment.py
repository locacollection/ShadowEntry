import math
import unittest
from phase_alignment import align,profile,SAMPLES

def trace(shift=0):
    return {foot:[[0.,.1*(1.+math.sin(2*math.pi*((i+shift)/SAMPLES+phase))),0.] for i in range(SAMPLES+1)] for foot,phase in (("ball_l",0.),("ball_r",.5))}

class PhaseAlignmentTest(unittest.TestCase):
    def test_identity(self):
        result=align(trace(),trace())
        self.assertEqual(result["phase_offset_cycles"],0.)
        self.assertAlmostEqual(result["profile_rmse"],0.)
    def test_same_foot_shift(self):
        result=align(trace(),trace(16))
        self.assertEqual(result["phase_offset_cycles"],.75)
        self.assertAlmostEqual(result["profile_rmse"],0.)
    def test_reject_flat(self):
        flat={"ball_l":[[0.,0.,0.]]*65,"ball_r":[[0.,0.,0.]]*65}
        with self.assertRaises(ValueError):
            profile(flat)
