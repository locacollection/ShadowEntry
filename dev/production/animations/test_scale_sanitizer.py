import json
from pathlib import Path
import struct
import tempfile
import unittest
from motion_source import read_glb, inspect
from scale_sanitizer import strip_redundant_scale

def fixture(scale_end=1.0):
    blob=struct.pack("<16f",0,1,0,0,0,1,0,0,.70710678,.70710678,1,1,1,scale_end,1,1)
    doc={"asset":{"version":"2.0"},"buffers":[{"byteLength":len(blob)}],
         "bufferViews":[{"buffer":0,"byteOffset":offset,"byteLength":length} for offset,length in ((0,8),(8,32),(40,24))],
         "accessors":[{"bufferView":i,"componentType":5126,"count":2,"type":kind} for i,kind in enumerate(("SCALAR","VEC4","VEC3"))],
         "nodes":[{"name":"joint"}],
         "animations":[{"name":"test","samplers":[{"input":0,"output":2},{"input":0,"output":1}],"channels":[{"sampler":0,"target":{"node":0,"path":"scale"}},{"sampler":1,"target":{"node":0,"path":"rotation"}}]}]}
    raw=json.dumps(doc).encode();raw+=b" "*((-len(raw))%4)
    return struct.pack("<4sII",b"glTF",2,28+len(raw)+len(blob))+struct.pack("<I4s",len(raw),b"JSON")+raw+struct.pack("<I4s",len(blob),b"BIN\x00")+blob

class ScaleSanitizerTests(unittest.TestCase):
    def test_constant_scale_removed_rotation_preserved(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/"test.glb";p.write_bytes(fixture())
            self.assertEqual(strip_redundant_scale(p),1)
            doc,_=read_glb(p.read_bytes())
            self.assertEqual(doc["animations"][0]["channels"],[{"sampler":0,"target":{"node":0,"path":"rotation"}}])
            self.assertEqual(inspect(p.read_bytes())["clips"][0]["moving_nodes"],1)
    def test_real_scale_change_rejected_without_rewrite(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/"test.glb";data=fixture(1.1);p.write_bytes(data)
            with self.assertRaisesRegex(ValueError,"Actual animated scale"): strip_redundant_scale(p)
            self.assertEqual(p.read_bytes(),data)
