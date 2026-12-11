"""Shared lighting and scale review of mixed-source candidates."""
import bpy,json,sys,math,hashlib
from pathlib import Path
from mathutils import Vector
args=[Path(s).resolve() for s in sys.argv[sys.argv.index("--")+1:]]
profile_path,root,out=args[:3]
pbr_root=args[3] if len(args)==4 else None
if len(args) not in (3,4):raise ValueError("invalid arguments")
if pbr_root:
    sys.path.insert(0,str(Path(__file__).resolve().parent))
    from pbr_blender import load_material,meter_uv
p=json.loads(profile_path.read_text()); v=p["preview"]; out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
def material(key):
    s=p["materials"][key];m=bpy.data.materials.new(key);m.use_nodes=True
    n=m.node_tree.nodes.get("Principled BSDF");n.inputs["Base Color"].default_value=(*s["color"],1);n.inputs["Roughness"].default_value=s["roughness"];n.inputs["Metallic"].default_value=s["metallic"];return m
def block(name,loc,dim,mat):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc);o=bpy.context.object;o.name=name;o.dimensions=dim;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(mat);return o
w,d,h=v["room_m"];floor=material("floor");wall=material("plaster")
material_records={}
if pbr_root:
    floor,material_records["floor"]=load_material(pbr_root,"floor")
    wall,material_records["plaster"]=load_material(pbr_root,"plaster")
surfaces=[(block("Floor",(0,0,-.06),(w,d,.12),floor),"floor"),(block("Rear wall",(0,d/2,h/2),(w,.12,h),wall),"plaster"),(block("Left wall",(-w/2,0,h/2),(.12,d,h),wall),"plaster")]
if pbr_root:
    for obj,slot in surfaces:meter_uv(obj,material_records[slot])
    bpy.ops.export_scene.gltf(filepath=str(out/"architecture.glb"),export_format="GLB")
records=[]
for name,source,xy in [("walnut desk",root/"original-assets/desk-walnut/original.glb",(-1.2,.8)),("oak desk",root/"original-assets/desk-oak/original.glb",(1.1,.8)),("licensed chair",root/"furniture/processed.glb",(-1.2,-.8))]:
    before=set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(source))
    objects=set(bpy.context.scene.objects)-before
    meshes=[o for o in objects if o.type=="MESH"]
    bpy.context.view_layer.update()
    points=[o.matrix_world@Vector(c) for o in meshes for c in o.bound_box]
    if not points: raise ValueError("missing geometry")
    lo=Vector([min(c[i] for c in points) for i in range(3)]);hi=Vector([max(c[i] for c in points) for i in range(3)])
    if any(not math.isfinite(x) or x<=0 for x in hi-lo): raise ValueError("invalid bounds")
    delta=Vector((xy[0]-(lo.x+hi.x)/2,xy[1]-(lo.y+hi.y)/2,-lo.z))
    for o in objects:
        if o.parent not in objects: o.location+=delta
    records.append({"name":name,"dimensions_m":list(hi-lo),"sha256":hashlib.sha256(source.read_bytes()).hexdigest(),"scale_changed":False,"material_changed":False})
scene=bpy.context.scene;scene.render.engine="CYCLES";scene.cycles.samples=24;scene.cycles.use_denoising=False
scene.render.resolution_x,scene.render.resolution_y=v["resolution"];scene.render.resolution_percentage=100
scene.view_settings.view_transform=v["view_transform"];scene.view_settings.exposure=v["exposure"]
scene.world=bpy.data.worlds.new("Shared interior");scene.world.use_nodes=True
scene.world.node_tree.nodes["Background"].inputs[0].default_value=(.7,.7,.7,1)
scene.world.node_tree.nodes["Background"].inputs[1].default_value=v["world_strength"]
bpy.ops.object.light_add(type="AREA",location=(0,-1,3.6));light=bpy.context.object;light.data.energy=v["light_energy"];light.data.size=v["light_size"];light.rotation_euler=(Vector((0,0,0))-light.location).to_track_quat("-Z","Y").to_euler()
bpy.ops.object.camera_add();camera=bpy.context.object;camera.data.type="ORTHO";camera.data.ortho_scale=v["ortho_scale"];scene.camera=camera
center=Vector((0,0,.6))
for name,direction in [("game-angle",Vector((3,-5,10))),("top",Vector((0,0,1)))]:
    camera.location=center+direction.normalized()*10;camera.rotation_euler=(center-camera.location).to_track_quat("-Z","Y").to_euler();scene.render.filepath=str(out/(name+".png"));bpy.ops.render.render(write_still=True)
(out/"review.json").write_text(json.dumps({"profile":p["id"],"profile_sha256":hashlib.sha256(profile_path.read_bytes()).hexdigest(),"candidates":records,"pbr_materials":material_records,"required_review":p["review"]["required"],"visual_approval":False,"device_approval":False,"status":"pending_review"},indent=2))
