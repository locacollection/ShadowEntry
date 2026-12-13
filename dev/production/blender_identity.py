"""Blender worker: immutable input, explicit style roles, one uniform root transform."""
import bpy
import hashlib
import json
import math
import sys
from pathlib import Path
from mathutils import Matrix, Vector

source,stage=map(Path,sys.argv[sys.argv.index("--")+1:])
spec=json.loads((stage/"spec.json").read_text())
family=json.loads((stage/"family.json").read_text())
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(source))
scene=bpy.context.scene
for obj in list(scene.objects):
    if obj.type in {"LIGHT","CAMERA"}:
        bpy.data.objects.remove(obj,do_unlink=True)
meshes=[o for o in scene.objects if o.type=="MESH"]
rigs=[o for o in scene.objects if o.type=="ARMATURE"]
if not meshes: raise ValueError("no meshes")
# Ground the rest pose, not an arbitrary animated frame; restore pose mode before export.
for rig in rigs: rig.data.pose_position="REST"
def bounds():
    bpy.context.view_layer.update()
    dg=bpy.context.evaluated_depsgraph_get()
    pts=[]
    for o in meshes:
        ev=o.evaluated_get(dg)
        pts.extend(ev.matrix_world@Vector(c) for c in ev.bound_box)
    if not pts or not all(math.isfinite(v) for p in pts for v in p): raise ValueError("invalid mesh bounds")
    return Vector(tuple(min(p[i] for p in pts) for i in range(3))),Vector(tuple(max(p[i] for p in pts) for i in range(3)))
root=bpy.data.objects.new("SE_AssetRoot",None); scene.collection.objects.link(root)
for obj in list(scene.objects):
    if obj!=root and obj.parent is None:
        world=obj.matrix_world.copy(); obj.parent=root; obj.matrix_world=world
root.rotation_euler.z=math.radians(spec.get("yaw_deg",0))
root.scale=(spec.get("unit_scale",1),)*3
lo,hi=bounds(); dim=hi-lo
if min(dim)<=0: raise ValueError("degenerate bounds")
if spec.get("allow_uniform_fit",False):
    ratios=[spec["dimensions_m"][i]/dim[i] for i in range(3)]
    factor=sorted(ratios)[1]
    if not .85<=factor<=1.15: raise ValueError("uniform fit exceeds 15 percent budget")
    root.scale*=factor
    lo,hi=bounds()
if spec["pivot"]=="ground_center":
    root.location-=Vector(((lo.x+hi.x)/2,(lo.y+hi.y)/2,lo.z))
lo,hi=bounds(); dim=hi-lo
for value,expected in zip(dim,spec["dimensions_m"]):
    if abs(value-expected)>expected*spec.get("dimension_tolerance",.08)+.0001: raise ValueError("physical scale mismatch")
# Map exact materials, preserve linked photographic maps. No global recolor.
materials={m.name:m for o in meshes for m in o.data.materials if m}
if set(materials)!=set(spec["material_roles"]): raise ValueError("material role mapping differs from imported mesh")
palette=family["palettes"][spec["palette"]]
material_report={}
for name,material in materials.items():
    role=spec["material_roles"][name]; limits=family["roles"][role]
    if not material.use_nodes or not material.node_tree: raise ValueError("missing PBR graph")
    nodes=[n for n in material.node_tree.nodes if n.type=="BSDF_PRINCIPLED"]
    if len(nodes)!=1: raise ValueError("ambiguous PBR graph")
    node=nodes[0]; row={"role":role,"linked_maps":[],"adjustments":{}}
    for key in ("roughness","metallic"):
        socket=node.inputs[key.capitalize()]
        if socket.is_linked:
            row["linked_maps"].append(key)
        else:
            a,b=limits[key]; old=float(socket.default_value); new=max(a,min(b,old))
            socket.default_value=new; row["adjustments"][key]=[old,new]
    color=node.inputs["Base Color"]
    if color.is_linked: row["linked_maps"].append("albedo")
    if node.inputs["Normal"].is_linked: row["linked_maps"].append("normal")
    if role in palette:
        if color.is_linked: raise ValueError("textured palette variant needs authored texture: "+name)
        alpha=color.default_value[3]; color.default_value=(*palette[role],alpha)
        row["adjustments"]["palette"]=palette[role]
    material_report[name]=row
triangles=0
for obj in meshes:
    obj.data.calc_loop_triangles(); triangles+=len(obj.data.loop_triangles)
images=[i for i in bpy.data.images if i.users>0 and i.source in {"FILE","PACKED","GENERATED"} and i.name not in {"Render Result","Viewer Node"}]
sizes=[tuple(i.size) for i in images]
pixels=sum(w*h for w,h in sizes); edge=max((max(w,h) for w,h in sizes),default=0)
if triangles>family["limits"]["triangles"] or pixels>family["limits"]["texture_pixels"] or edge>family["limits"]["texture_edge"]: raise ValueError("asset budget exceeded")
report={"blender_version":bpy.app.version_string,"source_sha256":hashlib.sha256(source.read_bytes()).hexdigest(),"dimensions_m":list(dim),"bounds_min":list(lo),"bounds_max":list(hi),"triangles":triangles,"texture_pixels":pixels,"max_texture_edge":edge,"materials":material_report,"palette":spec["palette"],"root_scale":list(root.scale),"armatures":[r.name for r in rigs],"actions":[a.name for a in bpy.data.actions],"status":"candidate"}
for rig in rigs: rig.data.pose_position="POSE"
bpy.context.view_layer.update()
bpy.ops.export_scene.gltf(filepath=str(stage/"model.glb"),export_format="GLB",export_animations=True)
# Preview lights and cameras are created after export, never shipped.
scene.render.engine="CYCLES"; scene.cycles.samples=12; scene.cycles.use_denoising=False
scene.render.resolution_x=384; scene.render.resolution_y=384; scene.render.resolution_percentage=100
scene.render.image_settings.file_format="PNG"
scene.world=bpy.data.worlds.new("Studio"); scene.world.use_nodes=True
scene.world.node_tree.nodes["Background"].inputs[0].default_value=(.35,.35,.35,1)
center=(lo+hi)/2; span=max(dim)
for name,direction,power in [("Key",(1,-1,2),500),("Fill",(-1,1,1.3),180)]:
    bpy.ops.object.light_add(type="AREA",location=center+Vector(direction).normalized()*span*3)
    light=bpy.context.object; light.name=name; light.data.energy=power*span**2; light.data.size=span*2
    light.rotation_euler=(center-light.location).to_track_quat("-Z","Y").to_euler()
bpy.ops.object.camera_add(); camera=bpy.context.object; camera.data.type="ORTHO"; camera.data.ortho_scale=span*1.9; scene.camera=camera
for name,direction in [("top",(0,0,1)),("angled",(1,-1,1.5))]:
    camera.location=center+Vector(direction).normalized()*span*4
    camera.rotation_euler=(center-camera.location).to_track_quat("-Z","Y").to_euler()
    scene.render.filepath=str(stage/(name+".png")); bpy.ops.render.render(write_still=True)
(stage/"inspection.json").write_text(json.dumps(report,indent=2,allow_nan=False)+"\n")
