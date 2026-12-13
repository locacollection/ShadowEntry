#!/usr/bin/env python3
"""Select straight, recurring gait intervals from original ACCAD BVH motion.

Source-only experiment: no game animation replacement. Retains measured
joint rotations, positions and root displacement in normalized coordinates.
"""
import argparse
import io
import json
import math
import re
import zipfile
from pathlib import Path, PurePosixPath
import numpy as np
from acquire_accad_locomotion import ARCHIVES, CREDIT, LICENSE, SOURCE, LIMIT, TAKE_LIMIT, download, parse_take, sha

# Exact straight takes from the actual archive inventory (PR #184 CI).
# Subject-specific numbering differs; never include a turn or transition.
STRAIGHT_TAKES = {
    "male1_b3_walk": "walk",
    "male2_b3_walk": "walk",
    "male1_b6_walkbackwards": "walk_b",
    "male2_b5_walkbackwards": "walk_b",
}

def classify_straight(name):
    return STRAIGHT_TAKES.get(PurePosixPath(name).stem.lower())

def axis_rotation(axis, angle):
    c, s = math.cos(angle), math.sin(angle)
    if axis == "X":
        return np.array([[1,0,0],[0,c,-s],[0,s,c]])
    if axis == "Y":
        return np.array([[c,0,s],[0,1,0],[-s,0,c]])
    return np.array([[c,-s,0],[s,c,0],[0,0,1]])

def decode(data):
    meta = parse_take(data)
    hierarchy, motion = data.decode("utf-8-sig").split("MOTION",1)
    tokens = iter(re.findall(r"[^\s{}]+|[{}]", hierarchy))
    joints = []
    cursor = 0
    def expect(value):
        token = next(tokens)
        if token != value:
            raise ValueError(f"Expected {value}, got {token}")
    def joint(parent, kind):
        nonlocal cursor
        name = next(tokens)
        expect("{")
        expect("OFFSET")
        offset = [float(next(tokens)) for _ in range(3)]
        expect("CHANNELS")
        count = int(next(tokens))
        channels = [next(tokens) for _ in range(count)]
        index = len(joints)
        joints.append(dict(name=name, parent=parent, offset=offset, channels=channels, start=cursor))
        cursor += count
        while True:
            token = next(tokens)
            if token == "}":
                break
            if token == "JOINT":
                joint(index, token)
            elif token == "End":
                expect("Site")
                expect("{")
                expect("OFFSET")
                for _ in range(3):
                    float(next(tokens))
                expect("}")
            else:
                raise ValueError("Unexpected hierarchy token " + token)
    expect("HIERARCHY")
    expect("ROOT")
    joint(-1, "ROOT")
    header = re.match(r"\s*Frames:\s*(\d+)\s*Frame\s+Time:\s*([0-9.eE+-]+)\s*", motion)
    values = np.asarray([list(map(float,line.split())) for line in motion[header.end():].splitlines() if line.strip()])
    if values.shape != (meta["frames"], cursor):
        raise ValueError("BVH channel dimensions disagree")
    names = {j["name"]: i for i,j in enumerate(joints)}
    pos = np.zeros((len(values),len(joints),3))
    rot = np.zeros((len(values),len(joints),3,3))
    for f,row in enumerate(values):
        for i,j in enumerate(joints):
            local = np.eye(3)
            offset = np.array(j["offset"], dtype=float)
            for channel,value in zip(j["channels"],row[j["start"]:j["start"]+len(j["channels"])]):
                axis = channel[0].upper()
                if channel.lower().endswith("position"):
                    offset["XYZ".index(axis)] += value
                else:
                    local = local @ axis_rotation(axis, math.radians(value))
            p = j["parent"]
            pos[f,i] = offset if p < 0 else pos[f,p] + rot[f,p] @ offset
            rot[f,i] = local if p < 0 else rot[f,p] @ local
    # Source length normalization uses measured skeletal leg length rather
    # than guessing that a BVH source unit is a meter.
    required = ["Hips","LeftUpLeg","LeftLeg","LeftFoot","LeftToeBase","RightUpLeg","RightLeg","RightFoot","RightToeBase"]
    if not all(n in names for n in required):
        raise ValueError("Missing required leg joints")
    lengths = [sum(np.linalg.norm(joints[names[side+part]]["offset"]) for part in ("Leg","Foot")) for side in ("Left","Right")]
    leg = float(np.mean(lengths))
    if not math.isfinite(leg) or leg <= 0:
        raise ValueError("Invalid source leg length")
    return meta,joints,names,pos/leg,rot,leg,values

def select_cycle(meta,names,pos,rot,kind):
    dt = meta["frame_time"]
    root = pos[:,names["Hips"]]
    left = pos[:,names["LeftFoot"]]
    right = pos[:,names["RightFoot"]]
    lt = pos[:,names["LeftToeBase"]]
    rt = pos[:,names["RightToeBase"]]
    # Detect recurring same-foot low phases. Use a local window and keep
    # only low, nearly stationary points relative to the capture floor.
    radius = max(2, round(.10/dt))
    candidates = []
    for i in range(radius,len(root)-radius):
        h = min(left[i,1],lt[i,1])
        window = np.minimum(left[i-radius:i+radius+1,1],lt[i-radius:i+radius+1,1])
        if h <= float(window.min())+1e-9 and h <= float(np.percentile(np.minimum(left[:,1],lt[:,1]),40)):
            if not candidates or (i-candidates[-1])*dt >= .30:
                candidates.append(i)
    ranked = []
    for a in candidates:
        for b in candidates:
            duration = (b-a)*dt
            if not .65 <= duration <= 1.8:
                continue
            trajectory = root[a:b+1][:,[0,2]]
            delta = trajectory[-1]-trajectory[0]
            travel = np.linalg.norm(delta)
            path = np.linalg.norm(np.diff(trajectory,axis=0),axis=1).sum()
            if travel < .25 or path <= 0 or travel/path < .94:
                continue
            # Detect actual travel reversals and substantial heading changes.
            forward = delta/travel
            increments = np.diff(trajectory,axis=0) @ forward
            if np.mean(increments < -.005) > .10:
                continue
            lateral = pos[a:b+1,names["RightUpLeg"]]-pos[a:b+1,names["LeftUpLeg"]]
            lateral = lateral[:,[0,2]]
            lateral /= np.maximum(np.linalg.norm(lateral,axis=1,keepdims=True),1e-9)
            heading_consistency = float(np.min(lateral @ lateral[0]))
            if heading_consistency < .94:
                continue
            # Verify the recorded travel direction against the average
            # horizontal toe heading, independent of world axis orientation.
            toes = ((lt[a:b+1]-left[a:b+1])+(rt[a:b+1]-right[a:b+1]))[:,[0,2]]
            mean_toe = toes.mean(axis=0)
            toe_norm = np.linalg.norm(mean_toe)
            if toe_norm < .01:
                continue
            direction_cos = float(mean_toe @ forward / toe_norm)
            if (kind == "walk" and direction_cos < .5) or (kind == "walk_b" and direction_cos > -.5):
                continue
            # Root-relative ankle/toe agreement and opposite-foot swing
            # exclude a stopped take or a half-step posing as a full cycle.
            limbs = [names[n] for n in ("LeftLeg","RightLeg","LeftFoot","RightFoot","LeftToeBase","RightToeBase")]
            seam = float(np.sqrt(np.mean(np.sum(((pos[b,limbs]-root[b])-(pos[a,limbs]-root[a]))**2,axis=1))))
            if seam > .15:
                continue
            if np.ptp(rt[a:b+1,1]) < .035 or np.ptp(lt[a:b+1,1]) < .035:
                continue
            speed = travel/duration
            if not .25 <= speed <= 3.5:
                continue
            ranked.append((seam+.1*(1-travel/path), a,b,dict(duration=duration,travel_leg_lengths=float(travel),speed_leg_lengths_per_second=float(speed),straightness=float(travel/path),seam_rms_leg_lengths=seam,heading_consistency=heading_consistency,travel_heading_cosine=direction_cos)))
    return min(ranked,key=lambda x:x[0]) if ranked else None

def main(out):
    assert classify_straight("Male1_B3_Walk.bvh") == "walk"
    assert classify_straight("Male2_B3_Walk.bvh") == "walk"
    assert classify_straight("Male1_B6_WalkBackwards.bvh") == "walk_b"
    assert classify_straight("Male2_B5_WalkBackwards.bvh") == "walk_b"
    assert classify_straight("Male1_B2_WalkToStand.bvh") is None
    assert classify_straight("Male2_B2_WalkToStand.bvh") is None
    assert classify_straight("Male1_B10_WalkTurnLeft45.bvh") is None
    assert classify_straight("Male1_B5_WalkBackToStand.bvh") is None
    assert classify_straight("Male2_B6_WalkBackwardsToStand.bvh") is None
    out.mkdir(parents=True,exist_ok=True)
    page = download(SOURCE,4*1024*1024).decode("utf-8",errors="replace")
    if "Open Motion Project" not in page or "creativecommons.org/licenses/by/3.0" not in page:
        raise ValueError("Source license not verified")
    best = {}
    inventory = []
    for subject,url in ARCHIVES.items():
        archive_bytes = download(url,LIMIT)
        with zipfile.ZipFile(io.BytesIO(archive_bytes)) as archive:
            for entry in archive.infolist():
                if not entry.filename.lower().endswith(".bvh"):
                    continue
                kind = classify_straight(entry.filename)
                if "walk" in entry.filename.lower():
                    inventory.append(dict(subject=subject,file=entry.filename,label=kind))
                if kind is None or entry.file_size>TAKE_LIMIT:
                    continue
                raw = archive.read(entry)
                meta,joints,names,pos,rot,leg,values = decode(raw)
                cycle = select_cycle(meta,names,pos,rot,kind)
                print("ACCAD_CYCLE_CANDIDATE",subject,entry.filename, json.dumps(cycle[3] if cycle else {"accepted":False}))
                if cycle is not None and (kind not in best or cycle[0]<best[kind][0]):
                    score,a,b,metrics = cycle
                    best[kind]=(score,dict(subject=subject,archive_url=url,archive_sha256=sha(archive_bytes),original_file=entry.filename,source_sha256=sha(raw),mode=kind,start_frame=a,end_frame=b,frame_time=meta["frame_time"],source_leg_length=leg,metrics=metrics,joints=joints,positions_leg_lengths=pos[a:b+1].tolist(),global_rotation_matrices=rot[a:b+1].tolist(),original_channels=values[a:b+1].tolist()))
    (out/"walking_inventory.json").write_text(json.dumps(inventory,indent=2))
    (out/"CREDITS.txt").write_text(f"{CREDIT}\n{SOURCE}\n{LICENSE}\nSelected original frame intervals; normalized by source leg length. No target rig retargeting.\n")
    for mode,(_,clip) in best.items():
        (out/(mode+".json")).write_text(json.dumps(clip,separators=(",",":")))
        print("ACCAD_SELECTED",json.dumps({k:v for k,v in clip.items() if k not in ("joints","positions_leg_lengths","global_rotation_matrices","original_channels")}))
    if set(best)!={"walk","walk_b"}:
        print("ACCAD_WALK_INVENTORY",json.dumps(inventory))
        raise ValueError("No verified recurring straight interval for both forward/backward modes")
    print("ACCAD_CYCLE_PASS",len(best))

if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--output",type=Path,required=True)
    main(parser.parse_args().output)
