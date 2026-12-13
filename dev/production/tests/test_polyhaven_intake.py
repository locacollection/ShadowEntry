import importlib.util
import json
import tempfile
import unittest
from pathlib import Path
P = Path(__file__).resolve().parents[1]/"tools/polyhaven_intake.py"
spec=importlib.util.spec_from_file_location("polyhaven_intake",P)
a=importlib.util.module_from_spec(spec)
spec.loader.exec_module(a)

def row(name="test.jpg",size=100):
    return {"url":"https://dl.polyhaven.org/"+name,"size":size,"md5":"a"*32}

class IntakeTests(unittest.TestCase):
    def test_material_maps(self):
        f={k:{"1k":{"jpg":row(k+".jpg")}} for k in ("diff","nor_gl","rough","ao")}
        root,entries=a.select_files("material",f,"1k")
        self.assertIsNone(root)
        self.assertEqual(set(entries),{"albedo.jpg","normal_gl.jpg","roughness.jpg","ao.jpg"})
        self.assertEqual(a.validate_entries(entries),400)
    def test_provider_channel_labels(self):
        f={k:{"1k":{"jpg":row(k+".jpg")}} for k in ("Diffuse","nor_gl","Rough","AO")}
        _,entries=a.select_files("material",f,"1k")
        self.assertEqual(entries["albedo.jpg"],f["Diffuse"]["1k"]["jpg"])
        self.assertEqual(entries["roughness.jpg"],f["Rough"]["1k"]["jpg"])
        self.assertEqual(entries["normal_gl.jpg"],f["nor_gl"]["1k"]["jpg"])
        self.assertEqual(entries["ao.jpg"],f["AO"]["1k"]["jpg"])
        self.assertEqual(a.validate_entries(entries),400)
    def test_missing_required_channel_fails_closed(self):
        f={k:{"1k":{"jpg":row(k+".jpg")}} for k in ("Diffuse","Rough")}
        with self.assertRaisesRegex(ValueError,"normal_gl"):
            a.select_files("material",f,"1k")
        f["nor_dx"]={"1k":{"jpg":row()}}
        with self.assertRaisesRegex(ValueError,"normal_gl"):
            a.select_files("material",f,"1k")
    def test_missing_resolution_fails_closed(self):
        f={k:{"2k":{"jpg":row(k+".jpg")}} for k in ("Diffuse","nor_gl","Rough")}
        with self.assertRaisesRegex(ValueError,"albedo"):
            a.select_files("material",f,"1k")
    def test_model_includes_alias(self):
        root=row("asset.gltf")
        root["includes"]={"textures/a.jpg":row(),"asset.bin":row("asset.bin")}
        name,entries=a.select_files("model",{"gltf":{"1k":{"gltf":root}}},"1k")
        self.assertEqual(name,"asset.gltf")
        self.assertEqual(len(entries),3)
    def test_model_dependencies(self):
        root=row("asset.gltf")
        root["include"]={"textures/a.jpg":row(),"asset.bin":row("asset.bin")}
        name,entries=a.select_files("model",{"gltf":{"1k":{"gltf":root}}},"1k")
        self.assertEqual(name,"asset.gltf")
        self.assertEqual(len(entries),3)
    def test_unsafe_path(self):
        for name in ("../bad","/bad","a/../../b","a%2fb","a\\b","a//b"):
            with self.assertRaises(ValueError):
                a.safe_path(name)
    def test_untrusted_url(self):
        for url in ("http://dl.polyhaven.org/a","https://evil.example/a","https://evil.example@dl.polyhaven.org/a","https://dl.polyhaven.org:81/a"):
            with self.assertRaises(ValueError):
                a.safe_url(url,a.HOSTS)
    def test_budget_and_integrity_metadata(self):
        with self.assertRaises(ValueError):
            a.validate_entries({"a.jpg":row(size=a.LIMIT+1)})
        with self.assertRaises(ValueError):
            a.validate_entries({"a.jpg":{"url":"https://dl.polyhaven.org/a","size":1}})
    def test_unlisted_dependency(self):
        with tempfile.TemporaryDirectory() as t:
            p=Path(t)
            (p/"a.gltf").write_text(json.dumps({"asset":{"version":"2.0"},"meshes":[{}],"images":[{"uri":"other.jpg"}]}))
            with self.assertRaises(ValueError):
                a.check_model(p,"a.gltf",{"a.gltf":{}})
if __name__=="__main__":
    unittest.main()
