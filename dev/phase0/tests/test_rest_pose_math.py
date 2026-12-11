import math,sys,unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"tools"))
from rest_pose_math import unit,mul,inv,conjugate,global_rest_frames,convert_rotation,continuity
I=(0.,0.,0.,1.)
def axis(i,a):
    q=[0.,0.,0.,math.cos(a/2)];q[i]=math.sin(a/2);return tuple(q)
class RestPoseTests(unittest.TestCase):
    def same(self,a,b):self.assertAlmostEqual(abs(sum(x*y for x,y in zip(unit(a),unit(b)))),1,places=9)
    def test_identical_axes(self):
        q=axis(0,.4)
        self.same(convert_rotation(q,I,I,I,I),q)
    def test_rest_preserved(self):
        a=axis(2,.8);b=axis(1,-.7)
        self.same(convert_rotation(a,a,a,b,b),b)
    def test_rotated_target_basis(self):
        # Source rotation around global X; target basis is rotated 90 degrees
        # around Z. Equivalent local delta is around negative Y.
        source=axis(0,.3);target_rest=axis(2,math.pi/2)
        out=convert_rotation(source,I,I,target_rest,target_rest)
        self.same(out,mul(target_rest,axis(1,-.3)))
        self.same(conjugate(target_rest,mul(inv(target_rest),out)),source)
    def test_nested_rest_basis(self):
        s={"parent":axis(1,.6),"child":axis(2,.4)}
        t={"parent":axis(0,-.3),"child":axis(1,.8)}
        parents={"parent":None,"child":"parent"}
        sg=global_rest_frames(s,parents);tg=global_rest_frames(t,parents)
        d=axis(0,.2);out=convert_rotation(mul(s["child"],d),s["child"],sg["child"],t["child"],tg["child"])
        self.same(conjugate(tg["child"],mul(inv(t["child"]),out)),conjugate(sg["child"],d))
    def test_invalid_hierarchy(self):
        for p in ({"a":"b"},{"a":"a"}):
            with self.assertRaises(ValueError):global_rest_frames({"a":I},p)
    def test_invalid_quaternions(self):
        for q in ((0,0,0,0),(1,2,3,float("nan")),(1,2,3)):
            with self.assertRaises(ValueError):unit(q)
    def test_sign_continuity(self):
        a=axis(1,.4);b=tuple(-v for v in a)
        self.assertEqual(continuity([a,b]),[a,a])
if __name__=="__main__":unittest.main()
