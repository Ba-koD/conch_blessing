"""Queue one in-game case in an active slot 1 test run and record only Isaac.

Use from the development checkout after following docs/workflows/run_bench.md.
The caller verifies the active run and supplies the Isaac window title. Never
targets the desktop, changes the game settings or sends window input.
"""
import argparse
import json
from pathlib import Path
import re
from subprocess import Popen, PIPE
from tempfile import mkdtemp
import time
from uuid import uuid4

from bench_evidence import memory, review

ROOT = Path(__file__).resolve().parents[1]
SAVE = ROOT.parents[1] / 'data/conch_blessing/save1.dat'
LOG = Path.home() / 'Documents/My Games/Binding of Isaac Repentance+/log.txt'


def append(path, payload):
    with path.open('r+b') as save:
        before = save.read()
        if b'__CBQ__' in before or not isinstance(json.loads(before), dict):
            raise RuntimeError('Save is busy or invalid')
        save.write(payload)
    return before


def withdraw(path, before, payload):
    with path.open('r+b') as save:
        if save.read() == before + payload:
            save.truncate(len(before))
            return True
    return False


def queue(cmd, output, timeout):
    with LOG.open(encoding='utf-8-sig', errors='replace') as lines:
        safe, detail = memory(lines)
        print(detail, flush=True)
        if not safe:
            raise RuntimeError('Insufficient evidence or Lua headroom')
        tag = 'bench-' + uuid4().hex
        payload = f'\n__CBQ__MSG|{tag}\n__CBQ__CMD|{cmd}\n'.encode()
        before = append(SAVE, payload)
        start = last = time.monotonic()
        marker = executed = warned = False
        partial = ''
        try:
            while time.monotonic() - start < timeout:
                data = lines.read()
                now = time.monotonic()
                if data:
                    last = now
                    output.write(data)
                    output.flush()
                    block = (partial + data).split('\n')
                    partial = block.pop()
                    for line in block:
                        if '[CB runtime] ' + tag in line:
                            marker = True
                        if '[CB runtime] Executing command: ' in line:
                            if executed or not marker or not line.endswith('Executing command: ' + cmd):
                                raise RuntimeError('Ambiguous queue, check the live log')
                            executed = True
                        if 'not enough memory' in line.lower() or '] Not started:' in line:
                            raise RuntimeError(line)
                        if executed and cmd == 'cb test status' and '[ConchTest] idle' in line:
                            return
                        if executed and '== ' + cmd + ' END:' in line:
                            print(line, flush=True)
                            return line
                if not executed and now-start > 10 and not warned:
                    print('No execution signal after 10 seconds', flush=True)
                    warned = True
                if (not executed and now-start > 15) or now-last > 20:
                    break
                time.sleep(0.1)
            raise TimeoutError('No fresh result for ' + cmd)
        finally:
            if not executed and not withdraw(SAVE, before, payload):
                print('Save changed. Check the log and queue before retrying.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('case', help='one case, e.g. "mjolnir techblood"')
    parser.add_argument('--title', required=True)
    parser.add_argument('--timeout', type=int, default=90)
    args = parser.parse_args()
    if not re.fullmatch(r'[a-z0-9_]+(?: [a-z0-9_]+)*', args.case) or not args.title.startswith('The Binding of Isaac:'):
        parser.error('Use a test name and the running Isaac window title')
    if args.case.split()[0] in ('status', 'stop', 'latest', 'list'):
        parser.error('Use a single registered case')
    if args.timeout < 16 or args.timeout > 900:
        parser.error('Timeout must be 16 to 900 seconds')
    initial = LOG.stat().st_size
    for _ in range(60):
        time.sleep(0.1)
        if LOG.stat().st_size > initial:
            break
    else:
        raise RuntimeError('Game log inactive')
    (ROOT / '.tmp').mkdir(exist_ok=True)
    folder = Path(mkdtemp(prefix='capture-', dir=ROOT / '.tmp'))
    print(folder, flush=True)
    video, log = folder / 'game.mp4', folder / 'game.log'
    with log.open('w', encoding='utf-8') as output, (folder/'ffmpeg.log').open('w') as errors:
        queue('cb test status', output, 16)
        command = ['ffmpeg', '-loglevel', 'warning', '-f', 'gdigrab', '-framerate', '120',
                   '-draw_mouse', '0', '-i', 'title=' + args.title, '-t', str(args.timeout+5),
                   '-vf', 'scale=960:540:flags=bilinear', '-an', '-threads', '6', '-c:v',
                   'libx264', '-preset', 'ultrafast', '-crf', '16', '-pix_fmt', 'yuv420p', str(video)]
        with Popen(command, stdin=PIPE, stderr=errors, creationflags=0x08000000) as proc:
            try:
                time.sleep(0.6)
                if proc.poll() is not None:
                    raise RuntimeError('Could not record Isaac, see ffmpeg.log')
                result = queue('cb test ' + args.case, output, args.timeout)
            finally:
                proc.communicate(b'q', timeout=15)
        if proc.returncode:
            raise RuntimeError('Recording failed')
    if 'VISUAL ' in log.read_text(encoding='utf-8'):
        review(video, log, 12)
    if not result or ' 0 FAIL, 0 SKIP ==' not in result:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
