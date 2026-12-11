import unittest,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"tools"))
from acquire_model import safe_path,check_url
class ModelBundleTests(unittest.TestCase):
    def test_relative(self): self.assertEqual(str(safe_path("textures/chair.jpg")),"textures/chair.jpg")
    def test_reject(self):
        for p in ("../bad","/bad","textures/../../bad","https://bad","a\\b","%2e%2e/b",""):
            with self.subTest(p=p),self.assertRaises(ValueError): safe_path(p)
    def test_hosts(self):
        check_url("https://dl.polyhaven.org/file/test")
        for url in ("http://dl.polyhaven.org/a","https://dl.polyhaven.org.example.com/a","https://evil.test/a"):
            with self.assertRaises(ValueError): check_url(url)
