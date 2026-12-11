"""Headless GLB inspection and orthographic previews, without denoising."""
import bpy, sys, json, hashlib, math
from pathlib import Path
from mathutils import Vector
source,out=map(lambda p:Path(p).resolve(),sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(source))
meshes=[o for o in bpy.context.scene.objects if o.type=="MESH"]
if not meshes: raise ValueError("no meshes")
points=[o.matrix_world@Vector(c) for o in meshes for c in o.bound_box]
lo=Vector([min(p[i] for p in points) for i in range(3)])
hi=Vector([max(p[i] for p in points) for i in range(3)])
center=(lo+hi)/2; span=max(hi-lo)
if not math.isfinite(span) or span<=0: raise ValueError("invalid bounds")
report={"status":"candidate","approval":False,"source_sha256":hashlib.sha256(source.read_bytes()).hexdigest(),"dimensions_m":list(hi-lo),"bounds_min":list(lo),"bounds_max":list(hi),"meshes":[{"name":o.name,"vertices":len(o.data.vertices),"polygons":len(o.data.polygons),"materials":[m.name for m in o.data.materials if m]} for o in meshes],"armatures":[o.name for o in bpy.context.scene.objects if o.type=="ARMATURE"],"animations":[a.name for a in bpy.data.actions],"textures":[i.name for i in bpy.data.images]}
bpy.ops.export_scene.gltf(filepath=str(out/"processed.glb"),export_format="GLB")
report["processed_sha256"]=hashlib.sha256((out/"processed.glb").read_bytes()).hexdigest()
(out/"inspection.json").write_text(json.dumps(report,indent=2))
scene=bpy.context.scene
scene.render.engine="CYCLES";scene.cycles.samples=16;scene.cycles.use_denoising=False
scene.render.resolution_x=512;scene.render.resolution_y=512;scene.render.resolution_percentage=100
scene.world=bpy.data.worlds.new("PreviewWorld");scene.world.use_nodes=True
scene.world.node_tree.nodes["Background"].inputs[0].default_value=(0.4,0.4,0.4,1)
bpy.ops.object.light_add(type="AREA",location=center+Vector((span,-span,span*2)))
light=bpy.context.object;light.data.energy=500*span**2;light.data.shape="DISK";light.data.size=span*2;light.rotation_euler=(center-light.location).to_track_quat("-Z","Y").to_euler()
bpy.ops.object.camera_add();camera=bpy.context.object;camera.data.type="ORTHO";camera.data.ortho_scale=span*2.2;scene.camera=camera
for name,direction in [("top",Vector((0,0,1))),("angled",Vector((1,-1,1.5)))]:
    camera.location=center+direction.normalized()*span*4
    camera.rotation_euler=(center-camera.location).to_track_quat("-Z","Y").to_euler()
    scene.render.filepath=str(out/(name+".png"));bpy.ops.render.render(write_still=True)
