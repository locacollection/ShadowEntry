"""Generate independently authored parametric furniture, never import reference geometry."""
import bpy
import json
import math
import random
import hashlib
import sys
from pathlib import Path
args=sys.argv[sys.argv.index("--")+1:]
if len(args)!=2: raise SystemExit("usage: original_asset.py -- specification.json output-directory")
spec_path,out=map(Path,args)
out=out.resolve();out.mkdir(parents=True,exist_ok=True)
spec=json.loads(spec_path.read_text())
if spec.get("origin")!="independent-parametric" or spec.get("kind")!="desk": raise ValueError("unsupported specification")
if set(spec)!={"origin","kind","id","seed","width","depth","height","finish"}: raise ValueError("unexpected fields")
w,d,h=[float(spec[k]) for k in ("width","depth","height")]
if not (0.9<=w<=2.2 and 0.45<=d<=1.1 and 0.65<=h<=0.9): raise ValueError("desk dimensions out of range")
if spec["finish"] not in {"walnut","oak"}: raise ValueError("unknown finish")
rng=random.Random(spec["seed"])
bpy.ops.wm.read_factory_settings(use_empty=True)
def material(name,color,roughness,metal=0):
    m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True
    p=m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value=(*color,1)
    p.inputs["Roughness"].default_value=roughness
    p.inputs["Metallic"].default_value=metal
    return m
profile_path=Path(__file__).resolve().parents[1]/"assets/style/interior-v1.json"
profile=json.loads(profile_path.read_text())
def shared_material(key,name,variation=False):
    p=profile["materials"][key]
    color=tuple(x*rng.uniform(.98,1.02) for x in p["color"]) if variation else p["color"]
    return material(name,color,p["roughness"],p["metallic"])
wood=shared_material(spec["finish"],"Timber finish",True)
steel=shared_material("steel","Powder-coated steel")
rubber=shared_material("rubber","Rubber foot")
def part(name,location,dimensions,mat,bevel):
    bpy.ops.mesh.primitive_cube_add(size=1,location=location)
    o=bpy.context.object;o.name=name;o.dimensions=dimensions
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.data.materials.append(mat)
    b=o.modifiers.new("Manufactured edge radius","BEVEL");b.width=bevel;b.segments=3
    bpy.ops.object.modifier_apply(modifier=b.name)
    n=o.modifiers.new("Weighted normals","WEIGHTED_NORMAL")
    bpy.ops.object.modifier_apply(modifier=n.name)
    return o
top=.032;foot=.012;leg=.045;lh=h-top-foot
part("Desktop",(0,0,h-top/2),(w,d,top),wood,.004)
for x in (-w/2+.075,w/2-.075):
    for y in (-d/2+.075,d/2-.075):
        part("Steel leg",(x,y,foot+lh/2),(leg,leg,lh),steel,.003)
        part("Rubber pad",(x,y,foot/2),(leg+.005,leg+.005,foot),rubber,.002)
for y in (-d/2+.075,d/2-.075):
    part("Long support rail",(0,y,h-top-.045),(w-.15,.025,.06),steel,.002)
for x in (-w/2+.075,w/2-.075):
    part("Side support rail",(x,0,h-top-.045),(.025,d-.15,.06),steel,.002)
bpy.ops.export_scene.gltf(filepath=str(out/"original.glb"),export_format="GLB")
triangles=sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in bpy.context.scene.objects if o.type=="MESH")
if triangles>12000: raise ValueError("triangle budget exceeded")
report={"id":spec["id"],"status":"candidate","approval":False,"origin":"independent-parametric","external_geometry":[],"external_textures":[],"license_review":"pending","specification_sha256":hashlib.sha256(spec_path.read_bytes()).hexdigest(),"generator_sha256":hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),"sha256":hashlib.sha256((out/"original.glb").read_bytes()).hexdigest(),"dimensions_m":[w,d,h],"triangles":triangles,"collision_hint":{"type":"box","size_m":[w,d,h],"center_m":[0,0,h/2],"note":"coarse placeholder; not approved for gameplay"},"style_profile":profile["id"],"style_profile_sha256":hashlib.sha256(profile_path.read_bytes()).hexdigest(),"material_note":"solid PBR material parameters; realistic surface texture stage remains pending"}
(out/"provenance.json").write_text(json.dumps(report,indent=2))
