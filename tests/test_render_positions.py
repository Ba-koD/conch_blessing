"""Entity render callbacks place their drawings with the scroll counted once.

`Isaac.WorldToScreen` already holds the camera's scroll, and the `offset` an
entity render callback passes is that scroll. Adding the offset to a
`WorldToScreen` position counts the scroll twice: invisible in a 1x1 room,
where the offset is zero, a whole scroll off in a large room (Mjolnir's strap
and crackle, Giveaway's "FREE!", Hemispatial Neglect's cut; user: "큰방에서 좀
깨지는경우가 많음", "근본적으로 왜 일어나는지 확인해서 기록해둬"). Inside such a
callback use `Isaac.WorldToRenderPosition(pos) + offset`
(ISAAC_DOCS_REFERENCE.md, Common Cautions).
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

FUNCTION = re.compile(r'^(\s*)(?:local\s+)?function\b[^(]*\(([^)]*)\)')
OFFSET = re.compile(r'\b(offset|renderOffset)\b')
FROM_SCREEN = re.compile(r'\b(\w+)\s*=\s*Isaac\.WorldToScreen\(')


def functions_with_offset(lines):
    """(first line index, body lines) of each function taking an `offset`."""
    for i, line in enumerate(lines):
        m = FUNCTION.match(line)
        if not m or not OFFSET.search(m.group(2)):
            continue
        indent = m.group(1)
        body = []
        for j in range(i + 1, len(lines)):
            if lines[j].startswith(indent + 'end') and not lines[j].startswith(indent + ' '):
                break
            body.append((j, lines[j]))
        yield body


def double_scroll_lines(text):
    """Line numbers (1-based) where a WorldToScreen position meets the offset."""
    found = []
    lines = text.replace('\r\n', '\n').split('\n')
    for body in functions_with_offset(lines):
        screen_vars = set()
        for j, line in body:
            code = line.split('--', 1)[0]
            m = FROM_SCREEN.search(code)
            if m:
                screen_vars.add(m.group(1))
                # `offset and WorldToRenderPosition(p) + offset or WorldToScreen(p)`: the
                # fallback with no offset, fine
                if 'WorldToRenderPosition' in code:
                    screen_vars.discard(m.group(1))
                continue
            if not OFFSET.search(code):
                continue
            if re.search(r'WorldToScreen\([^)]*\)\s*\+\s*\(?\s*(offset|renderOffset)', code):
                found.append(j + 1)
            elif any(re.search(r'\b%s\b' % re.escape(v), code) for v in screen_vars):
                found.append(j + 1)
    return found


class RenderPositionTests(unittest.TestCase):
    def test_the_check_sees_each_way_the_scroll_was_counted_twice(self):
        bad = [
            'function M.r(_, knife, offset)\n    local at = Isaac.WorldToScreen(knife.Position)\n'
            '    if offset then at = at + offset end\nend\n',
            'function M.r(_, p, offset)\n    local at = Isaac.WorldToScreen(p.Position)\n'
            '    s:Render(Vector(at.X + (offset and offset.X or 0), at.Y))\nend\n',
            'local function b(player, offset)\n    local anchor = Isaac.WorldToScreen(player.Position)\n'
            '    local x = anchor.X + offset.X\nend\n',
            'function M.r(_, e, renderOffset)\n    s:Render(Isaac.WorldToScreen(e.Position) + renderOffset)\nend\n',
        ]
        for text in bad:
            self.assertTrue(double_scroll_lines(text), text)
        good = [
            'function M.r(_, knife, offset)\n    local world = knife.Position\n'
            '    local at = offset and Isaac.WorldToRenderPosition(world) + offset or Isaac.WorldToScreen(world)\nend\n',
            'function M.r(_, e, offset)\n    s:Render(Isaac.WorldToRenderPosition(e.Position) + offset)\nend\n',
            'function M.r()\n    local at = Isaac.WorldToScreen(p) + offset\nend\n',  # no offset parameter
        ]
        for text in good:
            self.assertEqual(double_scroll_lines(text), [], text)

    def test_no_render_callback_adds_its_offset_to_a_world_to_screen_position(self):
        problems = []
        for path in sorted((ROOT / 'scripts').rglob('*.lua')):
            text = path.read_text(encoding='utf-8')
            if 'WorldToScreen' not in text:
                continue
            for n in double_scroll_lines(text):
                problems.append(f'{path.relative_to(ROOT).as_posix()}:{n}')
        self.assertEqual(problems, [], 'use Isaac.WorldToRenderPosition(pos) + offset in an entity render callback')


if __name__ == '__main__':
    unittest.main()
