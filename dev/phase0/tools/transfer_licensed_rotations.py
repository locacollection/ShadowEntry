"""Conservative rotation and scaled pelvis translation trial for the pinned UAL/UBC pair."""
import argparse,hashlib,json,math,struct
from pathlib import Path
from compare_licensed_rigs import inventory
from rest_pose_math import convert_rotation,continuity,unit

def validate_mapping(s,t,mapping):
    sn,tn=s["bones"],t["bones"]
    if s["skin_count"]!=1 or t["skin_count"]!=1 or s["issues"] or t["issues"]:raise ValueError("unsupported rig structure")
    if set(mapping)!=set(sn) or len(set(mapping.values()))!=len(mapping) or not set(mapping.values())<=set(tn):raise ValueError("incomplete or duplicate mapping")
    for a,b in mapping.items():
        if mapping.get(sn[a]["parent"])!=tn[b]["parent"]:raise ValueError("mapped hierarchy mismatch: "+a)
    extra=set(tn)-set(mapping.values())
    if any(x["parent"] in extra for x in tn.values()) or any(tn[x]["parent"] not in mapping.values() for x in extra):raise ValueError("unmapped joints must be terminal children of mapped joints")
    if mapping.get("root")!="root":raise ValueError("root mapping required")
    return sorted(extra)

def samples(doc,data,index,kind):
    a=doc["accessors"][index];v=doc["bufferViews"][a["bufferView"]]
    n={"SCALAR":1,"VEC3":3,"VEC4":4}[kind]
    if a["type"]!=kind or a["componentType"]!=5126 or "sparse" in a or a.get("normalized") or v["buffer"]!=0:raise ValueError("unsupported animation accessor")
    start=v.get("byteOffset",0)+a.get("byteOffset",0);stride=v.get("byteStride",4*n);count=a["count"]
    if count<1 or count>100000 or stride<4*n or start<0 or start+(count-1)*stride+4*n>min(len(data),v.get("byteOffset",0)+v["byteLength"]):raise ValueError("invalid accessor bounds")
    values=[struct.unpack_from("<"+"f"*n,data,start+i*stride) for i in range(count)]
    if not all(math.isfinite(x) for row in values for x in row):raise ValueError("invalid animation samples")
    return values

def append(doc,data,buffer_index,values,kind):
    data.extend(b"\0"*((-len(data))%4));offset=len(data);flat=[x for row in values for x in row];data.extend(struct.pack("<"+"f"*len(flat),*flat))
    doc["bufferViews"].append({"buffer":buffer_index,"byteOffset":offset,"byteLength":len(data)-offset})
    a={"bufferView":len(doc["bufferViews"])-1,"componentType":5126,"count":len(values),"type":kind}
    if kind=="SCALAR":a.update(min=[values[0][0]],max=[values[-1][0]])
    doc["accessors"].append(a);return len(doc["accessors"])-1

def pelvis_translation(values,source_rest,target_rest,ratio):
    """Parent rest axes have been checked equal; transfer local offsets in meters."""
    if not 0.5<=ratio<=2.0:raise ValueError("unexpected leg length ratio")
    output=[tuple(b+(v-a)*ratio for v,a,b in zip(row,source_rest,target_rest)) for row in values]
    if any(math.dist(row,target_rest)>1.0 for row in output):raise ValueError("excessive pelvis displacement")
    return output

def transfer(source,target,spec,output,report,provenance):
    source_bytes=source.read_bytes();target_bytes=target.read_bytes();p=json.loads(spec.read_text())
    prov=json.loads(provenance.read_text())
    if p["approval"] or prov["approval"] or prov["sha256"]!=p["target_archive_sha256"] or prov["selected_gltf"]!=p["target_path"]:raise ValueError("target archive selection differs")
    candidate_root=provenance.parent/"contents"
    for record in prov["files"]:
        candidate=candidate_root/record["path"]
        if not candidate.is_file() or hashlib.sha256(candidate.read_bytes()).hexdigest()!=record["sha256"]:raise ValueError("quarantined dependency hash differs")
    original=candidate_root/p["target_path"]
    target_hash=hashlib.sha256(target_bytes).hexdigest()
    if hashlib.sha256(source_bytes).hexdigest()!=p["source_sha256"] or original.read_bytes()!=target_bytes or not any(r["path"]==p["target_path"] and r["sha256"]==target_hash for r in prov["files"]):raise ValueError("reviewed source or extracted target differs")
    from pathlib import PurePosixPath
    parent=PurePosixPath(p["target_path"]).parent
    for record in prov["files"]:
        rel=PurePosixPath(record["path"]).relative_to(parent)
        copied=target.parent.joinpath(*rel.parts)
        if not copied.is_file() or hashlib.sha256(copied.read_bytes()).hexdigest()!=record["sha256"]:raise ValueError("copied dependency hash differs")
    if output.parent!=target.parent or output.exists() or report.exists():raise ValueError("output must be new and beside the copied target")
    src=json.loads(source_bytes);dst=json.loads(target_bytes);s=inventory(src);t=inventory(dst);mapping=p["mapping"];extra=validate_mapping(s,t,mapping)
    if dst.get("animations"):raise ValueError("target already animated")
    sbones,tbones=s["bones"],t["bones"]
    # This pair has a shared root rest basis, so parent-local translation is directly comparable.
    if abs(abs(sum(a*b for a,b in zip(sbones["root"]["global_rest"],tbones["root"]["global_rest"])))-1)>1e-6:raise ValueError("pelvis parent rest axes differ")
    if sbones["DEF-hips"]["parent"]!="root" or tbones["pelvis"]["parent"]!="root":raise ValueError("unexpected pelvis hierarchy")
    def leg_length(bones,names):
        return sum(math.sqrt(sum(x*x for x in bones[n]["translation"])) for n in names)
    source_leg=sum(leg_length(sbones,["DEF-shin."+side,"DEF-foot."+side]) for side in ("L","R"))
    target_leg=sum(leg_length(tbones,["calf_"+side,"foot_"+side]) for side in ("l","r"))
    ratio=target_leg/source_leg
    if len(src["buffers"])!=1 or src["buffers"][0]["uri"]!="AnimationLibrary_Godot_Standard.bin":raise ValueError("unexpected source buffer")
    data=(source.parent/src["buffers"][0]["uri"]).read_bytes()
    if len(data)!=src["buffers"][0]["byteLength"] or hashlib.sha256(data).hexdigest()!=p["source_buffer_sha256"]:raise ValueError("reviewed source buffer differs")
    source_index={v["index"]:k for k,v in s["bones"].items()};by_clip={x["name"]:x for x in src["animations"]}
    if len(by_clip)!=len(src["animations"]):raise ValueError("duplicate clips")
    output_data=bytearray();buffer_index=len(dst["buffers"]);clips=[];evidence=[]
    for role,clip_name in p["clips"].items():
        clip=by_clip[clip_name];out={"name":role,"channels":[],"samplers":[]};seen=set();discard={};pelvis_count=0;pelvis_range=[]
        for c in clip["channels"]:
            target_info=c["target"];name=source_index[target_info["node"]];kind=target_info["path"]
            if kind=="translation" and name=="DEF-hips":
                if pelvis_count:raise ValueError("duplicate pelvis channel")
                sampler=clip["samplers"][c["sampler"]];interpolation=sampler.get("interpolation","LINEAR")
                if interpolation not in ("STEP","LINEAR"):raise ValueError("unsupported pelvis interpolation")
                times=samples(src,data,sampler["input"],"SCALAR");values=samples(src,data,sampler["output"],"VEC3")
                if len(times)!=len(values) or times[0][0]<0 or any(x[0]>=y[0] for x,y in zip(times,times[1:])):raise ValueError("invalid pelvis timestamps")
                converted=pelvis_translation(values,sbones[name]["translation"],tbones["pelvis"]["translation"],ratio)
                out["samplers"].append({"input":append(dst,output_data,buffer_index,times,"SCALAR"),"output":append(dst,output_data,buffer_index,converted,"VEC3"),"interpolation":interpolation})
                out["channels"].append({"sampler":len(out["samplers"])-1,"target":{"node":tbones["pelvis"]["index"],"path":"translation"}})
                pelvis_count=1
                pelvis_range=[[min(row[i] for row in converted),max(row[i] for row in converted)] for i in range(3)]
                continue
            if kind!="rotation" or name=="root":
                key="root_"+kind if name=="root" else kind;discard[key]=discard.get(key,0)+1;continue
            if name in seen:raise ValueError("duplicate rotation channel")
            seen.add(name);a=s["bones"][name];b=t["bones"][mapping[name]];sampler=clip["samplers"][c["sampler"]];interpolation=sampler.get("interpolation","LINEAR")
            if interpolation not in ("STEP","LINEAR"):raise ValueError("unsupported interpolation")
            times=samples(src,data,sampler["input"],"SCALAR");rots=samples(src,data,sampler["output"],"VEC4")
            if len(times)!=len(rots) or times[0][0]<0 or any(x[0]>=y[0] for x,y in zip(times,times[1:])):raise ValueError("invalid timestamps")
            if any(abs(sum(v*v for v in q)-1)>1e-3 for q in rots):raise ValueError("nonunit source rotation")
            converted=continuity([convert_rotation(q,a["local_rest"],a["global_rest"],b["local_rest"],b["global_rest"]) for q in rots])
            out["samplers"].append({"input":append(dst,output_data,buffer_index,times,"SCALAR"),"output":append(dst,output_data,buffer_index,converted,"VEC4"),"interpolation":interpolation})
            out["channels"].append({"sampler":len(out["samplers"])-1,"target":{"node":b["index"],"path":"rotation"}})
        if seen!=set(mapping)-{"root"}:raise ValueError("clip does not cover mapped nonroot joints")
        if pelvis_count!=1:raise ValueError("missing authored pelvis translation")
        clips.append(out);evidence.append({"role":role,"source_clip":clip_name,"rotation_channels":len(seen),"pelvis_translation_channels":pelvis_count,"pelvis_local_ranges_m":pelvis_range,"discarded_channels":discard})
    bin_path=output.with_suffix(".retarget.bin")
    if bin_path.exists():raise ValueError("output buffer already exists")
    dst["buffers"].append({"uri":bin_path.name,"byteLength":len(output_data)});dst["animations"]=clips
    bin_path.write_bytes(output_data);output.write_text(json.dumps(dst,separators=(",",":")))
    report.parent.mkdir(parents=True,exist_ok=True);report.write_text(json.dumps({"status":"diagnostic_candidate","approval":False,"source_sha256":p["source_sha256"],"target_sha256":target_hash,"mapped_joints":len(mapping),"unmapped_terminal_joints":extra,"clips":evidence,"output_sha256":hashlib.sha256(output.read_bytes()).hexdigest(),"animation_buffer_sha256":hashlib.sha256(output_data).hexdigest(),"leg_length_ratio":ratio,"limitations":"Rotation plus source-authored pelvis offset scaled by leg length; other translations, scale and root motion omitted. Ground contact and visual quality unverified."},indent=2))
    print(json.dumps({"mapped_joints":len(mapping),"target_terminal_joints":len(extra),"clips":evidence,"approval":False}))

if __name__=="__main__":
    p=argparse.ArgumentParser()
    for n in ("source","target","spec","output","report","provenance"):p.add_argument(n,type=Path)
    a=p.parse_args();transfer(a.source,a.target,a.spec,a.output,a.report,a.provenance)
