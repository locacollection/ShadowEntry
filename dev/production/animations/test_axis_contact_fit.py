import math,unittest
from axis_contact_fit import candidates,evaluate,fit
from contact_correction import FEET,MAX_OFFSET,MAX_STEP,independent_edges

def fixture():
    # Periodic alternating low-contact intervals with controllable lateral drift.
    rows={}
    for side,shift in (("l",0.),("r",.5)):
        points=[]
        for i in range(61):
            phase=(i/60+shift)%1.
            x=.075*math.cos(2*math.pi*phase)
            y=.015+.10*max(0.,math.sin(2*math.pi*phase))
            z=.035*math.sin(4*math.pi*phase)
            points.append([x,y,z])
        rows["ball_"+side]=points
    return rows

class AxisFitTest(unittest.TestCase):
    def test_periodic_constraints(self):
        edges=independent_edges(fixture())
        for robust in (False,True):
            for f in FEET:
                values=fit(edges[f],(.3,0.),robust,.10,.012)
                self.assertEqual(len(values),61)
                self.assertEqual(values[0],values[-1])
                self.assertLessEqual(max(math.hypot(*v) for v in values),MAX_OFFSET+1e-9)
                self.assertLessEqual(max(math.dist(a,b) for a,b in zip(values,values[1:])),MAX_STEP+1e-9)
                self.assertTrue(any(math.hypot(*v)>.001 for v in values))
    def test_rank_and_bounds(self):
        rows=fixture()
        before,trials=candidates(rows,(1.,0.),.3)
        self.assertIsNotNone(before)
        self.assertTrue(trials)
        self.assertEqual([t[0] for t in trials],sorted(t[0] for t in trials))
        for _,offsets,prediction in trials:
            self.assertEqual(prediction,evaluate(independent_edges(rows),offsets,(1.,0.),.3))
            for seq in offsets.values():
                self.assertEqual(seq[0],seq[-1])
                self.assertLessEqual(max(math.hypot(*v) for v in seq),MAX_OFFSET+1e-9)
    def test_stationary_not_approved(self):
        rows={f:[[0.,.01,0.]]*31 for f in FEET}
        zero={f:[(0.,0.)]*31 for f in FEET}
        result=evaluate(independent_edges(rows),zero,(1.,0.),.3)
        self.assertIn("speed",result["reasons"])
        self.assertIn("direction",result["reasons"])

if __name__=="__main__":unittest.main()
