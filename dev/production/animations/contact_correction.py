"""Bounded periodic horizontal pelvis correction for directional candidates.
Preserve skeletal articulation, vertical toe motion and original loop seam.
Low-toe samples are contact hypotheses, not verified shoe-floor locks.
"""
import math
import statistics

FPS=30
FEET=("ball_l","ball_r")
MAX_OFFSET=.065
MAX_STEP=.018

def contact_edges(traces):
    n=len(traces["ball_l"])-1
    if n<3 or any(len(traces[f])!=n+1 for f in FEET):
        raise ValueError("Invalid cycle trace length")
    edges=[[] for _ in range(n)]
    for f in FEET:
        points=traces[f]
        if any(len(p)!=3 or not all(math.isfinite(v) for v in p) for p in points):
            raise ValueError("Nonfinite foot trace")
        low=min(p[1] for p in points)
        for i,(a,b) in enumerate(zip(points,points[1:])):
            if max(a[1],b[1])<=low+.035 and abs(b[1]-a[1])*FPS<=.35:
                edges[i].append(((a[0]-b[0])*FPS,(a[2]-b[2])*FPS))
    return edges

def metrics(edges,offsets,axis):
    vectors=[(v[0]-(offsets[i+1][0]-offsets[i][0])*FPS,
              v[1]-(offsets[i+1][1]-offsets[i][1])*FPS)
             for i,vs in enumerate(edges) for v in vs]
    if not vectors: return None
    velocity=tuple(statistics.median(v[k] for v in vectors) for k in range(2))
    speed=math.hypot(*velocity)
    residual=statistics.median(math.dist(v,velocity) for v in vectors)
    return {"speed_mps":speed,"residual_mps":residual,"direction_dot":sum(x*y for x,y in zip(velocity,axis))/max(speed,1e-9),"contact_samples":len(vectors)}

def solve(edges,velocity,smooth,regularize):
    n=len(edges)
    # Fit the shared translation change that best removes contact slip;
    # the unknown is periodic, so the last offset equals the first.
    weights=[len(vs)+smooth for vs in edges]
    targets=[tuple(sum(v[k]-velocity[k] for v in vs)/FPS for k in range(2)) for vs in edges]
    offsets=[[0.,0.] for _ in range(n)]
    for _ in range(220):
        for i in range(n):
            p=(i-1)%n;q=(i+1)%n
            denom=weights[p]+weights[i]+regularize
            for k in range(2):
                offsets[i][k]=(weights[p]*offsets[p][k]+weights[i]*offsets[q][k]+targets[p][k]-targets[i][k])/denom
    mean=[sum(v[k] for v in offsets)/n for k in range(2)]
    offsets=[tuple(v[k]-mean[k] for k in range(2)) for v in offsets]
    offsets.append(offsets[0])
    peak=max(math.hypot(*v) for v in offsets)
    step=max(math.dist(a,b) for a,b in zip(offsets,offsets[1:]))
    factor=min(1.,MAX_OFFSET/max(peak,1e-9),MAX_STEP/max(step,1e-9))
    return [tuple(x*factor for x in v) for v in offsets]

def correct(traces,axis,source_speed):
    if len(axis)!=2 or not all(math.isfinite(v) for v in axis) or abs(math.hypot(*axis)-1.)>.001 or not math.isfinite(source_speed) or source_speed<=0:
        raise ValueError("Invalid directional calibration")
    edges=contact_edges(traces)
    zero=[(0.,0.)]*(len(edges)+1)
    before=metrics(edges,zero,axis)
    result={"applied":False,"before":before,"after":before,"max_offset_m":0.,"max_step_m":0.}
    if before is None or before["residual_mps"]<=max(.15,.35*before["speed_mps"]):
        return zero,result
    best=zero;best_score=before["residual_mps"]
    # Do not force one speed onto every recording. Test a small bounded
    # calibration family, all evaluated on the original contact samples.
    observed=max(.12,before["speed_mps"]*before["direction_dot"])
    for speed in (observed,(observed+source_speed)*.5,source_speed):
        for smooth,regularize in ((.5,.08),(1.,.18),(2.,.35)):
            candidate=solve(edges,tuple(v*speed for v in axis),smooth,regularize)
            after=metrics(edges,candidate,axis)
            if not after or after["direction_dot"]<math.cos(math.radians(30)) or not .12<=after["speed_mps"]<=2. or abs(after["speed_mps"]-source_speed)>max(.20,.45*source_speed):
                continue
            if after["residual_mps"]+1e-5<best_score:
                best=candidate;best_score=after["residual_mps"]
                result.update(after=after,applied=True,max_offset_m=max(math.hypot(*v) for v in best),max_step_m=max(math.dist(a,b) for a,b in zip(best,best[1:])))
    return best,result


def independent_edges(traces):
    # Reuse exactly the same contact criteria independently for each foot.
    return {f:[vs[:1] for vs in contact_edges({"ball_l":traces[f],"ball_r":traces[f]})] for f in FEET}

def independent_metrics(edges,offsets,axis):
    merged=[]
    for f in FEET:
        for i,vs in enumerate(edges[f]):
            dx=(offsets[f][i+1][0]-offsets[f][i][0])*FPS
            dz=(offsets[f][i+1][1]-offsets[f][i][1])*FPS
            merged.extend((v[0]-dx,v[1]-dz) for v in vs)
    return metrics([merged],[(0.,0.),(0.,0.)],axis)

def independent_candidates(traces,axis,source_speed):
    edges=independent_edges(traces)
    zero={f:[(0.,0.)]*(len(edges[f])+1) for f in FEET}
    before=independent_metrics(edges,zero,axis)
    if before is None or before["residual_mps"]<=max(.15,.35*before["speed_mps"]):
        return before,[]
    all_vectors=[v for f in FEET for vs in edges[f] for v in vs]
    observed=tuple(statistics.median(v[k] for v in all_vectors) for k in range(2))
    projected=max(.12,sum(x*y for x,y in zip(observed,axis)))
    velocities=[observed,tuple(v*projected for v in axis),tuple(v*(projected+source_speed)*.5 for v in axis),tuple(v*source_speed for v in axis)]
    candidates=[]
    for velocity in velocities:
        for smooth,regularize in ((.15,.03),(.5,.08),(1.,.18)):
            offsets={f:solve(edges[f],velocity,smooth,regularize) for f in FEET}
            for scale in (1.,.75,.5,.25):
                trial={f:[(x*scale,z*scale) for x,z in offsets[f]] for f in FEET}
                after=independent_metrics(edges,trial,axis)
                if after is None or after["direction_dot"]<math.cos(math.radians(30)) or not .12<=after["speed_mps"]<=2. or abs(after["speed_mps"]-source_speed)>max(.20,.45*source_speed):
                    continue
                if after["residual_mps"]+1e-5<before["residual_mps"]:
                    candidates.append((after["residual_mps"],trial,after))
    candidates.sort(key=lambda c:c[0])
    return before,candidates
