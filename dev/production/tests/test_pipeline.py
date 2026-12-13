import copy
import importlib.util
import json
from pathlib import Path
import struct
import tempfile
import unittest
from types import SimpleNamespace
P=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location("asset_pipeline",P/"asset_pipeline.py")
a=importlib.util.module_from_spec(spec); spec.loader.exec_module(a)
def make_glb(path,doc):
    raw=json.dumps(doc).encode(); raw+=b" "*(-len(raw)%4)
    path.write_bytes(struct.pack("<4sII",b"glTF",2,20+len(raw))+struct.pack("<I4s",len(raw),b"JSON")+raw)
class ContractTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory(); self.root=Path(self.temp.name)
        self.family=a.read(P/"families/interior_v1.json")
        self.spec={"id":"bed_a","kind":"bed","family":"interior_v1","family_version":1,"dimensions_m":[2,1.5,.6],"palette":"original","pivot":"ground_center","material_roles":{"wood":"wood"},"provenance":{"license":"CC0-1.0","author":"Fixture","source_url":"https://example.org/source","license_url":"https://creativecommons.org/publicdomain/zero/1.0/","rights_review":"fixture only","sha256":"a"*64}}
    def tearDown(self): self.temp.cleanup()
    def test_valid(self): a.validate_spec(self.spec,self.family)
    def test_missing_license(self):
        self.spec["provenance"]["license"]="unknown"
        with self.assertRaises(ValueError): a.validate_spec(self.spec,self.family)
    def test_missing_role(self):
        self.spec["material_roles"]={"wood":"unknown"}
        with self.assertRaises(ValueError): a.validate_spec(self.spec,self.family)
    def test_character_incomplete(self):
        self.spec["kind"]="operator"
        with self.assertRaises(ValueError): a.validate_spec(self.spec,self.family)
    def test_invalid_transform(self):
        self.spec["unit_scale"]=float("nan")
        with self.assertRaises(ValueError): a.validate_spec(self.spec,self.family)
    def test_external_glb(self):
        path=self.root/"bad.glb"; make_glb(path,{"asset":{"version":"2.0"},"meshes":[{}],"images":[{"uri":"external.png"}]})
        with self.assertRaises(ValueError): a.glb_document(path)
    def test_glb_header(self):
        path=self.root/"bad.glb"; path.write_bytes(b"x"*32)
        with self.assertRaises(ValueError): a.glb_document(path)
    def test_glb_bin(self):
        path=self.root/"test.glb"; make_glb(path,{"asset":{"version":"2.0"},"meshes":[{}]})
        raw=bytearray(path.read_bytes()); raw.extend(struct.pack("<I4s",4,b"BIN\x00")+b"1234"); struct.pack_into("<I",raw,8,len(raw)); path.write_bytes(raw)
        self.assertTrue(a.glb_document(path)["meshes"])
    def test_dimensions(self):
        report={"source_sha256":"a"*64,"dimensions_m":[2,1.5,.9],"triangles":10,"texture_pixels":0,"max_texture_edge":0,"palette":"original","materials":{"wood":{}},"bounds_min":[-1,-.75,0],"bounds_max":[1,.75,.9]}
        with self.assertRaises(ValueError): a.validate_output({},report,self.spec,self.family)
    def bundle(self):
        b=self.root/"bundle"; b.mkdir()
        a.write(b/"family.json",self.family); a.write(b/"spec.json",self.spec)
        make_glb(b/"model.glb",{"asset":{"version":"2.0"},"meshes":[{}]})
        a.write(b/"inspection.json",{"source_sha256":"a"*64,"dimensions_m":[2,1.5,.6],"triangles":10,"texture_pixels":0,"max_texture_edge":0,"palette":"original","materials":{"wood":{}},"bounds_min":[-1,-.75,0],"bounds_max":[1,.75,.6]})
        a.write(b/"validation.json",{"issues":{"numErrors":0}})
        for name in ("top.png","angled.png"): (b/name).write_bytes(b"fixture")
        a.write(b/"manifest.json",{"schema":1,"status":"candidate","id":"bed_a","kind":"bed","family":"interior_v1","family_version":1,"files":{p:a.sha(b/p) for p in a.BUNDLE_FILES}})
        return b
    def test_tamper(self):
        b=self.bundle(); self.assertEqual(a.verify(b)["id"],"bed_a")
        (b/"model.glb").write_bytes(b"modified")
        with self.assertRaises(ValueError): a.verify(b)
    def test_room_review_requires_set(self):
        b=self.bundle(); evidence=self.root/"evidence"; evidence.write_text("review")
        with self.assertRaises(ValueError): a.review(SimpleNamespace(family=b/"family.json",bundle=[b],evidence=evidence,reviewer="test",decision="approved",out=self.root/"review.json"))
if __name__=="__main__": unittest.main()
