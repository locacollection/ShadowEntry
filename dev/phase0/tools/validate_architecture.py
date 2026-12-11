"""Check module provenance, dimensions, openings and separate hinge geometry."""
import json,hashlib,sys
from pathlib import Path
root=Path(sys.argv[1]);r=json.loads((root/"modules.json").read_text());assert not r["approval"]
modules={m["id"]:m for m in r["modules"]}
assert set(modules)=={"wall_1m","wall_2m","floor_2m","door_wall","door_leaf","window_wall"}
for name,m in modules.items():
    assert not m["approval"] and m["status"]=="candidate"
    assert hashlib.sha256((root/m["file"]).read_bytes()).hexdigest()==m["sha256"]
    for b in m["solid_boxes"]:assert all(x>0 for x in b["size_m"])
    if m["opening_m"]:
        lo=m["opening_m"]["clear_min_m"];hi=m["opening_m"]["clear_max_m"]
        assert all(a<b for a,b in zip(lo,hi))
        for b in m["solid_boxes"]:
            bl=[c-s/2 for c,s in zip(b["center_m"],b["size_m"])]
            bh=[c+s/2 for c,s in zip(b["center_m"],b["size_m"])]
            assert not all(min(x,y)-max(z,w)>1e-6 for x,y,z,w in zip(hi,bh,lo,bl)),(name,b["name"],"solid overlaps clear opening")
leaf=modules["door_leaf"];b=leaf["solid_boxes"][0];assert abs(b["center_m"][0]-b["size_m"][0]/2)<1e-6
assert leaf["pivot_m"]==[0,0,0]
assert b["size_m"][0] < modules["door_wall"]["opening_m"]["clear_max_m"][0]-modules["door_wall"]["opening_m"]["clear_min_m"][0]
print("Six modular architecture candidates verified against metadata; visual/runtime approval pending")
