import hashlib,json,sys,tempfile,unittest,zipfile
from unittest.mock import patch
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"tools"))
from acquire_humanoid import inspect_archive
class HumanoidArchiveTests(unittest.TestCase):
    def fixture(self,extra=(),uri="body.bin",image_uri=None):
        t=tempfile.TemporaryDirectory();self.addCleanup(t.cleanup)
        root=Path(t.name);archive=root/"source.zip"
        model={"asset":{"version":"2.0"},"nodes":[{"name":"root"}],"skins":[{"joints":[0]}],"meshes":[{}],"buffers":[{"uri":uri,"byteLength":4}]}
        if image_uri is not None:model["images"]=[{"uri":image_uri}]
        with zipfile.ZipFile(archive,"w") as z:
            z.writestr("License.txt","CC0 1.0")
            z.writestr("Base Characters/Godot/Regular_Male_FullBody.gltf",json.dumps(model))
            z.writestr("Base Characters/Godot/body.bin",b"test")
            z.writestr("Hairstyles/Godot/Eyebrows_Regular.gltf",json.dumps(model))
            z.writestr("Hairstyles/Godot/body.bin",b"test")
            z.writestr("unrelated.exe",b"not selected")
            for name,data in extra:z.writestr(name,data)
        return archive,root/"contents"
    def test_only_selected_model_and_dependencies(self):
        archive,root=self.fixture();r=inspect_archive(archive,root)
        self.assertEqual(r["selected_gltf"],"Base Characters/Godot/Regular_Male_FullBody.gltf")
        self.assertEqual(len(r["files"]),2)
        self.assertFalse((root/"unrelated.exe").exists())
        self.assertFalse((root/"Hairstyles").exists())
    def test_archive_traversal(self):
        archive,root=self.fixture([("../evil",b"x")])
        with self.assertRaises(ValueError):inspect_archive(archive,root)
    def test_dependency_traversal(self):
        archive,root=self.fixture(uri="../body.bin")
        with self.assertRaises(ValueError):inspect_archive(archive,root)
    def test_external_dependency(self):
        archive,root=self.fixture(uri="https://example.org/body.bin")
        with self.assertRaises(ValueError):inspect_archive(archive,root)
    def test_exact_normal_alias(self):
        data=b"synthetic source image"
        alias="Base Characters/Godot/normal_png.png"
        original="Hairstyles/Godot/normal.png"
        archive,root=self.fixture([(original,data)],image_uri="normal_png.png")
        with patch.multiple("acquire_humanoid",NORMAL_ALIAS=alias,NORMAL_SOURCE=original,NORMAL_SHA=hashlib.sha256(data).hexdigest()):
            report=inspect_archive(archive,root)
        self.assertEqual((root/alias).read_bytes(),data)
        self.assertEqual(report["dependency_aliases"][0]["source"],original)
    def test_wrong_alias_hash_rejected(self):
        archive,root=self.fixture([("Hairstyles/Godot/normal.png",b"wrong")],image_uri="normal_png.png")
        with patch.multiple("acquire_humanoid",NORMAL_ALIAS="Base Characters/Godot/normal_png.png",NORMAL_SOURCE="Hairstyles/Godot/normal.png",NORMAL_SHA="0"*64):
            with self.assertRaisesRegex(ValueError,"hash differs"):inspect_archive(archive,root)
    def test_no_guessing_missing_image(self):
        archive,root=self.fixture([("Hairstyles/Godot/other.png",b"other")],image_uri="missing.png")
        with self.assertRaisesRegex(ValueError,"missing dependencies"):inspect_archive(archive,root)
    def test_eye_alias_uses_exact_local_png(self):
        data=b"\x89PNG\r\n\x1a\n"+b"synthetic image"
        original="Base Characters/Godot/eye.png"
        alias="Base Characters/Godot/eye_png.png"
        archive,root=self.fixture([(original,data)],image_uri="eye_png.png")
        with patch.multiple("acquire_humanoid",EYE_ALIAS=alias,EYE_SOURCE=original):
            report=inspect_archive(archive,root)
        self.assertEqual((root/alias).read_bytes(),data)
        self.assertEqual(report["dependency_aliases"][0]["sha256"],hashlib.sha256(data).hexdigest())
    def test_eye_alias_rejects_non_png(self):
        archive,root=self.fixture([("Base Characters/Godot/eye.png",b"not png")],image_uri="eye_png.png")
        with patch.multiple("acquire_humanoid",EYE_ALIAS="Base Characters/Godot/eye_png.png",EYE_SOURCE="Base Characters/Godot/eye.png"):
            with self.assertRaisesRegex(ValueError,"not PNG"):inspect_archive(archive,root)
if __name__=="__main__":unittest.main()
