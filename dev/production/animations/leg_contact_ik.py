"""Offline, bounded two-segment leg IK for motion review only."""
import math
import bpy
from mathutils import Vector

def world_head(obj,name):
    return obj.matrix_world @ obj.pose.bones[name].head

def world_rotation(obj,bone):
    return (obj.matrix_world @ bone.matrix).to_quaternion().normalized()

def set_world_rotation(obj,bone,rotation):
    parent=world_rotation(obj,bone.parent) if bone.parent else obj.matrix_world.to_quaternion().normalized()
    rest=(bone.parent.bone.matrix_local.inverted()@bone.bone.matrix_local if bone.parent else bone.bone.matrix_local).to_quaternion().normalized()
    bone.rotation_quaternion=(rest.inverted()@parent.inverted()@rotation).normalized()
    bpy.context.view_layer.update()

def solve_leg(obj,side,offset,goal_world=None,thigh_limit=25,calf_limit=30):
    names=[n+"_"+side for n in ("thigh","calf","foot")]
    bones=[obj.pose.bones[n] for n in names]
    a,b,c=[world_head(obj,n) for n in names]
    goal=Vector(goal_world) if goal_world is not None else c+Vector((offset[0],-offset[1],0))
    if (goal-c).length<1e-7: return True
    upper=(b-a).length;lower=(c-b).length
    d=(goal-a).length
    if not abs(upper-lower)+.001<d<upper+lower-.001: return False
    axis=(goal-a).normalized()
    bend=(b-a)-axis*(b-a).dot(axis)
    if bend.length<.005: return False
    along=(upper*upper+d*d-lower*lower)/(2*d)
    h=math.sqrt(max(0.,upper*upper-along*along))
    knee=a+axis*along+bend.normalized()*h
    old=[world_rotation(obj,p) for p in bones]
    q=(b-a).normalized().rotation_difference((knee-a).normalized())@old[0]
    if 2*math.acos(min(1.,abs(q.normalized().dot(old[0]))))>math.radians(thigh_limit): return False
    set_world_rotation(obj,bones[0],q)
    b=world_head(obj,names[1]);c=world_head(obj,names[2])
    current=world_rotation(obj,bones[1])
    q=(c-b).normalized().rotation_difference((goal-b).normalized())@current
    if 2*math.acos(min(1.,abs(q.normalized().dot(old[1]))))>math.radians(calf_limit): return False
    set_world_rotation(obj,bones[1],q)
    set_world_rotation(obj,bones[2],old[2])
    return (world_head(obj,names[2])-goal).length<.002

def try_bake(obj,scene,traces,candidates,axis,source_speed,axis_fit=False):
    from contact_correction import independent_edges,independent_metrics
    edges=independent_edges(traces)
    before=independent_metrics(edges,{f:[(0.,0.)]*len(traces[f]) for f in edges},axis)
    report={"applied":False,"before":before,"after":before,"trials":0}
    if axis_fit:
        from axis_contact_fit import evaluate,score
        before=evaluate(edges,{f:[(0.,0.)]*len(traces[f]) for f in edges},axis,source_speed)
        report.update(before=before,after=before,method="constrained_requested_axis_v1")
        if before is None:return traces,report
    best=None
    names=[n+"_"+side for side in ("l","r") for n in ("thigh","calf","foot")]
    count=len(traces["ball_l"])
    # Evaluate complete candidates before touching any authored keyframes.
    for _,offsets,predicted in candidates[:24 if axis_fit else 16]:
        report["trials"]+=1
        scene.frame_set(0)
        keys=[]; measured={f:[] for f in traces}; valid=True
        for frame in range(count):
            scene.frame_set(frame+1)
            bpy.context.view_layer.update()
            if not all(solve_leg(obj,side,offsets["ball_"+side][frame]) for side in ("l","r")):
                valid=False;break
            for f in traces:
                p=world_head(obj,f);actual=[float(p.x),float(p.z),float(-p.y)]
                delta=offsets["ball_"+f[-1]][frame]
                expected=[traces[f][frame][0]+delta[0],traces[f][frame][1],traces[f][frame][2]+delta[1]]
                if math.dist(actual,expected)>.002:
                    valid=False;break
                measured[f].append(actual)
            if not valid: break
            keys.append([obj.pose.bones[n].rotation_quaternion.copy() for n in names])
        # Explicitly invalidate the transient pose, including rejected trials.
        scene.frame_set(0)
        scene.frame_set(1)
        bpy.context.view_layer.update()
        if not valid: continue
        actual=independent_metrics(independent_edges(measured),{f:[(0.,0.)]*count for f in edges},axis)
        if axis_fit:
            actual=evaluate(independent_edges(measured),{f:[(0.,0.)]*count for f in edges},axis,source_speed)
            if actual is None or score(actual)>=score(before) or set(actual["reasons"])-set(before["reasons"]):
                continue
            # Reject new continuity or floor violations; preserve all existing
            # native gates. Compare measured candidates, not predictions.
            if any(max(math.dist(a,b) for a,b in zip(measured[f],measured[f][1:]))>max(.18,max(math.dist(a,b) for a,b in zip(traces[f],traces[f][1:])))+1e-6 for f in traces):
                continue
            if best is None or score(actual)<score(best[0]):
                best=(actual,keys,measured,offsets,predicted)
            if not actual["reasons"]:
                break
            continue
        if actual is None or actual["residual_mps"]>=before["residual_mps"]-1e-5 or actual["direction_dot"]<math.cos(math.radians(30)) or not .12<=actual["speed_mps"]<=2. or abs(actual["speed_mps"]-source_speed)>max(.20,.45*source_speed):
            continue
        previous=None
        for frame,values in enumerate(keys):
            scene.frame_set(frame+1)
            for i,(name,q) in enumerate(zip(names,values)):
                if previous is not None and previous[i].dot(q)<0:q.negate()
                bone=obj.pose.bones[name]
                bone.rotation_quaternion=q
                bone.keyframe_insert("rotation_quaternion",frame=frame+1,group=name)
            previous=values
        # Verify actual keyed poses, not the unbaked preview.
        for frame in range(count):
            scene.frame_set(frame+1)
            bpy.context.view_layer.update()
            for name in measured:
                p=world_head(obj,name)
                if math.dist((p.x,p.z,-p.y),measured[name][frame])>.002:raise ValueError("Keyed IK pose mismatch")
        report.update(applied=True,after=actual,predicted=predicted,max_offset_m=max(math.hypot(*p) for seq in offsets.values() for p in seq))
        return measured,report
    if axis_fit and best is not None:
        actual,keys,measured,offsets,predicted=best
        previous=None
        for frame,values in enumerate(keys):
            scene.frame_set(frame+1)
            for i,(name,q) in enumerate(zip(names,values)):
                if previous is not None and previous[i].dot(q)<0:q.negate()
                bone=obj.pose.bones[name]
                bone.rotation_quaternion=q
                bone.keyframe_insert("rotation_quaternion",frame=frame+1,group=name)
            previous=values
        scene.frame_set(0)
        for frame in range(count):
            scene.frame_set(frame+1)
            bpy.context.view_layer.update()
            for name in measured:
                p=world_head(obj,name)
                if math.dist((p.x,p.z,-p.y),measured[name][frame])>.002:
                    raise ValueError("Keyed axis-contact IK pose mismatch")
        report.update(applied=True,after=actual,predicted=predicted,
            max_offset_m=max(math.hypot(*p) for seq in offsets.values() for p in seq),
            max_step_m=max(math.dist(a,b) for seq in offsets.values() for a,b in zip(seq,seq[1:])))
        return measured,report
    return traces,report
