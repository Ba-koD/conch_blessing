# General engineering practice

Kept for reference: sound practice that capable agents usually follow unprompted. Read when designing a new module or subsystem, reviewing code, adding custom entities, rooms or stages, or when unsure.

Part of the documentation tiers described in `AGENTS.md`; record new rules of this kind here.

## API And Content Sources Of Truth

- For an exact API call check, in order: the intended build's docs, the exact class or callback page, related enum/XML pages, the provider's docs or source, then runtime. `https://wofsauge.github.io/IsaacDocs/rep/` is the Repentance+ base API and does not prove a method exists on older builds; `https://repentogon.com/docs.html` covers REPENTOGON. Editor autocomplete and `.luarc.json` prove nothing.
- Vanilla references: `../../extracted_resources/resources` (read-only XML/ANM2/rooms; re-extract after game updates) and `../../tools`.
- When docs, extracted resources and runtime disagree, keep capability checks and test the intended baseline in game; record project-wide conclusions here or in `ISAAC_DOCS_REFERENCE.md`, narrow quirks beside the code.

## Files To Treat Carefully

- Text is UTF-8: read and write it explicitly on Windows (mojibake may be the terminal); no broad encoding or translation rewrites outside a text task.

## Code Style

- Keep Lua changes small and local to the item or subsystem.

## Custom Entities And Monsters

- One documented source of truth per entity for XML metadata and Lua identity; consistent name and type/variant/subtype across `entities2.xml`, Lua and layouts; Conch Blessing-prefixed XML names and data keys.
- Resolve IDs with `Isaac.GetEntityTypeByName`/`GetEntityVariantByName` after XML loads, cache them, and `printError` and skip registration on an invalid result.
- `entities2.xml` declares identity, physics, health, tags and `anm2path` (relative to `resources/gfx` under `anm2root="gfx/"`); ANM2s and sheets are runtime assets.
- Register NPC callbacks when the entity subsystem loads, with the type filter, and return on variant and subtype before any AI, scans, targeting or rendering.
- Model AI as explicit states driven by `Sprite:IsEventTriggered`/`IsFinished`, pathfinding and collisions, never hardcoded frame numbers or global frame counts.
- Transient state goes in `GetData()` under a `__ConchBlessing...` key (shared with every mod) or a room-scoped table; persist only serializable state through SaveManager; clear cached references on removal, room change, new level, game exit and unload.
- Seeded entity or room RNG for attacks, drops and choices; `Game():Spawn` with a nonzero seed when identity matters. Test friendly, charmed, frozen and multiplayer paths the entity can meet.
- Kill, completed NPC death, removal and room unload are different events; `MC_POST_ENTITY_REMOVE` alone is no proof of death.

## Rooms, Room Packs, And Stages

- Runtime room behavior (`Room`, `Level`, `RoomDescriptor`, callbacks) is not authored layout (`.stb`). Make layouts with Basement Renovator or another verified editor; never hand-edit STB. Vanilla-pool packs go under `content/rooms` with the expected stage filenames, checked against extracted rooms (stage, type, shape, doors, weight, entity IDs); `resources/rooms` replaces vanilla sets.
- `MC_PRE_ROOM_ENTITY_SPAWN` is for layout-spawn substitution, `MC_POST_NEW_ROOM` for room-entry state, `MC_PRE_SPAWN_CLEAN_AWARD` for pre-award behavior (the CallbackManager alias `postRoomClear` maps to it); read their return contracts.
- Key native-room state by `SaveManager.GetRoomSave(..., listIndex)` with the descriptor's `ListIndex`, never descriptor userdata or only `GetCurrentRoomIndex()`; StageAPI extra rooms are a separate identity domain. Choose normal or `noHourglass` storage deliberately and account for revisit, Continue, Glowing Hourglass and off-map special rooms.
- Never build floors with `MC_LEVEL_GENERATOR` (inactive/broken). Appraisal's StageAPI workaround does not authorize the same approach elsewhere.
- No whole-mod REPENTOGON requirement or vanilla stage replacement without an explicit dependency decision (`resources/stages.xml` replaces vanilla data; `content/stages.xml` does nothing).
- Entity type/variant/subtype, room type/variant/subtype, `LevelStage`, `StageType`, STB stage IDs and `bossID` are different domains even when numbers overlap.
- A brand-new grid-entity type needs an adopted framework or an entity/effect emulation. Custom bosses need layouts, pool/framework integration, portraits, transitions, doors/clear and bestiary behavior designed together (fields in `ISAAC_DOCS_REFERENCE.md`).

## Callback Guidelines

- Add `MC_POST_UPDATE`, `MC_POST_RENDER`, `MC_POST_PEFFECT_UPDATE` or broad entity callbacks only when the item needs them continuously, and return before expensive work (ownership, subtype, variant, `GetData` flag first; filter by variant before `GetData`).
- No empty ItemData callbacks. Cache static `ItemConfig` scans and ID lists (never scan `NUM_COLLECTIBLES` per frame) and per-frame entity lists (no repeated `GetRoomEntities`/`FindByType` in per-entity callbacks).
- Prefer per-event work to per-frame recomputation with identical results: hoist per-draw constants, build room layouts once per room, cheap ownership checks before provenance or save lookups. A handler rolling several procs on one hit resolves the attack once (`DamageProvenance.getPlayerAttack`) and asks `allowsProc(snapshot, procKey)` per proc.
- Iterate `Game():GetNumPlayers()` when an effect can belong to any player.

## Stats, Config, And Debug

- Respect the tears SPS/MaxFireDelay conversion. Use player or item RNG (`InitSeed`, collectible RNG) where determinism matters. Call `AddCacheFlags`/`EvaluateItems` only when state changed.

## External Isaac Docs

- `ISAAC_DOCS_REFERENCE.md` is the routing map for callbacks, entities, rooms, XML, animation, pools, saves, rendering, REPENTOGON and enums. Prefer `/rep/` and `repentogon.com`; `/abp/` and `oldDocs` are legacy. Pre-Repentance+ compatibility needs the installed build's `tools/LuaDocs`, extracted resources, provider source and runtime checks.
