"""Validate equipment variants and verify exact mesh geometry across color variants."""
import hashlib,json,struct,sys
from pathlib import Path
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent))
from asset_pipeline import glb_document

def geometry_signature(path):
    doc=glb_document(path)
    with path.open("rb") as f:
        f.read(12)
        n,kind=struct.unpack("<I4s",f.read(8))
        f.read(n)
        length,kind=struct.unpack("<I4s",f.read(8))
        if kind!=b"BIN\0": raise ValueError("Missing GLB binary data")
        binary=f.read(length)
    def accessor(index):
        a=doc["accessors"][index]
        if "sparse" in a: raise ValueError("Unexpected sparse geometry")
        view=doc["bufferViews"][a["bufferView"]]
        start=view.get("byteOffset",0)
        end=start+view["byteLength"]
        return ({k:a.get(k) for k in ("componentType","count","type","normalized","byteOffset","min","max")},view.get("byteStride"),hashlib.sha256(binary[start:end]).hexdigest())
    meshes=[]
    for mesh in doc["meshes"]:
        meshes.append([{"attributes":{k:accessor(v) for k,v in sorted(p["attributes"].items())},"indices":accessor(p["indices"]) if "indices" in p else None,"mode":p.get("mode",4)} for p in mesh["primitives"]])
    transforms=[{k:node.get(k) for k in ("name","mesh","matrix","translation","rotation","scale","children")} for node in doc["nodes"]]
    return meshes,transforms

def validate(directory):
    contract=json.loads((HERE/"kit_contract.json").read_text())
    report=json.loads((directory/"kit_report.json").read_text())
    if report["status"]!="candidate" or report["approval"] is not False or report["clothed_fit_approved"] is not False: raise ValueError("Invalid candidate status")
    if report.get("visual_revision")!="G3_layered_matte_kit": raise ValueError("Missing G3 visual revision")
    if report["components"]["helmet"]["geometry_meshes"]<10 or report["components"]["vest"]["geometry_meshes"]<28: raise ValueError("Incomplete layered equipment geometry")
    for component,row in report["components"].items():
        if row["bone"]!=contract["components"][component]["bone"] or row["socket"]!=contract["components"][component]["socket"] or row["triangles"]>contract["components"][component]["max_triangles"]: raise ValueError("Component contract mismatch")
        signatures=[]
        for variant in contract["palettes"]:
            name=component+"_"+variant
            path=directory/(name+".glb")
            doc=glb_document(path)
            if hashlib.sha256(path.read_bytes()).hexdigest()!=report["variants"][variant][component]: raise ValueError("Model hash mismatch")
            if doc.get("animations") or doc.get("skins"): raise ValueError("Rigid component unexpectedly animated")
            if not doc.get("images"): raise ValueError("Missing verified fabric maps")
            result=json.loads((directory/(name+"-validation.json")).read_text())
            if result["issues"]["numErrors"]!=0: raise ValueError("Khronos validation error")
            signatures.append(geometry_signature(path))
        if any(s!=signatures[0] for s in signatures[1:]): raise ValueError("Palette altered geometry or transforms")
        if len(set(report["variants"][v][component] for v in contract["palettes"]))!=len(contract["palettes"]): raise ValueError("Palette did not change model")
    if set(report["components"])!=set(contract["components"]): raise ValueError("Incomplete kit")
    for name,digest in report["review_images"].items():
        body=(directory/(name+".png")).read_bytes()
        if not body.startswith(b"\x89PNG\r\n\x1a\n") or hashlib.sha256(body).hexdigest()!=digest: raise ValueError("Missing review image")
    print("V2_EQUIPMENT_VARIANTS PASS")

if __name__=="__main__": validate(Path(sys.argv[1]))
