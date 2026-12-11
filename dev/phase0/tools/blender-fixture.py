import bpy, json, sys
from pathlib import Path
out = Path(sys.argv[sys.argv.index("--")+1]).resolve()
out.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.mesh.primitive_cube_add(size=1)
obj=bpy.context.object
obj.name="TechnicalMeterFixture"
mat=bpy.data.materials.new("FixtureMaterial")
mat.use_nodes=True
obj.data.materials.append(mat)
assert all(abs(v-1)<0.0001 for v in obj.dimensions)
bpy.ops.export_scene.gltf(filepath=str(out/"fixture.glb"),export_format="GLB")
(out/"dimensions.json").write_text(json.dumps({"dimensions_m":list(obj.dimensions),"vertices":len(obj.data.vertices),"polygons":len(obj.data.polygons),"fixture_only":True},indent=2))
