import sys,tempfile,unittest,zipfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"tools"))
from acquire_audio_archive import unpack,checked_url
class ArchiveTests(unittest.TestCase):
    def fixture(self,entries):
        t=tempfile.TemporaryDirectory();self.addCleanup(t.cleanup);r=Path(t.name);z=r/"test.zip"
        with zipfile.ZipFile(z,"w") as a:
            for n,b in entries:a.writestr(n,b)
        return z,r/"output"
    def test_audio_and_notes_only(self):
        z,out=self.fixture([("sounds/a.ogg",b"diagnostic"),("license.txt",b"example"),("unrelated.exe",b"x")])
        records=unpack(z,out)
        self.assertEqual({x["kind"] for x in records},{"audio","source_note"})
        self.assertFalse((out/"unrelated.exe").exists())
        self.assertFalse(any(x["approval"] for x in records))
    def test_traversal_rejected(self):
        z,out=self.fixture([("../outside.ogg",b"x")])
        with self.assertRaises(ValueError):unpack(z,out)
    def test_case_duplicate_rejected(self):
        z,out=self.fixture([("a.ogg",b"x"),("A.ogg",b"y")])
        with self.assertRaises(ValueError):unpack(z,out)
    def test_wrong_host_rejected(self):
        for u in ("http://kenney.nl/a","https://kenney.nl.evil.example/a","https://user@kenney.nl/a"):
            with self.assertRaises(ValueError):checked_url(u)
    def test_narrow_mirror_allowlist(self):
        url="https://github.com/Calinou/kenney-interface-sounds/archive/master.zip"
        self.assertEqual(checked_url(url),url)
        checked_url("https://codeload.github.com/Calinou/kenney-interface-sounds/zip/refs/heads/master")
        for bad in ("https://github.com/other/repo/archive/master.zip","https://codeload.github.com/other/repo/zip/master"):
            with self.assertRaises(ValueError):checked_url(bad)
    def test_appledouble_is_not_audio(self):
        z,out=self.fixture([("__MACOSX/sounds/._a.ogg",b"resource fork"),("sounds/._b.wav",b"resource fork"),("sounds/a.ogg",b"diagnostic"),("license.txt",b"example")])
        records=unpack(z,out)
        self.assertEqual({x["path"] for x in records},{"sounds/a.ogg","license.txt"})
        self.assertFalse((out/"__MACOSX").exists())
    def test_metadata_path_traversal_rejected(self):
        z,out=self.fixture([("__MACOSX/../../outside.ogg",b"x"),("a.ogg",b"x")])
        with self.assertRaises(ValueError):unpack(z,out)
if __name__=="__main__":unittest.main()
