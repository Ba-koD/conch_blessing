"""Every place that names generate_xml.py's outputs names the same files.

The pre-push hook once amended only seven of the nine, so a card change pushed
without its regenerated pocketitems.xml and ui_cardfronts.anm2."""
import importlib.util
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def check_all_generated():
    spec = importlib.util.spec_from_file_location('check_all_lists', ROOT / 'check_all.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return set(module.GENERATED)


class GeneratedListTests(unittest.TestCase):
    def test_the_pre_push_hook_amends_every_generated_file(self):
        hook = (ROOT / '.githooks/pre-push').read_text(encoding='utf-8')
        listed = re.search(r'generated_paths="\n(.*?)\n"', hook, re.S)[1].split()
        self.assertEqual(set(listed), check_all_generated())

    def test_check_all_lists_files_the_generator_writes(self):
        generator = (ROOT / 'generate_xml.py').read_text(encoding='utf-8')
        for rel in check_all_generated():
            self.assertIn(Path(rel).name, generator, rel)


if __name__ == '__main__':
    unittest.main()
