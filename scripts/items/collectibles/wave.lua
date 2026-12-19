local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/items/wave.md (read before changing this file)
-- 파동 (Wave), the Magic Conch's positive answer to Larynx (user design
-- 2026-12-12, chosen from docs/previews/wave-attacks/wave-preview.html, its
-- "sonic" mode): the holder's attacks become sound. Every tear the holder
-- fires turns into a fan-shaped wavefront (70 degrees wide) that sweeps out as
-- far as their range at their shot speed, passing through everything and
-- striking each target it reaches once, harder near the source and fading to
-- nothing at the end of its reach (the tear's damage x (1 - (distance /
-- reach)^2)). While held: damage x0.4, tears x2 and range x2 (user decision
-- 2026-12-13). The weapon lock is an optional REPENTOGON enhancement.
--
-- Where ForceCollide is available, the strike is an actual tear hit: the real
-- tear the engine fired (with every chance flag it rolled and whatever other
-- mods wrote on it) is kept as an unseen carrier riding the wavefront, and on
-- each strike it is set down in front of the target with the falloff damage,
-- made piercing for the moment and pushed into it through REPENTOGON's
-- Entity:ForceCollide, so the engine applies its own tear collision: damage,
-- statuses, splits, Holy Light, Jacob's Ladder and the rest. Base Lua applies
-- the same wave damage with the tear as its source. When the wave has
-- run its course the carrier is removed (no splash, no death effects).
--
-- Only a shot becomes a wave: a tear the engine reports fired
-- (MC_POST_FIRE_TEAR) with the holder themself as its spawner and a real
-- speed. Every other tear the holder owns (followed through the tears that
-- made it) stays as it is and becomes an emitter, sending out a small ring
-- of its own every two fire intervals while it lives, moving or not: tears placed with no speed (Astro's Linen Shroud ring,
-- Rose of the Rainmaker's rain), tears another tear made (Ptolemaeus'
-- satellites) and tears spawned straight into the room (Epiphany, Revelations).
-- An emitter's wave strikes through the emitter itself, which is put back
-- exactly where it was. Tears a wave's strike split off (MC_POST_FIRE_SPLIT_TEAR
-- while striking) never emit, so waves do not feed themselves.
--
-- A wave's front is carried by rays a few degrees apart (a fan of them, or a
-- full ring for a circular wave). Each ray runs on at the wave's speed and
-- stops where it meets a wall, so the front breaks off against walls the way
-- a tear does; a tear that bounces (Rubber Cement) bounces its rays off the
-- walls instead, and the front folds back from them. A target is struck when
-- a ray passes it, at most once a wave.
--
-- The fronts are drawn after the room's entities from one 1-pixel sprite: a
-- bright crest that thins toward a fan's ends, trembling a little, with fainter
-- fronts trailing behind it like the next crests of a sound wave; a flash
-- where it meets a wall and a ring where it strikes. How it looks comes from
-- M.styles, so other attacks can get looks of their own later. Drawing makes
-- no new Vector or Color a segment. Nothing is saved: waves belong to their room.
local Sound = require("scripts.lib.sound_volume")

local M = {}
ConchBlessing.wave = M

local ID = Isaac.GetItemIdByName("Wave")

M.data = {
    -- the fan's whole width grows with the holder's damage (user decision
    -- 2026-12-13) toward angleMax, never past it:
    -- angleMin + (angleMax - angleMin) * damage / (damage + angleHalf)
    angleMin = 20,     -- degrees at no damage
    angleMax = 70,     -- degrees it approaches
    -- the damage at which it is halfway; 4 with the item's x0.4 damage, so a
    -- base damage gives the width it did before (Isaac's 3.5, 1.4 held: 33)
    angleHalf = 4,
    speed = 9,         -- world units an update at shot speed 1 (a tear flies 10)
    minSpeed = 4,      -- however low the shot speed
    -- a strike deals the tear's damage x center x (1 - (distance / reach)^power):
    -- full at the source, nothing at the end of the reach (user decision
    -- 2026-12-13, with the stats below: about 73% of plain tears' damage a
    -- second within the old range, 80% at point blank, on one target)
    center = 1.0,
    power = 2,
    -- while held, once however many copies (StatsAPI item multipliers)
    damageMultiplier = 0.4,
    tearsMultiplier = 2,
    rangeMultiplier = 2,
    minReach = 60,     -- world units, however short the range
    carrierHeight = -23,
    minFiredSpeed = 0.5, -- a tear slower than this when fired was placed, not shot
    emitReach = 0.25,    -- an emitter's wave reaches this share of the owner's (doubled) range
    emitIntervals = 2,   -- an emitter pulses every this many fire intervals
    shooterReach = 40,   -- a tear fired this close to its player or one of their familiars was shot
    landWithin = 30,     -- updates: a tear from elsewhere that lands this soon makes a ring where it lands
    ringReach = 0.25,    -- a ring reaches this share of the owner's (doubled) range
    raySpacing = 5,      -- degrees between the rays that carry a front
    smallRingSpacing = 10, -- degrees, for the small rings tears left in the room send out
    step = 20,           -- world units a ray moves before it looks for a wall again (half a cell;
                         -- 8 made a ray at the base speed look twice an update)
    ringGap = 12,        -- world units between a Tech X ring's rays round its circumference
    -- what the holder's attack and the tear's own flags add (user decisions
    -- 2026-12-13; the numbers are first drafts)
    -- Brimstone: the thick red band strikes whatever it touches again and again
    -- while it touches, as a real Brimstone beam does (user request
    -- 2026-12-13; brim_probe measured the beam: every 2 updates, each hit the
    -- player's damage, 9 hits a beam). No cap on the hits: the band's depth and
    -- speed decide how long a target is touched.
    brimstoneGap = 2,    -- updates between strikes
    brimstoneBand = 40,  -- world units of red band behind the front (its crest and the three trailing it)
    brimTechDamage = 1.5, -- Brimstone + Technology's damage multiplier
    flatShare = 1.0,     -- Technology: every strike at this share of the tear, near or far
    techXRadius = 0.2,   -- Tech X: the travelling ring's radius, as a share of the reach
    lineWidth = 10,      -- Tractor Beam: how far either side of its one ray a line wave strikes
    -- Continuum: rays fly through every wall and wrap round a box this far
    -- outside the room's inner corners, as its tears do (measured 2026-12-13,
    -- `cb test wave continuum_probe`: a tear went on over the wall to 100
    -- past the inner edge and came back 100 past the opposite one, both ways)
    wrapMargin = 100,
    -- homing tears (Spoon Bender and the like) make the wave diffract instead
    -- of seek (user decision 2026-12-13): where a wall cuts part of the front
    -- off, the ray beside the cut sends diffractRays new rays into the shadow,
    -- turning up to diffractSpread degrees round the wall's edge
    diffractRays = 6,
    diffractSpread = 90,
    maxRays = 160,       -- a wave never carries more rays than this
    -- Technology Zero: the whole area between two waves is an electric field
    -- (user request 2026-12-13) that hits as the real one's laser does: 30%
    -- of the player's damage as laser damage from the player, every 2
    -- updates while a target is in it (measured 2026-12-13, `cb test wave
    -- zero_probe` and the laser it joined waves with: 1.05 at damage 3.5,
    -- hits 2 updates apart)
    zeroShare = 0.3,
    zeroGap = 2,
    zeroStrips = 8,      -- the field is cut into this many strips across
    style = "sonic",
    -- sound: the tear's own firing sound is silenced and the wave makes this
    -- one instead (docs/previews/wave-attacks/sound.py). Its loudest 50 ms
    -- match the vanilla tear sound (played at 1.0) to the ear, but it lasts
    -- longer: over 200-400 ms it measured 2.1-2.7 dB louder (user: "좀 크다"),
    -- so it plays 2.5 dB down.
    sound = "Conch Wave",
    -- The engine keeps one voice per sound: playing a sound again while it
    -- still sounds cuts it off, and a low tone cut mid-swell clicks. At the
    -- base fire rate (5.45 waves a second) every 0.65 s wave was cut after
    -- 0.18 s, so firing crackled ("지직거리는 느낌", user report 2026-12-13).
    -- The waves therefore turn through `soundVoices` separate sounds ("Conch
    -- Wave 1".."8" in sounds.xml, the four takes twice), at most one every
    -- `soundGap` updates, so each has 8 x 3 updates (0.8 s) to finish.
    soundVoices = 8,
    fanVolume = 0.75,
    ringVolume = 0.53,
    emitVolume = 0.3,
    pitchSpread = 0.06,  -- each wave's pitch, +-
    soundGap = 3,        -- updates: at most one wave sound this often
    emitSoundGap = 8,    -- updates: and one from a tear left in the room this often
    -- A fast fire rate: each wave sound is quieter so the stream stays as loud
    -- as at `rateRef` sounds a second (volume x sqrt(rateRef / rate), never
    -- under `minGain`); off while `rateRef` is nil. `scaleWalk` plays the
    -- waves a step up or down a minor pentatonic scale instead of `pitchSpread`.
    -- (on since the voices stopped cutting each other off: whole sounds overlap,
    -- and at 5.45 a second this keeps the stream about as loud as before)
    rateRef = 2.7,
    minGain = 0.35,
    scaleWalk = false,
}
local PENTATONIC = { 0, 3, 5, 7, 10, 12 }

-- How a wave looks: the sound wave below, with any layers laid over it in
-- order (a later layer's fields win). Brimstone, Technology, both together
-- and the other attacks are meant to become layers here, so a wave's look is
-- a list such as { "brimstone", "laser" }, built once a combination.
-- The looks, in the game's own palettes and drawn like its sprites: solid
-- colour in three layers, a dark outline round a body with a bright core,
-- whole-pixel widths and no soft glow (user request 2026-12-13: Isaac-like
-- and plainly visible). The colours are read from the vanilla art: a tear
-- (BulletAtlas: outline 080000, body 84abf9, shade 5f79af, white highlight),
-- Brimstone (effect_018_lasereffects: 530000, fe0000, 9b0000, core ffffbe)
-- and Technology Zero's current (effect_018_electriclaser: d6f3ff).
M.styles = {
    sonic = {
        -- lighter than a tear's own black rim (user report 2026-12-13: too heavy)
        outline = { 0.37, 0.47, 0.69 }, -- 5f79af, the tear's shade
        body = { 0.73, 0.81, 0.99 },   -- b9cffc, the tear's light
        core = { 1.0, 1.0, 1.0 },      -- the highlight along the middle
        rippleBody = { 0.52, 0.67, 0.98 }, -- 84abf9: the trailing crests
        outlineAlpha = 0.5,
        bodyAlpha = 0.8,
        bodyWidth = 4,       -- screen pixels at the source
        coreWidth = 2,
        spread = 0.7,        -- how much wider the crest grows by the end of its reach
        taper = 0.35,        -- a fan's width at its ends, as a share of its middle
        solid = 0.7,         -- the crest stays fully opaque this far, then fades in steps
        ripples = 2,         -- crests trailing the first
        rippleGap = 12,      -- world units between crests
        rippleFade = 0.55,   -- each trailing crest's opacity, against the one before
        wobble = 0.5,        -- screen pixels the crest swells by, slowly
        wobbleCycles = 1.5,  -- swells across a fan (a ring has four times as many)
        wobbleSpeed = 0.18,  -- radians a render frame
        breathe = 0.1,       -- how much the crest's width pulses, slowly
        pulse = 0,           -- how much it throbs fast, like a beam (Brimstone)
        pulseSpeed = 0.9,    -- radians a render frame
        swirl = 0,           -- every this many segments a dark streak runs along the band (Brimstone)
        swirlColor = { 0.61, 0.0, 0.0 },
        swirlSpeed = 0.5,    -- segments a render frame
        flash = { 1.0, 1.0, 1.0 },
        sparkFrames = 8,     -- updates a wall flash lasts
        sparkLength = 9,     -- screen pixels
        ringFrames = 9,      -- updates a strike ring lasts
        ringRadius = 16,     -- screen pixels a strike ring grows to
        zap = 0,             -- screen pixels the crest crackles by (electric looks)
        forks = 0,           -- share of a crest's points that throw a fork of lightning
        forkLength = 14,     -- screen pixels
        flicker = 0,         -- how much an electric crest's opacity flickers
        arc = { 0.84, 0.95, 1.0 },     -- d6f3ff: Technology Zero's field
        arcOutline = { 0.37, 0.47, 0.69 },
    },
    quiet = {
        outlineAlpha = 0.15,
        bodyAlpha = 0.53,
        core = { 0.72, 0.79, 0.88 },
        coreAlpha = 0.28,
        bodyWidth = 3,
        coreWidth = 1,
        spread = 0.32,
        solid = 0.48,
        ripples = 1,
        rippleFade = 0.45,
        wobble = 0.22,
        breathe = 0.04,
        flash = { 0.67, 0.75, 0.87 },
    },
    -- A repeating beam body makes the wall. Fall back to the installed
    -- vanilla beam and then to lines if neither animation can be loaded.
    brimstone = {
        beamWall = true,
        outline = { 0.33, 0.0, 0.0 },  -- 530000
        body = { 1.0, 0.0, 0.0 },      -- fe0000
        core = { 1.0, 1.0, 0.75 },     -- ffffbe
        rippleBody = { 0.61, 0.0, 0.0 }, -- 9b0000
        outlineAlpha = 0.6,
        bodyAlpha = 0.85,
        bodyWidth = 9,
        coreWidth = 3,
        spread = 0.5,
        pulse = 0.14,
        swirl = 3,
        ripples = 3,
        rippleGap = 9,
        rippleFade = 0.75,
        breathe = 0.25,
        wobble = 1.5,
        flash = { 1.0, 0.4, 0.3 },
        ringRadius = 22,
        arc = { 1.0, 1.0, 0.75 },
        arcOutline = { 0.33, 0.0, 0.0 },
    },
    -- Technology: a thin current, crackling, throwing forks and flickering
    laser = {
        outline = { 0.06, 0.16, 0.35 },
        body = { 0.37, 0.78, 1.0 },
        core = { 0.84, 0.95, 1.0 },    -- d6f3ff
        rippleBody = { 0.25, 0.5, 0.8 },
        outlineAlpha = 0.5,
        bodyWidth = 2,
        coreWidth = 1,
        zap = 4,
        forks = 0.35,
        forkLength = 14,
        flicker = 0.3,
        flash = { 0.84, 0.95, 1.0 },
    },
    -- Technology over Brimstone: the red band crackles, forks and flickers too
    zap = { zap = 4, forks = 0.35, forkLength = 16, flicker = 0.25 },
}
local composed = {}
-- The look for a key such as "sonic" or "sonic+brimstone+laser".
local function styleOf(key)
    local st = composed[key]
    if st then return st end
    st = {}
    for field, value in pairs(M.styles.sonic) do st[field] = value end
    for name in string.gmatch(key or "", "[^+]+") do
        local layer = M.styles[name]
        if layer and name ~= "sonic" then
            for field, value in pairs(layer) do st[field] = value end
        end
    end
    composed[key or "sonic"] = st
    return st
end
M.drawBudget = 300  -- lines a frame before trailing crests, outlines and short stretches are left out
M.lineBudget = 600  -- the same with Isaac.DrawLine, which costs about a third of a sprite line
                    -- in Lua and far less in the engine (draw_probe, 2026-12-13)
M.useDrawLine = true -- draw with REPENTOGON's Isaac.DrawLine where it exists
M.forkBudget = 10   -- lightning forks a frame, each six lines

local TEAR_PIERCING = TearFlags and TearFlags.TEAR_PIERCING
-- Tears with these stick to what they touch, and a stuck tear forced into a
-- target deals nothing (measured 2026-12-12: Explosivo's, Booger's and Spore's
-- flags each left the strike at 0 damage), so a strike lays them aside.
local STICKING = {}
for _, name in ipairs({ "TEAR_STICKY", "TEAR_BOOGER", "TEAR_SPORE" }) do
    if TearFlags and TearFlags[name] then STICKING[#STICKING + 1] = TearFlags[name] end
end
local NO_COLLISION = EntityCollisionClass and EntityCollisionClass.ENTCOLL_NONE or 0
local GRID_NONE = EntityGridCollisionClass and EntityGridCollisionClass.GRIDCOLL_NONE or 0
local WEAPON_CACHE = CacheFlag and CacheFlag.CACHE_WEAPON or nil
local TEARS_WEAPON = WeaponType and WeaponType.WEAPON_TEARS or nil
-- Every primary weapon but the tears: the wave is made from tears, so the
-- weapons that replace them and those that shoot tears of their own (Monstro's
-- Lung, Ludovico, C Section) all give way. The active items' own weapons
-- (Notched Axe, Urn of Souls) stay.
local OTHER_WEAPONS = {}
for _, name in ipairs({ "WEAPON_BRIMSTONE", "WEAPON_LASER", "WEAPON_KNIFE", "WEAPON_BOMBS", "WEAPON_ROCKETS",
    "WEAPON_MONSTROS_LUNGS", "WEAPON_LUDOVICO_TECHNIQUE", "WEAPON_TECH_X", "WEAPON_BONE", "WEAPON_SPIRIT_SWORD",
    "WEAPON_FETUS", "WEAPON_UMBILICAL_WHIP" }) do
    local value = WeaponType and WeaponType[name]
    if type(value) == "number" then OTHER_WEAPONS[#OTHER_WEAPONS + 1] = value end
end
-- The weapons that stay with the wave (user decisions 2026-12-13), picked in
-- lockTears: Ludovico's ball is a tear left in the room that pulses rings,
-- Tech X's charged ring becomes a ring wave, and Monstro's Lung's tears each
-- make a fan as any shot does.
-- With the Ludovico Technique the engine keeps Brimstone, Technology and Tech X
-- as their own weapons and turns each into a laser ring; the wave makes every
-- Ludovico holder steer the tear ball instead, which pulses waves (user idea
-- 2026-12-13), in the look of the weapon it replaced
local LUDOVICO_ITEM = CollectibleType and CollectibleType.COLLECTIBLE_LUDOVICO_TECHNIQUE
local LUDOVICO_WEAPON = WeaponType and WeaponType.WEAPON_LUDOVICO_TECHNIQUE
local TECHX_WEAPON = WeaponType and WeaponType.WEAPON_TECH_X
local TECHX_ITEM = CollectibleType and CollectibleType.COLLECTIBLE_TECH_X
local LUNG_WEAPON = WeaponType and WeaponType.WEAPON_MONSTROS_LUNGS
local LUNG_ITEM = CollectibleType and CollectibleType.COLLECTIBLE_MONSTROS_LUNG
local BRIMSTONE_ITEM = CollectibleType and CollectibleType.COLLECTIBLE_BRIMSTONE
local TECHNOLOGY_ITEM = CollectibleType and CollectibleType.COLLECTIBLE_TECHNOLOGY
-- Tech X rings in the thick red of Brimstone (measured 2026-12-13 with
-- `techx_probe`: Brimstone makes the ring variant 1, Technology variant 9, the
-- brim-tech number, so 9 says nothing about Brimstone and is left out)
local BRIM_RINGS = {}
for _, name in ipairs({ "THICK_RED", "GIANT_RED", "THICKER_RED", "THICKER_BRIM_TECH", "GIANT_BRIM_TECH" }) do
    local value = LaserVariant and LaserVariant[name]
    if type(value) == "number" then BRIM_RINGS[value] = true end
end
local RING_SUBTYPE = LaserSubType and LaserSubType.LASER_SUBTYPE_RING_PROJECTILE or 2
local nativeLaser = { pending = {}, linear = LaserSubType and LaserSubType.LASER_SUBTYPE_LINEAR or 0 }
-- The weapons each holder's own evaluation had before the wave locked them
-- ([GetPtrHash(player)] = { brimstone, laser, techX, lung, ludovico }); a
-- wave takes its look and traits from them. Runtime only.
local weaponsOf = {}
local function hadWeapon(player, name)
    local value = WeaponType and WeaponType[name]
    return type(value) == "number" and type(player.HasWeaponType) == "function" and player:HasWeaponType(value)
        or false
end

local function canLockWeapons(player)
    return WEAPON_CACHE ~= nil and type(TEARS_WEAPON) == "number" and type(player.EnableWeaponType) == "function"
end

function nativeLaser.holds(player, item)
    return item ~= nil and type(player.HasCollectible) == "function" and player:HasCollectible(item)
end

function nativeLaser.weapons(player)
    return {
        brimstone = hadWeapon(player, "WEAPON_BRIMSTONE") or nativeLaser.holds(player, BRIMSTONE_ITEM),
        laser = hadWeapon(player, "WEAPON_LASER") or nativeLaser.holds(player, TECHNOLOGY_ITEM),
        techX = hadWeapon(player, "WEAPON_TECH_X"),
        lung = hadWeapon(player, "WEAPON_MONSTROS_LUNGS"),
        ludovico = hadWeapon(player, "WEAPON_LUDOVICO_TECHNIQUE"),
    }
end
-- Targets a tear hits besides enemies: they take tear damage without being
-- "vulnerable enemies".
local PROPS = {}
for _, name in ipairs({ "ENTITY_FIREPLACE", "ENTITY_MOVABLE_TNT", "ENTITY_POOP", "ENTITY_SHOPKEEPER" }) do
    local value = EntityType and EntityType[name]
    if type(value) == "number" then PROPS[value] = true end
end
local HITTABLE_CLASSES = {}
if EntityCollisionClass then
    HITTABLE_CLASSES[EntityCollisionClass.ENTCOLL_PLAYEROBJECTS] = true
    HITTABLE_CLASSES[EntityCollisionClass.ENTCOLL_ALL] = true
end

-- A carrier's data key (also read by the bench).
M.CARRIER = "__ConchBlessingWaveCarrier"
-- Set once the scan has looked at a tear; MADE on tears a wave's strike split off.
local SEEN = "__ConchBlessingWaveSeen"
M.MADE = "__ConchBlessingWaveMade"
-- Every emitter: { ref (EntityPtr), owner (EntityPtr), next (frame) }.
local emitters = {}
-- the render frame of the last update: the drawing between updates moves on from it
local lastUpdateRender = 0
-- True while a strike's ForceCollide runs (split tears made then never emit).
local striking = false
-- set while the wave fires a Tech X ring's carrier tear, which is no shot
local makingCarrier = false

-- Every live wave: { carrier (EntityPtr), owner (EntityPtr), base, ox, oy,
-- ux, uy, half, reach, speed, r, hit = { [hash] = true }, born }.
local waves = {}
-- Whether each player (GetPtrHash) held the item when last seen.
local holding, sweep = {}, true

-- Runtime evidence for cb test wave; never saved.
local evidence
local function resetEvidence()
    evidence = { fired = 0, hits = 0, forced = 0, skipped = 0, lost = 0, fallback = 0, ended = 0, drawn = 0,
        emitters = 0, pulses = 0, made = 0, walled = 0, bounced = 0, falling = 0, rings = 0, gridHits = 0,
        multi = 0, wrapped = 0, turned = 0, blocked = 0, zeroHits = 0, diffracted = 0, unmuted = 0, beamed = 0, techRings = 0, ringRadius = 0, diskHits = 0, stretches = 0, lines = 0,
        sections = { scan = 0, emit = 0, advance = 0, zero = 0 },
        last = {} }
end
resetEvidence()

local function isActingPlayer(player)
    if not player then return false end
    if type(player.IsDead) == "function" and player:IsDead() then return false end
    if type(player.IsCoopGhost) == "function" and player:IsCoopGhost() then return false end
    return true
end

-- ------------------------------------------------------------------ pure rules
-- 1 at the source, 0 at the end of the reach.
local function shape(distance, reach, power)
    local x = math.max(0, math.min(1, distance / math.max(1, reach)))
    return 1 - x ^ power
end

-- The share of the tear's damage a strike at `distance` deals.
local function falloff(distance, reach)
    local d = M.data
    return d.center * shape(distance, reach, d.power)
end

-- How far a wave reaches (TearRange) and how fast it sweeps (shot speed).
local function reachOf(player)
    return math.max(M.data.minReach, tonumber(player.TearRange) or 260)
end
local function speedOf(player)
    return math.max(M.data.minSpeed, M.data.speed * (tonumber(player.ShotSpeed) or 1))
end
-- How often an emitter pulses, in updates.
local function pulseEvery(player)
    return math.max(1, M.data.emitIntervals * ((tonumber(player.MaxFireDelay) or 10) + 1))
end

-- The fan's whole width, degrees: wider the more damage the holder has.
local function angleOf(player)
    local d = M.data
    local damage = math.max(0, tonumber(player and player.Damage) or 3.5)
    return d.angleMin + (d.angleMax - d.angleMin) * damage / (damage + d.angleHalf)
end

-- The continuous wave peeling off a spinning hammer uses the same live
-- measurements as a fan. It does not fire a carrier tear every frame.
function M.spinProfile(player)
    if ID <= 0 or player:GetCollectibleNum(ID) <= 0 or not isActingPlayer(player) then return end
    return reachOf(player), speedOf(player), angleOf(player)
end

-- The rays of a front from (ox, oy): a fan `half` radians either side of
-- (ux, uy), or a full ring when `half` reaches pi. Each ray knows where it is
-- across a fan (t, -1 .. 1; 0 on a ring) and the path it has taken.
local function makeRays(ox, oy, ux, uy, half, degrees)
    if half <= 0 then
        -- a line: one ray
        return { { x = ox, y = oy, dx = ux, dy = uy, s = 0, t = 0,
            path = { { x = ox, y = oy, s = 0, dx = ux, dy = uy } } } }, 0, false
    end
    local spacing = math.rad(degrees or M.data.raySpacing)
    local base = math.atan(uy, ux)
    local closed = half >= math.pi - 1e-6
    local count
    if closed then
        count = math.max(8, math.ceil(2 * math.pi / spacing))
        spacing = 2 * math.pi / count
    else
        local n = math.max(2, math.ceil(2 * half / spacing))
        spacing = 2 * half / n
        count = n + 1
    end
    local rays = {}
    for i = 0, count - 1 do
        local a = closed and (base + i * spacing) or (base - half + i * spacing)
        local dx, dy = math.cos(a), math.sin(a)
        rays[#rays + 1] = { x = ox, y = oy, dx = dx, dy = dy, s = 0,
            t = closed and 0 or (2 * i / (count - 1) - 1),
            path = { { x = ox, y = oy, s = 0, dx = dx, dy = dy } } }
    end
    return rays, spacing, closed
end

-- A ring of `radius` round (ox, oy) whose rays all head (ux, uy): the ring
-- travels whole instead of spreading (Tech X).
local function makeRingRays(ox, oy, ux, uy, radius, degrees)
    local count = math.max(8, math.ceil(2 * math.pi / math.rad(degrees or M.data.raySpacing)))
    local spacing = 2 * math.pi / count
    local rays = {}
    for i = 0, count - 1 do
        local a = i * spacing
        local x, y = ox + math.cos(a) * radius, oy + math.sin(a) * radius
        rays[#rays + 1] = { x = x, y = y, dx = ux, dy = uy, s = 0, t = 0,
            path = { { x = x, y = y, s = 0, dx = ux, dy = uy } } }
    end
    return rays, spacing, true
end

-- Where a ray was when it had come `s` along its path (bounces included).
local function pointAt(ray, s)
    local path = ray.path
    for i = #path, 1, -1 do
        local v = path[i]
        if v.s <= s then
            local k = s - v.s
            return v.x + v.dx * k, v.y + v.dy * k, v
        end
    end
    return path[1].x, path[1].y, path[1]
end

-- How far either side of a ray it still strikes, `s` along: half the gap to
-- the next ray, so nothing slips between them.
local function tolerance(wave, s)
    return wave.tol or math.max(6, s * wave.spacing / 2)
end

-- ------------------------------------------------------------------ walls
-- The room's grid, read once a room: a cell is a wall when its collision is a
-- wall's (doors included), and everything outside the grid is wall too.
local WALL_CLASSES = {}
if GridCollisionClass then
    if GridCollisionClass.COLLISION_WALL then WALL_CLASSES[GridCollisionClass.COLLISION_WALL] = true end
    if GridCollisionClass.COLLISION_WALL_EXCEPT_PLAYER then
        WALL_CLASSES[GridCollisionClass.COLLISION_WALL_EXCEPT_PLAYER] = true
    end
end
local grid = { ready = false, width = 0, height = 0, x0 = 0, y0 = 0, walls = {} }

local function loadGrid()
    local room = grid.updateRoom or Game():GetRoom()
    local first = room:GetGridPosition(0)
    grid.width, grid.height = room:GetGridWidth(), room:GetGridHeight()
    grid.x0, grid.y0 = first.X - 20, first.Y - 20
    grid.walls = {}
    grid.ready = true
end

local function isWall(x, y)
    if not grid.ready then loadGrid() end
    local col = math.floor((x - grid.x0) / 40)
    local row = math.floor((y - grid.y0) / 40)
    if col < 0 or row < 0 or col >= grid.width or row >= grid.height then return true end
    local index = row * grid.width + col
    local wall = grid.walls[index]
    if wall == nil then
        wall = WALL_CLASSES[Game():GetRoom():GetGridCollision(index)] == true
        grid.walls[index] = wall
    end
    return wall
end

-- The last point short of the wall between a free point and a walled one,
-- and the walled point just across the boundary.
local function boundary(ax, ay, bx, by)
    for _ = 1, 6 do
        local mx, my = (ax + bx) / 2, (ay + by) / 2
        if isWall(mx, my) then bx, by = mx, my else ax, ay = mx, my end
    end
    return ax, ay, bx, by
end

-- ------------------------------------------------------------------ targets
local function hittable(entity)
    local npc = entity:ToNPC()
    if not npc or npc:IsDead() or not entity:Exists() then return false end
    if npc:HasEntityFlags(EntityFlag.FLAG_FRIENDLY) then return false end
    if not HITTABLE_CLASSES[entity.EntityCollisionClass] then return false end
    return npc:IsVulnerableEnemy() or PROPS[entity.Type] == true
end

-- The room's targets, gathered once an update for every wave.
local targets, targetsFrame = {}, -1
-- Each target's hash, place and size, read from the engine once an update:
-- a ray looks at its candidates every step, and every `entity.Position` read
-- makes a new Vector (measured 2026-12-13: at 30 waves a second the waves'
-- update was the mod's heaviest handler).
local targetHash, targetX, targetY, targetSize = {}, {}, {}, {}
local function roomTargets(frame)
    if targetsFrame == frame then return targets end
    targets, targetsFrame = {}, frame
    for _, entity in ipairs(Isaac.GetRoomEntities()) do
        if hittable(entity) then
            local n = #targets + 1
            local position = entity.Position
            targets[n] = entity
            targetHash[n], targetX[n], targetY[n], targetSize[n] = GetPtrHash(entity), position.X, position.Y,
                entity.Size
        end
    end
    return targets
end

-- ------------------------------------------------------------------ carriers
local function carrierOf(wave)
    local tear = wave.carrier and wave.carrier.Ref
    if tear and tear:Exists() then return tear:ToTear() end
    return nil
end

-- Wall flashes and strike rings, drawn for a few updates; never saved.
local sparks, rings = {}, { first = 1, count = 0 }
local function addSpark(x, y, dx, dy, frame, style)
    if #sparks >= 48 then table.remove(sparks, 1) end
    sparks[#sparks + 1] = { x = x, y = y, dx = dx, dy = dy, born = frame, style = style }
end
local function addRing(x, y, frame, style, size)
    local slot = (rings.first + rings.count - 1) % 24 + 1
    if rings.count == 24 then
        rings.first = rings.first % 24 + 1
    else
        rings.count = rings.count + 1
    end
    local ring = rings[slot] or {}
    rings[slot] = ring
    ring.x, ring.y, ring.born, ring.style, ring.size = x, y, frame, style, size or 1
end

-- Where the front's middle is (the carrier rides there).
local function frontPoint(wave)
    local rays = wave.rays
    local mid = rays[math.floor(#rays / 2) + 1]
    if mid and not mid.dead then return mid.x, mid.y end
    for _, ray in ipairs(rays) do
        if not ray.dead then return ray.x, ray.y end
    end
    return wave.ox, wave.oy
end

-- Keeps a carrier unseen, untouchable and aloft at the front's middle.
local function park(wave, tear)
    local room = grid.updateRoom or Game():GetRoom()
    local x, y = frontPoint(wave)
    tear.Position = room:GetClampedPosition(Vector(x, y), 10)
    tear.Velocity = Vector.Zero
    tear.Height = M.data.carrierHeight
    tear.FallingSpeed = 0
    tear.FallingAcceleration = 0
    tear.Visible = false
    tear.EntityCollisionClass = NO_COLLISION
    tear.GridCollisionClass = GRID_NONE
end

-- The share of the tear a strike `at` along the path deals: Technology's
-- never falls off; a boomerang's goes out at full strength and falls off
-- from where it turns back (user decision 2026-12-13); any other falls off
-- with distance.
local function shareOf(wave, at)
    if wave.flat then return M.data.flatShare end
    if wave.boomerang then
        if not wave.returning then return falloff(0, wave.reach) end
        return falloff(math.max(0, at - wave.turnAt), wave.reach)
    end
    return falloff(at, wave.reach)
end

-- One strike: the carrier hits `target` as itself with the wave's damage,
-- coming in along the ray (nx, ny) that reached it. A
-- `plain` strike is damage from the holder alone: the engine lets a tear hit
-- an enemy only once (Brimstone's later strikes through the carrier dealt
-- nothing, measured 2026-12-13), so those come without tear effects.
local function strike(wave, target, at, nx, ny, plain, frame)
    local hash = GetPtrHash(target)
    -- the same carrier cannot hit the same enemy twice: a second strike of
    -- this wave on it (for example after a wrap or a turn) is plain
    wave.carrierHit = wave.carrierHit or {}
    if wave.carrierHit[hash] then plain = true end
    local share = shareOf(wave, at) * (wave.damageMultiplier or 1)
    local amount = wave.base * share
    local tear = carrierOf(wave)
    evidence.hits = evidence.hits + 1
    if wave.multiNext then wave.multiNext[hash] = frame + wave.multi.gap end
    local record = { target = hash, at = at, share = share, amount = amount, forced = false, frame = frame }
    local position = target.Position
    addRing(position.X, position.Y, frame, wave.renderStyle)
    if PROPS[target.Type] and tear then
        -- A fireplace, TNT barrel, poop or shopkeeper stops a tear: forced into
        -- one, the carrier died there with a splash and the rest of the wave
        -- went on without tear effects (user report 2026-12-13: "fireplace에
        -- 눈물 이펙트는 왜나는거지"). It takes the tear's damage with the
        -- carrier as the source instead, and the carrier rides on.
        target:TakeDamage(amount, 0, EntityRef(tear), 0)
        evidence.propHits = (evidence.propHits or 0) + 1
    elseif plain then
        local owner = wave.owner and wave.owner.Ref
        target:TakeDamage(amount, 0, owner and EntityRef(owner) or EntityRef(nil), 0)
    elseif tear and type(tear.ForceCollide) == "function" then
        local hadPiercing = TEAR_PIERCING and tear:HasTearFlags(TEAR_PIERCING)
        local kept
        if wave.borrowed then
            -- an emitter goes back exactly as it was
            kept = { x = tear.Position.X, y = tear.Position.Y, vx = tear.Velocity.X, vy = tear.Velocity.Y,
                damage = tear.CollisionDamage }
        end
        if TEAR_PIERCING and not hadPiercing then tear:AddTearFlags(TEAR_PIERCING) end
        wave.carrierHit[hash] = true
        local laid = {}
        for _, flag in ipairs(STICKING) do
            if tear:HasTearFlags(flag) then
                laid[#laid + 1] = flag
                tear:ClearTearFlags(flag)
            end
        end
        tear.CollisionDamage = amount
        local back = target.Size + 4
        position = target.Position
        tear.Position = Vector(position.X - nx * back, position.Y - ny * back)
        tear.Velocity = Vector(nx * wave.speed, ny * wave.speed)
        striking = true
        local ok, skipped = pcall(tear.ForceCollide, tear, target, true)
        striking = false
        record.forced, record.skipped = ok, ok and skipped or nil
        if ok then
            evidence.forced = evidence.forced + 1
            if skipped then evidence.skipped = evidence.skipped + 1 end
        else
            record.error = tostring(skipped)
        end
        local still = carrierOf(wave)
        if still and TEAR_PIERCING and not hadPiercing then still:ClearTearFlags(TEAR_PIERCING) end
        if still then
            for _, flag in ipairs(laid) do still:AddTearFlags(flag) end
        end
        if still and kept then
            still.Position = Vector(kept.x, kept.y)
            still.Velocity = Vector(kept.vx, kept.vy)
            still.CollisionDamage = kept.damage
        end
        if not still then evidence.lost = evidence.lost + 1 end
    elseif tear then
        local damage = tear.CollisionDamage
        tear.CollisionDamage = amount
        wave.carrierHit[hash] = true
        target:TakeDamage(amount, 0, EntityRef(tear), 0)
        local still = carrierOf(wave)
        if still then still.CollisionDamage = damage end
        evidence.direct = (evidence.direct or 0) + 1
    else
        -- The carrier is gone (another effect removed it, or an emitter died
        -- on its own): the wave still strikes, with the holder as the source
        -- and no tear effects.
        local owner = wave.owner and wave.owner.Ref
        target:TakeDamage(amount, 0, owner and EntityRef(owner) or EntityRef(nil), 0)
        evidence.fallback = evidence.fallback + 1
    end
    -- A wave sent with `freeze` (Mjolnir's planted hammer) freezes each enemy
    -- it strikes for that many updates, tinted `freezeColor` meanwhile.
    local npc = wave.freeze and type(target.ToNPC) == "function" and target:ToNPC() or nil
    if npc and type(npc.AddFreeze) == "function" then
        local owner = wave.owner and wave.owner.Ref
        npc:AddFreeze(owner and EntityRef(owner) or EntityRef(nil), wave.freeze)
        if wave.freezeColor and type(npc.SetColor) == "function" then
            npc:SetColor(wave.freezeColor, wave.freeze, 3, false, false)
        end
        record.frozen = wave.freeze
        evidence.frozen = (evidence.frozen or 0) + 1
    end
    -- A wave sent with `onStrike` (Mjolnir's, to roll its lightning) reports
    -- each target it strikes, after the damage.
    if wave.onStrike then
        local ok, err = pcall(wave.onStrike, target)
        if not ok then record.error = tostring(err) end
    end
    local last = evidence.last
    last[#last + 1] = record
    if #last > 64 then table.remove(last, 1) end
end

-- The targets this update's stretch (r0 .. r1) could reach: no path is
-- shorter than the straight line, and without bounces nothing behind the
-- front can be reached either.
local candidates, candidateHashes = {}, {}
local candidateX, candidateY, candidateSize = {}, {}, {}
local function gatherCandidates(wave, r0, r1, frame)
    local n = 0
    local slack = tolerance(wave, r1)
    for i, target in ipairs(roomTargets(frame)) do
        local hash = targetHash[i]
        if (wave.wrap or wave.hit[hash] == nil) and (not wave.multiNext or frame >= (wave.multiNext[hash] or 0)) then
            local nearby = wave.anywhere
            if not nearby then
                local dx, dy = targetX[i] - wave.ox, targetY[i] - wave.oy
                local d2 = dx * dx + dy * dy
                local size = targetSize[i] + slack + (wave.offset or 0)
                local inner, outer = math.max(0, r0 - size - 1), r1 + size
                nearby = d2 <= outer * outer and (wave.loose or d2 >= inner * inner)
            end
            if nearby and target:Exists() and not target:IsDead() then
                n = n + 1
                candidates[n], candidateHashes[n] = target, hash
                candidateX[n], candidateY[n], candidateSize[n] = targetX[i], targetY[i], targetSize[i]
            end
        end
    end
    for k = n + 1, #candidateHashes do candidates[k], candidateHashes[k] = nil, nil end
    return n
end

-- The ray that passed each candidate closest this update strikes it, once
-- every ray has moved. Each wrap opens another pass without resetting the
-- other rays' contact history or the target's multi-hit interval. A ray's
-- piece from s0 to s1 along its path reaches a
-- target when the front has come up to the target's near edge (as a ring of
-- that radius would) and the target lies within half the gap to the next ray
-- to its side; it is struck as far away as its edge is along the path.
-- Waves always pierce monsters and non-wall obstacles; only walls stop them.
local bestDist, bestAt, bestDx, bestDy, bestPass = {}, {}, {}, {}, {}
local function strikeAlong(wave, ray, ax, ay, s0, s1, count)
    local dx, dy = ray.dx, ray.dy
    local pass = ray.wraps or 0
    for k = 1, count do
        local tx, ty = candidateX[k] - ax, candidateY[k] - ay
        local u = s0 + tx * dx + ty * dy
        local size = candidateSize[k]
        if u >= s0 - size and u <= s1 + size and (not wave.wrap or pass > (wave.hit[candidateHashes[k]] or -1)) then
            local side = math.abs(tx * dy - ty * dx)
            if side < bestDist[k] and side <= size + tolerance(wave, u) then
                bestDist[k], bestDx[k], bestDy[k], bestPass[k] = side, dx, dy, pass
                bestAt[k] = math.max(0, math.sqrt(u * u + side * side) - size)
            end
        end
    end
end

-- Grid entities (poop, TNT, fireplaces) take one tear's hit from each wave
-- that passes over their cell: the engine's own Room:DamageGrid at 1.
-- Measured 2026-12-13: it hurts what a tear hurts and leaves the rest alone
-- (`cb test wave props_probe`/`props_grid_probe`: poop, TNT and grid
-- fireplaces step as under tears; rocks, pillars, statues, locks, webs,
-- spikes and plates answer false and stay; rainbow poop, which three plain
-- tears left whole, is the one it breaks), so no list of kinds; and a tear's
-- hit there hardly follows its damage, about DamageGrid 1 whether the tear
-- dealt 3.5 or 100 (`props_scale_probe`), while DamageGrid 2 and more broke a
-- poop at once.
local SKIP_GRIDS = {}
if GridEntityType then
    for _, name in ipairs({ "GRID_DOOR", "GRID_WALL" }) do
        if GridEntityType[name] then SKIP_GRIDS[GridEntityType[name]] = true end
    end
end
local function hitGrid(wave, x, y)
    local col = math.floor((x - grid.x0) / 40)
    local row = math.floor((y - grid.y0) / 40)
    if col < 0 or row < 0 or col >= grid.width or row >= grid.height then return end
    local index = row * grid.width + col
    if wave.gridHit[index] then return end
    wave.gridHit[index] = true
    local room = grid.updateRoom or Game():GetRoom()
    local entity = room:GetGridEntity(index)
    if not entity or SKIP_GRIDS[entity:GetType()] then return end
    if room:DamageGrid(index, 1) then evidence.gridHits = evidence.gridHits + 1 end
end

-- Continuum: a ray flies through walls and wraps round the box `wrapMargin`
-- outside the room's inner corners, striking what it passes on each piece.
local function moveWrapRay(wave, ray, distance, count)
    local box = wave.box
    if not box then
        local room = Game():GetRoom()
        local tl, br, m = room:GetTopLeftPos(), room:GetBottomRightPos(), M.data.wrapMargin
        box = { x0 = tl.X - m, y0 = tl.Y - m, x1 = br.X + m, y1 = br.Y + m }
        wave.box = box
    end
    local step = M.data.step
    local left = distance
    for _ = 1, 64 do
        if left <= 1e-6 then break end
        local d = math.min(step, left)
        local nx, ny = ray.x + ray.dx * d, ray.y + ray.dy * d
        if count > 0 then strikeAlong(wave, ray, ray.x, ray.y, ray.s, ray.s + d, count) end
        ray.x, ray.y, ray.s = nx, ny, ray.s + d
        hitGrid(wave, nx, ny)
        left = left - d
        local wx, wy = nx, ny
        if wx >= box.x1 then wx = wx - (box.x1 - box.x0) elseif wx < box.x0 then wx = wx + (box.x1 - box.x0) end
        if wy >= box.y1 then wy = wy - (box.y1 - box.y0) elseif wy < box.y0 then wy = wy + (box.y1 - box.y0) end
        if wx ~= nx or wy ~= ny then
            -- The drawing needs the side of each wrap as well as its hit pass.
            if wx ~= nx then ray.wrapX = (ray.wrapX or 0) + (wx < nx and 1 or -1) end
            if wy ~= ny then ray.wrapY = (ray.wrapY or 0) + (wy < ny and 1 or -1) end
            ray.x, ray.y = wx, wy
            ray.wraps = (ray.wraps or 0) + 1
            ray.path[#ray.path + 1] = { x = wx, y = wy, s = ray.s, dx = ray.dx, dy = ray.dy,
                wrapX = ray.wrapX, wrapY = ray.wrapY }
            evidence.wrapped = evidence.wrapped + 1
        end
    end
end

-- Moves one ray `distance` on: it stops at a wall, or bounces off it when the
-- wave bounces, and strikes what it passes (always piercing monsters and obstacles).
local function moveRay(wave, ray, distance, count, frame, silent)
    if wave.wrap then return moveWrapRay(wave, ray, distance, count) end
    local step = M.data.step
    local left = distance
    for _ = 1, 64 do
        if left <= 1e-6 or ray.dead then break end
        local d = math.min(step, left)
        local nx, ny = ray.x + ray.dx * d, ray.y + ray.dy * d
        local moved, walled, wx, wy = d, false, nil, nil
        if isWall(nx, ny) then
            nx, ny, wx, wy = boundary(ray.x, ray.y, nx, ny)
            moved = math.sqrt((nx - ray.x) ^ 2 + (ny - ray.y) ^ 2)
            walled = true
        end
        if count > 0 then strikeAlong(wave, ray, ray.x, ray.y, ray.s, ray.s + moved, count) end
        ray.x, ray.y, ray.s = nx, ny, ray.s + moved
        if not silent then hitGrid(wave, nx, ny) end
        left = left - math.max(moved, walled and 0.5 or d)
        if walled and wave.diffract then
            -- the exact wall cell the ray entered
            ray.hitCol = math.floor((wx - grid.x0) / 40)
            ray.hitRow = math.floor((wy - grid.y0) / 40)
        end
        if walled then
            -- a few flashes a wave are enough to show where it meets the wall
            if not silent and (wave.sparked or 0) < 4 then
                wave.sparked = (wave.sparked or 0) + 1
                addSpark(nx, ny, ray.dx, ray.dy, frame, wave.renderStyle)
            end
            if wave.bounce then
                local bwx = isWall(nx + ray.dx * 3, ny)
                local bwy = isWall(nx, ny + ray.dy * 3)
                if bwx then ray.dx = -ray.dx end
                if bwy then ray.dy = -ray.dy end
                if not bwx and not bwy then ray.dx, ray.dy = -ray.dx, -ray.dy end
                ray.path[#ray.path + 1] = { x = nx, y = ny, s = ray.s, dx = ray.dx, dy = ray.dy }
                if not silent then evidence.bounced = evidence.bounced + 1 end
            else
                ray.dead, ray.stopS = true, ray.s
                if not silent then
                    wave.walledRays = (wave.walledRays or 0) + 1
                    evidence.walled = evidence.walled + 1
                end
            end
        end
    end
end

-- One update of a wave. Once its front is spent (at the end of its reach or
-- against the walls) the carrier goes and the trailing fronts are let finish
-- before the wave is dropped.
-- Later strikes on what a Brimstone band or a Tech X ring still touches: any ray whose
-- active band segment [s0, min(s1, ray.stopS)] touches the target hits once
-- per interval (`multi.gap`), across wraps, bounces, turns and wall stops.
local function bandTouches(wave, ray, s0, s1, tx, ty, size)
    local endS = math.min(s1, ray.stopS or s1)
    if endS <= s0 then return false end
    local path = ray.path
    local nextS = endS
    for p = #path, 1, -1 do
        local v = path[p]
        if v.s < endS then
            local segStart = math.max(s0, v.s)
            local segEnd = math.min(endS, nextS)
            if segEnd > segStart and (v.dx ~= 0 or v.dy ~= 0) then
                local len = segEnd - segStart
                local ax, ay = v.x + v.dx * (segStart - v.s), v.y + v.dy * (segStart - v.s)
                local rx, ry = tx - ax, ty - ay
                local proj = rx * v.dx + ry * v.dy
                if proj >= -size and proj <= len + size then
                    local side = math.abs(rx * v.dy - ry * v.dx)
                    local sMid = segStart + math.max(0, math.min(len, proj))
                    if side <= size + tolerance(wave, sMid) then
                        return true, math.max(0, sMid - size), v.dx, v.dy
                    end
                end
            end
        end
        nextS = v.s
        if nextS <= s0 then break end
    end
    return false
end

local function bandMulti(wave, frame)
    local multi = wave.multi
    if not multi then return false end
    local s1 = math.min(wave.r, wave.spentAt or wave.travel)
    local s0 = math.max(wave.returning and wave.turnAt or 0, wave.r - multi.band)
    if s0 >= s1 then return false end
    local rays = wave.rays
    local straight = not wave.loose and not wave.wrap
    local slack = straight and tolerance(wave, s1)
    for i, target in ipairs(roomTargets(frame)) do
        local hash = targetHash[i]
        if frame >= (wave.multiNext[hash] or 0) and target:Exists() and not target:IsDead() then
            local tx, ty, tSize = targetX[i], targetY[i], targetSize[i]
            local nearby = true
            if straight then
                -- The exact hit test allows the target's radius past both ends
                -- and the ray's tolerance on the side. Keep those corner hits.
                local dx, dy = tx - wave.ox, ty - wave.oy
                local d2 = dx * dx + dy * dy
                local inner = math.max(0, s0 - tSize)
                local endCap, side = s1 + tSize, slack + tSize
                nearby = d2 >= inner * inner - 1e-6 and d2 <= endCap * endCap + side * side + 1e-6
            end
            if nearby then
                for _, ray in ipairs(rays) do
                    local hit, at, dx, dy = bandTouches(wave, ray, s0, s1, tx, ty, tSize)
                    if hit then
                        strike(wave, target, at, dx, dy, true, frame)
                        evidence.multi = evidence.multi + 1
                        break
                    end
                end
            end
        end
    end
    return true
end

-- Lost Contact: the first enemy shot the front meets is destroyed; the wave
-- goes on but blocks no more (user decision 2026-12-13).
local function shieldOff(wave)
    for _, entity in ipairs(Isaac.FindByType(EntityType.ENTITY_PROJECTILE)) do
        if entity:Exists() and not entity:IsDead() then
            local px, py = entity.Position.X, entity.Position.Y
            for _, ray in ipairs(wave.rays) do
                if not ray.dead then
                    local dx, dy = px - ray.x, py - ray.y
                    local reach = entity.Size + tolerance(wave, ray.s) + wave.speed / 2
                    if dx * dx + dy * dy <= reach * reach then
                        entity:Die()
                        wave.shieldUsed = true
                        evidence.blocked = evidence.blocked + 1
                        addRing(px, py, Game():GetFrameCount(), wave.style, 0.6)
                        return
                    end
                end
            end
        end
    end
end

-- My Reflection: the front turns back along its own rays and gathers where
-- it began; it may strike everything once more on the way. When doubled range
-- carries the whole front into the far wall before `travel`, those wall-stopped
-- rays turn back from the wall instead of dropping the return sweep.
local function turnBack(wave, r1)
    wave.returning, wave.turnAt, wave.travel = true, r1, r1 * 2
    wave.hit, wave.walledRays = {}, 0
    local any = false
    for _, ray in ipairs(wave.rays) do
        if not ray.dead then
            ray.dx, ray.dy = -ray.dx, -ray.dy
            ray.path[#ray.path + 1] = { x = ray.x, y = ray.y, s = ray.s, dx = ray.dx, dy = ray.dy,
                wrapX = ray.wrapX, wrapY = ray.wrapY }
            any = true
        end
    end
    if not any then
        for _, ray in ipairs(wave.rays) do
            if ray.dead and not ray.wavelet and (ray.stopS or 0) > 0 then
                local stopS = ray.stopS
                ray.dead, ray.stopS, ray.s = false, nil, r1
                ray.dx, ray.dy = -ray.dx, -ray.dy
                if stopS < r1 then
                    ray.path[#ray.path + 1] = { x = ray.x, y = ray.y, s = stopS, dx = 0, dy = 0 }
                end
                ray.path[#ray.path + 1] = { x = ray.x, y = ray.y, s = r1, dx = ray.dx, dy = ray.dy }
                any = true
            end
        end
    end
    if wave.center then
        local c = wave.center
        if c.dead and any and (c.stopS or 0) > 0 then
            local stopS = c.stopS
            c.dead, c.stopS, c.s = false, nil, r1
            if stopS < r1 then
                c.path[#c.path + 1] = { x = c.x, y = c.y, s = stopS, dx = 0, dy = 0 }
            end
        end
        if not c.dead then
            c.dx, c.dy = -c.dx, -c.dy
            c.path[#c.path + 1] = { x = c.x, y = c.y, s = r1, dx = c.dx, dy = c.dy }
        end
    end
    if any then evidence.turned = evidence.turned + 1 end
    return any
end

-- Diffraction (homing tears; user decision 2026-12-13, corrected the same day:
-- "벽에 닿거나 적에 닿으면 되게하려고하는건데 걍 각이 나오면 유도처럼 회절되는거
-- 같다"). The front bends only round the edge of something that blocks part of
-- it and leaves a shadow behind: the end of a piece of wall, or an enemy's
-- body (a diffracting wave's rays stop at the bodies they meet). A flat wall
-- met at an angle has no edge and no shadow, so the wave just stops there as
-- any wave does. Once the live ray beside a stopped one has come past the
-- edge, new rays fan out from the edge itself into the shadow, up to
-- diffractSpread degrees, and join the front between the two; they do not
-- diffract again.
local function indexOf(rays, ray)
    for i = 1, #rays do if rays[i] == ray then return i end end
    return nil
end

local function wallCell(col, row)
    if col < 0 or row < 0 or col >= grid.width or row >= grid.height then return true end
    local index = row * grid.width + col
    local wall = grid.walls[index]
    if wall == nil then
        wall = WALL_CLASSES[Game():GetRoom():GetGridCollision(index)] == true
        grid.walls[index] = wall
    end
    return wall
end

-- The perpendicular from the live ray toward the stopped one's side.
local function towardDead(near, sign) return -near.dy * sign, near.dx * sign end

-- How far along the live ray a point lies (its path's last stretch).
local function alongNear(near, x, y)
    local v = near.path[#near.path]
    return v.s + (x - v.x) * near.dx + (y - v.y) * near.dy
end

-- The edge of the piece of wall a ray ran into, if it has a convex corner
-- between this ray and the live one with room behind it: walking from the hit
-- cell toward the live ray the wall must give way within 6 cells, and walking
-- along the travel (trying the live ray's dominant axis first, then its other
-- axis for diagonal approaches to an L-shaped room's inner corner) it must end
-- within 6 cells with free cells beside and behind it and room in its shadow.
-- Flat outer walls, concave corners and doorways have no shadow behind them.
local function wallEdge(dead, near, sign)
    local hc, hr = dead.hitCol, dead.hitRow
    if not hc or not wallCell(hc, hr) then return nil end
    local px, py = towardDead(near, sign)
    local lx, ly = pointAt(near, dead.stopS)
    local function tryAxis(horizontal)
        local tc, tr, sc, sr = 0, 0, 0, 0
        if horizontal then
            if math.abs(near.dx) < 0.15 then return nil end
            tc = near.dx > 0 and 1 or -1
            sr = (-py) > 0 and 1 or -1
        else
            if math.abs(near.dy) < 0.15 then return nil end
            tr = near.dy > 0 and 1 or -1
            sc = (-px) > 0 and 1 or -1
        end
        local k = 0
        while k < 6 and wallCell(hc + (k + 1) * sc, hr + (k + 1) * sr) do k = k + 1 end
        if k >= 6 then return nil end
        local ec, er = hc + k * sc, hr + k * sr
        local m = 0
        while m < 6 and wallCell(ec + (m + 1) * tc, er + (m + 1) * tr) do m = m + 1 end
        if m >= 6 then return nil end
        for j = 0, m + 1 do
            if wallCell(ec + sc + j * tc, er + sr + j * tr) then return nil end
        end
        -- and the shadow behind its end, on the stopped ray's side, must be room
        -- (an open door in a wall is a gap with nothing behind it)
        if wallCell(ec + (m + 1) * tc - sc, er + (m + 1) * tr - sr) then return nil end
        local cx, cy
        if horizontal then
            cx = grid.x0 + (ec + m * tc + (tc > 0 and 1 or 0)) * 40
            cy = grid.y0 + (er + (sr > 0 and 1 or 0)) * 40
        else
            cx = grid.x0 + (ec + (sc > 0 and 1 or 0)) * 40
            cy = grid.y0 + (er + m * tr + (tr > 0 and 1 or 0)) * 40
        end
        -- the live ray must pass the actual corner vertex on its free side
        if (cx - lx) * px + (cy - ly) * py < -4 then return nil end
        if alongNear(near, cx, cy) < dead.stopS - 40 then return nil end
        -- a little off the corner, out into the free side and behind
        local x, y = cx - px * 3 + tc * 3, cy - py * 3 + tr * 3
        if isWall(x, y) then return nil end
        return x, y
    end
    local primary = math.abs(near.dx) >= math.abs(near.dy)
    local x, y = tryAxis(primary)
    if x then return x, y end
    return tryAxis(not primary)
end

local function diffract(wave, targetCount, frame)
    local rays = wave.rays
    local n = #rays
    wave.corners = wave.corners or {}
    local corners = wave.corners
    for i = 1, n do
        local dead = rays[i]
        if dead.dead and not dead.diffracted and not dead.wavelet then
            dead.diffracted = true
            for _, side in ipairs({ -1, 1 }) do
                local j = i + side
                if wave.closed then j = (j - 1) % n + 1 end
                local near = rays[j]
                if near and j ~= i and not near.dead and not near.wavelet then
                    -- the stopped ray's side of the live one (by position, so parallel Tech X rings work too)
                    local lx, ly = pointAt(near, dead.stopS)
                    local cross = (-near.dy) * (dead.x - lx) + near.dx * (dead.y - ly)
                    if math.abs(cross) < 1e-4 then cross = near.dx * dead.dy - near.dy * dead.dx end
                    local sign = cross >= 0 and 1 or -1
                    local x, y = wallEdge(dead, near, sign)
                    if x then
                        corners[#corners + 1] = { dead = dead, near = near, sign = sign, x = x, y = y,
                            at = math.max(0, alongNear(near, x, y)) }
                    end
                end
            end
        end
    end
    if #corners == 0 then return end
    local spread, count = math.rad(M.data.diffractSpread), M.data.diffractRays
    local kept = {}
    for _, c in ipairs(corners) do
        local near = c.near
        if not near.dead then
            if near.s < c.at + 4 or #rays + count > M.data.maxRays then
                kept[#kept + 1] = c
            else
                local made = {}
                local gone = near.s - c.at
                for k = 1, count do
                    local angle = c.sign * spread * k / count
                    local cs, sn = math.cos(angle), math.sin(angle)
                    local dx, dy = near.dx * cs - near.dy * sn, near.dx * sn + near.dy * cs
                    local ray = { x = c.x, y = c.y, dx = dx, dy = dy, s = c.at, t = near.t,
                        wavelet = true, path = { { x = c.x, y = c.y, s = c.at, dx = dx, dy = dy } } }
                    if gone > 0 then moveRay(wave, ray, gone, targetCount or 0, frame or 0) end
                    made[k] = ray
                end
                local iNear, iDead = indexOf(rays, near), indexOf(rays, c.dead)
                if iNear and iDead then
                    local before = iDead < iNear
                    if wave.closed and math.abs(iDead - iNear) > 1 then before = not before end
                    -- ordered from the live ray's side to the stopped one's
                    for k = 1, count do
                        if before then
                            table.insert(rays, iNear, made[k])
                        else
                            table.insert(rays, iNear + k, made[k])
                        end
                    end
                    evidence.diffracted = evidence.diffracted + count
                    evidence.edges = (evidence.edges or 0) + 1
                end
            end
        end
    end
    wave.corners = kept
end

local function finish(wave)
    local tear = carrierOf(wave)
    if tear and not wave.borrowed then tear:Remove() end
    wave.carrierGone = true
end

-- Tractor Beam (measured 2026-12-13, `tractor_probe`): its tears sit on a beam
-- along the current aim. Carry the front sideways with the beam and keep
-- its forward progress when the player walks along it or retreats.
local function rideBeam(wave)
    local ray = wave.rays[1]
    local player = wave.owner and wave.owner.Ref and wave.owner.Ref:ToPlayer()
    if not ray or ray.dead or not player or not player:Exists() then return end
    local dx, dy = ray.dx, ray.dy
    local aim = type(player.GetShootingInput) == "function" and player:GetShootingInput() or nil
    if aim then
        local length = math.sqrt(aim.X * aim.X + aim.Y * aim.Y)
        if length > 0.01 then dx, dy = aim.X / length, aim.Y / length end
    end
    local px, py = player.Position.X, player.Position.Y
    local ahead = wave.r > 0 and ((ray.x - px) * ray.dx + (ray.y - py) * ray.dy) or 0
    local x, y = px + dx * ahead, py + dy * ahead
    local ox, oy = x - dx * wave.r, y - dy * wave.r
    if math.abs(x - ray.x) > 0.01 or math.abs(y - ray.y) > 0.01 then evidence.beamed = evidence.beamed + 1 end
    ray.path = { { x = ox, y = oy, s = 0, dx = dx, dy = dy } }
    ray.x, ray.y, ray.dx, ray.dy = x, y, dx, dy
    wave.ox, wave.oy, wave.ux, wave.uy = ox, oy, dx, dy
end

local function advance(wave, frame)
    if wave.beam and not wave.returning and not wave.spent and #wave.rays[1].path == 1 then rideBeam(wave) end
    local r0 = wave.r
    if wave.spent then
        wave.r = r0 + wave.speed
        local st = styleOf(wave.renderStyle)
        local bandActive = bandMulti(wave, frame)
        if not bandActive and not wave.carrierGone then finish(wave) end
        return bandActive or wave.r - st.ripples * st.rippleGap < wave.spentAt
    end
    local r1 = math.min(wave.travel, r0 + wave.speed)
    local count = gatherCandidates(wave, r0, r1, frame)
    for k = 1, count do bestDist[k] = math.huge end
    local alive = false
    for _, ray in ipairs(wave.rays) do
        if not ray.dead then
            moveRay(wave, ray, r1 - r0, count, frame)
            if not ray.dead then alive = true end
        end
    end
    if wave.center and not wave.center.dead then
        moveRay(wave, wave.center, r1 - r0, 0, frame, true)
    end
    if wave.diffract and alive then diffract(wave, count, frame) end
    for k = 1, count do
        if bestDist[k] < math.huge then
            wave.hit[candidateHashes[k]] = bestPass[k]
            strike(wave, candidates[k], bestAt[k], bestDx[k], bestDy[k], false, frame)
        end
    end
    if wave.shield and not wave.shieldUsed then shieldOff(wave) end
    wave.r = r1
    local bandActive = bandMulti(wave, frame)
    local tear = carrierOf(wave)
    if wave.boomerang and not wave.returning and (r1 >= wave.travel or not alive) and turnBack(wave, r1) then
        if tear and not wave.borrowed then park(wave, tear) end
        return true
    end
    if r1 >= wave.travel or not alive then
        wave.spent, wave.spentAt = true, r1
        if not bandActive then finish(wave) end
        evidence.ended = evidence.ended + 1
        evidence.spentAt = r1
        return true
    end
    if tear and not wave.borrowed then park(wave, tear) end
    return true
end

-- A new wave from (ox, oy) toward (ux, uy), `half` radians either side (pi:
-- a full ring).
local function newWave(fields, ox, oy, ux, uy, half, frame)
    local rays, spacing, closed
    if fields.ringRadius then
        -- the ring sets off with its back edge at the shooter
        ox, oy = ox + ux * fields.ringRadius, oy + uy * fields.ringRadius
        rays, spacing, closed = makeRingRays(ox, oy, ux, uy, fields.ringRadius, fields.raySpacing)
        fields.offset = fields.ringRadius
        fields.tol = math.max(6, fields.ringRadius * spacing / 2)
        -- A plain Tech X ring can tick again while its swept edge is in contact.
        fields.multi = fields.multi or { gap = M.data.brimstoneGap, band = fields.speed }
        fields.center = { x = ox, y = oy, dx = ux, dy = uy, s = 0,
            path = { { x = ox, y = oy, s = 0, dx = ux, dy = uy } } }
    else
        rays, spacing, closed = makeRays(ox, oy, ux, uy, half, fields.raySpacing)
        if half <= 0 then fields.tol = M.data.lineWidth end
    end
    fields.ox, fields.oy, fields.ux, fields.uy, fields.half = ox, oy, ux, uy, half
    fields.rays, fields.spacing, fields.closed = rays, spacing, closed
    fields.travel = fields.reach
    fields.loose = fields.bounce or fields.boomerang or fields.diffract or fields.ringRadius ~= nil
    fields.anywhere = fields.wrap
    fields.r, fields.hit, fields.gridHit, fields.born = 0, {}, {}, frame
    if fields.multi then fields.multiNext = {} end
    fields.style = fields.style or M.data.style
    fields.renderStyle = fields.style == "sonic" and not fields.ringRadius and "sonic+quiet" or fields.style
    if not fields.wrap then
        if fields.ringRadius then
            for _, ray in ipairs(rays) do
                if isWall(ray.x, ray.y) then ray.dead, ray.stopS = true, 0 end
            end
        elseif isWall(ox, oy) then
            for _, ray in ipairs(rays) do ray.dead, ray.stopS = true, 0 end
        end
    end
    waves[#waves + 1] = fields
    return fields
end

-- ------------------------------------------------------------------ sound
local warnedNoSound, lastSound, lastEmitSound = false, -100, -100
local soundGapAverage, scaleStep = nil, 3
local voiceIds, voiceNext = nil, 0

-- The sound ids to turn through: the numbered voices, or the one shared sound
-- when they are missing (sounds.xml changed without a game restart).
local function voices()
    if voiceIds then return voiceIds end
    voiceIds = {}
    local lookup = Isaac.GetSoundIdByName
    for i = 1, M.data.soundVoices do
        local id = lookup and lookup(M.data.sound .. " " .. i) or -1
        if (id or -1) >= 0 then voiceIds[#voiceIds + 1] = id end
    end
    if #voiceIds < M.data.soundVoices then
        local single = lookup and lookup(M.data.sound) or -1
        voiceIds = (single or -1) >= 0 and { single } or {}
        if not warnedNoSound then
            warnedNoSound = true
            ConchBlessing.printError("Wave: the sounds '" .. M.data.sound .. " 1.." .. M.data.soundVoices
                .. "' are missing (restart the game after sounds.xml changes)")
        end
    end
    return voiceIds
end
local KIND = { fan = { "fanVolume", 1 }, ring = { "ringVolume", 0.86 }, emit = { "emitVolume", 1.14 } }

-- A wave's sound: its pitch varies a little by `seed` (no gameplay RNG), and
-- however many waves start, one sounds every few updates at most.
local function playWave(kind, seed)
    local frame = Game():GetFrameCount()
    if frame - lastSound < M.data.soundGap then return end
    if kind == "emit" and frame - lastEmitSound < M.data.emitSoundGap then return end
    local ids = voices()
    if #ids == 0 then return end
    voiceNext = voiceNext % #ids + 1
    local soundId = ids[voiceNext]
    local how = KIND[kind] or KIND.fan
    local volume = Sound.volume(M.data[how[1]])
    if volume <= 0 then return end
    local hash = (math.floor(seed or frame) * 2654435761) % 1000
    local pitch
    if M.data.scaleWalk then
        scaleStep = math.max(1, math.min(#PENTATONIC, scaleStep + (hash < 500 and 1 or -1)))
        pitch = 2 ^ (PENTATONIC[scaleStep] / 12)
    else
        pitch = 1 + M.data.pitchSpread * (hash / 1000 * 2 - 1)
    end
    -- a running average of the gaps between wave sounds, in seconds
    local gap = math.min(2, (frame - lastSound) / 30)
    soundGapAverage = soundGapAverage and (soundGapAverage * 0.75 + gap * 0.25) or gap
    if M.data.rateRef then
        local rate = 1 / math.max(soundGapAverage, 1 / 30)
        volume = volume * math.max(M.data.minGain, math.min(1, math.sqrt(M.data.rateRef / rate)))
    end
    SFXManager():Play(soundId, volume, 0, false, how[2] * pitch)
    lastSound = frame
    if kind == "emit" then lastEmitSound = frame end
    evidence.sounds = (evidence.sounds or 0) + 1
    evidence.voices = evidence.voices or {}
    evidence.voices[soundId] = (evidence.voices[soundId] or 0) + 1
end

-- ------------------------------------------------------------------ firing
-- What a fired tear becomes, measured 2026-12-12 with `cb test wave
-- tear_origins` over 19 sources: every shot came out within 13 units of its
-- player or within 22 of one of their familiars (Incubus, Skeleton Guppy's
-- bone flies), Strawberry Milk's included; the tears that appear elsewhere
-- (Aquarius EX's spew from enemies 130+ away, Rose of the Rainmaker's rain
-- 320+ away) all come down within a second (falling acceleration 1.3, or 20
-- from 500 up), while Copernicus' ring hovers (acceleration -0.1). The
-- weapon's own trigger is no test: two Aquarius EX drops came in a frame the
-- weapon fired.
--   shot from its player or a familiar, moving   -> a fan along its flight
--   from elsewhere and landing within a second   -> a ring where it lands
--   anything else that is not moving             -> left alone (an emitter)
local TEAR_BOUNCE = TearFlags and TearFlags.TEAR_BOUNCE
local function bounces(entity)
    local tear = entity and type(entity.ToTear) == "function" and entity:ToTear() or nil
    return TEAR_BOUNCE ~= nil and tear ~= nil and tear:HasTearFlags(TEAR_BOUNCE)
end

-- The tear flags that shape a wave (user decisions 2026-12-13).
local SHAPE_FLAGS = {}
for key, name in pairs({ orbit = "TEAR_ORBIT", orbit2 = "TEAR_ORBIT_ADVANCED", tractor = "TEAR_TRACTOR_BEAM",
    wrap = "TEAR_CONTINUUM", boomerang = "TEAR_BOOMERANG", shield = "TEAR_SHIELDED", zero = "TEAR_LASER",
    homing = "TEAR_HOMING" }) do
    SHAPE_FLAGS[key] = TearFlags and TearFlags[name] or nil
end
local function hasFlag(tear, key)
    local flag = SHAPE_FLAGS[key]
    return flag ~= nil and tear ~= nil and tear:HasTearFlags(flag) or false
end

-- What the tear's flags and its owner's attack add to any wave it makes:
-- Brimstone's look and repeated strikes, Technology's look and strikes that
-- never fall off (both: the red band crackles), Continuum's wrapping, My
-- Reflection's return, Lost Contact's one block, Technology Zero's field,
-- Rubber Cement's bounces. `tech` gives Technology's whatever the holder has.
local function traitsOf(tear, player, laserVariant, tech)
    tear = tear and type(tear.ToTear) == "function" and tear:ToTear() or nil
    local w = player and (weaponsOf[GetPtrHash(player)] or nativeLaser.weapons(player)) or {}
    local brimstone = w.brimstone or BRIM_RINGS[laserVariant]
    local laser = w.laser or tech or nil
    local style = "sonic"
    if brimstone then style = style .. "+brimstone" end
    if laser then style = style .. (brimstone and "+zap" or "+laser") end
    local t = { style = style, flat = laser, wrap = hasFlag(tear, "wrap") or nil,
        boomerang = hasFlag(tear, "boomerang") or nil, shield = hasFlag(tear, "shield") or nil,
        zero = hasFlag(tear, "zero") or nil, bounce = bounces(tear) or nil, diffract = hasFlag(tear, "homing") or nil }
    if brimstone then
        t.multi = { gap = M.data.brimstoneGap, band = M.data.brimstoneBand }
        -- The engine already includes the bonus in the native laser's damage.
        if laser and laserVariant == nil then t.damageMultiplier = M.data.brimTechDamage end
    end
    return t, w
end
local function withTraits(fields, traits)
    for key, value in pairs(traits) do
        if fields[key] == nil then fields[key] = value end
    end
    return fields
end

-- Whether a tear at height h, falling fs and accelerating fa reaches the floor
-- within `within` updates.
local function landsSoon(h, fs, fa, within)
    for _ = 1, within do
        fs = fs + fa
        h = h + fs
        if h >= 0 then return true end
    end
    return false
end

-- The player's familiars this update, gathered once.
local familiarSpots, familiarFrame = {}, -1
local function nearShooter(player, x, y)
    local reach = M.data.shooterReach
    local dx, dy = player.Position.X - x, player.Position.Y - y
    if dx * dx + dy * dy <= reach * reach then return true end
    local frame = Game():GetFrameCount()
    if familiarFrame ~= frame then
        familiarSpots, familiarFrame = {}, frame
        for _, entity in ipairs(Isaac.FindByType(EntityType.ENTITY_FAMILIAR)) do
            local familiar = entity:ToFamiliar()
            if familiar and familiar.Player then
                familiarSpots[#familiarSpots + 1] = { hash = GetPtrHash(familiar.Player), x = entity.Position.X,
                    y = entity.Position.Y }
            end
        end
    end
    local own = GetPtrHash(player)
    for _, spot in ipairs(familiarSpots) do
        if spot.hash == own then
            local fx, fy = spot.x - x, spot.y - y
            if fx * fx + fy * fy <= reach * reach then return true end
        end
    end
    return false
end

-- "fan", "ring" or "placed" for a tear fired at (x, y) moving at `speed`.
local function classify(near, speed, h, fs, fa)
    local d = M.data
    if not near and landsSoon(h, fs, fa, d.landWithin) then return "ring" end
    if speed < d.minFiredSpeed then return "placed" end
    return "fan"
end

-- Tears fired this update wait for its end, so whatever made them has set
-- their height, fall and damage; until then they touch nothing.
local pending, falling = {}, {}

function M.onFireTear(_, tear)
    if ID <= 0 or not tear or makingCarrier then return end
    local spawner = tear.SpawnerEntity
    local player = spawner and spawner:ToPlayer()
    if not player or player:GetCollectibleNum(ID) <= 0 or not isActingPlayer(player) then return end
    local hammer = ConchBlessing.mjolnir
    if hammer and hammer.isFetusShot and hammer.isFetusShot(player, tear) then return end
    tear:GetData()[M.CARRIER] = true
    pending[#pending + 1] = { ref = EntityPtr(tear), owner = EntityPtr(player), x = tear.Position.X,
        y = tear.Position.Y, vx = tear.Velocity.X, vy = tear.Velocity.Y,
        entityClass = tear.EntityCollisionClass, gridClass = tear.GridCollisionClass }
    tear.EntityCollisionClass = NO_COLLISION
end

-- Only a tear that becomes a wave loses its firing sound: the wave sounds
-- instead (user rule 2026-12-13). The sound is chosen as the tear is made, so
-- it is silenced at its init (as Hemispatial Neglect does; by
-- MC_POST_FIRE_TEAR it has already been chosen, measured 2026-12-12), before
-- anyone knows what the tear will be; a tear that turns out to stay a tear
-- (one placed, one left in the room, one falling from elsewhere such as
-- Aquarius EX's spew) gets the tear sound back right away, one an update.
local MUTED = "__ConchBlessingWaveMuted"
function M.onTearInit(_, tear)
    if ID <= 0 or not tear or type(tear.SetInitSound) ~= "function" then return end
    local spawner = tear.SpawnerEntity
    local player = spawner and spawner:ToPlayer()
    if player and player:GetCollectibleNum(ID) > 0 and isActingPlayer(player)
        and SoundEffect and SoundEffect.SOUND_NULL then
        tear:SetInitSound(SoundEffect.SOUND_NULL)
        tear:GetData()[MUTED] = true
    end
end

local lastUnmute = -1
local function unmute(tear)
    local data = tear:GetData()
    if not data[MUTED] then return end
    data[MUTED] = nil
    local frame = Game():GetFrameCount()
    if frame == lastUnmute or (tonumber(tear.FrameCount) or 0) > 2 then return end
    lastUnmute = frame
    local id = SoundEffect and SoundEffect.SOUND_TEARS_FIRE
    if not id then return end
    local volume = Sound.volume(1)
    if volume > 0 then
        SFXManager():Play(id, volume)
        evidence.unmuted = evidence.unmuted + 1
    end
end

local function settlePending(frame)
    if #pending == 0 then return end
    local list = pending
    pending = {}
    for _, p in ipairs(list) do
        local tear = p.ref.Ref and p.ref.Ref:ToTear()
        local player = p.owner.Ref and p.owner.Ref:ToPlayer()
        if tear and tear:Exists() and not tear:IsDead() and player and isActingPlayer(player) then
            local vx, vy = tear.Velocity.X, tear.Velocity.Y
            local speed = math.sqrt(vx * vx + vy * vy)
            if speed < M.data.minFiredSpeed then
                vx, vy = p.vx, p.vy
                speed = math.sqrt(vx * vx + vy * vy)
            end
            local kind = classify(nearShooter(player, p.x, p.y), speed, tear.Height, tear.FallingSpeed,
                tear.FallingAcceleration)
            if kind == "fan" then
                local traits, weapons = traitsOf(tear, player)
                local fields = withTraits({ carrier = p.ref, owner = p.owner, base = tear.CollisionDamage,
                    reach = reachOf(player), speed = speedOf(player) }, traits)
                -- Orbit's tears circle the player: all round; Tractor Beam's
                -- go one way: a line; Tech X gathers the wave into a ring
                -- that travels whole
                local half = math.rad(angleOf(player)) / 2
                if hasFlag(tear, "tractor") then
                    -- gathered into one line that rides the beam, at full strength all the
                    -- way (user request 2026-12-13: Tractor Beam concentrates the wave)
                    half = 0
                    fields.beam, fields.flat = true, true
                elseif hasFlag(tear, "orbit") or hasFlag(tear, "orbit2") then
                    half = math.pi
                end
                if weapons.techX then fields.ringRadius = reachOf(player) * M.data.techXRadius end
                local wave = newWave(fields, p.x, p.y, vx / speed, vy / speed, half, frame)
                park(wave, tear)
                evidence.fired = evidence.fired + 1
                playWave("fan", tear.InitSeed)
            elseif kind == "ring" then
                unmute(tear)
                tear.GridCollisionClass = GRID_NONE
                falling[#falling + 1] = { ref = p.ref, owner = p.owner, x = p.x, y = p.y,
                    base = tear.CollisionDamage }
                evidence.falling = evidence.falling + 1
            else
                unmute(tear)
                local data = tear:GetData()
                data[M.CARRIER], data[SEEN] = nil, nil
                tear.EntityCollisionClass = p.entityClass
            end
        end
    end
end

-- A falling tear makes its ring where it lands (or where it last was, should
-- something take it first).
local function settleFalling(frame)
    if #falling == 0 then return end
    local kept = {}
    for _, f in ipairs(falling) do
        local tear = f.ref.Ref and f.ref.Ref:ToTear()
        local player = f.owner.Ref and f.owner.Ref:ToPlayer()
        if player and isActingPlayer(player) then
            local ring = withTraits({ carrier = f.ref, owner = f.owner, reach = reachOf(player) * M.data.ringReach,
                speed = speedOf(player), raySpacing = M.data.smallRingSpacing }, traitsOf(tear, player))
            if not tear or not tear:Exists() or tear:IsDead() then
                ring.carrier, ring.base = nil, f.base
                newWave(ring, f.x, f.y, 1, 0, math.pi, frame)
                evidence.rings = evidence.rings + 1
            else
                local x, y = tear.Position.X, tear.Position.Y
                local walled = isWall(x, y)
                local ahead = tear.FallingSpeed + tear.FallingAcceleration
                if walled or tear.Height + 2 * ahead >= -6 then
                    if walled then x, y = f.x, f.y end
                    ring.base = tear.CollisionDamage
                    park(newWave(ring, x, y, 1, 0, math.pi, frame), tear)
                    evidence.rings = evidence.rings + 1
                    playWave("ring", tear.InitSeed)
                else
                    f.x, f.y, f.base = x, y, tear.CollisionDamage
                    kept[#kept + 1] = f
                end
            end
        elseif tear and tear:Exists() then
            tear:Remove()
        end
    end
    falling = kept
end

-- ------------------------------------------------------------------ emitters
-- The player a tear belongs to: its spawner (or parent), followed through
-- tears made by tears; a familiar's, an effect's or an enemy's is no player's.
local function tearOwner(tear)
    local entity = tear
    for _ = 1, 4 do
        local spawner = entity.SpawnerEntity or entity.Parent
        if not spawner then return nil end
        local player = spawner:ToPlayer()
        if player then return player end
        if spawner.Type ~= EntityType.ENTITY_TEAR then return nil end
        entity = spawner
    end
    return nil
end

-- Looks once at every tear in the room it has not seen: a living holder's
-- tear that is no wave's carrier, was not split off by a strike, and is seen
-- and harmful becomes an emitter.
local function scan(frame)
    for _, entity in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do
        local data = entity:GetData()
        if not data[SEEN] then
            data[SEEN] = true
            -- a tear no shot made (spawned into the room) stays a tear: its sound comes back
            if data[MUTED] and not data[M.CARRIER] and not data[M.MADE] then unmute(entity) end
            if not data[M.CARRIER] and not data[M.MADE] and not data.cbMjolnirFetus and entity.Visible ~= false
                and (tonumber(entity.CollisionDamage) or 0) > 0 then
                local player = tearOwner(entity)
                if player and player:GetCollectibleNum(ID) > 0 and isActingPlayer(player) then
                    emitters[#emitters + 1] = { ref = EntityPtr(entity), owner = EntityPtr(player), next = frame }
                    evidence.emitters = evidence.emitters + 1
                end
            end
        end
    end
end

-- A Tech X ring a holder fires becomes a ring wave of its size, centred where
-- it is (on the player as it is let go, so a full ring also covers what stands
-- just behind) and going its way at its speed, for its damage (both grow with
-- the charge: radius 33.4 and damage 1.95 at a third, 55.9 and 3.26 full, at
-- 3.5 damage, measured 2026-12-13). A tear the player fires there carries the
-- strikes, so the ring's tear effects come along.
function nativeLaser.convert(laser, player, frame, mode)
    local speed, ux, uy = speedOf(player), 1, 0
    local radius
    if mode == "ring" then
        radius = tonumber(laser.Radius) or 0
        if radius <= 0 then radius = reachOf(player) * M.data.techXRadius end
        local vx, vy = laser.Velocity.X, laser.Velocity.Y
        local motion = math.sqrt(vx * vx + vy * vy)
        if motion > 0.01 then speed, ux, uy = motion, vx / motion, vy / motion end
    else
        local angle = tonumber(laser.AngleDegrees)
        if not angle then return false end
        ux, uy = math.cos(math.rad(angle)), math.sin(math.rad(angle))
    end
    local x, y = laser.Position.X, laser.Position.Y
    makingCarrier = true
    local velocity = radius and laser.Velocity or Vector(ux * speed, uy * speed)
    local ok, tear = pcall(player.FireTear, player, laser.Position, velocity, false, true, false)
    makingCarrier = false
    tear = ok and tear or nil
    if tear then
        local data = tear:GetData()
        data[M.CARRIER], data[SEEN] = true, true
        if not radius and laser.TearFlags then tear:AddTearFlags(laser.TearFlags) end
    end
    local traits = traitsOf(tear, player, laser.Variant)
    -- a ring that only travels needs rays only as close as its circumference
    -- asks (72 rays 5 degrees apart were 5 units apart on a 54 ring)
    local fields = withTraits({ carrier = tear and EntityPtr(tear) or nil, owner = EntityPtr(player),
        base = laser.CollisionDamage, reach = reachOf(player), speed = speed, ringRadius = radius }, traits)
    local half = math.rad(angleOf(player)) / 2
    if radius then
        local count = math.max(16, math.min(72, math.ceil(2 * math.pi * radius / M.data.ringGap)))
        fields.raySpacing = 360 / count
        -- newWave puts the ring's back edge at the point it is given
        x, y, half = x - ux * radius, y - uy * radius, 0
        evidence.techRings = evidence.techRings + 1
        evidence.ringRadius = radius
    elseif hasFlag(tear, "orbit") or hasFlag(tear, "orbit2") then
        half = math.pi
    end
    local wave = newWave(fields, x, y, ux, uy, half, frame)
    if tear then park(wave, tear) end
    laser:Remove()
    evidence.fired = evidence.fired + 1
    playWave("fan", laser.InitSeed)
    return true
end

-- Another item's attack sent out as one wave: Mjolnir's swing (docs/items/
-- mjolnir.md: "wave랑 시너지로 기본 공격시(던지는거말고) wave 발사"). A fan from
-- `position` toward `direction` at the holder's reach and shot speed, carried
-- by a tear the holder fires there, so it strikes as one of their shots would.
-- Returns whether a wave went out.
-- Sends one wave of `player`'s from `position`: a fan along `direction`, or
-- a full ring when `ring` is set. (The module is at Lua's 200-local limit, so
-- the ring is an option here rather than a helper of its own.) `opts`, for
-- another item's waves: `tech` makes it Technology's wave whatever the holder
-- has, `damage` replaces the tear's damage, and `freeze` freezes each enemy
-- it strikes for that many updates, tinted `freezeColor` (a Color) meanwhile;
-- `onStrike(target)` is called for each target it strikes, after the damage.
function M.fireFrom(player, position, direction, seed, ring, opts)
    if ID <= 0 or not player or not position or not direction then return false end
    if player:GetCollectibleNum(ID) <= 0 or not isActingPlayer(player) then return false end
    local length = math.sqrt(direction.X * direction.X + direction.Y * direction.Y)
    if length < 0.01 then return false end
    local ux, uy = direction.X / length, direction.Y / length
    local speed = speedOf(player)
    makingCarrier = true
    local ok, tear = pcall(player.FireTear, player, position, Vector(ux * speed, uy * speed), false, true, false)
    makingCarrier = false
    tear = ok and tear or nil
    if tear then
        local data = tear:GetData()
        data[M.CARRIER], data[SEEN] = true, true
    end
    opts = type(opts) == "table" and opts or {}
    local traits = traitsOf(tear, player, nil, opts.tech)
    local base = tonumber(opts.damage) or (tear and tear.CollisionDamage) or player.Damage
    local fields = withTraits({ carrier = tear and EntityPtr(tear) or nil, owner = EntityPtr(player),
        base = base, reach = reachOf(player), speed = speed, freeze = tonumber(opts.freeze),
        freezeColor = opts.freezeColor, onStrike = type(opts.onStrike) == "function" and opts.onStrike or nil }, traits)
    local half = math.rad(angleOf(player)) / 2
    if ring or hasFlag(tear, "orbit") or hasFlag(tear, "orbit2") then half = math.pi end
    local frame = Game():GetFrameCount()
    local wave = newWave(fields, position.X, position.Y, ux, uy, half, frame)
    if tear then park(wave, tear) end
    evidence.fired = evidence.fired + 1
    playWave(ring and "ring" or "fan", seed or (tear and tear.InitSeed) or frame)
    return true
end

-- A full ring of the holder's own reach from `position` (Mjolnir's planted
-- hammer, user request 2026-12-16: "망치 박히면 wave 원형으로 쏘게해줘"), with
-- fireFrom's `opts`.
function M.fireRing(player, position, seed, opts)
    return M.fireFrom(player, position, Vector(1, 0), seed, true, opts)
end

function nativeLaser.mode(laser, player)
    if not player or player:GetCollectibleNum(ID) <= 0 or not isActingPlayer(player) then return nil end
    local enhanced = canLockWeapons(player)
    if laser.SubType == RING_SUBTYPE then
        local had = enhanced and weaponsOf[GetPtrHash(player)]
        if (had and had.techX) or (not enhanced and hadWeapon(player, "WEAPON_TECH_X")) then return "ring" end
        return nil
    end
    -- Base Lua cannot change the primary weapon. Convert the player's own
    -- linear attack here and leave secondary and child lasers alone.
    if enhanced or laser.SubType ~= nativeLaser.linear or laser.IsActiveRotating then return nil end
    if laser.Parent and GetPtrHash(laser.Parent) ~= GetPtrHash(player) then return nil end
    local variant = laser.Variant
    if (BRIM_RINGS[variant] or (LaserVariant and variant == LaserVariant.BRIM_TECH))
        and hadWeapon(player, "WEAPON_BRIMSTONE") then return "beam" end
    if LaserVariant and variant == LaserVariant.THIN_RED and hadWeapon(player, "WEAPON_LASER") then return "beam" end
end

function nativeLaser.restore(entry)
    local laser = entry.ref.Ref
    if laser and laser:Exists() then laser.Visible = entry.visible end
end

function nativeLaser.track(laser, player)
    local hash = GetPtrHash(laser)
    if not nativeLaser.pending[hash] then
        nativeLaser.pending[hash] = { ref = EntityPtr(laser), owner = EntityPtr(player),
            visible = laser.Visible ~= false, blockDamage = not canLockWeapons(player) }
        laser:GetData()[SEEN] = nil
        laser.Visible = false
    end
    return nativeLaser.pending[hash]
end

local function scanLasers(frame)
    for _, entity in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do
        local data = entity:GetData()
        if not data[SEEN] then
            data[SEEN] = true
            local laser = entity:ToLaser()
            local spawner = entity.SpawnerEntity or entity.Parent
            local player = spawner and spawner:ToPlayer()
            local hash = GetPtrHash(entity)
            local entry = nativeLaser.pending[hash]
            local mode = laser and nativeLaser.mode(laser, player)
            -- Native shots are hidden on init. For an enhanced ring, also
            -- retain the existing scan path for providers without an init event.
            local newborn = laser and (tonumber(laser.FrameCount) or 2) <= 1
            if entry or (mode and (newborn or (mode == "ring" and canLockWeapons(player)))) then
                local ready = mode and (tonumber(laser.CollisionDamage) or 0) > 0
                    and (mode ~= "ring" or laser:IsCircleLaser())
                if ready and nativeLaser.convert(laser, player, frame, mode) then
                    nativeLaser.pending[hash] = nil
                elseif mode and newborn then
                    data[SEEN] = nil
                elseif entry then
                    nativeLaser.pending[hash] = nil
                    nativeLaser.restore(entry)
                end
            end
        end
    end
    for hash, entry in pairs(nativeLaser.pending) do
        if not entry.ref.Ref or not entry.ref.Ref:Exists() then nativeLaser.pending[hash] = nil end
    end
end

-- Hide the laser at init and read its finalized damage, direction and radius
-- during the update. Base lasers cannot also land a native hit in between.
function M.onLaserInit(_, laser)
    if ID <= 0 or not laser then return end
    local spawner = laser.SpawnerEntity or laser.Parent
    local player = spawner and spawner:ToPlayer()
    local mode = nativeLaser.mode(laser, player)
    if not mode then return end
    nativeLaser.track(laser, player)
    if type(laser.SetInitSound) == "function" and SoundEffect and SoundEffect.SOUND_NULL then
        laser:SetInitSound(SoundEffect.SOUND_NULL)
    end
end

function nativeLaser.onDamage(_, _, _, _, source)
    local entity = source and source.Entity
    local laser = entity and entity.Type == EntityType.ENTITY_LASER and entity:ToLaser()
    if laser then
        local entry = nativeLaser.pending[GetPtrHash(laser)]
        -- Some base laser properties are finalized after the init callback.
        if not entry and (tonumber(laser.FrameCount) or 2) <= 1 then
            local spawner = laser.SpawnerEntity or laser.Parent
            local player = spawner and spawner:ToPlayer()
            if player and not canLockWeapons(player) and nativeLaser.mode(laser, player) then
                entry = nativeLaser.track(laser, player)
            end
        end
        if entry and entry.blockDamage and entry.ref.Ref then
            local player = entry.owner.Ref and entry.owner.Ref:ToPlayer()
            if player and player:GetCollectibleNum(ID) > 0 and isActingPlayer(player) then return false end
        end
    end
end

-- The nearest target within `reach` of (x, y), centre to centre.
local function nearestTarget(x, y, reach, frame)
    local best, bestDistance = nil, reach
    for _, target in ipairs(roomTargets(frame)) do
        if target:Exists() and not target:IsDead() then
            local dx, dy = target.Position.X - x, target.Position.Y - y
            local distance = math.sqrt(dx * dx + dy * dy) - target.Size
            if distance <= bestDistance then best, bestDistance = target, distance end
        end
    end
    return best
end

-- An emitter whose time has come sends out a small ring from where it is,
-- moving or not, with or without anything to strike (user decision
-- 2026-12-13); it sounds only when a target is in the ring's reach, so a
-- room left with such tears stays quiet.
local function pulse(emitter, frame)
    local tear = emitter.ref.Ref
    local player = emitter.owner.Ref and emitter.owner.Ref:ToPlayer()
    if not tear or not tear:Exists() or tear:IsDead() then return false end
    if not player or player:GetCollectibleNum(ID) <= 0 or not isActingPlayer(player) then return false end
    if frame < emitter.next then return true end
    local reach = reachOf(player) * M.data.emitReach
    local x, y = tear.Position.X, tear.Position.Y
    newWave(withTraits({ carrier = EntityPtr(tear), owner = emitter.owner, base = tear.CollisionDamage,
        reach = reach, speed = speedOf(player), borrowed = true, raySpacing = M.data.smallRingSpacing },
        traitsOf(tear, player)), x, y, 1, 0, math.pi, frame)
    emitter.next = frame + pulseEvery(player)
    evidence.pulses = evidence.pulses + 1
    if nearestTarget(x, y, reach, frame) then playWave("emit", tear.InitSeed) end
    return true
end

-- A tear split off while a strike runs is the wave's own doing: it never emits.
function M.onSplitTear(_, tear, source)
    if not tear then return end
    if striking or (source and source:GetData()[M.CARRIER]) then
        tear:GetData()[M.MADE] = true
        evidence.made = evidence.made + 1
    end
end

-- ------------------------------------------------------------------ stats
local function lockTears(player)
    if not canLockWeapons(player) then return false end
    local had = nativeLaser.weapons(player)
    -- When weapons overlap the engine reports only the one that wins (Mom's
    -- Knife over Brimstone, Dr. Fetus over Tech X, Brimstone over Monstro's
    -- Lung), and those winners are locked away; so the items held decide what
    -- shapes the wave (user check 2026-12-13): Brimstone and Technology its
    -- look, and Ludovico, Tech X and Monstro's Lung, in that order, the
    -- weapon kept.
    local ball = type(LUDOVICO_WEAPON) == "number" and (had.ludovico or nativeLaser.holds(player, LUDOVICO_ITEM))
    local keepTechX = not ball and type(TECHX_WEAPON) == "number" and (had.techX or nativeLaser.holds(player, TECHX_ITEM))
    local keepLung = not ball and not keepTechX and type(LUNG_WEAPON) == "number"
        and (had.lung or nativeLaser.holds(player, LUNG_ITEM))
    had.techX, had.lung = keepTechX or nil, keepLung or nil
    weaponsOf[GetPtrHash(player)] = had
    local kept = (ball and LUDOVICO_WEAPON) or (keepTechX and TECHX_WEAPON) or (keepLung and LUNG_WEAPON) or TEARS_WEAPON
    for _, weapon in ipairs(OTHER_WEAPONS) do
        if weapon ~= kept then player:EnableWeaponType(weapon, false) end
    end
    if kept ~= TEARS_WEAPON then player:EnableWeaponType(TEARS_WEAPON, false) end
    player:EnableWeaponType(kept, true)
    return true
end

function M.onEvaluateCache(_, player, flag)
    if ID <= 0 or not player or player:GetCollectibleNum(ID) <= 0 then return end
    if WEAPON_CACHE and flag == WEAPON_CACHE then lockTears(player) end
end

-- The x0.4 damage, x2 tears and x2 range are StatsAPI's item multipliers,
-- kept in step with whether the player holds the item (copies do not stack).
local STAT_ROWS = { { "Damage", "damageMultiplier" }, { "Tears", "tearsMultiplier" }, { "Range", "rangeMultiplier" } }
local STAT_FLAGS = CacheFlag.CACHE_DAMAGE | CacheFlag.CACHE_FIREDELAY | CacheFlag.CACHE_RANGE | (WEAPON_CACHE or 0)
local function syncMultipliers(player, held)
    local um = ConchBlessing.stats and ConchBlessing.stats.unifiedMultipliers
    if not um or type(um.SetItemMultiplier) ~= "function" then return end
    local state = ConchBlessing.getUnifiedMultiplierState and ConchBlessing.getUnifiedMultiplierState(player, um)
    local row = state and state.itemMultipliers and state.itemMultipliers[ID]
    local changed = false
    for _, pair in ipairs(STAT_ROWS) do
        local stat = pair[1]
        local entry = row and row[stat]
        local target = held and M.data[pair[2]] or nil
        local moved = false
        if target and (not entry or entry.value ~= target) then
            um:SetItemMultiplier(player, ID, stat, target, "Wave")
            moved = true
        elseif not target and entry then
            um:RemoveItemMultiplier(player, ID, stat)
            moved = true
        end
        if moved then
            changed = true
            if um.QueueCacheUpdate then um:QueueCacheUpdate(player, stat) end
        end
    end
    if changed and um.SaveToSaveManager then um:SaveToSaveManager(player) end
end

-- A player who gains or loses the item has their stats and weapons evaluated
-- again, also after a removal the engine does not report through its cache flags.
local function syncHolder(player)
    local hash = GetPtrHash(player)
    local held = player:GetCollectibleNum(ID) > 0
    local was = holding[hash]
    if was == held and not sweep then return end
    holding[hash] = held
    syncMultipliers(player, held)
    if was ~= nil or held then
        player:AddCacheFlags(STAT_FLAGS)
        player:EvaluateItems()
    end
end

-- Technology Zero: the area between each wave and the one its owner sent
-- before it, while both still spread, is an electric field: strips between
-- matching points of the two fronts. Whatever is in it is hit every few
-- updates as by Technology Zero's laser.
local function frontPointAt(wave, q)
    local rays, n = wave.rays, #wave.rays
    -- a closed front (Orbit's ring, Tech X's) goes all the way round back to its first ray
    local index = wave.closed and (math.floor(q * n + 0.5) % n + 1)
        or math.max(1, math.min(n, math.floor(q * (n - 1) + 1.5)))
    local ray = rays[index]
    if not ray or ray.dead then return nil end
    return ray.x, ray.y, ray.wraps or 0, ray.wrapX or 0, ray.wrapY or 0
end

local function fieldEdge(older, newer, q, maxPair2, drawing)
    local ax, ay, aw, wrapX, wrapY = frontPointAt(older, q)
    local bx, by, bw, bxWrap, byWrap = frontPointAt(newer, q)
    if not ax or not bx or aw ~= bw then return false end
    if drawing and (wrapX ~= bxWrap or wrapY ~= byWrap) then return false end
    local dx, dy = ax - bx, ay - by
    if dx * dx + dy * dy > maxPair2 then return false end
    local edge = { ax, ay, bx, by, aw }
    if drawing then edge[6], edge[7] = wrapX, wrapY end
    return edge
end

-- Each edge goes from the older front to the newer one. Rendering also
-- checks the signed wrap on both axes so equally numbered passes stay apart.
local function fieldEdges(older, newer, drawing)
    local edges = {}
    if #older.rays <= 1 and #newer.rays <= 1 then
        local edge = fieldEdge(older, newer, 0, 280 * 280, drawing)
        if edge then edges[1] = edge end
        return edges, 0
    end
    local strips = (older.closed or newer.closed) and M.data.zeroStrips * 2 or M.data.zeroStrips
    local maxPair = math.min(260, math.abs(older.r - newer.r) + 140)
    local maxPair2 = maxPair * maxPair
    local maxSpan = math.max(64, (math.max(older.r, newer.r) * (older.closed and 2 * math.pi or (older.half or 1) * 2) / strips) * 2.2 + 48)
    for k = 0, strips do
        edges[k + 1] = fieldEdge(older, newer, k / strips, maxPair2, drawing)
    end
    return edges, maxSpan * maxSpan
end

local function nearSegment(px, py, ax, ay, bx, by, reach)
    local dx, dy = bx - ax, by - ay
    local length2 = dx * dx + dy * dy
    local t = length2 > 0 and math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / length2)) or 0
    local cx, cy = ax + dx * t - px, ay + dy * t - py
    return cx * cx + cy * cy <= reach * reach
end

-- Whether (px, py) lies in the quadrilateral of points, or within `reach` of its sides.
local function inQuad(px, py, quad, reach)
    local inside = false
    local j = #quad
    for i = 1, #quad do
        local xi, yi, xj, yj = quad[i][1], quad[i][2], quad[j][1], quad[j][2]
        if (yi > py) ~= (yj > py) and px < (xj - xi) * (py - yi) / (yj - yi) + xi then inside = not inside end
        j = i
    end
    if inside then return true end
    j = #quad
    for i = 1, #quad do
        if nearSegment(px, py, quad[j][1], quad[j][2], quad[i][1], quad[i][2], reach) then return true end
        j = i
    end
    return false
end

local zeroHit = {}

function zeroHit.strips(edges, maxSpan2)
    local strips = {}
    for k = 1, #edges - 1 do
        local e, f = edges[k], edges[k + 1]
        if e and f and e[5] == f[5] then
            local da = (f[1] - e[1]) ^ 2 + (f[2] - e[2]) ^ 2
            local db = (f[3] - e[3]) ^ 2 + (f[4] - e[4]) ^ 2
            if da <= maxSpan2 and db <= maxSpan2 then
                strips[#strips + 1] = { { e[1], e[2] }, { f[1], f[2] }, { f[3], f[4] }, { e[3], e[4] },
                    minX = math.min(e[1], f[1], f[3], e[3]), maxX = math.max(e[1], f[1], f[3], e[3]),
                    minY = math.min(e[2], f[2], f[4], e[4]), maxY = math.max(e[2], f[2], f[4], e[4]) }
            end
        end
    end
    return strips
end

function zeroHit.contains(strips, edge, px, py, reach)
    if edge then return nearSegment(px, py, edge[1], edge[2], edge[3], edge[4], reach + M.data.lineWidth) end
    for _, strip in ipairs(strips) do
        if px + reach >= strip.minX and px - reach <= strip.maxX and py + reach >= strip.minY and py - reach <= strip.maxY
            and inQuad(px, py, strip, reach) then return true end
    end
    return false
end

-- Where a Tech X ring wave's centre is: follows its virtual centre ray across
-- wraps, bounces and My Reflection turns.
local function ringCentre(wave, ahead)
    local r = wave.r + (ahead or 0)
    if wave.center then
        if wave.center.dead and wave.center.stopS then r = math.min(r, wave.center.stopS) end
        return pointAt(wave.center, r)
    end
    return wave.ox + wave.ux * r, wave.oy + wave.uy * r
end

-- A Tech X ring's field fills the ring itself (user request 2026-12-13):
-- whatever is inside it is hit every few updates.
local function diskField(wave, owner, frame)
    wave.field = "disk"
    if frame < (wave.zeroNext or 0) then return end
    wave.zeroNext = frame + M.data.zeroGap
    local cx, cy = ringCentre(wave)
    local amount = (tonumber(owner.Damage) or 3.5) * M.data.zeroShare
    local flags = DamageFlag and DamageFlag.DAMAGE_LASER or 0
    for _, target in ipairs(roomTargets(frame)) do
        if target:Exists() and not target:IsDead() then
            local dx, dy = target.Position.X - cx, target.Position.Y - cy
            local reach = wave.ringRadius + target.Size
            if dx * dx + dy * dy <= reach * reach then
                target:TakeDamage(amount, flags, EntityRef(owner), 0)
                evidence.zeroHits = evidence.zeroHits + 1
                evidence.zeroAmount = amount
                evidence.diskHits = evidence.diskHits + 1
            end
        end
    end
end

local function zeroFields(frame)
    local last = {}
    for _, wave in ipairs(waves) do
        wave.field = nil
        local ringOwner = wave.zero and not wave.spent and wave.ringRadius and wave.owner and wave.owner.Ref
        ringOwner = ringOwner and ringOwner:ToPlayer() or nil
        if ringOwner then
            diskField(wave, ringOwner, frame)
        elseif wave.zero and not wave.spent and wave.owner then
            -- an EntityPtr gives back a plain Entity: its player's Damage needs ToPlayer
            local owner = wave.owner.Ref
            owner = owner and owner:ToPlayer() or nil
            local key = owner and (tostring(GetPtrHash(owner)) .. (wave.closed and "C" or "F") .. (wave.borrowed and "E" or "S"))
            local before = key and last[key]
            if before and before.born ~= wave.born and math.abs(before.r - wave.r) <= 240 then
                wave.field = before
                if frame >= (wave.zeroNext or 0) then
                    wave.zeroNext = frame + M.data.zeroGap
                    local targets = roomTargets(frame)
                    if #targets > 0 then
                        local edges, maxSpan2 = fieldEdges(before, wave)
                        local edge = #edges == 1 and edges[1]
                        local strips = not edge and zeroHit.strips(edges, maxSpan2)
                        local amount = (tonumber(owner.Damage) or 3.5) * M.data.zeroShare
                        local flags = DamageFlag and DamageFlag.DAMAGE_LASER or 0
                        for _, target in ipairs(targets) do
                            if target:Exists() and not target:IsDead()
                                and zeroHit.contains(strips, edge, target.Position.X, target.Position.Y, target.Size) then
                                target:TakeDamage(amount, flags, EntityRef(owner), 0)
                                evidence.zeroHits = evidence.zeroHits + 1
                                evidence.zeroAmount = amount
                            end
                        end
                    end
                end
            end
            if key and (not before or before.born ~= wave.born) then last[key] = wave end
        end
    end
end

local function saveLoaded()
    local manager = ConchBlessing.SaveManager
    return not manager or type(manager.IsLoaded) ~= "function" or manager.IsLoaded()
end

function M.onUpdate()
    lastUpdateRender = type(Isaac.GetFrameCount) == "function" and Isaac.GetFrameCount() or 0
    local game = Game()
    local anyHolder = false
    if ID > 0 and saveLoaded() then
        for i = 0, game:GetNumPlayers() - 1 do
            local player = Isaac.GetPlayer(i)
            if player then
                syncHolder(player)
                if not anyHolder and player:GetCollectibleNum(ID) > 0 and isActingPlayer(player) then
                    anyHolder = true
                end
            end
        end
        sweep = false
    end
    local frame = game:GetFrameCount()
    if anyHolder or #waves > 0 then grid.updateRoom = game:GetRoom() end
    local timed = M.timeSections and os and os.clock
    local t0 = timed and os.clock()
    settlePending(frame)
    settleFalling(frame)
    if anyHolder then
        scan(frame)
    end
    if anyHolder or next(nativeLaser.pending) then scanLasers(frame) end
    local t1 = timed and os.clock()
    if #emitters > 0 then
        local kept = {}
        for _, emitter in ipairs(emitters) do
            if pulse(emitter, frame) then kept[#kept + 1] = emitter end
        end
        emitters = kept
    end
    if #waves == 0 then
        grid.updateRoom = nil
        return
    end
    local t2 = timed and os.clock()
    local still = {}
    for _, wave in ipairs(waves) do
        if advance(wave, frame) then still[#still + 1] = wave end
    end
    waves = still
    local t3 = timed and os.clock()
    zeroFields(frame)
    grid.updateRoom = nil
    if timed then
        local t4 = os.clock()
        local sec = evidence.sections
        sec.scan, sec.emit = sec.scan + (t1 - t0), sec.emit + (t2 - t1)
        sec.advance, sec.zero = sec.advance + (t3 - t2), sec.zero + (t4 - t3)
    end
end

-- ------------------------------------------------------------------ drawing
local pixel
local drawPos, drawScale = Vector(0, 0), Vector(1, 1)
-- this frame's way of drawing a line: `line` is Isaac.DrawLine (REPENTOGON)
-- when it exists, else nil for the 1-pixel sprite scaled and turned; `k` is
-- the pen's KColor, `kcolors` maps tinted's Colors to KColors and `colors` holds
-- tinted's Colors by brightness (one table:
-- the module's main chunk is at Lua's 200-local limit)
local ink = { stop = Vector(0, 0), line = nil, k = nil, kcolors = {}, colors = {},
    crestWrapX = {}, crestWrapY = {}, crestGain = {}, crestPositions = {}, boltOffsets = {}, ringVertices = {},
    ringSelection = {} }
local sx0, sy0, scale = 0, 0, 0.65
local zapTick = 0
local vxs, vys, wxs, wys, oks = {}, {}, {}, {}, {}
-- Smooth motion (user request 2026-12-13): the game moves a wave 30 times a
-- second and draws 60, so every other drawing places the fronts half a step
-- further along; positions keep their fractions instead of snapping to whole
-- pixels; opacity fades without steps and a crest fades in as it leaves.
local SMOOTH_PIECE = 6   -- screen pixels: longer pieces of a front are drawn as a curve
local SMOOTH_PIECES = 2  -- at most this many pieces a stretch
local BIRTH_FADE = 16    -- world units a crest takes to fade in
-- Cost (measured 2026-12-13, `cb test wave perf`): every line is one sprite
-- Render, and the engine's drawing of it costs several times what Lua spends
-- on it (with the base fire rate drawn ray by ray, three layers, three crests
-- and curves, some 2,500 lines a frame, the game could not keep its updates on
-- time). So a front is drawn in stretches as long as its curve allows: a chord
-- of length L across a circle of radius R bows sqrt-wise, L^2 / 8R, so
-- L = sqrt(4R) keeps it within half a pixel of the arc; and when a room's
-- waves would still take more than M.drawBudget lines the trailing crests'
-- outlines, the trailing crests, the outlines and the curves go, then the
-- stretches grow (`crowd`).
local MIN_STRETCH, MAX_STRETCH = 6, 48
-- However crowded, a ring keeps at least SEGMENTS.ring stretches and a fan
-- SEGMENTS.fan: with no floor a fast Tech X's rings fell to two or three
-- stretches and were drawn as flat bars (user screenshot 2026-12-13).
local SEGMENTS = { ring = 12, fan = 3 }
local crowd = 1                     -- this frame's stretch multiplier, 1 or more when crowded
local trailLayer = 1                -- 2: the trailing crests leave out their outline
local bodyOnly = false              -- the most crowded: only each crest's body

-- A crest's length on screen and the fewest stretches it may be drawn in.
local function frontLength(wave, s)
    if wave.ringRadius then return 2 * math.pi * wave.ringRadius * scale, SEGMENTS.ring end
    if wave.closed then return 2 * math.pi * s * scale, SEGMENTS.ring end
    return 2 * (wave.half or 0) * s * scale, SEGMENTS.fan
end
local function stretchFor(radius)
    return math.max(MIN_STRETCH, math.min(MAX_STRETCH, math.sqrt(4 * math.max(radius, 1))))
end
local forkBudget = 0                -- lightning forks still allowed this frame

local function pixelSprite()
    if pixel ~= nil then return pixel or nil end
    local ok, sprite = pcall(function()
        local s = Sprite()
        s:Load("gfx/effects/conch_upgrade_pixel.anm2", true)
        s:Play("Idle", true)
        return s
    end)
    pixel = ok and sprite or false
    if not ok then ConchBlessing.printError("Wave: could not load the line sprite: " .. tostring(sprite)) end
    return pixel or nil
end

-- Draw only the animated body along the front without spawning a laser.
function ink.beamSprite()
    if ink.beam == nil then
        for _, look in ipairs({
            { path = "gfx/effects/conch_wave_brimstone_wall.anm2", animation = "Wall", frames = 12, layer = 0 },
            { path = "gfx/007.001_thick red laser.anm2", animation = "LargeRedLaser", frames = 4, layer = 1 },
        }) do
            local ok, sprite = pcall(function()
                local s = Sprite()
                s:Load(look.path, true)
                if not s:IsLoaded() or type(s.RenderLayer) ~= "function" or type(s.SetFrame) ~= "function" then return nil end
                s:Play(look.animation, true)
                return s
            end)
            if ok and sprite then
                ink.beam, ink.beamLook = sprite, look
                break
            end
        end
        ink.beam = ink.beam or false
    end
    return ink.beam or nil
end

function ink.drawBeamBody(sprite, ax, ay, bx, by, width)
    local dx, dy = bx - ax, by - ay
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.01 then return end
    -- Both beam bodies use a 32 x 64 frame at 80% XScale. Their YPosition
    -- minus its YPivot is 16, a quarter of its 64-pixel tile.
    drawScale.X, drawScale.Y = width / 25.6, (length + 1) / 64
    drawPos.X, drawPos.Y = ax - dx * 0.25, ay - dy * 0.25
    sprite.Scale = drawScale
    sprite.Rotation = math.deg(math.atan(dy, dx)) - 90
    sprite:RenderLayer(ink.beamLook.layer, drawPos)
end

local function isReflectionPass()
    local room = Game():GetRoom()
    return RenderMode ~= nil and type(room.GetRenderMode) == "function"
        and room:GetRenderMode() == RenderMode.RENDER_WATER_REFLECT
end

-- Colours by brightness step, made once: drawing makes no Color a segment.
local LEVELS = 20
local function tinted(rgb, alpha, fine)
    local steps = fine and 100 or LEVELS
    local level = math.floor(math.max(0, math.min(1, alpha)) * steps + 0.5)
    if level <= 0 then return nil end
    local row = ink.colors[rgb]
    if not row then
        row = {}
        ink.colors[rgb] = row
    end
    local slot = fine and -level or level
    local color = row[slot]
    if not color then
        color = Color(rgb[1], rgb[2], rgb[3], level / steps, 0, 0, 0)
        row[slot] = color
        if KColor ~= nil then
            local ok, k = pcall(KColor, rgb[1], rgb[2], rgb[3], level / steps)
            if ok then ink.kcolors[color] = k end
        end
    end
    return color
end

-- Takes up `color` (one of tinted's) for the lines that follow.
local function pen(sprite, color)
    -- a colour with no KColor falls back to the sprite for its lines
    ink.k = ink.line and ink.kcolors[color] or nil
    if not ink.k then sprite.Color = color end
end

-- One line from (ax, ay) to (bx, by) in screen pixels, `width` thick.
local function line(sprite, ax, ay, bx, by, width)
    local dx, dy = bx - ax, by - ay
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.01 then return end
    evidence.lines = evidence.lines + 1
    local draw, k = ink.line, ink.k
    if draw and k then
        local stop = ink.stop
        drawPos.X, drawPos.Y, stop.X, stop.Y = ax, ay, bx, by
        draw(drawPos, stop, k, k, width)
        return
    end
    -- the sprite grows from its corner: start half the width to the side
    drawPos.X = ax + dy / length * (width / 2)
    drawPos.Y = ay - dx / length * (width / 2)
    drawScale.X, drawScale.Y = length + 1, width
    sprite.Scale = drawScale
    sprite.Rotation = math.deg(math.atan(dy, dx))
    sprite:Render(drawPos)
end

-- Crest k of a wave (0 the first, then the trailing ones), `s` along its
-- rays. A crest widens and dims as it travels (its energy spreads), fades out
-- toward a fan's ends, swells slowly along its length and breathes in width.
-- A steady pseudo-random number in -1..1 for (a, b): the crackle of an
-- electric crest, new every other render frame, spending no RNG.
local function jitter(a, b)
    local v = math.sin(a * 12.9898 + b * 78.233) * 43758.5453
    return (v - math.floor(v)) * 2 - 1
end

-- A jagged line from (ax, ay) to (bx, by) in `steps`, `amp` pixels off true.
local function bolt(sprite, ax, ay, bx, by, seed, amp, steps, color, width)
    local dx, dy = bx - ax, by - ay
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 1 then return end
    local nx, ny = -dy / length, dx / length
    local px, py = ax, ay
    local offsets = ink.boltOffsets
    if not offsets then offsets = {}; ink.boltOffsets = offsets end
    pen(sprite, color)
    for i = 1, steps do
        local f = i / steps
        local off = 0
        if i < steps then
            local key = seed + i
            local unit = offsets[key]
            if not unit then
                unit = jitter(key, zapTick)
                offsets[key] = unit
            end
            off = amp * unit
        end
        local qx, qy = ax + dx * f + nx * off, ay + dy * f + ny * off
        line(sprite, px, py, qx, qy, width)
        px, py = qx, qy
    end
end

-- A crest's layers: 1 the dark outline (two pixels wider than the body),
-- 2 the body, 3 the bright core. Trailing crests have no core, in their own shade.
local function passStyle(st, pass, k)
    if pass == 1 then return st.outline, 2, st.outlineAlpha end
    if pass == 3 then return st.core, 0, st.coreAlpha or st.bodyAlpha end
    return k > 0 and st.rippleBody or st.body, 0, st.bodyAlpha
end

-- Opacity in quarters, the way the game's own effects step out.
local function stepped(alpha)
    return math.ceil(math.max(0, math.min(1, alpha)) * 4) / 4
end

local function round(v) return math.floor(v + 0.5) end

-- One stretch of a front from vertex a to vertex b (indices into vxs/vys),
-- with h before and l after (or nil): a Catmull-Rom curve in up to
-- SMOOTH_PIECES pieces when curves are on, else a straight line.
local smoothRays = 0
local function stretch(sprite, h, a, b, l, width, smooth)
    local ax, ay, bx, by = vxs[a], vys[a], vxs[b], vys[b]
    local gx, gy = bx - ax, by - ay
    local pieces = smooth and math.min(SMOOTH_PIECES, math.floor(math.sqrt(gx * gx + gy * gy) / SMOOTH_PIECE)) or 1
    if pieces <= 1 then return line(sprite, ax, ay, bx, by, width) end
    local p0x, p0y, p3x, p3y
    if h then p0x, p0y = vxs[h], vys[h] else p0x, p0y = 2 * ax - bx, 2 * ay - by end
    if l then p3x, p3y = vxs[l], vys[l] else p3x, p3y = 2 * bx - ax, 2 * by - ay end
    local px, py = ax, ay
    for piece = 1, pieces do
        local t = piece / pieces
        local t2, t3 = t * t, t * t * t
        local qx = 0.5 * (2 * ax + (bx - p0x) * t + (2 * p0x - 5 * ax + 4 * bx - p3x) * t2
            + (3 * ax - p0x - 3 * bx + p3x) * t3)
        local qy = 0.5 * (2 * ay + (by - p0y) * t + (2 * p0y - 5 * ay + 4 * by - p3y) * t2
            + (3 * ay - p0y - 3 * by + p3y) * t3)
        line(sprite, px, py, qx, qy, width)
        px, py = qx, qy
    end
end

-- The stretches of a crest: vertex pairs at least minLength pixels apart,
-- breaking where a ray has stopped or two rays have parted (a gap of more
-- than maxGap); stA/stB hold them, the count is returned.
local stA, stB = {}, {}
local function buildStretches(n, closed, maxGap, minLength, wrapping)
    local count, from = 0, nil
    local min2 = minLength * minLength
    local edges = closed and n or n - 1
    for e = 1, edges do
        local i, j = e, e % n + 1
        local linked = oks[i] and oks[j]
            and (not wrapping or (ink.crestWrapX[i] == ink.crestWrapX[j] and ink.crestWrapY[i] == ink.crestWrapY[j]))
        if linked then
            local gx, gy = wxs[j] - wxs[i], wys[j] - wys[i]
            linked = gx * gx + gy * gy <= maxGap
        end
        if linked then
            from = from or i
            local dx, dy = vxs[j] - vxs[from], vys[j] - vys[from]
            if dx * dx + dy * dy >= min2 or e == edges then
                count = count + 1
                stA[count], stB[count] = from, j
                from = j
            end
        else
            if from and from ~= i then
                count = count + 1
                stA[count], stB[count] = from, i
            end
            from = nil
        end
    end
    return count
end

-- A crest uses its own distance along the path; render interpolation may
-- cross the boundary before the next update records that wrap.
function ink.wrapCrest(x, y, segment, box)
    local width, height = box.x1 - box.x0, box.y1 - box.y0
    local dx, dy = math.floor((x - box.x0) / width), math.floor((y - box.y0) / height)
    return x - dx * width, y - dy * height, (segment.wrapX or 0) + dx, (segment.wrapY or 0) + dy
end

local function drawFront(sprite, wave, st, k, layers, phase, lead, crestCells, id, simple)
    local head = wave.r + (lead or 0) * wave.speed
    local s = math.min(head, wave.travel) - k * st.rippleGap
    local beam, beamWidth
    if st.beamWall and scale > 0 then
        beam = ink.beamSprite()
        if beam then
            if k > 0 then return end
            local start = math.max(wave.returning and wave.turnAt or 0, head - M.data.brimstoneBand)
            local stop = math.min(head, wave.spentAt or wave.travel)
            if start >= stop then return end
            s, beamWidth = (start + stop) / 2, (stop - start) * scale
        end
    end
    if s <= 0 or s > wave.travel or (wave.spent and s > wave.spentAt) then return end
    local x01 = s / wave.travel
    local bright = math.min(1, (1 - x01) / math.max(0.01, 1 - st.solid)) * st.rippleFade ^ k
        * math.min(1, s / BIRTH_FADE)
    if st.flicker > 0 then bright = bright * (1 - st.flicker * 0.5 + st.flicker * 0.5 * jitter(k + 3, zapTick)) end
    if bright <= 0.01 then return end
    if beam then
        ink.beamWhite = ink.beamWhite or { 1, 1, 1 }
        local color = tinted(ink.beamWhite, bright)
        if not color then return end
        beam.Color = color
        beam:SetFrame(ink.beamLook.animation, zapTick % ink.beamLook.frames)
    end
    local rays, n = wave.rays, #wave.rays
    local wrapBox = wave.wrap and wave.box
    local grow = (1 + st.spread * x01) * (1 + st.breathe * math.sin(phase * 1.7 + k))
        * (1 + st.pulse * math.sin(Isaac.GetFrameCount() * st.pulseSpeed + k))
    local bodyW = math.max(1, round(st.bodyWidth * grow * (k > 0 and 0.6 or 1)))
    local coreW = math.max(1, math.min(bodyW - 1, round(st.coreWidth * (bodyW / st.bodyWidth))))
    if n == 1 then
        -- a line wave (Tractor Beam): a short crest across its one ray
        local ray = rays[1]
        if ray.dead and s > ray.stopS then return end
        local x, y, segment = pointAt(ray, s)
        if wrapBox then x, y = ink.wrapCrest(x, y, segment, wrapBox) end
        local half = (8 + 6 * (1 - x01)) * scale
        local px, py = sx0 + x * scale, sy0 + y * scale
        if beam then
            ink.drawBeamBody(beam, px - ray.dy * half, py + ray.dx * half,
                px + ray.dy * half, py - ray.dx * half, beamWidth)
            return
        end
        for pass = simple and 2 or layers, simple and 2 or 3 do
            if not (k > 0 and pass == 3) then
                local tint, pad, alpha = passStyle(st, pass, k)
                local color = tinted(tint, alpha * bright)
                if color then
                    pen(sprite, color)
                    local w = pass == 3 and coreW or bodyW + pad
                    local h = half + pad / 2
                    line(sprite, px - ray.dy * h, py + ray.dx * h, px + ray.dy * h, py - ray.dx * h, w)
                end
            end
        end
        return
    end
    local closed = wave.closed
    local cycles = (closed and 4 or 1) * st.wobbleCycles * 2 * math.pi
    local screenScale = math.max(scale, 0.01)
    local swell = k == 0 and st.wobble * (1 - x01) / screenScale or 0
    local zap = st.zap / screenScale
    local projected = k == 0 and ink.crestPositions[id]
    if projected and (projected.pass ~= ink.crestPass or projected.distance ~= s) then projected = nil end
    for i = 1, n do
        local ray = rays[i]
        if ray.dead and s > ray.stopS then
            oks[i] = false
        else
            local x, y, segment
            if projected then
                x, y = projected.x[i], projected.y[i]
                ink.crestWrapX[i], ink.crestWrapY[i] = projected.wrapX[i], projected.wrapY[i]
            else
                x, y, segment = pointAt(ray, s)
                if wrapBox then x, y, ink.crestWrapX[i], ink.crestWrapY[i] = ink.wrapCrest(x, y, segment, wrapBox) end
            end
            local w = swell ~= 0 and swell * math.sin(phase + cycles * i / n) or 0
            if zap > 0 then w = w + zap * jitter(i + k * 31, zapTick) end
            wxs[i], wys[i] = x, y
            vxs[i], vys[i] = sx0 + (x + ray.dx * w) * scale, sy0 + (y + ray.dy * w) * scale
            oks[i] = true
        end
    end
    local maxGap = (wave.ringRadius or s) * wave.spacing * 3 + 14
    maxGap = maxGap * maxGap
    local smooth = n <= smoothRays
    local length, fewest = frontLength(wave, s)
    -- rays come at whole gaps: at most this many gaps a stretch keeps `fewest`
    local edges = closed and n or n - 1
    -- (0.85: a chord is a little shorter than its arc, and the crest swells)
    local most = length / edges * math.max(1, math.floor(edges / fewest)) * 0.85
    local minLength = math.max(2, math.min(stretchFor((wave.ringRadius or s) * scale) * crowd, most))
    local count = buildStretches(n, closed, maxGap, minLength, wrapBox)
    local dimWrapped = crestCells and wrapBox and wave.zero and not beam
    if dimWrapped then
        for q = 1, count do
            local a, b = stA[q], stB[q]
            local gain = 1
            if ink.crestWrapX[a] ~= 0 or ink.crestWrapY[a] ~= 0 then
                local density, rank = ink.overlapAt(crestCells, id, wxs[a], wys[a], wxs[b], wys[b])
                if density > 2 and rank > 2 then gain = math.max(0.065, 0.6 / (density - 2)) end
            end
            ink.crestGain[q] = gain
        end
    end
    if beam then
        for q = 1, count do
            local a, b = stA[q], stB[q]
            local t = (rays[a].t + rays[b].t) / 2
            local width = beamWidth * (0.6 + 0.4 * (1 - t * t))
            ink.drawBeamBody(beam, vxs[a], vys[a], vxs[b], vys[b], width)
        end
    end
    local firstPass = beam and 4 or ((bodyOnly or simple) and 2 or (k > 0 and math.max(layers, trailLayer) or layers))
    local lastPass = (bodyOnly or simple) and 2 or 3
    for pass = firstPass, lastPass do
        if not (k > 0 and pass == 3) then
            local tint, pad, alpha = passStyle(st, pass, k)
            local color = tinted(tint, alpha * bright)
            if color then
                pen(sprite, color)
                local active = color
                for q = 1, count do
                    local a, b = stA[q], stB[q]
                    local tm = (rays[a].t + rays[b].t) / 2
                    local body = st.taper + (1 - st.taper) * (1 - tm * tm)
                    local w = pass == 3 and math.max(1, round(coreW * body))
                        or math.max(1, round(bodyW * body)) + pad
                    local h = q > 1 and stB[q - 1] == a and stA[q - 1] or nil
                    local l = q < count and stA[q + 1] == b and stB[q + 1] or nil
                    local shade = color
                    if dimWrapped and ink.crestGain[q] < 1 then
                        shade = tinted(tint, alpha * bright * ink.crestGain[q], true)
                    end
                    if shade then
                        if shade ~= active then
                            pen(sprite, shade)
                            active = shade
                        end
                        stretch(sprite, h, a, b, l, w, smooth)
                    end
                end
                -- Brimstone's swirl: dark streaks slanting across the band, running along it
                if pass == 2 and k == 0 and not simple and st.swirl > 0 then
                    local streak = tinted(st.swirlColor, st.bodyAlpha * bright)
                    local shift = math.floor(Isaac.GetFrameCount() * st.swirlSpeed)
                    pen(sprite, streak or color)
                    for i = 1, closed and n or n - 1 do
                        local j = i % n + 1
                        if streak and (i + shift) % st.swirl == 0 and oks[i] and oks[j] then
                            local mx, my = (vxs[i] + vxs[j]) / 2, (vys[i] + vys[j]) / 2
                            local tx, ty = vxs[j] - vxs[i], vys[j] - vys[i]
                            local tl = math.sqrt(tx * tx + ty * ty)
                            if tl > 0 then
                                tx, ty = tx / tl, ty / tl
                                local half = bodyW * 0.45
                                local nx, ny = rays[i].dx, rays[i].dy
                                line(sprite, mx - nx * half - tx * 2, my - ny * half - ty * 2,
                                    mx + nx * half + tx * 2, my + ny * half + ty * 2, 2)
                            end
                        end
                    end
                end
            end
        end
    end
    -- forks of lightning thrown off the leading crest, forward or back
    if k == 0 and not simple and st.forks > 0 and forkBudget > 0 then
        local core, edge = tinted(st.core, bright), tinted(st.outline, st.outlineAlpha * bright)
        for i = 1, n do
            if forkBudget > 0 and oks[i] and jitter(i * 3.7, zapTick) > 1 - 2 * st.forks then
                forkBudget = forkBudget - 1
                local ray = rays[i]
                local turn = jitter(i * 5.1, zapTick) * 0.9
                local back = jitter(i * 2.3, zapTick) > 0.3 and -1 or 1
                local c, sn = math.cos(turn), math.sin(turn)
                local dx, dy = (ray.dx * c - ray.dy * sn) * back, (ray.dx * sn + ray.dy * c) * back
                local length = st.forkLength * (0.6 + 0.4 * jitter(i * 7.9, zapTick))
                local bx, by = round(vxs[i] + dx * length), round(vys[i] + dy * length)
                if edge then bolt(sprite, vxs[i], vys[i], bx, by, i * 11, 3, 3, edge, 3) end
                if core then bolt(sprite, vxs[i], vys[i], bx, by, i * 11, 3, 3, core, 1) end
            end
        end
    end
end

-- Technology Zero's drawn bands and disks share a room-space overlap map.
-- Count each field once per cell so a single field keeps its usual appearance.
local zeroInk = {
    cell = 64,
    strokes = {},
    band = { fill = 10, amp = 4, steps = 4, edge = 3, core = 1 },
    link = { amp = 6, steps = 6, edge = 4, core = 2 },
    disk = { amp = 5, steps = 7, edge = 3, core = 1 },
    diskFill = { fill = 8 },
}

function ink.markCoverage(cells, id, ax, ay, bx, by, length)
    local dx, dy = bx - ax, by - ay
    local size = zeroInk.cell
    local pieces = math.max(1, math.ceil(length / (size / 2)))
    for j = 0, pieces do
        local x = math.floor((ax + dx * j / pieces) / size)
        local y = math.floor((ay + dy * j / pieces) / size)
        local row = cells[y]
        if not row then row = {}; cells[y] = row end
        local cell = row[x]
        if not cell then
            row[x] = { count = 1, newest = id, last = id }
        elseif cell.last ~= id then
            cell.count, cell.last = cell.count + 1, id
            if cell.count == 2 then cell.second = id end
            if cell.count == 3 then cell.third = id end
        end
    end
end

function zeroInk.add(scene, id, ax, ay, bx, by, form, seed, primary, steps)
    local length = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
    if length < 0.01 then return end
    scene.count = scene.count + 1
    local stroke = zeroInk.strokes[scene.count] or {}
    zeroInk.strokes[scene.count] = stroke
    stroke.ax, stroke.ay, stroke.bx, stroke.by = ax, ay, bx, by
    stroke.length, stroke.form, stroke.seed = length, form, seed
    stroke.primary, stroke.steps = primary, steps or form.steps
    ink.markCoverage(scene.cells, id, ax, ay, bx, by, length)
end

-- Once a ring has wrapped, some visible arcs can have no adjacent electric
-- band. Count those arcs directly so they do not cover the recent currents.
function ink.wrappedCrestCoverage(lead)
    local cells
    ink.crestPass = (ink.crestPass or 0) + 1
    for i = #waves, 1, -1 do
        local wave = waves[i]
        local rays, box = wave.rays, wave.wrap and wave.box
        if wave.zero and box and #rays > 1 then
            local distance = math.min(wave.r + lead * wave.speed, wave.spentAt or wave.travel)
            local projected = ink.crestPositions[i] or { x = {}, y = {}, wrapX = {}, wrapY = {} }
            ink.crestPositions[i] = projected
            projected.pass, projected.distance = ink.crestPass, distance
            local ax, ay, wrapX, wrapY
            for j = 1, #rays + (wave.closed and 1 or 0) do
                local index = (j - 1) % #rays + 1
                local ray = rays[index]
                if not ray.dead or distance <= ray.stopS then
                    local x, y, segment = pointAt(ray, distance)
                    local bx, by, nextX, nextY = ink.wrapCrest(x, y, segment, box)
                    projected.x[index], projected.y[index] = bx, by
                    projected.wrapX[index], projected.wrapY[index] = nextX, nextY
                    if ax and wrapX == nextX and wrapY == nextY and (wrapX ~= 0 or wrapY ~= 0) then
                        cells = cells or {}
                        local length = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
                        ink.markCoverage(cells, i, ax, ay, bx, by, length)
                    end
                    ax, ay, wrapX, wrapY = bx, by, nextX, nextY
                else
                    ax = nil
                end
            end
        end
    end
    return cells
end

-- A Tech X ring's own field uses the same local visibility rules as the bands.
function zeroInk.addDisk(scene, id, wave, lead)
    local cx, cy = ringCentre(wave, (lead or 0) * wave.speed)
    local radius = wave.ringRadius
    if radius * scale < 2 then return end
    local rows = math.max(1, math.floor(radius * scale / 8))
    for k = -rows, rows do
        local y = k * radius / (rows + 1)
        local half = math.sqrt(math.max(0, radius * radius - y * y))
        zeroInk.add(scene, id, cx - half, cy + y, cx + half, cy + y, zeroInk.diskFill)
    end
    local turn = zapTick * 0.37 + wave.born
    for k = 0, 3 do
        local a = turn + k * math.pi / 4
        local dx, dy = math.cos(a) * radius, math.sin(a) * radius
        zeroInk.add(scene, id, cx - dx, cy - dy, cx + dx, cy + dy, zeroInk.disk, wave.born + k * 11, k == 0)
    end
end

function zeroInk.addBand(scene, id, wave)
    local edges, maxSpan2 = fieldEdges(wave.field, wave, true)
    if #edges == 1 then
        local e = edges[1]
        local length = math.sqrt((e[1] - e[3]) ^ 2 + (e[2] - e[4]) ^ 2)
        local steps = math.max(2, math.min(6, math.floor(length * scale / 16)))
        zeroInk.add(scene, id, e[3], e[4], e[1], e[2], zeroInk.link, 7, true, steps)
        return
    end
    for k = 1, #edges - 1 do
        local e, f = edges[k], edges[k + 1]
        if e and f and e[5] == f[5] and e[6] == f[6] and e[7] == f[7] then
            local da = (f[1] - e[1]) ^ 2 + (f[2] - e[2]) ^ 2
            local db = (f[3] - e[3]) ^ 2 + (f[4] - e[4]) ^ 2
            if da <= maxSpan2 and db <= maxSpan2 then
                for t = 0.25, 0.75, 0.25 do
                    local ax, ay = e[3] + (e[1] - e[3]) * t, e[4] + (e[2] - e[4]) * t
                    local bx, by = f[3] + (f[1] - f[3]) * t, f[4] + (f[2] - f[4]) * t
                    zeroInk.add(scene, id, ax, ay, bx, by, zeroInk.band, k * 13 + t * 100, t == 0.5)
                end
            end
        end
    end
    for k = 1, #edges, 2 do
        local e = edges[k]
        if e then zeroInk.add(scene, id, e[3], e[4], e[1], e[2], zeroInk.link, k * 7, false) end
    end
end

function ink.overlapAt(cells, id, ax, ay, bx, by)
    local size = zeroInk.cell
    local density, rank = 0, 1
    for t = 0.25, 0.75, 0.25 do
        local y = math.floor((ay + (by - ay) * t) / size)
        local row = cells[y]
        local x = math.floor((ax + (bx - ax) * t) / size)
        local cell = row and row[x]
        if cell then
            local here = cell.newest == id and 1 or (cell.second == id and 2 or (cell.third == id and 3 or 4))
            if cell.count > density then
                density, rank = cell.count, here
            elseif cell.count == density then
                rank = math.max(rank, here)
            end
        end
    end
    return density, rank
end

function zeroInk.paint(sprite, stroke, cells, id, st, flick, busy)
    -- Leave room for lightning jitter and the fill's thickness. A stroke
    -- entering the view still uses its whole path and keeps its overlap.
    if ink.viewLeft and ((stroke.ax < ink.viewLeft and stroke.bx < ink.viewLeft)
        or (stroke.ax > ink.viewRight and stroke.bx > ink.viewRight)
        or (stroke.ay < ink.viewTop and stroke.by < ink.viewTop)
        or (stroke.ay > ink.viewBottom and stroke.by > ink.viewBottom)) then return end
    local density, rank = ink.overlapAt(cells, id, stroke.ax, stroke.ay, stroke.bx, stroke.by)
    local traceOnly = busy and density >= 6 and rank > 3
    if traceOnly and not stroke.primary then return end
    local form = stroke.form
    local fillAlpha, coreGain, edgeGain = 0.1, 1, 1
    local steps = stroke.steps
    if density > 2 then
        local excess = density - 2
        fillAlpha = rank <= 2 and math.max(0, 0.1 - 0.035 * excess) or 0
        if stroke.primary then
            coreGain = rank == 1 and 1 or (rank == 2 and 0.8 or math.max(0.015, 0.4 / excess))
            edgeGain = rank <= 2 and 0.55 or 0
            if rank > 2 then steps = 2 end
        else
            coreGain = rank <= 2 and (form == zeroInk.link and 0.28 / excess or 0.25 / excess) or 0
            edgeGain = 0
        end
    end
    if form == zeroInk.band and stroke.length > 95 then
        fillAlpha = fillAlpha * math.max(0, (170 - stroke.length) / 75)
    end
    local fill = form.fill and tinted(st.arc, fillAlpha)
    local edge = form.edge and tinted(st.arcOutline, 0.5 * flick * edgeGain)
    local core = form.core and tinted(st.arc, 0.85 * flick * coreGain, density > 2)
    if not fill and not edge and not core then return end
    local ax, ay = sx0 + stroke.ax * scale, sy0 + stroke.ay * scale
    local bx, by = sx0 + stroke.bx * scale, sy0 + stroke.by * scale
    if fill then
        pen(sprite, fill)
        line(sprite, ax, ay, bx, by, form.fill)
    end
    if edge then bolt(sprite, ax, ay, bx, by, stroke.seed, form.amp, steps, edge, form.edge) end
    if core then
        if traceOnly then
            pen(sprite, core)
            line(sprite, ax, ay, bx, by, 1)
        else
            bolt(sprite, ax, ay, bx, by, stroke.seed, form.amp, steps, core, form.core)
        end
    end
end

function zeroInk.render(sprite, lead, frame, busy)
    local scene = zeroInk.scene
    -- Fields between two wave fronts use update positions. Only Tech X disks
    -- interpolate and rotate, so their layout also depends on the render phase.
    if zeroInk.waves ~= waves or zeroInk.frame ~= frame or zeroInk.scale ~= scale
        or (scene and scene.disks and (scene.lead ~= lead or scene.zapTick ~= zapTick)) then
        scene = nil
        for i = #waves, 1, -1 do
            local wave = waves[i]
            if wave.field then
                scene = scene or { count = 0, cells = {}, first = {}, last = {}, lead = lead, zapTick = zapTick }
                scene.first[i] = scene.count + 1
                if wave.field == "disk" then
                    scene.disks = true
                    zeroInk.addDisk(scene, i, wave, lead)
                else
                    zeroInk.addBand(scene, i, wave)
                end
                scene.last[i] = scene.count
            end
        end
        zeroInk.scene, zeroInk.waves, zeroInk.frame, zeroInk.scale = scene, waves, frame, scale
    end
    if not scene then return end
    ink.viewLeft = nil
    local inTransition = RoomTransition and type(RoomTransition.GetTransitionMode) == "function"
        and RoomTransition.GetTransitionMode() ~= 0
    if not inTransition and scale > 0
        and type(Isaac.GetScreenWidth) == "function" and type(Isaac.GetScreenHeight) == "function" then
        local width, height = Isaac.GetScreenWidth(), Isaac.GetScreenHeight()
        if type(width) == "number" and type(height) == "number" and width > 0 and height > 0 then
            ink.viewLeft, ink.viewRight = (-24 - sx0) / scale, (width + 24 - sx0) / scale
            ink.viewTop, ink.viewBottom = (-24 - sy0) / scale, (height + 24 - sy0) / scale
        end
    end
    for i, wave in ipairs(waves) do
        if scene.first[i] then
            local st = styleOf(wave.renderStyle)
            local flick = stepped(0.75 + 0.25 * jitter(wave.born, zapTick))
            for j = scene.first[i], scene.last[i] do
                zeroInk.paint(sprite, zeroInk.strokes[j], scene.cells, i, st, flick, busy)
            end
        end
    end
end

local function drawSparks(sprite, frame)
    local kept = {}
    for _, spark in ipairs(sparks) do
        local st = styleOf(spark.style)
        local age = frame - spark.born
        if age <= st.sparkFrames then
            kept[#kept + 1] = spark
            local f = 1 - age / st.sparkFrames
            local edge, color = tinted(st.outline, st.outlineAlpha * stepped(f)), tinted(st.flash, stepped(f))
            local px, py = round(sx0 + spark.x * scale), round(sy0 + spark.y * scale)
            local half = round(st.sparkLength * (0.35 + 0.65 * f) / 2)
            if edge then
                pen(sprite, edge)
                line(sprite, px + spark.dy * (half + 1), py - spark.dx * (half + 1), px - spark.dy * (half + 1),
                    py + spark.dx * (half + 1), 4)
            end
            if color then
                pen(sprite, color)
                line(sprite, px + spark.dy * half, py - spark.dx * half, px - spark.dy * half, py + spark.dx * half, 2)
            end
        end
    end
    sparks = kept
end

-- Strike rings were most of the lines a frame (24 each, some 16 at once at the
-- base fire rate), so a ring takes as many sides as its size needs (about 5
-- pixels each, 6 to 12), only the newest RING_DRAWN are drawn, and with more
-- than RING_RIMMED at once they leave out their dark rim.
local RING_DRAWN, RING_RIMMED = 12, 6
local function drawRings(sprite, frame, busy)
    local kept = 0
    for offset = 0, rings.count - 1 do
        local slot = (rings.first + offset - 1) % 24 + 1
        local ring = rings[slot]
        if frame - ring.born <= styleOf(ring.style).ringFrames then
            local save = (rings.first + kept - 1) % 24 + 1
            if save ~= slot then rings[slot], rings[save] = rings[save], ring end
            kept = kept + 1
        end
    end
    rings.count = kept
    local selected = ink.ringSelection
    local count = math.min(kept, RING_DRAWN)
    if busy then
        count = 0
        local limit = #waves >= 48 and 5 or 8
        for offset = kept - 1, 0, -1 do
            local ring = rings[(rings.first + offset - 1) % 24 + 1]
            local separate = true
            for i = 1, count do
                local dx, dy = ring.x - selected[i].x, ring.y - selected[i].y
                if dx * dx + dy * dy < 24 * 24 then
                    separate = false
                    break
                end
            end
            if separate then
                count = count + 1
                selected[count] = ring
                if count >= limit then break end
            end
        end
    end
    local rimmed = kept <= RING_RIMMED
    for i = count, 1, -1 do
        local ring = busy and selected[i] or rings[(rings.first + kept - i - 1) % 24 + 1]
        local st = styleOf(ring.style)
        local age = frame - ring.born
        do
            local f = age / st.ringFrames
            local alpha = stepped(1 - f)
            local px, py = round(sx0 + ring.x * scale), round(sy0 + ring.y * scale)
            local radius = round(st.ringRadius * ring.size * (0.3 + 0.7 * f))
            local sides = math.max(6, math.min(12, math.floor(2 * math.pi * radius / 5)))
            local vertices = ink.ringVertices[sides]
            if not vertices then
                vertices = {}
                for step = 1, sides do
                    local angle = step / sides * 2 * math.pi
                    vertices[step] = { math.cos(angle), math.sin(angle) }
                end
                ink.ringVertices[sides] = vertices
            end
            -- a burst ring like a tear's splash: dark rim, body, then gone
            for pass = rimmed and 1 or 2, 2 do
                local color = pass == 1 and tinted(st.outline, st.outlineAlpha * alpha) or tinted(st.body, st.bodyAlpha * alpha)
                if color then
                    pen(sprite, color)
                    local ax, ay = px + radius, py
                    for _, v in ipairs(vertices) do
                        local bx, by = round(px + v[1] * radius), round(py + v[2] * radius)
                        line(sprite, ax, ay, bx, by, pass == 1 and 4 or 2)
                        ax, ay = bx, by
                    end
                end
            end
        end
    end
end

function M.onRender()
    if #waves == 0 then zeroInk.scene, zeroInk.waves = nil, nil end
    if (#waves == 0 and #sparks == 0 and rings.count == 0) or isReflectionPass() then return end
    local sprite = pixelSprite()
    if not sprite then return end
    local a = Isaac.WorldToScreen(Vector(0, 0))
    local b = Isaac.WorldToScreen(Vector(40, 0))
    sx0, sy0, scale = a.X, a.Y, (b.X - a.X) / 40
    local frame = Game():GetFrameCount()
    ink.line = M.useDrawLine and type(Isaac.DrawLine) == "function" and KColor ~= nil and Isaac.DrawLine or nil
    if ink.line and not ink.tried then
        -- the first time, draw one dot to prove the call works; on an error
        -- the waves keep the 1-pixel sprite for the rest of the session
        ink.tried = true
        local ok, err = pcall(function()
            local v = Vector(-100, -100)
            local k = KColor(0, 0, 0, 0)
            ink.line(v, v, k, k, 1)
        end)
        if not ok then
            M.useDrawLine = false
            ink.line = nil
            ConchBlessing.printError("Wave: Isaac.DrawLine failed, drawing with the line sprite: " .. tostring(err))
        end
    end
    -- how many stretches the room's leading crests take, roughly: a front's
    -- length on screen over its stretch, never more than its rays
    local stretches = 0
    for _, wave in ipairs(waves) do
        local n = #wave.rays
        if n <= 1 then
            stretches = stretches + 1
        else
            local radius = (wave.ringRadius or wave.r) * scale
            local length, fewest = frontLength(wave, wave.r)
            stretches = stretches + math.min(n, math.max(fewest, math.ceil(length / stretchFor(radius)) + 1))
        end
    end
    local phase = Isaac.GetFrameCount()
    zapTick = math.floor(phase / 2)
    if ink.boltTick ~= zapTick then
        ink.boltTick, ink.boltOffsets = zapTick, nil
    end
    -- half a step further on the drawing between two updates (none while paused)
    local lead = math.max(0, math.min(1, (phase - lastUpdateRender) / 2))
    local game = Game()
    if type(game.IsPaused) == "function" and game:IsPaused() then lead = 0 end
    -- a crowded room drops the trailing crests' outlines, then the trailing
    -- crests, then each crest's outline, then its core, and only then
    -- lengthens the stretches (never under each front's fewest); curves only
    -- while there is room for them
    local budget = ink.line and M.lineBudget or M.drawBudget
    -- three layers on the leading crest, two on each of up to three trailing ones
    local full = stretches * (3 + 2 * 3)
    local busy = #waves >= 24 and full > budget
    drawRings(sprite, frame, busy)
    drawSparks(sprite, frame)
    crowd, trailLayer, bodyOnly = 1, 1, false
    local keepRipples, layers = true, 1
    if full > budget then
        trailLayer = 2
        if stretches * (3 + 3) > budget then keepRipples = false end
        if not keepRipples and stretches * 3 > budget then layers = 2 end
        if layers == 2 and stretches * 2 > budget then bodyOnly = true end
        if bodyOnly and stretches > budget then crowd = math.min(6, stretches / budget) end
    end
    smoothRays = full * SMOOTH_PIECES <= budget and math.huge or 0
    forkBudget = M.forkBudget
    evidence.stretches = stretches
    zeroInk.render(sprite, lead, frame, busy)
    local crestCells = ink.wrappedCrestCoverage(lead)
    for i = #waves, 1, -1 do
        local wave = waves[i]
        local st = styleOf(wave.renderStyle)
        local simple = busy and i <= #waves - 10
        local ripples = keepRipples and not simple and st.ripples or 0
        for k = ripples, 1, -1 do
            drawFront(sprite, wave, st, k, layers, phase * st.wobbleSpeed, lead, crestCells, i)
        end
        drawFront(sprite, wave, st, 0, layers, phase * st.wobbleSpeed, lead, crestCells, i, simple)
        evidence.drawn = evidence.drawn + 1
    end
end

-- ------------------------------------------------------------------ lifecycle
local function reset()
    grid.updateRoom = nil
    zeroInk.scene, zeroInk.waves = nil, nil
    for _, entry in pairs(nativeLaser.pending) do nativeLaser.restore(entry) end
    nativeLaser.pending = {}
    for _, wave in ipairs(waves) do
        local tear = carrierOf(wave)
        if tear and not wave.borrowed then tear:Remove() end
    end
    for _, list in ipairs({ falling, pending }) do
        for _, f in ipairs(list) do
            local tear = f.ref.Ref
            if tear and tear:Exists() then tear:Remove() end
        end
    end
    waves, emitters, targets, targetsFrame, striking = {}, {}, {}, -1, false
    lastSound, lastEmitSound = -100, -100
    pending, falling, sparks, rings = {}, {}, {}, { first = 1, count = 0 }
    grid.ready = false
end

function M.onNewRoom() reset() end
function M.onGameStarted()
    reset()
    holding, sweep = {}, true
end
function M.onGameExit() reset() end
function M.onModUnload() reset() end

-- Late, after other mods have written on the tear (it still carries all of it).
if ModCallbacks and ModCallbacks.MC_POST_FIRE_TEAR then
    if ConchBlessing.AddPriorityCallback then
        local late = (CallbackPriority and CallbackPriority.LATE) or 100
        ConchBlessing:AddPriorityCallback(ModCallbacks.MC_POST_FIRE_TEAR, late, M.onFireTear)
    else
        ConchBlessing:AddCallback(ModCallbacks.MC_POST_FIRE_TEAR, M.onFireTear)
    end
end
if ModCallbacks and ModCallbacks.MC_POST_TEAR_INIT then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_TEAR_INIT, M.onTearInit)
end
if ModCallbacks and ModCallbacks.MC_POST_LASER_INIT then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_LASER_INIT, M.onLaserInit)
end
if ModCallbacks and ModCallbacks.MC_ENTITY_TAKE_DMG then
    if ConchBlessing.AddPriorityCallback then
        local early = (CallbackPriority and CallbackPriority.EARLY) or -100
        ConchBlessing:AddPriorityCallback(ModCallbacks.MC_ENTITY_TAKE_DMG, early, nativeLaser.onDamage)
    else
        ConchBlessing:AddCallback(ModCallbacks.MC_ENTITY_TAKE_DMG, nativeLaser.onDamage)
    end
end
if ModCallbacks and type(ModCallbacks.MC_POST_FIRE_SPLIT_TEAR) == "number" then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_FIRE_SPLIT_TEAR, M.onSplitTear)
end
do
    local after = ModCallbacks and ModCallbacks.MC_POST_ROOM_RENDER_ENTITIES
    ConchBlessing:AddCallback(type(after) == "number" and after or ModCallbacks.MC_POST_RENDER, M.onRender)
end

function M.waves() return waves end
function M.emitters() return emitters end
function M.falling() return falling end

M._test = {
    shareOf = shareOf,
    traitsOf = traitsOf,
    makeRingRays = makeRingRays,
    weaponsOf = function() return weaponsOf end,
    shape = shape,
    angleOf = angleOf,
    diffract = diffract,
    falloff = falloff,
    makeRays = makeRays,
    pointAt = pointAt,
    landsSoon = landsSoon,
    classify = classify,
    isWall = isWall,
    styleOf = styleOf,
    reachOf = reachOf,
    speedOf = speedOf,
    pulseEvery = pulseEvery,
    tearOwner = tearOwner,
    evidence = function() return evidence end,
    resetEvidence = resetEvidence,
    reset = reset,
}

return M
