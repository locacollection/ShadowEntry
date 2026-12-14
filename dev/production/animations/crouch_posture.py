"""Offline crouch-depth adaptation of genuine motion, not new motion capture.

Lower the pelvis within a fixed range and solve both legs back to their
recorded retargeted ankle positions. Preserve foot orientations and both
foot/toe trajectories (except a small constant floor-datum correction).
Commit complete cycles only; failed trials leave original keys untouched.
"""
import math,statistics
import bpy
from mathutils import Vector
from leg_contact_ik import solve_leg,world_head,world_rotation

NAMES=[n+"_"+s for s in ("l","r") for n in ("thigh","calf","foot")]
FEET=("foot_l","foot_r","ball_l","ball_r")
MAX_DROP=.20
MAX_FLOOR_LIFT=.05
TARGETS=(.70,.72,.74)

def head(obj,name):
    p=world_head(obj,name)
    return [float(p.x),float(p.z),float(-p.y)]

def knee(obj,side):
    a,b,c=(world_head(obj,n+"_"+side) for n in ("thigh","calf","foot"))
    return math.degrees((b-a).angle(c-b))

def height_summary(values):
    return {"median_m":statistics.median(values),"minimum_m":min(values),"maximum_m":max(values)}

def sample_heights(obj,scene,count):
    rows=[]
    scene.frame_set(0)
    for i in range(count):
        scene.frame_set(i+1)
        bpy.context.view_layer.update()
        rows.append(world_head(obj,"pelvis").z)
    return rows

def adapt(obj,scene,traces,hip_keys,world_to_hip,idle=False):
    count=len(hip_keys)
    base_heights=sample_heights(obj,scene,count)
    baseline=height_summary(base_heights)
    floor=min(p[1] for f in ("ball_l","ball_r") for p in traces[f])
    lift=max(0.0,.005-floor)
    report={"applied":False,"method":"bounded_crouch_depth_adaptation_v1","baseline_pelvis":baseline,
            "source_motion_modified":False,"floor_lift_m":0.0,"pelvis_drop_m":0.0,"attempts":[],
            "adapted_pelvis":baseline,"max_foot_error_m":0.0}
    if lift>MAX_FLOOR_LIFT or not math.isfinite(lift):
        report["reason"]="floor_datum_out_of_bounds"
        return traces,hip_keys,report
    hip=obj.pose.bones["pelvis"]
    for target in ((.70,.68,.66) if idle else TARGETS):
        drop=baseline["median_m"]+lift-target if idle else max(0.,baseline["median_m"]+lift-target)
        attempt={"target_m":target,"drop_m":drop,"accepted":False}
        report["attempts"].append(attempt)
        if drop>MAX_DROP or (idle and drop<-.34):
            attempt["reason"]="depth_out_of_bounds";continue
        # This adjustment does not accumulate from frame to frame.
        delta=world_to_hip @ Vector((0,0,lift-drop))
        keys=[];locations=[];measured={f:[] for f in FEET}
        heights=[];flexions=[];max_error=0.;valid=True
        scene.frame_set(0)
        for i in range(count):
            scene.frame_set(i+1)
            bpy.context.view_layer.update()
            goals={s:world_head(obj,"foot_"+s)+Vector((0,0,lift)) for s in ("l","r")}
            orientations={s:world_rotation(obj,obj.pose.bones["foot_"+s]) for s in ("l","r")}
            lengths={s:tuple((world_head(obj,a+"_"+s)-world_head(obj,b+"_"+s)).length for a,b in (("thigh","calf"),("calf","foot"))) for s in ("l","r")}
            hip.location=hip_keys[i]+delta
            bpy.context.view_layer.update()
            for s in ("l","r"):
                if not solve_leg(obj,s,(0,0),goal_world=goals[s],thigh_limit=60 if idle else 45,calf_limit=75 if idle else 50):
                    valid=False;attempt["reason"]="unreachable_ankle";break
                if abs(world_rotation(obj,obj.pose.bones["foot_"+s]).dot(orientations[s]))<.99999:
                    valid=False;attempt["reason"]="foot_orientation_changed";break
                current=tuple((world_head(obj,a+"_"+s)-world_head(obj,b+"_"+s)).length for a,b in (("thigh","calf"),("calf","foot")))
                if max(abs(a-b) for a,b in zip(current,lengths[s]))>.0005:
                    valid=False;attempt["reason"]="limb_length_changed";break
            if not valid:break
            for name in FEET:
                actual=head(obj,name)
                expected=list(traces[name][i]);expected[1]+=lift
                error=math.dist(actual,expected)
                max_error=max(max_error,error)
                if error>.003:
                    valid=False;attempt["reason"]="foot_trajectory_changed";break
                measured[name].append(actual)
            if not valid:break
            heights.append(world_head(obj,"pelvis").z)
            flexions.append(statistics.mean(knee(obj,s) for s in ("l","r")))
            locations.append(hip.location.copy())
            keys.append([obj.pose.bones[n].rotation_quaternion.copy() for n in NAMES])
        # Reload original keyed transforms after every trial.
        scene.frame_set(0);scene.frame_set(1)
        bpy.context.view_layer.update()
        if not valid:continue
        summary=height_summary(heights)
        if abs(summary["median_m"]-target)>.003 or summary["maximum_m"]>.79 or statistics.median(flexions)<35:
            attempt["reason"]="posture_gate";continue
        previous=None
        for i,values in enumerate(keys):
            scene.frame_set(i+1)
            hip.location=locations[i]
            hip.keyframe_insert("location",frame=i+1,group=hip.name)
            for j,(name,q) in enumerate(zip(NAMES,values)):
                if previous is not None and q.dot(previous[j])<0:q.negate()
                bone=obj.pose.bones[name]
                bone.rotation_quaternion=q
                bone.keyframe_insert("rotation_quaternion",frame=i+1,group=name)
            previous=values
        # Independently verify every committed sample.
        scene.frame_set(0)
        for i in range(count):
            scene.frame_set(i+1)
            bpy.context.view_layer.update()
            if abs(world_head(obj,"pelvis").z-heights[i])>.003:
                raise ValueError("Keyed crouch pelvis mismatch")
            for name in FEET:
                if math.dist(head(obj,name),measured[name][i])>.003:
                    raise ValueError("Keyed crouch foot mismatch")
        attempt["accepted"]=True
        if idle: report["method"]="bounded_moderate_idle_adaptation_v1"
        report.update(applied=True,source_motion_modified=True,floor_lift_m=lift,
            pelvis_drop_m=drop,adapted_pelvis=summary,median_knee_flexion_deg=statistics.median(flexions),
            max_foot_error_m=max_error)
        return measured,locations,report
    report["reason"]="no_bounded_posture_solution"
    return traces,hip_keys,report
