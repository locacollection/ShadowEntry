import importlib.util,json,hashlib,tempfile,unittest
from pathlib import Path
p=Path(__file__).resolve().parents[1]/"bedroom/source_verification.py"
spec=importlib.util.spec_from_file_location("verify_bedroom",p)
mod=importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

class SourceTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)
        self.manifest={"schema":1,"status":"candidate","approval":False,"provider":"Poly Haven","license":"CC0-1.0","asset_id":"fabric","kind":"material","authors":{"Artist":"author"},"source_url":"https://polyhaven.com/a/fabric","license_url":"https://polyhaven.com/license","files":{}}
        for name in ["albedo.jpg","normal_gl.jpg","roughness.jpg"]:
            data=name.encode()
            (self.root/name).write_bytes(data)
            self.manifest["files"][name]={"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest()}
        self.write()
    def write(self):
        (self.root/"manifest.json").write_text(json.dumps(self.manifest))
    def test_verified(self):
        self.assertEqual(mod.verify_bundle(self.root,"fabric","material")["asset_id"],"fabric")
    def test_tamper(self):
        (self.root/"albedo.jpg").write_bytes(b"changed")
        with self.assertRaises(ValueError): mod.verify_bundle(self.root,"fabric","material")
    def test_unlisted(self):
        (self.root/"unexpected.png").write_bytes(b"extra")
        with self.assertRaises(ValueError): mod.verify_bundle(self.root,"fabric","material")
    def test_missing_required_map(self):
        (self.root/"normal_gl.jpg").unlink()
        del self.manifest["files"]["normal_gl.jpg"]
        self.write()
        with self.assertRaises(ValueError): mod.verify_bundle(self.root,"fabric","material")
    def test_wrong_license(self):
        self.manifest["license"]="unknown"
        self.write()
        with self.assertRaises(ValueError): mod.verify_bundle(self.root,"fabric","material")
