"""Normalize additional licensed living-room GLBs without touching the existing bedroom set."""
import bpy
import hashlib
import json
import math
import sys
from pathlib import Path
from mathutils import Matrix, Vector

sys.path.insert(0,str(Path(__file__).resolve().parent))
from source_verification import verify_bundle
sources,out=map(lambda p:Path(p).resolve(),sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=False)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.unit_settings.system="METRIC"
IDS=("sofa_03","modern_coffee_table_01")
manifest={asset:verify_bundle(sources/asset,asset,"model") for asset in IDS}

def bounds(objects):
    bpy.context.view_layer.update()
    pts=[o.matrix_world@Vector(p) for o in objects if o.type=="MESH" for p in o.bound_box]
    if not pts or not all(math.isfinite(x) for p in pts for x in p):
        raise ValueError("Nonfinite or empty asset bounds")
    return Vector(tuple(min(p[i] for p in pts) for i in range(3))),Vector(tuple(max(p[i] for p in pts) for i in range(3)))

def group_asset(asset_id,objects,provenance):
    lo,hi=bounds(objects)
    root=bpy.data.objects.new(asset_id,None); scene.collection.objects.link(root)
    roots=[o for o in objects if o.parent not in objects]
    for o in roots:
        world=o.matrix_world.copy(); o.parent=root; o.matrix_world=world
    root.location=Vector((-(lo.x+hi.x)/2,-(lo.y+hi.y)/2,-lo.z))
    lo,hi=bounds(objects); dims=hi-lo
    if min(dims)<.04 or max(dims)>4:
        raise ValueError(asset_id+" invalid native-scale dimensions "+str(dims))
    triangles=0
    for o in objects:
        if o.type=="MESH":
            o.data.calc_loop_triangles(); triangles+=len(o.data.loop_triangles)
    if not 0<triangles<=100000: raise ValueError(asset_id+" triangle budget")
    if abs(lo.z)>.002: raise ValueError("Grounding failed")
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects+[root]: o.select_set(True)
    bpy.context.view_layer.objects.active=root
    output=out/(asset_id+".glb")
    bpy.ops.export_scene.gltf(filepath=str(output),export_format="GLB",use_selection=True,export_animations=False)
    report={"id":asset_id,"status":"candidate","approval":False,"dimensions_m":list(dims),"triangles":triangles,"sha256":hashlib.sha256(output.read_bytes()).hexdigest(),"provenance":provenance,"uniform_scale":1.0}
    print("BEDROOM_ASSET",json.dumps({k:report[k] for k in ("id","dimensions_m","triangles","sha256")},sort_keys=True),flush=True)
    return root,dims,report


def imported(asset):
    old=set(scene.objects)
    m=manifest[asset]
    bpy.ops.import_scene.gltf(filepath=str(sources/asset/m["root"]))
    objs=[o for o in scene.objects if o not in old]
    for o in list(objs):
        if o.type in {"LIGHT","CAMERA"}:
            objs.remove(o); bpy.data.objects.remove(o,do_unlink=True)
    if not any(o.type=="MESH" for o in objs): raise ValueError(asset+" no mesh")
    # Canonical furniture orientation: the longer horizontal axis is X.
    # Rotate the entire imported hierarchy before centering/export; never scale it.
    lo,hi=bounds(objs)
    source_dims=hi-lo
    yaw=90 if source_dims.y>source_dims.x else 0
    if yaw:
        rotation=Matrix.Rotation(math.pi/2,4,"Z")
        for obj in objs:
            if obj.parent not in objs:
                obj.matrix_world=rotation@obj.matrix_world
        bpy.context.view_layer.update()
    root,dims,report=group_asset(asset,objs,m)
    expected=Vector((source_dims.y,source_dims.x,source_dims.z)) if yaw else source_dims
    if math.dist(tuple(dims),tuple(expected))>.002:
        raise ValueError("Orientation normalization unexpectedly changed dimensions")
    report["source_dimensions_m"]=list(source_dims)
    report["normalized_yaw_deg"]=yaw
    print("V2_INTERIOR_ORIENTATION",asset,yaw,list(dims),flush=True)
    return root,dims,report


rows=[]
for asset in IDS:
    root,dims,report=imported(asset)
    # Validate canonical dimensions without stretching or automatic fitting.
    if asset=="sofa_03":
        if not 2.2<=dims.x<=2.75 or not .45<=dims.y<=1.15 or not .6<=dims.z<=1.6:
            raise ValueError("Sofa dimensions outside placement allowance: "+str(dims))
    else:
        if not .8<=dims.x<=1.4 or not .35<=dims.y<=.8 or not .2<=dims.z<=.8:
            raise ValueError("Coffee table dimensions outside placement allowance: "+str(dims))
    rows.append(report)
(out/"interior_report.json").write_text(json.dumps({"schema":1,"approval":False,"status":"candidate","assets":rows},indent=2)+"\n")
print("V2_INTERIOR_ASSET_CANDIDATES count=2 approval=false")
