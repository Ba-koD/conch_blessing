# 지뢰 (`LANDMINE`, Landmine)

User decisions, verbatim text and engine facts for Landmine. Read before changing it; record new decisions here as rules. Values live in `M.data` of `scripts/items/collectibles/landmine.lua`, how the code does it in its comments, and expected numbers in `scripts/dev/item_test_landmine.lua` (its `BLAST`, `GHOST` and `DUD`, written apart from the module).

## The item

- The Magic Conch's neutral answer to Ipecac, the first item of the user's need-driven direction: Ipecac's misses are wasted, so here the shooting sows traps. Its stats are Ipecac's turned round (Ipecac +40 flat damage, this +40 flat range). `stackable = true` with no cap; nothing is saved but StatsAPI's multipliers.
- While held: +40 flat range, damage x0.33, tears x0.8 and shot speed -0.2, once however many copies. Gaining or losing it re-evaluates that player's stats and weapons.
- Attacks are locked to tears (REPENTOGON `CACHE_WEAPON`): every primary weapon that replaces tears is off and `WEAPON_TEARS` on. Weapons that shoot tears (Monstro's Lung, Ludovico, C Section's `WEAPON_FETUS`) and active items' weapons (Notched Axe, Urn of Souls) stay, with no plain tears switched on beside them (that made Ludovico fire plain tears too). The replaced weapons are the row's `eidOverrides`, shown by EID's own 'Overridden by' line. Lasers beside the tears (Technology 2, Tech.5, Technology Zero) are no weapon and stay.

## Mines

- Every tear of a living holder, whatever made it (fired, split, made by a tear or by another mod), lays mines 2 times, once more for every 5 luck with no upper limit, one mine at a time per copy held: copies raise the mines laid at once and the most a tear holds, luck only the most. Familiars', effects' and enemies' tears, unseen or harmless carrier tears and tears carrying the `landmine` proc lay none, so mines never feed themselves.
- A drop every 6 updates, each mine to alternating sides of the tear's line, a little ahead, onto free floor (no other mine within 26). From the first mine out of a full stock the tear waits 5 fire intervals and then holds them all again while the holder still holds the item, so long-lived tears (Ludovico, bouncing, orbiting, C Section's fetuses) keep sowing (the user chose this in `docs/previews/landmine/feel-preview.html`). Where the tear stops it spills what it still holds around the spot.
- No caps of any kind (user: "상한은 따로두지마"). Mines stay until stepped on however many there are, even a room shot full with no enemy; the user leaves that to the player ("그건 사용자가 조심해야할부분이야 우리는 쾌감만 주면돼").
- A mine flies to its spot; one landing on an active enemy goes off at once, any other lands, sinks into its green splash and arms. An armed mine goes off when an active non-friendly enemy (flying too) or a living player steps near it. A player who sets one off takes no damage (this also clears piles), unless it is a dud.
- The blast is the module's own fake explosion, never the engine's (user: mines never hurt the player and grids stay whole): every vulnerable non-friendly enemy within 40 + its size takes the holder's damage when the tear was fired (already x0.33) once per mine, as `DAMAGE_EXPLOSION` from the mine's owner inside `DamageProvenance.withTriggeredSource` under proc key `landmine`. The user chose 1x because half left one copy weaker than no item against a boss. Other landed mines in reach go off 3 updates later. Any damage to a player while a blast runs is cancelled.
- Duds: one mine in ten (user, "불발탄"), decided by the mine's own seed when it is laid. A dud is a rusted mine (crack, worn stripes, fast-blinking button; natural, not a red tint) that goes off as a real bomb of the holder's (user: "실제 폭탄으로 해서 지형지물도 부수게"): twice the mine's damage and the bomb synergy its roll falls on (user: "두배피해에 나한테도 데미지"). It hurts the holder as their own bombs do, breaks rocks, poop and TNT, opens secret walls and sets off mines in its radius.

## Bomb synergies

- The holder's bomb flags ride on mines (user: "폭탄 관련 템들도 다 시너지"), one at a time: the ten synergies besides Bobby-Bomb's (Bomber Boy, Hot, Bob's Curse, Sad, Scatter, Brimstone, Ghost, Sticky, Butt and Nancy Bombs) each own a tenth of the mine's second seeded roll (user: "유도빼고 10개니깐 각자 10%씩"), and a mine carries the one its roll falls on when the holder's bombs have it; Nancy Bombs' tenth gives one of the other nine. While the holder holds Nancy Bombs there is no roll: every synergy their bombs have rides on every mine, plus one of the nine at random. Bobby-Bomb's legs are on every mine: lying armed mines stand up and creep toward the nearest enemy over floor. Odds: `rng_report.py` section 16 and `cb test rng`.
- What the module adds itself: Bomber Boy's cross (two more blasts along each arm), Brimstone Bombs' four short beams that end where the blast ends, each hit a tenth of the mine's damage (the engine's beams crossed the room, and full-damage hits cost an enemy on a mine 57 times it), Ghost Bombs' Purgatory soul through `ConchBlessing.tiger.adoptSoul` (one hit of half the mine's damage, no fear) and Scatter Bombs' four small half-damage blasts. The cross and small blasts set off mines too. Bob's Curse gives poison but no cloud; Mr. Mega and Glitter Bombs do not follow. Whatever these make carries the `landmine` proc.

## Engine facts

- A real bomb or `Game():BombExplosionEffects` carries every flag but breaks grids, and no REPENTOGON callback stops grid damage (`MC_PRE_GRID_HURT` and `MC_GRID_HURT_DAMAGE` never fire). `BombExplosionEffects` spares its source with `DamageSource` false, which is why a dud is a spawned bomb entity. `Game():BombDamage` hurts grids within its radius and `Game():BombTearflagEffects` leaves them alone, so a flagged blast uses `BombDamage` at each enemy with radius 1 (an enemy with a solid grid entity within 30 is struck plainly) and `BombTearflagEffects` once.
- Sticky Bombs set `TEAR_STICKY` and `TEAR_EGG`, Ghost Bombs `TEAR_GHOST_BOMB` and `TEAR_SPECTRAL`, Nancy Bombs a random flag.
- A real bomb of the default strength (100) at Isaac's feet takes a full heart; the dud at Isaac's damage half a heart.
- Mines are Lua records drawn by one field effect per room, not entities: 228 mines as entities cost 4.19 ms a frame (every mod's unfiltered effect callbacks ran for each), the field 0.88 ms. Drawing makes no new Vector a frame; about 1400 mines fit a frame on the test PC.

## Text and art

- The [upgrade presentation](../previews/morph-wave-landmine.html) uses the B ending. Throw the rusted mine in the same spinning arc as the others. It lands directly under Ipecac and stays planted through the surrounding blasts. Its own explosion at that exact spot changes the item. No second jump. The mines and explosions are cosmetic sprites.
- Korean EID, kept verbatim: a line or part marked a first draft is ours and may be reworded; the rest stays word for word, and a decision that changes a number changes only that number.
  - '{{Range}} 고정 사거리 +40, {{Damage}} 공격력 x0.33, {{Tears}} 연사 x0.8, {{Shotspeed}} 탄속 -0.2'
  - '공격이 눈물로 고정되고, 눈물마다 지뢰를 2번 뿌립니다({{Luck}} 행운 5마다 +1번)'
  - '중첩할 때마다 한 번에 뿌리는 지뢰가 1개씩 늘어납니다' (the user's rule; wording a first draft)
  - '{{Tears}} 지뢰를 뿌리기 시작하면 5 / 연사 초 뒤 다시 가득 채워집니다' (the refill time is the user's wording, the rest a first draft)
  - '지뢰 피해는 내 공격력과 같습니다'
  - '지뢰의 10%는 녹슨 지뢰로 2배의 피해와 나에게 데미지를 줍니다' (the user's wording)
  - then the recommended REPENTOGON line (only the tear lock needs it). Landing on an enemy and a player's step are left out.
- Synergy lines only for bomb items (tear synergies that come by themselves get none): eleven lines. Bobby-Bomb's is the user's '지뢰가 적에게 기어갑니다'; the others are first drafts, and all but Bobby-Bomb's and Nancy Bombs' open with '%LANDMINE_SYNERGY% 확률로 ' (en '%LANDMINE_SYNERGY% chance: '), which reads 10% or 100% by whether the described player holds Nancy Bombs. Nancy Bombs' draft: '지뢰마다 모든 폭탄 시너지가 100% 발동하고, 무작위 폭탄 효과가 하나 더 붙습니다'. English and 우리말 follow line for line.
- Flavor text: the user's '움직이지 마!' (comic and mine-like, the film line when someone steps on a mine), verbatim in Korean and 우리말; English 'Don't. Move.'.
- `docs/previews/landmine/author.py` owns the icon (round olive pressure mine, red button, warning stripes, a left-right symmetric rounded puddle of Ipecac green, which `check()` asserts; the user chose the olive draft) and the floor mine's sheet, including the dud's own frames. The floor mine is still a first draft; its April Fools model is pending.

## Bench

`cb test landmine` runs lifecycle, scatter, luck, wall_spill, tears_only, tear_weapons, weapon_items, bomb_synergies (with `nancy_all`), room_change, on_enemy, player_steps, dud, chain and trigger, reading real tears, mines, enemy HP and player health. Every case holds the dud chance at 0 except `dud`, which lays its own; blast cases lay mines with the module's `lay`. `headroom`, `headroom_compare`, `perf`, `weapon_probe`, `lung_probe` and `bomb_probe`..`bomb_probe6` run by name only.
