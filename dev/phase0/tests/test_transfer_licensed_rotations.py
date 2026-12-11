import sys,unittest,struct
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"tools"))
from transfer_licensed_rotations import validate_mapping,samples,pelvis_translation
def rig(bones):
    return {"skin_count":1,"issues":[],"bones":{n:{"parent":p} for n,p in bones.items()}}
class TransferTests(unittest.TestCase):
    def test_terminal_extra_allowed(self):
        self.assertEqual(validate_mapping(rig({"root":None,"a":"root"}),rig({"root":None,"b":"root","end":"b"}),{"root":"root","a":"b"}),["end"])
    def test_internal_extra_rejected(self):
        with self.assertRaises(ValueError):validate_mapping(rig({"root":None,"a":"root"}),rig({"root":None,"b":"root","end":"b","other":"end"}),{"root":"root","a":"b"})
    def test_wrong_parent_rejected(self):
        with self.assertRaises(ValueError):validate_mapping(rig({"root":None,"a":"root","c":"a"}),rig({"root":None,"b":"root","d":"root"}),{"root":"root","a":"b","c":"d"})
    def test_accessor_bounds(self):
        d={"accessors":[{"bufferView":0,"type":"SCALAR","componentType":5126,"count":2}],"bufferViews":[{"buffer":0,"byteLength":8}]}
        self.assertEqual(samples(d,struct.pack("<2f",0,1),0,"SCALAR"),[(0.,),(1.,)])
        d["bufferViews"][0]["byteLength"]=4
        with self.assertRaises(ValueError):samples(d,struct.pack("<2f",0,1),0,"SCALAR")
    def test_pelvis_preserves_rest_and_scales_authored_motion(self):
        rows=pelvis_translation([(0,0,0.9),(0,0,0.5)],(0,0,0.9),(0,0,1.0),1.1)
        self.assertEqual(rows[0],(0,0,1.0))
        self.assertAlmostEqual(rows[1][2],0.56)
    def test_excessive_pelvis_motion_rejected(self):
        with self.assertRaises(ValueError):pelvis_translation([(0,0,3)],(0,0,0.9),(0,0,1.0),1.1)
if __name__=="__main__":unittest.main()
