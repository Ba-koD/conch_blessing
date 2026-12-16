"""Check a commit message against the git.intp.me convention used in this repository.

Used by .githooks/commit-msg and tests/test_commit_msg.py. Rules (docs/rules/release.md):
- title `Type: English title`, an allowed type, 25-30 characters after `Type: `,
  ASCII only, first word capitalized, no trailing period;
- exactly one blank line, then Korean `- ` bullets with no blank lines between them,
  each ending in a noun (never a verb ending such as 함, 됨, 습니다, 해요, 다, or a period);
- no AI markers or co-author trailers.
"""
import re
import sys

TYPES = ('Feat', 'Fix', 'Refactor', 'Perf', 'Docs', 'Style', 'Test', 'Build', 'CI',
         'Chore', 'Revert', 'Rename', 'Remove', 'Security')
TITLE = re.compile(r'^(' + '|'.join(TYPES) + r'): (.+)$')
HANGUL = re.compile('[가-힣]')
# Verb endings; nouns that merely end in the same syllable (포함, 필요) pass.
VERB_ENDING = re.compile('(습니다|니다|[해돼어아세에예]요|됨|[했한된됐었았였있없]다)$')
NOUNS_ENDING_IN_HAM = ('포함', '결함')
FORBIDDEN = re.compile(r'co-authored-by|generated with|claude|codex|chatgpt|gemini|copilot|antigravity|\U0001F916',
                       re.IGNORECASE)
SCISSORS = '# ------------------------ >8 ------------------------'


def clean(text):
    lines = []
    for line in text.replace('\r\n', '\n').split('\n'):
        if line.startswith(SCISSORS):
            break
        if line.startswith('#'):
            continue
        lines.append(line.rstrip())
    while lines and not lines[-1]:
        lines.pop()
    return lines


def problems(text):
    lines = clean(text)
    if not lines:
        return ['empty message']
    title = lines[0]
    # Git's own merge and autosquash messages are left alone.
    if title.startswith(('Merge ', 'fixup! ', 'squash! ', 'amend! ')):
        return []
    out = []
    m = TITLE.match(title)
    if not m:
        out.append(f'title must be "Type: English title" with Type one of {", ".join(TYPES)}: {title!r}')
    else:
        words = m.group(2)
        if not 25 <= len(words) <= 30:
            out.append(f'title text after "Type: " must be 25-30 characters, got {len(words)}: {words!r}')
        if not words.isascii():
            out.append('title must be English (ASCII)')
        if not words[:1].isupper():
            out.append('title text must start with a capital letter')
        if words.endswith('.'):
            out.append('title must not end with a period')
    if len(lines) < 3 or lines[1] != '':
        out.append('title must be followed by exactly one blank line and a Korean bullet body')
    body = lines[2:]
    for i, line in enumerate(body, 3):
        if line == '':
            out.append(f'line {i}: no blank lines between bullets')
            continue
        if not line.startswith('- '):
            out.append(f'line {i}: every body line starts with "- ": {line!r}')
            continue
        if not HANGUL.search(line):
            out.append(f'line {i}: body lines are Korean: {line!r}')
        end = line.rstrip(')').rstrip()
        if end.endswith('.') or VERB_ENDING.search(end) or (end.endswith('함') and not end.endswith(NOUNS_ENDING_IN_HAM)):
            out.append(f'line {i}: end with a noun (추가, 수정, 제거, 적용 ...), not {end[-3:]!r}')
    for i, line in enumerate(lines, 1):
        if FORBIDDEN.search(line):
            out.append(f'line {i}: no AI markers or co-author trailers: {line!r}')
    return out


def main(path):
    with open(path, encoding='utf-8') as f:
        found = problems(f.read())
    if found:
        sys.stderr.write('commit-msg: message does not follow docs/rules/release.md\n')
        for p in found:
            sys.stderr.write('  - ' + p + '\n')
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1]))
