import unittest
from directional_source import classify

class DirectionalNames(unittest.TestCase):
    def test_cardinal(self):
        for name,expected in [("Walk_Bwd_Loop","back"),("Walk_Left_Loop","left"),("Walk_Forwards","forward"),("Walk_Right_Loop","right"),("Walk_Bwd_L_Loop","back_left"),("Walk_Fwd_R_Loop","forward_right")]:
            self.assertEqual(classify(name),expected)
    def test_nonlocomotion(self):
        for name in ("Death_fall_backwards","Attack_Left","Idle","Walk_Left_Right"):
            self.assertIsNone(classify(name))
