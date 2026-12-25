"""No handler that runs while the mod unloads may reach the sound or music
manager without asking for the engine first. On quit, Repentance+ without
REPENTOGON frees the game and its managers before it unloads the mods: Game()
is nil by then, and such a call crashes the process. Seen twice (Dragon's rain,
Plunder's Mega Blast). Follows calls by name; no engine claims."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
MANAGER = re.compile(r'\b(?:SFXManager|MusicManager|GetSoundIdByName|GetMusicIdByName)\s*\(')
START = re.compile(r'(?:local )?(?:function ([\w.:]+)|([\w.]+) = function)\b')
REQUIRE = re.compile(r'(?:local )?(?:\w+\.)*(\w+) = \w*[rR]equire\("scripts\.([\w.]+)"\)')
ALIAS = re.compile(r'(?:\w+\.)+(\w+) = (\w+\.\w+)$')
CALL = re.compile(r'(?:\b(\w+)[.:])?\b(\w+)\s*\(')
UNLOAD = re.compile(r'( *)[^{]*MC_PRE_MOD_UNLOAD,\s*(?:(function)\b|([\w.]+)\))')
GUARDED = re.compile(r'^( *)if Game\(\) then(?: [^\n]* end|\n.*?^\1end)$|if not Game\(\) then return\b.*', re.M | re.S)
# This scene ends on MC_PRE_GAME_EXIT, which comes before the engine goes.
ENDED_BEFORE = {'items/collectibles/jobs_blessing_scene.lua'}


class Source:
    """One file's top-level functions, required modules and unload handlers."""

    def __init__(self, text):
        self.lines = [line.split('--', 1)[0].rstrip() for line in text.splitlines()]
        self.functions, self.modules, self.handlers = {}, {}, []
        for i, line in enumerate(self.lines):
            if start := START.match(line):
                self.functions[re.split(r'[.:]', start[1] or start[2])[-1]] = self.block(i, 'end')
            elif module := REQUIRE.match(line):
                self.modules[module[1]] = module[2].replace('.', '/') + '.lua'
            elif alias := ALIAS.match(line):
                self.functions.setdefault(alias[1], alias[2] + '()')
            if 'MC_PRE_MOD_UNLOAD' in line and not line.lstrip().startswith('if '):
                unload = UNLOAD.match(line)
                # Registered in a way this does not read: the whole file answers for it.
                self.handlers.append('\n'.join(self.lines) if not unload
                                     else self.block(i, unload[1] + 'end)') if unload[2] else unload[3].split('.')[-1])

    def block(self, i, end):
        if self.lines[i].endswith('end') or self.lines[i].endswith('end)'):
            return self.lines[i]
        return '\n'.join(self.lines[i:self.lines.index(end, i) + 1])


def shipped():
    root = ROOT / 'scripts'
    return {path.relative_to(root).as_posix(): Source(path.read_text(encoding='utf-8-sig'))
            for path in sorted(root.rglob('*.lua')) if path.relative_to(root).parts[0] != 'dev'}


def handlers(sources):
    """(file, body) of every handler, registered in its module or in an item's row."""
    for name, source in sources.items():
        for body in source.handlers:
            yield name, body if ' ' in body else source.functions.get(body, '')
    for key, function in re.findall(r'preModUnload = "(\w+)\.(\w+)"', '\n'.join(sources['conch_blessing_items.lua'].lines)):
        owner = re.compile(rf'ConchBlessing\.{key}(?: =|\.{function} =)')
        for name, source in sources.items():
            if any(owner.match(line) for line in source.lines):
                yield name, source.functions.get(function, '')


def crash(sources, name, body):
    """The calls that lead from this handler to a manager with the engine gone, or None."""
    todo, seen = [((name,), name, body)], set()
    while todo:
        path, file, body = todo.pop()
        body = GUARDED.sub('', body)
        if MANAGER.search(body):
            return ' > '.join(path)
        for owner, call in CALL.findall(body):
            at = sources[file].modules.get(owner, file)
            if at in sources and call in sources[at].functions and (at, call) not in seen:
                seen.add((at, call))
                todo.append(((*path, call), at, sources[at].functions[call]))
    return None


class QuitUnloadTests(unittest.TestCase):
    def test_no_unload_handler_reaches_a_freed_manager(self):
        sources = shipped()
        found = list(handlers(sources))
        self.assertGreaterEqual(len(found), 20)
        self.assertTrue(all(body for _, body in found), 'a registered handler was not found')
        crashes = [crash(sources, name, body) for name, body in found if name not in ENDED_BEFORE]
        self.assertEqual([c for c in crashes if c], [], 'these crash the game on quit: ask `if Game() then` first')


if __name__ == '__main__':
    unittest.main()
