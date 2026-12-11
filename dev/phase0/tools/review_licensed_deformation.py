"""Generate consistent neutral-light character pose evidence using real licensed animation.
Run with Blender 4.5.3; never approve assets automatically.
"""
import bpy,sys,json,math
from pathlib import Path
from mathutils import Vector

ROLES=("idle","walk_forward","jog_forward","crouch_idle","crouch_forward")
model,out=map(Path,sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(model.resolve()))
rigs=[o for o in bpy.context.scene.objects if o.type=="ARMATURE"]
if len(rigs)!=1:raise ValueError("expected one imported armature")
rig=rigs[0];ad=rig.animation_data
if ad is None:raise ValueError("no animation data")
meshes=[o for o in bpy.context.scene.objects if o.type=="MESH" and any(m.type=="ARMATURE" and m.object==rig for m in o.modifiers)]
if not meshes:raise ValueError("no rigged meshes")
# Prefer importer NLA association, including the actual Blender 4.5 action slot.
choices={}
for track in ad.nla_tracks:
    for strip in track.strips:
        for role in ROLES:
            if track.name==role or strip.action.name==role:
                pair=(strip.action,strip.action_slot)
                if role in choices and choices[role]!=pair:raise ValueError("ambiguous action: "+role)
                choices[role]=pair
for role in ROLES:
    if role not in choices:
        action=bpy.data.actions.get(role)
        if action and len(action.slots)==1:choices[role]=(action,action.slots[0])
if set(choices)!=set(ROLES):raise ValueError("missing clips; actions="+str([a.name for a in bpy.data.actions])+" tracks="+str([t.name for t in ad.nla_tracks]))
for track in ad.nla_tracks:track.mute=True
ad.action=None
for bone in rig.pose.bones:bone.matrix_basis.identity()
bpy.context.view_layer.update()
def evaluated():
    deps=bpy.context.evaluated_depsgraph_get()
    result={}
    for obj in meshes:
        eo=obj.evaluated_get(deps);mesh=eo.to_mesh()
        try:
            points=[eo.matrix_world@v.co for v in mesh.vertices]
            if not points or not all(math.isfinite(v) for p in points for v in p):raise ValueError("nonfinite evaluated mesh")
            result[obj.name]=points
        finally:eo.to_mesh_clear()
    return result
rest=evaluated()
allpoints=[p for points in rest.values() for p in points]
lo=Vector(tuple(min(p[i] for p in allpoints) for i in range(3)))
hi=Vector(tuple(max(p[i] for p in allpoints) for i in range(3)))
center=(lo+hi)/2;height=hi.z-lo.z
if not 1.35<=height<=2.25:raise ValueError(f"full-body human height required, measured {height:.6f} m")
scene=bpy.context.scene
scene.render.engine="CYCLES";scene.cycles.device="CPU";scene.cycles.samples=8
scene.cycles.use_denoising=False
scene.render.resolution_x=384;scene.render.resolution_y=384;scene.render.resolution_percentage=100
scene.render.image_settings.file_format="PNG"
scene.world=bpy.data.worlds.new("Neutral studio");scene.world.use_nodes=True
scene.world.node_tree.nodes["Background"].inputs[0].default_value=(0.15,0.15,0.15,1)
scene.world.node_tree.nodes["Background"].inputs[1].default_value=0.7
def aim(obj,point):obj.rotation_euler=(point-obj.location).to_track_quat("-Z","Y").to_euler()
camera_data=bpy.data.cameras.new("Review camera");camera=bpy.data.objects.new("Review camera",camera_data);scene.collection.objects.link(camera);scene.camera=camera
camera.data.type="ORTHO";camera.data.ortho_scale=max(hi.x-lo.x,hi.y-lo.y,height)*1.55
for name,offset,power in [("Key",(2,-3,4),500),("Fill",(-3,1,2),250)]:
    data=bpy.data.lights.new(name,"AREA");light=bpy.data.objects.new(name,data);scene.collection.objects.link(light);light.location=center+Vector(offset)*height;data.energy=power*height*height;data.shape="DISK";data.size=height*2;aim(light,center)
def render(name,offset):
    camera.location=center+Vector(offset)*height;aim(camera,center)
    scene.render.filepath=str((out/name).resolve());bpy.ops.render.render(write_still=True)
render("rest-oblique.png",(2,-3,3))
reports=[]
for role in ROLES:
    action,slot=choices[role]
    ad.action=None
    for bone in rig.pose.bones:bone.matrix_basis.identity()
    ad.action=action;ad.action_slot=slot
    start,end=map(float,action.frame_range)
    if end<=start:raise ValueError("empty action "+role)
    rows=[]
    for index,fraction in enumerate((0.0,0.25,0.5,0.75,1.0)):
        frame=start+(end-start)*fraction
        scene.frame_set(int(math.floor(frame)),subframe=frame-math.floor(frame))
        bpy.context.view_layer.update()
        posed=evaluated()
        if set(posed)!=set(rest):raise ValueError("mesh set changed")
        points_all=[p for points in posed.values() for p in points]
        posed_height=max(p.z for p in points_all)-min(p.z for p in points_all)
        # A crouch naturally reduces the bounding height; translation affects ground clearance, not height extent.
        min_ratio=0.50 if role.startswith("crouch") else 0.65
        if not min_ratio*height<=posed_height<=1.25*height:raise ValueError(f"implausible posed height {role}: {posed_height:.6f} m")
        ground_offset=min(p.z for p in points_all)-lo.z
        moved=0.0;max_displacement=0.0;count=0
        for name,points in posed.items():
            if len(points)!=len(rest[name]):raise ValueError("evaluated vertex count changed")
            for p,q in zip(points,rest[name]):
                distance=(p-q).length;moved+=distance;max_displacement=max(max_displacement,distance);count+=1
        rows.append({"fraction":fraction,"frame":frame,"vertex_count":count,"posed_height_m":posed_height,"ground_offset_m":ground_offset,"mean_displacement_m":moved/count,"max_displacement_m":max_displacement})
        if index in (1,3):render(role+"-"+str(index)+"-oblique.png",(2,-3,3))
    if max(r["max_displacement_m"] for r in rows)<1e-5:raise ValueError("no mesh deformation "+role)
    reports.append({"role":role,"action":action.name,"samples":rows})
(out/"deformation-report.json").write_text(json.dumps({"approval":False,"visual_reviewed":False,"mesh_count":len(meshes),"rest_height_m":height,"clips":reports,"limitations":"Displacement and stable topology are diagnostic only. Ground offset reported for visual review, not a foot-locking assertion. Stance-specific height bounds are provisional. Fixed neutral camera, two frames per clip."},indent=2))
print(json.dumps({"mesh_count":len(meshes),"clips":len(reports),"rest_height_m":height,"approval":False}))
