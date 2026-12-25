local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/items/mjolnir.md
-- 묠니르 (Mjolnir): Holy Light's neutral answer. The holder's attack becomes
-- the Forgotten's bone club, drawn as a hammer. A swing deals the holder's
-- damage and calls lightning by chance on each enemy it hits. A throw flies
-- the engine's own bone clubs (see "the throw") and plants each hammer where
-- it stops; planted, it holds the enemies around it in a
-- paralysis field until an attack press calls it back. The enemies it passed
-- through are struck by lightning when it plants and when it is caught, and
-- the catch sends out a thunder ring. Every weapon call is REPENTOGON-only.
-- With Mom's Knife the engine makes the bone a scythe (knife variant 2, its
-- own animation file); it is dressed in the club's animations and the hammer.
-- Lasers the holder's attacks make (Technology, Tech X, Jacob's Ladder) take
-- 진's lightning colour, as everything electric here does; with 파동 every
-- swing (not a throw) also sends a wave and the planted hammer sends a ring
-- as it lands and every second after, all of them Technology's waves, the
-- rings at half the holder's damage and freezing. At a fire rate faster than
-- the swing the engine starts the next swing before the last ends, so the
-- swing plays faster to finish in time.
local DamageProvenance = require("scripts.lib.damage_provenance")
local Sound = require("scripts.lib.sound_volume")
-- With Megingjord and Jarngreipr, the Thor set (docs/systems/thor_set.md):
-- bolts at 5x, every lightning roll sure, the chain, Stormbreaker.
local Thor = require("scripts.items.sets.thor")
-- the engine's lasers on a thrown club, kept on it planted and flying home
local Lasers = require("scripts.items.collectibles.mjolnir_lasers")
-- the chain lightning from a swing's hit (Jacob's Ladder, the Thor set)
local Chain = require("scripts.items.collectibles.mjolnir_chain")

local M = {}
ConchBlessing.mjolnir = M
M.chain = Chain
M.fetus = require("scripts.items.collectibles.mjolnir_fetus")
M.spiral = require("scripts.items.collectibles.mjolnir_spiral")
M.projectiles = require("scripts.items.collectibles.mjolnir_projectiles")
-- the pickups a hammer flying home brings with it (a table on M: the file is at
-- Lua's 200 locals)
M.carry = require("scripts.items.collectibles.mjolnir_carry")
M.lightning = require("scripts.lib.lightning")
M.terrain = require("scripts.items.collectibles.mjolnir_terrain")

local ID = Isaac.GetItemIdByName("Mjolnir")
local HAMMER_SHEET = "gfx/effects/conch_mjolnir_club.png"
local LIGHTNING_ANM2 = "gfx/effects/conch_dragon_lightning.anm2"
local PIXEL_ANM2 = "gfx/effects/conch_upgrade_pixel.anm2"
-- The electric orb tears, concept C "구전" (docs/previews/thunder-hammer/orb_sprite.py):
-- a sheet in the vanilla tear cell layout.
local ORB_TEARS = "gfx/effects/conch_mjolnir_orb_tears.png"
-- The vanilla Brimstone ball without its red frame tint (orb_sprite.py).
local BALL_ANM2 = "gfx/effects/conch_mjolnir_ball_white.anm2"
local WAVE = Isaac.GetItemIdByName("Wave")
local CLUB_ANM2 = "gfx/008.001_Bone Club.anm2" -- the vanilla club's, read in place
local BOLT_SOUND = "Conch Dragon Bolt"
local THUNDER_SOUND = "Conch Dragon Thunder"
local BOLT_KEY, RING_KEY = "mjolnir_bolt", "mjolnir_ring"
local DRAWN_KEY = "mjolnir_drawn_hammer"

local WEAPON_CACHE = CacheFlag and CacheFlag.CACHE_WEAPON
local TEARS = WeaponType and WeaponType.WEAPON_TEARS
local BONE = WeaponType and WeaponType.WEAPON_BONE
local CLUB = KnifeVariant and KnifeVariant.BONE_CLUB or 1
local SCYTHE = KnifeVariant and KnifeVariant.BONE_SCYTHE or 2
local BONE_KNIVES = { [CLUB] = true, [SCYTHE] = true }
local HITBOX = KnifeSubType and KnifeSubType.CLUB_HITBOX or 4
local SWING_SOUND = SoundEffect and SoundEffect.SOUND_SHELLGAME or 252   -- the club's whoosh (measured)
local HIT_SOUND = SoundEffect and SoundEffect.SOUND_MEATY_DEATHS or 77   -- its hit, at pitch 1.5
-- The game's own lightning (user: "번개에 지지는것도 기본 아이작 번개소리로 쓰면 될듯?
-- 야곱의 사다리 소리라던가"): a burn crackles like Jacob's Ladder's arcs (134, which
-- it plays at volume 0.6, measured), and the hammer lands with a ground pound
-- under a burst of it.
local PLANT_SOUND = SoundEffect and SoundEffect.SOUND_HELLBOSS_GROUNDPOUND or 52
local PLANT_ZAP_SOUND = SoundEffect and SoundEffect.SOUND_REDLIGHTNING_ZAP_BURST or 136

-- Every weapon type but the club: Mjolnir wins over all of them (user decision).
local OTHER_WEAPONS = {}
for _, name in ipairs({ "WEAPON_TEARS", "WEAPON_BRIMSTONE", "WEAPON_LASER", "WEAPON_KNIFE", "WEAPON_BOMBS",
    "WEAPON_ROCKETS", "WEAPON_MONSTROS_LUNGS", "WEAPON_LUDOVICO_TECHNIQUE", "WEAPON_TECH_X", "WEAPON_SPIRIT_SWORD",
    "WEAPON_FETUS", "WEAPON_UMBILICAL_WHIP" }) do
    local value = WeaponType and WeaponType[name]
    if type(value) == "number" then OTHER_WEAPONS[#OTHER_WEAPONS + 1] = value end
end

M.data = {
    -- What the vanilla bone deals, measured with `cb test bone_club hit` and
    -- `cb test mjolnir events`: the club's swing 3x the holder's damage and
    -- its throw 1.5x each pass; the scythe (Mom's Knife) 1.5x a swing, which
    -- hits twice, and 0.8x a throw.
    native = { [CLUB] = { swing = 3, throw = 1.5 }, [SCYTHE] = { swing = 1.5, throw = 0.8 } },
    swingDamage = 1,          -- of the holder's damage (user decision)
    throwDamage = 1,          -- each pass through an enemy, going out and coming back
    boltChance = 0.2,         -- each enemy a swing hits rolls on its own...
    boltChancePerLuck = 0.04, -- ...more per point of luck, no cap
    boltDamage = 3,           -- of the holder's damage, every bolt alike (user: "번개 데미지는 일괄적으로 3배로 올려")
    ringRadius = 150,         -- the catch's thunder ring, plus the enemy's size
    ringDamage = 1,
    ringPush = 12,            -- speed given to each enemy it reaches, away from the holder
    -- the planted field's radius: TearRange x 0.15 / 0.65 in world units, plus
    -- the enemy's size; half the first 0.3 (user: "망치 고정될때 사거리 절반으로
    -- 줄이고(반경)"). The ring was always drawn TearRange x 0.15 screen px wide
    -- while the field reached only 0.15 world units (0.65 px each), so enemies
    -- inside the ring went untouched (user: "망치 박힌거 영역 들어와있는데 공격안되는
    -- 경우도있는데"); the field now reaches the ring that was seen.
    fieldRangeShare = 0.15 / 0.65,
    fieldPullMargin = 40,     -- Strange Attractor reaches one tile past the edge
    fieldPull = 1.5,          -- inward velocity per update, once per target
    coalPerUnit = 0.6 / 40,   -- A Lump of Coal: +0.6 per tile to the field hit alone
    -- Two lightnings (user: "망치 박힌다음에 영역 내에 이어진 번개를 약한 번개,
    -- 하늘에서 떨어지는걸 강한번개라고 명명할게"). The weak one, the current, holds
    -- every enemy in a planted hammer's field: a hit at once and every second it
    -- stays, for half the holder's damage, paralysing it for 0.5 s. Chain hits
    -- share that duration. Every weak hit rolls the strong bolt from the sky
    -- (`boltDamage`), as a swing hit does, sure with the Thor set (user: "영역에서
    -- 약한 번개는 항상 때리고 때릴때마다 확률 토르는 100%니깐 무조건"). The chain's
    -- hops are weak hits too (`mjolnir_chain.lua`).
    fieldEvery = 30,          -- updates between field hits
    weakShare = 0.5,          -- a weak hit, of the holder's damage (x the copies' bonus)
    weakFreeze = 15,          -- half a second for field and chain alike
    -- With 파동 (user: "박힌 망치에 wave 지속적으로 발사되게해주고 초당 내 데미지 절반으로
    -- 마비해줘. 마비 시간은 0.5초로 하고 기본 wave 발사되는것들은 tech 먹은 파동 기준으로"):
    -- every wave Mjolnir sends is Technology's (no falloff, its crackling look),
    -- and the planted hammer sends a ring as it lands and one every second after.
    pulseTicks = 30,          -- updates between the planted hammer's rings
    pulseDamage = 0.5,        -- each ring's strike, of the holder's damage (x the copies' bonus)
    pulseFreeze = 15,         -- updates each enemy a ring strikes stays frozen: 0.5 s, tinted
                              -- fieldColor like the field's (user: "진 파랑색깔로 정정")
    copyBonus = 0.25,         -- per copy after the first: the hammer's size and every Mjolnir damage
    recallSpeed = 20,         -- the club's speed home when called back (from 104 out it was back in 6 updates)
    -- Planted, the hammer stands still, head down in the floor (user: "그 위치에 박혀있는
    -- 느낌으로해줘 돌아가는거말고"): the spinning club is hidden and the club's Spin
    -- frame 2 (the head-down cell, its head ending 15 px below the pivot) is drawn
    -- at the spot, its last pixels cut off below the floor, over a small crater.
    plantedFrame = 2,
    plantedLift = 11,
    plantedSink = 4,
    -- Epic Fetus: the charged hammer is lobbed to the crosshair along the
    -- rocket's own arc, explodes where it lands and stays planted there (user:
    -- "곡사포로 망치던지게?", "폭발 후 그 자리에 박힘", "망치를 던지고 착탄점에
    -- 터지고 박히는것까지"). Only the hammer is drawn, every rocket hidden (user:
    -- "망치만 그럼 그림으로하면될듯?", "로켓은 지우고"): the bone stays in the
    -- hand, as the Forgotten's does with Epic Fetus, so the engine has no club
    -- out to fire Mom's Knives from with Brimstone (`cb test mjolnir epicbrim`);
    -- where it lands a hammer is planted (see `landHammer`).
    -- The bone's charge holds a small rocket 4 px up in the hand; let go, it is
    -- 64 up the next update and lands about 20 updates later (measured), so
    -- `lobRise` px up means it is in the air. The drawn hammer turns `lobSpin`
    -- degrees an update; an explosion within `lobLand` of a rocket's last place
    -- is where it landed. Called back, every hammer flies home drawn at
    -- `recallSpeed`, hitting what it passes within `hammerReach` (the bone
    -- club's Size, `cb test mjolnir keepbone`) times the copies' size, the
    -- reach of the spin and a landing too.
    -- One rule with every item (user: "공통 규칙이야. 망치는 무조건 휘두르기, 차징은
    -- 던지기", "몬폐눈물 아예 망치던지는걸로", "차징하면 무조건 망치가 박히고 거기서
    -- wave가 나오게"). With Brimstone, Chocolate Milk, Cursed Eye or Monstro's
    -- Lung the engine's bone never throws. It charges from the press
    -- instead (`cb test mjolnir chargemode`: the plain bone's charge sits at 1
    -- for 11 updates after the swing its press makes; theirs counts 2, 3, 4...
    -- with no swing). A hold whose
    -- charge rises `chargeRises` updates running before `throwHold` is such a
    -- charge: Soy Milk's bone also reads 2 at once, but rises only with each
    -- swing it starts again while held (`cb test mjolnir chargetrace`: 2, 2, 2,
    -- 2, 3 a swing every 4 updates; Brimstone, Lung, Chocolate Milk, Cursed Eye
    -- 2, 3, 4 with no swing). Held `throwHold` updates, any bone's attack is
    -- locked so nothing the item would fire comes out, and letting go throws
    -- hammers (see "the throw") the plain throw's distance for the same hold:
    -- the plain bone's charge is the hold less 12, up to 63, and flew charge 3
    -- 51 px in 8 updates, 34 130 px in 13, 52 197 px in 17, 63 238 px in 18
    -- (measured). With multishot one hammer goes along each shot of the
    -- engine's spread.
    chargeCount = 2,
    chargeRises = 2,
    -- The plain bone's charge before `throwHold` is held at most here: the
    -- engine throws it on letting go at 2 or more, and with Soy Milk the swing
    -- of a press reads 2 at once, so every tap was thrown and every swing
    -- ended in a throw (`cb test mjolnir chargetrace`; user: "지금 소이밀크 먹으면
    -- 연사가 7.5인데 너무느려 버근가?"). The plain bone reads 1 there anyway.
    plainCharge = 1,
    throwHold = 12,
    throwPerCharge = 3.78,
    throwLeast = 50,
    throwMostCharge = 63,
    -- A hammer is the engine's bone club flown with Shoot(1, range): range r
    -- flies 1.035 r + 8.4 px, charge x range being what counts (`cb test
    -- mjolnir clubshoot`: 50 -> 60, 100 -> 113, 150 -> 165, 238 -> 256,
    -- 300 -> 319, in 9 to 20 updates as the bone's own throw).
    shootPerRange = 1.035,
    shootBase = 8.4,
    -- The club is the engine's only while it flies out: on the last update
    -- before it would turn (its velocity no more than the last update's drop,
    -- 1.5 an update) it goes and the hammer is planted there, drawn. With
    -- Brimstone the engine fires Mom's Knives off a thrown club in the very
    -- update its velocity reaches 0 and on until it is home (`cb test mjolnir
    -- turnknife`: v 0.31 at 234.8, then two knives as it turned at 235.0;
    -- user: "나가는 비행만 엔진으로"). A Flat Stone hop whose low point is under
    -- `hopTouch` px is a touchdown (the engine's hops reach 3.5 and 0 between
    -- hops 48 high).
    hopTouch = 6,
    -- The engine's plain throw is full at 3 x MaxFireDelay of charge (63 at
    -- the bone's 21, 33 with Sad Onion x4) and flies the farthest throw times
    -- its share of that (`cb test mjolnir chargerate`); every drawn throw
    -- follows the same rule, so fire rate shortens the time to the farthest
    -- throw for all of them (user: "던지는 차징속도는 연사비례").
    throwChargePerDelay = 3,
    -- Above this fire rate (tears a second, 30 / (MaxFireDelay + 1)) a press
    -- spins the hammer at once and throws one along each shot each turn of
    -- the spin, as its head comes round to the aim, the farthest throw's
    -- distance, each planting with its field, rings and lightning and gone
    -- `autoLife` updates after it lands (user: "연사가 10을 넘어가면, 누르자마자
    -- 망치돌리고 망치를 자동으로 던지는데 해당 망치는 기존 차징발사랑 동일하게 던지고
    -- 3초후에 사라지게해줘", then "연사 10으로한거 30으로 올려주고 한바퀴 돌때마다
    -- 던지도록해주라"; the farthest throw and the field kept are the user's picks).
    autoTears = 30,
    autoLife = 90,
    autoVolume = 0.35,
    -- Monstro's Lung: its burst of tears (14, `cb test mjolnir synergies`) is
    -- thrown as as many hammers, scattered this many degrees either side of
    -- the aim (of the multishot fan's edges) and out to this share of the
    -- throw's distance.
    lungShots = 14,
    lungSpread = 20,
    lungReach = { 0.6, 1 },
    -- With Epic Fetus its burst is 3 or 4 rockets a shot, the rest within 80 px
    -- of the first (`cb test mjolnir spawns`: 3, 3 and 4); the bone fires the
    -- first only, so the rest are hammers of ours falling beside it, each
    -- exploding as the bone's rocket does, 10 x damage + 30 (`cb test mjolnir
    -- rocket`: 65 at 3.5, 96.4 at 6.64) (user: "에픽 + 폐면 미사일이 더미로
    -- 떨어지는걸로아닌데 아닌가? 그럼 여기서도 동작을 몬폐 실제 날아가는 폭탄수만큼").
    lungRockets = { 3, 4 },
    lungCluster = 80,
    rocketDamage = { 10, 30 },
    lobRise = 16,
    lobSpin = 30,
    lobLand = 80,
    strayAge = 2, -- updates old at most for a tear or Brimstone ball to count as fired with the lob
    hammerReach = 16,
    craterScale = 0.45,
    plantShake = 6,
    -- The landing hits the floor hard (user: "망치 박힐 때 확실하게 박힌 느낌으로해줘
    -- 아이작 자체 약간 그런느낌있을꺼임"): the drawn hammer comes down the last
    -- `plantDropHeight` px in `plantDrop` render frames and squashes for
    -- `plantSquash` more, and the game's own landing dust goes up, the Large
    -- Ground Poof big monsters raise as they land (1000.16 subtype 1 behind,
    -- 2 in front), with `impactRocks` rock particles (1000.4) thrown out.
    plantDrop = 4,
    plantDropHeight = 16,
    plantSquash = 6,
    plantSquashAmount = 0.18,
    impactPoof = 0.6,
    impactRocks = 5,
    impactRockSpeed = { 2.5, 5 },
    -- Cracks run out from the hammer through the floor while it stays planted
    -- (user: "크랙표시도 못넣나?"; the game has no lasting crack decal, the
    -- crater is a scorch): `crackBranches` jagged lines `crackLength` px long
    -- times the copies' size, some forking, opening in `crackOpen` render
    -- frames from the landing, squashed to the floor's slant (`crackSlant`).
    crackBranches = 7,
    crackLength = { 12, 24 },
    crackOpen = 5,
    crackSlant = 0.8,
    crackColor = { 0.09, 0.05, 0.04, 0.85 },
    crackEdge = { 0.62, 0.46, 0.38, 0.35 },
    -- The field's reach on the floor (user: "망치 설치된거 범위 표시해주고
    -- 자연스럽게"): the true radius, drawn under the enemies. It spreads out from
    -- the hammer as it lands, its rim crackles with a current running round it,
    -- and ripples go out from the hammer with every burn (5 a second).
    fieldSpread = 14,         -- render frames to spread to full size
    fieldRimSegments = 48,
    -- Many hammers planted at once (Monstro's Lung's 14, a familiar's too) drew
    -- every field, crack and current in full, thousands of sprite renders a
    -- frame (user: "렉이 좀 심하게 걸리는데"): past this many the detail of each
    -- is cut in proportion, down to the floor below.
    -- Measured (`cb test mjolnir lag`): 14 planted took the floor pass from 0.9 to
    -- 7 ms a frame, every segment a Sprite render, a Color and a few Vectors.
    -- Now each rim is drawn only where no other field covers it (the fields
    -- merge into one area), with `fieldRimMany` segments and no ripples past
    -- detailFull, in colours made once.
    detailFull = 3,
    detailLeast = 0.25,
    fieldRimMany = 32,
    -- Our charge bar (see `drawChargeBars`): the game's own chargebar.anm2,
    -- where the engine draws its own (`cb test mjolnir chargebar`, recorded
    -- beside the plain bone's: 6 px left of and 1 px under a first guess),
    -- full at the farthest throw.
    chargeBarOffset = { 12, -35 },
    -- A swing's hit pushes the enemy straight away from whoever swung, this
    -- many px an update (half on a boss), unless it takes no knockback (user:
    -- "기본넉백 넣어줘 평타에").
    swingKnockback = 8,
    fieldRippleFrames = 24,   -- each ripple's life; a new one every 12 frames
    -- Everything electric is 진's lightning (user: "노란색 번개보다는 우리 진에서
    -- 썼던 번개 색상으로 다"), its sheet's tones: glow, body, light, and a white core.
    -- Lighter than the sheet's deep blue (user: "색상 너무 진한데 연한색으로
    -- 밝게"): drawn thin over a dark floor, its deep tones read as navy.
    glow = { 0.55, 0.78, 1 },
    body = { 0.72, 0.88, 1 },
    light = { 0.93, 0.98, 1 },
    -- The holder's lasers too (user: "생성되는 테크도"): colorized, so a red beam
    -- turns 진's blue and its bright core stays pale.
    laserTint = { 3.6, 4.6, 5.6 },     -- pale; { 1, 1.9, 3.4 } came out a dark navy (recorded)
    -- A heavier swing (user: "휘두루는 소리 약간 묵직하게", then "좀 낮게 잡아서
    -- 묵직하게", picked by ear: "0.5로해줘"): the club's whoosh, times the
    -- engine's own pitch (about 0.9 to 1.1), and its hit, lower. Samples:
    -- docs/previews/thunder-hammer/swing_sound/.
    swingPitch = 0.5,
    hitPitch = 1.15,
    plantVolume = 0.7,
    plantZapVolume = 0.5,
    -- Looks and sounds (sounds still to settle with the user).
    strikeFrames = { 1, 2, 2, 2, 2, 2, 3 }, -- 진's lightning sheet: leader, strike, flash, stroke, flicker, thin, fade
    boltVolume = 0.6,
    ringVolume = 0.7,
    ringTicks = 10,
    markColor = { 0.92, 0.97, 1.1, 0.12, 0.2, 0.32 },
    fieldColor = { 0.85, 0.92, 1.1, 0.2, 0.3, 0.45 },
    -- A thrown hammer's mark (user: "번개 마킹표시로 좀 표시해줄수있나?"): a small
    -- bolt in 진's colours over each marked enemy's head, bobbing and flickering,
    -- popping in when the mark is made, until its lightning strikes.
    markGlyph = { { 2, -9 }, { -2, -2 }, { 1, -2 }, { -2, 6 } },
    -- The Brimstone ball the charged bone makes with Brimstone, and the
    -- holder's tears (Ludovico's, Monstro's Lung's...), are electric orbs
    -- (user: "혈사구체 ... 그냥 전기구체로 보이게 색깔이랑 지직거리는 이펙트",
    -- "루도비코 ... 전기구체로 보이게", Lung: "눈물만 전기로 꾸밈"), drawn as concept
    -- C "구전" (user's pick of three, with "여기에 전기 이펙트까지 추가해봐"): plain
    -- and blood tears take the orb sheet, other tears laserTint; the ball keeps
    -- its vanilla art in white (`BALL_ANM2`, `ballWhite`).
    -- `orbArcs` short arcs crackle off them, a new shape every `orbFlicker`
    -- render frames, some forking (`orbForkChance` of arcs) and some shapes with
    -- a crackle across the face (`orbCrackleChance`); every `orbFlashEvery`
    -- updates the orb flashes (`orbFlash`, white added per update). The ball's
    -- body radius in sheet pixels (times its sprite scale); a tear's is its Size.
    orbArcs = 3,
    orbFlicker = 3,
    orbArcLength = 9,
    orbBallRadius = 26,
    orbForkChance = 0.35,
    orbCrackleChance = 0.55,
    orbFlashEvery = 12,
    orbFlash = { 0.35, 0.15 },
    -- The Brimstone ball keeps its vanilla art, only white (user: "혈사구체는
    -- 그냥 흰색으로 칠해주면안되나?", "혈사구체도 색깔만 바꾸는것도 안되나?"): the
    -- vanilla animation without its red frame tint shows the pale blue sheet,
    -- colourized grey-white here.
    ballWhite = { 1, 1, 1 },
    markPop = 6,              -- render frames to pop in
    -- Swing frames to the whoosh's end: at a faster fire rate the swing plays
    -- this many frames in the time to the next one (`cb test mjolnir rate`:
    -- Soy Milk starts a swing every 4 updates, each cut at frame 4 of 10).
    swingFrames = 9,
    -- Charging, the hammer swings round the holder (user: "차징중에는 망치를 빙빙
    -- 돌리는거 가능한가? 이거는 번개안되는 내데미지 피해로"): from `throwHold`
    -- updates of holding, it turns as far out as a swing reaches (user: "실제
    -- 공격범위만큼 돌리는걸로해줘"); an enemy it passes takes the holder's damage
    -- (`spinDamage`) and rolls lightning as a swing hit does (user: "돌리는것도
    -- 번개 터지게"). Its speed follows the fire rate (user: "연사 비례하고 연사가
    -- 높아야 지금수준으로 되게 해줘", "좀 더 빠르게 할 수는 있는데 적당히
    -- 조절하라는거였어", then "기본연사때 너무 느린데 저점 보완에 고점 고정하는법없나"):
    -- `spinMax` times `spinSpeed` degrees a render frame (2.5 turns a second at
    -- 1x, 3.75 at 1.5x) at `spinTopTears` tears a second and more, below that
    -- by the square root of the tears' share of it, so a low rate is not left
    -- crawling: Mjolnir's own (MaxFireDelay 21, 1.36 tears) turns it 0.64x, 3.3
    -- tears 1x, the old speed, 5 tears 1.22x; never under `spinMin`. An enemy is
    -- hit once per `spinEvery` updates at 1x, as often more as it turns faster
    -- (user: "같이 빨라짐"): once a turn at every speed.
    -- Each spinning hammer is the engine's own club (user: "엔진 클럽으로
    -- 회전하고"), so whatever the engine gives a club's hit comes with it:
    -- poison, Jacob's Ladder's arcs, Technology's beam, fires, TNT and poop
    -- (`cb test mjolnir spinclub`, `drawnfx`). A club made by FireKnife and shot
    -- stays flying while it is held out each update: its distance the head's
    -- centre (a swing's reach less `hammerReach`), its angle the spin's, its
    -- velocity `spinPush`, more than the 1.5 an update the engine takes off, so
    -- it never turns (a turning club fires Mom's Knives with Brimstone). It is
    -- seen through, not hidden (a hidden club hits nothing, `cb test mjolnir
    -- spinclub`): the hammer and its strap are drawn where it is. A flying club
    -- hits each enemy once; taken off its hit list `every` updates after its
    -- hit, it hits again the next time round.
    spinPush = 3,
    -- A swing's reach, measured (`cb test mjolnir reach`, a size-13 enemy): its
    -- hitbox centre sits 8 out at TearRange 260 and 0.15 further per unit of
    -- range over it (29 at 400, 74 at 700); it hit an enemy 72 out and missed
    -- one 88 out at 260, hit 88 and missed 104 at 400, so the hitbox reaches
    -- 51 to 62 past its centre, before the enemy's own size; 56 here, x the
    -- hammer's scale and the swing's growth (`swingGrow`).
    swingReach = { 8, 0.15, 260, 56 },
    -- Range does not push the swing out (user: "때리는 위치가아니라 그냥 때리는
    -- 범위가 전체적으로 커지는건데"): the engine moves the swing's hitbox further
    -- out with range, as above (74 out at 700, past an enemy 40 away; `cb test
    -- mjolnir swingbox`), so Mjolnir keeps it as far out as at TearRange 260
    -- every update and grows the swing instead, `swingGrow` per unit of range
    -- over 260, so it reaches as far as the engine's pushed-out swing at every
    -- range, from right by the holder: grown s, it hits enemies 8 + 64 s out
    -- (`cb test mjolnir swingarea`: 1.75 hit 16 to 120 in front, 32 to the
    -- side, nothing behind; 2 at 260 reached past 136), and the engine's push
    -- is 0.15 a unit (Landmine's +40 tiles: 4.75, about 300 out).
    swingGrow = 0.15 / 64,
    spinSpeed = 30,
    spinTopTears = 7.5,
    spinMin = 0.25,
    spinMax = 1.5,
    spinDamage = 1,
    spinEvery = 10,
    spinVolume = 0.5,
    -- Flat Stone: at every touchdown of the engine's hops but the last
    -- lightning strikes each enemy within `skipRadius` (the bolt's 2x).
    skipRadius = 36,
    -- The strap (user: "망치 줄달아서 줄 달고 돌리는걸로. 휘두르는건 동일한데 차징때
    -- 돌리는거 ... 줄잡고 돌리는느낌으로. 박혀있을때도 줄 늘어진모습 보이고 날아갈때도",
    -- then "이 사진끝에 보이는 이런줄"): a flat leather strap drawn as pixel art in
    -- the hammer's own strap leather (gfx/effects/conch_mjolnir_strap.png, by
    -- docs/previews/thunder-hammer/strap_sprite.py) after a code-drawn loop
    -- looked foreign (user: "hook이 그냥 어색해보여 너무 톤이달라 ... 그냥 그림으로
    -- 그리는게나을듯?"). It hangs from the ring at the end of the grip: under
    -- gravity from a held hammer, leaning as the holder moves, down the handle of
    -- a planted one; it trails behind a flying hammer and is pulled from the
    -- holder's hands while the hammer swings round. Screen px, x the hammer's scale.
    headPivot = 9,            -- the head's centre below the Spin cell's pivot (the Thor set's crackle)
    headShare = 0.85,         -- a club cell's head: across the cell's centre from the ring, this far
    ropeDrop = 1.5,           -- a hanging strap starts this far under the ring's centre
    ropeLoop = 10,            -- the pulled strap is never shorter behind the holder
    ropePulled = 12,          -- the Pulled frame's length, stretched to fit
    ropeFlutter = 20,         -- degrees either way behind a flying hammer
    ropeLean = 1.5,           -- the holder's speed per step of lean (Hang-2 .. Hang2)
    ropeHand = 6,             -- the pulled strap reaches this far out from the holder's hands,
    ropeHandHeight = 6,       -- this high off the floor
}

-- Per player, by GetPtrHash: phase "hand" | "out" | "planted" | "back" |
-- "lob" (the hammers of a throw), the bone (EntityPtr), the hammers thrown
-- (see "the throw"), marks (enemy hash -> EntityPtr), strikes queued from
-- damage callbacks, the enemies the fields hold, the last attack input and the
-- frame of a swing hit's recoil snapshot. Nothing is saved: a run continues
-- with the hammer in hand.
local states = {}
local bolts, rings = {}, {}
local orbs = {}               -- entity hash -> EntityPtr of an electric orb (tint and arcs)
local BRIMSTONE_BALL = EffectVariant and EffectVariant.BRIMSTONE_BALL or 113
local SMALL_ROCKET = EffectVariant and EffectVariant.SMALL_ROCKET or 118
local BOMB_EXPLOSION = EffectVariant and EffectVariant.BOMB_EXPLOSION or 1
local HAEMO_TRAIL = EffectVariant and EffectVariant.HAEMO_TRAIL or 111
local FETUS_TEAR = TearVariant and TearVariant.FETUS
-- Brimstone on the weapon: the item, or the modifier bit others give (the bit
-- stays on the bone under Mjolnir, `cb test mjolnir modifiers`).
local BRIMSTONE_BIT = WeaponModifier and WeaponModifier.BRIMSTONE or 4
local LUNG_BIT = WeaponModifier and WeaponModifier.MONSTROS_LUNG or 8
local boltSoundDue = false

local function copyScale(copies) return 1 + M.data.copyBonus * math.max(0, copies - 1) end
local function boltChance(luck) return M.data.boltChance + M.data.boltChancePerLuck * (luck or 0) end
local function rolls(roll, luck) return roll < boltChance(luck) end
-- Whether `player`'s lightning strikes this time (`boltChance`): a swing hit
-- and a spin's roll it (the Thor set's swings strike always), and so does each
-- hop of the set's chain (benches stub it).
function M.rollLightning(player)
    return rolls(player:GetCollectibleRNG(ID):RandomFloat(), player.Luck)
end
local function fieldRadius(tearRange) return tearRange * M.data.fieldRangeShare end
-- Set only by `cb test mjolnir chargemode` (through the hook table at the end)
-- to watch the engine's own charge without the throw lock.
local holdOpen = false

local function copies(player)
    return ID > 0 and player and player:GetCollectibleNum(ID) or 0
end

local function acting(player)
    return player and player:Exists() and not player:IsDead()
        and not (type(player.IsCoopGhost) == "function" and player:IsCoopGhost())
end

local function colorOf(c, alpha)
    return Color(c[1], c[2], c[3], alpha or 1, c[4], c[5], c[6])
end

local function ownerOf(knife)
    if not knife then return nil end
    if knife.SubType == HITBOX and type(knife.GetHitboxParentKnife) == "function" then
        local parent = knife:GetHitboxParentKnife()
        if parent then knife = parent end
    end
    -- The clubs multishot adds hang off the first: their Parent is that club
    -- (`cb test mjolnir multiclubs`).
    local parent = knife.Parent
    if parent and parent.Type == EntityType.ENTITY_KNIFE and BONE_KNIVES[parent.Variant] then
        knife, parent = parent:ToKnife(), parent.Parent
    end
    -- A familiar that copies the holder's attack (Incubus, Twisted Pair's
    -- babies) swings its own club, its Parent the familiar (`cb test mjolnir
    -- familiars`): it is the holder's Mjolnir too, at the familiar's share of
    -- the damage (user: "인큐 + 페어도 적용되게 못하나?").
    local child = M.fetus.of(parent)
    if child then
        local owner = child.owner.Ref
        return owner and owner:ToPlayer(), parent
    end
    if parent and parent.Type == EntityType.ENTITY_FAMILIAR then
        local familiar = parent:ToFamiliar()
        if familiar and familiar.Player then return familiar.Player, familiar end
        return nil
    end
    if parent then return parent:ToPlayer() end
    return knife and knife.SpawnerEntity and knife.SpawnerEntity:ToPlayer() or nil
end

-- A club multishot added: its Parent is another bone club.
local function isExtra(knife)
    local parent = knife.Parent
    return parent ~= nil and parent.Type == EntityType.ENTITY_KNIFE and BONE_KNIVES[parent.Variant] == true
end

local function eligible(npc)
    return npc ~= nil and npc:Exists() and not npc:IsDead() and npc:IsVulnerableEnemy()
        and not npc:HasEntityFlags(EntityFlag.FLAG_FRIENDLY)
end

-- With 파동, every enemy a wave Mjolnir sends strikes (the swing's fan and a
-- planted hammer's ring) rolls lightning as a swing hit does (user: "파동으로
-- 번개 trigger 되게해주라. 확률적으로"), sure with the Thor set (user: "'토르'인
-- 경우 모든 공격이 번개 확률 100%"); the bolt waits for the next update.
local function waveLightning(player, share)
    local ptr = EntityPtr(player)
    return function(target)
        local holder = ptr.Ref and ptr.Ref:ToPlayer()
        local npc = target and type(target.ToNPC) == "function" and target:ToNPC() or nil
        local st = holder and states[GetPtrHash(holder)]
        if not st or not eligible(npc) then return end
        if Thor.always(holder) or M.rollLightning(holder) then
            st.pending[#st.pending + 1] = { ptr = EntityPtr(npc), share = share or 1 }
        end
    end
end

local function enemiesNear(position, radius)
    local list = {}
    for _, e in ipairs(Isaac.FindInRadius(position, radius + 80, EntityPartition.ENEMY)) do
        local npc = e:ToNPC()
        if eligible(npc) and npc.Position:Distance(position) <= radius + npc.Size then list[#list + 1] = npc end
    end
    return list
end

local soundIds = {}
local function playVanilla(id, volume, pitch)
    SFXManager():Play(id, Sound.volume(volume), 0, false, pitch or 1)
end

local function playSound(name, volume)
    if soundIds[name] == nil then
        local id = Isaac.GetSoundIdByName and Isaac.GetSoundIdByName(name)
        soundIds[name] = type(id) == "number" and id > 0 and id or false
    end
    if soundIds[name] then SFXManager():Play(soundIds[name], Sound.volume(volume), 0, false, 0.95 + math.random() * 0.1) end
end

-- ------------------------------------------------------------------ the club
-- The hammer is drawn on the bone itself. The engine splits a swing over two
-- knives with the same animation (`cb test mjolnir knives`): the club shows
-- only its layer 0, the bone, and the swing's hitbox only its layer 1, the
-- whoosh. Both get the hammer's sheet, which holds the hammer and its own
-- whoosh; a sheet is replaced per layer, so both layers. The scythe (Mom's
-- Knife) and its hitbox take the club's animation file first, which shows
-- every layer, so the engine's split is set again (left as it was, the club
-- drew a second whoosh). The original comes back when the holder loses the
-- item or the mod unloads.
local SKIN_LAYERS = { 0, 1 }

local function split(sprite, hitbox)
    if type(sprite.GetLayer) ~= "function" then return end
    for layer = 0, 1 do
        local state = sprite:GetLayer(layer)
        if state and type(state.SetVisible) == "function" then state:SetVisible((layer == 1) == hitbox) end
    end
end

local function replaceSheet(sprite, path)
    for _, layer in ipairs(SKIN_LAYERS) do sprite:ReplaceSpritesheet(layer, path) end
    sprite:LoadGraphics()
end
local function sheetPath(sprite)
    local layer = type(sprite.GetLayer) == "function" and sprite:GetLayer(0)
    local path = layer and layer:GetSpritesheetPath() or nil
    local april = ConchBlessing.AprilFools
    if path and april and april.OriginalSheet then return april.OriginalSheet(path, sprite) end
    return path
end

-- The sheet a club wears: Mjolnir's, or with the Thor set Stormbreaker's,
-- turned for the way its animation swings (`Thor.sheetFor`).
function M.sheetOf(knife, owner, sprite)
    owner = owner or ownerOf(knife)
    return owner and Thor.sheetFor(owner, (sprite or knife:GetSprite()):GetAnimation()) or HAMMER_SHEET
end

local function skin(knife, on, owner)
    local data = knife:GetData()
    local hitbox = knife.SubType == HITBOX
    if on then
        local sprite = knife:GetSprite()
        local path = sheetPath(sprite)
        local want = M.sheetOf(knife, owner, sprite)
        if data.cbMjolnirSheet ~= nil and path == nil then return end
        local lower = path and path:lower()
        if data.cbMjolnirSheet ~= nil and lower:find("conch_mjolnir_", 1, true) then
            -- dressed already: only the sheet follows the set and the swing's way
            if not lower:find(want:match("[^/]+$"), 1, true) then replaceSheet(sprite, want) end
            return
        end
        if data.cbMjolnirSheet == nil then data.cbMjolnirSheet = path or false end
        if knife.Variant ~= CLUB and type(sprite.GetFilename) == "function" then
            if data.cbMjolnirAnm2 == nil then data.cbMjolnirAnm2 = sprite:GetFilename() end
            local animation, frame = sprite:GetAnimation(), sprite:GetFrame()
            sprite:Load(CLUB_ANM2, false)
            replaceSheet(sprite, want)
            split(sprite, hitbox)
            sprite:Play(animation ~= "" and animation or "Idle", true)
            sprite:SetFrame(frame)
            return
        end
        replaceSheet(sprite, want)
    elseif data.cbMjolnirSheet ~= nil then
        local sprite = knife:GetSprite()
        local original, anm2 = data.cbMjolnirSheet, data.cbMjolnirAnm2
        data.cbMjolnirSheet, data.cbMjolnirAnm2 = nil, nil
        if anm2 then
            sprite:Load(anm2, true)
            split(sprite, hitbox)
        elseif original then
            replaceSheet(sprite, original)
        elseif type(sprite.Reload) == "function" then
            sprite:Reload()
        end
    end
end

-- Extra copies make the hammer bigger. A swing hits what the hitbox's picture
-- covers, its SpriteScale; EntityKnife.Scale and Size changed nothing (`cb
-- test mjolnir swingarea`). The knife's own scale and picture size are kept
-- and multiplied.
local function setScale(knife, scale, visible)
    local data = knife:GetData()
    if data.cbMjolnirScale == nil then
        if scale == 1 then return end
        data.cbMjolnirScale = knife.Scale
    end
    -- the picture from its own size: Incubus's club and whoosh are drawn at 0.8
    -- (`cb test mjolnir petswing`), and the whoosh's picture is what a swing hits
    if data.cbMjolnirSprite == nil then data.cbMjolnirSprite = Vector(knife.SpriteScale.X, knife.SpriteScale.Y) end
    local base, picture = data.cbMjolnirScale, data.cbMjolnirSprite
    knife.Scale = base * scale
    if visible then knife.SpriteScale = Vector(picture.X * scale, picture.Y * scale) end
    if scale == 1 then data.cbMjolnirScale, data.cbMjolnirSprite = nil, nil end
end

local function clubOf(player, st)
    local club = st.club and st.club.Ref
    if club and club:Exists() then return club:ToKnife() end
    st.club = nil
    if st.home then return end
    local hash = GetPtrHash(player)
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
        -- (a club removed this update, a spin's let go, is still listed, its data gone)
        local data = BONE_KNIVES[e.Variant] and e:Exists() and e:GetData()
        if data and e.SubType ~= HITBOX and not isExtra(e) and not data.cbMjolnirHammer and not data.cbMjolnirSpin then
            local knife = e:ToKnife()
            local owner, familiar = ownerOf(knife)
            if owner and not familiar and GetPtrHash(owner) == hash then
                st.club = EntityPtr(knife)
                return knife
            end
        end
    end
end

-- The clubs multishot added to `club`; they follow its distance out and back.
local function extrasOf(club)
    local list = {}
    local hash = GetPtrHash(club)
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE, club.Variant)) do
        if e.SubType ~= HITBOX and e.Parent and GetPtrHash(e.Parent) == hash then list[#list + 1] = e:ToKnife() end
    end
    return list
end

local function hitboxesOf(club)
    local list = {}
    local hash = GetPtrHash(club)
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE, club.Variant, HITBOX)) do
        local hitbox = e:ToKnife()
        local parent = hitbox and type(hitbox.GetHitboxParentKnife) == "function" and hitbox:GetHitboxParentKnife()
        if parent and GetPtrHash(parent) == hash then list[#list + 1] = hitbox end
    end
    return list
end

-- The hitbox draws the whoosh, so it wears the hammer's sheet too. What a
-- swing hits is the hitbox's picture, its SpriteScale (`Scale` and `Size`
-- changed nothing, `cb test mjolnir swingarea`), so the whoosh grows with the
-- hammer's size and with range (`grow`, see `swingGrow`).
local function dressClub(club, scale, grow, owner)
    skin(club, true, owner)
    setScale(club, scale, true)
    local hitboxes = hitboxesOf(club)
    for _, hitbox in ipairs(hitboxes) do
        skin(hitbox, true, owner)
        setScale(hitbox, scale * (grow or 1), true)
    end
    return hitboxes
end

-- See `swingGrow`: how much bigger the swing is at `player`'s range.
function M.swingGrowth(player)
    local r = M.data.swingReach
    return 1 + M.data.swingGrow * math.max(0, player.TearRange - r[3])
end

-- A swing finishes before the next begins: the engine starts one every fire
-- delay and cuts the last wherever it stood, so at a fast fire rate it plays
-- faster. Only the picture changes; the hits keep the engine's timing.
local function pace(player, club, hitboxes)
    local speed = 1
    local sprite = club:GetSprite()
    if not club:IsFlying() and sprite:GetAnimation():sub(1, 5) == "Swing" then
        speed = math.max(1, M.data.swingFrames / (math.max(0, player.MaxFireDelay) + 1))
    end
    if sprite.PlaybackSpeed ~= speed then sprite.PlaybackSpeed = speed end
    for _, hitbox in ipairs(hitboxes or {}) do
        local own = hitbox:GetSprite()
        if own and own.PlaybackSpeed ~= speed then own.PlaybackSpeed = speed end
    end
end

local function undressClub(club)
    skin(club, false)
    setScale(club, 1, true)
    for _, hitbox in ipairs(hitboxesOf(club)) do
        Chain.restore(hitbox)
        skin(hitbox, false)
        setScale(hitbox, 1, true)
    end
end

-- ------------------------------------------------------------------ attacks
-- `quiet`: no bolt sound (the Thor set's surge volley plays one of its own).
local function addBolt(position, quiet)
    -- one bolt drawn a spot an update: an enemy in several fields is struck by
    -- each, but the bolts would only stack on the same pixels
    for _, bolt in ipairs(bolts) do
        if bolt.age == 0 and math.abs(bolt.position.X - position.X) < 2 and math.abs(bolt.position.Y - position.Y) < 2 then
            if not quiet then boltSoundDue = true end
            return
        end
    end
    bolts[#bolts + 1] = { position = Vector(position.X, position.Y), age = 0, shape = math.random(4),
        flip = math.random() < 0.5 }
    if not quiet then boltSoundDue = true end
end

-- One strong bolt on `npc`. With the Thor set it is 5x and fills the surge
-- gauge (`Thor.struck`); `second` is the surge's second strike. `volley` is a bolt of the set's surge
-- volley on every enemy in the room: struck once, quietly (the volley has one
-- sound), filling no gauge and going on nowhere (user: "폭주게이지 충전하는데
-- 쓰지말고").
local function strike(player, npc, scale, second, volley, floorSpot)
    if not floorSpot and not eligible(npc) then return end
    local damage = player.Damage * (Thor.boltDamage(player) or M.data.boltDamage) * scale
    local spot = floorSpot or Vector(npc.Position.X, npc.Position.Y)
    DamageProvenance.withTriggeredSource(player, BOLT_KEY, nil, BOLT_KEY, function()
        M.lightning.strike(npc, damage, player)
    end)
    addBolt(spot, volley)
    if volley or not npc then return end
    Thor.struck(player, npc, spot, damage, scale, second)
end
M.strike = strike
M.addBolt = addBolt

-- Coal boosts only the current, never its bolt or a chain hop.
function M.weakHit(player, npc, scale, fieldBonus)
    if not eligible(npc) then return end
    local d = M.data
    local applied
    DamageProvenance.withTriggeredSource(player, "mjolnir_current", nil, "mjolnir_current", function()
        applied = M.lightning.hit(npc, (player.Damage * d.weakShare + (fieldBonus or 0)) * scale, player)
    end)
    M.finishWeakHit(player, npc, scale)
    return applied ~= false
end

-- A chain arrives here after its electric laser has dealt the damage.
function M.finishWeakHit(player, npc, scale)
    if not eligible(npc) then return end
    local duration = M.data.weakFreeze
    npc:AddFreeze(EntityRef(player), duration)
    local st = states[GetPtrHash(player)]
    if st then
        st.paralysed = st.paralysed or {}
        st.paralysed[GetPtrHash(npc)] = { ptr = EntityPtr(npc), till = Game():GetFrameCount() + duration }
    end
    if Thor.always(player) or M.rollLightning(player) then strike(player, npc, scale) end
end

local function burstMarks(player, st, scale)
    for _, ptr in pairs(st.marks) do
        local npc = ptr.Ref and ptr.Ref:ToNPC()
        if npc then strike(player, npc, scale) end
    end
    st.marks = {}
end

-- The catch's thunder ring: every enemy within reach takes `ringDamage` and is
-- pushed away (the Thor set's surge opens with it too). `harmless`: the
-- ring only, drawn and heard, touching nothing (the set's completion).
local function thunderRing(player, scale, harmless, center)
    local d = M.data
    center = center or player.Position
    local damage = player.Damage * d.ringDamage * scale
    for _, npc in ipairs(harmless and {} or enemiesNear(center, d.ringRadius)) do
        DamageProvenance.withTriggeredSource(player, RING_KEY, nil, RING_KEY, function()
            npc:TakeDamage(damage, 0, EntityRef(player), 0)
        end)
        local away = npc.Position - center
        if away:Length() < 0.01 then away = Vector(1, 0) end
        npc:AddVelocity(away:Resized(d.ringPush))
    end
    rings[#rings + 1] = { position = Vector(center.X, center.Y), age = 0, seed = math.random(1000) }
    playSound(THUNDER_SOUND, d.ringVolume)
end
M.thunderRing = thunderRing

-- Mjolnir's waves are Technology's (user: "tech 먹은 파동 기준"), or Brimstone's
-- when the holder has Brimstone (user: "웨이브 + 묠니르 + 혈사 하면 웨이브에서
-- 나오는게 혈사웨이브로"; the wave adds the look and repeated strikes itself).
local function brimstone(player)
    local item = CollectibleType and CollectibleType.COLLECTIBLE_BRIMSTONE
    if item and player:HasCollectible(item) then return true end
    local weapon = type(player.GetWeapon) == "function" and player:GetWeapon(1)
    local bits = weapon and type(weapon.GetModifiers) == "function" and weapon:GetModifiers() or 0
    return bits & BRIMSTONE_BIT ~= 0
end

-- With 파동, one ring wave from a planted hammer at `spot`.
local function pulse(player, spot, scale)
    local wave = ConchBlessing.wave
    if not wave or type(wave.fireRing) ~= "function" then return end
    local d = M.data
    wave.fireRing(player, spot, nil, { tech = not brimstone(player), damage = player.Damage * d.pulseDamage * scale,
        freeze = d.pulseFreeze, freezeColor = colorOf(d.fieldColor), onStrike = waveLightning(player) })
end

-- One displacement per target, even where many fields overlap. As with the
-- swing, anchored enemies stay put and bosses receive half the impulse.
local function pushEnemy(npc, delta, speed)
    if type(npc.AddVelocity) ~= "function" or delta:Length() < 0.01 then return end
    if EntityFlag and type(npc.HasEntityFlags) == "function" then
        for _, name in ipairs({ "FLAG_NO_KNOCKBACK", "FLAG_NO_PHYSICS_KNOCKBACK" }) do
            if EntityFlag[name] and npc:HasEntityFlags(EntityFlag[name]) then return end
        end
    end
    local boss = type(npc.IsBoss) == "function" and npc:IsBoss()
    npc:AddVelocity(delta:Resized(speed * (boss and 0.5 or 1)))
end

-- Every planted hammer holds its own field and sends its own rings (user:
-- "전부 박히고 각자 장판인데 wave가 파동하는것도 전부 동일하게"), at its thrower's
-- share; an enemy in two fields is burnt by both.
local function holdField(player, st, scale)
    local d = M.data
    local now = Game():GetFrameCount()
    local radius = fieldRadius(player.TearRange)
    local pulls, coal
    local held = {}
    st.paralysed = st.paralysed or {}
    for _, h in ipairs(st.hammers or {}) do
        if h.state == "planted" then
            if coal == nil then
                local c = CollectibleType or {}
                coal = c.COLLECTIBLE_LUMP_OF_COAL and player:HasCollectible(c.COLLECTIBLE_LUMP_OF_COAL) or false
                if c.COLLECTIBLE_STRANGE_ATTRACTOR and player:HasCollectible(c.COLLECTIBLE_STRANGE_ATTRACTOR) then pulls = {} end
            end
            local discharged = false
            local power = scale * h.share
            local bonus = coal and h.distance * d.coalPerUnit or 0
            if h.tick > 0 and h.tick % d.pulseTicks == 0 then pulse(player, h.spot, power) end
            for _, npc in ipairs(enemiesNear(h.spot, radius + (pulls and d.fieldPullMargin or 0))) do
                local hash = GetPtrHash(npc)
                local distance = pulls and npc.Position:Distance(h.spot)
                if pulls and (not pulls[hash] or distance < pulls[hash].distance) then
                    pulls[hash] = { npc = npc, spot = h.spot, distance = distance }
                end
                if not distance or distance <= radius + npc.Size then
                    held[#held + 1] = { ptr = EntityPtr(npc), spot = h.spot }
                    local last = h.fieldHits[hash]
                    if not last or now - last >= d.fieldEvery then
                        h.fieldHits[hash] = now
                        if M.weakHit(player, npc, power, bonus) then discharged = true end
                    end
                end
            end
            if discharged and M.projectiles.shielded(player) then M.projectiles.clearShots(h.spot, radius) end
        end
    end
    if pulls then
        for _, row in pairs(pulls) do
            if eligible(row.npc) and row.distance > row.npc.Size then
                pushEnemy(row.npc, row.spot - row.npc.Position, d.fieldPull)
            end
        end
    end
    -- Paralysed by a weak hit (a field's or the chain's): held still, bosses too
    -- (they shrug off freezes).
    for hash, row in pairs(st.paralysed) do
        local npc = row.ptr.Ref
        if row.till <= now or not (npc and npc:Exists()) then
            st.paralysed[hash] = nil
        else
            npc.Velocity = Vector.Zero
            npc:SetColor(colorOf(d.fieldColor), 2, 3, false, false)
        end
    end
    st.held = held
end

-- ------------------------------------------------------------------ the throw
-- Every hammer thrown is the engine's own bone club (user: "코드 재사용하면 이럴일
-- 없잖아. 일관되게 망치 던지고 망치가 남아있으면 이럴일도없는데"): a club made with
-- FireKnife from whoever throws it (the holder, or a familiar that swings the
-- holder's hammer) and flown with Shoot, so whatever the engine gives a thrown
-- club it has (Technology's beam to it, Tech X's ring on it, Flat Stone's hops,
-- `cb test mjolnir clubshoot`, `clubspawn`, `techlink`). Where it stops it is
-- held, hidden and out of collision, and drawn planted; called back it flies
-- home on its own and is taken away there. The holder's own bone never leaves
-- the hand: from `throwHold` its attack is locked and its charge emptied.
-- Each hammer (`st.hammers`): its club, whoever threw it (`home`), the share of
-- the holder's damage and its size, auto (thrown above `autoTears`, gone
-- `autoLife` after landing) or not (called back by a press), and its state
-- "out" | "planted" | "back".
local POOF02 = EffectVariant and EffectVariant.POOF02 or 16
local ROCK_PARTICLE = EffectVariant and EffectVariant.ROCK_PARTICLE or 4

-- The distance from `point` to the segment `a`-`b`.
local function segmentDistance(point, a, b)
    local ab = b - a
    local length = ab:LengthSquared()
    if length < 0.0001 then return point:Distance(a) end
    local t = math.max(0, math.min(1, (point - a):Dot(ab) / length))
    return point:Distance(a + ab * t)
end

-- What a tear can hit besides enemies, the hammer hits too (user: "망치가 눈물,
-- 불 끌수있게해주고 tnt?도 상호작용할수있게해줘"): fireplaces, and the grid's TNT,
-- poop and fire, within `reach` of where it passes, once a pass (or again after
-- `every` updates, for the spin). The spin and every landing go through here;
-- a hammer in flight is the engine's club and hits them itself.
local WORLD_GRIDS = {}
for _, name in ipairs({ "GRID_TNT", "GRID_POOP", "GRID_FIREPLACE" }) do
    local kind = GridEntityType and GridEntityType[name]
    if kind then WORLD_GRIDS[kind] = true end
end
local FIREPLACE = EntityType and EntityType.ENTITY_FIREPLACE or 33
local AROUND = { Vector(0, 0), Vector(1, 0), Vector(-1, 0), Vector(0, 1), Vector(0, -1) }

local function due(hits, key, now, every)
    local last = hits[key]
    if last and (not every or now - last < every) then return false end
    hits[key] = now
    return true
end

local function hitWorld(player, from, to, reach, damage, hits, every)
    local now = Game():GetFrameCount()
    local ref = EntityRef(player)
    for _, e in ipairs(Isaac.FindByType(FIREPLACE)) do
        if e:Exists() and segmentDistance(e.Position, from, to) <= reach + (e.Size or 0)
            and due(hits, "fire" .. GetPtrHash(e), now, every) then
            DamageProvenance.withTriggeredSource(player, DRAWN_KEY, nil, DRAWN_KEY, function()
                e:TakeDamage(damage, 0, ref, 0)
            end)
        end
    end
    local room = Game():GetRoom()
    if type(room.GetGridIndex) ~= "function" then return end
    local steps = math.max(1, math.ceil(from:Distance(to) / 20))
    for i = 0, steps do
        local point = from + (to - from) * (i / steps)
        for _, side in ipairs(AROUND) do
            local index = room:GetGridIndex(point + side * reach)
            local grid = index and index >= 0 and room:GetGridEntity(index)
            if grid and WORLD_GRIDS[grid:GetType()] and due(hits, "grid" .. index, now, every) then
                if type(room.DamageGrid) == "function" then
                    room:DamageGrid(index, math.max(1, math.floor(damage)))
                elseif type(grid.Hurt) == "function" then
                    grid:Hurt(math.max(1, math.floor(damage)))
                end
            end
        end
    end
end

local function impact(player, planted, scale)
    local d = M.data
    planted.landedAt = Isaac.GetFrameCount()
    planted.seed = math.random(1, 99991)
    local owner = player and player:ToPlayer()
    if owner then
        hitWorld(owner, planted.spot, planted.spot, d.hammerReach * scale, owner.Damage * d.throwDamage * scale, {})
        M.terrain.hit(owner, planted.terrain, planted.spot, planted.spot, d.hammerReach * scale)
    end
    for _, subType in ipairs({ 1, 2 }) do
        local poof = Isaac.Spawn(EntityType.ENTITY_EFFECT, POOF02, subType, planted.spot, Vector.Zero, player)
        if poof then poof.SpriteScale = Vector(d.impactPoof * scale, d.impactPoof * scale) end
    end
    local low, high = d.impactRockSpeed[1], d.impactRockSpeed[2]
    for i = 1, d.impactRocks do
        local angle = math.rad(i * 360 / d.impactRocks + math.random(-25, 25))
        local speed = low + math.random() * (high - low)
        Isaac.Spawn(EntityType.ENTITY_EFFECT, ROCK_PARTICLE, 0, planted.spot,
            Vector(math.cos(angle) * speed, math.sin(angle) * speed), player)
    end
end

local function hammerKnife(h)
    local k = h.knife and h.knife.Ref
    return k and k:Exists() and k:ToKnife() or nil
end

-- The engine's club of a hammer goes as it stops (see `hopTouch`).
local function dropKnife(h)
    local k = hammerKnife(h)
    if k then k:Remove() end
    h.knife = nil
end

local function dropHammer(h)
    local crater = h.crater and h.crater.Ref
    if crater and crater:Exists() then crater:Remove() end
    M.carry.drop(h)
    dropKnife(h)
    Lasers.drop(h)
    h.crater = nil
end

local function dropHammers(st)
    for _, h in ipairs(st.hammers or {}) do dropHammer(h) end
    st.hammers, st.held = nil, {}
end

-- A hammer of `home`'s (the holder or a familiar) at its share and size.
local function newHammer(st, home, share, size, auto, reach, origin)
    local h = { home = EntityPtr(home), share = share, size = size, auto = auto, reach = reach,
        origin = origin or Vector(home.Position.X, home.Position.Y), state = "out", tick = 0, fieldHits = {} }
    st.hammers = st.hammers or {}
    st.hammers[#st.hammers + 1] = h
    return h
end

-- It lands at `at` (kept in the room): its club gone, drawn planted over a
-- crater, its field from now on. One shake and landing sound an update.
local function plantHammer(player, st, h, scale, at)
    local d = M.data
    local room = Game():GetRoom()
    if type(room.GetClampedPosition) == "function" then at = room:GetClampedPosition(at, 10) end
    dropKnife(h)
    h.state, h.spot, h.tick, h.plantedAt = "planted", Vector(at.X, at.Y), 0, Isaac.GetFrameCount()
    h.distance = h.origin:Distance(h.spot)
    local size = scale * h.size
    local crater = Isaac.Spawn(EntityType.ENTITY_EFFECT, EffectVariant.BOMB_CRATER, 0, h.spot, Vector.Zero, player)
    if crater then
        crater.SpriteScale = Vector(d.craterScale * size, d.craterScale * size)
        h.crater = EntityPtr(crater)
    end
    impact(player, h, size)
    if h.engineLasers then
        Lasers.keep(player, h, h.spot, h.engineLasers.ring1 and M.plantedHeadOffset(h))
    end
    local frame = Game():GetFrameCount()
    if st.landedSound ~= frame then
        st.landedSound = frame
        Game():ShakeScreen(d.plantShake)
        playVanilla(PLANT_SOUND, d.plantVolume)
        playVanilla(PLANT_ZAP_SOUND, d.plantZapVolume)
    end
    -- With Wave, the landing sends the first ring wave all round the hammer
    -- (user: "망치 박히면 wave 원형으로 쏘게해줘"); holdField sends the rest.
    pulse(player, h.spot, scale * h.share)
    burstMarks(player, st, scale)
end

-- Called back: every hammer not thrown on its own flies home, drawn, from
-- where it is planted or still flying out (see `updateHammers`).
local function recallHammers(st)
    for _, h in ipairs(st.hammers or {}) do
        local k = hammerKnife(h)
        local at = h.spot or (k and k.Position)
        if at and not h.auto and h.state ~= "back" then
            local crater = h.crater and h.crater.Ref
            if crater and crater:Exists() then crater:Remove() end
            if h.terrain == nil and k then h.terrain = M.terrain.forKnife(k) end
            dropKnife(h)
            h.crater, h.state, h.at, h.hit, h.age = nil, "back", Vector(at.X, at.Y), {}, 0
            M.terrain.newPass(h.terrain)
        end
    end
    st.phase, st.held = "back", {}
end

-- A hammer flying home from `from` to `to` hits each enemy it passes once a
-- flight (`hit`) for the throw's damage at its share and marks it, as the
-- engine's club does flying out.
local function hitAlong(player, st, from, to, scale, share, hit)
    local d = M.data
    local reach = d.hammerReach * scale
    local damage = player.Damage * d.throwDamage * scale * share
    local ref = EntityRef(player)
    hitWorld(player, from, to, reach, damage, hit)
    local mid = (from + to) * 0.5
    for _, e in ipairs(Isaac.FindInRadius(mid, from:Distance(to) * 0.5 + reach + 80, EntityPartition.ENEMY)) do
        local npc = e:ToNPC()
        local hash = npc and GetPtrHash(npc)
        if eligible(npc) and not hit[hash] and segmentDistance(npc.Position, from, to) <= reach + npc.Size then
            hit[hash] = true
            DamageProvenance.withTriggeredSource(player, DRAWN_KEY, nil, DRAWN_KEY, function()
                npc:TakeDamage(damage, 0, ref, 0)
            end)
            if eligible(npc) then st.marks[hash] = EntityPtr(npc) end
        end
    end
end

local function catch(player, st, scale)
    burstMarks(player, st, scale)
    local home = st.home and st.home.Ref
    thunderRing(player, scale, false, home and home.Position)
    st.phase, st.held, st.rose = "hand", {}, false
end

-- Epic Fetus's lob (see `lobRise`): every small rocket the holder makes, hidden
-- from its first update and drawn as a hammer once it has flown.
local function lobsOf(st)
    st.lobs = st.lobs or {}
    return st.lobs
end

local function airborne(rocket)
    local offset = rocket.PositionOffset
    return offset ~= nil and offset.Y < -M.data.lobRise
end

local function flyingLob(st)
    for _, lob in ipairs(lobsOf(st)) do
        local rocket = lob.rocket and lob.rocket.Ref
        if rocket and rocket:Exists() and airborne(rocket) then return true end
    end
    return false
end

-- The bone stays in the hand, hidden, while its hammer is away, and the holder
-- cannot attack (one hammer at a time, user decision); the attack input is
-- still read, so a press calls the hammer back (`cb test mjolnir keepbone`).
local function lockBone(player, club, st)
    if club then club.Visible = false end
    if st.locked or type(player.SetCanShoot) ~= "function" then return end
    st.locked = { could = type(player.CanShoot) ~= "function" or player:CanShoot() }
    player:SetCanShoot(false)
end

local function unlockBone(player, club, st)
    if club then club.Visible = true end
    local locked = st.locked
    st.locked = nil
    if locked and player and type(player.SetCanShoot) == "function" then player:SetCanShoot(locked.could) end
end

-- A Flat Stone hop touches down: lightning on each enemy near it, or on the
-- floor when there is none.
local function skipStrike(player, spot, scale)
    local struck = false
    for _, npc in ipairs(enemiesNear(spot, M.data.skipRadius * scale)) do
        strike(player, npc, scale)
        struck = true
    end
    if not struck then strike(player, nil, scale, nil, nil, spot) end
end

-- Charging (see `spinSpeed`): the hammer's head swings round the holder as far
-- out as a swing reaches and hits what it passes for the holder's damage.
local function swingReach(player, scale)
    local r = M.data.swingReach
    return r[1] + r[4] * scale * M.swingGrowth(player)
end

local function spinAngle(st)
    return (st.spinBase or 0) + (Isaac.GetFrameCount() - st.spinAt) * M.data.spinSpeed / 2 * (st.spinRate or 1)
end

-- The spin's speed for the holder's fire rate, `spinMax` from `spinTopTears`
-- tears a second, by the square root below (see `spinSpeed`); set when a
-- spin starts.
function M.spinRate(player)
    local d = M.data
    local delay = tonumber(player.MaxFireDelay) or 10
    if delay + 1 <= 0 then return d.spinMax end
    local share = math.min(1, 30 / (delay + 1) / d.spinTopTears)
    return math.max(d.spinMin, d.spinMax * math.sqrt(share))
end


-- How many hammers the bone's multishot spread throws (and swings round).
local function shotsOf(player)
    local params = type(player.GetMultiShotParams) == "function" and player:GetMultiShotParams(BONE)
    local n = params and type(params.GetNumTears) == "function" and params:GetNumTears() or 1
    return math.max(1, n)
end

-- The clubs of the familiars that copy `player`'s attack (Incubus, Twisted
-- Pair's babies; see `ownerOf`).
local function familiarClubsOf(player)
    local list, hash = {}, GetPtrHash(player)
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
        -- (a club removed this update, a spin's let go, is still listed, its data
        -- gone: counted, a familiar threw twice, `cb test mjolnir shots`)
        local data = BONE_KNIVES[e.Variant] and e.SubType ~= HITBOX and e:Exists() and e:GetData()
        local k = data and not data.cbMjolnirHammer and not data.cbMjolnirSpin and e:ToKnife()
        local parent = k and k.Parent
        if parent and parent.Type == EntityType.ENTITY_FAMILIAR then
            local owner, familiar = ownerOf(k)
            if owner and familiar and GetPtrHash(owner) == hash then list[#list + 1] = { club = k, familiar = familiar } end
        end
    end
    return list
end

local function showClub(club, shown)
    if club.Visible ~= shown then club.Visible = shown end
    for _, extra in ipairs(extrasOf(club)) do
        if extra.Visible ~= shown then extra.Visible = shown end
    end
end

-- A familiar's share of the holder's damage: its club's CollisionDamage over
-- the holder's Damage, read while the club swings or flies (at rest the engine
-- leaves it at a value of its own, half the holder's for Incubus and Twisted
-- Pair alike) or from a swing's hit (`onPostEntityTakeDamage`), kept per
-- familiar.
local function petShare(player, st, familiar, club)
    st.shares = st.shares or {}
    local hash = GetPtrHash(familiar)
    local damage = player.Damage
    if club and damage > 0 and (club.CollisionDamage or 0) > 0 then
        local animation = club:GetSprite():GetAnimation()
        if club:IsFlying() or animation:sub(1, 5) == "Swing" then
            st.shares[hash] = math.min(1, club.CollisionDamage / damage)
        end
        if not st.shares[hash] then return math.min(1, club.CollisionDamage / damage) end
    end
    return st.shares[hash] or 1
end

-- Charge starts when the hammer starts spinning. Keep the same full-charge
-- boundary as the throw and bar, independent of how far a shot can travel.
function M.throwProgress(player, charge)
    local d = M.data
    local delay = player and tonumber(player.MaxFireDelay) or d.throwMostCharge / d.throwChargePerDelay
    return math.min(1, math.max(0, charge or 0) / math.max(1, delay * d.throwChargePerDelay))
end

function M.techRadius(player, st)
    if st.home then return 80 end -- C Section has no manual hold
    local start = st.autoOn and 1 or M.data.throwHold
    return 40 + 40 * M.throwProgress(player, (st.hold or 0) - start)
end

-- The engine's club a spinning hammer is (see `spinPush`): made by FireKnife
-- from whoever swings it and shot, or the one it already has while that flies.
local function spinClub(player, st, row, club)
    st.spinClubs = st.spinClubs or {}
    st.spinLinks = st.spinLinks or {}
    local ptr = st.spinClubs[row.key]
    local k = ptr and ptr.Ref and ptr.Ref:ToKnife()
    if k and k:Exists() and k:IsFlying() then return k end
    if k and k:Exists() then k:Remove() end
    if st.spinLinks[row.key] then Lasers.drop(st.spinLinks[row.key]); st.spinLinks[row.key] = nil end
    st.spinClubs[row.key] = nil
    local who = row.who.Ref
    if not who or type(player.FireKnife) ~= "function" then return nil end
    local ok, made = pcall(player.FireKnife, player, who, 0, true, 0, club and club.Variant or CLUB)
    k = ok and made and made:ToKnife() or nil
    if not k then return nil end
    local data = k:GetData()
    data.cbMjolnirSpin = { key = row.key, share = row.share }
    data.cbMjolnirRingRadius = M.techRadius(player, st)
    if row.size ~= 1 then data.cbMjolnirScale, data.cbMjolnirSprite = row.size, Vector(row.size, row.size) end
    dressClub(k, copyScale(copies(player)))
    k.Color = Color(1, 1, 1, 0)
    k:Shoot(1, 1)
    st.spinClubs[row.key] = EntityPtr(k)
    st.spinLinks[row.key] = { home = EntityPtr(who) }
    return k
end

-- Charging: the hammers swing round. One per shot of the multishot spread,
-- spaced evenly round the holder (user: "멀티샷일때 돌리는 망치 늘어나게"), and as
-- many round each familiar that swings its own club, at that familiar's share
-- of the damage (`petShare`); their clubs are hidden meanwhile (user: "인큐 페어같은애들도 전부 확인해줘 특히 돌릴때").
-- Each is the engine's club (see `spinPush`); its hits come back through the
-- damage callbacks (`onEntityTakeDamage`, `onPostEntityTakeDamage`).
local function spin(player, club, st, scale)
    local d = M.data
    local now = Game():GetFrameCount()
    if not st.spinAt then
        local aim = st.aim or Vector(1, 0)
        st.spinAt, st.spinBase, st.spinHits, st.spinTurn = Isaac.GetFrameCount(), aim:GetAngleDegrees() + 180, {}, 0
        st.spinPrev, st.spinHidden, st.spinRate = nil, {}, M.spinRate(player)
    end
    -- each enemy hit once per `spinEvery` updates at the base speed, as often more as it turns faster
    local every = math.max(1, math.floor(d.spinEvery / st.spinRate + 0.5))
    if club then showClub(club, false) end
    local n = shotsOf(player)
    local hammers = {}
    local function add(who, share, size, key)
        for i = 0, n - 1 do
            hammers[#hammers + 1] = { who = EntityPtr(who), offset = i * 360 / n, share = share, size = size,
                key = key .. ":" .. i }
        end
    end
    add(player, 1, 1, "holder")
    for _, f in ipairs(familiarClubsOf(player)) do
        local size = f.club.SpriteScale and f.club.SpriteScale.X or 1
        add(f.familiar, petShare(player, st, f.familiar, f.club), size > 0 and size or 1, tostring(GetPtrHash(f.familiar)))
        showClub(f.club, false)
        st.spinHidden[GetPtrHash(f.club)] = EntityPtr(f.club)
    end
    st.spinHammers = hammers
    -- Each hammer's club held out at its angle round whoever swings it.
    st.spunAt = now
    local angle = spinAngle(st)
    local wave = ConchBlessing.wave
    local distance, speed, width
    if wave and wave.spinProfile then distance, speed, width = wave.spinProfile(player) end
    local kept = {}
    for _, hammer in ipairs(hammers) do
        local who = hammer.who.Ref
        local k = who and spinClub(player, st, hammer, club)
        if k then
            kept[hammer.key] = true
            k:GetData().cbMjolnirRingRadius = M.techRadius(player, st)
            local reach = swingReach(player, scale) * hammer.size
            -- The native knife trails the rotating club. Use this update's
            -- hammer for the circle and interpolate only its draw offset.
            local a = math.rad(angle + hammer.offset)
            st.spinLinks[hammer.key].spinAt = who.Position + Vector(math.cos(a), math.sin(a))
                * (reach - d.hammerReach * scale * hammer.size / 2)
            if distance then
                M.spiral.emit(st, hammer.key, who.Position, angle+hammer.offset, reach+12, now, {
                    reach=distance*0.5, speed=speed, width=width, brim=brimstone(player),
                    damage=player.Damage*d.pulseDamage*scale*hammer.share, onStrike=waveLightning(player,hammer.share) })
            end
            k:SetKnifeDistance(math.max(0, reach - d.hammerReach * scale * hammer.size))
            k.Rotation = angle + hammer.offset
            k:SetKnifeVelocity(d.spinPush)
            k.Visible, k.Color = true, Color(1, 1, 1, 0) -- seen through: a hidden club hits nothing
            k.CollisionDamage = player.Damage * d.spinDamage * scale * hammer.share
            local terrain = M.terrain.forKnife(k)
            if terrain then
                local a = math.rad(angle + hammer.offset)
                local at = who.Position + Vector(math.cos(a), math.sin(a)) * reach
                M.terrain.hit(player, terrain, at, at, d.hammerReach * scale * hammer.size)
            end
            -- each thing it hit off its hit list `every` updates later, to be hit again
            local hits = st.spinHits[hammer.key] or {}
            st.spinHits[hammer.key] = hits
            if type(k.RemoveFromHitList) == "function" then
                for _, e in ipairs(Isaac.FindInRadius(who.Position, reach + 80, EntityPartition.ENEMY)) do
                    local last = hits[GetPtrHash(e)]
                    if last and last + every <= now then
                        k:RemoveFromHitList(e)
                        hits[GetPtrHash(e)] = nil
                    end
                end
            end
        end
    end
    for key, ptr in pairs(st.spinClubs or {}) do
        if not kept[key] then
            local k = ptr.Ref
            if k and k:Exists() then k:Remove() end
            st.spinClubs[key] = nil
            if st.spinLinks and st.spinLinks[key] then Lasers.drop(st.spinLinks[key]); st.spinLinks[key] = nil end
        end
    end
    st.spinPrev = angle
    local turn = math.floor((angle - st.spinBase) / 360)
    if turn > st.spinTurn then
        st.spinTurn = turn
        playVanilla(SWING_SOUND, d.spinVolume, d.swingPitch)
    end
end

local function stopSpin(club, st)
    st.spiralHeads = nil
    for _, ptr in pairs(st.spinClubs or {}) do
        local k = ptr.Ref
        if k and k:Exists() then k:Remove() end
    end
    for _, link in pairs(st.spinLinks or {}) do Lasers.drop(link) end
    st.spinClubs = nil
    st.spinLinks = nil
    if not st.spinAt then return end
    for _, ptr in pairs(st.spinHidden or {}) do
        local k = ptr.Ref and ptr.Ref:ToKnife()
        if k then showClub(k, true) end
    end
    st.spinAt, st.spinPrev, st.spinHits, st.spinHammers, st.spinHidden, st.spinRate = nil, nil, nil, nil, nil, nil
    if club then showClub(club, true) end
end

local SHOT_KEYS = ButtonAction and {
    { ButtonAction.ACTION_SHOOTLEFT, Vector(-1, 0) }, { ButtonAction.ACTION_SHOOTRIGHT, Vector(1, 0) },
    { ButtonAction.ACTION_SHOOTUP, Vector(0, -1) }, { ButtonAction.ACTION_SHOOTDOWN, Vector(0, 1) },
} or {}

-- The attack input this update and its direction (`st.input`). Two opposite
-- fire keys held at once cancel out in the shooting input, which read as
-- letting go: the charge ended, or was thrown the old way (user: "차징중에
-- 다른키로 차징(왼쪽누르고있다가 왼쪽 누른상태로 오른쪽키 누르고 왼쪽키 때기)이
-- 전환이 안되는거같은데", `cb test mjolnir switch`). The fire keys are read too:
-- while any is held the attack is held, aimed by the shooting input or, where
-- that cancels out, by the key pressed last.
local function firing(player, st)
    local aim = type(player.GetShootingInput) == "function" and player:GetShootingInput() or nil
    local index = player.ControllerIndex
    local latest, latestAt
    if Input and type(Input.IsActionPressed) == "function" and index ~= nil then
        st.keys = st.keys or {}
        st.keyCount = st.keyCount or 0
        for i, row in ipairs(SHOT_KEYS) do
            if Input.IsActionPressed(row[1], index) then
                if not st.keys[i] then
                    st.keyCount = st.keyCount + 1
                    st.keys[i] = st.keyCount
                end
                if not latestAt or st.keys[i] > latestAt then latest, latestAt = i, st.keys[i] end
            else
                st.keys[i] = nil
            end
        end
    end
    if aim and aim:Length() >= 0.1 then
        st.input = aim:Resized(1)
    elseif latest then
        st.input = SHOT_KEYS[latest][2]
    else
        st.input = nil
    end
    return st.input ~= nil
end

-- The charged throw where the engine's bone would not throw (see `throwHold`).
-- One direction per shot of the bone's multishot spread, the aim's alone
-- without it.
local function throwDirections(player, aim)
    local dirs = {}
    local params = type(player.GetMultiShotParams) == "function" and player:GetMultiShotParams(BONE)
    local n = params and type(params.GetNumTears) == "function" and params:GetNumTears() or 1
    if n > 1 and type(player.GetMultiShotPositionVelocity) == "function" then
        for i = 0, n - 1 do
            local shot = player:GetMultiShotPositionVelocity(i, BONE, aim, 10, params)
            local v = shot and shot.Velocity
            if v and v:Length() > 0.01 then dirs[#dirs + 1] = v:Resized(1) end
        end
    end
    if #dirs == 0 then dirs[1] = aim end
    return dirs
end

local function weaponOf(player)
    local weapon = type(player.GetWeapon) == "function" and player:GetWeapon(1)
    return weapon and type(weapon.GetCharge) == "function" and weapon or nil
end

local function clearCharge(player, most)
    local weapon = weaponOf(player)
    if weapon and type(weapon.SetCharge) == "function" and weapon:GetCharge() > (most or 0) then
        weapon:SetCharge(most or 0)
    end
end

local function flatStone(player)
    local item = CollectibleType and CollectibleType.COLLECTIBLE_FLAT_STONE
    return item ~= nil and player:HasCollectible(item)
end

local function lung(player)
    local item = CollectibleType and CollectibleType.COLLECTIBLE_MONSTROS_LUNG
    if item and player:HasCollectible(item) then return true end
    local weapon = type(player.GetWeapon) == "function" and player:GetWeapon(1)
    local bits = weapon and type(weapon.GetModifiers) == "function" and weapon:GetModifiers() or 0
    return bits & LUNG_BIT ~= 0
end

-- Where a throw's hammers go: { dir, reach } along each shot of the spread;
-- with Monstro's Lung its shotgun burst, every tear a hammer (user: "몬스트로
-- 폐가 원래 눈물을 샷건처럼 쏘잖아 그 눈물들이 전부 망치가 되어서 던지는거라고"),
-- scattered over the spread's fan and short of the throw's distance at random.
local function throwSpread(player, aim, reach)
    local dirs = throwDirections(player, aim)
    local out = {}
    if not lung(player) then
        for i, dir in ipairs(dirs) do out[i] = { dir = dir, reach = reach } end
        return out
    end
    local d = M.data
    local base = aim:GetAngleDegrees()
    local low, high = 0, 0
    for _, dir in ipairs(dirs) do
        local off = (dir:GetAngleDegrees() - base + 180) % 360 - 180
        low, high = math.min(low, off), math.max(high, off)
    end
    low, high = low - d.lungSpread, high + d.lungSpread
    local rng = player:GetCollectibleRNG(ID)
    for i = 1, d.lungShots do
        local angle = math.rad(base + low + (high - low) * rng:RandomFloat())
        local share = d.lungReach[1] + (d.lungReach[2] - d.lungReach[1]) * rng:RandomFloat()
        out[i] = { dir = Vector(math.cos(angle), math.sin(angle)), reach = reach * share }
    end
    return out
end

-- A throw's distance for `charge` updates held past throwHold.
local function throwReach(charge, player)
    local d = M.data
    local c = d.throwMostCharge * M.throwProgress(player, charge)
    return math.max(d.throwLeast, d.throwPerCharge * c)
end

-- ------------------------------------------------------------- throwing
-- One hammer from `home` along `dir`, flying `reach` px (see `shootPerRange`).
local function launch(player, st, home, dir, reach, share, size, auto)
    if type(player.FireKnife) ~= "function" then return nil end
    local club = clubOf(player, st)
    local ok, made = pcall(player.FireKnife, player, home, 0, true, 0, club and club.Variant or CLUB)
    local k = ok and made and made:ToKnife() or nil
    if not k then return nil end
    local d = M.data
    local h = newHammer(st, home, share, size, auto, reach)
    h.knife = EntityPtr(k)
    local data = k:GetData()
    data.cbMjolnirHammer = h
    data.cbMjolnirRingRadius = M.techRadius(player, st)
    h.actor = st.home and st or nil
    if size ~= 1 then data.cbMjolnirScale, data.cbMjolnirSprite = size, Vector(size, size) end -- dressed at the copies' size times this
    dressClub(k, copyScale(copies(player)))
    k.Rotation = dir:Length() > 0.01 and dir:GetAngleDegrees() or 0
    k:Shoot(1, math.max(1, (reach - d.shootBase) / d.shootPerRange))
    h.rest = k.PositionOffset and k.PositionOffset.Y or nil
    return h
end

-- A throw: one hammer along each shot of the spread (Monstro's Lung's burst,
-- see `throwSpread`) from the holder, and as many from each familiar that
-- swings the holder's hammer (Incubus, Twisted Pair) at its share (user: "펫이
-- 던진건 안박히는중인거같은데", "인큐페어같은애들도 똑같이 돌릴때 여러개로 돌리고 고정도").
local function throwFrom(player, st, reach, auto)
    local aim = st.aim or Vector(1, 0)
    local function from(home, share, size)
        for _, shot in ipairs(throwSpread(player, aim, reach)) do
            launch(player, st, home, shot.dir, shot.reach, share, size, auto)
        end
    end
    if st.home then
        local home = st.home.Ref
        if home and home:Exists() then from(home, 1, 1) end
        return
    end
    from(player, 1, 1)
    for _, f in ipairs(familiarClubsOf(player)) do
        local size = f.club:GetData().cbMjolnirScale or f.club.Scale or 1
        from(f.familiar, petShare(player, st, f.familiar, f.club), size > 0 and size or 1)
    end
end

-- Epic Fetus: a hammer planted where its rocket came down.
local function landHammer(player, st, at, scale, terrain, origin)
    local h = newHammer(st, player, 1, 1, false, 0, origin)
    h.terrain = terrain
    plantHammer(player, st, h, scale, at)
end

-- The hammer is in the hand again. A press still held from the recall charges
-- from here as a fresh press would: the engine's weapon charge and our count of
-- the hold are at nothing before the attack comes back. The lock keeps the
-- charge as it was, 1 after Epic Fetus's rocket went up, and at 1 a held bone
-- makes the next rocket at once; emptied an update later instead, with that
-- rocket already in the hand, the engine swung the bone and let the rocket go
-- (user: "에픽 망치 회수하고 꾹누르면 바로 돌아와서 발사되는 문제").
function M.backInHand(player, club, st)
    st.phase = "hand"
    st.hold, st.trigAt, st.chargeMode, st.lastHold, st.swings, st.lastCharge = 0, nil, nil, 0, nil, nil
    clearCharge(player)
    unlockBone(player, club, st)
end

-- Let go: the hammers are in the air. Each lands where its rocket explodes;
-- once every rocket is gone the hammers are planted.
local function startLob(player, club, st)
    st.phase, st.marks, st.rose = "lob", {}, false
    lockBone(player, club, st)
end

local function updateLob(player, club, st, scale)
    lockBone(player, club, st)
    local lobs = lobsOf(st)
    for i = #lobs, 1, -1 do
        local lob = lobs[i]
        local rocket = lob.rocket and lob.rocket.Ref
        if lob.lead then
            -- below, once its lead has moved
        elseif rocket and rocket:Exists() then
            rocket.Visible = false
            lob.at = Vector(rocket.Position.X, rocket.Position.Y)
            if airborne(rocket) and not lob.flew then
                -- The rocket already exists while charging. Measure from release.
                lob.origin = Vector(player.Position.X, player.Position.Y)
                lob.flew, lob.terrain = true, M.terrain.forLob(player)
            end
            if lob.flew then lob.age = lob.age + 1 end
        else
            -- Gone: it exploded. A rocket that never flew plants nothing.
            local at = lob.land or lob.at
            if lob.flew and at then landHammer(player, st, at, scale, lob.terrain, lob.origin) end
            lob.done = true
            table.remove(lobs, i)
        end
    end
    -- Monstro's Lung's other rockets (see `lungRockets`): beside their lead all
    -- the way, landing and exploding when it does.
    for i = #lobs, 1, -1 do
        local lob = lobs[i]
        local lead = lob.lead
        if lead then
            if lead.flew and not lob.flew then lob.terrain = M.terrain.forLob(player) end
            lob.flew, lob.age = lead.flew, lead.age
            if lead.at then lob.at = lead.at + lob.offset end
            if lead.done then
                local at = lead.flew and (lead.land or lead.at)
                if at then
                    at = at + lob.offset
                    local room = Game():GetRoom()
                    if type(room.GetClampedPosition) == "function" then at = room:GetClampedPosition(at, 0) end
                    local d = M.data
                    Isaac.Explode(at, player, player.Damage * d.rocketDamage[1] + d.rocketDamage[2])
                    landHammer(player, st, at, scale, lob.terrain, lead.origin)
                end
                table.remove(lobs, i)
            end
        end
    end
    if #lobs > 0 then return end
    for _, h in ipairs(st.hammers or {}) do
        if not h.auto then
            st.phase = "planted"
            return
        end
    end
    M.backInHand(player, club, st)
end

-- Flat Stone (user: "Flat Stone은 퉁퉁 튕기잖아. 튕길때마다 번개치고 마지막에
-- 멈추는거"): the engine hops the thrown club (`cb test mjolnir clubshoot`: its
-- PositionOffset rises and falls); each low point between hops is a touchdown.
local function hop(player, h, k, scale)
    local y = k.PositionOffset and k.PositionOffset.Y
    if not y then return end
    h.rest = h.rest or y
    local height = h.rest - y
    local last = h.lastHeight
    if last and h.falling and height > last + 0.5 and last < M.data.hopTouch then
        skipStrike(player, h.lastAt or k.Position, scale * h.share)
    end
    h.falling = last ~= nil and height < last - 0.5
    h.lastHeight, h.lastAt = height, Vector(k.Position.X, k.Position.Y)
end

-- Each hammer's course: the engine's club flying out until the update before
-- it would turn, where it is planted (see `hopTouch`); called back, drawn
-- flying home, where it goes. The lasers the engine gives a club flying out
-- stay on its hammer planted and flying home (`mjolnir_lasers.lua`).
local function updateHammers(player, st, scale)
    local list = st.hammers or {}
    local d = M.data
    local kept, outs = {}, {}
    for _, h in ipairs(list) do
        local k = h.state == "out" and hammerKnife(h)
        if k then outs[#outs + 1] = { hammer = h, club = k } end
    end
    local brim = brimstone(player)
    for key, ptr in pairs(st.spinClubs or {}) do
        local link = st.spinLinks and st.spinLinks[key]
        local k = ptr.Ref
        if link and k and k:Exists() then
            outs[#outs + 1] = { hammer = link, club = k }
        end
    end
    Lasers.watch(player, outs, brim)
    for _, h in ipairs(list) do
        local home = h.home.Ref
        local gone = not (home and home:Exists())
        if gone then
            -- nothing to do
        elseif h.state == "out" then
            local k = hammerKnife(h)
            if not k or not k:IsFlying() then
                gone = true
            else
                if h.terrain == nil then h.terrain = M.terrain.forKnife(k) end
                if h.terrain then
                    local from, radius, path = h.terrainAt or home.Position, d.hammerReach * scale * h.size, h.passage
                    if path and path.exit then
                        M.terrain.hit(player, h.terrain, from, path.exit, radius)
                        from, path.exit, path.entry = path.entry, nil, nil
                    end
                    M.terrain.hit(player, h.terrain, from, k.Position, radius)
                    h.terrainAt = Vector(k.Position.X, k.Position.Y)
                end
                hop(player, h, k, scale)
                local v = k:GetKnifeVelocity()
                local drop = h.lastV and h.lastV - v or 0
                h.lastV = v
                if v <= math.max(drop, 0) then plantHammer(player, st, h, scale, k.Position) end
            end
        elseif h.state == "planted" then
            h.tick = h.tick + 1
            if h.auto and h.tick >= d.autoLife then gone = true
            else
                local offset = h.engineLasers and h.engineLasers.ring1 and M.plantedHeadOffset(h)
                Lasers.keep(player, h, h.spot, offset)
            end
        elseif h.state == "back" then
            local to = home.Position - h.at
            local arrived = to:Length() <= d.recallSpeed
            local next = arrived and Vector(home.Position.X, home.Position.Y) or h.at + to:Resized(d.recallSpeed)
            hitAlong(player, st, h.at, next, scale * h.size, h.share, h.hit)
            M.terrain.hit(player, h.terrain, h.at, next, d.hammerReach * scale * h.size)
            M.carry.along(h, h.at, next, d.hammerReach * scale * h.size)
            M.carry.carry(h, next, next - h.at)
            h.at, h.age, gone = next, h.age + 1, arrived
            if not gone then Lasers.keep(player, h, h.at) end
        end
        if gone then dropHammer(h) else kept[#kept + 1] = h end
    end
    st.hammers = #kept > 0 and kept or nil
end

-- A familiar's club stays in its hand, hidden while a hammer it threw is away;
-- every throw is a hammer of ours, so the engine's own throw of it comes back.
local function keepFamiliarClubs(player, st)
    local away = {}
    for _, h in ipairs(st.hammers or {}) do
        local home = h.home.Ref
        if home and not h.auto then away[GetPtrHash(home)] = true end
    end
    st.petHidden = st.petHidden or {}
    for _, f in ipairs(familiarClubsOf(player)) do
        petShare(player, st, f.familiar, f.club)
        local hash = GetPtrHash(f.club)
        if f.club:IsFlying() then f.club:Reset() end
        if away[GetPtrHash(f.familiar)] then
            showClub(f.club, false)
            st.petHidden[hash] = true
        elseif st.petHidden[hash] then
            st.petHidden[hash] = nil
            if not (st.spinHidden and st.spinHidden[hash]) then showClub(f.club, true) end
        end
    end
end

-- Fire rate above `autoTears` (`autoThrowing`), each turn of the spin: a
-- throw of the farthest distance, every hammer planting with its field and
-- gone `autoLife` after it lands.
local function autoThrow(player, st)
    throwFrom(player, st, throwReach(math.huge, player), true)
    playVanilla(SWING_SOUND, M.data.autoVolume, M.data.swingPitch)
end

local function autoHold(player, club, st, scale, press)
    if not press then
        stopSpin(club, st)
        if st.autoOn then st.lastHold = st.hold or 0 end
        st.autoOn, st.autoPrev, st.hold, st.trigAt, st.chargeMode, st.swings, st.lastCharge = nil, nil, 0, nil, nil, nil, nil
        if st.locked and st.phase == "hand" then unlockBone(player, club, st) end
        return
    end
    st.hold, st.chargeMode = (st.hold or 0) + 1, nil
    if st.input then st.aim = st.input end
    -- the weapon's own attack never comes: no swing, no throw, no item charge
    clearCharge(player)
    lockBone(player, club, st)
    spin(player, club, st, scale)
    st.autoOn = true
    -- one each turn, as the head (starting behind the holder) comes round to
    -- the aim: half a turn after the press, then every turn
    local angle = spinAngle(st)
    local aim = (st.aim or Vector(1, 0)):GetAngleDegrees()
    local prev = st.autoPrev or (st.spinBase or angle)
    if math.floor((angle - aim) / 360) > math.floor((prev - aim) / 360) then autoThrow(player, st) end
    st.autoPrev = angle
end

-- Let go after `throwHold`: the throw (see `throwFrom`), the bone locked in
-- the hand until every hammer is home.
local function throwHammers(player, club, st, charge)
    throwFrom(player, st, throwReach(charge, player), false)
    st.phase, st.marks, st.rose = "out", {}, false
    lockBone(player, club, st)
    clearCharge(player)
    playVanilla(SWING_SOUND, 1, M.data.swingPitch)
end

-- Epic Fetus turns the charge into its rocket, lobbed as the hammer (see
-- `lobRise`). With Brimstone, Lung or Chocolate Milk too the rocket comes only
-- at 34 updates of holding (`cb test mjolnir chargemode`), long after the
-- throw's lock, and nothing before tells it from their charge alone; so the
-- lock waits for no rocket only when Epic Fetus is held.
local function rocketsComing(player)
    local epic = CollectibleType and CollectibleType.COLLECTIBLE_EPIC_FETUS
    return epic ~= nil and player:HasCollectible(epic)
end

-- Fire rate above `autoTears`: a press spins and throws on its own (see `autoHold`).
local function autoThrowing(player)
    local delay = tonumber(player.MaxFireDelay) or 99
    local tears = delay + 1 > 0 and 30 / (delay + 1) or math.huge
    return tears > M.data.autoTears and not rocketsComing(player)
end

-- In hand: count the hold, tell the item's charge from the bone's own, lock
-- the attack once it is a throw, and throw on letting go.
local rawHold = false -- dev: the engine's own bone, untouched (`M._test.setRawHold`)
-- Full holds let go in the hand that threw nothing, and why (`M._test.kept`):
-- every Mjolnir bench fails on one it cannot explain (item_test_mjolnir.lua).
local kept = {}

local function chargeHold(player, club, st, scale, press)
    local d = M.data
    if rawHold then
        st.hold = press and (st.hold or 0) + 1 or 0
        return
    end
    if press then
        st.hold = (st.hold or 0) + 1
        if st.input then st.aim = st.input end
        local weapon = weaponOf(player)
        local charge = weapon and weapon:GetCharge() or 0
        st.rises = st.lastCharge ~= nil and charge > st.lastCharge and (st.rises or 0) + 1 or 0
        st.lastCharge = charge
        if not st.chargeMode and st.hold < d.throwHold and charge >= d.chargeCount and st.rises >= d.chargeRises then
            st.chargeMode = true
        end
        -- The plain bone (and Soy Milk's, which swings again while held) never
        -- throws on its own: its charge stays short of a throw after the swing.
        if not st.chargeMode and st.trigAt and st.hold < d.throwHold then clearCharge(player, d.plainCharge) end
        -- The item's own charged attack never fires (one rule: a tap swings, a
        -- charge throws): from the moment it shows its charge is held at
        -- `chargeCount`, never full, or an item that charges within a tap fires
        -- it (user: "soy milk 먹고 몬폐먹고 하면 눈물이 바로나가네"); not at nothing,
        -- since the engine swings the bone on letting go only with some charge
        -- (`cb test mjolnir matrix`: a tap at nothing swung nothing). From
        -- `throwHold` every hold is a throw: the attack locked, the charge at
        -- nothing, our own bar showing the throw's (`drawChargeBars`). Epic Fetus
        -- needs its charge for the rocket the hammer rides.
        if #lobsOf(st) == 0 and not rocketsComing(player) and not holdOpen then
            if st.hold >= d.throwHold then
                clearCharge(player)
                lockBone(player, nil, st)
            elseif st.chargeMode then
                clearCharge(player, d.chargeCount)
            end
        end
        if st.hold >= d.throwHold and #lobsOf(st) == 0 then spin(player, club, st, scale) end
        -- Count a rise from the charge as it was left, held or not.
        st.lastCharge = weapon and weapon:GetCharge() or 0
        return
    end
    stopSpin(club, st)
    st.lastHold = st.hold or 0
    if st.locked and (st.hold or 0) >= d.throwHold then
        throwHammers(player, club, st, st.hold - d.throwHold)
    elseif st.locked and st.phase == "hand" then
        unlockBone(player, club, st)
    end
    if (st.hold or 0) >= d.throwHold and st.phase == "hand" then
        kept[#kept + 1] = { frame = Game():GetFrameCount(), hold = st.hold, why = holdOpen and "holdOpen"
            or #lobsOf(st) > 0 and "lob" or rocketsComing(player) and "rocket" or "unlocked" }
    end
    st.hold, st.trigAt, st.chargeMode, st.swings, st.lastCharge = 0, nil, nil, nil, nil
end

local function stateOf(player)
    local hash = GetPtrHash(player)
    local st = states[hash]
    if not st then
        st = { phase = "hand", marks = {}, pending = {}, held = {}, tick = 0, fired = false, owner = EntityPtr(player) }
        states[hash] = st
    end
    return st
end

local function release(player, st)
    local club = clubOf(player, st) -- found again after a room change cleared the pointer
    dropHammers(st)
    stopSpin(club, st)
    for _, lob in ipairs(lobsOf(st)) do
        local rocket = lob.rocket and lob.rocket.Ref
        if rocket and rocket:Exists() then rocket.Visible, rocket:GetData().cbMjolnirLob = true, nil end
    end
    unlockBone(player, club, st)
    if club then undressClub(club) end
    states[GetPtrHash(player)] = nil
end

local function cancelRecoil(player, st, frame)
    local recoil = st.recoil
    if not recoil then return end
    if recoil.frame == frame then
        -- The swing pushed the holder back after the hit: take the push away.
        player.Velocity = recoil.velocity
    end
    st.recoil = nil
end

local function updatePlayer(player, frame)
    local hash = GetPtrHash(player)
    local n = copies(player)
    local st = states[hash]
    if n <= 0 or not acting(player) then
        if st then release(player, st) end
        return
    end
    st = st or stateOf(player)
    local scale = copyScale(n)
    cancelRecoil(player, st, frame)
    for i = 1, #st.pending do
        local row = st.pending[i]
        local npc = row.ptr.Ref and row.ptr.Ref:ToNPC()
        if npc then
            if row.bolt ~= false then strike(player, npc, scale * row.share) end
            if row.chain then Chain.start(player, npc, scale * row.share, row.snapshot) end
        end
    end
    st.pending = {}

    if M.fetus.enabled(player) then
        if not st.section then
            release(player, st)
            st = stateOf(player)
            st.section = true
        end
        st.scale = scale
        holdField(player, st, scale)
        return
    end
    st.section = nil
    local press = firing(player, st)
    local edge = press and not st.fired
    st.fired = press
    st.scale = scale
    local club = clubOf(player, st)
    if not club then
        updateHammers(player, st, scale)
        return
    end
    local hitboxes = dressClub(club, scale, M.swingGrowth(player), player)
    -- Every throw is a hammer of ours: should the engine throw the bone anyway,
    -- it is back in the hand at once (one hammer at a time, user: "가끔 멀티샷
    -- 없는데도 두개씩 나가는버그"; `cb test mjolnir inputs`).
    if club:IsFlying() then club:Reset() end
    pace(player, club, hitboxes)
    -- The spin is the charge in the hand: it ends the moment the press does or
    -- the hammer leaves (drawn on, it was drawn beside the holder while the
    -- hammer was planted, user: "지금이 딱 이상태야").
    local pendingLasers
    if st.spinAt and (st.phase ~= "hand" or not press) then
        if st.phase == "hand" and not press then pendingLasers = Lasers.releaseSpin(player, st) end
        stopSpin(nil, st)
        if st.phase == "hand" and not st.locked then club.Visible = true end
    end
    if st.phase == "hand" then
        if flyingLob(st) then
            st.hold, st.trigAt, st.chargeMode, st.swings, st.lastCharge = 0, nil, nil, nil, nil
            stopSpin(club, st)
            startLob(player, club, st)
            updateLob(player, club, st, scale)
        else
            if autoThrowing(player) or (st.autoOn and press) then
                autoHold(player, club, st, scale, press)
            else
                if st.autoOn then autoHold(player, club, st, scale, false) end
                chargeHold(player, club, st, scale, press)
            end
        end
    elseif st.phase == "lob" then
        updateLob(player, club, st, scale)
    else
        lockBone(player, club, st)
        if edge and st.phase ~= "back" then recallHammers(st) end
    end
    if pendingLasers then Lasers.handoff(pendingLasers, st.hammers) end
    updateHammers(player, st, scale)
    holdField(player, st, scale)
    M.spiral.update(st, player, frame, M.lightning.isTarget)
    -- The throw's course: planted once every hammer of it is down, caught once
    -- every one is home.
    if st.phase == "out" or st.phase == "planted" or st.phase == "back" then
        local away, down = false, true
        for _, h in ipairs(st.hammers or {}) do
            if not h.auto then
                away = true
                if h.state ~= "planted" then down = false end
            end
        end
        if not away then
            catch(player, st, scale)
            M.backInHand(player, club, st)
        elseif st.phase == "out" and down then
            st.phase = "planted"
        end
    end
    -- Multishot's extra clubs go with the bone: hidden whenever it is.
    showClub(club, club.Visible)
    keepFamiliarClubs(player, st)
end

-- Where the holder's hammers hit right now, for what the companions do to
-- what a hammer touches (Jarngreipr's parry, Megingjord's chests): each
-- swing's hitbox, the hammers swung round in a spin, and every hammer flying
-- out or home, each a spot and its reach. A swing's spot is its hitbox with
-- the swing's measured reach (`swingReach`), in front of the holder only
-- (`origin`, `dir`; see `M.inSpot`).
function M.collectSpots(player, st, home, list)
    local d, scale = M.data, st.scale or 1
    local club = (not st.home or (st.near and st.phase == "hand")) and clubOf(player, st)
    for _, hitbox in ipairs(club and hitboxesOf(club) or {}) do
        list[#list + 1] = { position = hitbox.Position, radius = d.swingReach[4] * scale * M.swingGrowth(player),
            origin = home.Position, dir = hitbox.Position - home.Position }
    end
    if st.spinAt then
        local angle = spinAngle(st)
        for _, row in ipairs(st.spinHammers or {}) do
            local who = row.who.Ref
            if who then
                local a = math.rad(angle + row.offset)
                list[#list + 1] = { position = who.Position + Vector(math.cos(a), math.sin(a)) * swingReach(player, scale) * row.size,
                    radius = d.hammerReach * scale * row.size }
            end
        end
    end
    for _, h in ipairs(st.hammers or {}) do
        local k = hammerKnife(h)
        local at = k and k.Position or (h.state == "back" and h.at)
        if at then list[#list + 1] = { position = at, radius = d.hammerReach * scale * h.size } end
    end
end

function M.hammerSpots(player)
    local hash = player and GetPtrHash(player)
    local st, list = states[hash], {}
    if st then
        M.collectSpots(player, st, player, list)
        for _, child in pairs(M.fetus.active) do
            local owner, home = child.owner.Ref, child.home.Ref
            if owner and GetPtrHash(owner) == hash and home and home:Exists() then
                M.collectSpots(player, child, home, list)
            end
        end
    end
    return list
end

-- Whether something of `size` at `position` is inside a hammer spot: within
-- its reach, and for a swing on the holder's front side.
function M.inSpot(spot, position, size)
    if position:Distance(spot.position) > spot.radius + (size or 0) then return false end
    local dir = spot.dir
    if dir and dir:Length() > 0.5 then return (position - spot.origin):Dot(dir) >= 0 end
    return true
end

-- The sheet a drawn hammer of `st`'s holder wears (`clockwise` for the spins).
function M.drawnSheet(st, clockwise)
    local owner = st.owner and st.owner.Ref
    local player = owner and owner:ToPlayer()
    return player and Thor.sheetFor(player, clockwise and "Spin" or "Idle") or HAMMER_SHEET
end

-- ------------------------------------------------------------------ callbacks
-- Mjolnir runs after the other weapon changers (파동, 지뢰 at the default
-- priority), so its club wins over their tears (user decision). The flags are
-- set only inside this evaluation (docs/rules/code.md).
function M.onEvaluateCache(_, player, flag)
    if flag ~= WEAPON_CACHE or copies(player) <= 0 or type(player.EnableWeaponType) ~= "function" then return end
    for _, weapon in ipairs(OTHER_WEAPONS) do player:EnableWeaponType(weapon, false) end
    local section = M.fetus.enabled(player)
    player:EnableWeaponType(BONE, not section)
    if section then player:EnableWeaponType(WeaponType.WEAPON_FETUS, true) end
end

local LATE = CallbackPriority and CallbackPriority.LATE or 100
if WEAPON_CACHE and type(BONE) == "number" and type(TEARS) == "number" then
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_EVALUATE_CACHE, LATE, M.onEvaluateCache, WEAPON_CACHE)
end

-- A hit by a holder's club: "swing" (the player is the source and the club's
-- hitbox the extra source) or "throw" (the thrown club is the source).
local function attackOf(source, extra)
    local sourceEntity = source and source.Entity
    local extraEntity = extra and extra.Entity
    local player, familiar
    local kind
    local variant
    if extraEntity and extraEntity.Type == EntityType.ENTITY_KNIFE and BONE_KNIVES[extraEntity.Variant] then
        if extraEntity.SubType ~= HITBOX then return nil end
        player, familiar = ownerOf(extraEntity:ToKnife())
        if not player then player = sourceEntity and sourceEntity:ToPlayer() end
        kind, variant = "swing", extraEntity.Variant
    elseif not extraEntity and sourceEntity and sourceEntity.Type == EntityType.ENTITY_KNIFE
        and BONE_KNIVES[sourceEntity.Variant] and sourceEntity.SubType ~= HITBOX then
        player, familiar = ownerOf(sourceEntity:ToKnife())
        kind, variant = sourceEntity:GetData().cbMjolnirSpin and "spin" or "throw", sourceEntity.Variant
    end
    if player and copies(player) > 0 then return player, kind, variant, familiar end
    return nil
end

-- REPENTOGON's damage override sets the club's hits to the user's numbers,
-- keeping any change an earlier callback made to the native amount.
function M.onEntityTakeDamage(_, entity, amount, flags, source, _, extra)
    if ID <= 0 or not entity or amount <= 0 or not DamageProvenance.hasAppliedDamageCallback() then return end
    local arc = Chain.arc(source, extra)
    if arc then return Chain.damage(arc, entity, flags, acting) end
    local player, kind, variant, familiar = attackOf(source, extra)
    if not player then return end
    local d = M.data
    local scale = copyScale(copies(player))
    local native = d.native[variant] or d.native[CLUB]
    local child = M.fetus.of(familiar)
    if kind == "swing" and child then
        if not child.near or child.phase ~= "hand" then return false end
        return { Damage = player.Damage * d.swingDamage * scale }
    elseif kind == "swing" and not familiar then
        local st = stateOf(player)
        local frame = Game():GetFrameCount()
        if not st.recoil or st.recoil.frame ~= frame then
            st.recoil = { frame = frame, velocity = Vector(player.Velocity.X, player.Velocity.Y) }
        end
        return { Damage = amount * d.swingDamage / native.swing * scale }
    elseif kind == "swing" then
        return { Damage = amount * d.swingDamage / native.swing * scale }
    elseif kind == "spin" then
        local row = source.Entity:GetData().cbMjolnirSpin
        return { Damage = player.Damage * d.spinDamage * scale * (row.share or 1) }
    end
    -- A hammer's club is made at the holder's damage whoever throws it
    -- (`cb test mjolnir clubshoot`: CollisionDamage 3.5 from the holder and
    -- from Incubus alike): the throw's damage at the thrower's share.
    local hammer = source.Entity:GetData().cbMjolnirHammer
    if hammer then return { Damage = player.Damage * d.throwDamage * scale * (hammer.share or 1) } end
    return { Damage = amount * d.throwDamage / native.throw * scale }
end

-- Only accepted damage counts: a swing hit rolls lightning, a throw hit marks.
-- The strikes wait for the update, outside the damage callback.
function M.onPostEntityTakeDamage(_, entity, amount, _, source, _, extra)
    if ID <= 0 or not entity or amount <= 0 then return end
    local arc = Chain.arc(source, extra)
    if arc then
        if not arc.closed and not arc.hit and arc.target.Ref and GetPtrHash(arc.target.Ref) == GetPtrHash(entity) then
            arc.hit = Vector(entity.Position.X, entity.Position.Y)
        end
        return
    end
    local player, kind, _, familiar = attackOf(source, extra)
    if not player or not acting(player) then return end
    local st = stateOf(player)
    if kind == "spin" then
        -- what a spinning club hit, fires too, waits a turn to be hit again (see `spin`)
        local row = source.Entity:GetData().cbMjolnirSpin
        st.spinHits = st.spinHits or {}
        st.spinHits[row.key] = st.spinHits[row.key] or {}
        st.spinHits[row.key][GetPtrHash(entity)] = Game():GetFrameCount()
    end
    local npc = entity:ToNPC()
    if not eligible(npc) then return end -- a killing blow leaves nothing to strike or mark
    if kind == "spin" then
        -- Each hit rolls lightning as a swing's does (user: "돌리는것도 번개 터지게"),
        -- and its bolt goes on nowhere (only a swing's chains).
        if Thor.always(player) or M.rollLightning(player) then
            st.pending[#st.pending + 1] = { ptr = EntityPtr(npc), share = source.Entity:GetData().cbMjolnirSpin.share or 1 }
        end
    elseif kind == "swing" then
        pushEnemy(npc, npc.Position - (familiar or player).Position, M.data.swingKnockback)
        -- a familiar's bolt and chain are at its share of the holder's damage, as its swing is
        local share = 1
        if familiar and not M.fetus.of(familiar) then
            local full = player.Damage * M.data.swingDamage * copyScale(copies(player))
            share = full > 0 and math.max(0, math.min(1, amount / full)) or 1
            st.shares = st.shares or {}
            st.shares[GetPtrHash(familiar)] = share
        end
        -- the strong bolt by its roll; the chain (Jacob's Ladder, the Thor set)
        -- starts from a swing's hit whatever the roll
        local bolt = Thor.always(player) or M.rollLightning(player)
        local chain, snapshot = Chain.has(player), nil
        if chain then
            local attack, owner, inherited = DamageProvenance.getEligiblePlayerAttack(source, extra, "mjolnir_current")
            chain = attack ~= nil and owner ~= nil and GetPtrHash(owner) == GetPtrHash(player)
            snapshot = inherited
        end
        if bolt or chain then
            st.pending[#st.pending + 1] = { ptr = EntityPtr(npc), share = share, bolt = bolt, chain = chain, snapshot = snapshot }
        end
    else
        local hammer = source.Entity:GetData().cbMjolnirHammer
        local actor = hammer and hammer.actor or st
        actor.marks[GetPtrHash(npc)] = EntityPtr(npc)
    end
end

-- The fetus supplies the attack origin. Only its decision to fire and
-- recall is autonomous. Its club and projectiles use the holder's rules.
function M.updateFetuses()
    M.actors = nil
    local children = M.fetus.active
    if not next(children) then return end
    local enemies = {}
    for _, e in ipairs(Isaac.GetRoomEntities()) do
        local npc = e:ToNPC()
        if eligible(npc) then enemies[#enemies+1] = npc end
    end
    for _, k in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
        if k:Exists() and k.SubType ~= HITBOX and BONE_KNIVES[k.Variant] then
            local st = M.fetus.of(k.Parent)
            if st and not k:GetData().cbMjolnirHammer then st.club = EntityPtr(k) end
        end
    end
    for hash, st in pairs(children) do
        local home, owner = st.home.Ref, st.owner.Ref
        local player = owner and owner:ToPlayer()
        if not home or not home:Exists() or home:IsDead() or not acting(player) or copies(player) == 0 or not M.fetus.enabled(player) then
            M.fetus.restore(st, dropHammers, undressClub)
            children[hash] = nil
        else
            local scale = copyScale(copies(player))
            st.scale = scale
            local club = clubOf(player, st)
            local target = M.fetus.aim(st, home, swingReach(player, scale), enemies, eligible)
            if club and st.phase == "hand" and target and not st.near then
                local reach = math.min(throwReach(math.huge, player), home.Position:Distance(target.Position))
                throwFrom(player, st, reach, false)
                if st.hammers then st.phase = "out" end
            end
            updateHammers(player, st, scale)
            holdField(player, st, scale)
            if st.phase ~= "hand" and not st.hammers then
                catch(player, st, scale)
            elseif st.phase == "out" or st.phase == "planted" then
                local down, ticks = true, math.huge
                for _, h in ipairs(st.hammers) do
                    if h.state ~= "planted" then down = false end
                    ticks = math.min(ticks, h.tick)
                end
                if down then
                    st.phase = "planted"
                    if st.near or not target or ticks >= math.max(1, player.MaxFireDelay+1) then recallHammers(st) end
                end
            end
            if club then
                local boxes = dressClub(club, scale, M.swingGrowth(player), player)
                pace(player, club, boxes)
                club.Visible = st.phase == "hand"
                for _, box in ipairs(boxes) do box.Visible = club.Visible and st.near end
            end
        end
    end
end

function M.allStates()
    if not next(M.fetus.active) then return states end
    if M.actors then return M.actors end
    local all = {}
    for k,st in pairs(states) do all[k] = st end
    for k,st in pairs(M.fetus.active) do all[k] = st end
    M.actors = all
    return all
end

function M.onUpdate()
    if ID <= 0 then return end
    local game = Game()
    local frame = game:GetFrameCount()
    for i = 0, game:GetNumPlayers() - 1 do
        local player = Isaac.GetPlayer(i)
        if player and (states[GetPtrHash(player)] or copies(player) > 0) then updatePlayer(player, frame) end
    end
    M.updateFetuses()
    Chain.update(acting)
    -- Marked enemies glow until they are struck.
    local mark
    for _, st in pairs(M.allStates()) do
        -- A spin's clubs go the update it stops while the hold goes on (an Epic
        -- Fetus rocket takes the hold over): left out they would turn, firing
        -- Mom's Knives with Brimstone (`cb test mjolnir epicbrim`).
        if st.spinClubs and st.spunAt ~= frame then
            for _, ptr in pairs(st.spinClubs) do
                local k = ptr.Ref
                if k and k:Exists() then k:Remove() end
            end
            for _, link in pairs(st.spinLinks or {}) do Lasers.drop(link) end
            st.spinClubs = nil
            st.spinLinks = nil
        end
        for _, ptr in pairs(st.marks) do
            local npc = ptr.Ref
            if npc and npc:Exists() then
                mark = mark or colorOf(M.data.markColor)
                npc:SetColor(mark, 2, 2, false, false)
            end
        end
    end
    if boltSoundDue then
        boltSoundDue = false
        playSound(BOLT_SOUND, M.data.boltVolume)
    end
    if #bolts == 0 and #rings == 0 then return end
    local length = 0
    for _, ticks in ipairs(M.data.strikeFrames) do length = length + ticks end
    for i = #bolts, 1, -1 do
        bolts[i].age = bolts[i].age + 1
        if bolts[i].age >= length then table.remove(bolts, i) end
    end
    for i = #rings, 1, -1 do
        rings[i].age = rings[i].age + 1
        if rings[i].age >= M.data.ringTicks then table.remove(rings, i) end
    end
end

-- The bone is dressed the moment it appears and before every render, so no
-- frame shows the bare bone (one did at the start of a run, measured).
local function dressIfHeld(knife, rendering)
    if ID <= 0 or not knife or not BONE_KNIVES[knife.Variant] then return end
    local club = knife
    if knife.SubType == HITBOX then
        club = type(knife.GetHitboxParentKnife) == "function" and knife:GetHitboxParentKnife()
        club = club and club:ToKnife()
        if not club then return end
    end
    local owner, familiar = ownerOf(club)
    local n = owner and copies(owner) or 0
    if n > 0 and acting(owner) then
        local scale = copyScale(n)
        if rendering then
            -- Each knife gets its own pre-render callback. Refresh the exact
            -- part being drawn, including a just-changed animation or sheet.
            -- Init and update still dress all parts before collision checks.
            skin(knife, true, owner)
            if knife.SubType == HITBOX then scale = scale * M.swingGrowth(owner) end
            setScale(knife, scale, true)
        else
            dressClub(club, scale, M.swingGrowth(owner), owner)
        end
    elseif n == 0 and familiar and club:GetData().cbMjolnirSheet ~= nil then
        undressClub(club) -- the holder let Mjolnir go: the familiar's bone is a bone again
    end
end
function M.onKnifeInit(_, knife) dressIfHeld(knife) end

-- See `swingGrow`: after the engine's update a swing's hitbox is grown, and
-- brought in to as far out as it is at TearRange 260, by the share the engine
-- pushed it (the push grows through the swing's first frames, as the hitbox
-- goes out). The engine steers the hitbox by its Velocity, added after this
-- callback (set the Position alone and it swung 22 to 50 out at 700, `cb test
-- mjolnir swingarea`), so the Velocity is zeroed where it is put.
function M.onKnifeUpdate(_, knife)
    if ID <= 0 or not BONE_KNIVES[knife.Variant] then return end
    if knife.SubType ~= HITBOX then
        local h = knife:GetData().cbMjolnirHammer
        if h and h.state == "out" then M.projectiles.move(h, knife) end
        return
    end
    if type(knife.GetHitboxParentKnife) ~= "function" then return end
    local club = knife:GetHitboxParentKnife()
    club = club and club:ToKnife()
    if not club or club:IsFlying() or club:GetData().cbMjolnirHammer then return end
    local owner, familiar = ownerOf(club)
    if not owner or copies(owner) <= 0 or not acting(owner) then return end
    local child = M.fetus.of(familiar)
    if child then
        knife.Visible = child.near == true and child.phase == "hand"
        if not knife.Visible then return end
        local data, wave = knife:GetData(), ConchBlessing.wave
        if not data.cbMjolnirSwing then
            data.cbMjolnirSwing = true
            if wave and type(wave.fireFrom) == "function" then
                wave.fireFrom(owner, familiar.Position, child.aim or Vector(1,0), nil, nil,
                    { tech = not brimstone(owner), onStrike = waveLightning(owner) })
            end
        end
    end
    Chain.prepare(knife, owner)
    local scale = copyScale(copies(owner)) * M.swingGrowth(owner)
    setScale(knife, scale, true)
    local r = M.data.swingReach
    local push = r[2] * math.max(0, owner.TearRange - r[3])
    local terrain = M.terrain.forKnife(knife)
    if push <= 0 and not terrain then return end
    local from = (familiar or owner).Position
    local goal = knife.Position + knife.Velocity
    if push > 0 then
        goal = from + (goal - from) * (r[1] / (r[1] + push))
        knife.Position, knife.Velocity = goal, Vector.Zero
    end
    M.terrain.hit(owner, terrain, goal, goal, r[4] * scale, from)
end
if ModCallbacks and ModCallbacks.MC_POST_KNIFE_UPDATE then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_KNIFE_UPDATE, M.onKnifeUpdate)
end
function M.onPreKnifeRender(_, knife) dressIfHeld(knife, true) end
local PRE_KNIFE_RENDER = ModCallbacks and ModCallbacks.MC_PRE_KNIFE_RENDER
if PRE_KNIFE_RENDER then ConchBlessing:AddCallback(PRE_KNIFE_RENDER, M.onPreKnifeRender) end

-- A swing is a weapon trigger with no charge; a throw comes charged
-- (`cb test mjolnir events`: 0 for a swing, 30 to 59 for a throw).
function M.onWeaponFired(_, direction, _, owner, weapon)
    if ID <= 0 or not owner or not direction then return end
    local player = owner:ToPlayer()
    if not player or copies(player) <= 0 or not acting(player) then return end
    if not weapon or type(weapon.GetWeaponType) ~= "function" or weapon:GetWeaponType() ~= BONE then return end
    -- With Brimstone the bone never throws (the charge fires the ball, `cb test
    -- mjolnir forgottenbrim`) and a tap already reads charge 3, so every trigger
    -- is a swing.
    local st = states[GetPtrHash(player)]
    if st then st.trigAt, st.swings = st.hold or 0, (st.swings or 0) + 1 end
    -- With an item that charges the bone (see `throwHold`) every trigger is a
    -- swing: its throw is drawn and locks the attack.
    local brim = brimstone(player) or (st ~= nil and st.chargeMode == true)
    local charge = type(weapon.GetCharge) == "function" and weapon:GetCharge() or 0
    if charge > 0 and not brim then return end
    local wave = ConchBlessing.wave
    if wave and type(wave.fireFrom) == "function" then
        wave.fireFrom(player, player.Position, direction, nil, nil, { tech = not brim, onStrike = waveLightning(player) })
    end
end

-- The lasers a holder makes take 진's colour, and so do their impacts. A laser
-- from the swing may come from the club or its hitbox rather than the player,
-- so its spawner is followed up to the player who holds it.
local function holderOf(entity)
    for _ = 1, 4 do
        if not entity then return nil end
        local player = entity:ToPlayer()
        if player then return copies(player) > 0 and player or nil end
        local knife = entity.Type == EntityType.ENTITY_KNIFE and entity:ToKnife()
        if knife and knife.SubType == HITBOX and type(knife.GetHitboxParentKnife) == "function" then
            entity = knife:GetHitboxParentKnife()
        elseif knife and BONE_KNIVES[knife.Variant] then
            entity = ownerOf(knife)
        else
            entity = entity.SpawnerEntity or entity.Parent
        end
    end
end

local function laserOwner(laser)
    return holderOf(laser.SpawnerEntity) or holderOf(laser.Parent)
end

local function tint(entity, flash)
    local t = M.data.laserTint
    local f = flash or 0
    local color = Color(1, 1, 1, 1, f, f, f)
    if type(color.SetColorize) ~= "function" then return end
    color:SetColorize(t[1], t[2], t[3], 1)
    entity.Color = color
    entity:GetData().cbMjolnirTint = true
end

Lasers.tint = tint

function M.onLaserInit(_, laser)
    if ID > 0 and laser and laserOwner(laser) then tint(laser) end
end

function M.onLaserUpdate(_, laser)
    if not laser then return end
    local data = laser:GetData()
    if data.cbMjolnirTint == nil and ID > 0 and laser.FrameCount <= 1 then
        data.cbMjolnirTint = laserOwner(laser) and true or false
    end
    if data.cbMjolnirTint then tint(laser) end -- the engine may set its colour after init
end

-- Puts the orb sheet on a plain or blood tear, or the orb animations on the
-- Brimstone ball, keeping what was there; true when it is on. The engine
-- reloads a tear's sprite when its variant changes, so this runs every update.
local SHEET_TEARS = { [TearVariant and TearVariant.BLUE or 0] = true, [TearVariant and TearVariant.BLOOD or 1] = true }
local function dress(entity)
    local sprite = entity:GetSprite()
    local data = entity:GetData()
    if entity.Type == EntityType.ENTITY_EFFECT or not SHEET_TEARS[entity.Variant] then return false end
    local path = sheetPath(sprite)
    if path and path:lower():find("conch_mjolnir_orb_tears", 1, true) then return true end
    if data.cbMjolnirOrbSheet == nil then data.cbMjolnirOrbSheet = path or false end
    sprite:ReplaceSpritesheet(0, ORB_TEARS)
    sprite:LoadGraphics()
    return true
end

local function orbColor(entity, flash)
    local color = Color(1, 1, 1, 1, flash, flash, flash)
    local white = M.data.ballWhite
    if entity.Type == EntityType.ENTITY_EFFECT and type(color.SetColorize) == "function" then
        color:SetColorize(white[1], white[2], white[3], 1)
    end
    entity.Color = color
end

-- The ball takes the white animation where it is in its own.
local function dressBall(entity)
    local sprite = entity:GetSprite()
    if type(sprite.GetFilename) ~= "function" then return end
    local file = sprite:GetFilename()
    if file and file:lower():find("conch_mjolnir_ball_white", 1, true) then return end
    local data = entity:GetData()
    if data.cbMjolnirOrbAnm2 == nil then data.cbMjolnirOrbAnm2 = file or false end
    local animation, frame = sprite:GetAnimation(), sprite:GetFrame()
    sprite:Load(BALL_ANM2, true)
    sprite:Play(animation ~= "" and animation or "Idle", true)
    if frame and frame > 0 then sprite:SetFrame(frame) end
end

-- An electric orb: dressed (or, without a sheet for its variant, tinted like
-- the lasers) and remembered for its arcs; what it was comes back when it
-- stops being one (`untint`). data.cbMjolnirOrb: nil unchecked, false not
-- one, "ball", "sheet" or "tint".
local function makeOrb(entity)
    local data = entity:GetData()
    if data.cbMjolnirColor == nil then data.cbMjolnirColor = entity.Color end
    if entity.Type == EntityType.ENTITY_EFFECT then
        data.cbMjolnirOrb = "ball"
        dressBall(entity)
        orbColor(entity, 0)
    elseif dress(entity) then
        data.cbMjolnirOrb = "sheet"
        orbColor(entity, 0)
    else
        data.cbMjolnirOrb = "tint"
        tint(entity)
    end
    orbs[GetPtrHash(entity)] = EntityPtr(entity)
end

-- Every update: still dressed, and the flash.
local function keepOrb(entity)
    local data = entity:GetData()
    if data.cbMjolnirOrb == "sheet" and not dress(entity) then data.cbMjolnirOrb = "tint" end
    if data.cbMjolnirOrb == "ball" then dressBall(entity) end
    local d = M.data
    local flash = d.orbFlash[entity.FrameCount % d.orbFlashEvery + 1] or 0
    if data.cbMjolnirOrb == "sheet" or data.cbMjolnirOrb == "ball" then
        orbColor(entity, flash)
    else
        tint(entity, flash)
    end
end

local function untint(entity)
    local data = entity:GetData()
    local sprite = entity:GetSprite()
    if data.cbMjolnirOrb == "ball" and data.cbMjolnirOrbAnm2 then
        local animation, frame = sprite:GetAnimation(), sprite:GetFrame()
        sprite:Load(data.cbMjolnirOrbAnm2, true)
        sprite:Play(animation ~= "" and animation or "Idle", true)
        if frame and frame > 0 then sprite:SetFrame(frame) end
    elseif data.cbMjolnirOrb == "sheet" then
        if data.cbMjolnirOrbSheet then
            sprite:ReplaceSpritesheet(0, data.cbMjolnirOrbSheet)
            sprite:LoadGraphics()
        elseif type(sprite.Reload) == "function" then
            sprite:Reload()
        end
    end
    if data.cbMjolnirColor ~= nil then entity.Color = data.cbMjolnirColor end
    data.cbMjolnirColor, data.cbMjolnirTint, data.cbMjolnirOrb, data.cbMjolnirOrbSheet = nil, nil, nil, nil
    data.cbMjolnirOrbAnm2 = nil
    orbs[GetPtrHash(entity)] = nil
end

-- The Brimstone ball's blood trail, born beside a ball without a spawner.
local function nearOrb(position)
    for _, ptr in pairs(orbs) do
        local orb = ptr.Ref
        if orb and orb:Exists() and orb.Position:Distance(position) <= 40 then return true end
    end
    return false
end

-- Epic Fetus's rocket goes up with whatever the other items add to the
-- charged attack, fired from the holder: Monstro's Lung's burst of tears,
-- Brimstone's ball. That is the item's own charged attack, which Mjolnir never
-- fires (user: "몬스트로 눈물나갔는데 왜 패스야 그리고 혈사구체나갔는데 왜 패스야";
-- `cb test mjolnir burst`); a tear or ball a holder makes while its rocket is
-- out (from its spawn to the hammer's landing) is taken away as it appears.
-- The ring of Mom's Knives at the landing stays, part of the explosion the
-- user kept.
local function firedWithLob(entity)
    if (tonumber(entity.FrameCount) or 0) > M.data.strayAge then return false end
    local player = holderOf(entity.SpawnerEntity)
    local st = player and states[GetPtrHash(player)]
    return st ~= nil and (st.phase == "lob" or (st.lobs ~= nil and #st.lobs > 0))
end

function M.onEffectInit(_, effect)
    if ID <= 0 or not effect then return end
    local variant = effect.Variant
    if variant == SMALL_ROCKET then
        -- Epic Fetus's rocket in the holder's hand: a hammer to come, the
        -- rocket itself never seen.
        local player = holderOf(effect.SpawnerEntity)
        if player then
            local st = stateOf(player)
            if st.phase == "hand" or st.phase == "lob" then
                local lobs = lobsOf(st)
                local lead = { rocket = EntityPtr(effect), age = 0 }
                lobs[#lobs + 1] = lead
                effect:GetData().cbMjolnirLob = true
                effect.Visible = false
                -- Monstro's Lung: the rest of its burst, beside this one (see `lungRockets`)
                if lung(player) then
                    local d = M.data
                    local rng = player:GetCollectibleRNG(ID)
                    local total = d.lungRockets[1] + rng:RandomInt(d.lungRockets[2] - d.lungRockets[1] + 1)
                    for _ = 2, total do
                        local angle = rng:RandomFloat() * 2 * math.pi
                        local far = d.lungCluster * math.sqrt(rng:RandomFloat())
                        lobs[#lobs + 1] = { lead = lead, age = 0, spin = rng:RandomFloat() * 360,
                            offset = Vector(math.cos(angle) * far, math.sin(angle) * far) }
                    end
                end
            end
        end
        return
    end
    if variant == BOMB_EXPLOSION then
        -- The explosion nearest a falling hammer's place, within lobLand, is
        -- where that hammer landed.
        local best, bestDistance
        for _, st in pairs(states) do
            for _, lob in ipairs(st.phase == "lob" and lobsOf(st) or {}) do
                local distance = not lob.lead and lob.flew and lob.at and not lob.land and effect.Position:Distance(lob.at)
                if distance and distance <= M.data.lobLand and (not best or distance < bestDistance) then
                    best, bestDistance = lob, distance
                end
            end
        end
        if best then best.land = Vector(effect.Position.X, effect.Position.Y) end
        return
    end
    if variant == BRIMSTONE_BALL then
        if firedWithLob(effect) then effect:Remove() return end
        local player = holderOf(effect.SpawnerEntity)
        if not player then return end
        if WAVE > 0 and player:GetCollectibleNum(WAVE) > 0 then
            -- With Wave the ball goes and the waves are Brimstone's (user: "웨이브 +
            -- 묠니르 + 혈사 하면 웨이브에서 나오는게 혈사웨이브로 ... 기존 혈사구체
            -- 나가는거 없애고"); nothing takes its place, the bone otherwise doing
            -- what the Forgotten's does (user: "포가튼 공격방식 그대로 사용하는대신
            -- 이미지만 바꾸기로한거아님? 그러면 다른게없어야지"; a throw put there
            -- once made the engine fire knives off the flying club).
            effect:Remove()
        else
            makeOrb(effect)
        end
        return
    end
    if variant == HAEMO_TRAIL then
        if next(orbs) ~= nil and nearOrb(effect.Position) then tint(effect) end
        return
    end
    if variant ~= EffectVariant.LASER_IMPACT then return end
    local spawner = effect.SpawnerEntity
    if not spawner then return end
    if spawner:GetData().cbMjolnirTint or holderOf(spawner) then tint(effect) end
end

-- The engine may set an effect's colour after init.
function M.onEffectUpdate(_, effect)
    local variant = effect and effect.Variant
    if variant == SMALL_ROCKET then
        if effect:GetData().cbMjolnirLob then effect.Visible = false end
    elseif variant == BRIMSTONE_BALL then
        if firedWithLob(effect) then effect:Remove() return end
        if effect:GetData().cbMjolnirOrb then keepOrb(effect) end
    elseif variant == HAEMO_TRAIL or variant == EffectVariant.LASER_IMPACT then
        if effect:GetData().cbMjolnirTint then tint(effect) end
    end
end

-- Dr. Fetus's bomb: with Dr. Fetus the bone drops one at the holder's feet as
-- a charge starts (`cb test mjolnir spawns`), the item's own attack beside the
-- hammer; the user had Dr. Fetus do nothing with Mjolnir (user: "Dr. Fetus는
-- 일단 무효화해줄수있나?"; an EID override, `eidOverrides`). Every bomb the
-- weapon fires for a holder or its familiars is taken away as it appears, a
-- bomb they place themselves (not a fetus bomb) stays.
local function holdersBomb(bomb)
    return bomb.IsFetus == true and (tonumber(bomb.FrameCount) or 0) <= M.data.strayAge
        and holderOf(bomb.SpawnerEntity) ~= nil
end

function M.onBombUpdate(_, bomb)
    if ID <= 0 or not bomb then return end
    if holdersBomb(bomb) then bomb:Remove() end
end
M.onBombInit = M.onBombUpdate

-- Keep a real tear's own effects. A hidden Wave carrier must not emit
-- lightning from its parking spot. ISP caches set completion per holder.
function M.isFetusShot(player, tear)
    return FETUS_TEAR and tear.Variant == FETUS_TEAR and copies(player) > 0 and M.fetus.enabled(player)
end

function M.onTearUpdate(_, tear)
    if ID <= 0 or not tear then return end
    local data = tear:GetData()
    if not data.cbMjolnirFetus and data.cbMjolnirOrb == nil and firedWithLob(tear) then
        tear:Remove()
        return
    end
    local wave = ConchBlessing.wave
    local real = tear.Visible ~= false and not (wave and wave.CARRIER and data[wave.CARRIER])
    local owner = real and holderOf(tear.SpawnerEntity or tear.Parent)
    if owner and tear.Variant == FETUS_TEAR and not data.cbMjolnirFetus and M.fetus.enabled(owner) and acting(owner) then
        M.fetus.register(owner, tear)
    end
    local charged = owner and acting(owner) and Thor.active(owner)
    if charged then
        if not data.cbMjolnirOrb then makeOrb(tear) end
        if data.cbMjolnirOrb then keepOrb(tear) end
        Chain.discharge(owner, tear, data)
    else
        if data.cbMjolnirOrb then untint(tear) end
        data.cbMjolnirOrb, data.cbMjolnirZap = false, nil
    end
end

-- The club's whoosh plays as its swing starts (its animation at frame 0) and
-- its hit at frame 3 or later at pitch 1.5 (`cb test mjolnir events`); a
-- holder's are played lower.
local function holderSwinging(atStart)
    for _, st in pairs(states) do
        local club = st.club and st.club.Ref
        if club and club:Exists() then
            local sprite = club:GetSprite()
            local animation = sprite:GetAnimation()
            if animation:sub(1, 5) == "Swing" and (sprite:GetFrame() == 0) == atStart then return true end
        end
    end
    return false
end

function M.onPreSfxPlay(_, id, volume, delay, loop, pitch, pan)
    if ID <= 0 or next(states) == nil then return nil end
    local d = M.data
    if id == SWING_SOUND and holderSwinging(true) then
        return { id, volume, delay, loop, pitch * d.swingPitch, pan }
    elseif id == HIT_SOUND and pitch and math.abs(pitch - 1.5) < 0.01 and holderSwinging(false) then
        return { id, volume, delay, loop, d.hitPitch, pan }
    end
    return nil
end

-- ------------------------------------------------------------------ drawing
local art = {}
local function sprite(key, path, animation)
    if art[key] == nil then
        local ok, s = pcall(function()
            local s = Sprite()
            s:Load(path, true)
            if animation then s:SetFrame(animation, 0) end
            if key == "strap" and ConchBlessing.AprilFools then ConchBlessing.AprilFools.Watch(s, true) end
            return s
        end)
        art[key] = ok and s or false
    end
    return art[key] or nil
end

local function strikeFrame(age)
    local elapsed = 0
    for frame, ticks in ipairs(M.data.strikeFrames) do
        elapsed = elapsed + ticks
        if age < elapsed then return frame - 1 end
    end
end

local line, lineXY
do
    -- A current has a wide glow and a narrow core. Both passes use the
    -- exact same segment, including its native Vector angle and projection.
    local function stroke(pixel, start, length, angle, width, glow, core)
        if glow then pixel.Color = glow end
        pixel.Scale = Vector(length, width)
        pixel.Rotation = angle
        pixel:Render(start)
        if core then
            pixel.Color = core
            pixel.Scale = Vector(length, 1)
            pixel:Render(start)
        end
    end

    function line(pixel, a, b, width, glow, core)
        local d = b - a
        local length = d:Length()
        if length >= 0.5 then stroke(pixel, a, length, d:GetAngleDegrees(), width, glow, core) end
    end

    function lineXY(pixel, ax, ay, bx, by, width, glow, core)
        local dx, dy = bx - ax, by - ay
        local length = math.sqrt(dx * dx + dy * dy)
        if length >= 0.5 then
            stroke(pixel, Vector(ax, ay), length, math.deg(math.atan(dy, dx)), width, glow, core)
        end
    end
end

-- A palette colour at an alpha, in 1/16 steps, each made once.
local shades = {}
local function shade(rgb, alpha)
    local level = math.max(0, math.min(16, math.floor(alpha * 16 + 0.5)))
    local row = shades[rgb]
    if not row then row = {}; shades[rgb] = row end
    local color = row[level]
    if not color then color = Color(rgb[1], rgb[2], rgb[3], level / 16); row[level] = color end
    return color
end

local function jitter(seed)
    local x = math.sin(seed * 12.9898) * 43758.5453
    return (x - math.floor(x)) * 2 - 1
end

-- One current from a world spot to another, jittering every few frames.
function M.drawCurrent(pixel, fromWorld, toWorld, seed, tick)
    M.drawSpark(pixel, Isaac.WorldToScreen(fromWorld), Isaac.WorldToScreen(toWorld), seed, tick)
end

function M.drawSpark(pixel, from, to, seed, tick)
    local d = M.data
    local along = to - from
    if along:Length() < 0.5 then return end
    local side = Vector(-along.Y, along.X):Resized(1)
    local glow, core = shade(d.body, 0.4), shade(d.light, 0.95)
    local last = from
    for s = 1, 5 do
        local point = from + along * (s / 5)
        if s < 5 then point = point + side * (jitter(seed + s * 7 + tick) * 6) end
        line(pixel, last, point, 3, glow, core)
        last = point
    end
end

-- The chain (`mjolnir_chain.lua`) hops from one enemy to the next with the
-- weak lightning, the same current a planted hammer holds an enemy by (user:
-- "약한 번개는 실제 지금 연쇄번개 이펙트로 쓰여야"), for `ticks` updates: from
-- `source` where it still is, else from the spot `from`.
M.hops = {}
function M.addHop(from, npc, ticks, source)
    M.hops[#M.hops + 1] = { from = Vector(from.X, from.Y), ptr = EntityPtr(npc),
        source = source and EntityPtr(source) or nil,
        till = Game():GetFrameCount() + (ticks or M.data.weakFreeze), seed = math.random(997) }
end

-- A live current from each planted hammer to every enemy it holds, and the
-- chain's hops.
local function drawCurrents(pixel)
    local tick = Isaac.GetFrameCount() // 3
    local drawn = {}
    for hash, st in pairs(M.allStates()) do
        for k, row in ipairs(st.held or {}) do
            local npc = row.ptr.Ref
            -- one current an enemy, from the first field that holds it
            local key = npc and GetPtrHash(npc)
            if key and drawn[key] then npc = nil elseif key then drawn[key] = true end
            if npc and npc:Exists() and row.spot then
                M.drawCurrent(pixel, row.spot, npc.Position, hash % 997 + k * 31, tick)
            end
        end
    end
    local now, keep = Game():GetFrameCount(), {}
    for _, hop in ipairs(M.hops) do
        local npc = hop.ptr.Ref
        if hop.till >= now and npc and npc:Exists() then
            keep[#keep + 1] = hop
            local source = hop.source and hop.source.Ref
            if source and source:Exists() then hop.from = Vector(source.Position.X, source.Position.Y) end
            M.drawCurrent(pixel, hop.from, npc.Position, hop.seed, tick)
        end
    end
    M.hops = keep
end

-- A smooth or crackling circle of `segments` lines around a screen point.
-- A world distance in screen pixels (100 world units are 65 px, `cb test
-- mjolnir screen`).
local function worldToScreen(distance)
    local a, b = Isaac.WorldToScreen(Vector(0, 0)), Isaac.WorldToScreen(Vector(distance, 0))
    return (b - a):Length()
end

local function circle(pixel, center, radius, segments, wobble, seed, width)
    local cx, cy, lx, ly = center.X, center.Y, nil, nil
    for s = 0, segments do
        local angle = s / segments * 2 * math.pi
        local r = radius
        if wobble > 0 then r = r + jitter(seed + (s % segments) * 5) * wobble end
        local px, py = cx + math.cos(angle) * r, cy + math.sin(angle) * r
        if lx then lineXY(pixel, lx, ly, px, py, width) end
        lx, ly = px, py
    end
end

-- How much of each planted hammer's floor art to draw: all of it up to
-- detailFull hammers, then a share in proportion (see `detailFull`).
local function plantedCount()
    local n = 0
    for _, st in pairs(M.allStates()) do
        for _, h in ipairs(st.hammers or {}) do if h.state == "planted" then n = n + 1 end end
    end
    return n
end
local function detailShare(n)
    local d = M.data
    if n <= d.detailFull then return 1 end
    return math.max(d.detailLeast, d.detailFull / n)
end

-- The floor cracks round every planted hammer (see `crackBranches`).
local function drawCracks(pixel, detail)
    local d = M.data
    local now = Isaac.GetFrameCount()
    local edge = (detail or 1) >= 1 and Vector(0, 1)
    local edgeColor, color = shade(d.crackEdge, d.crackEdge[4]), shade(d.crackColor, d.crackColor[4])
    local branches = math.max(2, math.floor(d.crackBranches * (detail or 1) + 0.5))
    for _, st in pairs(M.allStates()) do
        for _, planted in ipairs(st.hammers or {}) do
            if planted.state ~= "planted" then goto next end
            local scale = (st.scale or 1) * planted.size
            local age = now - (planted.landedAt or -math.huge)
            local open = math.min(1, math.max(0, age) / d.crackOpen)
            local seed = planted.seed or 1
            local center = Isaac.WorldToScreen(planted.spot)
            local function at(offset) return center + Vector(offset.X, offset.Y * d.crackSlant) end
            for b = 1, branches do
                local angle = (b / branches) * 2 * math.pi + jitter(seed + b) * 0.35
                local low, high = d.crackLength[1], d.crackLength[2]
                local length = (low + (high - low) * math.abs(jitter(seed + b * 3))) * scale * open
                local step = length / 3
                local from = Vector(math.cos(angle), math.sin(angle)) * (4 * scale)
                local start = at(from)
                for segment = 1, 3 do
                    angle = angle + jitter(seed + b * 7 + segment) * 0.5
                    local to = from + Vector(math.cos(angle), math.sin(angle)) * step
                    local finish = at(to)
                    if edge then
                        pixel.Color = edgeColor
                        line(pixel, start + edge, finish + edge, 1)
                    end
                    pixel.Color = color
                    line(pixel, start, finish, segment == 1 and 2 or 1)
                    if segment == 2 and jitter(seed + b * 11) > 0 then
                        local fork = angle + (jitter(seed + b * 13) > 0 and 0.7 or -0.7)
                        line(pixel, finish, at(to + Vector(math.cos(fork), math.sin(fork)) * (step * 0.6)), 1)
                    end
                    from, start = to, finish
                end
            end
            ::next::
        end
    end
end

-- The planted field's reach: a circle of the real radius (FindInRadius is round
-- on screen too), spreading out from the hammer, its rim alive with current.
local function drawField(pixel)
    local d = M.data
    local now = Isaac.GetFrameCount()
    local fields = {}
    for hash, st in pairs(M.allStates()) do
        local owner = st.owner and st.owner.Ref
        local holder = owner and owner:ToPlayer()
        local radius = holder and fieldRadius(holder.TearRange) or 0
        for index, h in ipairs(radius > 0 and st.hammers or {}) do
            if h.state == "planted" then
                if h.keptLasers and h.keptLasers.ring1 and h.landedAt and now - h.landedAt <= d.plantDrop then
                    Lasers.pose(h, M.plantedHeadOffset(h))
                end
                fields[#fields + 1] = { spot = h.spot, radius = radius, at = h.plantedAt, seed = hash % 997 + index * 101 }
                if M.tracePlant then fields[#fields].hammer = h end -- dev-only
            end
        end
    end
    if #fields == 0 then return end
    for _, field in ipairs(fields) do
        field.age = math.max(0, now - (field.at or now))
        local grow = math.min(1, field.age / d.fieldSpread)
        field.ease = 1 - (1 - grow) ^ 3
        field.r = worldToScreen(field.radius) * (0.25 + 0.75 * field.ease)
        local center = Isaac.WorldToScreen(field.spot)
        field.x, field.y = center.X, center.Y
        if M.tracePlant then M.tracePlant(field.hammer, "rim", Vector(field.x, field.y)) end -- dev-only
    end
    local many = #fields > d.detailFull
    local n = many and d.fieldRimMany or d.fieldRimSegments
    for index, field in ipairs(fields) do
        -- Ripples out from the hammer, one every half life (left out past detailFull).
        if not many then
            local half = d.fieldRippleFrames / 2
            for j = 0, 1 do
                local t = ((field.age + j * half) % d.fieldRippleFrames) / d.fieldRippleFrames
                pixel.Color = shade(d.body, 0.22 * (1 - t) * field.ease)
                circle(pixel, Vector(field.x, field.y), field.r * (0.15 + 0.85 * t ^ 0.7), 40, 0, 0, 1)
            end
        end
        -- The rim: a soft wide line and a bright core, crackling every 4 frames,
        -- brighter where the current running round it passes; not where another
        -- field covers it, so fields that overlap read as one area.
        local seed = field.seed + (now // 4) * 13
        local lx, ly
        for s = 0, n do
            local angle = s / n * 2 * math.pi
            local r = field.r + jitter(seed + (s % n) * 5) * 1.5
            local px, py = field.x + math.cos(angle) * r, field.y + math.sin(angle) * r
            if lx then
                local mx, my = (lx + px) / 2, (ly + py) / 2
                local covered = false
                for other, cover in ipairs(fields) do
                    if other ~= index then
                        local ex, ey = mx - cover.x, my - cover.y
                        if ex * ex + ey * ey < (cover.r - 1) ^ 2 then covered = true break end
                    end
                end
                if not covered then
                    local flow = 0.55 + 0.45 * math.sin(angle * 3 - now * 0.12)
                    lineXY(pixel, lx, ly, px, py, 3, shade(d.glow, 0.3 * flow * field.ease),
                        shade(d.light, 0.75 * flow * field.ease))
                end
            end
            lx, ly = px, py
        end
    end
end

local markSeen = {}           -- enemy hash -> render frame its mark was first drawn

local function drawMarks(pixel)
    local d = M.data
    local now = Isaac.GetFrameCount()
    local shown = {}
    for _, st in pairs(M.allStates()) do
        for hash, ptr in pairs(st.marks) do
            local npc = ptr.Ref
            if npc and npc:Exists() and npc.Visible ~= false and not shown[hash] then
                shown[hash] = true
                markSeen[hash] = markSeen[hash] or now
                local age = now - markSeen[hash]
                local pop = math.min(1, age / d.markPop)
                local size = (1 - (1 - pop) ^ 3) * (1 + 0.35 * math.max(0, 1 - age / (d.markPop * 2)))
                local offset = npc.PositionOffset or Vector.Zero
                local head = Isaac.WorldToScreen(npc.Position + offset)
                    + Vector(0, -(npc.Size * 1.4 + 14) + math.sin(now * 0.12 + hash % 7) * 1.2)
                local flicker = 0.8 + 0.2 * math.abs(jitter(hash % 997 + now // 3))
                local glyph = d.markGlyph
                for pass = 1, 2 do
                    local width = pass == 1 and 3 or 1
                    local c = pass == 1 and d.body or d.light
                    pixel.Color = Color(c[1], c[2], c[3], (pass == 1 and 0.45 or 1) * flicker * pop)
                    for i = 2, #glyph do
                        local a = head + Vector(glyph[i - 1][1], glyph[i - 1][2]) * size
                        local b = head + Vector(glyph[i][1], glyph[i][2]) * size
                        line(pixel, a, b, width)
                    end
                end
            end
        end
    end
    for hash in pairs(markSeen) do
        if not shown[hash] then markSeen[hash] = nil end
    end
end

local function drawRings(pixel)
    local d = M.data
    for _, ring in ipairs(rings) do
        local t = ring.age / d.ringTicks
        local radius = 20 + (d.ringRadius - 20) * t ^ 0.6
        local center = Isaac.WorldToScreen(ring.position)
        local last
        pixel.Color = shade(d.light, (1 - t) * 0.9)
        for s = 0, 36 do
            local angle = s / 36 * 2 * math.pi
            local r = radius + jitter(ring.seed + s * 3 + ring.age) * 5
            local point = center + Vector(math.cos(angle) * r, math.sin(angle) * r * 0.75)
            if last then
                line(pixel, last, point, 2)
            end
            last = point
        end
    end
end

-- Short arcs crackling off every electric orb, a new shape every few frames.
local function drawOrbs(pixel)
    local d = M.data
    local now = Isaac.GetFrameCount()
    local shape = now // d.orbFlicker
    for hash, ptr in pairs(orbs) do
        local orb = ptr.Ref
        if not orb or not orb:Exists() then
            orbs[hash] = nil
        elseif orb.Visible ~= false then
            local offset = orb.PositionOffset or Vector.Zero
            local center = Isaac.WorldToScreen(orb.Position + offset)
            local scale = orb.SpriteScale and orb.SpriteScale.X or 1
            local radius = orb.Type == EntityType.ENTITY_EFFECT and d.orbBallRadius * scale or math.max(4, orb.Size)
            local seed = hash % 997 + shape * 17
            local forkAbove = 1 - 2 * d.orbForkChance
            for a = 1, d.orbArcs do
                local angle = (jitter(seed + a * 11) + 1) * math.pi
                local out = Vector(math.cos(angle), math.sin(angle))
                local side = Vector(-out.Y, out.X)
                local last = center + out * (radius * 0.8)
                local flicker = 0.6 + 0.4 * math.abs(jitter(seed + a * 5 + now))
                local glow = Color(d.glow[1], d.glow[2], d.glow[3], 0.4 * flicker)
                local core = Color(d.light[1], d.light[2], d.light[3], 0.95 * flicker)
                for s = 1, 3 do
                    local point = center + out * (radius * 0.8 + d.orbArcLength * s / 3)
                        + side * (jitter(seed + a * 7 + s) * 3)
                    line(pixel, last, point, 3, glow, core)
                    if s == 2 and jitter(seed + a * 13) > forkAbove then
                        pixel.Color = Color(d.light[1], d.light[2], d.light[3], 0.8 * flicker)
                        line(pixel, point, point + (out - side) * 3, 1)
                    end
                    last = point
                end
            end
            if radius >= 5 and jitter(seed + 3) > 1 - 2 * d.orbCrackleChance then
                local angle = (jitter(seed + 29) + 1) * math.pi
                local across = Vector(math.cos(angle), math.sin(angle))
                local side = Vector(-across.Y, across.X)
                local last
                pixel.Color = Color(d.light[1], d.light[2], d.light[3], 0.9)
                for s = 0, 3 do
                    local point = center + across * (radius * (-0.7 + 1.4 * s / 3))
                        + side * (jitter(seed + 41 + s) * radius * 0.25)
                    if last then line(pixel, last, point, 1) end
                    last = point
                end
            end
        end
    end
end

local function drawBolts()
    if #bolts == 0 then return end
    local lightning = sprite("lightning", LIGHTNING_ANM2)
    if not lightning then return end
    if ConchBlessing.AprilFools then ConchBlessing.AprilFools.Apply(lightning) end
    for _, bolt in ipairs(bolts) do
        local frame = strikeFrame(bolt.age)
        if frame then
            lightning:SetFrame(bolt.shape == 1 and "Strike" or "Strike" .. bolt.shape, frame)
            lightning.FlipX = bolt.flip
            lightning:Render(Isaac.WorldToScreen(bolt.position))
        end
    end
    lightning.FlipX = false
end

-- ------------------------------------------------------------------ the strap
local function strapSprite() return sprite("strap", "gfx/effects/conch_mjolnir_strap.anm2", "Hang") end

-- The ring's centre in each cell of the hammer sheet (club_sprite.py: the
-- strap ring at 26.6, 16 in the Idle cell, turned and shifted with each cell).
local RING = {
    [HAMMER_SHEET] = {
        [0] = { [0] = { 4.4, 16 }, [32] = { 5.5, 5.5 }, [64] = { 16, 4.4 }, [96] = { 25.5, 5.5 } },
        [32] = { [0] = { 26.6, 16 }, [32] = { 25.5, 25.5 }, [64] = { 16, 26.6 }, [96] = { 5.5, 25.5 } },
    },
    -- The wooden knob of each Stormbreaker cell, from stormbreaker.py's own
    -- placement (the clockwise sheet also shifts the diagonal cells).
    [Thor.sheets.idle] = {
        [0] = { [0] = { 3.2, 15.5 }, [32] = { 4.01, 5.31 }, [64] = { 16.5, 3.2 }, [96] = { 26.69, 4.01 } },
        [32] = { [0] = { 27.8, 16.5 }, [32] = { 26.99, 26.69 }, [64] = { 15.5, 27.8 }, [96] = { 5.31, 26.99 } },
    },
    [Thor.sheets.clockwise] = {
        [0] = { [0] = { 3.2, 15.5 }, [32] = { 6.01, 3.31 }, [64] = { 16.5, 3.2 }, [96] = { 28.69, 6.01 } },
        [32] = { [0] = { 27.8, 16.5 }, [32] = { 25.99, 28.69 }, [64] = { 15.5, 27.8 }, [96] = { 3.31, 25.99 } },
    },
}
-- The club's frames in the vanilla anm2 (read in place): crop x, y, pivot x, y,
-- rotation, position x, y, one entry per frame (a two-frame delay repeats).
local CLUB_FRAMES = {
    Idle = { { 32, 0, 24, 16, 0, 0, 0 } },
    Spin = { { 0, 0, 16, 16, 0, 0, 0 }, { 0, 32, 14, 14, 0, 0, 0 }, { 0, 64, 16, 16, 0, 0, 0 }, { 0, 96, 18, 14, 0, 0, 0 },
        { 32, 0, 16, 16, 0, 0, 0 }, { 32, 32, 18, 18, 0, 0, 0 }, { 32, 64, 16, 16, 0, 0, 0 }, { 32, 96, 14, 18, 0, 0, 0 } },
    Swing = { { 32, 0, 24, 16, 0, 0, 0 }, { 0, 96, 24, 8, 0, 0, 0 }, { 0, 64, 16, 8, 0, 0, 0 }, { 0, 32, 8, 8, 0, 0, 0 },
        { 0, 0, 8, 16, -20, 0, 0 }, { 0, 0, 8, 16, -5, 0, 0 }, { 0, 0, 8, 16, 5, 0, 0 }, { 0, 0, 8, 16, 0, 0, 0 },
        { 0, 0, 8, 16, 0, 0, 0 } },
    Swing2 = { { 0, 0, 8, 16, 0, 0, 0 }, { 0, 32, 8, 8, 0, 0, 0 }, { 0, 64, 16, 8, 0, 0, 0 }, { 0, 96, 24, 8, 0, 0, 0 },
        { 32, 0, 24, 16, 20, 0, 0 }, { 32, 0, 24, 16, 5, 0, 0 }, { 32, 0, 24, 16, -5, 0, 0 }, { 32, 0, 24, 16, 0, 0, 0 },
        { 32, 0, 24, 16, 0, 0, 0 } },
    SwingDown = { { 0, 0, 8, 16, 0, 0, 0 }, { 0, 32, 8, 8, 0, 0, 0 }, { 0, 64, 16, 8, 0, 0, 0 }, { 0, 96, 24, 8, 0, 0, 0 },
        { 32, 0, 24, 16, 0, -2, 0 }, { 32, 32, 24, 24, 10, -4, 0 }, { 32, 32, 24, 24, -5, -5, 0 }, { 32, 32, 24, 24, 0, -6, 0 },
        { 32, 32, 24, 24, 0, -6, 0 } },
    SwingDown2 = { { 32, 0, 24, 16, 0, 0, 0 }, { 0, 96, 24, 8, 0, 0, 0 }, { 0, 64, 16, 8, 0, 0, 0 }, { 0, 32, 8, 8, 0, 0, 0 },
        { 0, 0, 8, 16, -20, -2, 0 }, { 0, 0, 8, 16, -5, -4, 0 }, { 0, 0, 8, 16, 5, -5, 0 }, { 0, 0, 8, 16, 0, -6, 0 },
        { 0, 0, 8, 16, 0, -6, 0 } },
}

local function turned(v, degrees)
    local r = math.rad(degrees)
    return Vector(v.X * math.cos(r) - v.Y * math.sin(r), v.X * math.sin(r) + v.Y * math.cos(r))
end

-- The pommel ring of a hammer drawn with the Spin cell at `at`, turned `rotation`.
local function pommelOf(at, rotation, sheet, wide, tall)
    local cell = (RING[sheet] or RING[HAMMER_SHEET])[0][64]
    return at + turned(Vector((cell[1] - 16) * wide, (cell[2] - 16) * (tall or wide)), rotation)
end

-- Its head's centre, on the other side of the pivot.
function M.headAt(at, rotation, scale)
    local r = math.rad(rotation)
    return at - Vector(math.sin(r), -math.cos(r)) * (M.data.headPivot * scale)
end

-- The ring of an engine club on screen, from its animation frame and the
-- sprite's own rotation (a held club's Rotation points at the aim, its sprite
-- turns apart: Idle 0 while Rotation is 90, `cb test mjolnir pommel`); with
-- `head`, the head's centre instead.
local function clubRing(club, at, head)
    local spr = club:GetSprite()
    local frames = CLUB_FRAMES[spr:GetAnimation()]
    local f = frames and frames[math.min(#frames, spr:GetFrame() + 1)]
    local rings = RING[not head and sheetPath(spr)] or RING[not head and M.sheetOf(club)] or RING[HAMMER_SHEET]
    local cell = f and rings[f[1]] and rings[f[1]][f[2]]
    if not cell then return nil end
    if head then
        local k = M.data.headShare
        cell = { 16 + (16 - cell[1]) * k, 16 + (16 - cell[2]) * k }
    end
    local scale = club.SpriteScale.X * (spr.Scale and spr.Scale.X or 1)
    local tall = club.SpriteScale.Y * (spr.Scale and spr.Scale.Y or 1)
    local local_ = turned(Vector(cell[1] - f[3], cell[2] - f[4]), f[5]) + Vector(f[6], f[7])
    local_ = Vector(local_.X * scale * (spr.FlipX and -1 or 1), local_.Y * tall * (spr.FlipY and -1 or 1))
    return at + turned(local_, spr.Rotation or 0), scale
end

-- Hanging from `from`, leaning -2 .. 2 (each a frame drawn leaning, so the
-- one-pixel edges stay whole).
local function hangStrap(from, scale, lean)
    local strap = strapSprite()
    if not strap then return end
    local step = math.max(-2, math.min(2, math.floor((lean or 0) + 0.5)))
    strap:SetFrame(step == 0 and "Hang" or "Hang" .. step, 0)
    strap.Rotation, strap.Scale = 0, Vector(scale, scale)
    strap:Render(from + Vector(0, M.data.ropeDrop * scale))
end

-- Fluttering `back` (a screen direction) from the pommel.
local function trailRope(from, back, scale, seed)
    local strap = strapSprite()
    if not strap then return end
    back = back:Length() > 0.01 and back or Vector(0, 1)
    local flutter = math.sin(Isaac.GetFrameCount() * 0.35 + seed) * M.data.ropeFlutter
    strap:SetFrame("Hang", 0)
    strap.Rotation, strap.Scale = back:GetAngleDegrees() - 90 + flutter, Vector(scale, scale)
    strap:Render(from)
    strap.Rotation = 0
end

-- Pulled straight from `from` to `to`.
local function pullStrap(from, to, scale)
    local strap = strapSprite()
    local span = to - from
    if not strap or span:Length() < 1 then return end
    strap:SetFrame("Pulled", 0)
    strap.Rotation = span:GetAngleDegrees() - 90
    strap.Scale = Vector(scale, span:Length() / M.data.ropePulled)
    strap:Render(from)
    strap.Rotation, strap.Scale = 0, Vector(1, 1)
end

-- The planted hammer and the spinning one (`kind` "planted" or "lob"), one
-- sprite a sheet.
local function plantedHammer(sheet, kind)
    sheet = sheet or HAMMER_SHEET
    local key = (kind or "planted") .. sheet
    if art[key] == nil then
        local ok, s = pcall(function()
            local s = Sprite()
            s:Load(CLUB_ANM2, false)
            s:ReplaceSpritesheet(0, sheet)
            s:LoadGraphics()
            s:SetFrame("Spin", M.data.plantedFrame)
            if ConchBlessing.AprilFools then ConchBlessing.AprilFools.Watch(s, true) end
            return s
        end)
        art[key] = ok and s or false
    end
    return art[key] or nil
end

-- The Thor set's planted Stormbreaker (Thor.plantedFor): its own picture,
-- standing by its blade, or nil.
function M.plantedStorm(st)
    local owner = st.owner and st.owner.Ref
    local player = owner and owner:ToPlayer()
    local look = player and Thor.plantedFor and Thor.plantedFor(player)
    if not look then return nil end
    local key = "planted" .. look.anm2
    if art[key] == nil then
        local ok, s = pcall(function()
            local s = Sprite()
            s:Load(look.anm2, true)
            s:SetFrame(look.animation, 0)
            if ConchBlessing.AprilFools then ConchBlessing.AprilFools.Watch(s, true) end
            return s
        end)
        art[key] = ok and s or false
    end
    return art[key] or nil, look
end

-- The head comes down onto the centre of the real field. Scale the artwork
-- about that point; the blade and grip have different pivots on each sheet.
function M.plantedPose(planted)
    local d = M.data
    local age = Isaac.GetFrameCount() - (planted.landedAt or -math.huge)
    local lift, wide = 0, 0
    if age < d.plantDrop then
        local left = 1 - (age + 1) / d.plantDrop
        lift = d.plantDropHeight * left * left
    elseif age < d.plantDrop + d.plantSquash then
        wide = d.plantSquashAmount * (1 - (age - d.plantDrop) / d.plantSquash)
    end
    return lift, wide
end

function M.plantedHeadOffset(planted)
    local lift = M.plantedPose(planted)
    return Vector(0, -lift)
end

local function drawPlanted()
    local d = M.data
    local hammer, storm, look, who
    local function draw(planted, scale, n)
        -- The slam: down the last px, then a squash (see `plantDrop`).
        local lift, wide = M.plantedPose(planted)
        local at = Isaac.WorldToScreen(planted.spot) - Vector(0, lift)
        if storm then
            -- the frame's bottom is under the blade: the cut rows are in the ground
            local tall = scale * (1 - wide)
            storm.Scale = Vector(scale * (1 + wide), tall)
            local drawn = at - Vector(look.head[1] * storm.Scale.X, look.head[2] * tall)
            storm:Render(drawn, Vector(0, 0), Vector(0, look.sink))
            if M.tracePlant then M.tracePlant(planted, "storm", drawn, storm.Scale) end -- dev-only
            hangStrap(drawn + Vector(look.pommel[1] * storm.Scale.X, look.pommel[2] * tall), scale, 0)
            Thor.crackle(who, at, scale * (look.headSize or 1), n)
            return
        end
        hammer.Scale = Vector(scale * (1 + wide), scale * (1 - wide))
        local drawn = at - Vector(0, d.headPivot * hammer.Scale.Y)
        hammer:Render(drawn, Vector(0, 0), Vector(0, d.plantedSink))
        if M.tracePlant then M.tracePlant(planted, "hammer", drawn, hammer.Scale) end -- dev-only
        -- down the front of the handle (behind it the grip hid it)
        hangStrap(pommelOf(drawn, 0, HAMMER_SHEET, hammer.Scale.X, hammer.Scale.Y), scale, 0)
    end
    for _, st in pairs(M.allStates()) do
        hammer = plantedHammer(M.drawnSheet(st, false))
        storm, look = M.plantedStorm(st)
        who = st.owner and st.owner.Ref
        for n, h in ipairs(hammer and st.hammers or {}) do
            if h.state == "planted" then draw(h, (st.scale or 1) * h.size, n) end
        end
        if hammer then hammer.Scale = Vector(1, 1) end
        if storm then storm.Scale = Vector(1, 1) end
    end
end

-- The lobbed hammer, spinning, where the hidden rocket is drawn on its arc.
-- The water reflection pass (REPENTOGON) draws the room again: nothing of ours twice.
local function reflecting()
    if RenderMode == nil then return false end
    local room = Game():GetRoom()
    return type(room.GetRenderMode) == "function" and room:GetRenderMode() == RenderMode.RENDER_WATER_REFLECT
end

-- Our own charge bar (user: "차지바가 계속 사라지는 문제도있네"): the engine's
-- shows the item's own charge (Brimstone, Monstro's Lung, ...), which is held
-- at nothing once it shows (see chargeHold), so this one, of the game's own
-- chargebar.anm2, shows the throw's charge while such an item is held: full
-- at the farthest throw, then the charged flash, and gone when let go.
local barAlways = false -- dev: drawn on every charge, beside the engine's, to line them up
local function drawChargeBars()
    local d = M.data
    local now = Isaac.GetFrameCount()
    for hash, st in pairs(states) do
        local owner = st.owner and st.owner.Ref
        local player = owner and owner:ToPlayer()
        local charging = player and st.phase == "hand" and not st.autoOn and st.fired and (st.hold or 0) > 0
            and (st.chargeMode or barAlways or st.hold >= d.throwHold)
        if charging then
            st.barGone = nil
        elseif st.barShown and not st.barGone then
            st.barGone = now
        end
        local bar = player and (charging or st.barGone) and sprite("chargebar" .. hash, "gfx/chargebar.anm2", "Charging")
        if bar then
            if charging then
                st.barShown = true
                -- full at the farthest throw: 3 x MaxFireDelay past the lock (`throwReach`)
                local most = math.max(1, (tonumber(player.MaxFireDelay) or 21) * d.throwChargePerDelay)
                local progress = math.min(1, st.hold / (d.throwHold + most))
                if progress < 1 then
                    st.barFull = nil
                    bar:SetFrame("Charging", math.floor(progress * 100))
                else
                    st.barFull = st.barFull or now
                    local frame = (now - st.barFull) // 2
                    if frame < 12 then bar:SetFrame("StartCharged", frame) else bar:SetFrame("Charged", (frame - 12) % 6) end
                end
            else
                local frame = (now - st.barGone) // 2
                if frame >= 9 then
                    st.barShown, st.barGone, st.barFull = nil, nil, nil
                    bar = nil
                else
                    bar:SetFrame("Disappear", frame)
                end
            end
            if bar and not reflecting() then
                local at = Isaac.WorldToScreen(player.Position)
                local scale = player.SpriteScale or Vector(1, 1)
                bar:Render(at + Vector(d.chargeBarOffset[1] * scale.X, d.chargeBarOffset[2] * scale.Y), Vector.Zero, Vector.Zero)
            end
        end
    end
end

local function lobHammer(sheet) return plantedHammer(sheet, "lob") end

-- Charging: each hammer swings round whoever swings it on its strap, head
-- out (the edge is 15 px below the pivot, the centre 9 px). Above them it is drawn
-- in the floor pass, behind them; below, over them (`front`).
local function drawSpin(front)
    local d = M.data
    for _, st in pairs(states) do
        local scale = st.scale or 1
        local owner = st.spinAt and st.phase == "hand" and st.owner and st.owner.Ref
        local player = owner and owner:Exists() and owner:ToPlayer()
        local base = player and spinAngle(st)
        local sheet = player and M.drawnSheet(st, true)
        local hammer = sheet and lobHammer(sheet)
        for _, row in ipairs(hammer and st.spinHammers or {}) do
            local who = row.who.Ref
            local a = base + row.offset
            local size = scale * row.size
            local draw = (math.sin(math.rad(a)) < 0) ~= front
            local link = st.spinLinks and st.spinLinks[row.key]
            if who and who:Exists() and (draw or (not front and link and link.engineLasers)) then
                local dir = Vector(math.cos(math.rad(a)), math.sin(math.rad(a)))
                -- the head's outer edge at a swing's reach; the pivot 15 screen
                -- px in from the head
                local edge = Isaac.WorldToScreen(who.Position + dir * swingReach(player, scale) * row.size)
                local lift = Vector(0, -d.plantedLift * size)
                local at = edge - dir * (15 * size) + lift
                local head = M.headAt(at, a - 90, size)
                -- The floor pass precedes the laser, even for a hammer that
                -- will be drawn in front of the player later in this frame.
                if not front and link then Lasers.poseSpin(link, head) end
                if draw then
                    -- Anchor the strap at the actual grip, towards the holder's
                    -- hand. Its hand position scales with the holder, not the hammer.
                    local pose = who.SpriteScale or Vector(1, 1)
                    local hand = Isaac.WorldToScreen(who.Position + (who.PositionOffset or Vector.Zero))
                        + Vector(dir.X * d.ropeHand * pose.X, (dir.Y * d.ropeHand - d.ropeHandHeight) * pose.Y)
                    local pommel = pommelOf(at, a - 90, sheet, size)
                    local span = hand - pommel
                    if not front and span:Length() < d.ropeLoop * size then
                        hand = pommel + (span:Length() > 0.01 and span:Resized(d.ropeLoop * size) or dir * (-d.ropeLoop * size))
                    end
                    pullStrap(pommel, hand, size)
                    hammer.Scale = Vector(size, size)
                    hammer.Rotation = a - 90
                    hammer:Render(at, Vector(0, 0), Vector(0, 0))
                    if M.traceSpin then M.traceSpin(link, at, hammer.Rotation, size) end -- dev-only
                    local wave = st.spiralHeads and st.spiralHeads[row.key]
                    if wave then wave.head = head end
                    Thor.crackle(player, head, size, row.offset)
                    hammer.Rotation = 0
                end
            end
        end
    end
end

local function drawLob()
    local d = M.data
    for _, st in pairs(M.allStates()) do
        local scale = st.scale or 1
        local sheet = M.drawnSheet(st, true)
        for _, lob in ipairs(st.phase == "lob" and lobsOf(st) or {}) do
            local lead = lob.lead or lob -- Monstro's Lung's others fly beside their lead
            local rocket = lob.flew and lead.rocket and lead.rocket.Ref
            local hammer = rocket and rocket:Exists() and lobHammer(sheet)
            if hammer then
                hammer.Scale = Vector(scale, scale)
                hammer.Rotation = lob.age * d.lobSpin + (lob.spin or 0)
                local at = Isaac.WorldToScreen(rocket.Position + (lob.offset or Vector.Zero) + (rocket.PositionOffset or Vector.Zero))
                trailRope(pommelOf(at, hammer.Rotation, sheet, scale), (rocket.Velocity or Vector(0, -1)) * -1, scale, lob.age)
                hammer:Render(at, Vector(0, 0), Vector(0, 0))
                Thor.crackle(st.owner and st.owner.Ref, M.headAt(at, hammer.Rotation, scale), scale, lob.spin)
            end
        end
        -- Called back: each hammer spinning home at the held club's height.
        for _, h in ipairs(st.hammers or {}) do
            local hammer = h.state == "back" and lobHammer(sheet)
            if hammer then
                local size = scale * h.size
                hammer.Scale = Vector(size, size)
                hammer.Rotation = h.age * d.lobSpin
                local at = Isaac.WorldToScreen(h.at)
                at = Vector(at.X, at.Y - d.plantedLift * size)
                local home = h.home.Ref
                trailRope(pommelOf(at, hammer.Rotation, sheet, size), home and h.at - home.Position or Vector(0, 1), size, h.age)
                hammer:Render(at, Vector(0, 0), Vector(0, 0))
                Thor.crackle(st.owner and st.owner.Ref, M.headAt(at, hammer.Rotation, size), size, h.size)
            end
        end
        local spun = lobHammer(sheet)
        if spun then spun.Rotation = 0 end
    end
end

local function resetPixel(pixel)
    pixel.Rotation, pixel.Scale, pixel.Color = 0, Vector(1, 1), Color(1, 1, 1, 1)
end

-- The floor pass: REPENTOGON runs PRE_BACKDROP_RENDER_WALLS each render frame
-- after the floor is drawn, before walls and entities (ISAAC_DOCS_REFERENCE.md),
-- so the field lies on the floor under the enemies it holds.
local FLOOR_RENDER = ModCallbacks and ModCallbacks.MC_PRE_BACKDROP_RENDER_WALLS
function M.onFloorRender()
    Lasers.showReady()
    if next(states) == nil then return end
    local pixel = sprite("pixel", PIXEL_ANM2, "Idle")
    if not pixel then return end
    local count = plantedCount()
    if count > 0 then
        drawCracks(pixel, detailShare(count))
        drawField(pixel)
    end
    resetPixel(pixel)
    drawSpin(false)
end
if FLOOR_RENDER then ConchBlessing:AddCallback(FLOOR_RENDER, M.onFloorRender) end

function M.onRoomRender()
    if #bolts == 0 and #rings == 0 and next(states) == nil and next(orbs) == nil then return end
    if not FLOOR_RENDER then M.onFloorRender() end -- without the floor pass, over the entities
    drawPlanted()
    drawLob()
    drawSpin(true)
    drawChargeBars()
    local pixel = sprite("pixel", PIXEL_ANM2, "Idle")
    if pixel then
        for _,st in pairs(states) do M.spiral.draw(st, pixel, line, M.drawSpark) end
        drawCurrents(pixel)
        drawMarks(pixel)
        drawRings(pixel)
        drawOrbs(pixel)
        resetPixel(pixel)
    end
    drawBolts()
end

-- The strap of a club the engine draws (in the hand, swinging, or thrown on
-- the plain path), drawn right after it: hanging from the ring and leaning
-- against the ring's motion, or trailing behind it in flight (user:
-- "들고있을때 hook이 안보이거든").
function M.onKnifeRender(_, knife, offset)
    if ID <= 0 or not knife or not knife.Visible or knife.SubType == HITBOX or not BONE_KNIVES[knife.Variant] then return end
    local data = knife:GetData()
    if data.cbMjolnirSheet == nil or data.cbMjolnirSpin or reflecting() then return end -- a spin's club is drawn as the spin
    local owner = ownerOf(knife)
    if not owner or copies(owner) <= 0 then return end
    -- The callback's offset is the camera's scroll, which WorldToScreen already
    -- holds: adding both drew the strap and the crackle a whole scroll away in
    -- a large room (user: "큰방에서 좀 깨지는경우가 많음"; ISAAC_DOCS_REFERENCE.md,
    -- Common Cautions).
    local world = knife.Position + knife.PositionOffset
    local at = offset and Isaac.WorldToRenderPosition(world) + offset or Isaac.WorldToScreen(world)
    local ring, scale = clubRing(knife, at)
    if not ring then return end
    Thor.crackle(owner, clubRing(knife, at, true), scale, knife.Index)
    -- Its motion without the camera's: in a large room the camera moves between
    -- render frames (docs/items/jobs_blessing.md), which flicked the lean and the
    -- trail about.
    local still = offset and ring - offset or ring
    local last = data.cbStrapAt
    local moved = last and still - last or Vector.Zero
    data.cbStrapAt = still
    if knife:IsFlying() and moved:Length() > 0.5 then
        trailRope(ring, moved * -1, scale, knife.Index or 0)
        return
    end
    local lean = data.cbStrapLean or 0
    lean = lean + (-moved.X / M.data.ropeLean - lean) * 0.3
    data.cbStrapLean = lean
    hangStrap(ring, scale, lean)
end
if ModCallbacks and ModCallbacks.MC_POST_KNIFE_RENDER then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_KNIFE_RENDER, M.onKnifeRender)
end

-- ------------------------------------------------------------------ resets
local function resetRoom()
    Lasers.showReady(true)
    M.actors = nil
    M.fetus.clear(dropHammers, undressClub)
    bolts, rings, boltSoundDue = {}, {}, false
    Chain.reset()
    M.hops = {}
    markSeen = {}
    for _, st in pairs(states) do
        -- A hammer left out in the last room is back in hand.
        local club = st.club and st.club.Ref
        club = club and club:Exists() and club:ToKnife()
        if club and club:IsFlying() then club:Reset() end
        local owner = st.owner and st.owner.Ref
        -- A hold in hand goes on through the door, as the engine's own charge
        -- does (`cb test mjolnir roomhold`: the bone's charge 8 before, 10 after
        -- and counting on); cut to nothing, the charge still counting on was
        -- taken for an item's and the throw came short (user: "방넘어갈때 차징
        -- 초기화됨"). Its lock stays; the spin starts again in the new room.
        local holding = st.phase == "hand" and (st.hold or 0) > 0 and st.fired
        if not holding then
            local holder = owner and owner:ToPlayer()
            if st.locked and holder then clearCharge(holder) end -- as `M.backInHand`
            unlockBone(holder, club, st)
        end
        dropHammers(st)
        st.spiralHeads, st.spirals = nil, nil
        st.lobs = nil
        if not holding then
            st.hold, st.trigAt, st.chargeMode, st.swings, st.lastCharge = 0, nil, nil, nil, nil
            st.autoOn, st.autoPrev = nil, nil
        end
        st.autoPrev = nil
        stopSpin(club, st)
        st.spinAt, st.spinPrev, st.spinHits, st.paralysed = nil, nil, nil, nil
        st.phase, st.marks, st.pending, st.held, st.rose, st.recoil = "hand", {}, {}, {}, false, nil
        st.club = nil
    end
end

function M.onNewRoom() resetRoom() end

function M.onGameStarted()
    states = {}
    resetRoom()
end

function M.onGameExit()
    resetRoom() -- the attack back before the run is saved
    states = {}
end

-- Take every hammer away and restore every club this module dressed.
function M.onModUnload()
    Lasers.showReady(true)
    M.actors = nil
    M.fetus.clear(dropHammers, undressClub)
    Chain.reset()
    for _, st in pairs(states) do
        dropHammers(st)
        for _, link in pairs(st.spinLinks or {}) do Lasers.drop(link) end
    end
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
        local knife = BONE_KNIVES[e.Variant] and e:ToKnife()
        local data = knife and knife:GetData()
        if knife and knife.SubType == HITBOX then Chain.restore(knife) end
        if data and (data.cbMjolnirHammer or data.cbMjolnirSpin) then
            knife:Remove()
        elseif data and (data.cbMjolnirSheet ~= nil or data.cbMjolnirScale ~= nil) then
            undressClub(knife)
            if knife.SubType ~= HITBOX then knife.Visible = true end
        end
    end
    for _, st in pairs(states) do
        for _, lob in ipairs(lobsOf(st)) do
            local rocket = lob.rocket and lob.rocket.Ref
            if rocket and rocket:Exists() then rocket.Visible, rocket:GetData().cbMjolnirLob = true, nil end
        end
        local owner = st.owner and st.owner.Ref
        unlockBone(owner and owner:ToPlayer(), nil, st)
    end
    for _, ptr in pairs(orbs) do
        local orb = ptr.Ref
        if orb and orb:Exists() then untint(orb) end
    end
    orbs = {}
    states = {}
    resetRoom()
end

-- Hooks for the offline tests and the `cb test mjolnir` benches. Runtime code
-- never reads this table: the Workshop copy strips it (.github/scripts/release_lua.py).
M._test = {
    boltCount = function() return #bolts end,
    clubRing = clubRing,
    carriedBy = function() return M.carry._test.carriedBy() end,
    throwReach = throwReach,
    setRawHold = function(on) rawHold = on == true end,
    kept = function() return kept end,
    copyScale = copyScale,
    boltChance = boltChance,
    rolls = rolls,
    fieldRadius = fieldRadius,
    attackOf = attackOf,
    state = function(player) return player and states[GetPtrHash(player)] end,
    orbs = function() return orbs end,
    setHoldOpen = function(on) holdOpen = on and true or false end,
    hitWorld = hitWorld,
    swingReach = swingReach,
    setBarAlways = function(on) barAlways = on and true or false end,
}

return M
