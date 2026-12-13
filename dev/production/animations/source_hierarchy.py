"""Sample animation-only glTF nodes without importing a source armature."""
import bisect
import math
from mathutils import Matrix, Quaternion, Vector
from motion_source import read_glb, floats, require

AXIS=Matrix.Rotation(math.pi/2,4,"X")

class SourceHierarchy:
    def __init__(self,path,clip):
        doc,blob=read_glb(path.read_bytes())
        self.nodes=doc["nodes"]
        self.names=[n.get("name",str(i)) for i,n in enumerate(self.nodes)]
        self.parents={}
        self.rest=[]
        for i,n in enumerate(self.nodes):
            for j in n.get("children",[]):
                require(0<=j<len(self.nodes) and j not in self.parents,"invalid node parenting")
                self.parents[j]=i
            if "matrix" in n:
                m=Matrix([n["matrix"][i::4] for i in range(4)])
                t,q,s=m.decompose()
            else:
                t=Vector(n.get("translation",[0,0,0]))
                x,y,z,w=n.get("rotation",[0,0,0,1])
                q=Quaternion((w,x,y,z)).normalized()
                s=Vector(n.get("scale",[1,1,1]))
            require(all(math.isfinite(v) for row in (t,q,s) for v in row),"invalid rest transform")
            self.rest.append((t,q,s))
        self.order=[]
        active=set()
        def visit(i):
            if i in self.order: return
            require(i not in active,"cyclic node hierarchy")
            active.add(i)
            if i in self.parents: visit(self.parents[i])
            active.remove(i)
            self.order.append(i)
        for i in range(len(self.nodes)): visit(i)
        matches=[a for a in doc.get("animations",[]) if a.get("name")==clip]
        require(len(matches)==1,"ambiguous source animation")
        self.channels={}
        for ch in matches[0]["channels"]:
            i=ch["target"]["node"]; kind=ch["target"]["path"]
            if kind not in ("rotation","translation","scale"): continue
            sampler=matches[0]["samplers"][ch["sampler"]]
            keys=[v[0] for v in floats(doc,blob,sampler["input"],1)]
            values=floats(doc,blob,sampler["output"],4 if kind=="rotation" else 3)
            mode=sampler.get("interpolation","LINEAR")
            require(mode in ("LINEAR","STEP","CUBICSPLINE"),"unsupported interpolation")
            self.channels[i,kind]=(keys,values,mode)
        require(bool(self.channels),"empty source animation")
        self.start=min(k[0][0] for k in self.channels.values())
        self.end=max(k[0][-1] for k in self.channels.values())
        self.rest_world=self.world(None)

    @staticmethod
    def sample_channel(channel,t,kind):
        keys,values,mode=channel
        a=max(0,min(len(keys)-1,bisect.bisect_right(keys,t)-1))
        b=min(a+1,len(keys)-1)
        u=0.0 if a==b else max(0,min(1,(t-keys[a])/(keys[b]-keys[a])))
        def quat(row): return Quaternion((row[3],*row[:3])).normalized()
        if mode=="CUBICSPLINE":
            p0=Vector(values[3*a+1]); p1=Vector(values[3*b+1])
            if a==b: result=p0
            else:
                dt=keys[b]-keys[a]
                result=(2*u**3-3*u*u+1)*p0+(u**3-2*u*u+u)*dt*Vector(values[3*a+2])+(-2*u**3+3*u*u)*p1+(u**3-u*u)*dt*Vector(values[3*b])
            return quat(result) if kind=="rotation" else result
        if kind=="rotation":
            q=quat(values[a])
            return q if mode=="STEP" else q.slerp(quat(values[b]),u)
        v=Vector(values[a])
        return v if mode=="STEP" else v.lerp(Vector(values[b]),u)

    def world(self,t):
        result={}
        for i in self.order:
            t0,q,s=self.rest[i]
            if t is not None:
                t0=self.sample_channel(self.channels[i,"translation"],t,"translation") if (i,"translation") in self.channels else t0
                q=self.sample_channel(self.channels[i,"rotation"],t,"rotation") if (i,"rotation") in self.channels else q
                s=self.sample_channel(self.channels[i,"scale"],t,"scale") if (i,"scale") in self.channels else s
            local=Matrix.LocRotScale(t0,q,s)
            result[i]=(result[self.parents[i]] if i in self.parents else AXIS) @ local
        return result

    def leg_length(self,indices):
        a,b,c=(self.rest_world[i].translation for i in indices)
        return (a-b).length+(b-c).length
