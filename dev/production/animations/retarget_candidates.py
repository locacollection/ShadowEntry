"""Bake real CC0 source motion onto the verified dressed rig for review only."""
import bpy, hashlib, json, math, re, sys
from pathlib import Path
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
from motion_source import DIGEST

motion,target,out=map(Path,sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=False)
report=json.loads((motion/"motion_source_report.json").read_text())
assert report["archive_sha256"]==DIGEST and report["approval"] is False
target_report=json.loads((target/"clothed_report.json").read_text())
target_file=target/"clothed_candidate.glb"
def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
assert target_report["sha256"]==sha(target_file) and target_report["rig"]=="se_humanoid_v1"
CLIPS={"idle":"Idle_relaxed","walk_forward":"Walk_forwards","run_forward":"Run_jog_forwards","crouch_idle":"Idle_crouching","crouch_walk":"Walk_crouched_forwards"}
ALIASES={
 "pelvis":["pelvis","hips","hip"],"spine_01":["spine_01","spine","spine1"],
 "spine_02":["spine_02","chest","spine2","spine1"],
 "spine_03":["spine_03","upperchest","spine3","spine2"],
 "neck_01":["neck_01","neck","neck1"],"head":["head"]
}
for side,word in (("l","Left"),("r","Right")):
    for stem,names in {
        "clavicle":["Shoulder","Clavicle"],"upperarm":["UpperArm","Arm"],
        "lowerarm":["LowerArm","ForeArm"],"hand":["Hand","Wrist"],
        "thigh":["UpperLeg","UpLeg","Thigh"],"calf":["LowerLeg","Leg","Calf","Shin"],
        "foot":["Foot","Ankle"],"ball":["Toes","ToeBase","Toe","Ball"]
    }.items():
        ALIASES[stem+"_"+side]=[stem+"_"+side]+[word+x for x in names]+[x+"_"+side for x in names]

def canonical(name):
    return re.sub(r"[^a-z0-9]","",name.lower().split(":")[-1]).removeprefix("mixamorig")
def armature(path):
    previous=set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    new=set(bpy.data.objects)-previous
    rigs=[o for o in new if o.type=="ARMATURE"]
    if len(rigs)!=1: raise ValueError("Expected one imported armature: "+str(path))
    return rigs[0],new
def mapping(src,dst):
    lookup={}
    for b in src.data.bones:
        k=canonical(b.name)
        if k in lookup: raise ValueError("Ambiguous source bone: "+k)
        lookup[k]=b.name
    result={};used=set()
    for name,aliases in ALIASES.items():
        if name not in dst.data.bones: raise ValueError("Missing target "+name)
        matches=[lookup[canonical(a)] for a in aliases if canonical(a) in lookup and lookup[canonical(a)] not in used]
        if not matches:
            # Some source rigs have two spine sections and no toe joint.
            if name in ("spine_03","ball_l","ball_r"): continue
            raise ValueError("Missing source semantic bone "+name+" in "+str(sorted(lookup)))
        result[name]=matches[0];used.add(matches[0])
    return result
def rest_world(obj,bone):
    return (obj.matrix_world @ obj.data.bones[bone].matrix_local).to_quaternion().normalized()
def pose_world(obj,bone):
    return (obj.matrix_world @ obj.pose.bones[bone].matrix).to_quaternion().normalized()
def leg_length(obj,names):
    def p(n): return obj.matrix_world @ obj.data.bones[n].head_local
    return (p(names[0])-p(names[1])).length+(p(names[1])-p(names[2])).length
def ordered(b):
    return len(b.parent_recursive)

results=[]
for label,clip in CLIPS.items():
    matches=[(row,c) for row in report["models"] for c in row["clips"] if c["name"]==clip]
    if len(matches)!=1: raise ValueError("Expected unique source clip "+clip)
    row,meta=matches[0];source=motion/"models"/row["file"]
    assert sha(source)==row["sha256"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene;scene.render.fps=30
    src,src_objects=armature(source)
    dst,dst_objects=armature(target_file)
    assert len(dst.data.bones)==53
    links=mapping(src,dst)
    action=src.animation_data.action if src.animation_data else None
    if action is None:
        # glTF importer can leave its only action in a muted NLA track.
        actions={strip.action for track in src.animation_data.nla_tracks for strip in track.strips} if src.animation_data else set()
        if len(actions)!=1: raise ValueError("Missing unique source action "+clip)
        action=actions.pop()
        for track in src.animation_data.nla_tracks: track.mute=True
        src.animation_data.action=action
    lo,hi=map(float,action.frame_range)
    duration=(hi-lo)/30
    if abs(duration-meta["duration_s"])>.10: raise ValueError("Imported duration mismatch "+str((duration,meta["duration_s"])))
    ratio=leg_length(dst,["thigh_l","calf_l","foot_l"])/leg_length(src,[links[n] for n in ("thigh_l","calf_l","foot_l")])
    if not .25<ratio<4: raise ValueError("Leg scale outlier")
    dst.animation_data_clear()
    for p in dst.pose.bones: p.rotation_mode="QUATERNION"
    bones=sorted(dst.pose.bones,key=ordered)
    src_rest={name:rest_world(src,s) for name,s in links.items()}
    dst_rest={p.name:rest_world(dst,p.name) for p in bones}
    root_world=dst.matrix_world.to_quaternion().normalized()
    hip=dst.pose.bones["pelvis"]; source_hip=links["pelvis"]
    source_rest_hip=src.matrix_world @ src.data.bones[source_hip].head_local
    count=round(meta["duration_s"]*30)
    samples=[]; moved=set(); first={}
    for frame in range(count+1):
        t=min(hi,lo+frame); scene.frame_set(math.floor(t),subframe=t-math.floor(t))
        bpy.context.view_layer.update()
        for p in bones:
            p.location=(0,0,0);p.scale=(1,1,1);p.rotation_quaternion=(1,0,0,0)
        # Retarget armature-space rotational deltas through both rest bases.
        # Unmapped fingers retain their rest pose; horizontal travel is excluded.
        solved={}
        for p in bones:
            parent=solved[p.parent.name] if p.parent else root_world
            local_rest=(p.parent.bone.matrix_local.inverted() @ p.bone.matrix_local if p.parent else p.bone.matrix_local).to_quaternion().normalized()
            if p.name in links:
                desired=pose_world(src,links[p.name]) @ src_rest[p.name].inverted() @ dst_rest[p.name]
                q=(local_rest.inverted() @ parent.inverted() @ desired).normalized()
                if p.name in first and q.dot(first[p.name])<0: q.negate()
                if p.name not in first: first[p.name]=q.copy()
                if abs(q.dot(first[p.name]))<.9999: moved.add(p.name)
                p.rotation_quaternion=q
                p.keyframe_insert("rotation_quaternion",frame=frame+1,group=p.name)
            solved[p.name]=(parent @ local_rest @ p.rotation_quaternion).normalized()
        delta=(src.matrix_world @ src.pose.bones[source_hip].head)-source_rest_hip
        # Preserve vertical pelvis displacement in target bone-local coordinates.
        dz=delta.z*ratio
        if abs(dz)>1.0: raise ValueError("Pelvis displacement outlier")
        hip.location=(dst.matrix_world @ hip.bone.matrix_local).to_3x3().inverted() @ Vector((0,0,dz))
        hip.keyframe_insert("location",frame=frame+1,group=hip.name)
        samples.append(dz)
    if len(moved)<5: raise ValueError("Insufficient transferred motion "+clip)
    baked=dst.animation_data.action;baked.name=label
    # Remove imported source objects before exporting so the source mannequin never ships.
    for obj in src_objects: bpy.data.objects.remove(obj,do_unlink=True)
    scene.frame_start=1;scene.frame_end=count+1
    bpy.ops.object.select_all(action="DESELECT")
    for obj in dst_objects: obj.select_set(True)
    bpy.context.view_layer.objects.active=dst
    scene.frame_set(1)
    file=out/(label+".glb")
    bpy.ops.export_scene.gltf(filepath=str(file),export_format="GLB",use_selection=True,export_animations=True,export_animation_mode="ACTIVE_ACTIONS",export_frame_range=True)
    results.append({"id":label,"source_clip":clip,"source_sha256":row["sha256"],"sha256":sha(file),"frames":count+1,"fps":30,"mapping":links,"moving_bones":sorted(moved),"pelvis_vertical_range_m":[min(samples),max(samples)],"leg_ratio":ratio,"approval":False})
    print("V2_RETARGET_CLIP",label,"mapped",len(links),"moving",len(moved),flush=True)
(out/"retarget_report.json").write_text(json.dumps({"schema":1,"status":"candidate","approval":False,"foot_contact_approved":False,"rig":"se_humanoid_v1","target_sha256":target_report["sha256"],"clips":results},indent=2)+"\n")
