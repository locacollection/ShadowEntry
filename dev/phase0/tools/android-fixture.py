"""Generate a disposable native Godot 3D Android export fixture, not a production game."""
import argparse
from pathlib import Path
import re
p=argparse.ArgumentParser()
p.add_argument("directory",type=Path)
p.add_argument("commit")
a=p.parse_args()
if not re.fullmatch(r"[0-9a-f]{7,40}",a.commit): p.error("invalid commit")
a.directory.mkdir(parents=True,exist_ok=True)
def write(name,content): (a.directory/name).write_text(content,encoding="utf-8")
write("project.godot",'''config_version=5
[application]
config/name="Shadow Entry Toolchain Fixture"
run/main_scene="res://fixture.tscn"
config/icon="res://fixture-icon.svg"
[display]
window/size/viewport_width=960
window/size/viewport_height=540
window/handheld/orientation=0
[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
textures/vram_compression/import_etc2_astc=true
''')
write("fixture-icon.svg",'''<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128"><rect width="128" height="128" rx="16" fill="#263445"/><rect x="32" y="32" width="64" height="64" fill="#9cb3c8"/></svg>''')
write("fixture.tscn",'''[gd_scene load_steps=2 format=3]
[sub_resource type="BoxMesh" id="BoxMesh_fixture"]
[node name="Fixture" type="Node3D"]
[node name="Cube" type="MeshInstance3D" parent="."]
mesh = SubResource("BoxMesh_fixture")
[node name="Light" type="DirectionalLight3D" parent="."]
rotation_degrees = Vector3(-45, -30, 0)
shadow_enabled = true
[node name="Camera" type="Camera3D" parent="."]
position = Vector3(0, 4, 4)
rotation_degrees = Vector3(-45, 0, 0)
projection = 1
size = 4.0
current = true
[node name="Overlay" type="CanvasLayer" parent="."]
[node name="BuildLabel" type="Label" parent="Overlay"]
offset_left = 16.0
offset_top = 16.0
text = "TECHNICAL FIXTURE ONLY | '''+a.commit[:12]+'''"
''')
write("export_presets.cfg",'''[preset.0]
name="Android"
platform="Android"
runnable=true
export_filter="all_resources"
include_filter=""
exclude_filter=""
export_path=""
[preset.0.options]
gradle_build/use_gradle_build=false
gradle_build/export_format=0
architectures/armeabi-v7a=false
architectures/arm64-v8a=true
architectures/x86=false
architectures/x86_64=false
version/code=1
version/name="0.0.1"
package/unique_name="com.locacollection.shadowentry.toolchain"
package/name="Shadow Entry Toolchain Fixture"
package/signed=true
''')
