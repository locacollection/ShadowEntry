import json, pathlib, unittest
ROOT=pathlib.Path(__file__).resolve().parents[1]
class BedroomSpec(unittest.TestCase):
    def test_room_geometry_and_identity(self):
        s=json.loads((ROOT/"assets/specifications/bedroom-benchmark-v1.json").read_text())
        self.assertFalse(s["approval"])
        self.assertEqual(s["schema"],1)
        u=s["source"]["units_per_meter"]
        self.assertEqual(u,80)
        self.assertAlmostEqual(s["room"]["width"],s["source"]["room_rect"][2]/u)
        self.assertAlmostEqual(s["room"]["depth"],s["source"]["room_rect"][3]/u)
        self.assertEqual([m["id"] for m in s["models"]],["bed","cabinet","nightstand","clock"])
        self.assertEqual(s["models"][-1]["on"],"nightstand")
        self.assertEqual({v["name"] for v in s["views"]},{"top","oblique","detail"})
        self.assertEqual(s["models"][0]["footprint"],[1.6,2.1])
        self.assertEqual(s["models"][1]["footprint"],[1.6,0.6])
if __name__=="__main__":
    unittest.main()
