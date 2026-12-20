# 파동 (`WAVE`, Wave)

User decisions, verbatim text and engine facts for Wave. Read before changing it; record new decisions here as rules. Values live in `M.data` of `scripts/items/collectibles/wave.lua`, how the code does it in its comments, expected numbers in `scripts/dev/item_test_wave.lua`, and every measured synergy in `docs/previews/wave-attacks/tear_matrix.md`.

## The item

- The Magic Conch's positive answer to Larynx (the "sonic" mode the user picked in `docs/previews/wave-attacks/wave-preview.html`). Quality 3, Larynx's treasure pool, not stackable (copies change nothing); nothing is saved and waves end with the room.
- Every shot a living holder fires (the fire event reports the holder as spawner, speed at least 0.5) becomes a fan-shaped wavefront that sweeps out to the holder's range at their shot speed and strikes each target once per pass for the tear's damage x (1 - x²), x = distance / reach: full at the source, nothing at the end.
- The fan widens with damage toward 70 degrees and never past it: 20 + 50 x damage / (damage + 4). Rings and emitters are full circles.
- While held: damage x0.4, tears x2, range x2, once (the user asked for about 80% of plain tears' damage a second).
- User rule: "파동은 벽빼고는 장애물, 몬스터 절대 관통이야. 바운스는 당연히 벽 바운스되고". Only wall cells (doors included) stop, bounce or diffract single rays; walls never end the rest of a wave early.
- Every other tear a living holder owns stays a tear and becomes an emitter: tears placed with no speed (Linen Shroud's ring, the rose's rain), tears made by tears (Ptolemaeus) and tears spawned into the room. An emitter sends a ring of a quarter of the doubled reach every two fire intervals while it lives, sounding only with a target in reach; its reach, rate and damage are first drafts. A tear that appears more than 40 from its player and their familiars and lands within 30 updates (Aquarius EX's spew, the rose's rain) is no aimed shot and makes a ring where it lands. Familiars', effects' and enemies' tears are left alone; unseen or harmless tears and tears split during a strike never emit.
- Tear effects come through the tear itself (the user chose this over reimplementing synergies): the fired tear rides the front unseen as a carrier and is pushed into each target with `ForceCollide`, so the engine applies damage, statuses and splits. Without `ForceCollide` the strike is base `TakeDamage` with no statuses or splits.
- Targets: vulnerable non-friendly NPCs a tear can touch, plus fireplaces, movable TNT, poop and shopkeepers, which are struck directly so the carrier rides on. Each wave hits each grid cell it passes once with `Room:DamageGrid(index, 1)`, doors and walls skipped.

## Weapons and tear flags

- With REPENTOGON weapon locking, attacks are locked to tears like Landmine's, except Monstro's Lung and Ludovico, which keep their weapons with no plain tears beside them. With Ludovico and Brimstone, Technology or Tech X the Ludovico tear ball stays. The weapons still locked away are the row's `eidOverrides`. Without weapon locking the holder's primary Brimstone, Technology and Tech X lasers become waves at their finalized damage.
- Brimstone: a thick blood-red band striking whatever it touches every 2 updates, with no cap on hits. Technology: a crackling crest with no falloff. Both: the red band crackling, every 2 updates, no falloff, 1.5x. Tech X stays the weapon and each charged ring becomes a ring wave of its size, speed and damage.
- Homing (Spoon Bender) diffracts round wall corners only: jutting wall ends, wall pillars and L-shaped rooms' inner corners. Orbit sends the wave all round. Tractor Beam gathers it into one full-strength line riding the beam. Rubber Cement bounces it. Continuum wraps it through the walls. My Reflection turns it back (falloff from the turn). Lost Contact destroys the first enemy shot. Technology Zero fills the area between a wave and the owner's previous one with an electric field (30% of the player's damage every 2 updates). Other movement flags (wiggle, spiral) do not shape the wave.
- Each wrap or turn opens a pass that may strike a target again; the target's multi-hit interval carries across passes.
- With Mjolnir, spinning emits a continuous spiral at Wave's current shot speed and fan width. Its contact rule is in [Mjolnir](mjolnir.md). C Section fetuses wielding the hammer must stay visible and mobile. Leave them out of both the tear carrier and periodic emitter paths. Their swings and hammer landings produce the waves.
- Other items send waves through `wave.fireFrom(player, position, direction, seed, ring, opts)` and `wave.fireRing(player, position, seed, opts)`, only for a Wave holder: `opts.tech` gives Technology's traits whatever the holder has, `opts.damage` replaces the carrier tear's damage, `opts.freeze` freezes each enemy struck for that many updates and `opts.freezeColor` tints it for as long, and `opts.onStrike(target)` is called after each strike's damage (Mjolnir rolls its lightning there; `docs/items/mjolnir.md`).

## Look and sound

- In the [upgrade presentation](../previews/morph-wave-landmine.html), Larynx sends out slow, low-pitched circular shockwaves. Raise the pitch and outward speed while shortening the interval between waves. On the change to Wave, release a single much larger, lower-pitched wave with a sharp onset that expands more slowly than the first wave. The visual waves never fire attacks.
- Isaac-like and plainly visible: solid colour in three whole-pixel layers (rim, body, bright core), no soft glow, a smooth fade over the last 30% of the reach, vanilla palettes. Drawn in code with REPENTOGON's `Isaac.DrawLine` after the room's entities, the 1-pixel line sprite as the fallback (the user's order). Brimstone's wall is `gfx/effects/conch_wave_brimstone_wall.anm2`, the user-approved original animation, falling back to vanilla's thick red laser and then to lines. `docs/previews/wave-attacks/look.py` draws the styles offline; keep it in step with `M.styles`.
- A holder's tear that becomes a wave loses its own firing sound; a tear that stays a tear plays it back.
- Each fan plays `Conch Wave`, the user's pick by ear (`docs/previews/wave-attacks/sound.py`): a low, rounded wave near 85 Hz that swells in over 100 ms and fades long. No strike, ping or hiss, nothing above 500 Hz, no strong fundamental and no sub-bass; the user rejected a percussive thud, a fundamental that broke up on small speakers and an oppressive 60 Hz.
- Loudness: matched to the vanilla tear sound by A-weighted loudest 50 ms, then played at 0.75 because the longer sound read louder (user: "좀 크다"); rings 0.53, emitters 0.3, pitch +-6%.
- The engine plays one voice per sound, and cutting a swell clicked ("지직거리는 느낌"), so waves turn through eight sounds `Conch Wave 1`..`8` (at most one every 3 updates) and scale by sqrt(2.7 / rate), at least 35%. A `content/sounds.xml` change needs a full restart. `sound.py repeat` builds the repeating-candidates listening page.

## Engine facts

Measured with by-name probes in the bench; details in `tear_matrix.md`.

- `ForceCollide` returns true ("skip the rest") yet applies the hit. Effects that fire when a tear dies do not come through (Cricket's Body, Mysterious Liquid), since the carrier is removed, not killed. Ipecac's and E. Coli's carriers die on the first strike and later strikes are plain hits. Sticking tears (Explosivo, Booger, Spore) deal nothing when forced, so a strike clears those flags for its collision and their stick effect is lost. The engine lets one tear hit an enemy once, so a second strike on the same enemy is plain damage without tear effects.
- `Room:DamageGrid(index, 1)` steps poop, grid TNT and grid fireplaces as a tear does and refuses rocks and the other hard grids, so no list of kinds is kept; it breaks rainbow poop, which tears leave whole. A tear's grid hit barely follows its damage, and `DamageGrid` 2 broke poop at once.
- Tech X's real ring: none under a minimum charge, radius 33.4 at a short charge and 55.9 at full, speed 10, already 1.5x with Brimstone and Technology; it flies through walls while the ring wave loses the rays that meet one. The engine reports only the winning weapon when several overlap, so held Brimstone and Technology items count too (`weaponsOf`).
- A real Brimstone beam hits every 2 updates; Technology Zero's laser (variant 10) hits for 0.3x damage every 2 updates. Continuum's tears wrap 100 outside the room's inner corners.
- Drawing: a sprite line cost about 2.5 us and 1000 a frame made updates late; a DrawLine line about 0.83 us, 6000 kept time. Hence `M.lineBudget` 600 (`M.drawBudget` 300 with sprites) and never fewer than 12 stretches a ring or 3 a fan (fewer drew flat bars).
- Not measured: Live Eye under many waves, wave cost with many waves. `cb test wave perf` ends with `cancelstatchanges` (Soy Milk under x0.4 falls below Stat Change Commands' damage floor).

## Text and art

- EID synergy lines stay short (user: '간단하게'), for the thirteen items that shape the wave, each linked to the `cb test wave` case that checks it. The user's words: Spoon Bender '파동이 회절합니다', Tiny Planet '파동이 원형으로 퍼집니다', Rubber Cement '파동이 벽에 튕깁니다', Continuum '파동이 벽을 넘어 반대편 벽에서 다시 나옵니다', My Reflection '파동이 되돌아옵니다', Brimstone '파동이 적을 연속해서 때립니다'. The rest of the lines, the main EID, the flavor text ('울려 퍼져라', 'Let it resound') and the 우리말 name 울림 are first drafts. English and 우리말 follow line for line.
- The icon (`docs/previews/wave-attacks/author.py`: a tear sending three arcs up and to the right) is a first draft the user has not reviewed; its April Fools model is pending.

## Bench

`cb test wave` runs summoned, lifecycle, falloff, cone, stats, knockback, props, walls, bounce, rings, sound, weapons, tear_weapons, diffraction and tear_shapes, with expected numbers written in the bench apart from the module. The probes, `show`, `perf`, `sound_record` and the synergy sweeps (`tear_flags*`, `tear_variants*`, `tear_sticking`, `tear_chain*`, `attack_*`, `characters`, `astro_tears`, `weapon_combos`) run by name only. Whether the sound is pleasant and the drawing looks right are user checks.
