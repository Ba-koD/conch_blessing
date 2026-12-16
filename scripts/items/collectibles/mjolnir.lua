local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/items/mjolnir.md
-- 묠니르 (Mjolnir): Holy Light's neutral answer. The holder's attack becomes
-- the Forgotten's bone club, drawn as a hammer. A swing deals the holder's
-- damage and calls lightning by chance on each enemy it hits. A throw plants
-- the hammer where it stops; planted, it holds the enemies around it in a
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

local M = {}
ConchBlessing.mjolnir = M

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
local BOLT_KEY, RING_KEY, FIELD_KEY = "mjolnir_bolt", "mjolnir_ring", "mjolnir_field"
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
local ZAP_SOUND = SoundEffect and SoundEffect.SOUND_REDLIGHTNING_ZAP_WEAK or 134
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
    boltDamage = 2,           -- of the holder's damage: the swing's lightning and the marks' alike
    ringRadius = 150,         -- the catch's thunder ring, plus the enemy's size
    ringDamage = 1,
    ringPush = 12,            -- speed given to each enemy it reaches, away from the holder
    -- the planted field's radius: range x 0.15 tiles (TearRange x 0.15), plus the
    -- enemy's size; half the first 0.3 (user: "망치 고정될때 사거리 절반으로 줄이고(반경)")
    fieldRangeShare = 0.15,
    fieldDamage = 0.1,        -- of the holder's damage...
    fieldTicks = 6,           -- ...every 6 updates: 5 times a second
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
    -- out to fire Mom's Knives from with Brimstone (`cb test mjolnir epicbrim`).
    -- The bone's charge holds a small rocket 4 px up in the hand; let go, it is
    -- 64 up the next update and lands about 20 updates later (measured), so
    -- `lobRise` px up means it is in the air. The drawn hammer turns `lobSpin`
    -- degrees an update; an explosion within `lobLand` of a rocket's last place
    -- is where it landed. Called back, each drawn hammer flies home at
    -- `recallSpeed`, hitting what it passes within `hammerReach` (the bone
    -- club's Size, `cb test mjolnir keepbone`) times the copies' size.
    -- One rule with every item (user: "공통 규칙이야. 망치는 무조건 휘두르기, 차징은
    -- 던지기", "몬폐눈물 아예 망치던지는걸로", "차징하면 무조건 망치가 박히고 거기서
    -- wave가 나오게"). With Brimstone, Chocolate Milk, Cursed Eye, Monstro's Lung
    -- or C Section the engine's bone never throws; it charges from the press
    -- instead (`cb test mjolnir chargemode`: the plain bone's charge sits at 1
    -- for 11 updates after the swing its press makes; theirs counts 2, 3, 4...
    -- with no swing, or C Section's a swing 1 update before). A hold whose
    -- charge reaches `chargeCount` within `boneWindup` updates of its swing (or
    -- with none) is such a charge. Held `throwHold` updates, the attack is
    -- locked so nothing the item would fire comes out, and letting go throws a
    -- drawn hammer the plain throw's distance for the same hold: the plain
    -- bone's charge is the hold less 12, up to 63, and flew charge 3 51 px in 8
    -- updates, 34 130 px in 13, 52 197 px in 17, 63 238 px in 18 (measured).
    -- It hits and marks what it passes and plants like any other; with
    -- multishot one hammer goes along each shot of the engine's spread.
    chargeCount = 2,
    boneWindup = 8,
    throwHold = 12,
    throwPerCharge = 3.78,
    throwLeast = 50,
    throwMostCharge = 63,
    throwFrames = { 8, 0.16 },
    lobRise = 16,
    lobSpin = 30,
    lobLand = 80,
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
    zapVolume = 0.45,         -- five times a second, so under Jacob's Ladder's 0.6
    zapPitch = { 0.92, 1.08 },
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
}

-- Per player, by GetPtrHash: phase "hand" | "out" | "planted" | "back", the
-- club (EntityPtr), the plant spot, marks (enemy hash -> EntityPtr), strikes
-- queued from damage callbacks, the enemies the field holds, the last attack
-- input and the frame of a swing hit's recoil snapshot. Nothing is saved: a
-- run continues with the hammer in hand.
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
local boltSoundDue = false

local function copyScale(copies) return 1 + M.data.copyBonus * math.max(0, copies - 1) end
local function boltChance(luck) return M.data.boltChance + M.data.boltChancePerLuck * (luck or 0) end
local function rolls(roll, luck) return roll < boltChance(luck) end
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
    if parent then return parent:ToPlayer() end -- a familiar's club (C-Section) is its own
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
    return layer and layer:GetSpritesheetPath() or nil
end

local function skin(knife, on)
    local data = knife:GetData()
    local hitbox = knife.SubType == HITBOX
    if on then
        local sprite = knife:GetSprite()
        local path = sheetPath(sprite)
        if data.cbMjolnirSheet ~= nil and (path == nil or path:lower():find("conch_mjolnir_club", 1, true)) then return end
        if data.cbMjolnirSheet == nil then data.cbMjolnirSheet = path or false end
        if knife.Variant ~= CLUB and type(sprite.GetFilename) == "function" then
            if data.cbMjolnirAnm2 == nil then data.cbMjolnirAnm2 = sprite:GetFilename() end
            local animation, frame = sprite:GetAnimation(), sprite:GetFrame()
            sprite:Load(CLUB_ANM2, false)
            replaceSheet(sprite, HAMMER_SHEET)
            split(sprite, hitbox)
            sprite:Play(animation ~= "" and animation or "Idle", true)
            sprite:SetFrame(frame)
            return
        end
        replaceSheet(sprite, HAMMER_SHEET)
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

-- Extra copies make the hammer bigger: EntityKnife.Scale grows the swing's
-- reach (Scale 2 reached an enemy 80 away that Scale 1 missed). The knife's
-- own scale is kept and multiplied.
local function setScale(knife, scale, visible)
    local data = knife:GetData()
    if data.cbMjolnirScale == nil then
        if scale == 1 then return end
        data.cbMjolnirScale = knife.Scale
    end
    local base = data.cbMjolnirScale
    knife.Scale = base * scale
    if visible then knife.SpriteScale = Vector(base * scale, base * scale) end
    if scale == 1 then data.cbMjolnirScale = nil end
end

local function clubOf(player, st)
    local club = st.club and st.club.Ref
    if club and club:Exists() then return club:ToKnife() end
    st.club = nil
    local hash = GetPtrHash(player)
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
        if BONE_KNIVES[e.Variant] and e.SubType ~= HITBOX and not isExtra(e) then
            local knife = e:ToKnife()
            local owner = ownerOf(knife)
            if owner and GetPtrHash(owner) == hash then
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

-- The hitbox draws the whoosh, so it wears the hammer's sheet too; its size
-- follows the club's reach but not its picture (the whoosh keeps its size).
local function dressClub(club, scale)
    skin(club, true)
    setScale(club, scale, true)
    local hitboxes = hitboxesOf(club)
    for _, hitbox in ipairs(hitboxes) do
        skin(hitbox, true)
        setScale(hitbox, scale, false)
    end
    return hitboxes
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
        skin(hitbox, false)
        setScale(hitbox, 1, false)
    end
end

-- ------------------------------------------------------------------ attacks
local function addBolt(position)
    bolts[#bolts + 1] = { position = Vector(position.X, position.Y), age = 0, shape = math.random(4),
        flip = math.random() < 0.5 }
    boltSoundDue = true
end

local function strike(player, npc, scale)
    if not eligible(npc) then return end
    local damage = player.Damage * M.data.boltDamage * scale
    DamageProvenance.withTriggeredSource(player, BOLT_KEY, nil, BOLT_KEY, function()
        npc:TakeDamage(damage, 0, EntityRef(player), 0)
    end)
    addBolt(npc.Position)
end

local function burstMarks(player, st, scale)
    for _, ptr in pairs(st.marks) do
        local npc = ptr.Ref and ptr.Ref:ToNPC()
        if npc then strike(player, npc, scale) end
    end
    st.marks = {}
end

local function thunderRing(player, scale)
    local d = M.data
    local damage = player.Damage * d.ringDamage * scale
    for _, npc in ipairs(enemiesNear(player.Position, d.ringRadius)) do
        DamageProvenance.withTriggeredSource(player, RING_KEY, nil, RING_KEY, function()
            npc:TakeDamage(damage, 0, EntityRef(player), 0)
        end)
        local away = npc.Position - player.Position
        if away:Length() < 0.01 then away = Vector(1, 0) end
        npc:AddVelocity(away:Resized(d.ringPush))
    end
    rings[#rings + 1] = { position = Vector(player.Position.X, player.Position.Y), age = 0, seed = math.random(1000) }
    playSound(THUNDER_SOUND, d.ringVolume)
end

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
        freeze = d.pulseFreeze, freezeColor = colorOf(d.fieldColor) })
end

-- Every planted hammer (one per club multishot threw) holds its own field and
-- sends its own rings (user: "전부 박히고 각자 장판인데 wave가 파동하는것도 전부
-- 동일하게"); an enemy in two fields is burnt by both.
local function holdField(player, st, scale)
    local d = M.data
    st.tick = st.tick + 1
    local pulsing = st.tick % d.pulseTicks == 0
    local hurt = st.tick % d.fieldTicks == 0
    local damage = player.Damage * d.fieldDamage * scale
    local ref = EntityRef(player)
    local held, from = {}, {}
    st.radius = fieldRadius(player.TearRange)
    for i, planted in ipairs(st.spots or { { spot = st.spot } }) do
        if pulsing then pulse(player, planted.spot, scale) end
        for _, npc in ipairs(enemiesNear(planted.spot, st.radius)) do
            npc:AddFreeze(ref, 2)
            npc.Velocity = Vector.Zero
            npc:SetColor(colorOf(d.fieldColor), 2, 3, false, false)
            held[#held + 1], from[#held + 1] = EntityPtr(npc), i
            if hurt then
                DamageProvenance.withTriggeredSource(player, FIELD_KEY, nil, FIELD_KEY, function()
                    npc:TakeDamage(damage, 0, ref, 0)
                end)
            end
        end
    end
    st.held, st.heldFrom = held, from
    if hurt and #held > 0 then
        local low, high = d.zapPitch[1], d.zapPitch[2]
        playVanilla(ZAP_SOUND, d.zapVolume, low + math.random() * (high - low))
    end
end

-- ------------------------------------------------------------------ the throw
local function pin(player, club, st)
    local to = st.spot - player.Position
    club:SetKnifeDistance(to:Length())
    club.Rotation = to:GetAngleDegrees()
    club:SetKnifeVelocity(0)
end

local function unplant(club, st)
    if club then club.Visible = true end
    for _, planted in ipairs(st.spots or {}) do
        local extra = planted.club and planted.club.Ref
        if extra and extra:Exists() then extra.Visible = true end
        local crater = planted.crater and planted.crater.Ref
        if crater and crater:Exists() then crater:Remove() end
    end
    st.spots = nil
end

-- The clubs multishot added stay out with the first, at its distance, still
-- spinning: each is hidden and drawn planted where it stands (its spot
-- follows it; it settles a few pixels out after the first stops).
local function follow(st)
    for i = 2, #(st.spots or {}) do
        local planted = st.spots[i]
        local extra = planted.club and planted.club.Ref
        if extra and extra:Exists() then
            extra.Visible = false
            planted.spot = Vector(extra.Position.X, extra.Position.Y)
            local crater = planted.crater and planted.crater.Ref
            if crater and crater:Exists() then crater.Position = planted.spot end
        end
    end
end

local POOF02 = EffectVariant and EffectVariant.POOF02 or 16
local ROCK_PARTICLE = EffectVariant and EffectVariant.ROCK_PARTICLE or 4
local function impact(player, planted, scale)
    local d = M.data
    planted.landedAt = Isaac.GetFrameCount()
    planted.seed = math.random(1, 99991)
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

local function plant(player, club, st, scale, at)
    at = at or club.Position
    st.phase, st.spot, st.tick, st.scale = "planted", Vector(at.X, at.Y), 0, scale
    st.radius, st.plantedAt = fieldRadius(player.TearRange), Isaac.GetFrameCount()
    st.spots = { { spot = st.spot } }
    for _, extra in ipairs(extrasOf(club)) do
        st.spots[#st.spots + 1] = { spot = Vector(extra.Position.X, extra.Position.Y), club = EntityPtr(extra) }
    end
    club.Visible = false
    follow(st)
    for _, planted in ipairs(st.spots) do
        local crater = Isaac.Spawn(EntityType.ENTITY_EFFECT, EffectVariant.BOMB_CRATER, 0, planted.spot, Vector.Zero, player)
        if crater then
            crater.SpriteScale = Vector(M.data.craterScale * scale, M.data.craterScale * scale)
            planted.crater = EntityPtr(crater)
        end
        impact(player, planted, scale)
    end
    Game():ShakeScreen(M.data.plantShake)
    playVanilla(PLANT_SOUND, M.data.plantVolume)
    playVanilla(PLANT_ZAP_SOUND, M.data.plantZapVolume)
    -- With Wave, the landing sends the first ring wave all round each hammer
    -- (user: "망치 박히면 wave 원형으로 쏘게해줘"); holdField sends the rest.
    for _, planted in ipairs(st.spots) do pulse(player, planted.spot, scale) end
end

local function recall(club, st)
    unplant(club, st)
    club:SetKnifeVelocity(-M.data.recallSpeed)
    st.phase, st.held = "back", {}
end

local function catch(player, st, scale)
    burstMarks(player, st, scale)
    thunderRing(player, scale)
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
        local rocket = lob.rocket.Ref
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

local function landHammer(player, st, at, scale)
    local d = M.data
    if not st.spots or #st.spots == 0 then
        st.spot, st.tick, st.scale = Vector(at.X, at.Y), 0, scale
        st.radius, st.plantedAt, st.spots = fieldRadius(player.TearRange), Isaac.GetFrameCount(), {}
    end
    local planted = { spot = Vector(at.X, at.Y) }
    st.spots[#st.spots + 1] = planted
    local crater = Isaac.Spawn(EntityType.ENTITY_EFFECT, EffectVariant.BOMB_CRATER, 0, planted.spot, Vector.Zero, player)
    if crater then
        crater.SpriteScale = Vector(d.craterScale * scale, d.craterScale * scale)
        planted.crater = EntityPtr(crater)
    end
    impact(player, planted, scale)
    Game():ShakeScreen(d.plantShake)
    playVanilla(PLANT_SOUND, d.plantVolume)
    playVanilla(PLANT_ZAP_SOUND, d.plantZapVolume)
    pulse(player, planted.spot, scale)
    burstMarks(player, st, scale)
end

-- Let go: the hammers are in the air. Each lands where its rocket explodes;
-- once every rocket is gone the hammers are planted.
local function startLob(player, club, st)
    st.phase, st.marks, st.rose, st.spots, st.drawn = "lob", {}, false, {}, true
    lockBone(player, club, st)
end

local function updateLob(player, club, st, scale)
    lockBone(player, club, st)
    local lobs = lobsOf(st)
    for i = #lobs, 1, -1 do
        local lob = lobs[i]
        local rocket = lob.rocket.Ref
        if rocket and rocket:Exists() then
            rocket.Visible = false
            lob.at = Vector(rocket.Position.X, rocket.Position.Y)
            if airborne(rocket) then lob.flew = true end
            if lob.flew then lob.age = lob.age + 1 end
        else
            -- Gone: it exploded. A rocket that never flew plants nothing.
            local at = lob.land or lob.at
            if lob.flew and at then landHammer(player, st, at, scale) end
            table.remove(lobs, i)
        end
    end
    if #st.spots > 0 then
        st.scale = scale
        holdField(player, st, scale)
    end
    if #lobs > 0 then return end
    if #st.spots == 0 then
        st.phase, st.drawn, st.spots = "hand", nil, nil
        unlockBone(player, club, st)
    else
        st.phase = "planted"
    end
end

-- Called back: every drawn hammer flies home along a straight line.
local function recallDrawn(st)
    st.returns = {}
    for _, planted in ipairs(st.spots or {}) do
        st.returns[#st.returns + 1] = { at = Vector(planted.spot.X, planted.spot.Y), hit = {}, age = 0 }
    end
    for _, fling in ipairs(st.flings or {}) do
        if not fling.landed then st.returns[#st.returns + 1] = { at = Vector(fling.at.X, fling.at.Y), hit = {}, age = 0 } end
    end
    st.flings = nil
    unplant(nil, st)
    st.phase, st.held = "back", {}
end

-- The distance from `point` to the segment `a`-`b`.
local function segmentDistance(point, a, b)
    local ab = b - a
    local length = ab:LengthSquared()
    if length < 0.0001 then return point:Distance(a) end
    local t = math.max(0, math.min(1, (point - a):Dot(ab) / length))
    return point:Distance(a + ab * t)
end

-- A drawn hammer moving from `from` to `to` hits each enemy it passes once (per
-- flight, `hit`) for the throw's damage and marks it, as the thrown club does.
local function hitAlong(player, st, from, to, scale, hit)
    local d = M.data
    local reach = d.hammerReach * scale
    local damage = player.Damage * d.throwDamage * scale
    local ref = EntityRef(player)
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

-- Each passing hits an enemy once for the throw's damage and marks it, as the
-- thrown hammer does on its way back.
local function flyHome(player, club, st, scale)
    local d = M.data
    local home = true
    for _, back in ipairs(st.returns or {}) do
        if not back.done then
            local from = back.at
            local to = player.Position - from
            local arrived = to:Length() <= d.recallSpeed
            local next = arrived and Vector(player.Position.X, player.Position.Y) or from + to:Resized(d.recallSpeed)
            hitAlong(player, st, from, next, scale, back.hit)
            back.at, back.age, back.done = next, back.age + 1, arrived
            if not arrived then home = false end
        end
    end
    if not home then return end
    st.returns, st.drawn = nil, nil
    catch(player, st, scale)
    unlockBone(player, club, st)
end

local function firing(player)
    local aim = type(player.GetShootingInput) == "function" and player:GetShootingInput()
    return aim ~= nil and aim:Length() >= 0.1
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

local function clearCharge(player)
    local weapon = weaponOf(player)
    if weapon and type(weapon.SetCharge) == "function" then weapon:SetCharge(0) end
end

local function throwDrawn(player, club, st, scale, charge)
    local d = M.data
    local c = math.min(d.throwMostCharge, math.max(0, charge))
    local reach = math.max(d.throwLeast, d.throwPerCharge * c)
    local frames = math.max(1, math.floor(d.throwFrames[1] + d.throwFrames[2] * c + 0.5))
    local from = Vector(player.Position.X, player.Position.Y)
    st.flings = {}
    for _, dir in ipairs(throwDirections(player, st.aim or Vector(1, 0))) do
        st.flings[#st.flings + 1] = { from = from, dir = dir, reach = reach, frames = frames, age = 0, at = from, hit = {} }
    end
    st.phase, st.marks, st.rose, st.spots, st.drawn, st.scale = "out", {}, false, {}, true, scale
    lockBone(player, club, st)
    clearCharge(player)
    playVanilla(SWING_SOUND, 1, M.data.swingPitch)
end

-- Out: each drawn hammer slows to a stop the throw's distance away (kept in
-- the room) and plants there.
local function updateFling(player, club, st, scale)
    lockBone(player, club, st)
    local room = Game():GetRoom()
    local flying = false
    for _, fling in ipairs(st.flings or {}) do
        if not fling.landed then
            fling.age = fling.age + 1
            local t = math.min(1, fling.age / fling.frames)
            local eased = 1 - (1 - t) * (1 - t)
            local next = room:GetClampedPosition(fling.from + fling.dir * (fling.reach * eased), 10)
            hitAlong(player, st, fling.at, next, scale, fling.hit)
            fling.at = next
            if t >= 1 then
                fling.landed = true
                landHammer(player, st, next, scale)
            else
                flying = true
            end
        end
    end
    if #st.spots > 0 then
        st.scale = scale
        holdField(player, st, scale)
    end
    if not flying then st.flings, st.phase = nil, "planted" end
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

-- In hand: count the hold, tell the item's charge from the bone's own, lock
-- the attack once it is a throw, and throw on letting go.
local function chargeHold(player, club, st, scale, press)
    local d = M.data
    if press then
        st.hold = (st.hold or 0) + 1
        local aim = player:GetShootingInput()
        if aim and aim:Length() >= 0.1 then st.aim = aim:Resized(1) end
        local weapon = weaponOf(player)
        local charge = weapon and weapon:GetCharge() or 0
        if not st.chargeMode and charge >= d.chargeCount and (not st.trigAt or st.hold - st.trigAt < d.boneWindup) then
            st.chargeMode = true
        end
        if st.chargeMode and st.hold >= d.throwHold and #lobsOf(st) == 0 and not rocketsComing(player)
            and not holdOpen then
            lockBone(player, nil, st)
            clearCharge(player)
        end
        return
    end
    if st.chargeMode and st.locked and (st.hold or 0) >= d.throwHold then
        throwDrawn(player, club, st, scale, st.hold - d.throwHold)
    elseif st.locked and not st.drawn then
        unlockBone(player, club, st)
    end
    st.hold, st.trigAt, st.chargeMode = 0, nil, nil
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
    unplant(club, st)
    for _, lob in ipairs(lobsOf(st)) do
        local rocket = lob.rocket.Ref
        if rocket and rocket:Exists() then rocket.Visible, rocket:GetData().cbMjolnirLob = true, nil end
    end
    unlockBone(player, club, st)
    if club then
        undressClub(club)
        -- A planted club flies home by itself once it is no longer pinned (a
        -- drawn hammer's bone never left the hand).
        if (st.phase == "planted" or st.phase == "back") and club:IsFlying() then
            club.Visible = true
            club:SetKnifeVelocity(-M.data.recallSpeed)
        end
    end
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
        local npc = st.pending[i].Ref and st.pending[i].Ref:ToNPC()
        if npc then strike(player, npc, scale) end
    end
    st.pending = {}

    local press = firing(player)
    local edge = press and not st.fired
    st.fired = press
    local club = clubOf(player, st)
    if not club then
        st.phase, st.held = "hand", {}
        return
    end
    local hitboxes = dressClub(club, scale)
    local flying = club:IsFlying()
    pace(player, club, hitboxes)
    if st.phase == "hand" then
        if flying then
            st.phase, st.marks, st.rose = "out", {}, false
        elseif flyingLob(st) then
            st.hold, st.trigAt, st.chargeMode = 0, nil, nil
            startLob(player, club, st)
            updateLob(player, club, st, scale)
        else
            chargeHold(player, club, st, scale, press)
        end
    elseif st.phase == "out" and st.drawn then
        if edge then recallDrawn(st) else updateFling(player, club, st, scale) end
    elseif st.phase == "lob" then
        updateLob(player, club, st, scale)
    elseif st.phase == "out" then
        if not flying then
            catch(player, st, scale)
        elseif edge then
            recall(club, st)
        elseif club:GetKnifeVelocity() > 0 then
            st.rose = true
        elseif st.rose then
            -- It flew out and turned: it plants itself where it stopped.
            plant(player, club, st, scale)
            burstMarks(player, st, scale)
            pin(player, club, st)
        end
    elseif st.phase == "planted" and st.drawn then
        lockBone(player, club, st)
        if edge then
            recallDrawn(st)
        else
            st.scale = scale
            holdField(player, st, scale)
        end
    elseif st.phase == "back" and st.drawn then
        lockBone(player, club, st)
        flyHome(player, club, st, scale)
    elseif st.phase == "planted" then
        if edge or not flying then
            recall(club, st)
        else
            st.scale, club.Visible = scale, false
            pin(player, club, st)
            follow(st)
            holdField(player, st, scale)
        end
    elseif st.phase == "back" and not flying then
        catch(player, st, scale)
    end
end

-- ------------------------------------------------------------------ callbacks
-- Mjolnir runs after the other weapon changers (파동, 지뢰 at the default
-- priority), so its club wins over their tears (user decision). The flags are
-- set only inside this evaluation (docs/rules/code.md).
function M.onEvaluateCache(_, player, flag)
    if flag ~= WEAPON_CACHE or copies(player) <= 0 or type(player.EnableWeaponType) ~= "function" then return end
    for _, weapon in ipairs(OTHER_WEAPONS) do player:EnableWeaponType(weapon, false) end
    player:EnableWeaponType(BONE, true)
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
    local player
    local kind
    local variant
    if extraEntity and extraEntity.Type == EntityType.ENTITY_KNIFE and BONE_KNIVES[extraEntity.Variant] then
        if extraEntity.SubType ~= HITBOX then return nil end
        player = (sourceEntity and sourceEntity:ToPlayer()) or ownerOf(extraEntity:ToKnife())
        kind, variant = "swing", extraEntity.Variant
    elseif not extraEntity and sourceEntity and sourceEntity.Type == EntityType.ENTITY_KNIFE
        and BONE_KNIVES[sourceEntity.Variant] and sourceEntity.SubType ~= HITBOX then
        player = ownerOf(sourceEntity:ToKnife())
        kind, variant = "throw", sourceEntity.Variant
    end
    if player and copies(player) > 0 then return player, kind, variant end
    return nil
end

-- REPENTOGON's damage override sets the club's hits to the user's numbers,
-- keeping any change an earlier callback made to the native amount.
function M.onEntityTakeDamage(_, entity, amount, _, source, _, extra)
    if ID <= 0 or not entity or amount <= 0 or not DamageProvenance.hasAppliedDamageCallback() then return end
    local player, kind, variant = attackOf(source, extra)
    if not player then return end
    local d = M.data
    local scale = copyScale(copies(player))
    local native = d.native[variant] or d.native[CLUB]
    if kind == "swing" then
        local st = stateOf(player)
        local frame = Game():GetFrameCount()
        if not st.recoil or st.recoil.frame ~= frame then
            st.recoil = { frame = frame, velocity = Vector(player.Velocity.X, player.Velocity.Y) }
        end
        return { Damage = amount * d.swingDamage / native.swing * scale }
    end
    return { Damage = amount * d.throwDamage / native.throw * scale }
end

-- Only accepted damage counts: a swing hit rolls lightning, a throw hit marks.
-- The strikes wait for the update, outside the damage callback.
function M.onPostEntityTakeDamage(_, entity, amount, _, source, _, extra)
    if ID <= 0 or not entity or amount <= 0 then return end
    local npc = entity:ToNPC()
    if not eligible(npc) then return end -- a killing blow leaves nothing to strike or mark
    local player, kind = attackOf(source, extra)
    if not player or not acting(player) then return end
    local st = stateOf(player)
    if kind == "swing" then
        if rolls(player:GetCollectibleRNG(ID):RandomFloat(), player.Luck) then
            st.pending[#st.pending + 1] = EntityPtr(npc)
        end
    else
        st.marks[GetPtrHash(npc)] = EntityPtr(npc)
    end
end

function M.onUpdate()
    if ID <= 0 then return end
    local game = Game()
    local frame = game:GetFrameCount()
    for i = 0, game:GetNumPlayers() - 1 do
        local player = Isaac.GetPlayer(i)
        if player and (states[GetPtrHash(player)] or copies(player) > 0) then updatePlayer(player, frame) end
    end
    -- Marked enemies glow until they are struck.
    local mark = colorOf(M.data.markColor)
    for _, st in pairs(states) do
        for _, ptr in pairs(st.marks) do
            local npc = ptr.Ref
            if npc and npc:Exists() then npc:SetColor(mark, 2, 2, false, false) end
        end
    end
    if boltSoundDue then
        boltSoundDue = false
        playSound(BOLT_SOUND, M.data.boltVolume)
    end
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
local function dressIfHeld(knife)
    if ID <= 0 or not knife or not BONE_KNIVES[knife.Variant] then return end
    local club = knife
    if knife.SubType == HITBOX then
        club = type(knife.GetHitboxParentKnife) == "function" and knife:GetHitboxParentKnife()
        club = club and club:ToKnife()
        if not club then return end
    end
    local owner = ownerOf(club)
    local n = owner and copies(owner) or 0
    if n > 0 and acting(owner) then dressClub(club, copyScale(n)) end
end
function M.onKnifeInit(_, knife) dressIfHeld(knife) end
function M.onPreKnifeRender(_, knife) dressIfHeld(knife) end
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
    if st then st.trigAt = st.hold or 0 end
    -- With an item that charges the bone (see `throwHold`) every trigger is a
    -- swing: its throw is drawn and locks the attack.
    local brim = brimstone(player) or (st ~= nil and st.chargeMode == true)
    local charge = type(weapon.GetCharge) == "function" and weapon:GetCharge() or 0
    if charge > 0 and not brim then return end
    local wave = ConchBlessing.wave
    if wave and type(wave.fireFrom) == "function" then
        wave.fireFrom(player, player.Position, direction, nil, nil, { tech = not brim })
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
                lobs[#lobs + 1] = { rocket = EntityPtr(effect), age = 0 }
                effect:GetData().cbMjolnirLob = true
                effect.Visible = false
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
                local distance = lob.flew and lob.at and not lob.land and effect.Position:Distance(lob.at)
                if distance and distance <= M.data.lobLand and (not best or distance < bestDistance) then
                    best, bestDistance = lob, distance
                end
            end
        end
        if best then best.land = Vector(effect.Position.X, effect.Position.Y) end
        return
    end
    if variant == BRIMSTONE_BALL then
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
        if effect:GetData().cbMjolnirOrb then keepOrb(effect) end
    elseif variant == HAEMO_TRAIL then
        if effect:GetData().cbMjolnirTint then tint(effect) end
    end
end

-- Every tear a holder makes (Wave's carriers are hidden anyway; C Section's
-- fetuses keep their look), checked as it appears and every second after, so
-- a Ludovico tear already out turns when the hammer is picked up and back
-- when it is lost.
function M.onTearUpdate(_, tear)
    if ID <= 0 or not tear then return end
    local data = tear:GetData()
    if data.cbMjolnirOrb == nil or tear.FrameCount % 30 == 0 then
        local own = tear.Variant ~= FETUS_TEAR and holderOf(tear.SpawnerEntity) ~= nil
        if own and not data.cbMjolnirOrb then makeOrb(tear)
        elseif not own and data.cbMjolnirOrb then untint(tear) end
        if data.cbMjolnirOrb == nil then data.cbMjolnirOrb = false end
    end
    if data.cbMjolnirOrb then keepOrb(tear) end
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

local function line(pixel, a, b, width)
    local d = b - a
    local length = d:Length()
    if length < 0.5 then return end
    pixel.Scale = Vector(length, width)
    pixel.Rotation = d:GetAngleDegrees()
    pixel:Render(a)
end

local function jitter(seed)
    local x = math.sin(seed * 12.9898) * 43758.5453
    return (x - math.floor(x)) * 2 - 1
end

-- A live yellow current from the planted hammer to every enemy it holds.
local function drawCurrents(pixel)
    local d = M.data
    local tick = Isaac.GetFrameCount() // 3
    for hash, st in pairs(states) do
        if st.phase == "planted" and st.spot then
            for k, ptr in ipairs(st.held or {}) do
                local npc = ptr.Ref
                local planted = st.spots and st.spots[st.heldFrom and st.heldFrom[k] or 1]
                local from = Isaac.WorldToScreen(planted and planted.spot or st.spot)
                if npc and npc:Exists() then
                    local to = Isaac.WorldToScreen(npc.Position)
                    local along = to - from
                    local side = Vector(-along.Y, along.X):Resized(1)
                    local last = from
                    for s = 1, 5 do
                        local point = from + along * (s / 5)
                        if s < 5 then point = point + side * (jitter(hash % 997 + k * 31 + s * 7 + tick) * 6) end
                        pixel.Color = Color(d.body[1], d.body[2], d.body[3], 0.4)
                        line(pixel, last, point, 3)
                        pixel.Color = Color(d.light[1], d.light[2], d.light[3], 0.95)
                        line(pixel, last, point, 1)
                        last = point
                    end
                end
            end
        end
    end
end

-- A smooth or crackling circle of `segments` lines around a screen point.
local function circle(pixel, center, radius, segments, wobble, seed, width)
    local last
    for s = 0, segments do
        local angle = s / segments * 2 * math.pi
        local r = radius
        if wobble > 0 then r = r + jitter(seed + (s % segments) * 5) * wobble end
        local point = center + Vector(math.cos(angle) * r, math.sin(angle) * r)
        if last then line(pixel, last, point, width) end
        last = point
    end
end

-- The floor cracks round every planted hammer (see `crackBranches`).
local function drawCracks(pixel)
    local d = M.data
    local now = Isaac.GetFrameCount()
    for _, st in pairs(states) do
        local scale = st.scale or 1
        for _, planted in ipairs((st.phase == "planted" or st.phase == "lob") and st.spots or {}) do
            local age = now - (planted.landedAt or -math.huge)
            local open = math.min(1, math.max(0, age) / d.crackOpen)
            local seed = planted.seed or 1
            local center = Isaac.WorldToScreen(planted.spot)
            local function at(offset) return center + Vector(offset.X, offset.Y * d.crackSlant) end
            for b = 1, d.crackBranches do
                local angle = (b / d.crackBranches) * 2 * math.pi + jitter(seed + b) * 0.35
                local low, high = d.crackLength[1], d.crackLength[2]
                local length = (low + (high - low) * math.abs(jitter(seed + b * 3))) * scale * open
                local step = length / 3
                local from = Vector(math.cos(angle), math.sin(angle)) * (4 * scale)
                for segment = 1, 3 do
                    angle = angle + jitter(seed + b * 7 + segment) * 0.5
                    local to = from + Vector(math.cos(angle), math.sin(angle)) * step
                    pixel.Color = Color(d.crackEdge[1], d.crackEdge[2], d.crackEdge[3], d.crackEdge[4])
                    line(pixel, at(from) + Vector(0, 1), at(to) + Vector(0, 1), 1)
                    pixel.Color = Color(d.crackColor[1], d.crackColor[2], d.crackColor[3], d.crackColor[4])
                    line(pixel, at(from), at(to), segment == 1 and 2 or 1)
                    if segment == 2 and jitter(seed + b * 11) > 0 then
                        local fork = angle + (jitter(seed + b * 13) > 0 and 0.7 or -0.7)
                        line(pixel, at(to), at(to + Vector(math.cos(fork), math.sin(fork)) * (step * 0.6)), 1)
                    end
                    from = to
                end
            end
        end
    end
end

-- The planted field's reach: a circle of the real radius (FindInRadius is round
-- on screen too), spreading out from the hammer, its rim alive with current.
local function drawField(pixel)
    local d = M.data
    local now = Isaac.GetFrameCount()
    for hash, st in pairs(states) do
        for index, planted in ipairs(st.phase == "planted" and st.radius and st.radius > 0 and st.spots or {}) do
            local age = math.max(0, now - (st.plantedAt or now))
            local grow = math.min(1, age / d.fieldSpread)
            local ease = 1 - (1 - grow) ^ 3
            local radius = st.radius * (0.25 + 0.75 * ease)
            local center = Isaac.WorldToScreen(planted.spot)
            -- Ripples out from the hammer, one every half life.
            local half = d.fieldRippleFrames / 2
            for j = 0, 1 do
                local t = ((age + j * half) % d.fieldRippleFrames) / d.fieldRippleFrames
                pixel.Color = Color(d.body[1], d.body[2], d.body[3], 0.22 * (1 - t) * ease)
                circle(pixel, center, radius * (0.15 + 0.85 * t ^ 0.7), 40, 0, 0, 1)
            end
            -- The rim: a soft wide line and a bright core, crackling every 4 frames,
            -- brighter where the current running round it passes.
            local n = d.fieldRimSegments
            local seed = hash % 997 + index * 101 + (now // 4) * 13
            local last
            for s = 0, n do
                local angle = s / n * 2 * math.pi
                local r = radius + jitter(seed + (s % n) * 5) * 1.5
                local point = center + Vector(math.cos(angle) * r, math.sin(angle) * r)
                if last then
                    local flow = 0.55 + 0.45 * math.sin(angle * 3 - now * 0.12)
                    pixel.Color = Color(d.glow[1], d.glow[2], d.glow[3], 0.3 * flow * ease)
                    line(pixel, last, point, 3)
                    pixel.Color = Color(d.light[1], d.light[2], d.light[3], 0.75 * flow * ease)
                    line(pixel, last, point, 1)
                end
                last = point
            end
        end
    end
end

local markSeen = {}           -- enemy hash -> render frame its mark was first drawn

local function drawMarks(pixel)
    local d = M.data
    local now = Isaac.GetFrameCount()
    local shown = {}
    for _, st in pairs(states) do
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
        for s = 0, 36 do
            local angle = s / 36 * 2 * math.pi
            local r = radius + jitter(ring.seed + s * 3 + ring.age) * 5
            local point = center + Vector(math.cos(angle) * r, math.sin(angle) * r * 0.75)
            if last then
                pixel.Color = Color(d.light[1], d.light[2], d.light[3], (1 - t) * 0.9)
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
                for s = 1, 3 do
                    local point = center + out * (radius * 0.8 + d.orbArcLength * s / 3)
                        + side * (jitter(seed + a * 7 + s) * 3)
                    pixel.Color = Color(d.glow[1], d.glow[2], d.glow[3], 0.4 * flicker)
                    line(pixel, last, point, 3)
                    pixel.Color = Color(d.light[1], d.light[2], d.light[3], 0.95 * flicker)
                    line(pixel, last, point, 1)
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

local function plantedHammer()
    if art.planted == nil then
        local ok, s = pcall(function()
            local s = Sprite()
            s:Load(CLUB_ANM2, false)
            s:ReplaceSpritesheet(0, HAMMER_SHEET)
            s:LoadGraphics()
            s:SetFrame("Spin", M.data.plantedFrame)
            return s
        end)
        art.planted = ok and s or false
    end
    return art.planted or nil
end

local function drawPlanted()
    local d = M.data
    for _, st in pairs(states) do
        for _, planted in ipairs((st.phase == "planted" or st.phase == "lob" or st.phase == "out") and st.spots or {}) do
            local hammer = plantedHammer()
            if not hammer then return end
            local scale = st.scale or 1
            -- The slam: down the last px, then a squash (see `plantDrop`).
            local age = Isaac.GetFrameCount() - (planted.landedAt or -math.huge)
            local lift, wide = 0, 0
            if age < d.plantDrop then
                local left = 1 - (age + 1) / d.plantDrop
                lift = d.plantDropHeight * left * left
            elseif age < d.plantDrop + d.plantSquash then
                wide = d.plantSquashAmount * (1 - (age - d.plantDrop) / d.plantSquash)
            end
            hammer.Scale = Vector(scale * (1 + wide), scale * (1 - wide))
            local at = Isaac.WorldToScreen(planted.spot)
            hammer:Render(Vector(at.X, at.Y - (d.plantedLift * scale + lift)), Vector(0, 0), Vector(0, d.plantedSink))
        end
    end
end

-- The lobbed hammer, spinning, where the hidden rocket is drawn on its arc.
local function lobHammer()
    if art.lob == nil then
        local ok, s = pcall(function()
            local s = Sprite()
            s:Load(CLUB_ANM2, false)
            s:ReplaceSpritesheet(0, HAMMER_SHEET)
            s:LoadGraphics()
            s:SetFrame("Spin", M.data.plantedFrame)
            return s
        end)
        art.lob = ok and s or false
    end
    return art.lob or nil
end

local function drawLob()
    local d = M.data
    for _, st in pairs(states) do
        local scale = st.scale or 1
        for _, lob in ipairs(st.phase == "lob" and lobsOf(st) or {}) do
            local rocket = lob.flew and lob.rocket.Ref
            local hammer = rocket and rocket:Exists() and lobHammer()
            if hammer then
                hammer.Scale = Vector(scale, scale)
                hammer.Rotation = lob.age * d.lobSpin
                hammer:Render(Isaac.WorldToScreen(rocket.Position + (rocket.PositionOffset or Vector.Zero)), Vector(0, 0), Vector(0, 0))
            end
        end
        -- Thrown without a club (see `throwHold`): spinning out at the same height.
        for _, fling in ipairs(st.phase == "out" and st.flings or {}) do
            local hammer = not fling.landed and lobHammer()
            if hammer then
                hammer.Scale = Vector(scale, scale)
                hammer.Rotation = fling.age * d.lobSpin
                local at = Isaac.WorldToScreen(fling.at)
                hammer:Render(Vector(at.X, at.Y - d.plantedLift * scale), Vector(0, 0), Vector(0, 0))
            end
        end
        -- Called back: each drawn hammer spinning home at the held club's height.
        for _, back in ipairs(st.phase == "back" and st.returns or {}) do
            local hammer = not back.done and lobHammer()
            if hammer then
                hammer.Scale = Vector(scale, scale)
                hammer.Rotation = back.age * d.lobSpin
                local at = Isaac.WorldToScreen(back.at)
                hammer:Render(Vector(at.X, at.Y - d.plantedLift * scale), Vector(0, 0), Vector(0, 0))
            end
        end
        if lobHammer() then lobHammer().Rotation = 0 end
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
    if next(states) == nil then return end
    local pixel = sprite("pixel", PIXEL_ANM2, "Idle")
    if not pixel then return end
    drawCracks(pixel)
    drawField(pixel)
    resetPixel(pixel)
end
if FLOOR_RENDER then ConchBlessing:AddCallback(FLOOR_RENDER, M.onFloorRender) end

function M.onRoomRender()
    if #bolts == 0 and #rings == 0 and next(states) == nil and next(orbs) == nil then return end
    if not FLOOR_RENDER then M.onFloorRender() end -- without the floor pass, over the entities
    drawPlanted()
    drawLob()
    local pixel = sprite("pixel", PIXEL_ANM2, "Idle")
    if pixel then
        drawCurrents(pixel)
        drawMarks(pixel)
        drawRings(pixel)
        drawOrbs(pixel)
        resetPixel(pixel)
    end
    drawBolts()
end

-- ------------------------------------------------------------------ resets
local function resetRoom()
    bolts, rings, boltSoundDue = {}, {}, false
    markSeen = {}
    for _, st in pairs(states) do
        -- A hammer left out in the last room is back in hand.
        local club = st.club and st.club.Ref
        club = club and club:Exists() and club:ToKnife()
        if club and club:IsFlying() then club:Reset() end
        local owner = st.owner and st.owner.Ref
        unlockBone(owner and owner:ToPlayer(), club, st)
        st.spots, st.lobs, st.returns, st.drawn, st.flings = nil, nil, nil, nil, nil
        st.hold, st.trigAt, st.chargeMode = 0, nil, nil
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

-- Restore every club this module dressed, and let a planted one fly home.
function M.onModUnload()
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
        local knife = BONE_KNIVES[e.Variant] and e:ToKnife()
        local data = knife and knife:GetData()
        if data and (data.cbMjolnirSheet ~= nil or data.cbMjolnirScale ~= nil) then
            undressClub(knife)
            if knife.SubType ~= HITBOX then knife.Visible = true end
            if knife.SubType ~= HITBOX and knife:IsFlying() then knife:SetKnifeVelocity(-M.data.recallSpeed) end
        end
    end
    for _, st in pairs(states) do
        unplant(nil, st)
        for _, lob in ipairs(lobsOf(st)) do
            local rocket = lob.rocket.Ref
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
    copyScale = copyScale,
    boltChance = boltChance,
    rolls = rolls,
    fieldRadius = fieldRadius,
    attackOf = attackOf,
    state = function(player) return player and states[GetPtrHash(player)] end,
    orbs = function() return orbs end,
    setHoldOpen = function(on) holdOpen = on and true or false end,
}

return M
