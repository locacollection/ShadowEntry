import math
import unittest
from contact_correction import correct,MAX_OFFSET,MAX_STEP

class ContactCorrectionTests(unittest.TestCase):
    def make_trace(self,noise):
        # Two feet alternate contact over a full cycle. A common horizontal
        # pelvis wobble contaminates the otherwise uniform planted-foot motion.
        rows={"ball_l":[],"ball_r":[]}
        for i in range(41):
            phase=i/40
            wobble=noise*math.sin(phase*2*math.pi)
            for key,shift in (("ball_l",0),("ball_r",.5)):
                p=(phase+shift)%1
                if p<.5:
                    x=-.6*p*40/30
                    y=0.
                else:
                    x=-.4+.4*(p-.5)/.5
                    y=.15*math.sin((p-.5)*2*math.pi)
                rows[key].append([x+wobble,y,0.])
        return rows
    def test_periodic_bounded_correction(self):
        offsets,report=correct(self.make_trace(.06),(1.,0.),.6)
        self.assertTrue(report["applied"])
        self.assertLess(report["after"]["residual_mps"],report["before"]["residual_mps"])
        self.assertEqual(offsets[0],offsets[-1])
        self.assertLessEqual(report["max_offset_m"],MAX_OFFSET+1e-9)
        self.assertLessEqual(report["max_step_m"],MAX_STEP+1e-9)
        self.assertAlmostEqual(sum(x for x,z in offsets[:-1]),0.,places=8)
        self.assertAlmostEqual(sum(z for x,z in offsets[:-1]),0.,places=8)
    def test_clean_trace_is_not_changed(self):
        offsets,report=correct(self.make_trace(0.),(1.,0.),.6)
        self.assertFalse(report["applied"])
        self.assertTrue(all(x==0 and z==0 for x,z in offsets))
    def test_invalid_axis_rejected(self):
        with self.assertRaises(ValueError):
            correct(self.make_trace(.06),(2.,0.),.6)
