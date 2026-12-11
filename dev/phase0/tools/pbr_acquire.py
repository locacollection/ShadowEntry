"""Fetch selected licensed texture maps, verify bytes and normalize only color."""
import argparse, hashlib, json, pathlib, tempfile, urllib.request
from acquire_model import check_url, SafeRedirect
from polyhaven import get
import numpy as np
from PIL import Image
MAX=24*1024*1024
MAPS={"base_color":("diff","diffuse","Diffuse"),"roughness":("rough","roughness","Rough"),"normal":("nor_gl","normal_gl","Normal (GL)")}
def select(files,aliases):
    keys={k.lower():k for k in files}
    for alias in aliases:
        if alias.lower() in keys:
            choices=files[keys[alias.lower()]].get("1k",{})
            for fmt in ("png","jpg"):
                if fmt in choices: return choices[fmt]
    raise ValueError("required 1K map missing: "+str(aliases))
def fetch(entry,target):
    url=entry["url"];check_url(url)
    expected=entry.get("size");md5=entry.get("md5")
    if not isinstance(expected,int) or not 0<expected<=MAX or not md5: raise ValueError("invalid provider size/hash")
    h=hashlib.sha256();m=hashlib.md5();size=0
    with urllib.request.build_opener(SafeRedirect()).open(urllib.request.Request(url,headers={"User-Agent":"ShadowEntryNative/0.1 (asset evaluation)"}),timeout=60) as r,target.open("wb") as f:
        while chunk:=r.read(1024*1024):
            size+=len(chunk)
            if size>expected: raise ValueError("download exceeds expected size")
            h.update(chunk);m.update(chunk);f.write(chunk)
    if size!=expected or m.hexdigest()!=md5: raise ValueError("provider integrity mismatch")
    return {"url":url,"bytes":size,"sha256":h.hexdigest(),"provider_md5":md5}
def linear(x): return np.where(x<=.04045,x/12.92,((x+.055)/1.055)**2.4)
def srgb(x): return np.where(x<=.0031308,x*12.92,1.055*np.power(np.maximum(x,0),1/2.4)-.055)
def digest(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
    p=argparse.ArgumentParser();p.add_argument("profile",type=pathlib.Path);p.add_argument("style",type=pathlib.Path);p.add_argument("raw",type=pathlib.Path);p.add_argument("output",type=pathlib.Path);a=p.parse_args()
    profile=json.loads(a.profile.read_text());style=json.loads(a.style.read_text())
    if profile["style_profile"]!=style["id"]: raise ValueError("style mismatch")
    catalog=get("assets")
    for slot,spec in profile["slots"].items():
        asset=spec["asset"];meta=catalog[asset]
        if meta["type"]!=1: raise ValueError("texture asset required")
        files=get("files/"+asset)
        raw=a.raw/slot;out=a.output/slot;raw.mkdir(parents=True,exist_ok=False);out.mkdir(parents=True,exist_ok=False)
        records={};dims=None
        for role,aliases in MAPS.items():
            entry=select(files,aliases);source=raw/(role+".source")
            record=fetch(entry,source)
            with Image.open(source) as img:
                if img.width>1024 or img.height>1024 or max(img.size)!=1024: raise ValueError("unexpected 1K map dimensions")
                if dims is None:dims=img.size
                if dims!=img.size:raise ValueError("map dimensions differ")
                im=img.convert("RGB" if role!="roughness" else "L")
                if role=="base_color":
                    x=linear(np.asarray(im,dtype=np.float32)/255)
                    lum=x@np.array([.2126,.7152,.0722])
                    before=float(lum.mean());target=float(np.dot(style["materials"][slot]["color"],[.2126,.7152,.0722]))
                    gain=float(np.clip(target/max(before,1e-6),*spec["gain_limits"]))
                    y=(lum[...,None]+(x-lum[...,None])*spec["saturation"])*gain
                    record["color_adjustment"]={"mean_linear_before":before,"target_mean_linear":target,"gain":gain,"saturation":spec["saturation"],"mean_linear_after":float((np.clip(y,0,1)@np.array([.2126,.7152,.0722])).mean()),"clipped_fraction":float(np.mean(np.any(y>1,axis=2)))}
                    im=Image.fromarray(np.rint(np.clip(srgb(np.clip(y,0,1)),0,1)*255).astype(np.uint8))
                dest=out/(role+".png");im.save(dest)
            record.update({"processed":dest.name,"processed_sha256":digest(dest),"dimensions":list(dims),"color_space":"sRGB" if role=="base_color" else "non-color"});records[role]=record
        density=dims[0]/spec["tile_width_m"];target=style["review"]["texture_density_target_px_m"];tol=style["review"]["texture_density_tolerance_percent"]/100
        if abs(density/target-1)>tol: raise ValueError("texel density outside profile")
        (out/"material.json").write_text(json.dumps({"status":"candidate","approval":False,"style":style["id"],"pbr_profile":profile["id"],"provider":"Poly Haven","source":"https://polyhaven.com/a/"+asset,"license":"CC0","license_source":"https://polyhaven.com/license","authors":meta.get("authors"),"tile_width_m":spec["tile_width_m"],"tile_height_m":spec["tile_width_m"]*dims[1]/dims[0],"texels_per_meter":density,"normal_strength":spec["normal_strength"],"maps":records},indent=2))
if __name__=="__main__":main()
