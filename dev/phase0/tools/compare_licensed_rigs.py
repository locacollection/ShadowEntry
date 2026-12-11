"""Read-only assessment of licensed glTF skin/animation compatibility.
No automatic semantic mapping, animation transfer or production approval.
"""
import argparse,hashlib,json,math
from pathlib import Path
from rest_pose_math import unit,global_rest_frames,inv,mul
I=(0.,0.,0.,1.)

def inventory(doc):
    ns=doc["nodes"];parents={}
    for i,node in enumerate(ns):
        for c in node.get("children",[]):
            if not isinstance(c,int) or not 0<=c<len(ns) or c in parents:raise ValueError("invalid node graph")
            parents[c]=i
    joints=set()
    for skin in doc.get("skins",[]):
        ids=skin["joints"]
        if len(set(ids))!=len(ids) or any(not isinstance(i,int) or not 0<=i<len(ns) for i in ids):raise ValueError("invalid skin joints")
        joints.update(ids)
    if not joints:raise ValueError("no skin joints")
    by_name={};issues=[]
    for i in sorted(joints):
        name=ns[i].get("name")
        if not name or name in by_name:
            issues.append("missing or duplicate joint name at node "+str(i));continue
        by_name[name]=i
    rotations={};graph={}
    for i,node in enumerate(ns):
        if "matrix" in node or any(abs(float(v)-1)>1e-5 for v in node.get("scale",[1,1,1])):
            issues.append("matrix or nonunit scale at node "+str(i))
        rotations[i]=unit(node.get("rotation",I));graph[i]=parents.get(i)
    global_q=global_rest_frames(rotations,graph)
    def joint_parent(i):
        p=parents.get(i)
        while p is not None and p not in joints:p=parents.get(p)
        return ns[p].get("name") if p is not None else None
    bones={n:{"index":i,"parent":joint_parent(i),"local_rest":rotations[i],"global_rest":global_q[i],"translation":ns[i].get("translation",[0,0,0])} for n,i in by_name.items()}
    clips=[]
    for a in doc.get("animations",[]):
        kinds={};targets=set();nonjoint=set();interpolations=set()
        for c in a["channels"]:
            t=c["target"];idx=t.get("node")
            if not isinstance(idx,int) or not 0<=idx<len(ns):raise ValueError("invalid channel target")
            kind=t["path"];kinds[kind]=kinds.get(kind,0)+1
            interpolations.add(a["samplers"][c["sampler"]].get("interpolation","LINEAR"))
            if idx in joints:targets.add(ns[idx].get("name",""))
            else:nonjoint.add(ns[idx].get("name",""))
        clips.append({"name":a.get("name",""),"channel_counts":kinds,"joint_targets":sorted(targets),"nonjoint_targets":sorted(nonjoint),"interpolations":sorted(interpolations)})
    return {"skin_count":len(doc["skins"]),"joint_count":len(joints),"bones":bones,"clips":clips,"issues":issues}

def angle(a,b):
    return math.degrees(2*math.acos(min(1.,abs(sum(x*y for x,y in zip(unit(a),unit(b)))))))

def compare(source,target):
    s=inventory(source);t=inventory(target)
    sn=s["bones"];tn=t["bones"]
    common=sorted(set(sn)&set(tn));rows=[]
    for n in common:
        a,b=sn[n],tn[n]
        rows.append({"joint":n,"parent_matches":a["parent"]==b["parent"],"local_rest_difference_deg":angle(a["local_rest"],b["local_rest"]),"global_rest_difference_deg":angle(a["global_rest"],b["global_rest"])})
    exact=(bool(common) and s["skin_count"]==t["skin_count"]==1 and len(common)==s["joint_count"]==t["joint_count"] and not s["issues"] and not t["issues"] and all(r["parent_matches"] for r in rows))
    # Report eligibility for further evaluation, never presume alignment or playback validity.
    axes_match=exact and all(r["global_rest_difference_deg"]<0.01 for r in rows)
    return {"status":"assessment_only","approval":False,"source":s,"target":t,"exact_name_candidate_map":{n:n for n in common},"source_only":sorted(set(sn)-set(tn)),"target_only":sorted(set(tn)-set(sn)),"joint_comparisons":rows,"exact_named_topology":exact,"rest_orientation_matches":axes_match,"requires_manual_alignment_review":True,"transfer_performed":False}

def main():
    p=argparse.ArgumentParser();p.add_argument("source",type=Path);p.add_argument("target",type=Path);p.add_argument("report",type=Path);a=p.parse_args()
    sb=a.source.read_bytes();tb=a.target.read_bytes()
    r=compare(json.loads(sb),json.loads(tb))
    if not r["source"]["clips"]:raise ValueError("source contains no clips")
    r.update(source_sha256=hashlib.sha256(sb).hexdigest(),target_sha256=hashlib.sha256(tb).hexdigest())
    a.report.parent.mkdir(parents=True,exist_ok=True);a.report.write_text(json.dumps(r,indent=2))
    print(json.dumps({"source_joints":r["source"]["joint_count"],"target_joints":r["target"]["joint_count"],"exact_name_matches":len(r["exact_name_candidate_map"]),"source_clips":len(r["source"]["clips"]),"exact_named_topology":r["exact_named_topology"],"rest_orientation_matches":r["rest_orientation_matches"],"transfer_performed":False}))
if __name__=="__main__":main()
