"""Powered by Poly Haven. Discover candidate metadata only; never approve assets."""
import argparse, json, re, urllib.request
from pathlib import Path
def get(endpoint):
    req=urllib.request.Request("https://api.polyhaven.com/"+endpoint,headers={"User-Agent":"ShadowEntryNative/0.1 (asset evaluation)"})
    with urllib.request.urlopen(req,timeout=30) as r:
        return json.load(r)
def main():
    p=argparse.ArgumentParser()
    p.add_argument("asset")
    p.add_argument("output",type=Path)
    a=p.parse_args()
    if not re.fullmatch(r"[a-zA-Z0-9_-]+",a.asset): p.error("invalid asset ID")
    catalog=get("assets")
    if a.asset not in catalog: p.error("unknown asset ID")
    data={"provider":"Poly Haven","credit":"Powered by Poly Haven","source":"https://polyhaven.com/a/"+a.asset,"license":"CC0","license_source":"https://polyhaven.com/license","status":"candidate","metadata":catalog[a.asset],"files":get("files/"+a.asset)}
    a.output.parent.mkdir(parents=True,exist_ok=True)
    a.output.write_text(json.dumps(data,indent=2))
if __name__=="__main__": main()
