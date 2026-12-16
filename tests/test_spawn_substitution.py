"""No MC_PRE_ENTITY_SPAWN substitution may turn an entity into the empty effect
(1000.0, EffectVariant.EFFECT_NULL): the game has no config for it and crashes
("config for entity 1000.0 is missing"), seen twice (Plunder's monsters,
Mjolnir's knives)."""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
PATTERNS = [
    re.compile(r"EFFECT_NULL"),
    re.compile(r"\{\s*EntityType\.ENTITY_EFFECT\s*,\s*0\s*[,}]"),
    re.compile(r"\{\s*1000\s*,\s*0\s*[,}]"),
]


def code_lines(text):
    for number, line in enumerate(text.splitlines(), 1):
        code = line.split("--", 1)[0]
        if code.strip():
            yield number, code


class SpawnSubstitutionTests(unittest.TestCase):
    def test_nothing_is_spawned_as_the_empty_effect(self):
        found = []
        for path in sorted((ROOT / "scripts").rglob("*.lua")):
            if "lib" in path.relative_to(ROOT / "scripts").parts[:1]:
                continue
            for number, code in code_lines(path.read_text(encoding="utf-8", errors="replace")):
                if any(p.search(code) for p in PATTERNS):
                    found.append(f"{path.relative_to(ROOT)}:{number}: {code.strip()}")
        self.assertEqual(found, [], "empty effect (1000.0) substitution crashes the game")


if __name__ == "__main__":
    unittest.main()
