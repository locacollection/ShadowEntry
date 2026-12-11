import hashlib,tempfile,unittest,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"tools"))
from verify_release_checksum import verify

class TestReleaseChecksum(unittest.TestCase):
    def test_manifest(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/"archive";p.write_bytes(b"fixture")
            m=Path(tmp)/"manifest"
            for algorithm in ("sha256","sha512"):
                digest=hashlib.new(algorithm,b"fixture").hexdigest()
                m.write_text(digest+"  other.zip\n"+digest+" *expected.zip\n")
                self.assertEqual(verify(p,m,"expected.zip",algorithm),digest)
                with self.assertRaises(ValueError):verify(p,m,"missing.zip",algorithm)
                m.write_text(digest+"  expected.zip\n"+digest+"  expected.zip\n")
                with self.assertRaises(ValueError):verify(p,m,"expected.zip",algorithm)
                m.write_text("0"*len(digest)+"  expected.zip\n")
                with self.assertRaises(ValueError):verify(p,m,"expected.zip",algorithm)

if __name__=="__main__":unittest.main()
