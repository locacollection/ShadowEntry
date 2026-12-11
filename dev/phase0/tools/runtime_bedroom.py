"""Build actual static runtime furniture in the verified Phase 0 Blender toolchain."""
import bpy, sys, math, json, hashlib, struct
from pathlib import Path
from mathutils import Vector
root,evidence=map(lambda x:Path(x).resolve(),sys.argv[sys.argv.index("--")+1:])
out=root/"assets/environment/blender_runtime"
out.mkdir(parents=True,exist_ok=True);evidence.mkdir(parents=True,exist_ok=True)
licensed=root/"assets/environment/licensed"
texture_names=["american_walnut_veneer_diff_1k.jpg","american_walnut_veneer_nor_gl_1k.jpg","american_walnut_veneer_rough_1k.jpg","cotton_jersey_nor_gl_1k.jpg"]
terrain=root/"assets/environment/realistic/terrain"
fabric_sources={"cotton":"furniture_cotton","linen":"furniture_linen"}
fabric_paths={key:{channel:terrain/(stem+"_"+channel+".jpg") for channel in ("diff","nor_gl","rough")} for key,stem in fabric_sources.items()}
for path in [*(licensed/n for n in texture_names),*(p for maps in fabric_paths.values() for p in maps.values())]:
    if not path.is_file():raise FileNotFoundError(path)
# Export color factors explicitly to retain both the scanned weave and the
# director-approved Sage/Slate palettes. Source .blend uses equivalent multiply.
fabric_tints={}

def srgb(x):return x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4
def rgb(s):return tuple(srgb(int(s[i:i+2],16)/255) for i in (0,2,4))
def material(name,color,rough=.8,metal=0,wood=False,fabric=False):
    m=bpy.data.materials.new(name);m.use_nodes=True
    nodes=m.node_tree.nodes;links=m.node_tree.links;p=nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value=(*rgb(color),1)
    p.inputs["Roughness"].default_value=rough;p.inputs["Metallic"].default_value=metal
    m.diffuse_color=(*rgb(color),1)
    def image(filename,noncolor):
        n=nodes.new("ShaderNodeTexImage")
        n.image=bpy.data.images.load(str(filename if isinstance(filename,Path) else licensed/filename),check_existing=True)
        if noncolor:n.image.colorspace_settings.name="Non-Color"
        return n
    if wood:
        links.new(image(texture_names[0],False).outputs["Color"],p.inputs["Base Color"])
        links.new(image(texture_names[2],True).outputs["Color"],p.inputs["Roughness"])
    if fabric:
        key=fabric if isinstance(fabric,str) else "cotton"
        maps=fabric_paths[key]
        links.new(image(maps["diff"],False).outputs["Color"],p.inputs["Base Color"])
        links.new(image(maps["rough"],True).outputs["Color"],p.inputs["Roughness"])
        fabric_tints[m.name]=list(rgb(color))+[1.0]
        m["fabric_source"]=key
    if wood or fabric:
        n=nodes.new("ShaderNodeNormalMap");n.inputs["Strength"].default_value=.28 if wood else .22
        links.new(image(texture_names[1] if wood else maps["nor_gl"],True).outputs["Color"],n.inputs["Color"])
        links.new(n.outputs["Normal"],p.inputs["Normal"])
    return m

def fabric_uv(obj):
    mesh=obj.data
    uv=mesh.uv_layers.active or mesh.uv_layers.new(name="UVMap")
    for face in mesh.polygons:
        axis=max(range(3),key=lambda i:abs(face.normal[i]))
        axes=[i for i in range(3) if i!=axis]
        for loop in face.loop_indices:
            v=mesh.vertices[mesh.loops[loop].vertex_index].co
            uv.data[loop].uv=(v[axes[0]]/.30,v[axes[1]]/.30)

def tint_export(path):
    # glTF standard baseColorFactor multiplies the sRGB texture in linear space.
    # Keep the BIN chunk, accessors and buffer offsets unchanged.
    data=path.read_bytes()
    magic,version,total=struct.unpack_from("<4sII",data,0)
    assert magic==b"glTF" and version==2 and total==len(data)
    length,tag=struct.unpack_from("<I4s",data,12)
    assert tag==b"JSON"
    doc=json.loads(data[20:20+length])
    applied={}
    for mat in doc.get("materials",[]):
        name=mat.get("name","")
        if name not in fabric_tints:continue
        pbr=mat["pbrMetallicRoughness"]
        assert "baseColorTexture" in pbr and "metallicRoughnessTexture" in pbr and "normalTexture" in mat, name
        pbr["baseColorFactor"]=fabric_tints[name]
        applied[name]=pbr["baseColorFactor"]
    chunk=json.dumps(doc,separators=(",",":")).encode()
    chunk+=b" "*((-len(chunk))%4)
    rest=data[20+length:]
    path.write_bytes(struct.pack("<4sII",magic,version,20+len(chunk)+len(rest))+struct.pack("<I4s",len(chunk),b"JSON")+chunk+rest)
    return applied

def tint_blender_materials():
    for name,factor in fabric_tints.items():
        mat=bpy.data.materials.get(name)
        if mat is None:continue
        nodes=mat.node_tree.nodes;links=mat.node_tree.links
        p=nodes.get("Principled BSDF")
        target=p.inputs["Base Color"]
        if not target.is_linked:continue
        original=target.links[0].from_socket
        mix=nodes.new("ShaderNodeMixRGB");mix.blend_type="MULTIPLY"
        mix.inputs[0].default_value=1.0;mix.inputs[2].default_value=factor
        links.new(original,mix.inputs[1]);links.new(mix.outputs[0],target)

def box(name,loc,dim,mat,r=.012):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    o=bpy.context.object;o.name=name;o.dimensions=dim
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.data.materials.append(mat)
    if r:
        mod=o.modifiers.new("Rounded manufactured edges","BEVEL");mod.width=r;mod.segments=3
        bpy.ops.object.modifier_apply(modifier=mod.name)
        mod=o.modifiers.new("Weighted normals","WEIGHTED_NORMAL")
        bpy.ops.object.modifier_apply(modifier=mod.name)
    if mat.get("fabric_source"):fabric_uv(o)
    return o
def cloth(name,width,length,mat):
    cols,rows=20,28;verts=[];faces=[]
    for j in range(rows+1):
        v=j/rows
        for i in range(cols+1):
            u=i/cols
            edge=abs(2*u-1)**14
            z=.585+.012*math.sin(8*math.pi*u+v*2)*math.sin(math.pi*v)-.065*edge-.038*v**16
            verts.append(((u-.5)*width,-.20+v*length,z))
    for j in range(rows):
        for i in range(cols):
            a=j*(cols+1)+i;faces.append((a,a+1,a+cols+2,a+cols+1))
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(verts,[],faces);mesh.update()
    o=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(o);o.data.materials.append(mat)
    uv=mesh.uv_layers.new(name="UVMap")
    for poly in mesh.polygons:
        poly.use_smooth=True
        for loop in poly.loop_indices:
            x,y,_=verts[mesh.loops[loop].vertex_index];uv.data[loop].uv=(x/.30,y/.30)
    bpy.context.view_layer.objects.active=o;o.select_set(True)
    mod=o.modifiers.new("Textile thickness","SOLIDIFY");mod.thickness=.012
    bpy.ops.object.modifier_apply(modifier=mod.name)
def cabinet(w,d,h,drawers,wood,paint,metal,dark):
    # Recessed toe kick and independent drawer fronts, finger clearance, handles.
    box("Recessed plinth",(0,0,.045),(w-.10,d-.08,.09),dark,.006)
    box("Carcass",(0,0,(h+.09)/2),(w,d-.025,h-.09),wood,.015)
    box("Timber top",(0,0,h-.022),(w,d,.044),wood,.012)
    usable=h-.16
    for j in range(drawers):
        z=.10+(j+.5)*usable/drawers
        box("Painted drawer",(0,-d/2+.021,z),(w-.07,.034,usable/drawers-.014),paint,.008)
        box("Metal pull",(0,-d/2+.007,z+.025),(min(.15,w*.35),.014,.018),metal,.004)
def build(kind,palette):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    fabric_tints.clear()
    sage=palette=="sage"
    wood=material("Walnut veneer","b8946e",wood=True)
    paint=material("Sage enamel" if sage else "Slate enamel","7b8e80" if sage else "6f7e91",.62)
    dark=material("Dark timber","4c423a")
    metal=material("Brushed metal","8b8880",.42,.7)
    linen=material("Warm ivory mattress","c9c3b6",.94,fabric=True)
    duvet=material("Sage woven blanket" if sage else "Slate woven blanket","82998b" if sage else "778fa7",.93,fabric="linen")
    accent=material("Muted accent textile","b8a17e" if sage else "a9a2a0",.91,fabric="linen")
    if kind=="bed":
        w,d=1.51,2.01
        for x in [-w/2+.065,w/2-.065]:
            for y in [-d/2+.065,d/2-.065]:box("Timber foot",(x,y,.075),(.09,.09,.15),dark,.009)
        box("Bed frame",(0,0,.225),(w,d,.22),wood,.025)
        box("Mattress",(0,0,.445),(w-.075,d-.08,.22),linen,.065)
        box("Headboard",(0,.955,.52),(w,.095,.85),wood,.025)
        box("Padded headboard insert",(0,.899,.67),(w-.16,.04,.38),paint,.018)
        for x in [-.35,.35]:
            box("Pillow",(x,.60,.594),(.60,.38,.15),linen,.07)
        # Foot-to-head orientation: quilt extends from foot to midbed, below pillows.
        cloth("Draped quilt",w-.085,1.17,duvet)
        quilt=bpy.data.objects["Draped quilt"];quilt.rotation_euler.z=math.pi
        quilt.location.y=0.0
        box("Folded runner",(0,-.68,.602),(w-.14,.23,.045),accent,.015)
    elif kind=="nightstand":cabinet(.51,.51,.64,2,wood,paint,metal,dark)
    else:cabinet(1.40,.51,.90,3,wood,paint,metal,dark)
    meshes=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    bpy.context.view_layer.update()
    points=[o.matrix_world@v.co for o in meshes for v in o.data.vertices]
    lo=Vector(tuple(min(p[i] for p in points) for i in range(3)));hi=Vector(tuple(max(p[i] for p in points) for i in range(3)))
    offset=Vector(((lo.x+hi.x)/2,(lo.y+hi.y)/2,lo.z))
    for o in meshes:o.location-=offset
    bpy.context.view_layer.update()
    for o in meshes:o.data.calc_loop_triangles()
    triangles=sum(len(o.data.loop_triangles) for o in meshes)
    used=sorted({m.name for o in meshes for m in o.data.materials if m})
    footprint={"bed":(1.55,2.05),"nightstand":(.55,.55),"cabinet":(1.45,.55)}[kind]
    assert hi.x-lo.x<=footprint[0] and hi.y-lo.y<=footprint[1], (kind,list(hi-lo))
    assert triangles<24000 and len(used)>=3
    stem=palette+"_"+kind;dest=out/(stem+".glb")
    bpy.ops.export_scene.gltf(filepath=str(dest),export_format="GLB")
    applied=tint_export(dest)
    if kind=="bed":assert len(applied)==3, applied
    tint_blender_materials()
    bpy.ops.file.pack_all();bpy.ops.wm.save_as_mainfile(filepath=str(evidence/(stem+".blend")))
    return {"asset":stem,"dimensions_m":list(hi-lo),"triangles":triangles,"material_regions":used,"photographic_material_factors":applied,"sha256":hashlib.sha256(dest.read_bytes()).hexdigest()}
report=[build(kind,palette) for palette in ("sage","slate") for kind in ("bed","nightstand","cabinet")]
(evidence/"runtime-pack.json").write_text(json.dumps({"blender":bpy.app.version_string,"origin":"original geometry, licensed CC0 textures","source_textures":{str(p.relative_to(root)):hashlib.sha256(p.read_bytes()).hexdigest() for p in [*(licensed/n for n in texture_names),*(p for maps in fabric_paths.values() for p in maps.values())]},"assets":report,"device_approved":False},indent=2))

def room_preview(palette):
    # Assemble exported runtime GLBs, not separate substitutes, at live map anchors.
    bpy.ops.wm.read_factory_settings(use_empty=True)
    fabric_tints.clear()
    scene=bpy.context.scene
    scene.unit_settings.system="METRIC"
    floor=material("Warm timber","9f8970",.8)
    floor_tex=floor.node_tree.nodes.new("ShaderNodeTexImage")
    floor_tex.image=bpy.data.images.load(str(root/"assets/environment/realistic/terrain/interior_wood_diff.jpg"),check_existing=True)
    floor.node_tree.links.new(floor_tex.outputs["Color"],floor.node_tree.nodes.get("Principled BSDF").inputs["Base Color"])
    plaster=material("Neutral plaster","b8b3a8",.92)
    section=material("Wall section","565f61",.85)
    trim=material("Painted skirting","c5c0b1",.83)
    rug=material("Muted woven rug","8a9889" if palette=="sage" else "8292a5",.96,fabric=True)
    block=box
    block("Floor",(0,0,-.035),(6.4,3.025,.07),floor,0)
    block("Rug",(-1.6625,-.0125,.008),(2.725,2.7,.016),rug,.007)
    tint_blender_materials()
    def wall(name,x,y,w,d):
        block(name,(x,y,.70),(w,d,1.4),plaster,0)
        block(name+" section",(x,y,1.405),(w,d,.01),section,0)
    wall("West",-3.375,0,.35,3.025)
    # Real opening centres; architectural render proxies, not collision changes.
    for y,name in [(1.6875,"North"),(-1.6875,"South")]:
        for a,b in [(-3.2,-.4),(.65,3.2)]:
            wall(name,(a+b)/2,y,b-a,.35)
    for a,b in [(-1.5125,-.7125),(.3375,1.5125)]:
        wall("East",3.375,(a+b)/2,.35,b-a)
    block("West baseboard",(-3.185,0,.05),(.03,3.025,.10),trim,.003)
    locations={"bed":(-2.125,.1875),"nightstand":(-.8875,.9375),"cabinet":(2.0875,.9375)}
    for kind,(x,y) in locations.items():
        before=set(scene.objects)
        bpy.ops.import_scene.gltf(filepath=str(out/(palette+"_"+kind+".glb")))
        objects=set(scene.objects)-before
        for o in objects:
            if o.parent not in objects:o.location+=Vector((x,y,0))
    scene.world=bpy.data.worlds.new("Room preview world");scene.world.use_nodes=True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value=(.66,.68,.72,1)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value=.38
    for pos,energy,size in [((0,-.2,3.5),185,3.8),((.125,2.5,2.3),100,2.3)]:
        bpy.ops.object.light_add(type="AREA",location=pos)
        light=bpy.context.object;light.data.energy=energy;light.data.size=size
        light.rotation_euler=(Vector((0,0,.3))-light.location).to_track_quat("-Z","Y").to_euler()
    bpy.ops.object.camera_add(location=(0,-4,11))
    cam=bpy.context.object;cam.rotation_euler=(Vector((0,0,.4))-cam.location).to_track_quat("-Z","Y").to_euler()
    cam.data.type="ORTHO";cam.data.ortho_scale=8;scene.camera=cam
    scene.render.engine="CYCLES";scene.cycles.device="CPU";scene.cycles.samples=12
    scene.view_settings.view_transform="AgX"
    scene.render.resolution_x=800;scene.render.resolution_y=520;scene.render.resolution_percentage=100
    scene.render.filepath=str(evidence/(palette+"_room.png"))
    bpy.ops.render.render(write_still=True)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(evidence/(palette+"_room.blend")))
for palette in ("sage","slate"):room_preview(palette)

print("BLENDER_RUNTIME_PACK",len(report))
