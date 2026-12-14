import unittest
from directional_source import classify

class DirectionalNames(unittest.TestCase):
    def test_cardinal(self):
        for name,expected in [("Walk_Bwd_Loop","back"),("Walk_Left_Loop","left"),("Walk_Forwards","forward"),("Walk_Right_Loop","right"),("Walk_Bwd_L_Loop","back_left"),("Walk_Fwd_R_Loop","forward_right")]:
            self.assertEqual(classify(name),expected)
    def test_nonlocomotion(self):
        for name in ("Death_fall_backwards","Attack_Left","Idle","Walk_Left_Right"):
            self.assertIsNone(classify(name))


# Build real binary GLB fixtures with moving, static, and invalid tracks.
import json
import math
import struct
from motion_source import inspect

def fixture(invalid=False):
    timestamps=struct.pack("<2f",0.0,1.0)
    still=struct.pack("<8f",0,0,0,1,0,0,0,1)
    moving=struct.pack("<8f",0,0,0,1,0,0,math.sin(0.4),math.cos(0.4) if not invalid else 2.0)
    blob=timestamps+still+moving
    doc={"asset":{"version":"2.0"},"nodes":[{"name":"hip"}],"skins":[{"joints":[0]}],
         "buffers":[{"byteLength":len(blob)}],
         "bufferViews":[{"buffer":0,"byteOffset":0,"byteLength":8},{"buffer":0,"byteOffset":8,"byteLength":32},{"buffer":0,"byteOffset":40,"byteLength":32}],
         "accessors":[{"bufferView":0,"componentType":5126,"type":"SCALAR","count":2},{"bufferView":1,"componentType":5126,"type":"VEC4","count":2},{"bufferView":2,"componentType":5126,"type":"VEC4","count":2}],
         "animations":[{"name":name,"samplers":[{"input":0,"output":output}],"channels":[{"sampler":0,"target":{"node":0,"path":"rotation"}}]} for name,output in (("Walk_Left_Static",1),("Walk_Right",2))]}
    data=json.dumps(doc).encode()
    data+=b" "*((-len(data))%4)
    body=struct.pack("<I4s",len(data),b"JSON")+data+struct.pack("<I4s",len(blob),b"BIN\x00")+blob
    return struct.pack("<4sII",b"glTF",2,12+len(body))+body

class DirectionalInventory(unittest.TestCase):
    def test_default_remains_strict(self):
        with self.assertRaisesRegex(ValueError,"no changing skeletal rotation"):
            inspect(fixture())
    def test_static_is_rejected_not_promoted(self):
        report=inspect(fixture(),inventory_static=True)
        self.assertEqual([c["name"] for c in report["clips"]],["Walk_Right"])
        self.assertEqual([c["name"] for c in report["rejected_clips"]],["Walk_Left_Static"])
        self.assertEqual(report["rejected_clips"][0]["reason"],"no_changing_skeletal_rotation")
        self.assertEqual(report["clips"][0]["moving_nodes"],1)
    def test_invalid_rotation_still_fails(self):
        with self.assertRaisesRegex(ValueError,"nonunit rotation"):
            inspect(fixture(invalid=True),inventory_static=True)
