"""A file-level local function is called only below its definition.

Lua resolves a name to the enclosing local only after the `local` statement;
a function body above it that calls the name reads the global instead, which
is nil, and the error shows only in game (thor.lua's `surging` and `hash01`,
called by the surge's opening above their definitions, failed every update).
This scans every runtime module for such calls.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
STRING = re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'')
TOP_LOCAL_FUNCTION = re.compile(r'local function ([A-Za-z_]\w*)\s*\(')
TOP_LOCAL_VALUE = re.compile(r'local ([A-Za-z_]\w*)\s*=\s*function\b')
CALL = re.compile(r'(?<![\w.:])([A-Za-z_]\w*)\s*\(')


def code_of(line):
    """The line without string literals and its comment."""
    line = STRING.sub('""', line)
    return line.split('--', 1)[0]


def bound_names(code):
    """Names a line binds: locals, loop variables and function parameters."""
    names = set()
    for m in re.finditer(r'\blocal\s+(?:function\s+)?([\w\s,]+)', code):
        names.update(n.strip() for n in m.group(1).split('=')[0].split(',') if n.strip())
    for m in re.finditer(r'\bfor\s+([\w\s,]+?)\s+(?:in|=)', code):
        names.update(n.strip() for n in m.group(1).split(','))
    for m in re.finditer(r'\bfunction\b[\w.:\s]*\(([^)]*)\)', code):
        names.update(n.strip() for n in m.group(1).split(',') if n.strip())
    return names


def calls_before_definition(text):
    lines = [code_of(l) for l in text.replace('\r\n', '\n').split('\n')]
    defined = {}
    for i, line in enumerate(lines):
        m = TOP_LOCAL_FUNCTION.match(line) or TOP_LOCAL_VALUE.match(line)
        if m and m.group(1) not in defined:
            defined[m.group(1)] = i
    calls = [set(CALL.findall(line)) for line in lines]
    binds = [bound_names(line) for line in lines]
    found = []
    for name, at in defined.items():
        for i in range(at):
            # an earlier local, loop variable or parameter of that name may
            # be what the calls below it mean: the scan stops there
            if name in binds[i]:
                break
            if name in calls[i]:
                found.append((i + 1, name, at + 1))
                break
    return found


class LocalOrderTests(unittest.TestCase):
    def test_no_local_function_is_called_above_its_definition(self):
        problems = []
        for path in sorted((ROOT / 'scripts').rglob('*.lua')):
            for line, name, at in calls_before_definition(path.read_text(encoding='utf-8', errors='replace')):
                problems.append(f'{path.relative_to(ROOT)}:{line}: {name} is defined at line {at}')
        self.assertEqual(problems, [])

    def test_the_scan_finds_the_thor_case(self):
        text = '\n'.join([
            'local function struck(st)',
            '    if surging(st) then return 1 end',
            'end',
            'local function surging(st) return st.surge end',
        ])
        self.assertEqual(calls_before_definition(text), [(2, 'surging', 4)])

    def test_strings_parameters_and_forward_locals_are_not_calls(self):
        text = '\n'.join([
            'local seen',
            'local function a(isActive) note("seen (x)"); return isActive(1) and seen() end',
            'seen = function() end',
            'local function isActive(id) return id end',
        ])
        self.assertEqual(calls_before_definition(text), [])


if __name__ == '__main__':
    unittest.main()
