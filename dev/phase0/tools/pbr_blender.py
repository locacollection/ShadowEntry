"""Load provenance-checked PBR textures and assign meter-based box UVs."""
import bpy,json,hashlib
from pathlib import Path
def load_material(root,slot):
    folder=Path(root)/slot;data=json.loads((folder/"material.json").read_text())
    if data["approval"] or data["status"]!="candidate": raise ValueError("expected review candidate")
    m=bpy.data.materials.new("SE PBR "+slot);m.use_nodes=True
    nodes=m.node_tree.nodes;links=m.node_tree.links;bsdf=nodes.get("Principled BSDF");bsdf.inputs["Metallic"].default_value=0
    for role,info in data["maps"].items():
        path=folder/info["processed"]
        if hashlib.sha256(path.read_bytes()).hexdigest()!=info["processed_sha256"]:raise ValueError("processed map hash mismatch")
        image=bpy.data.images.load(str(path),check_existing=True)
        image.colorspace_settings.name="sRGB" if role=="base_color" else "Non-Color"
        node=nodes.new("ShaderNodeTexImage");node.image=image
        if role=="base_color":links.new(node.outputs["Color"],bsdf.inputs["Base Color"])
        elif role=="roughness":links.new(node.outputs["Color"],bsdf.inputs["Roughness"])
        elif role=="normal":
            normal=nodes.new("ShaderNodeNormalMap");normal.inputs["Strength"].default_value=data["normal_strength"];links.new(node.outputs["Color"],normal.inputs["Color"]);links.new(normal.outputs["Normal"],bsdf.inputs["Normal"])
    return m,data
def meter_uv(obj,data):
    mesh=obj.data
    uv=mesh.uv_layers.active or mesh.uv_layers.new(name="UVMap")
    for face in mesh.polygons:
        axis=max(range(3),key=lambda i:abs(face.normal[i]))
        axes=[i for i in range(3) if i!=axis]
        for loop_index in face.loop_indices:
            v=mesh.vertices[mesh.loops[loop_index].vertex_index].co
            uv.data[loop_index].uv=(v[axes[0]]/data["tile_width_m"],v[axes[1]]/data["tile_height_m"])
