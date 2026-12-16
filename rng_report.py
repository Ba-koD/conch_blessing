#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Generate the expected-value report for every RNG mechanic in Conch's Blessing.

Constants are parsed out of the Lua sources rather than copied here, so the report
follows the code. A constant that cannot be found is a hard error: a silent default
would quietly publish a wrong number.

Usage
-----
    python rng_report.py                          # markdown to stdout
    python rng_report.py --out docs/rng_report.md # write to a file
    python rng_report.py --samples 500000         # heavier Monte Carlo
    python rng_report.py --seed 1234              # different RNG stream

The companion in-game probe (`cb test rng` from scripts/dev/rng_probe.lua) samples the
real Lua functions. This script models the same expressions offline, so agreement
between the two is the actual check.
"""
from __future__ import annotations

import argparse
import io
import math
import os
import random
import re
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))

SRC = {
    "oral": "scripts/items/collectibles/oral_steroids.lua",
    "power": "scripts/items/collectibles/power_training.lua",
    "inject": "scripts/items/collectibles/injectable_steroids.lua",
    "void": "scripts/items/collectibles/void_dagger.lua",
    "soflam": "scripts/items/collectibles/soflam.lua",
    "ice": "scripts/items/collectibles/ice_breath.lua",
    "fire": "scripts/items/collectibles/fire_breath.lua",
    "money": "scripts/items/familiars/time_money.lua",
    "aminus": "scripts/items/trinkets/a_minus.lua",
    "crown": "scripts/items/trinkets/angels_crown.lua",
    "kronos": "scripts/items/collectibles/kronos.lua",
    "liveeye": "scripts/items/collectibles/live_eye.lua",
    "dragon": "scripts/items/collectibles/dragon.lua",
    "pearl": "scripts/items/collectibles/conch_pearl.lua",
    "tiger": "scripts/items/collectibles/tiger.lua",
    "underdog": "scripts/items/collectibles/underdog.lua",
    "landmine": "scripts/items/collectibles/landmine.lua",
    "giveaway": "scripts/items/collectibles/giveaway.lua",
    "patchnotes": "scripts/items/collectibles/patch_notes.lua",
    "plunder": "scripts/items/collectibles/plunder.lua",
    "jobs": "scripts/items/collectibles/jobs_blessing.lua",
    "mjolnir": "scripts/items/collectibles/mjolnir.lua",
}

_cache: dict[str, list[str]] = {}


def lines(key: str) -> list[str]:
    if key not in _cache:
        path = os.path.join(ROOT, SRC[key])
        with io.open(path, encoding="utf-8", errors="replace") as f:
            _cache[key] = f.read().splitlines()
    return _cache[key]


def const(key: str, name: str) -> tuple[float, str]:
    """Return (value, "file:line") for `name = <number>` in a Lua source."""
    pattern = re.compile(r"^\s*(?:local\s+)?" + re.escape(name) + r"\s*=\s*(-?[\d.]+)\s*,?")
    hits = [(float(m.group(1)), i + 1) for i, ln in enumerate(lines(key))
            if (m := pattern.match(ln))]
    if not hits:
        sys.exit(f"ERROR: constant {name!r} not found in {SRC[key]}")
    value, line_no = hits[0]
    return value, f"`{SRC[key]}:{line_no}`"


def fraction(key: str, name: str) -> tuple[float, str]:
    """Return (value, "file:line") for `name = <number>` or `name = <number> / <number>`."""
    pattern = re.compile(r"^\s*(?:local\s+)?" + re.escape(name) + r"\s*=\s*(-?[\d.]+)(?:\s*/\s*([\d.]+))?\s*,?")
    hits = [(m, i + 1) for i, ln in enumerate(lines(key)) if (m := pattern.match(ln))]
    if not hits:
        sys.exit(f"ERROR: constant {name!r} not found in {SRC[key]}")
    m, line_no = hits[0]
    value = float(m.group(1)) / float(m.group(2)) if m.group(2) else float(m.group(1))
    return value, f"`{SRC[key]}:{line_no}`"


def rolled_stats(key: str) -> list[str]:
    """Stat fields assigned from rollStat() in the item's roll table."""
    return re.findall(r"^\s*(\w+)\s*=\s*rollStat\(\)", "\n".join(lines(key)), re.M)


def applied_stats(key: str) -> list[str]:
    """Stat names actually handed to StatsAPI."""
    found = re.findall(r'SetItemAdditiveMultiplier\(\s*player\s*,\s*\w+\s*,\s*"(\w+)"',
                       "\n".join(lines(key)))
    out = []
    for name in found:
        if name not in out:
            out.append(name)
    return out


def cite(key: str, needle: str) -> str:
    for i, ln in enumerate(lines(key)):
        if needle in ln:
            return f"`{SRC[key]}:{i + 1}`"
    sys.exit(f"ERROR: snippet {needle!r} not found in {SRC[key]}")


def lua_list(key: str, name: str) -> tuple[list[float], str]:
    """Return ([numbers], "file:line") for `name = { n, n, ... }` on one line of a Lua source."""
    pattern = re.compile(r"^\s*(?:local\s+)?" + re.escape(name) + r"\s*=\s*\{([^}]*)\}")
    hits = [(m, i + 1) for i, ln in enumerate(lines(key)) if (m := pattern.match(ln))]
    if not hits:
        sys.exit(f"ERROR: list {name!r} not found in {SRC[key]}")
    m, line_no = hits[0]
    return [float(x) for x in m.group(1).split(",") if x.strip()], f"`{SRC[key]}:{line_no}`"


def const_table(key: str, name: str) -> list[tuple[str, float, str]]:
    """Return [(entry, value, "file:line")] for `local name = { [X.ENTRY] = n, ... }`."""
    src_lines = lines(key)
    start = next((i for i, ln in enumerate(src_lines)
                  if re.match(r"^\s*(?:local\s+)?" + re.escape(name) + r"\s*=\s*\{", ln)), None)
    if start is None:
        sys.exit(f"ERROR: table {name!r} not found in {SRC[key]}")
    rows = []
    for i in range(start + 1, len(src_lines)):
        ln = src_lines[i]
        if re.match(r"^\s*\}", ln):
            break
        m = re.match(r"^\s*\[[\w.]*?(\w+)\]\s*=\s*(-?[\d.]+)\s*,?", ln)
        if m:
            rows.append((m.group(1), float(m.group(2)), f"`{SRC[key]}:{i + 1}`"))
    if not rows:
        sys.exit(f"ERROR: table {name!r} in {SRC[key]} has no numeric entries")
    return rows


def const_list(key: str, name: str) -> tuple[list[str], str]:
    """Return ([entry, ...], "file:line") for `local name = { X.ENTRY, ... }`."""
    src_lines = lines(key)
    start = next((i for i, ln in enumerate(src_lines)
                  if re.match(r"^\s*(?:local\s+)?" + re.escape(name) + r"\s*=\s*\{", ln)), None)
    if start is None:
        sys.exit(f"ERROR: list {name!r} not found in {SRC[key]}")
    entries = []
    for ln in src_lines[start + 1:]:
        if re.match(r"^\s*\}", ln):
            break
        m = re.match(r"^\s*[\w.]*?(\w+)\s*,?\s*(?:--.*)?$", ln)
        if m:
            entries.append(m.group(1))
    if not entries:
        sys.exit(f"ERROR: list {name!r} in {SRC[key]} has no entries")
    return entries, f"`{SRC[key]}:{start + 1}`"


def pick_random_copies(copies: list, count: int, randint) -> list:
    """Transcribes kronos.lua pickRandomCopies: a partial Fisher-Yates shuffle,
    randint(n) returning 0..n-1 like RNG:RandomInt."""
    work = list(copies)
    n = len(work)
    picked = []
    for i in range(1, min(max(0, count), n) + 1):
        j = i + randint(n - i + 1)
        work[i - 1], work[j - 1] = work[j - 1], work[i - 1]
        picked.append(work[i - 1])
    return picked


# --------------------------------------------------------------------------- model
def roll_stat(lo: float, hi: float, rng: random.Random) -> float:
    """math.floor((math.random() * span + MIN) * 100) / 100"""
    return math.floor((rng.random() * (hi - lo) + lo) * 100) / 100


def roll_mean(lo: float, hi: float) -> float:
    """Truncating a continuous uniform to 2dp yields a discrete uniform over
    {lo, lo+0.01, ..., hi-0.01}, whose mean is (lo + hi - 0.01)/2."""
    return (lo + hi - 0.01) / 2


def table(headers: list[str], rows: list[list[str]]) -> list[str]:
    out = ["| " + " | ".join(headers) + " |",
           "|" + "|".join("---" for _ in headers) + "|"]
    out += ["| " + " | ".join(r) + " |" for r in rows]
    return out


_LO_HI = {
    "oral": ("MIN_MULTIPLIER", "MAX_MULTIPLIER"),
    "power": ("minMultiplier", "maxMultiplier"),
    "inject": ("minMultiplier", "maxMultiplier"),
}


_FACTOR = {
    "oral": "MIN_TOTAL_MULTIPLIER_FACTOR",
    "power": "minTotalMultiplierFactor",
    "inject": "minTotalMultiplierFactor",
}


def factor_name_of(key: str) -> str:
    return _FACTOR[key]


def lo_name_of(key: str) -> str:
    return _LO_HI[key][0]


def hi_name_of(key: str) -> str:
    return _LO_HI[key][1]


# -------------------------------------------------------------------------- report
def build(samples: int, seed: int) -> str:
    rng = random.Random(seed)
    md: list[str] = []
    w = md.append

    w("# Conch's Blessing - RNG expected values")
    w("")
    w(f"Generated by `rng_report.py` (seed {seed}). Constants are read from the Lua")
    w("sources at generation time; every figure cites the line it came from.")
    w("")
    w("Closed-form results are exact arithmetic and use no sampling. Only the")
    w(f"distribution tables are sampled, at {samples:,} draws each.")
    w("")

    rollers = [
        ("Oral Steroids", "oral", "MIN_MULTIPLIER", "MAX_MULTIPLIER", "on pickup", 4),
        ("Power Training", "power", "minMultiplier", "maxMultiplier", "on use", 5),
        ("Injectable Steroids", "inject", "minMultiplier", "maxMultiplier", "on use", 5),
    ]

    # 1 --------------------------------------------------------------------------
    w("## 1. Per-roll stat multiplier")
    w("")
    w("`value = math.floor((math.random() * span + MIN) * 100) / 100`")
    w("")
    w("Truncation to 2 decimals makes this a discrete uniform, so the mean is")
    w("`(min + max - 0.01) / 2` - a hundredth below the midpoint, not the midpoint.")
    w("")
    rows = []
    for label, key, lo_name, hi_name, trigger, nstats in rollers:
        lo, lo_cite = const(key, lo_name)
        hi, _ = const(key, hi_name)
        mc = sum(roll_stat(lo, hi, rng) for _ in range(samples)) / samples
        rows.append([label, f"{lo} - {hi}", trigger, str(nstats),
                     f"**{roll_mean(lo, hi):.4f}**", f"{mc:.4f}", lo_cite])
    w("\n".join(table(
        ["Item", "Range", "Trigger", "Stats rolled", "Exact E per stat", "Measured", "Source"],
        rows)))
    w("")
    w("### Per-stat coverage")
    w("")
    w("Every stat is an independent draw from the same distribution, so each one has the")
    w("same expected value. What differs per item is which rolled stats reach the player.")
    w("")
    audit = []
    for label, key, _, _, _, _ in rollers:
        rolled = rolled_stats(key)
        applied = {a.lower() for a in applied_stats(key)}
        for stat in rolled:
            live = stat.lower() in applied
            audit.append([label, stat, "yes" if live else "**no**",
                          f"{roll_mean(*(const(key, n)[0] for n in (lo_name_of(key), hi_name_of(key)))):.4f}"
                          if live else "-"])
    w("\n".join(table(["Item", "Rolled stat", "Applied?", "E if applied"], audit)))
    w("")
    dead = [(i, st) for i, st, ok, _ in audit if ok != "yes"]
    if dead:
        w("A rolled stat marked **no** is drawn, stored in the run save and then never")
        w("registered with StatsAPI. It still consumes an RNG draw and still shows up in")
        w("save data, so it reads as an active bonus that does nothing:")
        w("")
        for item, stat in dead:
            w(f"- **{item}** rolls `{stat}` and never applies it.")
        w("")

    # 2 --------------------------------------------------------------------------
    w("## 2. Stacking")
    w("")
    w("Rolls are registered one per stack with `SetItemAdditiveMultiplier`")
    w(f"({cite('oral', 'um:SetItemAdditiveMultiplier(player, ORAL_STEROIDS_ID')}).")
    w("Despite the name that call accumulates: StatsAPI stores `cumulative += value - 1`")
    w("and applies `effectiveM = 1 + cumulative`. So the applied total is")
    w("")
    w("    total = 1 + sum(m_i - 1)")
    w("")
    w("which is additive, matching the EID text.")
    w("")
    w("> The `totalDamage = totalDamage * m` product in each item file is **dead**: it is")
    w("> computed, clamped to the per-item minimum, formatted into a debug log and then")
    w("> discarded. Nothing reads it; the applied floor below is what protects the")
    w("> value.")
    w("")
    depths = [1, 2, 3, 5, 10]
    per_depth = max(1000, samples // 2)
    for label, key, lo_name, hi_name, _, _ in rollers:
        lo, _ = const(key, lo_name)
        hi, _ = const(key, hi_name)
        exact_roll = roll_mean(lo, hi)
        factor, factor_cite = const(key, factor_name_of(key))
        floor_value = lo * factor
        rows = []
        for n in depths:
            totals = []
            for _ in range(per_depth):
                total = 1.0
                for _ in range(n):
                    total += roll_stat(lo, hi, rng) - 1.0
                totals.append(max(floor_value, total))
            totals.sort()
            rows.append([
                f"x{n}",
                f"**{1 + n * (exact_roll - 1):.3f}**",
                f"{sum(totals) / len(totals):.3f}",
                f"{totals[len(totals) // 2]:.3f}",
                f"{sum(1 for t in totals if t < 1.0) / len(totals):.1%}",
                f"{sum(1 for t in totals if t <= floor_value) / len(totals):.1%}",
            ])
        w(f"### {label} (roll {lo} - {hi}, E per roll {exact_roll:.3f})")
        w("")
        w(f"Applied total is floored at `{lo:g} * {factor:g}` = **{floor_value:g}** ({factor_cite}).")
        w("")
        w("\n".join(table(
            ["Stacks", "Exact E", "Measured", "Median", "P(total < 1)", "P(at floor)"], rows)))
        w("")
        worst = 1 + depths[-1] * (lo - 1)
        w(f"Unfloored worst case at x{depths[-1]} would be `1 + 10*({lo} - 1)` = {worst:g}; "
          f"the floor holds it at {floor_value:g}.")
        w("")

    # 3 --------------------------------------------------------------------------
    base_pct, base_cite = const("inject", "baseInstantDeathPercent")
    inc_pct, _ = const("inject", "instantDeathPercentIncrement")
    red, red_cite = const("inject", "reductionAmount")
    w("## 3. Injectable Steroids - instant death")
    w("")
    w(f"`rollInstantDeath(pct, rng)` compares `RandomFloat() * 100 < pct` ({cite('inject', 'local function rollInstantDeath')}), where")
    w(f"`pct = {base_pct:g} + {inc_pct:g} * usesThisFloor` ({base_cite}), reset per floor and")
    w(f"reduced {red:g} per room clear, floored at the base ({red_cite}).")
    w("")
    w(f"The supplied use RNG draws continuously over [0,100), so each {red:g}% room-clear reduction")
    w("changes the actual chance. Unsupported RNG objects fall back to `math.random()`. Floor risk is saved globally across holders.")
    w("")
    rows, survive, exp_uses, certain = [], 1.0, 0.0, None
    for k in range(1, 1000):
        pct = min(100.0, base_pct + inc_pct * (k - 1))
        effective = pct / 100  # uniform [0,100) < pct
        exp_uses += survive
        if k <= 10:
            rows.append([str(k), f"{pct:g}%", f"{effective:.0%}",
                         f"{survive * effective:.2%}",
                         f"{1 - survive * (1 - effective):.2%}"])
        survive *= 1 - effective
        if certain is None and pct >= 100:
            certain = k
        if survive <= 0.0:
            break
    w("\n".join(table(
        ["Use #", "Raw pct", "Effective", "P(die here)", "Cumulative P(dead)"], rows)))
    w("")
    w(f"- Death becomes certain on use **{certain}** (the chance reaches 100%).")
    w(f"- Expected uses per floor before dying: **{exp_uses:.2f}** (ignoring room-clear decay).")
    w("")

    # 4 --------------------------------------------------------------------------
    w("## 4. Void Dagger proc chance")
    w("")
    w(f"`S = max(1, 30/(MaxFireDelay+1))`, `p = clamp((30-S)/100, 0.05, 1.0)`, then")
    w(f"`final = min(1.0, p * (1 + 0.1*Luck))` ({cite('void', 'local function computeProcChanceFromS')}).")
    w("Faster fire rate *lowers* the chance, down to the 5% floor.")
    w("")
    lucks = [0, 5, 10, 20]
    rows = []
    for d in (0, 1, 2, 3, 5, 7, 10, 15, 20):
        s = max(1.0, 30.0 / (d + 1.0))
        base = min(1.0, max(0.05, (30.0 - s) / 100.0))
        rows.append([str(d), f"{s:.2f}", f"{base:.1%}"] +
                    [f"{min(1.0, base * (1 + 0.1 * L)):.1%}" for L in lucks])
    w("\n".join(table(["MaxFireDelay", "Shots/s", "Base"] +
                      [f"Luck {L}" for L in lucks], rows)))
    w("")

    # 5 --------------------------------------------------------------------------
    sof_base, sof_cite = const("soflam", "baseProcPercent")
    sof_luck, _ = const("soflam", "luckProcPerPoint")
    w("## 5. Flat luck-scaled chances")
    w("")
    w(f"- SOFLAM target: `clamp({sof_base:g} + {sof_luck:g}*Luck, 0, 100)%` ({sof_cite})")
    w(f"- Ice Breath freeze: `clamp(Luck, 0, 100)%` ({cite('ice', 'local function getFreezeChance')})")
    w(f"- Fire Breath burn: `clamp(Luck*5, 0, 100)%` ({cite('fire', 'local function getBurnChance')})")
    w("")
    rows = []
    for L in (-5, 0, 1, 5, 10, 18, 20, 50, 100):
        rows.append([str(L),
                     f"{min(100, max(0, sof_base + sof_luck * L)):g}%",
                     f"{min(100, max(0, L)):g}%",
                     f"{min(100, max(0, L * 5)):g}%"])
    w("\n".join(table(["Luck", "SOFLAM", "Ice freeze", "Fire burn"], rows)))
    w("")
    w(f"Saturation points: SOFLAM at Luck {math.ceil((100 - sof_base) / sof_luck):g}, "
      "Fire Breath at Luck 20, Ice Breath at Luck 100.")
    w("")

    # 6 --------------------------------------------------------------------------
    w("## 6. Time = Money coin replacement")
    w("")
    w(f"The rolls are a sequential `if/elseif` ({cite('money', 'if rng:RandomFloat() < dimeP')}),")
    w("so each tier is conditional on the earlier ones failing. The configured")
    w("percentages are therefore inputs, not outcomes.")
    w("")
    tiers = [("dime", "probDime", 10), ("golden", "probGolden", 1),
             ("nickel", "probNickel", 5), ("lucky", "probLucky", 1)]
    per_point, _ = const("money", "luckMultiplierPerPoint")
    cap, cap_cite = const("money", "luckMultiplierCap")
    base_p = {name: const("money", key)[0] for name, key, _ in tiers}
    for L in (0, 5, 10, 30):
        mult = min(cap, max(1.0, 1 + per_point * L))
        remain, rows, ev = 1.0, [], 0.0
        for name, _, value in tiers:
            p = remain * base_p[name] * mult
            remain *= 1 - base_p[name] * mult
            ev += p * value
            rows.append([name, f"{base_p[name]:.0%}", f"**{p:.3%}**"])
        ev += remain * 1
        rows.append(["penny", "-", f"{remain:.3%}"])
        w(f"### Luck {L} (multiplier x{mult:g}, capped at x{cap:g} - {cap_cite})")
        w("")
        w("\n".join(table(["Coin", "Configured", "Actual"], rows)))
        w("")
        w(f"Expected value per dropped coin: **{ev:.4f}**")
        w("")

    # 7 --------------------------------------------------------------------------
    total_sum, sum_cite = const("aminus", "totalMultSum")
    min_per, _ = const("aminus", "minPerStat")
    stats = re.search(r"stats\s*=\s*\{([^}]*)\}", "\n".join(lines("aminus")))
    names = re.findall(r'"([^"]+)"', stats.group(1)) if stats else []
    if not names:
        sys.exit("ERROR: could not parse a_minus stats list")
    k = len(names)
    w("## 7. A- stat split")
    w("")
    w(f"{k} uniform weights are normalised and scale the budget left after the per-stat")
    w(f"minimum: `stat = {min_per:g} + w_i/sum(w) * ({total_sum:g} - {k}*{min_per:g})` ({sum_cite}).")
    w("By symmetry each share averages `1/{0}`, so every stat has the same mean.".format(k))
    w("")
    samples_a = {i: [] for i in range(k)}
    for _ in range(samples):
        weights = [max(1e-6, rng.random()) for _ in range(k)]
        s = sum(weights)
        for i in range(k):
            samples_a[i].append(min_per + weights[i] / s * (total_sum - min_per * k))
    exact = min_per + (total_sum - min_per * k) / k
    rows = []
    for i, name in enumerate(names):
        v = sorted(samples_a[i])
        rows.append([name, f"**{exact:.4f}**", f"{sum(v) / len(v):.4f}",
                     f"{v[len(v) // 2]:.3f}", f"{min(v):.3f} - {max(v):.3f}"])
    w("\n".join(table(["Stat", "Exact E", "Measured", "Median", "Observed range"], rows)))
    w("")
    w(f"The sum is always exactly {total_sum:g}; the per-stat bound is "
      f"[{min_per:g}, {min_per + total_sum - min_per * k:g}].")
    w("")

    # 8 --------------------------------------------------------------------------
    one_mod, one_cite = const("crown", "blessedChanceGolden")
    both_mod, both_cite = const("crown", "blessedChanceBoth")
    w("## 8. Angel's Crown blessed Treasure Room")
    w("")
    w("One roll per converted Treasure Room, seeded from the room's `SpawnSeed` so a")
    w("re-entry cannot reroll it. The draw is a bare comparison against a flat chance")
    w(f"({cite('crown', 'return rng:RandomFloat() < chance')}) and `RandomFloat()` is")
    w("uniform on `[0, 1)`, so the effective odds equal the configured ones: there is no")
    w("truncation and no sequential-branch loss here.")
    w("")
    w(f"- one modifier (golden trinket **or** Mom's Box): {one_mod:.0%} ({one_cite})")
    w(f"- both modifiers: {both_mod:.0%} ({both_cite})")
    w("")
    rows = []
    for label, chance in (("plain", 0.0), ("Mom's Box", one_mod),
                          ("golden", one_mod), ("golden + Mom's Box", both_mod)):
        hits = sum(1 for _ in range(samples) if rng.random() < chance)
        rows.append([label, f"**{chance:.1%}**", f"{hits / samples:.3%}"])
    w("\n".join(table(["Holder state", "Exact P", "Measured"], rows)))
    w("")
    w("Rooms roll independently, so over `n` converted Treasure Rooms the chance of at")
    w("least one blessing is `1 - (1 - p)^n`:")
    w("")
    rows = []
    for n in (1, 2, 3, 5, 8):
        rows.append([str(n),
                     f"{1 - (1 - one_mod) ** n:.1%}",
                     f"{1 - (1 - both_mod) ** n:.1%}"])
    w("\n".join(table(["Treasure Rooms", "one modifier", "both"], rows)))
    w("")

    # 9 --------------------------------------------------------------------------
    block = const_table("kronos", "PROJECTILE_BLOCK_PERCENT")
    per_stack, per_stack_cite = const("kronos", "SPAWN_CHANCE_PER_STACK")
    w("## 9. Kronos projectile block and blue fly / spider spawns")
    w("")
    w("Absorbed barrier familiars add a flat percentage per absorbed copy to one chance")
    w("of ignoring an enemy projectile hit, capped at 100% "
      f"({cite('kronos', 'return math.min(1, percent / 100)')}). The roll is")
    w("`RandomFloat() < chance` on the Kronos collectible RNG, uniform on `[0, 1)`, so the")
    w("effective odds equal the configured sum.")
    w("")
    rows = [[entry.replace("COLLECTIBLE_", ""), f"{value:g}%", where] for entry, value, where in block]
    w("\n".join(table(["Familiar", "Per copy", "Source"], rows)))
    w("")
    every_once = sum(v for _, v, _ in block)
    w(f"One copy of every listed familiar adds up to **{every_once:g}%**.")
    w("")
    rows = []
    for label, pct in (("one 1% familiar", 1.0), ("Sworn Protector + Psy Fly", 10.0),
                       ("every listed familiar once", every_once)):
        p = min(1.0, pct / 100)
        hits = sum(1 for _ in range(samples) if rng.random() < p)
        rows.append([label, f"**{p:.1%}**", f"{hits / samples:.3%}"])
    w("\n".join(table(["Absorbed", "Exact P", "Measured"], rows)))
    w("")
    w(f"Blue fly (Rotten Baby, 7 Seals) and blue spider (Juicy Sack, Sissy Longlegs) spawns")
    w(f"add {per_stack:.0%} per absorbed copy ({per_stack_cite}), capped at 100%. Each")
    w("physical attack claims one roll before the RNG, so a piercing tear or a beam rolls")
    w("once across all of its targets, and a familiar body (the spawned flies and spiders")
    w("themselves) cannot claim one.")
    w("")
    rows = []
    for stacks in (1, 2, 3):
        p = min(1.0, per_stack * stacks)
        hits = sum(1 for _ in range(samples) if rng.random() < p)
        rows.append([str(stacks), f"**{p:.0%}**", f"{hits / samples:.3%}"])
    w("\n".join(table(["Absorbed copies", "Exact P per attack", "Measured"], rows)))
    w("")

    # 10 -------------------------------------------------------------------------
    procs = const_table("kronos", "PROC_CHANCE_PERCENT")
    intervals = const_table("kronos", "CLEAR_REWARD_INTERVAL")
    paschal, paschal_cite = const("kronos", "PASCHAL_TEARS_PER_CLEAR")
    effects, effects_cite = const_list("kronos", "FLOOR_PICK_EFFECTS")
    w("## 10. Kronos chance effects, room-clear drops, GB Bug and floor picks")
    w("")
    w("Each chance effect adds its percentage per absorbed copy, capped at 100% "
      f"({cite('kronos', 'return math.min(1, stacked / 100)')}), rolled as")
    w("`RandomFloat() < chance` on the familiar's own collectible RNG. Attack procs claim one")
    w("roll per physical attack before the RNG; room-clear drops roll once per cleared room;")
    w("Dry Baby rolls once per hit taken.")
    w("")
    rows = []
    for entry, pct, where in procs:
        p1 = min(1.0, pct / 100)
        hits = sum(1 for _ in range(samples) if rng.random() < p1)
        rows.append([entry.replace("COLLECTIBLE_", ""), f"{pct:g}%", f"**{p1:.0%}**",
                     f"{hits / samples:.3%}", f"{min(1.0, 2 * pct / 100):.0%}",
                     f"{min(1.0, 3 * pct / 100):.0%}", where])
    w("\n".join(table(["Familiar", "Per copy", "1 copy", "Measured", "2 copies", "3 copies", "Source"], rows)))
    w("")
    w("Counter drops are not random: each cleared room advances a saved counter, and every")
    w("absorbed copy adds one drop when it reaches the interval.")
    w("")
    rows = [[entry.replace("COLLECTIBLE_", ""), f"{value:g}", f"{1 / value:.3f}", where]
            for entry, value, where in intervals]
    w("\n".join(table(["Familiar", "Rooms per drop", "Drops per room per copy", "Source"], rows)))
    w("")
    w(f"Paschal Candle adds {paschal:g} tears per copy for every room clear, uncapped "
      f"({paschal_cite}); it is stored as whole hundredths, so it never drifts.")
    w("")
    n_copies, n_pick = 6, 3
    counts = [0] * n_copies
    trials = max(1, samples // 4)
    for _ in range(trials):
        for idx in pick_random_copies(list(range(n_copies)), n_pick, lambda k: rng.randrange(k)):
            counts[idx] += 1
    spread = max(counts) / trials - min(counts) / trials
    w("GB Bug hands back `floor(N / 2)` of the `N` other absorbed copies, chosen without")
    w(f"replacement by a partial Fisher-Yates shuffle ({cite('kronos', 'local j = i + randomInt(n - i + 1)')}),")
    w(f"so each copy returns with probability `floor(N/2) / N`. With N = {n_copies} every copy")
    w(f"should return {n_pick / n_copies:.0%} of the time; over {trials} trials the per-copy rate")
    w(f"ranges {min(counts) / trials:.3%} to {max(counts) / trials:.3%} (spread {spread:.3%}).")
    w("")
    block_entries = [entry for entry, _, _ in const_table("kronos", "PROJECTILE_BLOCK_PERCENT")]
    pool = sorted(set(effects) | set(block_entries))
    w(f"Buddy in a Box / Lil Delirium draw one familiar per copy and floor, with replacement,")
    w(f"uniformly from {len(pool)} candidates: the {len(effects)} effect familiars in")
    w(f"`FLOOR_PICK_EFFECTS` ({effects_cite}) plus the {len(block_entries)} projectile-block familiars,")
    w(f"each at **{1 / len(pool):.3%}** per pick.")
    w("")
    pretty, pretty_cite = const("kronos", "PRETTY_FLY_BLOCK_PERCENT")
    altar, altar_cite = const("kronos", "ALTAR_MAX_SACRIFICES")
    w("Temporary familiars reuse the same draws. A Pretty Fly pill fly absorbed under")
    w(f"REPENTOGON adds **{pretty:g}%** to the projectile block above ({pretty_cite}). When The Twins")
    w("duplicates, it picks one absorbed effect familiar uniformly with its trinket RNG. Sacrificial")
    w(f"Altar takes up to {altar:g} copies ({altar_cite}), owned familiars first and the rest from the")
    w("absorbed pool through the same partial Fisher-Yates draw as GB Bug.")
    w("")

    # 11 -------------------------------------------------------------------------
    base, base_cite = const("liveeye", "missForgiveBaseChance")
    per_luck, per_luck_cite = const("liveeye", "missForgiveLuckBonus")
    w("## 11. Live Eye miss forgiveness")
    w("")
    w(f"A tear that misses lowers the damage multiplier unless a roll forgives it: base {base:.0%}")
    w(f"({base_cite}; the user removed the 50% base on 2026-12-02) plus {per_luck:.0%} per point of luck")
    w(f"({per_luck_cite}), clamped to `[0, 1]`")
    w(f"({cite('liveeye', 'return math.max(0, math.min(1, chance))')}). The roll is `RandomFloat() < chance` on")
    w("the Live Eye collectible RNG of the tear's owner, so the effective odds equal the formula.")
    w("")
    rows = []
    for luck in (-10, -5, -2, 0, 1, 3, 5, 8, 10, 15, 20):
        p = max(0.0, min(1.0, base + per_luck * luck))
        hits = sum(1 for _ in range(samples) if rng.random() < p)
        rows.append([str(luck), f"**{p:.0%}**", f"{hits / samples:.3%}"])
    w("\n".join(table(["Luck", "Exact P (no loss)", "Measured"], rows)))
    w("")

    # 12 -------------------------------------------------------------------------
    chance, chance_cite = const("dragon", "twisterChance")
    limit, limit_cite = const("dragon", "twisterLimit")
    min_copies, min_cite = const("dragon", "twisterMinCopies")
    divisor, divisor_cite = const("dragon", "tearsDivisor")
    w("## 12. Dragon bolts and twisters")
    w("")
    w(f"Bolts are not random in number: while enemies are present they strike tears / {int(divisor)} x copies held")
    w(f"times a second ({divisor_cite}), from the tears stat `30 / (MaxFireDelay + 1)`, without counting shots.")
    w(f"With {int(min_copies)} or more copies ({min_cite}) each strike rolls `RandomFloat() < {chance}`")
    w(f"({chance_cite}) on the holder's Dragon collectible RNG and rises as a twister instead, unless")
    w(f"{int(limit)} twisters already stand ({limit_cite}). The roll is a single draw, so the odds equal the constant.")
    w("")
    rows = []
    for copies, standing in ((1, 0), (2, 0), (3, 0), (2, int(limit) - 1), (2, int(limit))):
        p = chance if copies >= min_copies and standing < limit else 0.0
        hits = sum(1 for _ in range(samples) if copies >= min_copies and standing < limit and rng.random() < chance)
        rows.append([str(copies), str(standing), f"**{p:.0%}**", f"{hits / samples:.3%}"])
    w("\n".join(table(["Copies", "Twisters standing", "Exact P (twister)", "Measured"], rows)))
    w("")
    rows = []
    for delay in (10, 7, 5, 2):
        sps = 30 / (delay + 1)
        rows.append([str(delay), f"{sps:.2f}", f"{sps / divisor:.2f}", f"{2 * sps / divisor:.2f}"])
    w("\n".join(table(["MaxFireDelay", "Tears stat", "Strikes/s, 1 copy", "Strikes/s, 2 copies"], rows)))
    w("")
    base, base_cite = const("dragon", "boltHitBase")
    per, per_cite = const("dragon", "boltHitPerLuck")
    floor_, floor_cite = const("dragon", "boltHitMin")
    w("Each strike is aimed at a random enemy and catches it when its fourth roll (after the enemy,")
    w(f"angle and distance) is `RandomFloat() < clamp({base:g} + {per:g} * Luck, {floor_:g}, 1)` on the holder's")
    w(f"Dragon RNG ({base_cite}, {per_cite}, {floor_cite}); a miss lands just past the bolt's reach.")
    w("")
    rows = []
    for luck in (-10, -5, 0, 1, 3, 5, 7, 9, 10, 15):
        p = max(floor_, min(1.0, base + per * luck))
        hits = sum(1 for _ in range(samples) if rng.random() < p)
        rows.append([str(luck), f"**{p:.0%}**", f"{hits / samples:.3%}"])
    w("\n".join(table(["Luck", "Exact P (catches its enemy)", "Measured"], rows)))
    w("")
    w(f"Always on target from Luck {math.ceil(round((1 - base) / per, 9)):g}; at most "
      f"{floor_:.0%} below Luck {math.floor(round((floor_ - base) / per, 9)):g}.")
    w("")

    # 13 -------------------------------------------------------------------------
    chance, chance_cite = const("pearl", "convertChance")
    redraws, redraws_cite = const("pearl", "maxRedraws")
    w("## 13. Conch Pearl")
    w("")
    w("While any living player holds it, every collectible an item pool draws is checked in")
    w("`MC_POST_GET_COLLECTIBLE`. Quest items and this mod's own items stay. A quality 0-1 result is drawn")
    w(f"again from the same pool, up to {int(redraws)} times ({redraws_cite}), so it never appears. If the")
    w("pool runs out on the way (the last redraw is Breakfast, the engine's empty-pool item), Breakfast")
    w("appears, as with Sacred Orb; if every redraw is still some other quality 0-1 item, one of this mod's")
    w("items appears instead. A quality 2 result rolls")
    w(f"`RandomFloat() < min(1, {chance:g} x copies)` ({chance_cite}) on an RNG seeded from the draw's own seed,")
    w("where copies counts every living player's copies together, and becomes one of this mod's items,")
    w("picked uniformly from the candidates listed for that pool (any candidate when the pool lists none).")
    w("The roll is a single draw, so the odds equal that expression.")
    w("")
    rows = []
    for quality in range(5):
        if quality <= 1:
            exact = "redrawn (never shown)"
        elif quality == 2:
            exact = f"**{chance:.0%} per copy held**"
        else:
            exact = "0%"
        rows.append([str(quality), exact])
    w("\n".join(table(["Drawn quality", "Exact P (becomes one of ours)"], rows)))
    w("")
    rows = []
    for copies in (1, 2, 3, 5, 10, 12):
        p = min(1.0, chance * copies)
        hits = sum(1 for _ in range(samples) if rng.random() < p)
        rows.append([str(copies), f"**{p:.0%}**", f"{hits / samples:.3%}"])
    w("\n".join(table(["Copies held", "Exact P (a quality 2 draw becomes one of ours)", "Measured"], rows)))
    w("")

    # 14 -------------------------------------------------------------------------
    per_copy, per_copy_cite = fraction("tiger", "chancePerCopy")
    mult, mult_cite = const("tiger", "damageMultiplier")
    fear, fear_cite = const("tiger", "fearFrames")
    w("## 14. Tiger")
    w("")
    w("When an enemy dies from damage (HP at or below 0 in `MC_POST_ENTITY_KILL`) and the last hit it took")
    w("belongs to a living holder, that holder rolls `RandomFloat() < min(1, chancePerCopy x copies)`")
    w(f"with chancePerCopy = {per_copy:.6g} ({per_copy_cite}) on their Tiger collectible RNG, copies being their own.")
    w("A kill by a 창귀's explosion is the holder's kill too, so it rolls again. A raised 창귀 hits each")
    w(f"enemy its explosion reaches once for {mult:g}x the holder's damage ({mult_cite}) and fears it for")
    w(f"{int(fear)} updates ({fear_cite}), three seconds. The roll is a single draw, so the odds equal that expression.")
    w("")
    rows = []
    for copies in (1, 2, 3, 4):
        p = min(1.0, per_copy * copies)
        hits = sum(1 for _ in range(samples) if rng.random() < p)
        rows.append([str(copies), f"**{p:.2%}**", f"{hits / samples:.3%}"])
    w("\n".join(table(["Copies held", "Exact P (a kill raises a 창귀)", "Measured"], rows)))
    w("")

    # 15 -------------------------------------------------------------------------
    weights, weights_cite = lua_list("underdog", "weights")
    per_copy, per_copy_cite = const("underdog", "peeksPerCopy")
    w("## 15. Underdog")
    w("")
    w("While a living player holds it (and nobody holds Conch Pearl), `MC_PRE_GET_COLLECTIBLE` answers every")
    w("item pool draw itself. It peeks the same pool with `decrease = false`, so nothing is taken out, up to")
    w(f"{per_copy:g} x n times ({per_copy_cite}), n being the copies the living players hold together. A peek of")
    w(f"quality q is kept when `RandomFloat() < (w_q / w_0)^n`, with w = {', '.join(f'{x:g}' for x in weights)} for quality")
    w(f"0-4 ({weights_cite}); quality above 4 counts as 4 and below 0 as 0. When no peek is kept the last one is")
    w("the answer. Breakfast is an item where the pool lists it and the engine's empty-pool answer elsewhere,")
    w("which is left to the engine. Only the kept item is taken out when the draw takes one. With c_q the")
    w("weight share of quality q in the pool, k_q = (w_q / w_0)^n and a = sum c_q k_q, the answer is quality q")
    w("with P_q = (c_q k_q / a)(1 - (1 - a)^N) + (1 - a)^(N - 1) c_q (1 - k_q), N the peek limit. Without the")
    w("limit this is c_q w_q^n / sum c w^n: every weight multiplied by its quality's multiplier to the power n.")
    w("The shares c below are the vanilla pools' (extracted itempools.xml, collectibles only).")
    w("")
    profiles = [("treasure", (0.147, 0.359, 0.276, 0.186, 0.034)),
                ("angel", (0.0, 0.272, 0.203, 0.423, 0.102)),
                ("planetarium", (0.091, 0.0, 0.455, 0.455, 0.0))]
    rows = []
    for name, shares in profiles:
        for n in (1, 2, 3, 4):
            limit = int(per_copy) * n
            keep = [(x / weights[0]) ** n for x in weights]
            a = sum(c * k for c, k in zip(shares, keep))
            exact = [(c * k / a) * (1 - (1 - a) ** limit) + (1 - a) ** (limit - 1) * c * (1 - k)
                     for c, k in zip(shares, keep)]
            raw = [c * x ** n for c, x in zip(shares, weights)]
            ideal = [r / sum(raw) for r in raw]
            cumulative = []
            total = 0.0
            for c in shares:
                total += c
                cumulative.append(total)
            counts = [0] * 5
            peeks = 0
            for _ in range(samples):
                q = 4
                for _i in range(limit):
                    x = rng.random()
                    q = next(idx for idx, edge in enumerate(cumulative) if x < edge or idx == 4)
                    peeks += 1
                    if rng.random() < keep[q]:
                        break
                counts[q] += 1
            rows.append([name, str(n), "/".join(f"{e:.1%}" for e in exact),
                         "/".join(f"{x / samples:.1%}" for x in counts),
                         "/".join(f"{e:.1%}" for e in ideal),
                         f"{(1 - a) ** limit:.2e}", f"{peeks / samples:.2f}"])
    w("\n".join(table(["Pool", "Copies n", "Exact P (quality 0/1/2/3/4)", "Measured",
                        "Weights x w^n", "P (fallback)", "Peeks per draw"], rows)))
    w("")

    # 16 -------------------------------------------------------------------------
    dud, dud_cite = const("landmine", "dudChance")
    flags, flags_cite = const("landmine", "synergyChance")
    w("## 16. Landmine")
    w("")
    w("Every mine is laid with a seed of its own (the next value of its tear's RNG, else a fresh one).")
    w(f"Its first `RandomFloat()` makes it a dud (a real bomb) when below dudChance = {dud:g} ({dud_cite}); its second")
    w(f"picks one of the ten bomb synergies besides Bobby-Bomb's, each owning synergyChance = {flags:g}")
    w(f"({flags_cite}) of it in order (Bomber Boy, Hot, Bob's Curse, Sad, Scatter, Brimstone, Ghost, Sticky,")
    w("Butt, Nancy). The mine carries that one flag when the holder's bombs have it (Nancy Bombs' tenth gives")
    w("one of the other nine at random), so a held synergy rides on one mine in ten. Bobby-Bomb's legs need no")
    w("roll and stay on every mine. Each roll is a single draw, and the two are independent draws of one seed.")
    w("A holder of Nancy Bombs skips the second roll: every held synergy rides on every mine, plus one of the")
    w("nine at random from the mine's seed, and the synergy lines' %LANDMINE_SYNERGY% reads 100%.")
    w("")
    rows = []
    hits = sum(1 for _ in range(samples) if rng.random() < dud)
    rows.append(["a dud", f"**{dud:.0%}**", f"{hits / samples:.3%}"])
    counts = [0] * 10
    for _ in range(samples):
        slot = int(rng.random() / flags)
        if slot < 10:
            counts[slot] += 1
    rows.append(["on a given synergy's tenth", f"**{flags:.0%}** each",
                 "/".join(f"{c / samples:.1%}" for c in counts)])
    w("\n".join(table(["A mine is", "Exact P", "Measured"], rows)))
    w("")

    # 17 -------------------------------------------------------------------------
    free, free_cite = const("giveaway", "freeChance")
    salt_line = [(i + 1, m.group(1)) for i, ln in enumerate(lines("giveaway"))
                 if (m := re.match(r"^\s*salt\s*=\s*(0x[0-9a-fA-F]+)\s*,", ln))]
    if not salt_line:
        sys.exit("ERROR: constant 'salt' not found in " + SRC["giveaway"])
    salt = int(salt_line[0][1], 16)
    salt_cite = f"`{SRC['giveaway']}:{salt_line[0][0]}`"

    def giveaway_roll(seed: int) -> float:
        h = (seed ^ salt) & 0xFFFFFFFF
        h = ((h ^ (h >> 16)) * 0x85EBCA6B) & 0xFFFFFFFF
        h = ((h ^ (h >> 13)) * 0xC2B2AE35) & 0xFFFFFFFF
        h ^= h >> 16
        return h / 4294967296

    w("## 17. Giveaway")
    w("")
    w("A pickup for sale is judged once, the first time it is on sale while a living player holds Giveaway: it is")
    w(f"given away (free until the room is left) when its own roll is below freeChance = {free:g} ({free_cite})")
    w("times the copies every living player holds together, at most 1. The roll is the pickup's seed mixed with")
    w(f"salt = {salt_line[0][1]} ({salt_cite}) through the same 32-bit finaliser as Conch Pearl's seed mix, then")
    w("divided by 2^32, so the same item always rolls the same. A pickup laid with a seed the room already judged")
    w("(the shop's Restock machine lays each slot with the same seed every time) also mixes in how many came before")
    w("on that seed (times 0x9e3779b9), so it rolls anew; the first judgment of a seed is the plain roll modelled")
    w("below over random 32-bit seeds (as the engine hands out) and over small sequential ones.")
    w("")
    rows = []
    random_seeds = [rng.getrandbits(32) for _ in range(samples)]
    small_seeds = range(1, samples + 1)
    for n in (1, 2, 3, 4, 5, 6):
        chance = min(1.0, free * n)
        a = sum(1 for x in random_seeds if giveaway_roll(x) < chance) / samples
        b = sum(1 for x in small_seeds if giveaway_roll(x) < chance) / samples
        rows.append([str(n), f"**{chance:.0%}**", f"{a:.3%}", f"{b:.3%}"])
    w("\n".join(table(["Copies held", "Exact P (free)", "Measured, random seeds", "Measured, seeds 1.."], rows)))
    w("")

    # 18 -------------------------------------------------------------------------
    pn = lines("patchnotes")
    specials = [(i + 1, m.group(1), float(m.group(2))) for i, ln in enumerate(pn)
                if (m := re.match(r'^\s*\{ key = "([a-z_]+)", chance = ([0-9.]+) \},', ln))]
    if len(specials) != 8:
        sys.exit("ERROR: expected 8 special patches in " + SRC["patchnotes"])
    pn_salt = [(i + 1, m.group(1)) for i, ln in enumerate(pn)
               if (m := re.match(r"^\s*salt\s*=\s*(0x[0-9a-fA-F]+)\s*,", ln))]
    if not pn_salt:
        sys.exit("ERROR: constant 'salt' not found in " + SRC["patchnotes"])
    psalt = int(pn_salt[0][1], 16)
    up, up_cite = const("patchnotes", "up")
    down, down_cite = const("patchnotes", "down")
    picks, picks_cite = const("patchnotes", "picks")
    stats = 6

    def pn_roll(seed: int, n: int) -> float:
        h = (seed ^ psalt ^ (n * 0x9E3779B9)) & 0xFFFFFFFF
        h = ((h ^ (h >> 16)) * 0x85EBCA6B) & 0xFFFFFFFF
        h = ((h ^ (h >> 13)) * 0xC2B2AE35) & 0xFFFFFFFF
        h ^= h >> 16
        return h / 4294967296

    def pn_kind(value: float) -> str:
        edge = 0.0
        for _, key, chance in specials:
            edge += chance
            if value < edge:
                return key
        return "patch"

    w("## 18. Patch Notes")
    w("")
    w("Every new floor each holder gets a patch from a roll of the floor's stage seed mixed with the holder's InitSeed")
    w(f"(salt = {pn_salt[0][1]}, `{SRC['patchnotes']}:{pn_salt[0][0]}`, the same 32-bit finaliser as Giveaway, with the")
    w("draw number times 0x9e3779b9 mixed in): draw 0 picks the kind, a special patch by its chance and an ordinary")
    w(f"patch otherwise. An ordinary patch rolls picks = {picks:g} ({picks_cite}) different stats of six, luck included,")
    w(f"each up (x{up:g}, {up_cite}) or down (x{down:g}, {down_cite}) on a draw of its own below or above one half, so a")
    w(f"patch averages x{(up + down) / 2:g}. A special with nothing to act on becomes an ordinary patch, which the table")
    w("does not count.")
    w("")
    seeds = [rng.getrandbits(32) for _ in range(samples)]
    counts: dict[str, int] = {}
    for x in seeds:
        k = pn_kind(pn_roll(x, 0))
        counts[k] = counts.get(k, 0) + 1
    rows = []
    for line, key, chance in specials:
        rows.append([key, f"**{chance:.1%}**", f"{counts.get(key, 0) / samples:.3%}", f"`{SRC['patchnotes']}:{line}`"])
    ordinary = 1 - sum(c for _, _, c in specials)
    rows.append(["ordinary patch", f"**{ordinary:.1%}**", f"{counts.get('patch', 0) / samples:.3%}", "the rest"])
    w("\n".join(table(["Kind", "Exact P", "Measured", "Source"], rows)))
    w("")
    ups = 0
    hits = [0] * stats
    for x in seeds[: samples // 2]:
        pool = list(range(stats))
        for k in range(1, int(picks) + 1):
            idx = int(pn_roll(x, 1 + 2 * k) * len(pool))
            hits[pool.pop(idx)] += 1
            if pn_roll(x, 1 + 2 * k + 1) < 0.5:
                ups += 1
    n = (samples // 2) * int(picks)
    w(f"A stat rolled up: **50%**, measured {ups / n:.3%}. Each stat is picked by an ordinary patch with **{picks / stats:.1%}**,")
    w("measured " + ", ".join(f"{h / (samples // 2):.2%}" for h in hits) + ".")
    w("")

    # 19 -------------------------------------------------------------------------
    pl = lines("plunder")
    pl_salt = [(i + 1, m.group(1)) for i, ln in enumerate(pl)
               if (m := re.match(r"^\s*satanSalt\s*=\s*(0x[0-9a-fA-F]+)\s*,", ln))]
    if not pl_salt:
        sys.exit("ERROR: constant 'satanSalt' not found in " + SRC["plunder"])
    ssalt = int(pl_salt[0][1], 16)
    satan, satan_cite = const("plunder", "satanChance")
    pl_free = [(i + 1, m.group(1)) for i, ln in enumerate(pl)
               if (m := re.match(r"^\s*freeSalt\s*=\s*(0x[0-9a-fA-F]+)\s*,", ln))]
    if not pl_free:
        sys.exit("ERROR: constant 'freeSalt' not found in " + SRC["plunder"])
    fsalt = int(pl_free[0][1], 16)
    free, free_cite = const("plunder", "freeChance")

    def salted_roll(seed: int, salt: int) -> float:
        h = (seed ^ salt) & 0xFFFFFFFF
        h = ((h ^ (h >> 16)) * 0x85EBCA6B) & 0xFFFFFFFF
        h = ((h ^ (h >> 13)) * 0xC2B2AE35) & 0xFFFFFFFF
        h ^= h >> 16
        return h / 4294967296

    def satan_roll(seed: int) -> float:
        return salted_roll(seed, ssalt)

    def free_roll(seed: int) -> float:
        return salted_roll(seed, fsalt)

    w("## 19. Plunder")
    w("")
    w("A heart deal taken by force brings Satan instead of the Fallen when the deal's own seed rolls under")
    w(f"satanChance = {satan:g} ({satan_cite}), the roll being the same 32-bit finaliser as Giveaway's, salted with")
    w(f"satanSalt = {pl_salt[0][1]} (`{SRC['plunder']}:{pl_salt[0][0]}`), so a deal's guard never changes and its")
    w("description can name it.")
    w("")
    seeds = [rng.getrandbits(32) for _ in range(samples)]
    hits = sum(1 for x in seeds if satan_roll(x) < satan)
    low = sum(1 for x in range(1, samples + 1) if satan_roll(x) < satan)
    w("\n".join(table(["Guard", "Exact P", "Measured, random seeds", "Measured, seeds 1.."],
                     [["Satan", f"**{satan:.0%}**", f"{hits / samples:.3%}", f"{low / samples:.3%}"],
                      ["the Fallen", f"**{1 - satan:.0%}**", f"{1 - hits / samples:.3%}", f"{1 - low / samples:.3%}"]])))
    w("")
    w(f"Any deal that would start a fight (Greed's or a heart deal's) is instead taken for free when its seed rolls under")
    w(f"freeChance = {free:g} ({free_cite}) with freeSalt = {pl_free[0][1]} (`{SRC['plunder']}:{pl_free[0][0]}`), an")
    w("independent roll; nothing shows it beforehand (user request 2026-12-03), so the deal's description still names")
    w("its enemy.")
    w("")
    fhits = sum(1 for x in seeds if free_roll(x) < free)
    flow = sum(1 for x in range(1, samples + 1) if free_roll(x) < free)
    both = sum(1 for x in seeds if free_roll(x) < free and satan_roll(x) < satan)
    w("\n".join(table(["Outcome", "Exact P", "Measured, random seeds", "Measured, seeds 1.."],
                     [["taken for free", f"**{free:.0%}**", f"{fhits / samples:.3%}", f"{flow / samples:.3%}"],
                      ["free and a Satan seed", f"**{free * satan:.0%}**", f"{both / samples:.3%}", "-"]])))
    w("")

    # 20 -------------------------------------------------------------------------
    sword, sword_cite = const("jobs", "swordChance")
    every, every_cite = const("jobs", "swordInterval")
    w("## 20. Job's Blessing")
    w("")
    w(f"Every {every:g} updates (swordInterval, {every_cite}) a holder who has been hit rolls once against swordChance =")
    w(f"{sword:g} ({sword_cite}); when it falls the R Key is used. This is Damocles' own chance: more hits change nothing.")
    w("")
    per_minute = 60 * 30 / every
    exact = 1 - (1 - sword) ** per_minute
    fell = sum(1 for _ in range(samples) if rng.random() < sword)
    median = math.log(0.5) / math.log(1 - sword) * every / 30 / 60
    w("\n".join(table(["Each roll", "Measured", "Falls within a minute", "Half have fallen after"],
                     [[f"{sword:.2%}", f"{fell / samples:.3%}", f"**{exact:.1%}**", f"{median:.1f} min"]])))
    w("")

    # 21 -------------------------------------------------------------------------
    base, base_cite = const("mjolnir", "boltChance")
    per_luck, per_luck_cite = const("mjolnir", "boltChancePerLuck")
    w("## 21. Mjolnir swing lightning")
    w("")
    w(f"Each enemy a swing hits rolls on its own: lightning when `RandomFloat()` on the holder's Mjolnir collectible")
    w(f"RNG is below boltChance = {base:g} ({base_cite}) plus boltChancePerLuck = {per_luck:g} ({per_luck_cite}) per")
    w("point of luck. There is no clamp (no caps): from luck 20 every hit strikes, at luck -5 or lower none does.")
    w("")
    rows = []
    for luck in (-10, -5, -2, 0, 1, 3, 5, 10, 15, 20, 25):
        p = base + per_luck * luck
        hits = sum(1 for _ in range(samples) if rng.random() < p)
        rows.append([str(luck), f"**{max(0.0, min(1.0, p)):.0%}**", f"{hits / samples:.3%}"])
    w("\n".join(table(["Luck", "Exact P (lightning)", "Measured"], rows)))
    w("")

    return "\n".join(md) + "\n"


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--samples", type=int, default=200000,
                    help="Monte Carlo draws per sampled table (default: 200000)")
    ap.add_argument("--seed", type=int, default=20260903, help="RNG seed for reproducibility")
    ap.add_argument("--out", help="write markdown here instead of stdout")
    args = ap.parse_args()

    report = build(args.samples, args.seed)
    if args.out:
        path = args.out if os.path.isabs(args.out) else os.path.join(ROOT, args.out)
        os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
        with io.open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(report)
        print(f"wrote {path} ({len(report.splitlines())} lines)")
    else:
        sys.stdout.write(report)


if __name__ == "__main__":
    main()
