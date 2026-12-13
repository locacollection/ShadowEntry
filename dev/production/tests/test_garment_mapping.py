import importlib.util,tempfile,unittest
from pathlib import Path
p=Path(__file__).resolve().parents[1]/"characters/garment_mapping.py"
spec=importlib.util.spec_from_file_location("garment_mapping",p)
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class GarmentMappingTests(unittest.TestCase):
    def test_mapping_and_mask(self):
        with tempfile.TemporaryDirectory() as t:
            p=Path(t)/"suit.mhclo"
            p.write_text("basemesh hm08\nobj_file suit.obj\nverts 0\n0\n1 2 3 0.5 0.3 0.2 0 0 0\n\ndelete_verts\n4 - 7 9\n")
            meta,rows,mask=m.parse_mapping(p)
            self.assertEqual(meta["obj_file"],"suit.obj")
            self.assertEqual(len(rows),2)
            self.assertEqual(mask,{4,5,6,7,9})
    def test_transfer(self):
        out=m.transfer_weights([([0,1],[.4,.6],[0,0,0])],{0:[("a",1)],1:[("b",1)]},2)
        self.assertEqual(out,[[("b",.6),("a",.4)]])
    def test_unweighted_rejected(self):
        with self.assertRaises(ValueError): m.transfer_weights([([0],[1],[0,0,0])],{},1)
    def test_loss_rejected(self):
        with self.assertRaises(ValueError): m.transfer_weights([([0],[1],[0,0,0])],{0:[(str(i),.2) for i in range(5)]},1)

    def test_legacy_footwear_inline_metadata(self):
        with tempfile.TemporaryDirectory() as t:
            p=Path(t)/"shoes.mhclo"
            p.write_text("basemesh hm08\nobj_file shoes.obj\nverts 0\nmaterial shoes.mhmat\nvertexboneweights_file shoes.mhw\n10 11 12 0.5 -0.1 0.6 0 0 0\n13\n\ndelete_verts\n10 - 13\n")
            meta,rows,mask=m.parse_mapping(p)
            self.assertEqual(meta["vertexboneweights_file"],"shoes.mhw")
            self.assertEqual(len(rows),2)
            self.assertEqual(mask,{10,11,12,13})
    def test_missing_coverage_still_rejected(self):
        with tempfile.TemporaryDirectory() as t:
            p=Path(t)/"incomplete.mhclo"
            p.write_text("basemesh hm08\nverts 0\n0\n")
            with self.assertRaisesRegex(ValueError,"mask=0"):
                m.parse_mapping(p)
