import pathlib, unittest, ast
root=pathlib.Path(__file__).resolve().parents[1]
class RepositoryTests(unittest.TestCase):
    def test_required(self):
        for name in ["AGENTS.md","docs/environment.md","docs/roadmap.md","references/dk2-index.md","assets/README.md","game/README.md","tools/blender-fixture.py","tools/polyhaven.py","tools/validate-glb.cjs"]:
            self.assertTrue((root/name).is_file(),name)
    def test_python_syntax(self):
        for p in (root/"tools").glob("*.py"): ast.parse(p.read_text(),filename=str(p))
    def test_no_production_game(self):
        self.assertFalse((root/"game/project.godot").exists(),"Remove this phase-0-only gate when Phase 2 begins")
if __name__=="__main__": unittest.main()
