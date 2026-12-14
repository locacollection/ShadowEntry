"""Regression fixture: measured gates and immutable source windows."""
import copy
import unittest
from crouch_selection import select,DIRECTIONS,BASELINE_FRAMES

def fixture():
    source={"approval":False,"selection":"crouched_directional_review","clips":[]}
    baked={"approval":False,"source_family":"100STYLE_crouch_review","target_sha256":"target","clips":[]}
    scores=[]
    for direction,base in DIRECTIONS.items():
        frames=BASELINE_FRAMES[direction]
        for id,window,slip,status in [(base,frames,.14,"calibration_candidate")]+(
            [(base+"_alt_1",[frames[0]+100,frames[1]+100],.09,"blocked"),
             (base+"_alt_2",[frames[0]+200,frames[1]+200],.12,"calibration_candidate")]
            if direction!="forward" else []):
            digest="cycle-"+id
            source["clips"].append({"id":id,"approval":False,"direction":direction,"start_frame":window[0],"end_frame":window[1],"source_recording":"recording-"+direction,"source_sha256":"recording-digest","sha256":digest})
            baked["clips"].append({"id":id,"approval":False,"source_direction":direction,"source_recording":"recording-"+direction,"recording_sha256":"recording-digest","source_window_frames":window,"source_cycle_sha256":digest,"sha256":"bake-"+id})
            scores.append({"id":id,"approval":False,"source_window_frames":window,"status":status,"reasons":["direction_mismatch"] if status=="blocked" else [],"native_pelvis_height":{"median_m":.70},"requested_axis_contact":{"median_slip_mps":slip,"speed_mps":.40},"median_residual_mps":.12})
    return source,baked,scores

class SelectionTest(unittest.TestCase):
    def test_rank_and_reject_blocked(self):
        source,baked,scores=fixture()
        rows=select(source,baked,scores)["directions"]
        self.assertEqual(rows[0]["selected"]["id"],DIRECTIONS["forward"])
        for row in rows[1:]:
            self.assertEqual(row["selected"]["id"],DIRECTIONS[row["direction"]]+"_alt_2")
            self.assertEqual(row["alternatives_reviewed"],2)
    def test_no_qualified_direction(self):
        source,baked,scores=fixture()
        for row in scores:
            if row["id"].startswith(DIRECTIONS["left"]):
                row.update(status="blocked",reasons=["contact"])
        self.assertIsNone(select(source,baked,scores)["directions"][2]["selected"])
    def test_reject_identity_change(self):
        source,baked,scores=fixture()
        broken=copy.deepcopy(source)
        broken["clips"][0]["start_frame"]+=1
        with self.assertRaises(AssertionError):select(broken,baked,scores)
        baked["clips"][0]["source_cycle_sha256"]="wrong"
        with self.assertRaises(AssertionError):select(source,baked,scores)

if __name__=="__main__":unittest.main()
