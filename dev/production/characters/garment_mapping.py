"""Parse original garment mapping and transfer normalized source skin weights."""
import math
from pathlib import Path

def parse_mapping(path):
    metadata={};mapping=[];deleted=set();section=""
    for line in Path(path).read_text().splitlines():
        p=line.split()
        if not p:
            section=""
            continue
        if p[0].startswith("#"): continue
        key=p[0]
        if key=="verts":
            section="verts";continue
        if key=="delete_verts":
            section="delete";continue
        # Legacy footwear may declare a weight sidecar inside the verts block.
        # Retain the declaration without terminating the vertex mapping section.
        if key.startswith("vertexboneweights"):
            if len(p)!=2 or Path(p[1]).name!=p[1]:
                raise ValueError("Invalid garment weight sidecar reference")
            metadata["vertexboneweights_file"]=p[1]
            continue
        if key in ("obj_file","material","basemesh","name","license"):
            metadata[key]=" ".join(p[1:]);continue
        if key in ("x_scale","y_scale","z_scale"):
            metadata[key]=[int(p[1]),int(p[2]),float(p[3])];continue
        if not key.isdigit():
            section="";continue
        if section=="verts":
            if len(p)==1: mapping.append(([int(p[0])],[1.0],[0.0,0.0,0.0]))
            elif len(p)>=9:
                ids=list(map(int,p[:3]));w=list(map(float,p[3:6]));off=list(map(float,p[6:9]))
                if not all(math.isfinite(v) for v in w+off) or abs(sum(w)-1)>.005:
                    raise ValueError("Invalid garment interpolation")
                mapping.append((ids,w,off))
            else: raise ValueError("Invalid garment mapping row")
        elif section=="delete":
            i=0
            while i<len(p):
                start=int(p[i]);end=start
                if i+2<len(p) and p[i+1]=="-":
                    end=int(p[i+2]);i+=2
                if not 0<=start<=end<20000: raise ValueError("Invalid body mask range")
                deleted.update(range(start,end+1));i+=1
    if not mapping or not deleted or metadata.get("basemesh","hm08")!="hm08":
        raise ValueError(f"{path}: incomplete garment mapping or coverage; rows={len(mapping)}, mask={len(deleted)}, basemesh={metadata.get('basemesh')}")
    return metadata,mapping,deleted

def transfer_weights(mapping,source_weights,vertex_count,max_loss=.10):
    result=[]
    for ids,factors,_ in mapping:
        scores={}
        for index,factor in zip(ids,factors):
            if not 0<=index<vertex_count: raise ValueError("Invalid body reference")
            for bone,w in source_weights.get(index,[]):
                scores[bone]=scores.get(bone,0)+factor*w
        scores={k:max(0,v) for k,v in scores.items() if v>0}
        ranked=sorted(scores.items(),key=lambda x:x[1],reverse=True)
        total=sum(scores.values())
        if total<.5: raise ValueError("Unweighted garment vertex")
        kept=ranked[:4];s=sum(v for _,v in kept)
        if (total-s)/total>max_loss: raise ValueError("Excess garment weight reduction")
        result.append([(k,v/s) for k,v in kept])
    return result
