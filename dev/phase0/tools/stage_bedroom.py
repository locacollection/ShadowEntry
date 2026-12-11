"""Acquire a complete bedroom set into the isolated art lab. No live game assets modified."""
import argparse, importlib.util, json, pathlib, shutil
from acquire_model import acquire
from polyhaven import get

def stage(spec_path, out, evidence, game_root):
    spec=json.loads(spec_path.read_text())
    if spec["approval"] is not False or spec["schema"]!=1:
        raise ValueError("candidate spec required")
    catalog=get("assets")
    evidence.mkdir(parents=True,exist_ok=True)
    seen=set()
    budget=48*1024*1024
    for model in spec["models"]:
        key,asset=model["id"],model["asset"]
        if key in seen or not key.isidentifier():
            raise ValueError("invalid model ID")
        seen.add(key)
        files=get("files/"+asset)
        data=files["gltf"]["1k"]["gltf"]
        count=sum(x["size"] for x in [data,*data["include"].values()])
        budget-=count
        if budget<0:
            raise ValueError("bedroom model download budget exceeded")
        manifest={"provider":"Poly Haven","source":"https://polyhaven.com/a/"+asset,"license":"CC0","license_source":"https://polyhaven.com/license","status":"candidate","metadata":catalog[asset],"files":files}
        source=evidence/(key+"-source.json")
        source.write_text(json.dumps(manifest,indent=2))
        acquire(source,out/key)
        shutil.copyfile(out/key/"bundle.json",evidence/(key+"-bundle.json"))
    # Reuse the original game's pinned, validated artist character, but stage outside its live assets.
    loader=importlib.util.spec_from_file_location("original_character_intake",game_root/"tools/fetch_licensed_character.py")
    module=importlib.util.module_from_spec(loader)
    loader.loader.exec_module(module)
    module.OUT=out/"character"
    module.main()
    shutil.copyfile(module.OUT/"CREDITS.txt",evidence/"character-CREDITS.txt")
    print("BEDROOM_CANDIDATES_STAGED",len(seen))

if __name__=="__main__":
    p=argparse.ArgumentParser()
    for k in ("spec","out","evidence","game_root"):
        p.add_argument(k,type=pathlib.Path)
    a=p.parse_args()
    stage(a.spec,a.out,a.evidence,a.game_root)
