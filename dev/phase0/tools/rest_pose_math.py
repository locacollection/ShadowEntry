"""Independent quaternion math for rotational retargeting in a shared rest frame.
Quaternions use glTF xyzw, active rotations, unit scale; translation and IK are out of scope.
"""
import math

def unit(q):
    if len(q)!=4 or not all(math.isfinite(v) for v in q):raise ValueError("invalid quaternion")
    n=math.sqrt(sum(v*v for v in q))
    if n<1e-10:raise ValueError("degenerate quaternion")
    return tuple(v/n for v in q)

def mul(a,b):
    x,y,z,w=a;u,v,t,s=b
    return unit((w*u+x*s+y*t-z*v,w*v-x*t+y*s+z*u,w*t+x*v-y*u+z*s,w*s-x*u-y*v-z*t))

def inv(q):
    x,y,z,w=unit(q);return (-x,-y,-z,w)

def conjugate(frame,q):
    return mul(mul(frame,q),inv(frame))

def global_rest_frames(rest,parents):
    if set(rest)!=set(parents):raise ValueError("rest/parent keys differ")
    result={};active=set()
    def visit(name):
        if name in result:return result[name]
        if name in active:raise ValueError("cyclic hierarchy")
        active.add(name);parent=parents[name];local=unit(rest[name])
        if parent is None:result[name]=local
        elif parent not in rest:raise ValueError("missing parent")
        else:result[name]=mul(visit(parent),local)
        active.remove(name);return result[name]
    for name in rest:visit(name)
    return result

def convert_rotation(source_pose,source_local_rest,source_global_rest,target_local_rest,target_global_rest):
    """Transfer a rest-relative rotation through a shared global rest coordinate frame.
    Source and target skeletons must already be aligned in that frame. The result
    is a target-local absolute rotation, preserving the target rest pose when
    source_pose equals source_local_rest. No root motion or translation transfer.
    """
    delta=mul(inv(source_local_rest),unit(source_pose))
    common=conjugate(unit(source_global_rest),delta)
    target_delta=conjugate(inv(target_global_rest),common)
    return mul(unit(target_local_rest),target_delta)

def continuity(samples):
    """Choose equivalent quaternion signs for consecutive keyframe interpolation."""
    output=[]
    for q in samples:
        q=unit(q)
        if output and sum(a*b for a,b in zip(output[-1],q))<0:q=tuple(-v for v in q)
        output.append(q)
    return output
