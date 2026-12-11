"""Prepare candidate PBR texture tiers and estimate memory; not measured VRAM."""
import argparse,hashlib,json,math
from pathlib import Path
import numpy as np
from PIL import Image
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def reduce_map(im,size,role):
    if im.size==size:return im.copy()
    if role=="base_color":
        x=np.asarray(im.convert("RGB"),dtype=np.float32)/255
        x=np.where(x<=.04045,x/12.92,((x+.055)/1.055)**2.4)
        y=np.stack([np.asarray(Image.fromarray(x[:,:,i]).resize(size,Image.Resampling.BOX)) for i in range(3)],axis=2)
        y=np.where(y<=.0031308,y*12.92,1.055*np.maximum(y,0)**(1/2.4)-.055)
        return Image.fromarray(np.rint(np.clip(y,0,1)*255).astype(np.uint8))
    if role=="normal":
        x=np.asarray(im.convert("RGB"),dtype=np.float32)/127.5-1
        y=np.stack([np.asarray(Image.fromarray(x[:,:,i]).resize(size,Image.Resampling.BOX)) for i in range(3)],axis=2)
        norm=np.linalg.norm(y,axis=2,keepdims=True);y=np.divide(y,norm,out=np.zeros_like(y),where=norm>1e-6);y[norm[:,:,0]<=1e-6]=[0,0,1]
        return Image.fromarray(np.rint(np.clip((y+1)*127.5,0,255)).astype(np.uint8))
    if role=="roughness":return im.convert("L").resize(size,Image.Resampling.BOX)
    raise ValueError("unknown PBR role")
def main():
    p=argparse.ArgumentParser();p.add_argument("materials",type=Path);p.add_argument("profile",type=Path);p.add_argument("output",type=Path);a=p.parse_args()
    cfg=json.loads(a.profile.read_text());tiers=cfg["texture"]["tiers"];a.output.mkdir(parents=True,exist_ok=True);reports=[]
    for manifest in sorted(a.materials.glob("*/material.json")):
        data=json.loads(manifest.read_text());slot=manifest.parent.name
        for tier in tiers:
            dest=a.output/str(tier)/slot;dest.mkdir(parents=True,exist_ok=True);maps={};total=0
            for role,record in data["maps"].items():
                source=manifest.parent/record["processed"]
                if sha(source)!=record["processed_sha256"]:raise ValueError("input hash mismatch")
                with Image.open(source) as im:
                    scale=min(1,tier/max(im.size));size=tuple(max(1,round(v*scale)) for v in im.size)
                    processed=reduce_map(im,size,role);target=dest/(role+".png");processed.save(target)
                # Conservative RGBA8 estimate with full mip chain, not compressed runtime measurement.
                w,h=size;pixels=0
                while True:
                    pixels+=w*h
                    if w==h==1:break
                    w=max(1,w//2);h=max(1,h//2)
                est=pixels*4;total+=est
                maps[role]={**record,"processed":target.name,"source_processed_sha256":record["processed_sha256"],"processed_sha256":sha(target),"dimensions":list(size),"estimated_rgba8_mip_bytes":est}
            report={**data,"maps":maps,"texture_tier":tier,"texels_per_meter":maps["base_color"]["dimensions"][0]/data["tile_width_m"],"estimated_rgba8_mip_bytes":total,"status":"candidate","approval":False}
            (dest/"material.json").write_text(json.dumps(report,indent=2));reports.append({"slot":slot,"tier":tier,"estimated_rgba8_mip_bytes":total,"texels_per_meter":report["texels_per_meter"]})
    if not reports:raise ValueError("no materials")
    (a.output/"texture-report.json").write_text(json.dumps({"profile":cfg["id"],"estimate_only":True,"approval":False,"materials":reports},indent=2))
if __name__=="__main__":main()
