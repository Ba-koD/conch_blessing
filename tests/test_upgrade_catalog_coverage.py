"""Every Magic Conch result has a row in scripts/upgrade_visual_catalog.lua and in
the upgrade preview, so the preview and the codex site can show its default
presentation. Four shipped results once went without one because nothing
checked it."""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def registry_rows():
    text = (ROOT / 'scripts/conch_blessing_items.lua').read_text(encoding='utf-8')
    return dict(re.findall(r'\n    ([A-Z_0-9]+) = \{(.*?)\n    \},', text, re.S)), text


def catalog_keys():
    text = (ROOT / 'scripts/upgrade_visual_catalog.lua').read_text(encoding='utf-8')
    return re.findall(r'\{ key = "([A-Z_0-9]+)"', text)


def preview_keys():
    html = (ROOT / 'docs/previews/item-upgrade-player.html').read_text(encoding='utf-8')
    rows = json.loads(re.search(r'id="upgrade-data"[^>]*>(.*?)</script>', html, re.S)[1])
    return [row['key'] for row in rows]


class UpgradeCatalogCoverageTests(unittest.TestCase):
    def test_every_conch_result_has_a_catalog_row(self):
        rows, _ = registry_rows()
        results = [key for key, body in rows.items() if re.search(r'\bflag = "(positive|neutral|negative)"', body)]
        self.assertGreater(len(results), 40)
        missing = [key for key in results if key not in catalog_keys()]
        self.assertEqual(missing, [], 'add a pending { key = ... } row and run sync_upgrade_preview.py')

    def test_catalog_rows_name_registry_items_once(self):
        _, text = registry_rows()
        keys = catalog_keys()
        self.assertEqual(len(keys), len(set(keys)))
        for key in keys:
            self.assertIn('\n    ' + key + ' = {', text)

    def test_preview_lists_the_catalog_in_order(self):
        self.assertEqual(preview_keys(), catalog_keys())


if __name__ == '__main__':
    unittest.main()
