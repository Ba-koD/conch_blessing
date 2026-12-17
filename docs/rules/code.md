# Code rules

Read before changing any Lua, generator or content file. Project-specific architecture, ownership and engine contracts; generic practice is in `general.md`.

Part of the documentation tiers described in `AGENTS.md`; record new rules of this kind here.

## Architecture

"Conch's Blessing" is a Binding of Isaac mod. The install folder's name ("Rebirth") says nothing about the supported build. No minimum Repentance/Repentance+ build is pinned, so keep existing capability checks and fallbacks unless the support policy changes.
Load order:
1. `main.lua` defines the reloadable `ConchBlessingRequire` loader (see API And Content Sources Of Truth) and loads `scripts/conch_blessing_core.lua` through it.
2. Core hard-gates on StatsAPI, MiniMAPI and StageAPI, installs StageAPI's MiniMAPI bridge, creates the IsaacScript Common-upgraded `ConchBlessing` mod with no optional ISC features (custom callbacks bring what they need), initializes SaveManager, config, MCM and HiddenItemManager, and attaches StatsAPI.
3. `scripts/rooms/init.lua`: Appraisal Certificate's gallery backends (Atropos's Death Certificate door loads later with its item).
4. `scripts/conch_blessing_items.lua` builds `ConchBlessing.ItemData`, fills its text from `scripts/locale`, requires `scripts/conch_blessing_pockets.lua` (cards and runes), `eid_language.lua`, `callback_manager.lua` and the behavior modules, and registers ItemData callbacks before the first game start.
5. `scripts/conch_blessing_upgrade.lua`, then `scripts/conch_blessing_highlight.lua`.
6. `scripts/dev/init.lua` through `ConchBlessingOptionalRequire`, only where that folder exists (the Workshop package leaves it out).
Item behavior lives under `scripts/items/{collectibles,familiars,trinkets,cards}`. There is no generic monster, entity, stage or room-pack registry, and non-item content is not handled by `ConchBlessing.ItemData`.
Dependencies:
- StatsAPI is hard: without `_G.StatsAPI.stats.unifiedMultipliers` core stops. Magic Conch is hard: it supplies the upgrade callback API and is a required Workshop item.
- MiniMAPI and StageAPI are whole-mod hard dependencies. Core gates on the methods it uses (MiniMAPI custom rooms, icons, player position and dimension callbacks; StageAPI LevelMap/LevelRoom, extra-room transitions, save-restore callbacks, persistent entities, custom doors), never on a version number, stops initialization and enters the dependency retry/reload loop when one is missing, and installs the StageAPI→MiniMAPI bridge exactly once per provider object, late reloads included. Their Appraisal contracts are in `docs/systems/appraisal.md`.
- Mod Config Menu and EID are optional and always guarded. GoodTrip and GoodTrip [Fixed] are optional: never patch them or add GoodTrip-specific code; MiniMAPI's TeleportHandler is the only integration surface.
- REPENTOGON is not a whole-mod dependency (guard policy under REPENTOGON and EID below; EID phrases in `text.md`).
Subsystem owners (paths under `scripts/`):
- `callback_manager.lua`: ItemData callback keys → `ModCallbacks`.
- Magic Conch upgrades: `conch_blessing_upgrade.lua` (validated origin/flag mappings, provider registration, per-pedestal conversion transactions), `template.lua` (morph visuals), `conch_blessing_highlight.lua` with `lib/upgrade_branch_preview.lua` (the evolution preview and the Magic Conch HUD pulse). Read `docs/systems/magic_conch_upgrades.md` before touching these, `lib/upgrade_visuals.lua` or `upgrade_visual_catalog.lua`.
- `conch_blessing_config.lua`: language, debug, spawn and sound settings and the evolution preview range (`GetPreviewRanges`).
- `conch_blessing_mcm.lua`: MCM UI and persistence, its text under `ui.mcm` (see `text.md`). Every info text fits three lines of about 260 px in MCM's `teammeatex10` font (MCM wraps near 285 px and grows the block upward over the menu). The category is `Conch's Blessing`; its General tab opens with `Version : <version>`, read from generator-owned `scripts/version.lua`, which mirrors `metadata.xml` and is rewritten by `generate_xml.py`, the Workshop packager and the publish workflow.
- `locale/init.lua`: all player-facing text; EID text comes from ItemData, the locale files and `eid_language.lua`.
- `lib/weapon_attack_tracker.lua`: direct-player weapon-trigger counting and direction; items own and reset their counters.
- `lib/level_rooms.lua`: the floor as a room graph (room on a cell, door neighbours with REPENTOGON `GetNeighboringRooms` else shape door cells plus hidden secret rooms, door distances that never pass a secret room, `redStep` for the fewest-Red-Key route). Extend it instead of building a graph in an item.
- `lib/damage_provenance.lua`: damage source and owner resolution, per-proc lineage, attack-instance proc claims.
- `lib/player_hits.lua`: what counts as the player being hit (`docs/systems/player_hits.md`).
- `scripts/rooms/`: Appraisal's backends; `gallery_manager.lua` dispatches between native version-11 Death Certificate visits and continued version-9 StageAPI galleries (`docs/systems/appraisal.md`).
- StatsAPI's `StatsAPI.stats` owns unified stat multipliers and their display (there is no local `lib/stats.lua`).
- `ConchBlessing` is the ISC-upgraded mod object; `ConchBlessing.originalMod` is the raw `RegisterMod` object for support libraries and legacy call sites.

## API And Content Sources Of Truth

- Invariants, ownership and workflows go here or in the docs above; API signatures, enum/XML fields and tool links go in `ISAAC_DOCS_REFERENCE.md`.
- Until a minimum build is pinned, keep existing guards. A new disputed or newer-only API needs an explicitly chosen and tested baseline in the same change or a capability-checked fallback; if it cannot degrade safely, make the dependency decision explicit first.
- Engine constructors may be callable tables: test them by protected construction plus the resulting object's required methods, never `type(C) == "function"`, and keep construction failure observable.
- The game's Lua has `require` but no `package` global: never read `package.loaded` at runtime, and offline tests hide the host's `package`.
- Reloadable loading: the game's `require` caches modules for the whole session, so `main.lua` defines `ConchBlessingRequire`, which runs this mod's `scripts...` modules through `include` with a per-load cache (other names use the game's `require`). Every runtime file that calls `require` starts with `local require = ConchBlessingRequire or require -- reloadable loader, see main.lua` (`tests/test_reload_loader.py`). Every module must load during startup, because afterwards `include` searches the last-loaded mod's folder: require at the top of the file (or in a function passed straight to `pcall` there), never first inside a callback. The dev checkout hides violations (its dev tooling loads more modules), so `tests/test_workshop_package.py` follows a staged package's startup requires. Whatever outlives a reload copes with it: provider registrations replace by name or unregister by owner first (StageAPI, MCM, Magic Conch), and modules that change live entities restore them on their own `MC_PRE_MOD_UNLOAD`.
- For every mod API, inspect the installed provider and keep capability guards even for hard dependencies; never infer a contract from this mod's call site.

## Files To Treat Carefully

- Vendored `scripts/lib/isaacscript-common.lua`: no edits without an explicit vendor-patch task. Shared `lib/save_manager.lua` and `lib/hidden_item_manager.lua`: change call sites first.
- `scripts/rooms/native_gallery_rooms.lua` is the retired custom-placement backend, kept as reference only: runtime never requires it, and the Workshop package leaves it out.
- Generator-owned, never hand-edited: `content/items.xml`, `itempools.xml`, `entities2.xml`, `costumes2.xml`, `pocketitems.xml`, `content/gfx/ui_cardfronts.anm2`, `death_items.anm2`, `death_items.png`, `scripts/version.lua`, and `scripts/items/collectibles/kronos_caption_glyphs.lua` (`generate_caption_glyphs.py`, from the extracted LanaPixel font; never ship the vanilla atlas).
- `generate_xml.py` rebuilds `entities2.xml` from familiar rows (type 3) and the pure-data `scripts/entities/definitions.lua` catalog (prefixed names, explicit types, no variants so the engine allocates them, except effects (id 1000), which name an unused variant because the engine leaves them at 0). It keeps no hand edits; extend its validated schema before adding attributes.
- `metadata.xml` is hand-authored; change its version only as `release.md` allows.
- Line endings: `.gitattributes` stores every text file as LF. Save with either ending and stage normally; never stage with `--no-filters` or commit a whole-file line-ending change (check `git diff --cached --stat`).
- `../../extracted_resources` and other installed mods are read-only references; never copy another mod's implementation or assets.

## Code Style

- User examples are acceptance cases, not implementation conditions: implement the underlying event or state transition once, for current and future content; never enumerate known items, protections, entities or rooms to fake the result.
- Prefer the engine's canonical operation (real death, acquisition, spawn, room transition) over manipulating side effects; without one, add a single capability-checked abstraction with a documented fallback and limitation.
- Add items to `ConchBlessing.ItemData` and their behavior through its `callbacks` table.
- Registry order: collectibles (passive and active), then familiars, then trinkets; append new rows to their group, because generated IDs follow it, and an item whose type changes keeps its place. The twelve zodiac items close the collectible group as one block in 자 축 인 묘 진 사 오 미 신 유 술 해 order (user decision). `generate_xml.py`'s `id_order` numbers each ID space with ordinary rows first, then console-only rows (`console = true`: hidden, in no pool), then WIP previews, so neither sits between released items; mark a console item with the flag instead of placing it by hand. costumes2.xml and the death icons use the same order. The history of ID shifts is in `docs/items/README.md`.
- Runtime item scripts load with `pairs`; never depend on ItemData iteration order.
- Art-only WIP previews: `WorkingNow = true` and `hidden = true` (registered, in no pool), locale names marked `(WIP)`, English XML name equal to the `GetItemIdByName` string, no inferred behavior script, lifecycle bench SKIP until implemented.
- One global table per item (`ConchBlessing.dragon`, `ConchBlessing.kronos`); otherwise `local` helpers and constants, and no new globals outside `ConchBlessing.*`.
- Logging: `ConchBlessing.printDebug(format, ...)` for optional output (it formats only in debug mode, so pass format and arguments, never `string.format(...)`; offline doubles format the same way), `ConchBlessing.printError` for real failures (it mirrors to `Isaac.DebugString`), no unconditional `Isaac.ConsoleOutput`. Include player, item or cache context; no magic values.
- Apply saved settings before any optional diagnostic, so `pairs` order never leaks output while the saved `debugMode` is off; diagnostics never affect gameplay or persistence.
- A condition- or currency-gated `maxcharges = 0` active returns `Discharge = false` even on success (its own transaction decides) and keeps the engine use animation apart from any room-transition animation.

## Non-Item Content Expansion

- `scripts/rooms/init.lua` is the only non-item room loader. New room systems register through it or a documented registry below it, never through ItemData. Future paths: `scripts/entities/<category>/<key>.lua`, `scripts/rooms/<key>.lua`, `scripts/stages/<key>.lua`, created only when needed, one namespace per content key.
- Runtime assets go in the folder vanilla uses for that type (`resources/gfx/grid/`, `resources/gfx/items/collectibles`, …), never a mod-named tree. Avoid collisions with a suffix on the vanilla name (`door_02_treasureroomdoor_angel.png`); reuse a vanilla filename only to replace that asset for every mod.

## Cards And Runes

- Cards and runes live in `ConchBlessing.PocketData`, never ItemData (whose loops treat every non-trinket row as a collectible). Data: pure-data `scripts/items/cards/definitions.lua` (type, `pickup` subtype, `hud`, `anm2`, `gfx`, `mimiccharge`, `script`); text: `pockets.<KEY>` in every locale, the English name being the `pocketitems.xml` name `Isaac.GetCardIdByName` resolves. Append new cards (the engine numbers modded cards in file order). `generate_xml.py` owns `pocketitems.xml`, each card's pickup row (entities2 id 5, variant 300, subtype `pickup`) and `ui_cardfronts.anm2`; `generate_pocket_assets.py` owns the sheets, pickup ANM2s and `scripts/items/cards/eid_icons.lua` (a new card adds its entry to that script's `POCKETS`). EID gets `addCard`, `addCardMetadata` and an `addIcon("Card<id>")` drawing the pickup's `HUDSmall` frame, without which EID and the mods reading it show a blank card.
- A rune may share an item's EID synergy lines: its module sets `POCKET.synergyItem = "<ITEM_KEY>"` (as `scripts/items/cards/thurisaz.lua` does), read by `scripts/lib/pocket_synergies.lua`; see `text.md`. Runes and cards with docs: Thurisaz, Uruz, Gebo, Conch Ticket.

## Callback Guidelines

- `MC_INPUT_ACTION` runs for every action of every player entity several times a frame: test the action and plain arguments before any save lookup, room query or backend check.
- Measure cost as frame headroom, not Lua timing (updates always read 33.3 ms and Windows `os.clock` is wall time): `cb test landmine headroom`, the callback profiler and `cb test perf`, described in `docs/rules/testing.md`.
- Prefer `ItemData.callbacks` through CallbackManager. It is an ItemData registrar only (registers after every behavior module loads, `MC_POST_GAME_STARTED` an idempotent fallback, auto-filters only familiar variants); never route entity or room subsystems through it unredesigned. Its keys are conveniences: confirm the mapped callback, filter, phase, arguments and return behavior in the code and docs. A REPENTOGON-only key carries `requires = "REPENTOGON"`; with `optional = true` a missing callback is skipped with a debug line, without it an error is logged. Keys are optional by default, because a missing REPENTOGON is a supported setup and the EID's required phrase tells the player; an item that must report its missing event as an error gets a separate non-optional entry (`weaponFired`, beside the quiet `weaponFiredOptional` for items with a base fallback); add new keys the same way instead of changing an existing key's behavior.
- ISC does not re-export `CallbackPriority`; for `AddPriorityCallback` use the global enum with a fallback equal to it (IMPORTANT -200, EARLY -100, DEFAULT 0, LATE 100).
- Core wraps room/entity loaders in `pcall`: assign capability flags only after every required callback registered.
- An entity removed this update is still listed by `Isaac.FindByType`/`GetRoomEntities` until the update ends, with its `GetData()` gone: when a scan filters by data, check `Exists()` too (Mjolnir's spin clubs, removed on letting go, were taken for a familiar's club by the throw in the same update).
- The ItemData `pickup` key maps to `MC_POST_PICKUP_INIT`, which is no acquisition event; use an add/remove-collectible callback or a cache-owned transition.
- Match documented argument order exactly; never fall back to `Isaac.GetPlayer(0)` for a missing player; keep the triggering player in multiplayer. ItemData handlers receive the mod first (`use`: `(_, id, rng, player, flags, slot, varData)`).
- In update, render and input paths read run saves through `RunSaveCache.global(create)` and `RunSaveCache.player(player, create)` (`lib/run_save_cache.lua`, kept for the game frame, dropped wherever SaveManager may replace the table, never caching a missing save); read fields live, never keep one. Read the provider directly only where a same-frame change must show (Real Eyes' prediction).
- Attack-count thresholds use `lib/weapon_attack_tracker.lua` on the semantic attack event, never projectile callbacks grouped by frame: REPENTOGON `MC_POST_TRIGGER_WEAPON_FIRED`, one count per callback (not `FireAmount` or `GetNumFired`), direct `EntityPlayer` owners only, no counts from multishot or familiar mirror weapons, and item-spawned entities never re-enter. There is no exact base fallback and no shared token for familiar-only attacks; keep those limits explicit.
- Eye restrictions concern the attack's originating eye, established per weapon and derived attack (the player's alternating-eye value after firing proves nothing). Moving shots right, cutting tears or deleting a projectile is not cancelling a left-eye attack. Keep unsupported paths explicit in tests and descriptions.
- Prefer semantic callbacks and explicit transitions to frame numbers or delays; never infer initialization, pickup completion, room readiness or session phase from `GetFrameCount()`. An unavoidable frame delay is documented, bounded and cleared when a transition invalidates it.
- `MC_POST_NEW_ROOM`/`MC_POST_NEW_LEVEL` can run before `MC_POST_GAME_STARTED` while SaveManager still shows the old run: a subsystem with run-scoped journals keeps a lifecycle gate closed until its own game-start reconciliation, closes it on `MC_PRE_GAME_EXIT`, and makes earlier callbacks no-ops.

## Damage Triggers And Provenance

- Collision proves contact, not damage. Base `MC_ENTITY_TAKE_DMG` runs before damage that may still change or be cancelled; a proc that requires real damage uses REPENTOGON `MC_POST_ENTITY_TAKE_DMG` or states its weaker fallback.
- Classify damage by the actual attack entity (`ExtraSource.Entity` first, then `Source.Entity`, in REPENTOGON post-damage callbacks), never by adjacent effects or lists of known attacks.
- Engine `DamageFlag`s may be ORed into direct damage calls (`TakeDamage`, `BombDamage`, `BombExplosionEffects`); an entity's `Flags` field is not a `DamageFlag` (`EntityBomb.Flags` holds `TearFlags`). There is no `DAMAGE_TEAR` and no safe project-owned flag bit.
- Hit-triggered effects use `DamageProvenance.getEligiblePlayerAttack(source, extraSource, procKey)` and accept every player-owned source with a discrete attack identity (weapons, familiars, other items' attacks); fail closed without an owner, source or attack boundary.
- Recursion is stopped by per-proc lineage: each proc has a stable key, carries the incoming snapshot into its output through `markTriggeredAttack`, and rejects only a lineage that already holds its own key.
- Lineage and per-attack consumption are separate. A chance proc rolling once per physical attack calls `DamageProvenance.tryClaimAttackProc(attackEntity, procKey)` after damage, target, ownership and item checks but before RNG (a failed roll still consumes it); claims are per attack entity and key, not inherited, never keyed by frame, cooldown or target.
- A reused melee `EntityKnife` gets a fresh claim only from REPENTOGON `MC_POST_TRIGGER_WEAPON_FIRED` with `Weapon:GetMainEntity` owned by the callback's player; never reset fresh or live tears, bombs, effects or lasers. Canonicalize melee hitboxes through `GetHitboxParentKnife`. Other reused entities need an exact producer token or fail closed; a familiar body is a contact hitbox, not an attack; `FLAG_THROWN` is no throw-lifetime token; bare-player, source-less or contact damage gets a producer-scoped state or fails closed.
- Delayed work stores the plain provenance snapshot; `withTriggeredSource` wraps direct damage whose `Source` collapses to a player; mark outputs at their spawn or damage call and let the shared inheritance callbacks propagate lineage. No item-name exclusions in consumers.
- Engine-owned delayed damage (status ticks) may carry no source: never recover ownership from flags, recent hits or the nearest player.
- With both an applied-damage callback and a collision fallback registered, the fallback returns before any state change while `MC_POST_ENTITY_TAKE_DMG` exists, and rejects ineligible provenance.
- No generic damage-flag setter; don't extend `lib/damage_utils.lua` (legacy self-damage classifier); `DAMAGE_CLONES` only guards deliberate `TakeDamage` re-entry. An extra hit dealt from a damage callback runs inside `DamageProvenance.withTriggeredSource` with the incoming provenance and the item's own proc key; that lineage is what stops it re-triggering itself or looping through other procs.
- Items that react to the player being hit register with `lib/player_hits.lua` (`Hits.register`), never their own damage callback; the dispatcher passes every player damage to every handler, so each handler checks `Hits.counts(flags)`, the player and the item itself: every damage the player really takes counts except engine-marked self-damage, Sacrifice Room spikes never count, and REPENTOGON counts only damage that landed (`docs/systems/player_hits.md`). A smelted trinket never changes on hits or no-hit floors.

## Choice Rooms And Pickup State

- Mark `stackable = true` on every row whose copies change its effect (hidden ones too: the codex site shows it as the item's stacking fact), and a `stackCap` (with `stackShared = true` when copies count across players) once more copies stop mattering, equal to the item's own numbers. Conch Pearl reads these (`tests/test_conch_pearl.py`).
- A dice reroll can change a pedestal's `InitSeed`: owned contracts that must survive it keep their room/source relation through SaveManager's `RerollSave` (Atropos's option ledger, Angel's Crown's unpaid-deal marker), separate from settled acquisitions, foreign values, save failures and session boundaries.
- The engine turns a rotating pedestal every 30 updates while it holds 2-4 choices and every 6 once it holds 5 or more.
- Pedestal morphs and copies keep the whole shop/deal contract (`IsShopItem`, exact `ShopItemId`, `Price`, `AutoUpdatePrice`, through canonical shop initialization when available); never force `AutoUpdatePrice` off on a copied devil deal (`ShopItemId = -2` is how the engine switches red-heart to soul-heart prices).
- Disabling vanilla option linkage or return behavior keeps the one-choice invariant explicitly: pending state scoped to room or session, finalized only after confirmed acquisition, removing only the intended pickup class, reset when a transition invalidates it.
- An effect that zeroes `OptionsPickupIndex` first saves each pickup's original group, syncs ownership at collision and lifecycle boundaries, restores only values still carrying its own zero when the last owner goes, then drops the record. Without a saved original, leave choices linked; an owned zero that cannot be proven restored blocks the collision.
- Bind pending choice state to the selecting player's stable identity and block a second selection while one is unresolved.
- Shared special dimensions tell visits or modes apart and finalize a visit on any exit, separately from floor-scoped ledgers.

## Player Death And Revival

- Unavoidable-but-revivable deaths use `Entity:Kill()`, never lethal `TakeDamage`, consuming shields or lives, removing the player or suppressing revives. Verify in game that damage protection never prevents the death and vanilla and declared-mod revives still work; fix the death path rather than adding protection-specific branches.

## Stats, Config, And Debug

- Stat changes go through `ConchBlessing.stats.unifiedMultipliers` (StatsAPI), not raw overwrites.
- Trinket stacking follows the engine's `GetTrinketMultiplier` through `TrinketUtils.getMultiplier` (+1 per normal copy held or smelted, +2 per golden copy, +1 once for Mom's Box); `TrinketUtils.getTrinketCounts` splits normal and golden (smelted ones from REPENTOGON `GetSmeltedTrinkets`). Stacking and golden/Mom's Box are separate facts: `stackable = true` only when more copies strengthen it. Golden/Mom's Box effects come from the trinket's EID `specials` (scaled numbers, per-state `normal`/`moms_box`/`both` replacement lists, or `append` lines). EID's golden modifier already rewrites every form but a lone `normal` list, so `ConchBlessing.EID.scaleSpecialsText` scales only that (`tests/test_eid_golden_specials.py`).
- Advertised fractional probabilities need continuous RNG boundaries, never an integer 1-100 roll.
- Character base stats come only from `lib/character_base_stats.lua`, transcribed from the wiki's `Template:Character Tables` in its own terms and converted by one formula; modded characters use Isaac's row and Eden rolls are not modeled (user decision).
- A transform of the final stat (Ceil/Round/Floor) runs in one late `MC_EVALUATE_CACHE` callback after StatsAPI and other mods' clamps, works in HUD units (shots a second, `TearRange / 40`) at two decimals, is stateless, and fixes the order of composed transforms in that one callback.
- An item that contributes or replaces a weapon type without a collectible declares `cache="weapon"` and calls capability-checked `EnableWeaponType` in `MC_EVALUATE_CACHE`; it may set the replaced type false only inside that evaluation, never as cleanup (the flags are shared; let `CACHE_WEAPON` recompute). REPENTOGON-only.
- Character appearance effects keep the live character, costumes, animation, tint, collision and inventory. Render-target clipping guards re-entry per player, keeps native coordinates, reuses buffers and cancels the native draw only after capture and display succeed; any failure leaves the native player visible. Clear buffers on item loss, room and game boundaries, player removal and unload; never persist GPU state. Full-viewport shaders discard pixels outside their output (verify background RGBA under straight, premultiplied and additive blending).
- Item appearance switches use the native costume lifecycle: ItemData `costume` (path under `gfx/`), with `generate_xml.py` owning `costumes2.xml` in registry order. Transparent control costumes may be inspected but never re-added after the user removes them, never touch inventory or stats, stay off body/head layers and below ordinary priority. Every costume ANM2 needs a real sheet, a valid layer and complete frames (a layerless one crashes `RemoveCostume`), validated at generation. Missing APIs leave the native look with a diagnostic; switches are per player and survive rooms and Continue; never patch wardrobe mods.
- Language comes from `ConchBlessing_Config.GetCurrentLanguage`; a language change re-registers EID text.
- Sound: MCM's `Sound` tab has `Sound Effects` and `Rain` (진's rain on top), 0-100% in 10% steps, saved as `soundVolume`/`rainVolume`. Every sound call passes its cue volume through `Sound.volume` (`lib/sound_volume.lua`; invalid settings count as 100%, scaling only lowers); logged volumes stay the designed ones (`tests/test_sound_settings.py`).
- Every Magic Conch conversion declares exactly one `origin` and one `flag` (`positive`, `neutral`, `negative`); the conversion map fails closed on unresolved IDs, type mismatches, missing templates or duplicate `(origin type, origin ID, flag)` slots.
- Keep intentional leading whitespace in flavor text; an item that shows a missing half keeps the same side missing in icon and text.
- Set rules for the 십이지 items (`RAT` … `PIG`): Korean folktales, myths or 띠 meanings only (the shared 십이지 race excepted), never Chinese classics, numbers from the animal's order (자 1 … 해 12); `docs/items/zodiac.md`.

## REPENTOGON and EID

- Don't keep a remembered list of REPENTOGON-only methods (Repentance+ absorbed some; editor stubs mislead): check the base and `repentogon.com` pages for each disputed method. The pedestal cycle methods (`GetCollectibleCycle`, `AddCollectibleCycle`, `RemoveCollectibleCycle`, `TryInitOptionCycle`) and `Level:GetDimension` are known extender boundaries.
- Guard every API the declared minimum runtime does not guarantee (`type(obj.Method) == "function"` or `pcall`), with a fallback where possible; never remove a guard because the local install has the method. An effect is REPENTOGON-required only when no base implementation exists; a whole-mod requirement needs `metadata.xml`, README/Workshop text and load-time handling, not just EID warnings.

## Save Data

- Use `ConchBlessing.SaveManager` with the narrowest scope (`GetRunSave`, `GetFloorSave`, `GetRoomSave`, `GetTempSave`), passing the owner, and `noHourglass` only when reversal is deliberately suppressed. `GetPersistentSave` holds cross-run non-settings data, `GetSettingsSave().config` the settings (through the config helpers); these have no `TryGet*` forms.
- Per-player state belongs to the player, never a `GetPlayerType()` or `ControllerIndex` key (shared by same-character co-op, Jacob & Esau, Strawman, added players; moved by character changes): save it in `GetRunSave(player)`/`GetFloorSave(player)` (keyed by the collectible-RNG seed, kept through Continue and character changes, deleted with the player), key process caches by `GetPtrHash` reset at game start, and migrate older keyed records once. In multiplayer bind state to the triggering player; player 0 or a module-global table is no owner unless the design is shared.
- Dead players and co-op ghosts don't act for their items (`IsDead`, guarded `IsCoopGhost`); EID live values describe guarded `EID:ClosestPlayerTo`, not player 0.
- A mid-run `luamod` never sees game start, and SaveManager restores the save only after its `POST_DATA_LOAD` with `isLuamod`: until `SaveManager.IsLoaded()`, read, write and keep nothing built from a record, then re-evaluate affected stats on that callback.
- Save only serializable data (no entities, sprites, fonts, RNG or userdata); clear cached entity references on room and game transitions.
- System-granted collectible copies that coexist with the player's own: persist the owned contribution and the pre-grant baseline together, remove only copies above the baseline, and keep a lifetime total when a cap means "ever during this ownership" (Kronos, `docs/items/kronos.md`).
- `SaveManager.Save()` returning is no proof of persistence (it silently returns on failures): a write-ahead transaction waits for `POST_DATA_SAVE` before its irreversible step. Public `SaveManager.SaveCallbacks.*` IDs already carry the prefix (never prepend `__SAVEMANAGER_UNIQUE_KEY` again); register them on `ConchBlessing.originalMod`. SaveManager callbacks receive the mod first (`PRE_DATA_SAVE`: `function(_, saveData)`).
- After a commit, never infer a rollback from a total that equals the old value; revalidate a provider-owned delta or trust the journal and fail closed. Reopen manager-owned stock after a failed grant only when the owned delta was removed, the inventory snapshot matches the baseline and rollback-complete was durably saved; persist cancellation- and rollback-complete phases before clearing journals; with a failed rollback or save barrier keep the journal and route to recovery.
- Journal and engine inventory are separate stores, so a crash between writes cannot be atomic: use prepared/complete phases and exact snapshots to fail closed, cover quit/Continue at each boundary in game, and never reconcile by frames or coincidental totals.

## Generated content

- After adding an item or changing generator-read metadata, run `python3 generate_xml.py` (Pillow required; `uv run python generate_xml.py` with uv) for items, pools, entities, costumes, death icons and `version.lua`. XML names come from `en.lua`.
- Generated items.xml charge data is startup data: fully restart the game before validating `maxcharges`, `chargetype` or `initcharge` changes. Zero-charge condition or currency actives mirror vanilla `maxcharges="0"` and omit needless charge fields.
- The generator knows item/familiar metadata and the flat `scripts/entities/definitions.lua` catalog only; extend its validated schema before it owns more. Never hand-add entities and then regenerate; an entity change is done when a second run makes no semantic diff.
- Pools come only from a row's `pool` field. Every pool must exist in vanilla `itempools.xml` (`tests/test_generated_pools.py`; an unknown name silently drops its items). Super Secret Rooms draw from `secret`; `ultraSecret` is only for items whose icon is mainly red (user decision; none yet); no Greed Mode pool is mapped. Natural spawning stays behind MCM `Spawn Collectibles`/`Spawn Trinkets` (off by default); hidden items stay out of every pool.
- Row `customtags = "..."` and `persistent = true` become items.xml attributes (REPENTOGON custom tags); `tags` is read as a whole word.
- Zero is meaningful in numeric fields (`maxcharges`, `initcharge`, an active's `cooldown`): serialize by key presence, never truthiness, and verify the attribute.
- Rerun the generator after changing collectible or familiar sprites (death icons). Cards and runes: `python generate_pocket_assets.py`, then `generate_xml.py`, which refuses missing art, a `pickup` subtype below 1000 or reused, or missing locale text. Death icons default to source colours (`--death-palette vanilla` for the death-screen style) and trimmed fitting (`--death-resize raw_resize` for a plain 16x16 resize).
