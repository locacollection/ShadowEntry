"""Build a clothed fitting candidate with the verified shared rig.

Source workwear is a fitting baseline, not an approved police uniform.
"""
import bpy,hashlib,json,math,sys
from pathlib import Path
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
from source_audit import audit
from garment_mapping import parse_mapping,transfer_weights
args=sys.argv[sys.argv.index("--")+1:]
if len(args) not in (3,4): raise ValueError("Expected source, garments, output and optional appearance")
source,garments,out=map(Path,args[:3])
appearance=args[3] if len(args)==4 else "source"
# Original fictional uniform color studies, not final uniform geometry or a new identity.
PALETTES={
    "navy": {"male_worksuit01":(.065,.095,.145),"shoes05":(.035,.040,.048),"skin":(.42,.30,.23)},
    "charcoal": {"male_worksuit01":(.085,.090,.095),"shoes05":(.030,.033,.036),"skin":(.30,.19,.13)}
}
if appearance!="source" and appearance not in PALETTES: raise ValueError("Unknown appearance")
appearance_maps={}
out.mkdir(parents=True,exist_ok=False)
vertices,uv,faces,used,rig,weights,report=audit(source)
manifest=json.loads((garments/"manifest.json").read_text())
if manifest["license"]!="CC0-1.0" or manifest["approval"] is not False: raise ValueError("Unverified garment source")
for name,records in manifest["assets"].items():
    for path,expected in records.items():
        if Path(path).name!=path or hashlib.sha256((garments/name/path).read_bytes()).hexdigest()!=expected:
            raise ValueError("Garment source changed")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene; scene.unit_settings.system="METRIC"
shift=Vector((0,0,-min(vertices[i][2] for i in used)))
raw_weights={}
for bone,entries in json.loads((source/"weights.json").read_text())["weights"].items():
    for i,w in entries:
        if w>0: raw_weights.setdefault(i,[]).append((bone,w))
arm=bpy.data.armatures.new("SE_Humanoid")
root=bpy.data.objects.new("SE_Humanoid",arm);scene.collection.objects.link(root)
bpy.context.view_layer.objects.active=root;root.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
for name,data in rig.items():
    bone=arm.edit_bones.new(name);bone.head=Vector(data["head"]["default_position"])+shift
    bone.tail=Vector(data["tail"]["default_position"])+shift;bone.roll=float(data["roll"])
for name,data in rig.items():
    if data["parent"]: arm.edit_bones[name].parent=arm.edit_bones[data["parent"]]
bpy.ops.object.mode_set(mode="OBJECT")
def surface(name,coords,tex,polygons,skin,material):
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(coords,[],[[v for v,_ in f] for f in polygons]);mesh.update()
    obj=bpy.data.objects.new(name,mesh);scene.collection.objects.link(obj)
    layer=mesh.uv_layers.new(name="SourceUV")
    for polygon,face in zip(mesh.polygons,polygons):
        polygon.use_smooth=True
        for loop,(_,index) in zip(polygon.loop_indices,face): layer.data[loop].uv=tex[index]
    mesh.materials.append(material)
    groups={k:obj.vertex_groups.new(name=k) for k in rig}
    for i,entries in enumerate(skin):
        for k,w in entries: groups[k].add([i],w,"REPLACE")
    modifier=obj.modifiers.new("SharedSkin","ARMATURE");modifier.object=root
    obj.parent=root
    return obj

def recolor_diffuse(image,name):
    # Preserve source UV detail and alpha; only remap diffuse color. Normal maps remain unchanged.
    import numpy as np
    w,h=image.size
    if not (0<w<=4096 and 0<h<=4096): raise ValueError("Unexpected diffuse dimensions")
    pixels=np.empty(w*h*4,dtype=np.float32)
    image.pixels.foreach_get(pixels)
    pixels=pixels.reshape((-1,4))
    if not np.isfinite(pixels).all(): raise ValueError("Nonfinite source diffuse")
    luminance=pixels[:,:3] @ np.array([.2126,.7152,.0722],dtype=np.float32)
    visible=luminance[pixels[:,3]>.5]
    if len(visible)==0: raise ValueError("Empty diffuse map")
    # Percentile-normalized fabric variation, bounded to avoid crushed blacks.
    lo,hi=np.percentile(visible,[5,95])
    if hi-lo<1e-5: raise ValueError("Diffuse map has no tonal detail")
    detail=.58+.84*np.clip((luminance-lo)/(hi-lo),0,1)
    rgb=np.array(PALETTES[appearance][name],dtype=np.float32)
    pixels[:,:3]=np.clip(detail[:,None]*rgb[None,:],0,1)
    generated=bpy.data.images.new(name+"_"+appearance,width=w,height=h,alpha=True)
    generated.pixels.foreach_set(pixels.reshape(-1))
    generated.update()
    dest=out/(name+"_"+appearance+".png")
    generated.filepath_raw=str(dest);generated.file_format="PNG";generated.save()
    if not dest.is_file(): raise ValueError("Appearance texture not saved")
    appearance_maps[name]={"sha256":hashlib.sha256(dest.read_bytes()).hexdigest(),"dimensions":[w,h],"source":image.name}
    return bpy.data.images.load(str(dest),check_existing=True)

def material(name,color,folder=None,metadata=None):
    mat=bpy.data.materials.new(name);mat.use_nodes=True
    nodes=mat.node_tree.nodes;links=mat.node_tree.links;bs=nodes.get("Principled BSDF")
    bs.inputs["Base Color"].default_value=(*color,1);bs.inputs["Roughness"].default_value=.78
    if folder is not None:
        mat_name=metadata.get("material","")
        if Path(mat_name).name!=mat_name or not mat_name: raise ValueError("Invalid material path")
        material_file=folder/mat_name
        if not material_file.is_file(): raise ValueError("Source garment material missing")
        maps={}
        for line in material_file.read_text().splitlines():
            p=line.split(maxsplit=1)
            if len(p)==2 and p[0] in ("diffuseTexture","normalmapTexture","bumpmapTexture"): maps[p[0]]=p[1]
        if "diffuseTexture" not in maps: raise ValueError("Garment source diffuse map missing")
        for key,value in maps.items():
            path=folder/Path(value).name
            if not path.is_file(): raise ValueError("Garment texture missing "+str(path))
            tex=nodes.new("ShaderNodeTexImage");tex.image=bpy.data.images.load(str(path),check_existing=True)
            if key=="diffuseTexture":
                if appearance!="source": tex.image=recolor_diffuse(tex.image,name)
                links.new(tex.outputs["Color"],bs.inputs["Base Color"])
            elif key=="normalmapTexture":
                tex.image.colorspace_settings.name="Non-Color"
                normal=nodes.new("ShaderNodeNormalMap");links.new(tex.outputs["Color"],normal.inputs["Color"]);links.new(normal.outputs["Normal"],bs.inputs["Normal"])
            # Bump source retained in quarantine; glTF does not directly export this graph.
    return mat

def obj_topology(path):
    count=0; tex=[]; polys=[]
    for line in path.read_text().splitlines():
        p=line.split()
        if not p: continue
        if p[0]=="v": count+=1
        elif p[0]=="vt": tex.append(tuple(map(float,p[1:3])))
        elif p[0]=="f":
            face=[]
            for item in p[1:]:
                v,t,*_=item.split("/");a,b=int(v)-1,int(t)-1
                if not 0<=a<count or not 0<=b<len(tex): raise ValueError("Garment OBJ index")
                face.append((a,b))
            if len(face)<3: raise ValueError("Garment face")
            polys.append(face)
    return count,tex,polys

# MHCLO references use source X,Y-up,Z in decimetres, while Blender is metre Z-up.
raw=[Vector((p[0]*10,p[2]*10,-p[1]*10)) for p in vertices]
models=[]; hidden=set(); details=[]
for name in ("male_worksuit01","shoes05"):
    folder=garments/name
    metadata,mapping,deleted=parse_mapping(next(folder.glob("*.mhclo")))
    count,tex,polys=obj_topology(next(folder.glob("*.obj")))
    if count!=len(mapping): raise ValueError("Garment mapping and OBJ topology disagree")
    if metadata.get("obj_file") not in [p.name for p in folder.glob("*.obj")]: raise ValueError("MHCLO geometry mismatch")
    scales=[]
    for axis,key in enumerate(("x_scale","y_scale","z_scale")):
        if key not in metadata: scales.append(1.0);continue
        a,b,denom=metadata[key]
        if not 0<=a<len(raw) or not 0<=b<len(raw) or denom<=0: raise ValueError("Invalid garment scale reference")
        scale=abs(raw[a][axis]-raw[b][axis])/denom
        if not .25<=scale<=4: raise ValueError("Garment scale outlier")
        scales.append(scale)
    coords=[]
    for ids,factors,offset in mapping:
        if not all(0<=i<len(raw) for i in ids): raise ValueError("Garment reference outside body")
        pos=sum((raw[i]*factor for i,factor in zip(ids,factors)),Vector())
        pos+=Vector(tuple(offset[i]*scales[i] for i in range(3)))
        coords.append(Vector((pos.x*.1,-pos.z*.1,pos.y*.1))+shift)
    skin=transfer_weights(mapping,raw_weights,len(raw))
    hidden.update(deleted)
    mat=material(name,(.18,.22,.25),folder,metadata)
    obj=surface(name,coords,tex,polys,skin,mat);models.append(obj)
    details.append({"id":name,"vertices":count,"masked_vertices":len(deleted),"mapping_scale":scales})
# Remove only complete covered polygons, retaining the anatomically fitted visible head/hands.
visible=[f for f in faces if not all(i in hidden for i,_ in f)]
visible_ids=sorted({i for f in visible for i,_ in f})
if len(visible_ids)>=len(used)*.85 or len(visible_ids)<1000: raise ValueError("Unexpected body coverage")
remap={old:new for new,old in enumerate(visible_ids)}
body=surface("VisibleAnatomy",[Vector(vertices[i])+shift for i in visible_ids],uv,[[(remap[i],j) for i,j in f] for f in visible],[weights[i] for i in visible_ids],material("TechnicalSkin",PALETTES[appearance]["skin"] if appearance!="source" else (.42,.30,.23)))
models.append(body)
# Independent attachment anchors. No placeholder weapons or unreviewed gear geometry.
for name,bone in {"HeadSocket":"head","TorsoSocket":"spine_03","WaistSocket":"pelvis","LeftHandSocket":"hand_l","RightHandSocket":"hand_r"}.items():
    socket=bpy.data.objects.new(name,None);scene.collection.objects.link(socket)
    socket.parent=root;socket.parent_type="BONE";socket.parent_bone=bone
    socket.matrix_parent_inverse.identity()
    socket.location=(0,0,0)
def sample(obj):
    bpy.context.view_layer.update()
    return [v.co.copy() for v in obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.vertices]
before=[sample(obj) for obj in models]
for name in ("lowerarm_l","thigh_l"):
    p=root.pose.bones[name];p.rotation_mode="XYZ";p.rotation_euler.x=.22
after=[sample(obj) for obj in models]
moved=[sum((a-b).length>.001 for a,b in zip(x,y)) for x,y in zip(before,after)]
if not all(n>10 for n in moved) or not all(math.isfinite(v) for points in after for p in points for v in p):
    raise ValueError("Clothed skin deformation diagnostic failed")
for name in ("lowerarm_l","thigh_l"): root.pose.bones[name].rotation_euler.x=0
restored=[sample(obj) for obj in models]
if max((a-b).length for x,y in zip(before,restored) for a,b in zip(x,y))>.0001: raise ValueError("Rest pose restoration failed")
triangles=0
for model in models:
    model.data.calc_loop_triangles();triangles+=len(model.data.loop_triangles)
if triangles>60000: raise ValueError("Dressed character exceeds review triangle budget")
bpy.ops.object.select_all(action="SELECT")
bpy.context.view_layer.objects.active=root
target=out/"clothed_candidate.glb"
bpy.ops.export_scene.gltf(filepath=str(target),export_format="GLB",use_selection=True,export_animations=False)
report.update({"appearance":appearance,"appearance_maps":appearance_maps,"appearance_geometry":"shared_source_workwear","status":"candidate","approval":False,"costume":True,"police_uniform_approved":False,"animations":[],"garments":details,"visible_body_vertices":len(visible_ids),"dressed_triangles":triangles,"deformation_vertices":moved,"garment_archive_sha256":manifest["archive_sha256"],"sha256":hashlib.sha256(target.read_bytes()).hexdigest()})
(out/"clothed_report.json").write_text(json.dumps(report,indent=2)+"\n")
print("V2_CLOTHED_CANDIDATE",json.dumps(report,sort_keys=True))
