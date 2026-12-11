"""Inspect candidate skeleton, skin weights, and imported animation channels in Blender."""
import bpy,sys,json,hashlib,math,struct
from pathlib import Path
source,profile,out=map(lambda s:Path(s).resolve(),sys.argv[sys.argv.index("--")+1:])
p=json.loads(profile.read_text())
# Validate the source weight stream independently before Blender import.
raw=source.read_bytes()
magic,version,length=struct.unpack_from("<4sII",raw)
if magic!=b"glTF" or version!=2 or length!=len(raw):raise ValueError("invalid GLB header")
json_length=struct.unpack_from("<I",raw,12)[0]
doc=json.loads(raw[20:20+json_length])
binary=raw[28+json_length:]
def read_accessor(index,fmt,components):
    a=doc["accessors"][index];v=doc["bufferViews"][a["bufferView"]]
    step=v.get("byteStride",struct.calcsize("<"+fmt*components))
    offset=v.get("byteOffset",0)+a.get("byteOffset",0)
    return [struct.unpack_from("<"+fmt*components,binary,offset+i*step) for i in range(a["count"])]
source_vertices=0
for mesh in doc["meshes"]:
    for primitive in mesh["primitives"]:
        attrs=primitive["attributes"]
        weights=read_accessor(attrs["WEIGHTS_0"],"f",4)
        indices=read_accessor(attrs["JOINTS_0"],"H",4)
        if len(weights)!=len(indices):raise ValueError("source skin accessor count mismatch")
        for w,j in zip(weights,indices):
            if not all(math.isfinite(x) and x>=0 for x in w) or abs(sum(w)-1)>0.001 or any(i>=len(doc["skins"][0]["joints"]) for i in j):raise ValueError("invalid source skin weights or joints")
        source_vertices+=len(weights)
print("Source GLB skin weights verified:",source_vertices,flush=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(source),merge_vertices=False)
rigs=[o for o in bpy.context.scene.objects if o.type=="ARMATURE"]
meshes=[o for o in bpy.context.scene.objects if o.type=="MESH"]
if len(rigs)!=1 or not meshes:raise ValueError("expected single skeleton and mesh")
rig=rigs[0];bones=set(b.name for b in rig.data.bones)
if not set(p["required_joints"]).issubset(bones):raise ValueError("required bones missing")
# Blender glTF importer creates custom bone display meshes, which are not
# part of the source skin. Exclude only objects referenced as custom shapes.
helpers={bone.custom_shape for bone in rig.pose.bones if bone.custom_shape is not None}
excluded=[o for o in meshes if o in helpers and not any(m.type=="ARMATURE" for m in o.modifiers)]
meshes=[o for o in meshes if o not in excluded]
if not meshes:raise ValueError("no source skin meshes after helper exclusion")
print("Excluded bone display helpers:",[o.name for o in excluded],flush=True)
weighted=0
invalid=[]
for mesh in meshes:
    if not any(m.type=="ARMATURE" and m.object==rig for m in mesh.modifiers):
        raise ValueError("unexpected non-skinned mesh: "+mesh.name)
    print("Imported mesh",mesh.name,"vertex groups",[g.name for g in mesh.vertex_groups],"modifiers",[m.type for m in mesh.modifiers],flush=True)
    for v in mesh.data.vertices:
        groups=[g.weight for g in v.groups if mesh.vertex_groups[g.group].name in bones and g.weight>0]
        if not groups or len(groups)>4 or abs(sum(groups)-1)>0.001:
            invalid.append({"mesh":mesh.name,"vertex":v.index,"groups":[{"name":mesh.vertex_groups[g.group].name,"weight":g.weight} for g in v.groups]})
        else:weighted+=1
if invalid:
    report={"status":"failed","source_vertices":source_vertices,"weighted_vertices":weighted,"invalid_count":len(invalid),"examples":invalid[:20],"bones":sorted(bones)}
    out.write_text(json.dumps(report,indent=2))
    print(json.dumps(report),flush=True)
    raise ValueError("invalid imported skin weights: "+str(len(invalid))+" vertices")
if weighted!=source_vertices:raise ValueError("source/import vertex count mismatch: "+str((source_vertices,weighted)))
actions=[a.name for a in bpy.data.actions]
if not all(any(name==a or a.startswith(name+".") or a.startswith(name+" ") or a.startswith(name+"_") for a in actions) for name in p["required_clips"]):raise ValueError("missing imported animations: "+str(actions))
out.write_text(json.dumps({"status":"candidate","approval":False,"source_sha256":hashlib.sha256(source.read_bytes()).hexdigest(),"bones":sorted(bones),"actions":actions,"weighted_vertices":weighted,"mesh_count":len(meshes),"excluded_bone_helpers":[o.name for o in excluded],"source_vertices":source_vertices},indent=2))
