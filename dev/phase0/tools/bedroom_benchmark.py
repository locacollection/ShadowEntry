"""Compose a source-grounded bedroom review using native-size artist models.
This is an offline art benchmark, not an approved runtime map.
"""
import bpy, hashlib, json, math, sys
from pathlib import Path
from mathutils import Vector, Matrix
sys.path.insert(0,str(Path(__file__).resolve().parent))
from pbr_blender import load_material,meter_uv

spec_path,source,pbr,game_root,out=map(lambda s:Path(s).resolve(),sys.argv[sys.argv.index("--")+1:])
spec=json.loads(spec_path.read_text());out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene;scene.unit_settings.system="METRIC"
room=spec["room"];w,d,h,t=(room[x] for x in ("width","depth","cutaway_height","wall_thickness"))
floor,material_record=load_material(pbr,"floor")

def mat(name,color,roughness):
    m=bpy.data.materials.new(name);m.use_nodes=True
    n=m.node_tree.nodes.get("Principled BSDF")
    n.inputs["Base Color"].default_value=(*color,1)
    n.inputs["Roughness"].default_value=roughness
    return m
wall=mat("Interior plaster",(0.53,0.50,0.46),0.85)
# Original room's actual licensed diffuse map; no invented wall roughness/normal maps.
plaster=game_root/"assets/environment/licensed/grey_plaster_03_diff_1k.jpg"
if not plaster.is_file():raise ValueError("original plaster source missing")
node=wall.node_tree.nodes.new("ShaderNodeTexImage")
node.image=bpy.data.images.load(str(plaster),check_existing=True)
wall.node_tree.links.new(node.outputs["Color"],wall.node_tree.nodes.get("Principled BSDF").inputs["Base Color"])
trim=mat("Painted trim",(0.61,0.57,0.50),0.72)
wood=mat("Door timber",(0.23,0.14,0.08),0.6)
glass=mat("Window glazing review proxy",(0.25,0.38,0.43),0.25)

def block(name,loc,dim,material,uv=None):
    if min(dim)<=0:raise ValueError("invalid architectural dimension")
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    o=bpy.context.object;o.name=name;o.dimensions=dim
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.data.materials.append(material)
    if uv:meter_uv(o,uv)
    return o
block("Floor",(0,0,-0.06),(w,d,0.12),floor,material_record)
uv={"tile_width_m":2,"tile_height_m":2}
for x,name in [(-w/2-t/2,"West"),(w/2+t/2,"East")]:
    opening=room.get("east_door") if name=="East" else None
    runs=[(-d/2,d/2)]
    if opening:
        a=opening["y"]-opening["width"]/2;b=opening["y"]+opening["width"]/2
        runs=[(-d/2,a),(b,d/2)]
        block("Connecting door review proxy",(x,(a+b)/2,h/2),(0.05,b-a,h),wood)
    for i,(a,b) in enumerate(runs):
        block(name+str(i),(x,(a+b)/2,h/2),(t,b-a,h),wall,uv)
        block(name+" baseboard"+str(i),(math.copysign(w/2-0.015,x),(a+b)/2,0.06),(0.03,b-a,0.12),trim)
if "rug" in room:
    rug=room["rug"]; rugmat=mat("Licensed carpet",(.35,.35,.35),.96)
    texture=rugmat.node_tree.nodes.new("ShaderNodeTexImage")
    texture.image=bpy.data.images.load(str(game_root/"assets/environment/licensed/dirty_carpet_diff_1k.jpg"),check_existing=True)
    rugmat.node_tree.links.new(texture.outputs["Color"],rugmat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"])
    block("Bedroom rug",(*rug["center"],.008),(*rug["size"],.016),rugmat,{"tile_width_m":1,"tile_height_m":1})
def split_wall(name,y,opening):
    x,gap=opening["x"],opening["width"]
    left,right=x-gap/2,x+gap/2
    for label,a,b in [("left",-w/2,left),("right",right,w/2)]:
        block(name+" "+label,((a+b)/2,y,h/2),(b-a,t,h),wall,uv)
        block(name+" "+label+" trim",((a+b)/2,y-math.copysign(t/2+0.015,y),0.06),(b-a,0.03,0.12),trim)
    for side in (left+0.035,right-0.035):
        block(name+" jamb",(side,y,h/2),(0.07,t+0.035,h),trim)
    return x,gap
x,gap=split_wall("South door",-d/2-t/2,room["door"])
block("Door leaf (closed review proxy)",(x,-d/2-t/2,h/2),(gap-0.14,0.05,h),wood)
x,gap=split_wall("North window",d/2+t/2,room["window"])
sill=room["window"]["sill"]
block("Window sill",(x,d/2+t/2,sill/2),(gap,t,sill),wall,uv)
block("Window ledge",(x,d/2+t/2,sill+0.025),(gap+0.08,t+0.08,0.05),trim)
block("Window pane (opaque review proxy)",(x,d/2+t/2,(h+sill)/2),(gap-0.14,0.025,h-sill),glass)
block("Window mullion",(x,d/2+t/2,(h+sill)/2),(0.045,0.07,h-sill),trim)
records=[];placed={};exports=[]

def bounds(objects):
    deps=bpy.context.evaluated_depsgraph_get()
    pts=[]
    triangles=0
    for o in objects:
        if o.type!="MESH":continue
        e=o.evaluated_get(deps);mesh=e.to_mesh()
        try:
            mesh.calc_loop_triangles();triangles+=len(mesh.loop_triangles)
            pts.extend(e.matrix_world@v.co for v in mesh.vertices)
        finally:e.to_mesh_clear()
    if not pts or not all(math.isfinite(v) for p in pts for v in p):raise ValueError("invalid mesh bounds")
    lo=Vector(tuple(min(p[i] for p in pts) for i in range(3)))
    hi=Vector(tuple(max(p[i] for p in pts) for i in range(3)))
    return lo,hi,triangles

def load_model(name,path,center,yaw=0,z=0,character=False):
    before=set(scene.objects);bpy.ops.import_scene.gltf(filepath=str(path))
    objects=set(scene.objects)-before
    roots=[o for o in objects if o.parent not in objects]
    if not roots:raise ValueError("empty model "+name)
    if spec.get("export_candidates") and not character:
        # Export actual artist geometry and textures from Blender before room yaw/translation.
        # Keep the original orientation and native scale; never export the review room as a prop.
        folder=out/"models";folder.mkdir(exist_ok=True)
        dest=folder/(name+".glb")
        material_audit=[]
        for material in sorted({m for o in objects if o.type=="MESH" for m in o.data.materials if m},key=lambda m:m.name):
            for node in material.node_tree.nodes if material.use_nodes else []:
                if node.type!="BSDF_PRINCIPLED":continue
                material_audit.append({"name":material.name,"inputs":{k:{"linked":node.inputs[k].is_linked,"value":float(node.inputs[k].default_value)} for k in ("Metallic","Roughness","Specular IOR Level")}})
        bpy.ops.object.select_all(action="DESELECT")
        for o in objects:o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=str(dest),export_format="GLB",use_selection=True)
        exports.append({"id":name,"file":"models/"+dest.name,"sha256":hashlib.sha256(dest.read_bytes()).hexdigest(),"source_sha256":hashlib.sha256(path.read_bytes()).hexdigest(),"materials":material_audit,"approval":False})
    pose="native import rest state"
    rig_actions=[]
    if character:
        for o in objects:
            if o.type!="ARMATURE":continue
            ad=o.animation_data
            if ad:
                candidates=[(strip.action,strip.action_slot) for track in ad.nla_tracks for strip in track.strips if strip.action and (strip.action.name.startswith("ready_idle") or track.name.startswith("ready_idle"))]
                for track in ad.nla_tracks:track.mute=True
                ad.action=None
                if candidates:
                    action,slot=sorted(candidates,key=lambda pair:pair[0].name)[0]
                    rig_actions.append((o,action,slot))
            for bone in o.pose.bones:bone.matrix_basis.identity()
    bpy.context.view_layer.update()
    pivot=bpy.data.objects.new(name,None);scene.collection.objects.link(pivot)
    for o in roots:
        world=o.matrix_world.copy();o.parent=pivot;o.matrix_world=world
    pivot.rotation_euler.z=math.radians(yaw)
    bpy.context.view_layer.update()
    lo,hi,tris=bounds(objects)
    native_size=hi-lo
    if min(native_size)<=0:raise ValueError("invalid dimensions "+name)
    factor=1.0
    rejected_pose=None
    if character:
        # The original game's LicensedCharacter.attach uses a uniform 1.80m
        # normalization before sampling idle. Do not fit individual posed axes.
        target=float(spec["character"]["target_height_m"])
        if not 0.5<=native_size.z<=4.0 or max(native_size)>5.0:
            raise ValueError("implausible source rest dimensions "+str(native_size))
        factor=target/native_size.z
        pivot.scale=(factor,factor,factor)
        bpy.context.view_layer.update()
        rest_lo,rest_hi,_=bounds(objects)
        if abs((rest_hi-rest_lo).z-target)>0.02:
            raise ValueError("rest normalization failed")
        for rig,action,slot in rig_actions:
            rig.animation_data.action=action
            if slot:rig.animation_data.action_slot=slot
            scene.frame_set(int(action.frame_range[0]))
            pose=action.name
        bpy.context.view_layer.update()
        lo,hi,tris=bounds(objects)
        size=hi-lo
        # If the animation has an incompatible scale or deformation, expose the
        # failure and render the calibrated rest mesh only, never resize the pose.
        if not 1.2<=size.z<=2.1 or max(size)>2.6:
            rejected_pose={"name":pose,"size_m":list(size),"reason":"posed dimensions outside calibrated human bounds"}
            for o in objects:
                if o.type!="ARMATURE":continue
                if o.animation_data:o.animation_data.action=None
                for bone in o.pose.bones:bone.matrix_basis.identity()
            pose="calibrated rest pose; animation rejected"
            bpy.context.view_layer.update()
            lo,hi,tris=bounds(objects)
        if not 1.2<=(hi-lo).z<=2.1 or max(hi-lo)>2.6:
            raise ValueError("calibrated character bounds invalid "+str(hi-lo))
    elif max(native_size)>4.0:
        raise ValueError("implausible model extent "+name)
    pivot.location=Vector((center[0]-(lo.x+hi.x)/2,center[1]-(lo.y+hi.y)/2,z-lo.z))
    bpy.context.view_layer.update()
    lo,hi,tris=bounds(objects)
    row={"id":name,"sha256":hashlib.sha256(path.read_bytes()).hexdigest(),"source_rest_size_m":list(native_size),"size_m":list(hi-lo),"bounds_min_m":list(lo),"bounds_max_m":list(hi),"triangles":tris,"native_scale_preserved":factor==1.0,"uniform_scale_factor":factor,"pose":pose,"rejected_pose":rejected_pose}
    records.append(row);placed[name]=(lo,hi)
    return row

for item in spec["models"]:
    bundle=source/item["id"]
    provenance=json.loads((bundle/"bundle.json").read_text())
    if provenance["approval"] or provenance["source"]!="https://polyhaven.com/a/"+item["asset"]:raise ValueError("unexpected candidate provenance")
    if "on" in item:
        lo,hi=placed[item["on"]];center=[(lo[i]+hi[i])/2+item["offset"][i] for i in range(2)];z=hi.z
    else:center=item["center"];z=0
    row=load_model(item["id"],bundle/provenance["root"],center,item["yaw"],z)
    row["source"]=provenance["source"]
    if "footprint" in item:
        row["target_footprint_m"]=item["footprint"]
        row["fits_footprint"]=all(row["size_m"][i]<=item["footprint"][i]+0.03 for i in range(2))
    row["within_room"]=all(row["bounds_min_m"][i]>=-extent/2-0.01 and row["bounds_max_m"][i]<=extent/2+0.01 for i,extent in enumerate((w,d)))
character=load_model("character",source/"character/soldier.glb",spec["character"]["center"],spec["character"]["yaw"],character=True)
character["source"]="Pinned existing game BAMEN character, see character-CREDITS.txt"
# Explicitly report overlaps; do not silently scale or move assets to make fit.
overlaps=[]
for i,a in enumerate(records):
    for b in records[i+1:]:
        if a["id"]=="clock" or b["id"]=="clock":continue
        if all(min(a["bounds_max_m"][k],b["bounds_max_m"][k])-max(a["bounds_min_m"][k],b["bounds_min_m"][k])>0.025 for k in (0,1)):
            overlaps.append([a["id"],b["id"]])

scene.render.engine="CYCLES";scene.cycles.device="CPU";scene.cycles.samples=24;scene.cycles.use_denoising=False
scene.render.resolution_x=960;scene.render.resolution_y=720;scene.render.resolution_percentage=100
scene.view_settings.view_transform="AgX";scene.world=bpy.data.worlds.new("Bedroom review");scene.world.use_nodes=True
scene.world.node_tree.nodes["Background"].inputs[0].default_value=(0.65,0.68,0.72,1)
scene.world.node_tree.nodes["Background"].inputs[1].default_value=spec["lighting"]["world_strength"]
def area(name,location,target,power,size,color):
    bpy.ops.object.light_add(type="AREA",location=location);o=bpy.context.object;o.name=name
    o.data.energy=power;o.data.size=size;o.data.color=color
    o.rotation_euler=(Vector(target)-o.location).to_track_quat("-Z","Y").to_euler()
area("Bedroom key",(0,-0.3,3),(0,0,0),spec["lighting"]["area_energy"],spec["lighting"]["area_size"],(1,0.91,0.81))
area("Window daylight",(0.125,2.5,2.3),(0,0,0.3),spec["lighting"].get("window_energy",180),spec["lighting"].get("window_size",1.5),(0.77,0.86,1))
bpy.ops.object.camera_add();cam=bpy.context.object;cam.data.type="ORTHO";scene.camera=cam
for v in spec["views"]:
    target=Vector((0,0,0.5))
    if v["name"]=="detail":target=Vector((-1,0,0.55))
    cam.location=target+Vector(v["direction"]).normalized()*12
    cam.rotation_euler=(target-cam.location).to_track_quat("-Z","Y").to_euler()
    cam.data.ortho_scale=v["scale"];scene.render.filepath=str(out/(v["name"]+".png"));bpy.ops.render.render(write_still=True)
report={"schema":1,"spec":spec["id"],"source_layout":spec["source"],"floor":material_record,"wall_texture_sha256":hashlib.sha256(plaster.read_bytes()).hexdigest(),"models":records,"overlaps":overlaps,"approval":False,"visual_reviewed":False,"device_reviewed":False,"limitations":["Offline Blender render, not Godot output","Cutaway door and window materials are authored proxies","Bed/cabinet footprint mismatches reported, not resolved","Character calibrated to original game 1.80m rest height; rejected poses are recorded; not final police art","No live game changes"]}
if spec.get("export_candidates"):
    report["exports"]=exports
    report["limitations"]=["Offline Blender scene with current furniture footprints and revised lighting; not pixel-identical Godot output","Original artist material maps retained; exports are unapproved candidates","Architectural opening and rug materials are review proxies","Character rest-pose fallback is diagnostic only","No live game changes"]
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(out/"bedroom-review.blend"))
(out/"review.json").write_text(json.dumps(report,indent=2))
print("BEDROOM_REVIEW_RENDERED",len(records),"overlaps",overlaps)
