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
        offsets,report=correct(self.make_trace(.10),(1.,0.),.6)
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
            correct(self.make_trace(.10),(2.,0.),.6)


class IndependentLegTests(unittest.TestCase):
    def test_independent_contact_samples(self):
        from contact_correction import independent_edges,independent_metrics,contact_edges,metrics,independent_candidates
        trace=ContactCorrectionTests().make_trace(.10)
        edges=independent_edges(trace)
        zero={f:[(0.,0.)]*len(trace[f]) for f in edges}
        a=independent_metrics(edges,zero,(1.,0.))
        b=metrics(contact_edges(trace),zero["ball_l"],(1.,0.))
        self.assertEqual(a,b)
        before,trials=independent_candidates(trace,(1.,0.),.6)
        self.assertEqual(before,a)
        self.assertTrue(trials)
        for residual,offsets,after in trials:
            self.assertLess(residual,before["residual_mps"])
            for seq in offsets.values():
                self.assertEqual(seq[0],seq[-1])
                self.assertLessEqual(max(math.hypot(*v) for v in seq),MAX_OFFSET+1e-9)
                self.assertLessEqual(max(math.dist(x,y) for x,y in zip(seq,seq[1:])),MAX_STEP+1e-9)
    def test_clean_trace_unchanged(self):
        from contact_correction import independent_candidates
        before,trials=independent_candidates(ContactCorrectionTests().make_trace(0.),(1.,0.),.6)
        self.assertEqual(trials,[])
