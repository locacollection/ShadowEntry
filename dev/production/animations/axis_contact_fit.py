"""Constrained periodic per-foot fit for blocked lateral crouch cycles.

Use the same low-height contact hypotheses and existing displacement limits.
Rank by actual requested-axis slip as well as fitted contact velocity, rather
than optimizing median velocity residual alone. No change to standing fitting.
"""
import math,statistics
from contact_correction import FPS,FEET,MAX_OFFSET,MAX_STEP,independent_edges,independent_metrics

def clamp(v,limit):
    d=math.hypot(*v)
    return [x*min(1.,limit/max(d,1e-12)) for x in v]

def project(points):
    n=len(points)
    for sweep in range(8):
        for i in range(n):
            points[i]=clamp(points[i],MAX_OFFSET)
        for i in (range(n) if sweep%2==0 else reversed(range(n))):
            j=(i+1)%n
            a,b=points[i],points[j]
            d=[b[k]-a[k] for k in range(2)]
            length=math.hypot(*d)
            if length>MAX_STEP:
                delta=[x*(1-MAX_STEP/length)*.5 for x in d]
                points[i]=[a[k]+delta[k] for k in range(2)]
                points[j]=[b[k]-delta[k] for k in range(2)]
    return points

def fit(edges,velocity,robust,smooth,regularize):
    n=len(edges)
    output=[[0.,0.] for _ in range(n)]
    desired=[[sum(v[k]-velocity[k] for v in vs)/FPS for k in range(2)] for vs in edges]
    for _ in range(240):
        grad=[[0.,0.] for _ in range(n)]
        for i,vs in enumerate(edges):
            j=(i+1)%n
            diff=[output[j][k]-output[i][k] for k in range(2)]
            residual=[diff[k]-desired[i][k] for k in range(2)]
            if robust:residual=clamp(residual,.004)
            for k in range(2):
                g=smooth*diff[k]+(residual[k] if vs else 0.)
                grad[i][k]-=g
                grad[j][k]+=g
        output=project([[v[k]-.23*(grad[i][k]+regularize*v[k]) for k in range(2)] for i,v in enumerate(output)])
    mean=[statistics.mean(v[k] for v in output) for k in range(2)]
    output=[tuple(v[k]-mean[k] for k in range(2)) for v in output]
    output.append(output[0])
    scale=min(1.,MAX_OFFSET/max(1e-12,max(math.hypot(*v) for v in output)),MAX_STEP/max(1e-12,max(math.dist(a,b) for a,b in zip(output,output[1:]))))
    return [tuple(x*scale for x in v) for v in output]

def evaluate(edges,offsets,axis,source_speed):
    base=independent_metrics(edges,offsets,axis)
    if base is None:return None
    speed=base["speed_mps"]
    projected=max(0.,speed*base["direction_dot"])
    slips=[];counts={}
    for f in FEET:
        errors=[]
        for i,vs in enumerate(edges[f]):
            d=[(offsets[f][i+1][k]-offsets[f][i][k])*FPS for k in range(2)]
            errors.extend(math.hypot(*(v[k]-d[k]-axis[k]*projected for k in range(2))) for v in vs)
        counts[f]=len(errors)
        slips.extend(errors)
    slip=statistics.median(slips)
    gate=max(.15,.35*speed)
    axis_gate=max(.15,.35*projected)
    reasons=[]
    if min(counts.values())<3:reasons.append("insufficient_contact")
    if not .12<=speed<=1.5:reasons.append("speed")
    if base["direction_dot"]<math.cos(math.radians(30)):reasons.append("direction")
    if abs(speed-source_speed)>max(.20,.45*source_speed):reasons.append("source_speed")
    if base["residual_mps"]>gate:reasons.append("residual")
    if slip>axis_gate:reasons.append("axis_slip")
    return {**base,"axis_slip_mps":slip,"projected_speed_mps":projected,"reasons":reasons,"contact_counts":counts}

def score(row):
    return (len(row["reasons"]),row["axis_slip_mps"]+row["residual_mps"]*.5)

def candidates(traces,axis,source_speed):
    edges=independent_edges(traces)
    zero={f:[(0.,0.)]*(len(edges[f])+1) for f in FEET}
    before=evaluate(edges,zero,axis,source_speed)
    if before is None or not before["reasons"]:return before,[]
    projected=max(.12,before["projected_speed_mps"])
    speeds=sorted({round(max(.12,min(1.5,v)),6) for v in (projected,(projected+source_speed)*.5,source_speed,source_speed*.8,source_speed*1.15)})
    trials=[]
    for speed in speeds:
        velocity=tuple(speed*a for a in axis)
        for robust,smooth,regularize in ((False,.10,.012),(False,.35,.03),(True,.10,.012),(True,.35,.03)):
            fitted={f:fit(edges[f],velocity,robust,smooth,regularize) for f in FEET}
            for factor in (1.,.85,.65,.45):
                offsets={f:[(x*factor,z*factor) for x,z in fitted[f]] for f in FEET}
                result=evaluate(edges,offsets,axis,source_speed)
                if result and score(result)<score(before):
                    trials.append((score(result),offsets,result))
    trials.sort(key=lambda x:x[0])
    return before,trials
