"""Generate an original non-production cube fixture, then test as imported GLB."""
import bpy,json,hashlib,sys
from pathlib import Path
out=Path(sys.argv[sys.argv.index("--")+1]); out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.mesh.primitive_cube_add(size=1,location=(2,3,1.5))
obj=bpy.context.object; obj.name="TechnicalFixture"; obj.scale=(1.0,.8,.5)
mat=bpy.data.materials.new("FixturePaint"); mat.use_nodes=True
mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value=(.4,.3,.2,1)
mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value=.1
obj.data.materials.append(mat)
bpy.ops.export_scene.gltf(filepath=str(out/"source.glb"),export_format="GLB")
family={"id":"fixture_v1","version":1,"required_kinds":["fixture"],"limits":{"triangles":1000,"texture_edge":1024,"texture_pixels":1048576,"source_bytes":1048576},"roles":{"paint":{"roughness":[.35,.9],"metallic":[0,.05]}},"palettes":{"original":{},"sage":{"paint":[.25,.32,.26]}},"required_character_clips":[]}
spec={"id":"fixture_a","kind":"fixture","family":"fixture_v1","family_version":1,"dimensions_m":[1,.8,.5],"dimension_tolerance":.02,"pivot":"ground_center","palette":"sage","material_roles":{"FixturePaint":"paint"},"provenance":{"license":"LicenseRef-Original","author":"Shadow Entry technical fixture","source_url":"https://github.com/locacollection/ShadowEntry","license_url":"https://github.com/locacollection/ShadowEntry","rights_review":"original synthetic test geometry only","sha256":hashlib.sha256((out/"source.glb").read_bytes()).hexdigest()}}
for name,data in [("family.json",family),("spec.json",spec)]: (out/name).write_text(json.dumps(data,indent=2))
