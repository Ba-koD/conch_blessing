"""check_all.py's doc-links step fails on a path a routing doc or a module's
Decisions line names but the repository does not have."""
import importlib.util
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def load_check_all():
    spec = importlib.util.spec_from_file_location('check_all_under_test', ROOT / 'check_all.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class DocLinksTest(unittest.TestCase):
    def make_repo(self, agents_text, module_head='local M = {}'):
        tmp = Path(tempfile.mkdtemp())
        (tmp / 'docs' / 'rules').mkdir(parents=True)
        (tmp / 'docs' / 'rules' / 'code.md').write_text('# Code\n', encoding='utf-8')
        (tmp / 'scripts').mkdir()
        (tmp / 'scripts' / 'item.lua').write_text(module_head + '\nreturn M\n', encoding='utf-8')
        (tmp / 'AGENTS.md').write_text(agents_text, encoding='utf-8')
        check_all = load_check_all()
        check_all.ROOT = tmp
        return check_all

    def test_existing_paths_pass(self):
        check_all = self.make_repo('Read `docs/rules/code.md` and `docs/items/<key>.md`.\n')
        ok, detail = check_all.check_doc_links()
        self.assertTrue(ok, detail)

    def test_missing_routing_path_fails(self):
        check_all = self.make_repo('Read `docs/rules/testing.md`.\n')
        ok, detail = check_all.check_doc_links()
        self.assertFalse(ok)
        self.assertIn('AGENTS.md: docs/rules/testing.md', detail)

    def test_missing_decisions_path_fails(self):
        check_all = self.make_repo('Read `docs/rules/code.md`.\n', '-- Decisions: docs/items/gone.md (read before changing this file)')
        ok, detail = check_all.check_doc_links()
        self.assertFalse(ok)
        self.assertIn('scripts/item.lua: docs/items/gone.md', detail)

    def test_markdown_links_resolve_from_the_doc_folder(self):
        check_all = self.make_repo('Read `docs/rules/code.md`.\n')
        (check_all.ROOT / 'docs' / 'rng_testing.md').write_text('# RNG\n', encoding='utf-8')
        rules = check_all.ROOT / 'docs' / 'rules' / 'code.md'
        rules.write_text('See [rng](../rng_testing.md) and [web](https://example.com).\n', encoding='utf-8')
        ok, detail = check_all.check_doc_links()
        self.assertTrue(ok, detail)
        rules.write_text('See [rng](docs/rng_testing.md).\n', encoding='utf-8')
        ok, detail = check_all.check_doc_links()
        self.assertFalse(ok)
        self.assertIn('docs/rules/code.md: link (docs/rng_testing.md)', detail)

    def test_real_repository_passes(self):
        ok, detail = load_check_all().check_doc_links()
        self.assertTrue(ok, detail)


if __name__ == '__main__':
    unittest.main()
