"""Original furniture candidate authoring and coherent native-scale room review."""
import bpy
import hashlib
import json
import math
import sys
from pathlib import Path
from mathutils import Vector

sys.path.insert(0,str(Path(__file__).resolve().parent))
from source_verification import verify_bundle
sources,out=map(lambda p:Path(p).resolve(),sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=False)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.unit_settings.system="METRIC"
manifest={}
for name,kind in [("rough_linen","material"),("cotton_jersey","material"),("wood_floor","material"),("plaster_grey_04","material"),("painted_wooden_nightstand","model"),("painted_wooden_cabinet","model")]:
    manifest[name]=verify_bundle(sources/name,name,kind)

def material(name, color, rough=.7, texture=None):
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    nodes=mat.node_tree.nodes
    links=mat.node_tree.links
    bs=nodes.get("Principled BSDF")
    bs.inputs["Base Color"].default_value=(*color,1)
    bs.inputs["Roughness"].default_value=rough
    bs.inputs["Metallic"].default_value=0
    if texture:
        for filename,target in [("albedo.jpg","Base Color"),("roughness.jpg","Roughness"),("normal_gl.jpg","Normal")]:
            node=nodes.new("ShaderNodeTexImage")
            node.image=bpy.data.images.load(str(sources/texture/filename),check_existing=True)
            if target!="Base Color":
                node.image.colorspace_settings.name="Non-Color"
            if target=="Normal":
                normal=nodes.new("ShaderNodeNormalMap")
                normal.inputs["Strength"].default_value=.65
                links.new(node.outputs["Color"],normal.inputs["Color"])
                links.new(normal.outputs["Normal"],bs.inputs["Normal"])
            else:
                links.new(node.outputs["Color"],bs.inputs[target])
    return mat

paint=material("BedFramePaint",(.32,.35,.34),.67)
linen=material("BedLinen",(.3,.4,.48),.8,"rough_linen")
cotton=material("BedCotton",(.82,.8,.72),.83,"cotton_jersey")
floor=material("ReviewWood",(.4,.3,.2),.7,"wood_floor")
plaster=material("ReviewPlaster",(.6,.6,.6),.8,"plaster_grey_04")

def apply_uv(obj, repeat):
    # Authored metre projection per face; no runtime nonuniform scaling.
    mesh=obj.data
    uv=mesh.uv_layers.active or mesh.uv_layers.new(name="SurfaceUV")
    for face in mesh.polygons:
        n=face.normal
        axis=max(range(3),key=lambda i:abs(n[i]))
        axes=[i for i in range(3) if i!=axis]
        for li in face.loop_indices:
            p=mesh.vertices[mesh.loops[li].vertex_index].co
            uv.data[li].uv=(p[axes[0]]/repeat,p[axes[1]]/repeat)

def box(name,loc,dims,mat,bevel=0.0,repeat=1.0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    obj=bpy.context.object
    obj.name=name
    obj.dimensions=dims
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    obj.data.materials.append(mat)
    if bevel:
        mod=obj.modifiers.new("Rounded construction edges","BEVEL")
        mod.width=bevel
        mod.segments=4
        bpy.ops.object.modifier_apply(modifier=mod.name)
        for p in obj.data.polygons: p.use_smooth=True
        weighted=obj.modifiers.new("Weighted surface normals","WEIGHTED_NORMAL")
        bpy.ops.object.modifier_apply(modifier=weighted.name)
    apply_uv(obj,repeat)
    return obj

def cloth_grid(name, nx, ny, location, surface, mat, repeat, thickness):
    verts=[]; faces=[]
    for j in range(ny+1):
        for i in range(nx+1):
            u=i/nx; v=j/ny
            verts.append(surface(u,v))
    for j in range(ny):
        for i in range(nx):
            k=j*(nx+1)+i
            faces.append((k,k+1,k+nx+2,k+nx+1))
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces); mesh.update()
    obj=bpy.data.objects.new(name,mesh); scene.collection.objects.link(obj); obj.location=location
    mesh.materials.append(mat)
    uv=mesh.uv_layers.new(name="FabricUV")
    for face in mesh.polygons:
        face.use_smooth=True
        for li in face.loop_indices:
            p=mesh.vertices[mesh.loops[li].vertex_index].co
            uv.data[li].uv=(p.x/repeat,p.y/repeat)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active=obj
    mod=obj.modifiers.new("Fabric thickness","SOLIDIFY"); mod.thickness=thickness
    bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj

def pillow(name,x):
    # Closed padded shell: dense curved top/bottom with rounded edges and slight compression.
    nx,ny=24,18
    verts=[]; faces=[]
    for side in (1,-1):
        for j in range(ny+1):
            for i in range(nx+1):
                u=i/nx*2-1; v=j/ny*2-1
                roundness=(1-.10*abs(v)**8)
                px=.34*u*roundness
                py=.215*v*(1-.12*abs(u)**8)
                fill=max(0,(1-u*u)*(1-v*v))**.6
                z=side*(.012+.075*fill)+.008*math.cos(u*4+v)*fill
                verts.append((px,py,z))
    count=(nx+1)*(ny+1)
    for layer in range(2):
        start=layer*count
        for j in range(ny):
            for i in range(nx):
                k=start+j*(nx+1)+i; q=(k,k+1,k+nx+2,k+nx+1)
                faces.append(q if layer==0 else tuple(reversed(q)))
    perimeter=list(range(nx+1))+[j*(nx+1)+nx for j in range(1,ny+1)]+[ny*(nx+1)+i for i in range(nx-1,-1,-1)]+[j*(nx+1) for j in range(ny-1,0,-1)]
    for a,b in zip(perimeter,perimeter[1:]+perimeter[:1]): faces.append((b,a,a+count,b+count))
    mesh=bpy.data.meshes.new(name); mesh.from_pydata(verts,[],faces); mesh.update()
    obj=bpy.data.objects.new(name,mesh); scene.collection.objects.link(obj); obj.location=(x,.65,.73)
    obj.rotation_euler.z=.035 if x>0 else -.04
    mesh.materials.append(cotton)
    for face in mesh.polygons: face.use_smooth=True
    apply_uv(obj,.26)
    return obj

# 1.7 x 2.15 m bed frame; 1.6 x 2.0 m mattress; headboard height 1.10 m.
bed=[]
bed.append(box("Bed base",(0,-.025,.23),(1.70,2.10,.24),paint,.025))
for x in (-.72,.72):
    for y in (-.88,.89):
        bed.append(box("Foot",(x,y,.0625),(.12,.12,.125),paint,.009))
bed.append(box("Headboard frame",(0,1.015,.61),(1.70,.12,.98),paint,.025))
bed.append(box("Upholstered headboard",(0,.933,.86),(1.52,.075,.37),linen,.035,.30))
bed.append(box("Mattress",(0,-.02,.48),(1.60,2.00,.25),cotton,.052,.26))
bed.append(pillow("Left pillow",-.39))
bed.append(pillow("Right pillow",.39))
def duvet_surface(u,v):
    x=(u-.5)*1.76; y=-1.06+v*1.60
    edge=max(0,(abs(x)-.72)/.16)
    foot=max(0,(-y-.93)/.13)
    sag=.19*max(edge,foot)**1.4
    fold=.018*math.sin(14*x+3*y)+.011*math.sin(28*x-6*y)
    fold*=.5+.5*math.sin(math.pi*v)
    return (x,y,.665-sag+fold)
bed.append(cloth_grid("Draped quilt",64,56,(0,0,0),duvet_surface,linen,.30,.022))
bed.append(box("Folded top sheet",(0,.50,.655),(1.55,.15,.035),cotton,.013,.26))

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

bed_root,bed_dim,bed_report=group_asset("double_bed",bed,{"geometry":"Original Shadow Entry authored mesh","materials":[manifest["rough_linen"],manifest["cotton_jersey"]]})
if not 1.6<=bed_dim.x<=1.85 or not 2.0<=bed_dim.y<=2.25 or not 1.0<=bed_dim.z<=1.2:
    raise ValueError("Double bed dimensional design failure")

def imported(asset):
    old=set(scene.objects)
    m=manifest[asset]
    bpy.ops.import_scene.gltf(filepath=str(sources/asset/m["root"]))
    objs=[o for o in scene.objects if o not in old]
    for o in list(objs):
        if o.type in {"LIGHT","CAMERA"}:
            objs.remove(o); bpy.data.objects.remove(o,do_unlink=True)
    if not any(o.type=="MESH" for o in objs): raise ValueError(asset+" no mesh")
    return group_asset(asset,objs,m)

night,night_dim,night_report=imported("painted_wooden_nightstand")
cab,cab_dim,cab_report=imported("painted_wooden_cabinet")
# A coherent review arrangement with real measured clearances; no sizing furniture to fill slots.
if not (.2<=night_dim.x<=.95 and .15<=night_dim.y<=.8 and .25<=night_dim.z<=1.2):
    raise ValueError("Nightstand proportions outside room brief")
if not (.65<=cab_dim.x<=1.7 and .25<=cab_dim.y<=.85 and .6<=cab_dim.z<=2.4):
    raise ValueError("Cabinet proportions outside room brief")
bed_root.location+=Vector((0,1.20,0))
night.location+=Vector((-1.48,1.88,0))
cab.location+=Vector((1.48,-1.90,0))
# Separate room context from reusable assets: 5 x 6 m, 2.6 m physical wall height.
box("Room review floor",(0,0,-.055),(5,6,.1),floor,0,1.7)
box("Room review north wall",(0,3,1.3),(5.2,.2,2.6),plaster,0,2.0)
box("Room review west wall",(-2.5,0,1.3),(.2,6,2.6),plaster,0,2.0)
scene.render.engine="CYCLES"; scene.cycles.samples=24; scene.cycles.use_denoising=True
scene.render.resolution_x=900; scene.render.resolution_y=700; scene.render.resolution_percentage=100
scene.render.image_settings.file_format="PNG"
scene.world=bpy.data.worlds.new("RoomReviewWorld"); scene.world.use_nodes=True
scene.world.node_tree.nodes["Background"].inputs[0].default_value=(.28,.28,.28,1)
for name,loc,power,size in [("ReviewKey",(2,-2,7),2200,4.0),("ReviewFill",(-1,2,5),400,3.0)]:
    bpy.ops.object.light_add(type="AREA",location=loc)
    light=bpy.context.object; light.name=name; light.data.energy=power; light.data.size=size
    light.rotation_euler=(Vector((0,0,.3))-light.location).to_track_quat("-Z","Y").to_euler()
bpy.ops.object.camera_add(); camera=bpy.context.object; camera.data.type="ORTHO"; camera.data.ortho_scale=8.2; scene.camera=camera
for name,position in [("top",(0,0,12)),("angled",(7,-9,12))]:
    camera.location=position
    camera.rotation_euler=(Vector((0,0,.5))-camera.location).to_track_quat("-Z","Y").to_euler()
    scene.render.filepath=str(out/(name+".png")); bpy.ops.render.render(write_still=True)
report={"schema":1,"status":"candidate","approval":False,"assets":[bed_report,night_report,cab_report],"layout_m":[5,6],"review_images":{name:hashlib.sha256((out/(name+".png")).read_bytes()).hexdigest() for name in ("top","angled")},"limits":"Offline coherent furniture candidate review only; production lighting and device acceptance pending."}
(out/"room_report.json").write_text(json.dumps(report,indent=2)+"\n")
print("BEDROOM_REVIEW",json.dumps({"assets":[{"id":x["id"],"dimensions_m":x["dimensions_m"],"triangles":x["triangles"]} for x in report["assets"]],"review_images":report["review_images"]}),flush=True)
