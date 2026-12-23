"""No `//` in a function with too many constants for REPENTOGON 2.0's LuaJIT.

REPENTOGON 2.0 (seen in 2.0.0-unstable-2) replaces the game's Lua 5.3 with a
LuaJIT fork that compiles `a // b` as `math.floor(a / b)` and keeps only 8 bits
of the index of the constant "floor". Past 256 constants in one function it
looks up another name in `math`, and the line fails: kronos.lua stopped loading
at its file scope, and every new room then raised an error for the missing
functions. `math.floor(a / b)` written out compiles correctly there.

LuaJIT's own constant list is out of reach offline, so each function is counted
from its Lua 5.3 bytecode: strings, inner functions and table constructors, the
kinds LuaJIT keeps in that list (at least as many as it does).
"""
import struct
import unittest
from pathlib import Path

import lupa.lua53

ROOT = Path(__file__).resolve().parents[1]
LIMIT = 250  # 256, less "math", "floor" and a margin
OP_NEWTABLE, OP_IDIV = 11, 19

LUA = lupa.lua53.LuaRuntime(encoding=None)
DUMP = LUA.eval(b'function(source, name) return string.dump(assert(load(source, name))) end')


class Chunk:
    """The functions of a Lua 5.3 binary chunk (ldump.c)."""

    def __init__(self, data):
        self.data = data
        self.int_size, self.size_size, self.code_size, self.integer_size, self.number_size = data[12:17]
        self.at = 17 + self.integer_size + self.number_size + 1
        self.functions = []  # (constants, lines with a //)
        self.function()

    def take(self, n):
        piece = self.data[self.at:self.at + n]
        self.at += n
        return piece

    def integer(self, size=None):
        return int.from_bytes(self.take(size or self.int_size), 'little')

    def string(self):
        size = self.integer(1)
        if size == 0xFF:
            size = self.integer(self.size_size)
        self.take(max(size - 1, 0))

    def function(self):
        self.string()
        self.take(2 * self.int_size + 3)
        code = [op & 0x3F for (op,) in struct.iter_unpack('<I', self.take(self.integer() * self.code_size))]
        strings = 0
        for _ in range(self.integer()):
            kind = self.integer(1)
            if kind in (4, 20):
                strings += 1
                self.string()
            else:
                self.take({0: 0, 1: 1, 3: self.number_size, 19: self.integer_size}[kind])
        self.take(2 * self.integer())
        inner = self.integer()
        for _ in range(inner):
            self.function()
        lines = [self.integer() for _ in range(self.integer())]
        for _ in range(self.integer()):
            self.string()
            self.take(2 * self.int_size)
        for _ in range(self.integer()):
            self.string()
        self.functions.append((strings + inner + code.count(OP_NEWTABLE),
                               [lines[i] for i, op in enumerate(code) if op == OP_IDIV]))


def broken_divisions(source, name='=test'):
    """[(line, constants)] of each `//` REPENTOGON 2.0 would miscompile."""
    chunk = Chunk(DUMP(source, name.encode()))
    assert chunk.at == len(chunk.data), 'the chunk was not read to its end'
    return sorted((line, constants) for constants, lines in chunk.functions if constants > LIMIT for line in lines)


class LuaJitFloorDivisionTests(unittest.TestCase):
    def test_the_check_sees_a_division_among_too_many_constants(self):
        # 128 fields set to 128 strings is where 2.0.0-unstable-2's own DLL fails.
        fields = lambda n: b''.join(b"T.k%d = 's%d'\n" % (i, i) for i in range(n))
        division = b'local a, b = 32, 2\nlocal c = a // b\n'
        self.assertEqual([line for line, _ in broken_divisions(b'T = {}\n' + fields(128) + division)], [131])
        self.assertEqual(broken_divisions(b'T = {}\n' + fields(60) + division), [])
        self.assertEqual(broken_divisions(b'T = {}\n' + fields(128) + division.replace(b'a // b', b'math.floor(a / b)')), [])
        # an inner function has its own constants
        self.assertEqual(broken_divisions(b'T = {}\n' + fields(128) + b'function T.f(a, b) return a // b end\n'), [])

    def test_no_module_divides_among_too_many_constants(self):
        problems = []
        for path in [ROOT / 'main.lua', *sorted((ROOT / 'scripts').rglob('*.lua'))]:
            source = path.read_bytes().removeprefix(b'\xef\xbb\xbf')
            name = path.relative_to(ROOT).as_posix()
            problems += [f'{name}:{line} ({constants} constants)'
                         for line, constants in broken_divisions(source, '@' + name)]
        self.assertEqual(problems, [], 'write math.floor(a / b) here')


if __name__ == '__main__':
    unittest.main()
