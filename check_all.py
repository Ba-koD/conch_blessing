"""One offline gate for every agent and person: python check_all.py [--quick].

Runs, in order: the AGENTS.md size limit, the doc links (every repo path the
routing docs and `-- Decisions:` lines name exists), a compile of every runtime
Lua file, check_locale.py, generate_xml.py twice (the second run must change nothing) and
the unit tests. --quick skips the generator and the unit tests. Exits non-zero
when any step fails; every step runs even after an earlier failure.
"""
import argparse
import hashlib
import re
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent

# Codex reads 32 KiB of AGENTS.md and agy about 24 KB (measured 2026-12-15);
# 16 KB leaves room for both.
AGENTS_LIMIT = 16 * 1024

GENERATED = [
    'content/items.xml', 'content/itempools.xml', 'content/entities2.xml',
    'content/costumes2.xml', 'content/pocketitems.xml', 'content/gfx/ui_cardfronts.anm2',
    'content/gfx/death_items.anm2', 'content/gfx/death_items.png', 'scripts/version.lua',
]


def check_agents_size():
    size = (ROOT / 'AGENTS.md').stat().st_size
    if size > AGENTS_LIMIT:
        return False, f'AGENTS.md is {size} bytes, over {AGENTS_LIMIT}: move detail to docs/rules or a subject doc'
    return True, f'AGENTS.md {size}/{AGENTS_LIMIT} bytes'


# Repo paths that must exist when a routing doc or a module's Decisions line
# names them, and Markdown links, which resolve against the doc's own folder. content/ and resources/ are left out (rules name where new files
# go), and so are bare file names (their folder comes from the sentence).
DOC_PATH = re.compile(r'`((?:docs|scripts|tests|\.githooks|\.github)/[^`\s]+)`')
MD_LINK = re.compile(r'\]\(([^)\s]+)\)')


def check_doc_links():
    docs = [ROOT / 'AGENTS.md']
    for folder in ('docs/rules', 'docs/workflows', 'docs/systems', 'docs/items'):
        docs += sorted((ROOT / folder).glob('*.md'))
    missing = []
    for doc in docs:
        for match in DOC_PATH.finditer(doc.read_text(encoding='utf-8')):
            ref = match.group(1).rstrip('.,:;)')
            if any(c in ref for c in '<>*{}|$'):
                continue
            ref = ref.split('#')[0]
            if not (ROOT / ref).exists():
                missing.append(f'{doc.relative_to(ROOT).as_posix()}: {ref}')
        for match in MD_LINK.finditer(doc.read_text(encoding='utf-8')):
            target = match.group(1).split('#')[0]
            if not target or '://' in target or target.startswith('mailto:'):
                continue
            # A Markdown link resolves against the folder of the doc that holds it.
            if not (doc.parent / target).exists():
                missing.append(f'{doc.relative_to(ROOT).as_posix()}: link ({match.group(1)})')
    modules = sorted((ROOT / 'scripts').rglob('*.lua'))
    for path in modules:
        for line in path.read_text(encoding='utf-8-sig').splitlines()[:3]:
            if line.startswith('-- Decisions:'):
                for ref in re.findall(r'docs/[\w./-]+\.md', line):
                    if not (ROOT / ref).exists():
                        missing.append(f'{path.relative_to(ROOT).as_posix()}: {ref}')
    if missing:
        return False, 'missing paths:\n' + '\n'.join(missing)
    return True, f'{len(docs)} docs and {len(modules)} modules name only existing paths'


def check_lua_compile():
    try:
        import lupa
    except ImportError:
        return False, 'lupa is not installed (python -m pip install lupa)'
    runtime_cls = getattr(getattr(lupa, 'lua53', None), 'LuaRuntime', None) or lupa.LuaRuntime
    lua = runtime_cls()
    compile_chunk = lua.eval('function(src, name) local f, err = load(src, name) return err end')
    files = sorted((ROOT / 'scripts').rglob('*.lua')) + [ROOT / 'main.lua']
    errors = []
    for path in files:
        err = compile_chunk(path.read_text(encoding='utf-8-sig'), '@' + path.relative_to(ROOT).as_posix())
        if err:
            errors.append(str(err))
    if errors:
        return False, '\n'.join(errors)
    return True, f'{len(files)} Lua files compile'


def run(cmd):
    proc = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, encoding='utf-8', errors='replace')
    return proc.returncode, (proc.stdout or '') + (proc.stderr or '')


def check_locale():
    code, out = run([sys.executable, 'check_locale.py'])
    tail = '\n'.join(out.strip().splitlines()[-5:])
    return code == 0, tail or 'check_locale.py passed'


def digest():
    out = {}
    for rel in GENERATED:
        path = ROOT / rel
        out[rel] = hashlib.sha256(path.read_bytes()).hexdigest() if path.exists() else None
    return out


def check_generator():
    before = digest()
    code, out = run([sys.executable, 'generate_xml.py'])
    if code != 0:
        return False, 'generate_xml.py failed (Pillow installed?):\n' + '\n'.join(out.strip().splitlines()[-10:])
    first = digest()
    code, out = run([sys.executable, 'generate_xml.py'])
    if code != 0:
        return False, 'second generate_xml.py run failed:\n' + '\n'.join(out.strip().splitlines()[-10:])
    second = digest()
    unstable = [rel for rel in GENERATED if first[rel] != second[rel]]
    if unstable:
        return False, 'second generator run changed: ' + ', '.join(unstable)
    stale = [rel for rel in GENERATED if before[rel] != first[rel]]
    if stale:
        return True, 'generated files were stale and are now updated (commit them): ' + ', '.join(stale)
    return True, 'generated files up to date; second run changed nothing'


def check_unittests():
    code, out = run([sys.executable, '-m', 'unittest', 'discover', '-s', 'tests'])
    lines = out.strip().splitlines()
    summary = [l for l in lines if l.startswith(('Ran ', 'OK', 'FAILED'))]
    failures = [l for l in lines if l.startswith(('FAIL:', 'ERROR:'))]
    return code == 0, '\n'.join(failures[:20] + summary) or 'unit tests ran'


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--quick', action='store_true', help='skip the generator and the unit tests')
    args = parser.parse_args()
    steps = [('agents size', check_agents_size), ('doc links', check_doc_links),
             ('lua compile', check_lua_compile), ('locale', check_locale)]
    if not args.quick:
        steps += [('generator', check_generator), ('unit tests', check_unittests)]
    failed = 0
    for name, fn in steps:
        start = time.time()
        try:
            ok, detail = fn()
        except Exception as exc:  # a broken step is a failure, not a crash of the gate
            ok, detail = False, f'{type(exc).__name__}: {exc}'
        failed += 0 if ok else 1
        print(f"[{'PASS' if ok else 'FAIL'}] {name} ({time.time() - start:.1f}s)")
        for line in str(detail).splitlines():
            print('    ' + line)
    print(f"check_all: {len(steps) - failed}/{len(steps)} steps passed")
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
