"""`%d` takes integers only: a float in it is a Lua error ("number has no
integer representation") the moment the value is not whole. The engine's
charge, stats, distances and lengths are floats, so `string.format` never
gives one to `%d`. Mjolnir's chargetrace bench died on a weapon charge of
16.5 in `%d`."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
# Engine values that are floats (call or field), as they appear in an argument.
FLOATS = re.compile(r":GetCharge\(|:Distance\(|:Length\(|\.(Damage|MaxFireDelay|TearRange|ShotSpeed|MoveSpeed|Luck"
                    r"|HitPoints|MaxHitPoints|SpriteScale|TearHeight|TearFallingSpeed)\b")
SPEC = re.compile(r"%[-+ #0]*\d*(?:\.\d+)?([a-zA-Z%])")
WHOLE = re.compile(r"math\.floor|math\.ceil|//|tostring|math\.tointeger")


def format_calls(text):
    """Yields (line, format string, [argument text]) for each string.format("...", ...)."""
    for match in re.finditer(r'string\.format\(\s*"((?:[^"\\]|\\.)*)"', text):
        depth, i, args, start = 1, match.end(), [], match.end()
        in_str = None
        while i < len(text) and depth > 0:
            c = text[i]
            if in_str:
                if c == "\\":
                    i += 1
                elif c == in_str:
                    in_str = None
            elif c in "\"'":
                in_str = c
            elif c in "([{":
                depth += 1
            elif c in ")]}":
                depth -= 1
                if depth == 0:
                    args.append(text[start:i])
            elif c == "," and depth == 1:
                args.append(text[start:i])
                start = i + 1
            i += 1
        yield text.count("\n", 0, match.start()) + 1, match.group(1), [a.strip() for a in args if a.strip()]


class LuaFormatFloatTests(unittest.TestCase):
    def test_no_engine_float_goes_to_percent_d(self):
        wrong = []
        for path in sorted((ROOT / "scripts").rglob("*.lua")):
            text = path.read_text(encoding="utf-8", errors="replace")
            for line, fmt, args in format_calls(text):
                specs = [s for s in SPEC.findall(fmt) if s != "%"]
                for spec, arg in zip(specs, args):
                    if spec in "di" and FLOATS.search(arg) and not WHOLE.search(arg):
                        wrong.append(f"{path.relative_to(ROOT)}:{line} %{spec} <- {arg[:80]}")
        self.assertEqual(wrong, [])

    def test_the_check_sees_the_chargetrace_bug(self):
        text = 'x = string.format("%d:%s%d%s", ctx.t, "P", w and w:GetCharge() or -1, "H")'
        (_, fmt, args), = list(format_calls(text))
        specs = [s for s in SPEC.findall(fmt) if s != "%"]
        flagged = [a for s, a in zip(specs, args) if s in "di" and FLOATS.search(a) and not WHOLE.search(a)]
        self.assertEqual(flagged, ["w and w:GetCharge() or -1"])


if __name__ == "__main__":
    unittest.main()
