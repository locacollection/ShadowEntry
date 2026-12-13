import json
import math
import struct
import unittest
from motion_source import inspect,read_glb

def fixture(times=(0.,1.), rotation=(0.,0.,.70710678,.70710678)):
    blob=struct.pack("<10f",*times,0,0,0,1,*rotation)
    doc={"asset":{"version":"2.0"},"buffers":[{"byteLength":len(blob)}],
         "bufferViews":[{"buffer":0,"byteOffset":0,"byteLength":8},{"buffer":0,"byteOffset":8,"byteLength":32}],
         "accessors":[{"bufferView":0,"componentType":5126,"count":2,"type":"SCALAR"},{"bufferView":1,"componentType":5126,"count":2,"type":"VEC4"}],
         "nodes":[{"name":"test_joint"}],"animations":[{"name":"test","samplers":[{"input":0,"output":1}],"channels":[{"sampler":0,"target":{"node":0,"path":"rotation"}}]}]}
    raw=json.dumps(doc).encode()
    raw+=b" "*((-len(raw))%4)
    return struct.pack("<4sII",b"glTF",2,28+len(raw)+len(blob))+struct.pack("<I4s",len(raw),b"JSON")+raw+struct.pack("<I4s",len(blob),b"BIN\x00")+blob

class MotionAudit(unittest.TestCase):
    def test_dynamic_rotation(self):
        self.assertEqual(inspect(fixture())["clips"][0]["moving_nodes"],1)
    def test_duplicate_times(self):
        with self.assertRaises(ValueError): inspect(fixture((0.,0.)))
    def test_static_rotation(self):
        with self.assertRaises(ValueError): inspect(fixture(rotation=(0.,0.,0.,1.)))
    def test_nan(self):
        with self.assertRaises(ValueError): inspect(fixture(rotation=(math.nan,0.,0.,1.)))
    def test_bad_length(self):
        with self.assertRaises(ValueError): read_glb(fixture()[:-1])
