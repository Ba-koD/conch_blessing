"""One seed hash for both engines a mod runs on (scripts/lib/seed_hash.lua).

REPENTOGON 2.0 runs mods on LuaJIT, whose numbers are doubles, exact only up to
2^53. The items' own hashes multiplied two 32-bit numbers there: 7,419 of 20,000
seeds became one value and Conch Pearl's 10% came up 43% of the time.
"""
import random
import re
import unittest
from pathlib import Path

from lupa.lua53 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
MASK = 0xFFFFFFFF
CONSTANTS = (0x85EBCA6B, 0xC2B2AE35, 0x27D4EB2D, 0x9E3779B9, 1274126177, 1103515245)
EDGES = (0, 1, 2, 65535, 65536, 65537, 0x7FFFFFFF, 0x80000000, 0xFFFF0000, MASK - 1, MASK)

# A product with a constant this large may pass 2^53. The ones left have a small
# other side, or are cosmetic and need no exact bits.
LARGE = 1 << 21
SMALL_PRODUCTS = {
    ("scripts/lib/seed_hash.lua", 0x9E3779B9),   # times a small count
    ("scripts/lib/seed_hash.lua", 374761393),    # times a grain's place
    ("scripts/lib/seed_hash.lua", 668265263),
    ("scripts/lib/seed_hash.lua", 2246822519),   # times a small salt
    ("scripts/items/familiars/hermit_crab.lua", 0x9E3779B1),  # times a crab's slot
    ("scripts/items/collectibles/wave.lua", 2654435761),      # a sound's pitch
}


def mix(value):
    h = value & MASK
    h = ((h ^ (h >> 16)) * 0x85EBCA6B) & MASK
    h = ((h ^ (h >> 13)) * 0xC2B2AE35) & MASK
    return h ^ (h >> 16)


def noise(seed, i, j, salt):
    h = (seed ^ (i * 374761393) ^ (j * 668265263) ^ (salt * 2246822519)) & 0x7FFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
    return (h ^ (h >> 16)) / 0x7FFFFFFF


class SeedHashTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        lua = LuaRuntime(unpack_returned_tuples=True)
        cls.lib = lua.execute((ROOT / "scripts/lib/seed_hash.lua").read_text(encoding="utf-8"))
        rng = random.Random(20261225)
        cls.seeds = [*EDGES, *(rng.getrandbits(32) for _ in range(20000))]

    def test_products_are_exact_with_doubles_as_with_integers(self):
        # Floats make Lua 5.3 work the way LuaJIT always does.
        multiply = self.lib.multiply
        for b in (*CONSTANTS, *EDGES):
            for a in (*EDGES, *self.seeds[:1500]):
                exact = a * b & MASK
                self.assertEqual(multiply(a, b), exact, (a, b))
                self.assertEqual(multiply(float(a), float(b)), exact, (a, b, "doubles"))
        self.assertLess(0xFFFF * MASK + 0xFFFF * 0x10000, 1 << 53)

    def test_seeds_hash_as_they_always_did_on_lua_5_3(self):
        lib = self.lib
        for seed in self.seeds:
            self.assertEqual(lib.forRng(seed), mix(seed) or 1)
        for n, seed in enumerate(self.seeds[:3000]):
            self.assertEqual(lib.roll(seed, 0x5A17, n % 40), mix(seed ^ 0x5A17 ^ (n % 40 * 0x9E3779B9)) / 2**32)
            self.assertEqual(lib.noise(seed, n % 32, n % 17, n % 14), noise(seed, n % 32, n % 17, n % 14))
        self.assertEqual(lib.roll(7, 3), lib.roll(7, 3, 0))
        self.assertEqual(lib.forRng(None), 1)

    def test_a_tenth_of_the_seeds_roll_under_a_tenth(self):
        rolls = [self.lib.roll(seed, 0) for seed in range(1, 20001)]
        self.assertAlmostEqual(sum(roll < 0.1 for roll in rolls) / len(rolls), 0.1, delta=0.01)
        self.assertEqual(len(set(rolls)), len(rolls))

    def test_no_module_multiplies_a_seed_itself(self):
        number = r"(0[xX][0-9a-fA-F]+|\d{7,})"
        product = re.compile(rf"\*\s*{number}|(?<![\w.]){number}\s*\*")
        found = set()
        for path in [ROOT / "main.lua", *(ROOT / "scripts").rglob("*.lua")]:
            name = path.relative_to(ROOT).as_posix()
            if name.startswith("scripts/dev/"):
                continue
            for line in path.read_text(encoding="utf-8").splitlines():
                for match in product.finditer(line.split("--")[0]):
                    constant = int(match[1] or match[2], 0)
                    if constant >= LARGE:
                        found.add((name, constant))
        self.assertEqual(found, SMALL_PRODUCTS, "use multiply() of scripts/lib/seed_hash.lua")


if __name__ == "__main__":
    unittest.main()
