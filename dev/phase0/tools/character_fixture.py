"""Write an original skinned glTF diagnostic fixture, not a production character."""
import json,math,struct,hashlib,sys
from pathlib import Path
profile,out=map(Path,sys.argv[1:3]);out.mkdir(parents=True,exist_ok=True)
variant=sys.argv[3:] == ["target"]
if sys.argv[3:] and not variant:raise ValueError("unknown fixture variant")
factor=1.06 if variant else 1.0
p=json.loads(profile.read_text())
# Joint translations relative to parent; geometry in global bind coordinates.
joints=[
 ("root",None,(0,0,0)),("pelvis",0,(0,.91,0)),("spine",1,(0,.22,0)),
 ("head",2,(0,.43,0)),("upper_arm_l",2,(-.24,.17,0)),("forearm_l",4,(0,-.25,0)),
 ("upper_arm_r",2,(.24,.17,0)),("forearm_r",6,(0,-.25,0)),
 ("thigh_l",1,(-.10,0,0)),("shin_l",8,(0,-.43,0)),("foot_l",9,(0,-.39,0)),
 ("thigh_r",1,(.10,0,0)),("shin_r",11,(0,-.43,0)),("foot_r",12,(0,-.39,0))]
assert [j[0] for j in joints]==p["required_joints"]
if variant:joints=[("target_"+name,parent,tuple(v*factor for v in t)) for name,parent,t in joints]
world=[]
for name,parent,t in joints:
    world.append(tuple(t[i]+(world[parent][i] if parent is not None else 0) for i in range(3)))
nodes=[{"name":name,"translation":list(t)} for name,_,t in joints]
for i,(_,parent,_) in enumerate(joints):
    if parent is not None:nodes[parent].setdefault("children",[]).append(i)
blob=bytearray();views=[];accessors=[]
def acc(values,fmt,component,typ,n,limits=False,target=None):
    while len(blob)%4:blob.append(0)
    offset=len(blob);flat=[v for row in values for v in row]
    blob.extend(struct.pack("<"+fmt*len(flat),*flat))
    view={"buffer":0,"byteOffset":offset,"byteLength":len(blob)-offset}
    if target:view["target"]=target
    views.append(view);a={"bufferView":len(views)-1,"componentType":component,"count":len(values),"type":typ}
    if limits:a.update(min=[min(row[i] for row in values) for i in range(n)],max=[max(row[i] for row in values) for i in range(n)])
    accessors.append(a);return len(accessors)-1
pos=[];norm=[];ji=[];weights=[];idx=[]
# Rigidly weighted blocks deliberately expose skeleton and joint movement.
def box(joint,offset,size):
    c=[a+b*factor for a,b in zip(world[joint],offset)]
    size=tuple(v*factor for v in size)
    # outward-facing counterclockwise quads
    faces=[((1,0,0),[(1,-1,-1),(1,1,-1),(1,1,1),(1,-1,1)]),
           ((-1,0,0),[(-1,-1,1),(-1,1,1),(-1,1,-1),(-1,-1,-1)]),
           ((0,1,0),[(-1,1,-1),(-1,1,1),(1,1,1),(1,1,-1)]),
           ((0,-1,0),[(-1,-1,1),(-1,-1,-1),(1,-1,-1),(1,-1,1)]),
           ((0,0,1),[(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]),
           ((0,0,-1),[(1,-1,-1),(-1,-1,-1),(-1,1,-1),(1,1,-1)])]
    for normal,verts in faces:
        start=len(pos)
        for v in verts:
            pos.append(tuple(c[i]+v[i]*size[i]/2 for i in range(3)));norm.append(normal);ji.append((joint,0,0,0));weights.append((1,0,0,0))
        idx.extend((start,start+1,start+2,start,start+2,start+3))
box(1,(0,.04,0),(.34,.20,.22));box(2,(0,.095,0),(.39,.39,.23));box(3,(0,.09,0),(.20,.26,.20))
for i in (4,6):box(i,(0,-.12,0),(.11,.24,.11))
for i in (5,7):box(i,(0,-.12,0),(.095,.24,.10))
for i in (8,11):box(i,(0,-.21,0),(.15,.42,.15))
for i in (9,12):box(i,(0,-.19,0),(.12,.38,.12))
for i in (10,13):box(i,(0,-.045,-.055),(.13,.09,.24))
attrs={"POSITION":acc(pos,"f",5126,"VEC3",3,True,34962),"NORMAL":acc(norm,"f",5126,"VEC3",3,target=34962),"JOINTS_0":acc(ji,"H",5123,"VEC4",4,target=34962),"WEIGHTS_0":acc(weights,"f",5126,"VEC4",4,target=34962)}
indices=acc([(i,) for i in idx],"H",5123,"SCALAR",1,target=34963)
matrices=[(1,0,0,0,0,1,0,0,0,0,1,0,-x,-y,-z,1) for x,y,z in world]
bind=acc(matrices,"f",5126,"MAT4",16)
nodes.append({"name":"DiagnosticSkin","mesh":0,"skin":0})
def quat(axis,angle):
    q=[0.,0.,0.,math.cos(angle/2)];q[axis]=math.sin(angle/2);return tuple(q)
animations=[];clips=[]
for name in ([] if variant else p["required_clips"]):
    duration=2.0 if name=="idle" else 1.0
    times=[(i/30,) for i in range(round(duration*30)+1)]
    time_acc=acc(times,"f",5126,"SCALAR",1,True)
    channels=[];samplers=[]
    def channel(joint,axis,amplitude,phase=0):
        values=[quat(axis,amplitude*math.sin(2*math.pi*t[0]/duration+phase)) for t in times]
        output=acc(values,"f",5126,"VEC4",4)
        samplers.append({"input":time_acc,"output":output,"interpolation":"LINEAR"});channels.append({"sampler":len(samplers)-1,"target":{"node":joint,"path":"rotation"}})
    if name=="idle":channel(2,2,.025);channel(3,2,.025,math.pi)
    else:
        axis=2 if name.startswith("strafe") else 0
        sign=-1 if name in ("walk_backward","strafe_right") else 1
        for joint,phase in ((8,0),(11,math.pi),(4,math.pi),(6,0)):channel(joint,axis,sign*.28,phase)
        for joint,phase in ((9,0),(12,math.pi)):channel(joint,0,.15,phase)
    animations.append({"name":name,"channels":channels,"samplers":samplers})
    clips.append({"name":name,"duration_s":duration,"sample_rate_hz":30,"loop_intent":True,"in_place":True,"quality":"diagnostic only"})
doc={"asset":{"version":"2.0","generator":"Shadow Entry original diagnostic fixture"},"scene":0,"scenes":[{"nodes":[0,len(joints)]}],"nodes":nodes,"meshes":[{"primitives":[{"attributes":attrs,"indices":indices,"material":0}]}],"materials":[{"name":"Diagnostic neutral","pbrMetallicRoughness":{"baseColorFactor":[.17,.20,.22,1],"roughnessFactor":.7,"metallicFactor":0}}],"skins":[{"joints":list(range(len(joints))),"skeleton":0,"inverseBindMatrices":bind}],"animations":animations,"bufferViews":views,"accessors":accessors,"buffers":[{"byteLength":len(blob)}]}
if variant:doc.pop("animations")
js=json.dumps(doc,separators=(",",":")).encode();js+=b" "*((-len(js))%4);blob.extend(b"\0"*((-len(blob))%4))
dest=out/"character-fixture.glb"
dest.write_bytes(struct.pack("<4sII",b"glTF",2,12+8+len(js)+8+len(blob))+struct.pack("<I4s",len(js),b"JSON")+js+struct.pack("<I4s",len(blob),b"BIN\0")+blob)
(out/"character-manifest.json").write_text(json.dumps({"profile":p["id"],"status":"candidate","approval":False,"origin":"original diagnostic geometry and motions","source_external":[],"sha256":hashlib.sha256(dest.read_bytes()).hexdigest(),"height_m":max(v[1] for v in pos)-min(v[1] for v in pos),"triangles":len(idx)//3,"joints":[j[0] for j in joints],"clips":clips},indent=2))
