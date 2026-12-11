"""Create independent static LOD candidates; reject unsupported rigs and shape keys."""
import bpy,sys,json,hashlib,math
from pathlib import Path
from mathutils import Vector
source,profile,out=map(lambda p:Path(p).resolve(),sys.argv[sys.argv.index("--")+1:])
p=json.loads(profile.read_text());cfg=p["static_prop"];out.mkdir(parents=True,exist_ok=True)
def load():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source))
    bpy.context.view_layer.update()
    meshes=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    if not meshes or any(o.type=="ARMATURE" for o in bpy.context.scene.objects) or any(o.data.shape_keys or any(m.type=="ARMATURE" for m in o.modifiers) for o in meshes) or bpy.data.actions:raise ValueError("static unrigged mesh required")
    return meshes
def stats(meshes):
    bpy.context.view_layer.update()
    points=[o.matrix_world@Vector(c) for o in meshes for c in o.bound_box]
    lo=[min(v[i] for v in points) for i in range(3)];hi=[max(v[i] for v in points) for i in range(3)]
    if not all(math.isfinite(v) for v in lo+hi):raise ValueError("invalid bounds")
    tris=sum(sum(len(poly.vertices)-2 for poly in o.data.polygons) for o in meshes)
    return {"triangles":tris,"bounds_min":lo,"bounds_max":hi,"material_slots":sum(len(o.data.materials) for o in meshes),"uv_meshes":sum(bool(o.data.uv_layers) for o in meshes),"meshes":len(meshes)}
baseline=stats(load())
if not 0<baseline["triangles"]<=cfg["max_lod0_triangles"]:raise ValueError("LOD0 exceeds provisional static budget")
span=max(b-a for a,b in zip(baseline["bounds_min"],baseline["bounds_max"]))
if span<=0:raise ValueError("invalid span")
records=[]
for i,ratio in enumerate(cfg["lod_ratios"]):
    meshes=load()
    if i:
        for o in meshes:
            count=sum(len(poly.vertices)-2 for poly in o.data.polygons)
            if count<cfg["minimum_mesh_triangles"]:continue
            bpy.context.view_layer.objects.active=o
            mod=o.modifiers.new("LOD candidate simplification","DECIMATE");mod.decimate_type="COLLAPSE";mod.ratio=ratio;mod.use_collapse_triangulate=True
            bpy.ops.object.modifier_apply(modifier=mod.name)
    report=stats(meshes)
    if report["triangles"]>baseline["triangles"] or report["material_slots"]!=baseline["material_slots"] or report["uv_meshes"]!=baseline["uv_meshes"]:raise ValueError("LOD structure regression")
    drift=max(abs(a-b) for k in ("bounds_min","bounds_max") for a,b in zip(report[k],baseline[k]))/span
    if drift>cfg["max_bounds_drift_ratio"]:raise ValueError("LOD bounds drift")
    dest=out/("lod"+str(i)+".glb")
    bpy.ops.export_scene.gltf(filepath=str(dest),export_format="GLB")
    report.update({"level":i,"requested_ratio":ratio,"actual_ratio":report["triangles"]/baseline["triangles"],"bounds_drift_ratio":drift,"file":dest.name,"sha256":hashlib.sha256(dest.read_bytes()).hexdigest(),"file_bytes":dest.stat().st_size})
    records.append(report)
if any(a["triangles"]<b["triangles"] for a,b in zip(records,records[1:])):raise ValueError("nonmonotonic LOD triangle counts")
(out/"lod-report.json").write_text(json.dumps({"profile":p["id"],"status":"candidate","approval":False,"source_sha256":hashlib.sha256(source.read_bytes()).hexdigest(),"levels":records,"review":"No proof of preserved UV appearance, silhouette or device FPS; compare before use."},indent=2))
