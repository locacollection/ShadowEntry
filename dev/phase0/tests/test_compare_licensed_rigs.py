import copy,sys,unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"tools"))
from compare_licensed_rigs import compare,inventory
def rig():
    return {"nodes":[{"name":"root","children":[1]},{"name":"child"}],"skins":[{"joints":[0,1]}],"animations":[{"name":"idle","channels":[{"sampler":0,"target":{"node":1,"path":"rotation"}}],"samplers":[{"interpolation":"LINEAR"}]}]}
class RigCompatibilityTests(unittest.TestCase):
    def test_matched(self):
        r=compare(rig(),rig());self.assertTrue(r["exact_named_topology"]);self.assertTrue(r["rest_orientation_matches"]);self.assertFalse(r["approval"]);self.assertFalse(r["transfer_performed"])
    def test_different_orientation(self):
        a=rig();b=rig();b["nodes"][1]["rotation"]=[0,0,0.70710678,0.70710678]
        r=compare(a,b);self.assertTrue(r["exact_named_topology"]);self.assertFalse(r["rest_orientation_matches"]);self.assertAlmostEqual(r["joint_comparisons"][0]["global_rest_difference_deg"],90,places=4)
    def test_missing_name(self):
        b=rig();b["nodes"][1]["name"]="other"
        r=compare(rig(),b);self.assertFalse(r["exact_named_topology"]);self.assertEqual(r["source_only"],["child"])
    def test_scaled_node_flagged(self):
        b=rig();b["nodes"][0]["scale"]=[2,2,2]
        self.assertFalse(compare(rig(),b)["exact_named_topology"])
    def test_cycle_rejected(self):
        b=rig();b["nodes"][1]["children"]=[0]
        with self.assertRaises(ValueError):inventory(b)
    def test_nonjoint_channel_recorded(self):
        b=rig();b["nodes"].append({"name":"scene"});b["animations"][0]["channels"][0]["target"]["node"]=2
        self.assertEqual(inventory(b)["clips"][0]["nonjoint_targets"],["scene"])
if __name__=="__main__":unittest.main()
