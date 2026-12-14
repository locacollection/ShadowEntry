import unittest
from locomotion_quality import analyze

def trace(points):
    return {name:list(points) for name in ("ball_l","ball_r","foot_l","foot_r")}

class QualityTests(unittest.TestCase):
    def test_stationary_idle_candidate_not_approved(self):
        t=trace([(0,0,0)]*10)
        r=analyze("idle",t,t,t)
        self.assertEqual(r["status"],"calibration_candidate")
        self.assertEqual(r["estimated_speed_mps"],0)
        self.assertIsNone(r["runtime_speed_mps"])
        self.assertFalse(r["approval"])
    def test_excessive_lift_and_discontinuity_blocked(self):
        t=trace([(0,0,0)]*10)
        n=trace([(0,0,0)]*8+[(0,1.3,0),(0,0,0)])
        r=analyze("run_forward",t,t,n)
        self.assertEqual(r["status"],"blocked")
        self.assertIn("ball_l:excessive_lift",r["reasons"])
        self.assertIn("ball_r:bake_native_lift_divergence",r["reasons"])
    def test_signed_velocity(self):
        t=trace([(0,0,-i/30) for i in range(4)]+[(0,.2,-.1),(0,0,0)])
        r=analyze("walk_forward",t,t,t)
        self.assertAlmostEqual(r["estimated_speed_mps"],1)
        self.assertEqual(r["direction_xz"],[0,1])
    def test_invalid_trace_rejected(self):
        t=trace([(0,0,0)]*10)
        n=trace([(0,float("nan"),0)]*10)
        with self.assertRaises(ValueError): analyze("idle",t,t,n)

    def test_floating_cycle_blocked_despite_normal_relative_lift(self):
        t=trace([(0,0,-i/30) for i in range(4)]+[(0,.2,-.1),(0,0,0)])
        floating={name:[(x,y+.42,z) for x,y,z in pts] for name,pts in t.items()}
        r=analyze("walk_forward",t,floating,floating)
        self.assertEqual(r["status"],"blocked")
        self.assertIn("ball_l:floating_above_ground",r["reasons"])
        self.assertIn("source_native_ground_height_divergence",r["reasons"])
        self.assertAlmostEqual(r["source_native_low_toe_error_m"],.42)
        self.assertFalse(r["approval"])
