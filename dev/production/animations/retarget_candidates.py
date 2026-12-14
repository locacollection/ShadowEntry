"""Bake verified licensed source motion onto the dressed rig for review only."""
import bpy, hashlib, json, math, re, sys
from pathlib import Path
from mathutils import Vector, Quaternion
sys.path.insert(0,str(Path(__file__).resolve().parent))
from motion_source import DIGEST
from source_hierarchy import SourceHierarchy
from scale_sanitizer import strip_redundant_scale
from contact_correction import correct as correct_contact
from contact_correction import independent_candidates
from leg_contact_ik import try_bake as bake_independent_legs
from crouch_posture import adapt as adapt_crouch, height_summary

args=sys.argv[sys.argv.index("--")+1:]
alternative=len(args)==4 and args[3]=="--mocap-backward-review"
crouch_review=len(args)==4 and args[3]=="--mocap-crouch-review"
moderate_idle=len(args)==4 and args[3]=="--moderate-idle-review"
mocap=len(args)==4 and args[3] in ("--mocap","--mocap-backward-review","--mocap-crouch-review")
if len(args)!=3 and not mocap and not moderate_idle: raise ValueError("Expected motion, target, output and optional review mode")
motion,target,out=map(Path,args[:3])
out.mkdir(parents=True,exist_ok=False)
report=json.loads((motion/("cycle_report.json" if mocap else "motion_source_report.json")).read_text())
assert report["approval"] is False
if mocap:
    assert report["license"]=="CC-BY-4.0" and report["source_revision"]=="2afae61ddd67cdf2d6476beb49128b2044752801"
    if crouch_review:
        allowed={"forward":("crouch_forward_mocap","Crouched_FW"),"backward":("crouch_back_mocap","Crouched_BW"),"left":("crouch_left_mocap","Crouched_SW"),"right":("crouch_right_mocap","Crouched_SW")}
        assert report["selection"]=="crouched_directional_review" and 1<=len(report["clips"])<=13
        assert len({row["id"] for row in report["clips"]})==len(report["clips"])
        for row in report["clips"]:
            base,recording=allowed[row["direction"]]
            ids={base} if row["direction"]=="forward" else {base}|{f"{base}_alt_{i}" for i in range(1,4)}
            assert row["id"] in ids and row["source_recording"]==recording and row["posture_candidate"] is True
            assert row["variant"]==("baseline" if row["id"]==base else "alternative")
    elif alternative:
        assert report["selection"]=="source_world_contact_alternatives" and 1<=len(report["clips"])<=4
        assert [row["id"] for row in report["clips"]]==[f"walk_back_alt_{i}" for i in range(1,len(report["clips"])+1)]
        assert all(row["direction"]=="backward" and row["source_recording"]=="Neutral_BW" for row in report["clips"])
    else:
        assert {row["id"] for row in report["clips"]}=={"walk_forward_mocap","walk_back","walk_left","walk_right"} and len(report["clips"])==4
    assert all(row["status"]=="cycle_candidate" and row["approval"] is False for row in report["clips"])
else:
    assert report["archive_sha256"]==DIGEST
target_report=json.loads((target/"clothed_report.json").read_text())
target_file=target/"clothed_candidate.glb"
def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
assert target_report["sha256"]==sha(target_file) and target_report["rig"]=="se_humanoid_v1"
CLIPS={row["id"]:row["id"] for row in report["clips"]} if mocap else {"idle":"Idle_relaxed","walk_forward":"Walk_forwards","run_forward":"Run_jog_forwards","crouch_idle":"Idle_crouching","crouch_walk":"Walk_crouched_forwards"}
if moderate_idle:
    CLIPS={"crouch_idle_moderate":"Idle_crouching"}
ALIASES={
 "pelvis":["pelvis","hips","hip"],"spine_01":["spine_01","spine","spine1","spine.001"],
 "spine_02":["spine_02","chest","spine2","spine.001","spine.002","spine1"],
 "spine_03":["spine_03","upperchest","spine3","spine.002","spine.003","spine2"],
 "neck_01":["neck_01","neck","neck1"],"head":["head"]
}
for side,word in (("l","Left"),("r","Right")):
    for stem,names in {
        "clavicle":["Shoulder","Clavicle"],"upperarm":["UpperArm","Arm"],
        "lowerarm":["LowerArm","ForeArm"],"hand":["Hand","Wrist"],
        "thigh":["UpperLeg","UpLeg","Thigh"],"calf":["LowerLeg","Leg","Calf","Shin"],
        "foot":["Foot","Ankle"],"ball":["Toes","ToeBase","Toe","Ball"]
    }.items():
        ALIASES[stem+"_"+side]=[stem+"_"+side]+[word+x for x in names]+[x+"_"+side for x in names]+[side+"_"+x for x in names]+[x+word for x in names]

def canonical(name):
    return re.sub(r"[^a-z0-9]","",name.lower().split(":")[-1]).removeprefix("mixamorig").removeprefix("def")
def armature(path):
    previous=set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    new=set(bpy.data.objects)-previous
    rigs=[o for o in new if o.type=="ARMATURE"]
    if len(rigs)!=1: raise ValueError("Expected one imported armature: "+str(path))
    return rigs[0],new
def mapping(src,dst):
    lookup={}
    for index,source_name in enumerate(src.names):
        k=canonical(source_name)
        if k in lookup: raise ValueError("Ambiguous source node: "+k)
        lookup[k]=index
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

# Align facing using the named left/right hip axis in Blender Z-up space.
def facing_alignment(src, dst, links):
    def horizontal(v):
        v=Vector((v.x,v.y,0))
        if v.length<1e-5: raise ValueError("Degenerate hip axis")
        return v.normalized()
    source=horizontal(src.rest_world[links["thigh_l"]].translation-src.rest_world[links["thigh_r"]].translation)
    target=horizontal((dst.matrix_world @ dst.data.bones["thigh_l"].head_local)-(dst.matrix_world @ dst.data.bones["thigh_r"].head_local))
    angle=math.atan2(source.cross(target).z,source.dot(target))
    return Quaternion((0,0,1),angle)

def align_segment(desired,local_segment,source_segment):
    # Correct swing to preserve the authored child-joint direction and target length.
    if min(local_segment.length,source_segment.length)<1e-6:
        raise ValueError("Degenerate retarget segment")
    current=(desired @ local_segment).normalized()
    goal=source_segment.normalized()
    corrected=(current.rotation_difference(goal) @ desired).normalized()
    if (corrected @ local_segment.normalized()).dot(goal)<0.999:
        raise ValueError("Segment alignment failed")
    return corrected

results=[]
for label,clip in CLIPS.items():
    if mocap:
        row=next(row for row in report["clips"] if row["id"]==clip)
        meta=row
        source=motion/(clip+".glb")
    else:
        matches=[(row,c) for row in report["models"] for c in row["clips"] if c["name"]==clip]
        if len(matches)!=1: raise ValueError("Expected unique source clip "+clip)
        row,meta=matches[0];source=motion/"models"/row["file"]
    assert sha(source)==row["sha256"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene;scene.render.fps=30
    src=SourceHierarchy(source,clip)
    print("V2_SOURCE_HIERARCHY",clip,src.names,flush=True)
    dst,dst_objects=armature(target_file)
    assert len(dst.data.bones)==53
    links=mapping(src,dst)
    lo,hi=src.start,src.end
    duration=hi-lo
    if abs(duration-meta["duration_s"])>.001: raise ValueError("Source duration mismatch "+str((duration,meta["duration_s"])))
    ratio=leg_length(dst,["thigh_l","calf_l","foot_l"])/src.leg_length([links[n] for n in ("thigh_l","calf_l","foot_l")])
    if not .25<ratio<4: raise ValueError("Leg scale outlier")
    dst.animation_data_clear()
    for p in dst.pose.bones: p.rotation_mode="QUATERNION"
    bones=sorted(dst.pose.bones,key=ordered)
    src_rest={name:src.rest_world[s].to_quaternion().normalized() for name,s in links.items()}
    dst_rest={p.name:rest_world(dst,p.name) for p in bones}
    root_world=dst.matrix_world.to_quaternion().normalized()
    moving=mocap or label in ("walk_forward","run_forward","crouch_walk")
    alignment=facing_alignment(src,dst,links)
    expected_direction=None
    if mocap:
        right=(dst.matrix_world @ dst.data.bones["thigh_r"].head_local)-(dst.matrix_world @ dst.data.bones["thigh_l"].head_local)
        right.z=0
        right.normalize()
        forward=Vector((0,0,1)).cross(right)
        expected={"forward":forward,"backward":-forward,"left":-right,"right":right}[row["direction"]]
        expected_direction=[float(expected.x),float(-expected.y)]
    segment_children={stem+"_"+side:child+"_"+side for side in ("l","r") for stem,child in (("thigh","calf"),("calf","foot"),("foot","ball"))}
    segment_children={name:child for name,child in segment_children.items() if name in links and child in links}
    arm_segments={stem+"_"+side:child+"_"+side for side in ("l","r") for stem,child in (("upperarm","lowerarm"),("lowerarm","hand"))}
    if not all(name in links and child in links for name,child in arm_segments.items()):
        raise ValueError("Incomplete arm segment mapping")
    all_segments={**segment_children,**arm_segments}
    local_segments={name:dst.data.bones[name].matrix_local.inverted().to_3x3() @ (dst.data.bones[child].head_local-dst.data.bones[name].head_local) for name,child in all_segments.items()}
    arm_alignment_min_dot=1.0
    arm_samples=0
    hip=dst.pose.bones["pelvis"]; source_hip=links["pelvis"]
    source_rest_hip=src.rest_world[source_hip].translation
    # Review jog at a slower cadence without changing its authored key poses.
    # PR #213 measured 5.10 m/s and 0.309 m/frame at original cadence.
    time_stretch=1.8 if label=="run_forward" else 1.0
    count=round(duration*30*time_stretch)
    samples=[]; ground_offsets=[]; moved=set(); first={}; previous={}
    hip_keys=[]
    source_pelvis_heights=[]
    source_feet={name:[] for name in ('foot_l','foot_r','ball_l','ball_r')}
    target_feet={name:[] for name in source_feet}
    for frame in range(count+1):
        t=min(hi,lo+frame/30.0) if time_stretch==1.0 else lo+duration*frame/count
        source_pose=src.world(t)
        if crouch_review or moderate_idle: source_pelvis_heights.append(float(source_pose[source_hip].translation.z*ratio))
        for p in bones:
            p.location=(0,0,0);p.scale=(1,1,1);p.rotation_quaternion=(1,0,0,0)
        # Retarget armature-space rotational deltas through both rest bases.
        # Unmapped fingers retain their rest pose; horizontal travel is excluded.
        solved={}
        for p in bones:
            parent=solved[p.parent.name] if p.parent else root_world
            local_rest=(p.parent.bone.matrix_local.inverted() @ p.bone.matrix_local if p.parent else p.bone.matrix_local).to_quaternion().normalized()
            if p.name in links:
                delta_rotation=source_pose[links[p.name]].to_quaternion().normalized() @ src_rest[p.name].inverted()
                desired=(alignment @ delta_rotation @ alignment.inverted() if moving else delta_rotation) @ dst_rest[p.name]
                # Preserve the existing leg retargeting. Independently align the
                # upper/forearm segments to the real sampled source joint directions,
                # including idle: copied rest rotations alone can splay the arms.
                if p.name in arm_segments:
                    child=arm_segments[p.name]
                    direction=alignment @ (source_pose[links[child]].translation-source_pose[links[p.name]].translation)
                    desired=align_segment(desired,local_segments[p.name],direction)
                elif moving and p.name in segment_children:
                    child=segment_children[p.name]
                    direction=alignment @ (source_pose[links[child]].translation-source_pose[links[p.name]].translation)
                    desired=align_segment(desired,local_segments[p.name],direction)
                q=(local_rest.inverted() @ parent.inverted() @ desired).normalized()
                if p.name in previous and q.dot(previous[p.name])<0: q.negate()
                previous[p.name]=q.copy()
                if p.name not in first: first[p.name]=q.copy()
                if abs(q.dot(first[p.name]))<.9999: moved.add(p.name)
                p.rotation_quaternion=q
                p.keyframe_insert("rotation_quaternion",frame=frame+1,group=p.name)
            solved[p.name]=(parent @ local_rest @ p.rotation_quaternion).normalized()
        delta=source_pose[source_hip].translation-source_rest_hip
        # Preserve vertical pelvis displacement in target bone-local coordinates.
        dz=delta.z*ratio
        if abs(dz)>1.0: raise ValueError("Pelvis displacement outlier")
        world_to_hip=(dst.matrix_world @ hip.bone.matrix_local).to_3x3().inverted()
        horizontal=Vector((0,0,0))
        if mocap:
            horizontal=alignment @ Vector((delta.x*ratio,delta.y*ratio,0))
            if horizontal.length>.35: raise ValueError("In-place pelvis displacement outlier")
        hip.location=world_to_hip @ (horizontal+Vector((0,0,dz)))
        bpy.context.view_layer.update()
        # Check the resulting native pose geometry, not the desired quaternion.
        for name,child in arm_segments.items():
            source_direction=alignment @ (source_pose[links[child]].translation-source_pose[links[name]].translation)
            target_direction=(dst.matrix_world @ dst.pose.bones[child].head)-(dst.matrix_world @ dst.pose.bones[name].head)
            if min(source_direction.length,target_direction.length)<1e-6:
                raise ValueError("Degenerate baked arm segment")
            dot=source_direction.normalized().dot(target_direction.normalized())
            if not math.isfinite(dot) or dot<.995:
                raise ValueError("Baked arm direction differs from source: "+name+" "+str(dot))
            arm_alignment_min_dot=min(arm_alignment_min_dot,dot)
            arm_samples+=1
        correction=0.0
        if moving:
            # Match the source's absolute lowest toe height, including its flight
            # phase, rather than locking the foot to ground every frame.
            toes=("ball_l","ball_r")
            source_low=min(source_pose[links[name]].translation.z*ratio for name in toes)
            target_low=min((dst.matrix_world @ dst.pose.bones[name].head).z for name in toes)
            correction=source_low-target_low
            if not math.isfinite(correction) or abs(correction)>0.65:
                raise ValueError("Ground correction outside bounded review range")
            dz+=correction
            hip.location=world_to_hip @ (horizontal+Vector((0,0,dz)))
            bpy.context.view_layer.update()
            actual_low=min((dst.matrix_world @ dst.pose.bones[name].head).z for name in toes)
            if abs(actual_low-source_low)>0.005:
                raise ValueError("Ground correction did not converge")
        ground_offsets.append(correction)
        hip.keyframe_insert("location",frame=frame+1,group=hip.name)
        hip_keys.append(hip.location.copy())
        samples.append(dz)
        for name in source_feet:
            sp=source_pose[links[name]].translation
            if mocap: sp=alignment @ sp
            tp=dst.matrix_world @ dst.pose.bones[name].head
            source_feet[name].append([float(sp.x*ratio),float(sp.z*ratio),float(-sp.y*ratio)])
            target_feet[name].append([float(tp.x),float(tp.z),float(-tp.y)])
    posture_report=None
    if crouch_review:
        target_feet,hip_keys,posture_report=adapt_crouch(dst,scene,target_feet,hip_keys,world_to_hip)
        posture_report["scaled_source_pelvis"]=height_summary(source_pelvis_heights)
        posture_report["source_knee_flexion_deg"]=row["median_knee_flexion_deg"]
        posture_report["source_pelvis_to_ankle_leg_ratio"]=row["median_pelvis_to_ankle_leg_ratio"]
        print("V2_CROUCH_POSTURE_ADAPTATION",label,json.dumps(posture_report,allow_nan=False),flush=True)
    if moderate_idle:
        target_feet,hip_keys,posture_report=adapt_crouch(dst,scene,target_feet,hip_keys,world_to_hip,idle=True)
        posture_report["scaled_source_pelvis"]=height_summary(source_pelvis_heights)
        print("V2_MODERATE_IDLE_ADAPTATION",json.dumps(posture_report,allow_nan=False),flush=True)
    contact_report=None
    if mocap:
        offsets,contact_report=correct_contact(target_feet,expected_direction,row["major_speed_mps"]*ratio)
        if contact_report["applied"]:
            # Modify only horizontal pelvis translation, re-evaluate actual
            # skeleton poses; never report predicted traces as measured ones.
            for frame,(x,z) in enumerate(offsets):
                scene.frame_set(frame+1)
                hip.location=hip_keys[frame]+world_to_hip@Vector((x,-z,0))
                hip.keyframe_insert("location",frame=frame+1,group=hip.name)
            for frame,(x,z) in enumerate(offsets):
                scene.frame_set(frame+1)
                bpy.context.view_layer.update()
                for name in target_feet:
                    tp=dst.matrix_world @ dst.pose.bones[name].head
                    prior=target_feet[name][frame]
                    actual=[float(tp.x),float(tp.z),float(-tp.y)]
                    expected=[prior[0]+x,prior[1],prior[2]+z]
                    if math.dist(actual,expected)>.002: raise ValueError("Contact translation verification failed")
                    target_feet[name][frame]=actual
        print("V2_CONTACT_CORRECTION",label,json.dumps(contact_report,allow_nan=False),flush=True)
        _,trials=independent_candidates(target_feet,expected_direction,row["major_speed_mps"]*ratio)
        target_feet,leg_report=bake_independent_legs(dst,scene,target_feet,trials,expected_direction,row["major_speed_mps"]*ratio)
        print("V2_LEG_CONTACT_IK",label,json.dumps(leg_report,allow_nan=False),flush=True)
        axis_report=None
        if crouch_review and row["direction"] in ("left","right"):
            from axis_contact_fit import candidates as axis_candidates
            _,axis_trials=axis_candidates(target_feet,expected_direction,row["major_speed_mps"]*ratio)
            target_feet,axis_report=bake_independent_legs(dst,scene,target_feet,axis_trials,expected_direction,row["major_speed_mps"]*ratio,axis_fit=True)
            axis_report["candidate_count"]=len(axis_trials)
            print("V2_CROUCH_AXIS_CONTACT",label,json.dumps(axis_report,allow_nan=False),flush=True)

    if arm_samples!=(count+1)*4:
        raise ValueError("Incomplete arm alignment evidence")
    print("V2_ARM_SEGMENT_ALIGNMENT",label,arm_samples,arm_alignment_min_dot,flush=True)
    if len(moved)<5: raise ValueError("Insufficient transferred motion "+clip)
    baked=dst.animation_data.action;baked.name=label
    # Source node data was sampled directly; no source objects entered this scene.
    scene.frame_start=1;scene.frame_end=count+1
    bpy.ops.object.select_all(action="DESELECT")
    for obj in dst_objects: obj.select_set(True)
    bpy.context.view_layer.objects.active=dst
    scene.frame_set(1)
    file=out/(label+".glb")
    bpy.ops.export_scene.gltf(filepath=str(file),export_format="GLB",use_selection=True,export_animations=True,export_animation_mode="ACTIVE_ACTIONS",export_frame_range=True)
    removed_scale_channels=strip_redundant_scale(file)
    (out/(label+"-bake-trace.json")).write_text(json.dumps({"id":label,"fps":30,"source_feet":source_feet,"baked_feet":target_feet},allow_nan=False)+"\n")
    results.append({"removed_redundant_scale_channels":removed_scale_channels,"id":label,"source_clip":clip,"source_sha256":row["sha256"],"sha256":sha(file),"frames":count+1,"fps":30,"mapping":{name:src.names[i] for name,i in links.items()},"moving_bones":sorted(moved),"pelvis_vertical_range_m":[min(samples),max(samples)],"leg_ratio":ratio,"source_duration_s":duration,"time_stretch":time_stretch,"ground_offset_range_m":[min(ground_offsets),max(ground_offsets)],"retarget_method":"grounded_segment_v3" if moving else "rest_rotation_v1","approval":False})
    results[-1]["arm_alignment"]={"method":"source_segment_direction_v1","samples":arm_samples,"minimum_dot":arm_alignment_min_dot,"approval":False}
    if mocap:
        results[-1].update({"source_recording":row["source_recording"],"recording_sha256":row["source_sha256"],"source_cycle_sha256":row["sha256"],"source_window_frames":[row["start_frame"],row["end_frame"]],"source_direction":row["direction"],"expected_direction_xz":expected_direction,"source_major_speed_mps":row["major_speed_mps"],"source_license":report["license"],"source_credit":report["credit"],"retarget_method":"grounded_segment_mocap_v3_ik" if leg_report["applied"] else ("grounded_segment_mocap_v2" if contact_report["applied"] else "grounded_segment_mocap_v1"),"contact_correction":contact_report,"leg_contact_ik":leg_report})
    if crouch_review:
        results[-1]["posture_adaptation"]=posture_report
        results[-1]["source_motion_modified"]=posture_report["source_motion_modified"]
        results[-1]["axis_contact_fit"]=axis_report
    if moderate_idle:
        results[-1].update(posture_adaptation=posture_report,source_motion_modified=posture_report["source_motion_modified"],source_license="CC0-1.0",retarget_method="bounded_moderate_idle_adaptation_v1" if posture_report["applied"] else "rest_rotation_v1")
    print("V2_RETARGET_CLIP",label,"mapped",len(links),"moving",len(moved),flush=True)
(out/"retarget_report.json").write_text(json.dumps({"schema":1,"status":"candidate","approval":False,"foot_contact_approved":False,"rig":"se_humanoid_v1","target_sha256":target_report["sha256"],"clips":results,"source_family":"CC0_moderate_idle_review" if moderate_idle else ("100STYLE_crouch_review" if crouch_review else ("100STYLE_backward_review" if alternative else ("100STYLE" if mocap else "CC0_baseline")))},indent=2)+"\n")
