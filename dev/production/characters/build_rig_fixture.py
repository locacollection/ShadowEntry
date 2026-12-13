"""Construct a technical skinned anatomy candidate from the pinned CC0 source.

No gameplay animation, costume, or production approval is generated.
"""
import bpy,hashlib,json,math,sys
from pathlib import Path
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
from source_audit import audit
source,out=map(Path,sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=False)
vertices,uv,faces,used,rig,weights,report=audit(source)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.unit_settings.system="METRIC"
ground=min(vertices[i][2] for i in used)
shift=Vector((0,0,-ground))
remap={old:new for new,old in enumerate(used)}
mesh=bpy.data.meshes.new("CC0_Anatomy")
mesh.from_pydata([Vector(vertices[i])+shift for i in used],[],[[remap[i] for i,_ in face] for face in faces])
mesh.update()
body=bpy.data.objects.new("TechnicalAnatomy",mesh);scene.collection.objects.link(body)
layer=mesh.uv_layers.new(name="SourceUV")
for polygon,face in zip(mesh.polygons,faces):
    polygon.use_smooth=True
    for loop,(_,index) in zip(polygon.loop_indices,face):
        layer.data[loop].uv=uv[index]
arm=bpy.data.armatures.new("SE_Humanoid")
obj=bpy.data.objects.new("SE_Humanoid",arm);scene.collection.objects.link(obj)
bpy.context.view_layer.objects.active=obj
obj.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
for name,data in rig.items():
    bone=arm.edit_bones.new(name)
    bone.head=Vector(data["head"]["default_position"])+shift
    bone.tail=Vector(data["tail"]["default_position"])+shift
    bone.roll=float(data["roll"])
for name,data in rig.items():
    if data["parent"]:
        arm.edit_bones[name].parent=arm.edit_bones[data["parent"]]
        # Preserve the source rest positions, do not snap or reshape bones.
bpy.ops.object.mode_set(mode="OBJECT")
groups={name:body.vertex_groups.new(name=name) for name in rig}
for index,entries in weights.items():
    for name,weight in entries:
        groups[name].add([remap[index]],weight,"REPLACE")
mod=body.modifiers.new("SourceSkin","ARMATURE");mod.object=obj
body.parent=obj
def sampled_positions():
    bpy.context.view_layer.update()
    ev=body.evaluated_get(bpy.context.evaluated_depsgraph_get())
    return [v.co.copy() for v in ev.data.vertices]
before=sampled_positions()
bone=obj.pose.bones["lowerarm_l"]
bone.rotation_mode="XYZ"
bone.rotation_euler.x=.25
after=sampled_positions()
moved=sum((a-b).length>.001 for a,b in zip(before,after))
if moved<50 or not all(math.isfinite(x) for p in after for x in p):
    raise ValueError("Skin deformation diagnostic failed")
bone.rotation_euler.x=0.0
restored=sampled_positions()
if max((a-b).length for a,b in zip(before,restored))>.0001:
    raise ValueError("Rest pose failed to restore")
bpy.ops.object.select_all(action="DESELECT")
obj.select_set(True);body.select_set(True)
bpy.context.view_layer.objects.active=obj
target=out/"anatomy_fixture.glb"
bpy.ops.export_scene.gltf(filepath=str(target),export_format="GLB",use_selection=True,export_animations=False)
report.update({"sha256":hashlib.sha256(target.read_bytes()).hexdigest(),"deformation_vertices":moved,"ground_m":0.0,"animations":[],"costume":False,"device_approval":False})
(out/"rig_report.json").write_text(json.dumps(report,indent=2)+"\n")
print("V2_HUMANOID_FIXTURE",json.dumps(report,sort_keys=True))
