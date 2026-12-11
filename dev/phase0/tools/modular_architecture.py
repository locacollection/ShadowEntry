"""Generate original modular architecture candidates with explicit openings and pivots."""
import bpy,sys,json,hashlib,math
from pathlib import Path
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
from pbr_blender import load_material,meter_uv
spec_path,pbr_root,out=map(lambda s:Path(s).resolve(),sys.argv[sys.argv.index("--")+1:])
spec=json.loads(spec_path.read_text());out.mkdir(parents=True,exist_ok=True)
H=float(spec["wall_height"]);T=float(spec["wall_thickness"]);F=float(spec["floor_thickness"])
if not (2.4<=H<=3.2 and .1<=T<=.3 and .08<=F<=.25):raise ValueError("invalid architecture dimensions")
records=[]
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system="METRIC"
    bpy.context.scene.unit_settings.scale_length=1
def block(name,loc,dim,material,data):
    if any(not math.isfinite(x) or x<=0 for x in dim):raise ValueError("invalid dimensions")
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    o=bpy.context.object;o.name=name;o.dimensions=dim
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.data.materials.append(material)
    # UV projection in local meters; shift to module coordinates for neighboring faces.
    meter_uv(o,data)
    uv=o.data.uv_layers.active
    for face in o.data.polygons:
        axis=max(range(3),key=lambda i:abs(face.normal[i]))
        axes=[i for i in range(3) if i!=axis]
        for i in face.loop_indices:
            uv.data[i].uv.x+=loc[axes[0]]/data["tile_width_m"]
            uv.data[i].uv.y+=loc[axes[1]]/data["tile_height_m"]
    return {"name":name,"center_m":list(loc),"size_m":list(dim)}
def module(name,boxes,opening=None,pivot=(0,0,0),review=None):
    reset()
    mats={slot:load_material(pbr_root,slot) for slot in sorted({b[3] for b in boxes})}
    solids=[]
    for label,loc,dim,slot in boxes:
        mat,data=mats[slot];solids.append(block(label,loc,dim,mat,data))
    root=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(root)
    for o in list(bpy.context.scene.objects):
        if o.type=="MESH":
            matrix=o.matrix_world.copy();o.parent=root;o.matrix_world=matrix
    root.location=Vector(pivot)
    # For hinge module, boxes are authored in hinge-local coordinates and pivot is origin.
    path=out/(name+".glb")
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB")
    records.append({"id":name,"file":path.name,"sha256":hashlib.sha256(path.read_bytes()).hexdigest(),"style":spec["style"],"status":"candidate","approval":False,"pivot_m":list(pivot),"coordinate_system":"Blender Z-up; glTF Y-up conversion","solid_boxes":solids,"opening_m":opening,"material_sources":{k:v[1]["source"] for k,v in mats.items()},"review":review or "architectural technical fixture only"})
def wall_box(label,x,z,w,h):return(label,(x,0,z),(w,T,h),"plaster")
for width in (1,2):
    module("wall_"+str(width)+"m",[wall_box("wall",width/2,H/2,width,H)])
module("floor_2m",[("floor",(1,1,-F/2),(2,2,F),"floor")])
def opening_wall(width,ow,bottom,oh):
    left=(width-ow)/2;top=bottom+oh
    if not (0<ow<width and 0<=bottom<top<H):raise ValueError("invalid opening")
    boxes=[wall_box("left",left/2,H/2,left,H),wall_box("right",width-left/2,H/2,left,H),wall_box("lintel",width/2,(top+H)/2,ow,H-top)]
    if bottom>0:boxes.append(wall_box("sill",width/2,bottom/2,ow,bottom))
    return boxes,{"min_m":[left,-T/2,bottom],"max_m":[left+ow,T/2,top]}
def framed_opening(kind,s,base):
    width=s["module_width"];ow=s["opening_width"];oh=s["opening_height"];fw=s["frame_width"]
    boxes,opening=opening_wall(width,ow,base,oh);left=(width-ow)/2
    if 2*fw>=min(ow,oh):raise ValueError("frame obstructs opening")
    depth=T+.025
    boxes.extend([("frame_left",(left+fw/2,0,base+oh/2),(fw,depth,oh),"floor"),("frame_right",(left+ow-fw/2,0,base+oh/2),(fw,depth,oh),"floor"),("frame_top",(width/2,0,base+oh-fw/2),(ow-2*fw,depth,fw),"floor")])
    if kind=="window":boxes.append(("frame_bottom",(width/2,0,base+fw/2),(ow-2*fw,depth,fw),"floor"))
    opening["clear_min_m"]=[left+fw,-depth/2,base+(fw if kind=="window" else 0)]
    opening["clear_max_m"]=[left+ow-fw,depth/2,base+oh-fw]
    module(kind+"_wall",boxes,opening,review="frame included; glass not included" if kind=="window" else "door leaf separate")
    return opening
d=spec["door"];opening=framed_opening("door",d,0);gap=d["clearance"];leaf_w=d["opening_width"]-2*d["frame_width"]-2*gap;leaf_h=d["opening_height"]-d["frame_width"]-2*gap
module("door_leaf",[("leaf",(leaf_w/2,0,leaf_h/2),(leaf_w,d["leaf_thickness"],leaf_h),"floor")],review="hinge-local origin at bottom edge; no runtime interaction")
framed_opening("window",spec["window"],spec["window"]["sill_height"])
(out/"modules.json").write_text(json.dumps({"profile":spec["id"],"spec_sha256":hashlib.sha256(spec_path.read_bytes()).hexdigest(),"approval":False,"modules":records},indent=2))
