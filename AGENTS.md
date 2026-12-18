# AGENTS.md

This file is loaded by every AI tool that works here, and they cut it short: Codex reads 32 KiB and agy about 24 KB (measured 2026-12-15). It therefore holds only what every task needs and where to find the rest. Keep it under 16 KB (`python check_all.py` fails above that).

## Documentation tiers

1. `AGENTS.md`: always loaded. Core rules and the reading table below.
2. `docs/rules/*.md`: rules for a kind of work. Read the matching file before starting (table below).
3. `docs/workflows/*.md`: step-by-step checklists for recurring jobs. Follow them as written so every agent works the same way.
4. `docs/items/<key>.md` and `docs/systems/*.md`: one subject's user decisions, verbatim-copy rules and engine facts. A module that has one names it on its first lines (`-- Decisions: docs/...`).
5. References: `ISAAC_DOCS_REFERENCE.md` (engine API routing), `docs/isaac_pixel_style_guide.md` and other style and concept docs.

Record a new rule or decision in the narrowest tier that fits: one item's decision in its item doc (create it if missing), a rule for a kind of work in its `docs/rules` file, and here only a rule every task needs. Rules state what to do, not history: no dated changelogs, measurement stories or test tallies (git log and the benches hold those; a measurement that justifies a rule goes beside the code or in the subject doc).

## Read before you start

| Task | Read |
| --- | --- |
| Multi-step task, follow-up or correction, or bug investigation | `docs/workflows/work_request.md` |
| Any change to Lua, generators or `content/` | `docs/rules/code.md` |
| Text a player reads: locale, EID, MCM, item names | `docs/rules/text.md` |
| Sprites, icons, animation sheets, sounds, design previews | `docs/rules/art.md` |
| Verifying, running benches, writing benches or tests | `docs/rules/testing.md` |
| Commit, push, package, publish, changelog | `docs/rules/release.md` |
| Pitching an item idea, choosing what an item does, balance | `docs/rules/design.md` |
| Adding an item, card or trinket | `docs/workflows/new_item.md` |
| Changing an existing item | `docs/workflows/change_item.md` |
| Running an in-game bench | `docs/workflows/run_bench.md` |
| `커푸창` (commit, push, publish) | `docs/workflows/publish.md` |
| A specific item | `docs/items/<lower_case_key>.md`, if it exists |
| Appraisal Certificate, anything in `scripts/rooms/` | `docs/systems/appraisal.md` |
| Magic Conch upgrades: `conch_blessing_upgrade.lua`, `template.lua`, `conch_blessing_highlight.lua`, upgrade visuals | `docs/systems/magic_conch_upgrades.md` |
| Items that react to the player being hit | `docs/systems/player_hits.md` |
| Megingjörð, Járngreipr, their synergies with Mjolnir, the Thor set (ISP), Stormbreaker | `docs/systems/thor_set.md` |
| April Fools 3D set | `docs/systems/april_fools.md` |
| New module or subsystem, code review, custom entities, rooms or stages, or unsure | `docs/rules/general.md` |
| An exact engine or REPENTOGON API | `ISAAC_DOCS_REFERENCE.md` |

## Project at a glance

- "Conch's Blessing" is a Binding of Isaac mod: Magic Conch answers (positive, neutral, negative) evolve items into this mod's items. Lua in `scripts/`, generated XML in `content/`, assets in `resources/`, previews and design docs in `docs/`.
- Hard dependencies: StatsAPI, Magic Conch, MiniMAPI, StageAPI. Optional and always guarded: EID, Mod Config Menu, GoodTrip. REPENTOGON is required or recommended per item, never for the whole mod. No minimum game build is pinned.
- Load order: `main.lua` → `scripts/conch_blessing_core.lua` (dependency gates, SaveManager, config, MCM) → `scripts/rooms/init.lua` → `scripts/conch_blessing_items.lua` (ItemData, locale, cards, behavior modules, callbacks) → `conch_blessing_upgrade.lua`, `conch_blessing_highlight.lua` → `scripts/dev/init.lua` (dev checkout only).
- Items are rows of `ConchBlessing.ItemData` (`scripts/conch_blessing_items.lua`); cards and runes are `ConchBlessing.PocketData`; behavior lives in `scripts/items/{collectibles,familiars,trinkets,cards}/<key>.lua`.

## Core rules

Each is a summary; the named doc has the detail.

1. No computer use or UI automation: no screenshots (the game-window recording in testing.md is the one exception), window activation, console typing or input. The user plays; read the game's `log.txt` instead of asking for results (testing).
2. Implement the underlying gameplay event or the engine's canonical operation once, for current and future content; never enumerate known items, protections or rooms to make an example pass. User examples are acceptance cases (code).
3. Capability-check every API the declared minimum runtime does not guarantee and keep existing guards; never infer a mod API's contract from this mod's call site (code).
4. Every runtime module loads during startup, required at the top of its file; a file that calls `require` starts with `local require = ConchBlessingRequire or require -- reloadable loader, see main.lua`. Modules that change live entities restore them on `MC_PRE_MOD_UNLOAD` (code).
5. Never hand-edit generated files (`content/` items, itempools, entities2, costumes2 and pocketitems XML, `content/gfx/*`, `scripts/version.lua`, `kronos_caption_glyphs.lua`; `content/sounds.xml` is hand-authored); run `python3 generate_xml.py` after registry or item-sprite changes (code).
6. Per-player state belongs to the player (`GetRunSave(player)`, `GetPtrHash` caches), never player 0, a player type or a controller index; dead players and co-op ghosts don't act for items; multiplayer keeps the triggering player (code).
7. Hit-triggered effects resolve their attack with `DamageProvenance`; reactions to the player being hit register with `lib/player_hits.lua` (code).
8. Prefer semantic callbacks and explicit state over frame counts or delays; return early in broad callbacks; read run saves through `RunSaveCache` in update, render and input paths (code).
9. Save only serializable data through SaveManager; a write-ahead step waits for `POST_DATA_SAVE`; nothing is read before game start or a luamod's `POST_DATA_LOAD` (code).
10. Every visible string lives in `scripts/locale/{en,kr,urimal}.lua`; change all three together, keep user-designated wording verbatim, and run `python check_locale.py` (text).
11. An item using a REPENTOGON-only API ends its EID with the fixed required or recommended phrase in every locale (text).
12. Sprites are authored directly on their native 32x32 grid. Never copy or trace another mod's code or art; `../../extracted_resources` and other mods are read-only references (art).
13. Commit, push or publish only when the user asks; never change `metadata.xml`'s version unasked; commit messages follow `docs/rules/release.md` and `.githooks/commit-msg` checks them (release).
14. Verify with evidence: `python check_all.py` offline, gameplay through queued `cb test` benches; XML, ANM2, sound and spritesheet changes need a full game restart. Report what was and was not verified (testing).
15. Read each request against the latest agreed gameplay and the user's current priority. Change only the requested behavior, preserve the other contracts, and verify the exact user-facing outcome. When the user corrects the task, revise the plan before making more edits (`docs/workflows/work_request.md`).

## Commands

```
python check_all.py            # offline gate: AGENTS size, doc links, Lua compile, locale, generator idempotence, unit tests (rewrites stale generated files)
python check_all.py --quick    # same without the generator and unit tests
git config core.hooksPath .githooks   # once per clone: pre-push generator check, commit-msg format check
```

In game: append `__CBQ__CMD|cb test <item> <case>` on its own line to the game's `data/conch_blessing/save1.dat`, one bench at a time, and read `log.txt` until its END (`docs/workflows/run_bench.md`).
