"""Original rigid visual equipment, fitted to verified source-rest anatomy.

The equipment is fictional game art, not protective performance engineering.
No actual character costume/animation approval is produced here.
"""
import bpy,bmesh,hashlib,json,math,sys
from pathlib import Path
from mathutils import Vector
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent/"characters"))
sys.path.insert(0,str(HERE.parent/"bedroom"))
from source_audit import audit
from source_verification import verify_bundle
source,fabric,out=map(lambda x:Path(x).resolve(),sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=False)
contract=json.loads((HERE/"kit_contract.json").read_text())
vertices,uv,faces,used,rig,weights,anatomy=audit(source)
provenance=verify_bundle(fabric,"rough_linen","material")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.unit_settings.system="METRIC"
shift=Vector((0,0,-min(vertices[i][2] for i in used)))
body={i:Vector(vertices[i])+shift for i in used}
height=max(p.z for p in body.values())

# Build the exact source-rest skeleton to match the existing character sockets.
arm=bpy.data.armatures.new("ReferenceRig")
rig_obj=bpy.data.objects.new("ReferenceRig",arm)
scene.collection.objects.link(rig_obj)
bpy.context.view_layer.objects.active=rig_obj
rig_obj.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
for name,data in rig.items():
    bone=arm.edit_bones.new(name)
    bone.head=Vector(data["head"]["default_position"])+shift
    bone.tail=Vector(data["tail"]["default_position"])+shift
    bone.roll=float(data["roll"])
for name,data in rig.items():
    if data["parent"]: arm.edit_bones[name].parent=arm.edit_bones[data["parent"]]
bpy.ops.object.mode_set(mode="OBJECT")
sockets={}
for component,data in contract["components"].items():
    anchor=bpy.data.objects.new(data["socket"],None)
    scene.collection.objects.link(anchor)
    anchor.parent=rig_obj
    anchor.parent_type="BONE"
    anchor.parent_bone=data["bone"]
    anchor.matrix_parent_inverse.identity()
    anchor.location=(0,0,0)
    sockets[component]=anchor
bpy.context.view_layer.update()

materials={}
for role,record in contract["roles"].items():
    mat=bpy.data.materials.new("SE_"+role)
    mat.use_nodes=True
    mat.node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value=record["roughness"]
    mat.node_tree.nodes.get("Principled BSDF").inputs["Metallic"].default_value=record["metallic"]
    if role in ("fabric","webbing","shell"):
        nodes=mat.node_tree.nodes;links=mat.node_tree.links
        bs=nodes.get("Principled BSDF")
        for filename in ("roughness.jpg","normal_gl.jpg"):
            tex=nodes.new("ShaderNodeTexImage")
            tex.image=bpy.data.images.load(str(fabric/filename),check_existing=True)
            tex.image.colorspace_settings.name="Non-Color"
            if filename=="roughness.jpg":
                links.new(tex.outputs["Color"],bs.inputs["Roughness"])
            else:
                normal=nodes.new("ShaderNodeNormalMap")
                normal.inputs["Strength"].default_value=.45
                links.new(tex.outputs["Color"],normal.inputs["Color"])
                links.new(normal.outputs["Normal"],bs.inputs["Normal"])
    materials[role]=mat

def palette(name):
    for role,mat in materials.items():
        value=contract["palettes"][name].get(role,[.09,.095,.10])
        mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value=(*value,1)

def finish(obj,role,repeat=.18):
    obj.data.materials.append(materials[role])
    mesh=obj.data
    layer=mesh.uv_layers.active or mesh.uv_layers.new(name="SurfaceUV")
    for face in mesh.polygons:
        face.use_smooth=True
        axis=max(range(3),key=lambda i:abs(face.normal[i]))
        a,b=[i for i in range(3) if i!=axis]
        for loop in face.loop_indices:
            p=mesh.vertices[mesh.loops[loop].vertex_index].co
            layer.data[loop].uv=(p[a]/repeat,p[b]/repeat)
    return obj

def shape(name,verts,faces,role,bevel=0):
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces);mesh.update()
    bm=bmesh.new();bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(mesh);bm.free();mesh.update()
    obj=bpy.data.objects.new(name,mesh);scene.collection.objects.link(obj)
    if bevel:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True);bpy.context.view_layer.objects.active=obj
        mod=obj.modifiers.new("Rounded sewn edges","BEVEL");mod.width=bevel;mod.segments=3
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return finish(obj,role)

def box(name,loc,size,role,bevel):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    obj=bpy.context.object;obj.name=name;obj.dimensions=size
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    mod=obj.modifiers.new("Rounded seams","BEVEL");mod.width=bevel;mod.segments=3
    bpy.ops.object.modifier_apply(modifier=mod.name)
    weighted=obj.modifiers.new("Weighted normals","WEIGHTED_NORMAL")
    bpy.ops.object.modifier_apply(modifier=weighted.name)
    return finish(obj,role)

# Elliptical crown fitted to every upper head vertex; source coordinates never stretched.
base_z=height-.145
top_z=height+.030
scalp=[p for p in body.values() if p.z>=base_z]
if len(scalp)<100: raise ValueError("Missing scalp geometry")
cy=(min(p.y for p in scalp)+max(p.y for p in scalp))*.5
# Determine semi-axes from the enclosing dome equation, not a guessed head size.
def profile(z):
    return math.sqrt(max(1e-8,1-((z-base_z)/(top_z-base_z))**2))
rx=max(abs(p.x)/profile(p.z) for p in scalp)+.016
ry=max(abs(p.y-cy)/profile(p.z) for p in scalp)+.016
scale=max(math.sqrt((p.x/rx)**2+((p.y-cy)/ry)**2)/profile(p.z) for p in scalp)
rx*=max(1,scale*1.075);ry*=max(1,scale*1.075)
if not .07<rx<.17 or not .085<ry<.22: raise ValueError("Helmet fit outlier")
for p in scalp:
    if (p.x/(rx-.003))**2+((p.y-cy)/(ry-.003))**2>=profile(p.z)**2:
        raise ValueError("Helmet inner crown clearance failed")
segments=48;rings=14
verts=[];polys=[]
for row in range(rings):
    phi=(math.pi/2)*row/rings
    for i in range(segments):
        angle=2*math.pi*i/segments
        verts.append((rx*math.cos(phi)*math.cos(angle),cy+ry*math.cos(phi)*math.sin(angle),base_z+(top_z-base_z)*math.sin(phi)))
for row in range(rings-1):
    for i in range(segments):
        a=row*segments+i;b=row*segments+(i+1)%segments
        polys.append((a,b,b+segments,a+segments))
tip=len(verts);verts.append((0,cy,top_z))
for i in range(segments):
    polys.append(((rings-1)*segments+i,(rings-1)*segments+(i+1)%segments,tip))
helmet=shape("Crown",verts,polys,"shell")
bpy.ops.object.select_all(action="DESELECT");helmet.select_set(True);bpy.context.view_layer.objects.active=helmet
mod=helmet.modifiers.new("Visual shell thickness","SOLIDIFY");mod.thickness=.003;mod.offset=-1
bpy.ops.object.modifier_apply(modifier=mod.name)
# Closed rounded rim ring, on the exterior of the same crown.
rv=[];rf=[]
for i in range(segments):
    a=2*math.pi*i/segments
    for j in range(8):
        t=2*math.pi*j/8
        rv.append(((rx+.003+.003*math.cos(t))*math.cos(a),cy+(ry+.003+.003*math.cos(t))*math.sin(a),base_z+.003*math.sin(t)))
for i in range(segments):
    for j in range(8):
        rf.append((i*8+j,((i+1)%segments)*8+j,((i+1)%segments)*8+(j+1)%8,i*8+(j+1)%8))
rim=shape("CrownEdge",rv,rf,"webbing")
helmet_parts=[helmet,rim]
# Original fictional visual details. Fit to the already measured crown, with
# coherent subdued fabric and matte hardware instead of a bare glossy dome.
for side in (-1,1):
    helmet_parts.append(box("SideTrim_"+str(side),(side*(rx+.001),cy+.006,base_z+.030),(.018,.100,.039),"webbing",.007))
    helmet_parts.append(box("EarCover_"+str(side),(side*(rx-.012),cy+.017,base_z-.024),(.036,.065,.068),"fabric",.012))
    helmet_parts.append(box("SideBadge_"+str(side),(side*(rx+.012),cy+.020,base_z+.028),(.005,.027,.021),"hardware",.002))
helmet_parts.append(box("FrontIdentity",(0,cy-ry+.004,base_z+.047),(.069,.018,.037),"webbing",.005))
helmet_parts.append(box("RearFabricPanel",(0,cy+ry-.010,base_z+.044),(.074,.019,.050),"fabric",.006))

# Use weighted torso vertices, excluding arm/hand geometry, to fit a rigid visual carrier.
torso_bones={"pelvis","spine_01","spine_02","spine_03","clavicle_l","clavicle_r"}
bottom=height*.615;upper=height*.795
torso=[p for i,p in body.items() if bottom<=p.z<=upper and sum(w for n,w in weights[i] if n in torso_bones)>.75]
if len(torso)<150: raise ValueError("Insufficient torso fit data")
half=min(.22,max(abs(p.x) for p in torso)+.026)
front=min(p.y for p in torso)-.034
back=max(p.y for p in torso)+.034
if not .12<half<.23 or not .12<back-front<.36: raise ValueError("Torso fit outlier")
# Rounded outline includes tapered shoulder region and raised neckline.
outline=[(-half*.83,bottom),(half*.83,bottom),(half,bottom+.035),(half,upper-.075),(half*.70,upper-.01),(half*.44,upper),(-half*.44,upper),(-half*.70,upper-.01),(-half,upper-.075),(-half,bottom+.035)]
def panel(name,y,role):
    depth=.018
    points=[(x,y+s*depth*.5,z) for s in (-1,1) for x,z in outline]
    n=len(outline)
    faces=[tuple(range(n)),tuple(reversed(range(n,n*2)))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    return shape(name,points,faces,role,.004)
vest=[panel("FrontFabricPanel",front,"fabric"),panel("RearFabricPanel",back,"fabric")]
def ribbon(name,path,width,role):
    points=[]
    for y,z in path:
        points.extend([(-width*.5,y,z),(width*.5,y,z)])
    faces=[(i*2,i*2+1,i*2+3,i*2+2) for i in range(len(path)-1)]
    obj=shape(name,points,faces,role)
    bpy.ops.object.select_all(action="DESELECT");obj.select_set(True);bpy.context.view_layer.objects.active=obj
    mod=obj.modifiers.new("RibbonThickness","SOLIDIFY");mod.thickness=.006
    bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj
for side in (-1,1):
    strap=ribbon("ShoulderStrap_"+str(side),[(front,upper-.027),(front+.023,upper+.024),((front+back)*.5,upper+.036),(back-.02,upper+.024),(back,upper-.027)],.065,"webbing")
    strap.location.x=side*half*.63;vest.append(strap)
    for z in (bottom+.055,bottom+.105):
        vest.append(box("SideClosure",(side*(half+.004),(front+back)*.5,z),(.024,back-front,.034),"webbing",.005))
for i in (-1,0,1):
    x=i*half*.55
    z=bottom+.10
    vest.append(box("UtilityPocket",(x,front-.033,z),(half*.49,.055,.115),"fabric",.012))
    vest.append(box("PocketFlap",(x,front-.063,z+.043),(half*.50,.011,.037),"webbing",.004))
vest.append(box("IdentificationPanel",(0,front-.014,upper-.065),(.115,.008,.038),"webbing",.004))
# A layered soft outer carrier and rear fabric storage break up the flat slab
# silhouette. Parts remain rigid presentation meshes on the original socket.
vest.append(box("RearPaddedPanel",(0,back+.024,bottom+.12),(half*1.56,.066,.205),"fabric",.018))
vest.append(box("RearUpperIdentity",(0,back+.063,upper-.082),(.132,.009,.039),"webbing",.004))
for index in range(3):
    vest.append(box("RearStitchedBand_"+str(index),(0,back+.060,bottom+.061+index*.038),(half*1.34,.009,.019),"webbing",.003))
for side in (-1,1):
    vest.append(box("ShoulderPad_"+str(side),(side*half*.64,(front+back)*.5,upper+.030),(.073,(back-front)*.73,.027),"fabric",.010))
    vest.append(box("LowerSidePocket_"+str(side),(side*half*.87,back+.015,bottom+.061),(.069,.062,.103),"fabric",.010))
    vest.append(box("SidePocketFlap_"+str(side),(side*half*.87,back+.048,bottom+.091),(.070,.008,.029),"webbing",.003))
    vest.append(box("ShoulderFastener_"+str(side),(side*half*.63,front-.013,upper-.025),(.040,.018,.029),"hardware",.004))
parts={"helmet":helmet_parts,"vest":vest}

def geometry_metrics(objects):
    bpy.context.view_layer.update()
    points=[o.matrix_world@Vector(v) for o in objects for v in o.bound_box]
    lo=Vector(tuple(min(p[i] for p in points) for i in range(3)));hi=Vector(tuple(max(p[i] for p in points) for i in range(3)))
    count=0
    for o in objects:
        o.data.calc_loop_triangles();count+=len(o.data.loop_triangles)
    return list(hi-lo),count

def export_component(component,variant):
    objects=parts[component]
    bpy.context.view_layer.update()
    original={o:o.matrix_world.copy() for o in objects}
    anchor=sockets[component].matrix_world.copy()
    inverse=anchor.inverted()
    try:
        bpy.ops.object.select_all(action="DESELECT")
        for o in objects:
            o.matrix_world=inverse@original[o];o.select_set(True)
        bpy.context.view_layer.objects.active=objects[0]
        bpy.context.view_layer.update()
        if max(abs((anchor@o.matrix_world-original[o])[i][j]) for o in objects for i in range(4) for j in range(4))>.0001:
            raise ValueError("Socket transform roundtrip failed")
        path=out/(component+"_"+variant+".glb")
        bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",use_selection=True,export_animations=False)
        return hashlib.sha256(path.read_bytes()).hexdigest()
    finally:
        for o,m in original.items():o.matrix_world=m
        bpy.context.view_layer.update()

report={"visual_revision":"G3_layered_matte_kit","schema":1,"status":"candidate","approval":False,"rig":contract["rig"],"source_commit":anatomy["source_commit"],"source_height_m":height,"texture_provenance":provenance,"components":{},"variants":{},"geometry_approved":False,"clothed_fit_approved":False}
for component,objects in parts.items():
    dims,count=geometry_metrics(objects)
    if not all(math.isfinite(v) and .01<v<1 for v in dims) or count>contract["components"][component]["max_triangles"]:
        raise ValueError("Equipment geometry budget "+component)
    report["components"][component]={"dimensions_m":dims,"triangles":count,"bone":contract["components"][component]["bone"],"socket":contract["components"][component]["socket"],"rest_socket_matrix":[list(row) for row in sockets[component].matrix_world],"geometry_meshes":len(objects)}
for variant in contract["palettes"]:
    palette(variant)
    report["variants"][variant]={component:export_component(component,variant) for component in parts}
# Candidate equipment-only studio evidence. No anatomy or placeholder character shown.
scene.render.engine="CYCLES";scene.cycles.samples=20;scene.cycles.use_denoising=True
scene.render.resolution_x=720;scene.render.resolution_y=720;scene.render.resolution_percentage=100
scene.render.image_settings.file_format="PNG"
scene.world=bpy.data.worlds.new("EquipmentReview");scene.world.use_nodes=True
scene.world.node_tree.nodes["Background"].inputs[0].default_value=(.25,.25,.25,1)
center=Vector((0,(front+back)*.5,(bottom+top_z)*.5))
for name,offset,power,size in [("Key",(1,-1,1.4),95,1.1),("Fill",(-1,.6,.7),45,.8)]:
    bpy.ops.object.light_add(type="AREA",location=center+Vector(offset))
    light=bpy.context.object;light.name=name;light.data.energy=power;light.data.size=size
    light.rotation_euler=(center-light.location).to_track_quat("-Z","Y").to_euler()
bpy.ops.object.camera_add(location=center+Vector((.7,-1.3,.6)))
cam=bpy.context.object;cam.data.type="ORTHO";cam.data.ortho_scale=.95
cam.rotation_euler=(center-cam.location).to_track_quat("-Z","Y").to_euler();scene.camera=cam
report["review_images"]={}
for variant in contract["palettes"]:
    palette(variant)
    p=out/(variant+".png");scene.render.filepath=str(p);bpy.ops.render.render(write_still=True)
    report["review_images"][variant]=hashlib.sha256(p.read_bytes()).hexdigest()
(out/"kit_report.json").write_text(json.dumps(report,indent=2)+"\n")
print("V2_EQUIPMENT_CANDIDATE",json.dumps({"components":report["components"],"variants":report["variants"],"review_images":report["review_images"]},sort_keys=True),flush=True)
