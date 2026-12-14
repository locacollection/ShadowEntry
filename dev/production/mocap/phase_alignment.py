"""Derive same-foot phase offsets from measured native toe height profiles."""
import math

SAMPLES=64
FEET=("ball_l","ball_r")

def profile(trace):
    result=[]
    for foot in FEET:
        # The final sample is the loop boundary, not another phase.
        ys=[float(p[1]) for p in trace[foot][:-1]]
        if len(ys)<8 or not all(math.isfinite(y) for y in ys):
            raise ValueError("Invalid foot phase trace")
        low=min(ys);span=max(ys)-low
        if span<.015: raise ValueError("Insufficient toe lift for phase alignment")
        points=[(y-low)/span for y in ys]
        values=[]
        for i in range(SAMPLES):
            x=i*len(points)/SAMPLES
            j=int(x);u=x-j
            values.append(points[j]*(1-u)+points[(j+1)%len(points)]*u)
        result.append(values)
    return result

def align(reference,trace):
    base=profile(reference);target=profile(trace)
    def loss(shift):
        return sum((base[f][i]-target[f][(i+shift)%SAMPLES])**2 for f in range(2) for i in range(SAMPLES))/(2*SAMPLES)
    shift=min(range(SAMPLES),key=lambda k:(loss(k),min(k,SAMPLES-k)))
    return {"phase_offset_cycles":shift/SAMPLES,"profile_rmse":math.sqrt(loss(shift)),"samples":SAMPLES}
