local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- 파동 (Wave), the Magic Conch's positive answer to Larynx (user design
-- 2026-12-12, chosen from docs/previews/wave-attacks/wave-preview.html, its
-- "sonic" mode): the holder's attacks become sound. Every tear the holder
-- fires turns into a fan-shaped wavefront (70 degrees wide) that sweeps out as
-- far as their range at their shot speed, passing through everything and
-- striking each target it reaches once, harder near the source and fading to
-- nothing at the end of its reach (the tear's damage x (1 - (distance /
-- reach)^2)). While held: damage x0.4, tears x2 and range x2 (user decision
-- 2026-12-13). Attacks are locked to tears (REPENTOGON), like Landmine.
--
-- Every tear effect still applies, because the strike IS the tear: the real
-- tear the engine fired (with every chance flag it rolled and whatever other
-- mods wrote on it) is kept as an unseen carrier riding the wavefront, and on
-- each strike it is set down in front of the target with the falloff damage,
-- made piercing for the moment and pushed into it through REPENTOGON's
-- Entity:ForceCollide, so the engine applies its own tear collision: damage,
-- statuses, splits, Holy Light, Jacob's Ladder and the rest. When the wave has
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
    wallCore = 0.35,     -- a fan whose middle (this share of it either side) meets a wall is gone
    wallShare = 1 / 3,   -- any wave is gone once this share of its rays has met walls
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
    brimstoneTick = 1,   -- each at this share of an ordinary strike
    brimstoneBand = 40,  -- world units of red band behind the front (its crest and the three trailing it)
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
    -- Brimstone: a thick blood-red band like its beam (user request
    -- 2026-12-13: more Brimstone): a pale core, dark streaks swirling along
    -- it, throbbing fast, darker crests trailing it
    brimstone = {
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
-- The weapons each holder's own evaluation had before the wave locked them
-- ([GetPtrHash(player)] = { brimstone, laser, techX, lung, ludovico }); a
-- wave takes its look and traits from them. Runtime only.
local weaponsOf = {}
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
local warnedNoForce = false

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
            return v.x + v.dx * k, v.y + v.dy * k
        end
    end
    return path[1].x, path[1].y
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
    local room = Game():GetRoom()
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

-- The last point short of the wall between a free point and a walled one.
local function boundary(ax, ay, bx, by)
    for _ = 1, 6 do
        local mx, my = (ax + bx) / 2, (ay + by) / 2
        if isWall(mx, my) then bx, by = mx, my else ax, ay = mx, my end
    end
    return ax, ay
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
local sparks, rings = {}, {}
local function addSpark(x, y, dx, dy, frame, style)
    if #sparks >= 48 then table.remove(sparks, 1) end
    sparks[#sparks + 1] = { x = x, y = y, dx = dx, dy = dy, born = frame, style = style }
end
local function addRing(x, y, frame, style, size)
    if #rings >= 24 then table.remove(rings, 1) end
    rings[#rings + 1] = { x = x, y = y, born = frame, style = style, size = size or 1 }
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
    local room = Game():GetRoom()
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

-- One strike: the carrier hits `target` as itself with the falloff damage
-- (times `scale`), coming in along the ray (nx, ny) that reached it. A
-- `plain` strike is damage from the holder alone: the engine lets a tear hit
-- an enemy only once (Brimstone's later strikes through the carrier dealt
-- nothing, measured 2026-12-13), so those come without tear effects.
local function strike(wave, target, at, nx, ny, scale, plain)
    local hash = GetPtrHash(target)
    -- the same carrier cannot hit the same enemy twice: a second strike of
    -- this wave on it (Brimstone's later ones, My Reflection's way back) is plain
    wave.carrierHit = wave.carrierHit or {}
    if wave.carrierHit[hash] then plain = true end
    local share = shareOf(wave, at) * (scale or 1)
    local amount = wave.base * share
    local tear = carrierOf(wave)
    evidence.hits = evidence.hits + 1
    local frame = Game():GetFrameCount()
    local record = { target = GetPtrHash(target), at = at, share = share, amount = amount, forced = false, frame = frame }
    addRing(target.Position.X, target.Position.Y, frame, wave.style)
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
    elseif tear then
        local hadPiercing = TEAR_PIERCING and tear:HasTearFlags(TEAR_PIERCING)
        local kept
        if wave.borrowed then
            -- an emitter goes back exactly as it was
            kept = { x = tear.Position.X, y = tear.Position.Y, vx = tear.Velocity.X, vy = tear.Velocity.Y,
                damage = tear.CollisionDamage }
        end
        if TEAR_PIERCING and not hadPiercing then tear:AddTearFlags(TEAR_PIERCING) end
        if not wave.borrowed then wave.carrierHit[hash] = true end
        local laid = {}
        for _, flag in ipairs(STICKING) do
            if tear:HasTearFlags(flag) then
                laid[#laid + 1] = flag
                tear:ClearTearFlags(flag)
            end
        end
        tear.CollisionDamage = amount
        local back = target.Size + 4
        tear.Position = Vector(target.Position.X - nx * back, target.Position.Y - ny * back)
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
    else
        -- The carrier is gone (another effect removed it, or an emitter died
        -- on its own): the wave still strikes, with the holder as the source
        -- and no tear effects.
        local owner = wave.owner and wave.owner.Ref
        target:TakeDamage(amount, 0, owner and EntityRef(owner) or EntityRef(nil), 0)
        evidence.fallback = evidence.fallback + 1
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
        if not wave.hit[hash] then
            local dx, dy = targetX[i] - wave.ox, targetY[i] - wave.oy
            local dist = math.sqrt(dx * dx + dy * dy)
            local size = targetSize[i] + slack + (wave.offset or 0)
            if (wave.anywhere or (dist <= r1 + size and (wave.loose or dist >= r0 - size - 1)))
                and target:Exists() and not target:IsDead() then
                n = n + 1
                candidates[n], candidateHashes[n] = target, hash
                candidateX[n], candidateY[n], candidateSize[n] = targetX[i], targetY[i], targetSize[i]
            end
        end
    end
    for k = n + 1, #candidates do candidates[k], candidateHashes[k] = nil, nil end
    return n
end

-- The ray that passed each candidate closest this update strikes it, once
-- every ray has moved. A ray's piece from s0 to s1 along its path reaches a
-- target when the front has come up to the target's near edge (as a ring of
-- that radius would) and the target lies within half the gap to the next ray
-- to its side; it is struck as far away as its edge is along the path.
local bestDist, bestAt, bestDx, bestDy, bestRay = {}, {}, {}, {}, {}
-- With `block` (a diffracting wave's own rays) a target's body stops the ray:
-- the first entry into one along this piece is returned with its index.
local function strikeAlong(wave, ray, ax, ay, s0, s1, count, block)
    local dx, dy = ray.dx, ray.dy
    local blockAt, blockK
    for k = 1, count do
        local tx, ty = candidateX[k] - ax, candidateY[k] - ay
        local u = s0 + tx * dx + ty * dy
        local side = math.abs(tx * dy - ty * dx)
        local size = candidateSize[k]
        if u >= s0 - size and u <= s1 + size and side <= size + tolerance(wave, u) and side < bestDist[k] then
            bestDist[k], bestDx[k], bestDy[k], bestRay[k] = side, dx, dy, ray
            bestAt[k] = math.max(0, math.sqrt(u * u + side * side) - size)
        end
        if block and side < size then
            local entry = u - math.sqrt(size * size - side * side)
            if entry >= s0 and entry <= s1 and (not blockAt or entry < blockAt) then blockAt, blockK = entry, k end
        end
    end
    return blockAt, blockK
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
    local room = Game():GetRoom()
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
            ray.x, ray.y = wx, wy
            ray.path[#ray.path + 1] = { x = wx, y = wy, s = ray.s, dx = ray.dx, dy = ray.dy }
            evidence.wrapped = evidence.wrapped + 1
        end
    end
end

-- Moves one ray `distance` on: it stops at a wall, or bounces off it when the
-- wave bounces, and strikes what it passes.
local function moveRay(wave, ray, distance, count, frame)
    if wave.wrap then return moveWrapRay(wave, ray, distance, count) end
    local step = M.data.step
    local left = distance
    for _ = 1, 64 do
        if left <= 1e-6 or ray.dead then break end
        local d = math.min(step, left)
        local nx, ny = ray.x + ray.dx * d, ray.y + ray.dy * d
        local moved, walled = d, false
        if isWall(nx, ny) then
            nx, ny = boundary(ray.x, ray.y, nx, ny)
            moved = math.sqrt((nx - ray.x) ^ 2 + (ny - ray.y) ^ 2)
            walled = true
        end
        if count > 0 then
            local at, k = strikeAlong(wave, ray, ray.x, ray.y, ray.s, ray.s + moved, count,
                wave.diffract and not ray.wavelet)
            if at then
                -- a diffracting wave's ray stops at the body it meets (it is
                -- struck all the same), and the front bends round its sides
                local d2 = at - ray.s
                ray.x, ray.y, ray.s = ray.x + ray.dx * d2, ray.y + ray.dy * d2, at
                ray.dead, ray.stopS = true, at
                ray.obstacle = { x = candidateX[k], y = candidateY[k], r = candidateSize[k] }
                evidence.bodyStops = (evidence.bodyStops or 0) + 1
                break
            end
        end
        ray.x, ray.y, ray.s = nx, ny, ray.s + moved
        hitGrid(wave, nx, ny)
        left = left - math.max(moved, walled and 0.5 or d)
        if walled and wave.diffract then
            -- the cell the ray ran into and the one it came from
            ray.hitCol = math.floor((nx + ray.dx * 2 - grid.x0) / 40)
            ray.hitRow = math.floor((ny + ray.dy * 2 - grid.y0) / 40)
            -- whether it met a face across its travel (moving along its main
            -- axis alone runs into the wall) rather than grazing one along it
            if math.abs(ray.dx) >= math.abs(ray.dy) then
                ray.frontHit = isWall(nx + ray.dx * 3, ny)
            else
                ray.frontHit = isWall(nx, ny + ray.dy * 3)
            end
        end
        if walled then
            -- a few flashes a wave are enough to show where it meets the wall
            if (wave.sparked or 0) < 4 then
                wave.sparked = (wave.sparked or 0) + 1
                addSpark(nx, ny, ray.dx, ray.dy, frame, wave.style)
            end
            if wave.bounce then
                local wx = isWall(nx + ray.dx * 3, ny)
                local wy = isWall(nx, ny + ray.dy * 3)
                if wx then ray.dx = -ray.dx end
                if wy then ray.dy = -ray.dy end
                if not wx and not wy then ray.dx, ray.dy = -ray.dx, -ray.dy end
                ray.path[#ray.path + 1] = { x = nx, y = ny, s = ray.s, dx = ray.dx, dy = ray.dy }
                evidence.bounced = evidence.bounced + 1
            else
                ray.dead, ray.stopS = true, ray.s
                wave.walledRays = (wave.walledRays or 0) + 1
                if not wave.closed and not ray.wavelet and math.abs(ray.t) <= M.data.wallCore then
                    wave.walledCore = true
                end
                evidence.walled = evidence.walled + 1
            end
        end
    end
end

-- One update of a wave. Once its front is spent (at the end of its reach or
-- against the walls) the carrier goes and the trailing fronts are let finish
-- before the wave is dropped.
-- Brimstone's later strikes on what its band still touches: the ray that
-- struck a target goes on past it, and the target is touched while it lies
-- within the band's depth behind that ray's front (and no farther to its
-- side than the ray reaches). A stopped ray, or one past the band, lets go.
local function followUp(wave, frame)
    local list = wave.followups
    if not list or #list == 0 then return end
    local multi = wave.multi
    local kept = {}
    for _, f in ipairs(list) do
        local target, ray = f.ptr.Ref, f.ray
        if target and target:Exists() and not target:IsDead() and ray and not ray.dead then
            local tx, ty = target.Position.X - ray.x, target.Position.Y - ray.y
            local u = tx * ray.dx + ty * ray.dy
            local side = math.abs(tx * ray.dy - ty * ray.dx)
            local size = target.Size
            if u >= -(multi.band + size) and u <= size and side <= size + tolerance(wave, ray.s) then
                if frame >= f.next then
                    strike(wave, target, f.at, f.dx, f.dy, multi.tick, true)
                    evidence.multi = evidence.multi + 1
                    f.next = frame + multi.gap
                end
                kept[#kept + 1] = f
            end
        end
    end
    wave.followups = kept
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
-- it began; it may strike everything once more on the way.
local function turnBack(wave, r1)
    wave.returning, wave.turnAt, wave.travel = true, r1, r1 * 2
    wave.hit, wave.walledCore, wave.walledRays = {}, false, 0
    local any = false
    for _, ray in ipairs(wave.rays) do
        if not ray.dead then
            ray.dx, ray.dy = -ray.dx, -ray.dy
            ray.path[#ray.path + 1] = { x = ray.x, y = ray.y, s = ray.s, dx = ray.dx, dy = ray.dy }
            any = true
        end
    end
    evidence.turned = evidence.turned + 1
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

-- The edge of the piece of wall a ray ran into, if it has one between this
-- ray and the live one with room behind it: walking from the cell it hit
-- toward the live ray the wall must give way within 6 cells, and walking along
-- the travel it must end within 6 cells with free cells beside and behind it
-- and room in its shadow. A ray that only grazed a wall's side (came in
-- through the face along its travel) finds none.
local function wallEdge(dead, near, sign)
    local hc, hr = dead.hitCol, dead.hitRow
    if not hc then return nil end
    local horizontal = math.abs(dead.dx) >= math.abs(dead.dy)
    if not dead.frontHit then return nil end
    local tc, tr = 0, 0
    if horizontal then tc = dead.dx > 0 and 1 or -1 else tr = dead.dy > 0 and 1 or -1 end
    local px, py = towardDead(near, sign)
    -- the live ray's side of the hit cell, across the travel
    local sc, sr = 0, 0
    if horizontal then sr = (-py) > 0 and 1 or -1 else sc = (-px) > 0 and 1 or -1 end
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
    local x, y
    if horizontal then
        x = grid.x0 + (ec + m * tc + (tc > 0 and 1 or 0)) * 40
        y = grid.y0 + (er + (sr > 0 and 1 or 0)) * 40
    else
        x = grid.x0 + (ec + (sc > 0 and 1 or 0)) * 40
        y = grid.y0 + (er + m * tr + (tr > 0 and 1 or 0)) * 40
    end
    -- a little off the corner, out into the free side and behind
    x, y = x - px * 3 + tc * 3, y - py * 3 + tr * 3
    -- the live ray must pass the corner on its free side
    local lx, ly = pointAt(near, dead.stopS)
    if (x - lx) * px + (y - ly) * py < -2 then return nil end
    return x, y
end

-- The edge of the body a ray stopped at, on the live ray's side, when the
-- live ray passes clear of it.
local function bodyEdge(dead, near, sign)
    local o = dead.obstacle
    if type(o) ~= "table" then return nil end
    local px, py = towardDead(near, sign)
    local lx, ly = pointAt(near, dead.stopS)
    local d = (o.x - lx) * px + (o.y - ly) * py
    if d <= o.r then return nil end
    return o.x - px * (o.r + 3), o.y - py * (o.r + 3)
end

local function diffract(wave)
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
                    -- the stopped ray's side of the live one
                    local sign = (near.dx * dead.dy - near.dy * dead.dx) >= 0 and 1 or -1
                    local x, y
                    if dead.obstacle then x, y = bodyEdge(dead, near, sign) else x, y = wallEdge(dead, near, sign) end
                    if x then
                        corners[#corners + 1] = { dead = dead, near = near, sign = sign, x = x, y = y,
                            at = alongNear(near, x, y) }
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
                    made[k] = { x = c.x + dx * gone, y = c.y + dy * gone, dx = dx, dy = dy, s = near.s, t = near.t,
                        wavelet = true, path = { { x = c.x, y = c.y, s = c.at, dx = dx, dy = dy } } }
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
-- from the player along the current aim, as far out as they have flown; the
-- beam moves with the player and turns with the aim at once, and keeps its
-- last direction once the shooting stops. A line wave rides it the same way.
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
    local x, y = px + dx * wave.r, py + dy * wave.r
    if math.abs(x - ray.x) > 0.01 or math.abs(y - ray.y) > 0.01 then evidence.beamed = evidence.beamed + 1 end
    ray.path = { { x = px, y = py, s = 0, dx = dx, dy = dy } }
    ray.x, ray.y, ray.dx, ray.dy = x, y, dx, dy
    wave.ox, wave.oy, wave.ux, wave.uy = px, py, dx, dy
end

local function advance(wave, frame)
    followUp(wave, frame)
    if wave.beam and not wave.returning and not wave.spent then rideBeam(wave) end
    local r0 = wave.r
    if wave.spent then
        wave.r = r0 + wave.speed
        local st = styleOf(wave.style)
        local pendingHits = wave.followups and #wave.followups > 0
        if not pendingHits and not wave.carrierGone then finish(wave) end
        return pendingHits or wave.r - st.ripples * st.rippleGap < wave.spentAt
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
    if wave.diffract and alive then diffract(wave) end
    for k = 1, count do
        if bestDist[k] < math.huge and not wave.hit[candidateHashes[k]] then
            wave.hit[candidateHashes[k]] = true
            local multi = wave.multi
            strike(wave, candidates[k], bestAt[k], bestDx[k], bestDy[k], multi and multi.tick or nil)
            if multi then
                wave.followups = wave.followups or {}
                local list = wave.followups
                list[#list + 1] = { ptr = EntityPtr(candidates[k]), ray = bestRay[k], at = bestAt[k], dx = bestDx[k],
                    dy = bestDy[k], next = frame + multi.gap }
            end
        end
    end
    if wave.shield and not wave.shieldUsed then shieldOff(wave) end
    wave.r = r1
    -- a wall takes the whole wave once it meets its middle, or enough of it
    -- (a diffracting wave goes on round the walls while any of it runs)
    if wave.walledCore or (not wave.diffract and (wave.walledRays or 0) > #wave.rays * M.data.wallShare) then
        if alive then evidence.wallEnded = (evidence.wallEnded or 0) + 1 end
        alive = false
    end
    local tear = carrierOf(wave)
    if wave.boomerang and not wave.returning and (r1 >= wave.travel or not alive) and turnBack(wave, r1) then
        if tear and not wave.borrowed then park(wave, tear) end
        return true
    end
    if r1 >= wave.travel or not alive then
        if not (wave.followups and #wave.followups > 0) then finish(wave) end
        evidence.ended = evidence.ended + 1
        wave.spent, wave.spentAt = true, r1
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
    fields.style = fields.style or M.data.style
    if isWall(ox, oy) then
        for _, ray in ipairs(rays) do ray.dead, ray.stopS = true, 0 end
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
-- Rubber Cement's bounces.
local function traitsOf(tear, player)
    tear = tear and type(tear.ToTear) == "function" and tear:ToTear() or nil
    local w = player and weaponsOf[GetPtrHash(player)] or {}
    local style = "sonic"
    if w.brimstone then style = style .. "+brimstone" end
    if w.laser then style = style .. (w.brimstone and "+zap" or "+laser") end
    local t = { style = style, flat = w.laser or nil, wrap = hasFlag(tear, "wrap") or nil,
        boomerang = hasFlag(tear, "boomerang") or nil, shield = hasFlag(tear, "shield") or nil,
        zero = hasFlag(tear, "zero") or nil, bounce = bounces(tear) or nil, diffract = hasFlag(tear, "homing") or nil }
    if w.brimstone then
        t.multi = { gap = M.data.brimstoneGap, tick = M.data.brimstoneTick, band = M.data.brimstoneBand }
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
    if type(tear.ForceCollide) ~= "function" then
        if not warnedNoForce then
            warnedNoForce = true
            ConchBlessing.printError("Wave: Entity:ForceCollide is missing; REPENTOGON is required")
        end
        return
    end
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
                if hasFlag(tear, "orbit") or hasFlag(tear, "orbit2") then
                    half = math.pi
                elseif hasFlag(tear, "tractor") then
                    -- gathered into one line that rides the beam, at full strength all the
                    -- way (user request 2026-12-13: Tractor Beam concentrates the wave)
                    half = 0
                    fields.beam, fields.flat = true, true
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
            if not data[M.CARRIER] and not data[M.MADE] and entity.Visible ~= false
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
local function ringWave(laser, player, frame)
    local radius = tonumber(laser.Radius) or 0
    if radius <= 0 then radius = reachOf(player) * M.data.techXRadius end
    local vx, vy = laser.Velocity.X, laser.Velocity.Y
    local speed = math.sqrt(vx * vx + vy * vy)
    local ux, uy = 1, 0
    if speed > 0.01 then ux, uy = vx / speed, vy / speed else speed = speedOf(player) end
    local x, y = laser.Position.X, laser.Position.Y
    makingCarrier = true
    local ok, tear = pcall(player.FireTear, player, laser.Position, laser.Velocity, false, true, false)
    makingCarrier = false
    tear = ok and tear or nil
    if tear then
        local data = tear:GetData()
        data[M.CARRIER], data[SEEN] = true, true
    end
    local traits = traitsOf(tear, player)
    if BRIM_RINGS[laser.Variant] and not traits.multi then
        local w = weaponsOf[GetPtrHash(player)]
        if w then w.brimstone = true end
        traits = traitsOf(tear, player)
    end
    -- a ring that only travels needs rays only as close as its circumference
    -- asks (72 rays 5 degrees apart were 5 units apart on a 54 ring)
    local count = math.max(16, math.min(72, math.ceil(2 * math.pi * radius / M.data.ringGap)))
    local fields = withTraits({ carrier = tear and EntityPtr(tear) or nil, owner = EntityPtr(player),
        base = laser.CollisionDamage, reach = reachOf(player), speed = speed, ringRadius = radius,
        raySpacing = 360 / count }, traits)
    -- newWave puts the ring's back edge at the point it is given
    local wave = newWave(fields, x - ux * radius, y - uy * radius, ux, uy, 0, frame)
    if tear then park(wave, tear) end
    laser:Remove()
    evidence.fired = evidence.fired + 1
    evidence.techRings = evidence.techRings + 1
    evidence.ringRadius = radius
    playWave("fan", laser.InitSeed)
end

local function scanRings(frame)
    for _, entity in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do
        local data = entity:GetData()
        if not data[SEEN] then
            data[SEEN] = true
            local laser = entity:ToLaser()
            local spawner = entity.SpawnerEntity or entity.Parent
            local player = spawner and spawner:ToPlayer()
            local had = player and weaponsOf[GetPtrHash(player)]
            if laser and had and had.techX and entity.SubType == RING_SUBTYPE and laser:IsCircleLaser()
                and player:GetCollectibleNum(ID) > 0 and isActingPlayer(player) then
                ringWave(laser, player, frame)
            end
        end
    end
end

-- A holder's Tech X ring never shows or sounds: it becomes a wave on the update.
function M.onLaserInit(_, laser)
    if ID <= 0 or not laser then return end
    local spawner = laser.SpawnerEntity or laser.Parent
    local player = spawner and spawner:ToPlayer()
    local had = player and weaponsOf[GetPtrHash(player)]
    if not (had and had.techX and laser.SubType == RING_SUBTYPE and player:GetCollectibleNum(ID) > 0) then return end
    laser.Visible = false
    if type(laser.SetInitSound) == "function" and SoundEffect and SoundEffect.SOUND_NULL then
        laser:SetInitSound(SoundEffect.SOUND_NULL)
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
local function hadWeapon(player, name)
    local value = WeaponType and WeaponType[name]
    return type(value) == "number" and type(player.HasWeaponType) == "function" and player:HasWeaponType(value)
        or false
end

local function lockTears(player)
    if type(player.EnableWeaponType) ~= "function" or type(TEARS_WEAPON) ~= "number" then return false end
    local had = {
        brimstone = hadWeapon(player, "WEAPON_BRIMSTONE"),
        laser = hadWeapon(player, "WEAPON_LASER"),
        techX = hadWeapon(player, "WEAPON_TECH_X"),
        lung = hadWeapon(player, "WEAPON_MONSTROS_LUNGS"),
        ludovico = hadWeapon(player, "WEAPON_LUDOVICO_TECHNIQUE"),
    }
    -- When weapons overlap the engine reports only the one that wins (Mom's
    -- Knife over Brimstone, Dr. Fetus over Tech X, Brimstone over Monstro's
    -- Lung), and those winners are locked away; so the items held decide what
    -- shapes the wave (user check 2026-12-13): Brimstone and Technology its
    -- look, and Ludovico, Tech X and Monstro's Lung, in that order, the
    -- weapon kept.
    local function holding(item)
        return item ~= nil and type(player.HasCollectible) == "function" and player:HasCollectible(item)
    end
    if holding(BRIMSTONE_ITEM) then had.brimstone = true end
    if holding(TECHNOLOGY_ITEM) then had.laser = true end
    local ball = type(LUDOVICO_WEAPON) == "number" and (had.ludovico or holding(LUDOVICO_ITEM))
    local keepTechX = not ball and type(TECHX_WEAPON) == "number" and (had.techX or holding(TECHX_ITEM))
    local keepLung = not ball and not keepTechX and type(LUNG_WEAPON) == "number" and (had.lung or holding(LUNG_ITEM))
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
    return ray.x, ray.y
end

-- The field's corners: { ax, ay, bx, by } per edge across it, older front
-- first; twice as many strips round a ring, so it stays round.
local function fieldEdges(older, newer)
    local edges = {}
    local strips = (older.closed or newer.closed) and M.data.zeroStrips * 2 or M.data.zeroStrips
    for k = 0, strips do
        local q = k / strips
        local ax, ay = frontPointAt(older, q)
        local bx, by = frontPointAt(newer, q)
        edges[k + 1] = ax and bx and { ax, ay, bx, by } or false
    end
    return edges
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

local function inField(edges, px, py, reach)
    for k = 1, #edges - 1 do
        local e, f = edges[k], edges[k + 1]
        if e and f and inQuad(px, py, { { e[1], e[2] }, { f[1], f[2] }, { f[3], f[4] }, { e[3], e[4] } }, reach) then
            return true
        end
    end
    return false
end

-- Where a Tech X ring wave's centre is: it set off from (ox, oy) and goes its
-- way whole.
local function ringCentre(wave, ahead)
    local r = wave.r + (ahead or 0)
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
            local key = owner and GetPtrHash(owner)
            local before = key and last[key]
            if before then
                wave.field = before
                if frame >= (wave.zeroNext or 0) then
                    wave.zeroNext = frame + M.data.zeroGap
                    local edges = fieldEdges(before, wave)
                    local amount = (tonumber(owner.Damage) or 3.5) * M.data.zeroShare
                    local flags = DamageFlag and DamageFlag.DAMAGE_LASER or 0
                    for _, target in ipairs(roomTargets(frame)) do
                        if target:Exists() and not target:IsDead()
                            and inField(edges, target.Position.X, target.Position.Y, target.Size) then
                            target:TakeDamage(amount, flags, EntityRef(owner), 0)
                            evidence.zeroHits = evidence.zeroHits + 1
                            evidence.zeroAmount = amount
                        end
                    end
                end
            end
            if key then last[key] = wave end
        end
    end
end

local function saveLoaded()
    local manager = ConchBlessing.SaveManager
    return not manager or type(manager.IsLoaded) ~= "function" or manager.IsLoaded()
end

function M.onUpdate()
    lastUpdateRender = type(Isaac.GetFrameCount) == "function" and Isaac.GetFrameCount() or 0
    local anyHolder = false
    if ID > 0 and saveLoaded() then
        local game = Game()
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
    local frame = Game():GetFrameCount()
    local timed = M.timeSections and os and os.clock
    local t0 = timed and os.clock()
    settlePending(frame)
    settleFalling(frame)
    if anyHolder then
        scan(frame)
        scanRings(frame)
    end
    local t1 = timed and os.clock()
    if #emitters > 0 then
        local kept = {}
        for _, emitter in ipairs(emitters) do
            if pulse(emitter, frame) then kept[#kept + 1] = emitter end
        end
        emitters = kept
    end
    if #waves == 0 then return end
    local t2 = timed and os.clock()
    local still = {}
    for _, wave in ipairs(waves) do
        if advance(wave, frame) then still[#still + 1] = wave end
    end
    waves = still
    local t3 = timed and os.clock()
    zeroFields(frame)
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
local ink = { stop = Vector(0, 0), line = nil, k = nil, kcolors = {}, colors = {} }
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

local function isReflectionPass()
    local room = Game():GetRoom()
    return RenderMode ~= nil and type(room.GetRenderMode) == "function"
        and room:GetRenderMode() == RenderMode.RENDER_WATER_REFLECT
end

-- Colours by brightness step, made once: drawing makes no Color a segment.
local LEVELS = 20
local function tinted(rgb, alpha)
    local level = math.floor(math.max(0, math.min(1, alpha)) * LEVELS + 0.5)
    if level <= 0 then return nil end
    local row = ink.colors[rgb]
    if not row then
        row = {}
        ink.colors[rgb] = row
    end
    local color = row[level]
    if not color then
        color = Color(rgb[1], rgb[2], rgb[3], level / LEVELS, 0, 0, 0)
        row[level] = color
        if KColor ~= nil then
            local ok, k = pcall(KColor, rgb[1], rgb[2], rgb[3], level / LEVELS)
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
    pen(sprite, color)
    for i = 1, steps do
        local f = i / steps
        local off = i < steps and amp * jitter(seed + i, zapTick) or 0
        local qx, qy = ax + dx * f + nx * off, ay + dy * f + ny * off
        line(sprite, px, py, qx, qy, width)
        px, py = qx, qy
    end
end

-- A crest's layers: 1 the dark outline (two pixels wider than the body),
-- 2 the body, 3 the bright core. Trailing crests have no core, in their own shade.
local function passStyle(st, pass, k)
    if pass == 1 then return st.outline, 2, st.outlineAlpha end
    if pass == 3 then return st.core, 0, st.bodyAlpha end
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
local function buildStretches(n, closed, maxGap, minLength)
    local count, from = 0, nil
    local min2 = minLength * minLength
    local edges = closed and n or n - 1
    for e = 1, edges do
        local i, j = e, e % n + 1
        local linked = oks[i] and oks[j]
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

local function drawFront(sprite, wave, st, k, layers, phase, lead)
    local s = math.min(wave.r + (lead or 0) * wave.speed, wave.travel) - k * st.rippleGap
    if s <= 0 or s > wave.travel or (wave.spent and s > wave.spentAt) then return end
    local x01 = s / wave.travel
    local bright = math.min(1, (1 - x01) / math.max(0.01, 1 - st.solid)) * st.rippleFade ^ k
        * math.min(1, s / BIRTH_FADE)
    if st.flicker > 0 then bright = bright * (1 - st.flicker * 0.5 + st.flicker * 0.5 * jitter(k + 3, zapTick)) end
    if bright <= 0.01 then return end
    local rays, n = wave.rays, #wave.rays
    local grow = (1 + st.spread * x01) * (1 + st.breathe * math.sin(phase * 1.7 + k))
        * (1 + st.pulse * math.sin(Isaac.GetFrameCount() * st.pulseSpeed + k))
    local bodyW = math.max(1, round(st.bodyWidth * grow * (k > 0 and 0.6 or 1)))
    local coreW = math.max(1, math.min(bodyW - 1, round(st.coreWidth * (bodyW / st.bodyWidth))))
    if n == 1 then
        -- a line wave (Tractor Beam): a short crest across its one ray
        local ray = rays[1]
        if ray.dead and s > ray.stopS then return end
        local x, y = pointAt(ray, s)
        local half = (8 + 6 * (1 - x01)) * scale
        local px, py = sx0 + x * scale, sy0 + y * scale
        for pass = layers, 3 do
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
    local swell = k == 0 and st.wobble * (1 - x01) / math.max(scale, 0.01) or 0
    for i = 1, n do
        local ray = rays[i]
        if ray.dead and s > ray.stopS then
            oks[i] = false
        else
            local x, y = pointAt(ray, s)
            local w = swell * math.sin(phase + cycles * i / n)
            if st.zap > 0 then w = w + st.zap / math.max(scale, 0.01) * jitter(i + k * 31, zapTick) end
            wxs[i], wys[i] = x, y
            vxs[i], vys[i] = sx0 + (x + ray.dx * w) * scale, sy0 + (y + ray.dy * w) * scale
            oks[i] = true
        end
    end
    local maxGap = s * wave.spacing * 3 + 14
    maxGap = maxGap * maxGap
    local smooth = n <= smoothRays
    local length, fewest = frontLength(wave, s)
    -- rays come at whole gaps: at most this many gaps a stretch keeps `fewest`
    local edges = closed and n or n - 1
    -- (0.85: a chord is a little shorter than its arc, and the crest swells)
    local most = length / edges * math.max(1, math.floor(edges / fewest)) * 0.85
    local minLength = math.max(2, math.min(stretchFor((wave.ringRadius or s) * scale) * crowd, most))
    local count = buildStretches(n, closed, maxGap, minLength)
    for pass = (bodyOnly and 2 or (k > 0 and math.max(layers, trailLayer) or layers)), (bodyOnly and 2 or 3) do
        if not (k > 0 and pass == 3) then
            local tint, pad, alpha = passStyle(st, pass, k)
            local color = tinted(tint, alpha * bright)
            if color then
                pen(sprite, color)
                for q = 1, count do
                    local a, b = stA[q], stB[q]
                    local tm = (rays[a].t + rays[b].t) / 2
                    local body = st.taper + (1 - st.taper) * (1 - tm * tm)
                    local w = pass == 3 and math.max(1, round(coreW * body))
                        or math.max(1, round(bodyW * body)) + pad
                    local h = q > 1 and stB[q - 1] == a and stA[q - 1] or nil
                    local l = q < count and stA[q + 1] == b and stB[q + 1] or nil
                    stretch(sprite, h, a, b, l, w, smooth)
                end
                -- Brimstone's swirl: dark streaks slanting across the band, running along it
                if pass == 2 and k == 0 and st.swirl > 0 then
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
    if k == 0 and st.forks > 0 and forkBudget > 0 then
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

-- Technology Zero's field: crackling bolts from one front to the other and
-- currents running across between them, over a faint glow, all jittering.

-- A Tech X ring's own field: a faint fill across the ring and bolts arcing
-- through it, turning a little every other frame.
local function drawDisk(sprite, wave, st, lead)
    local cx, cy = ringCentre(wave, (lead or 0) * wave.speed)
    local px, py, radius = sx0 + cx * scale, sy0 + cy * scale, wave.ringRadius * scale
    if radius < 2 then return end
    local flick = stepped(0.75 + 0.25 * jitter(wave.born, zapTick))
    local core, edge = tinted(st.arc, 0.85 * flick), tinted(st.arcOutline, 0.5 * flick)
    local fill = tinted(st.arc, 0.1)
    if fill then
        pen(sprite, fill)
        local rows = math.max(1, math.floor(radius / 8))
        for k = -rows, rows do
            local y = k * radius / (rows + 1)
            local half = math.sqrt(math.max(0, radius * radius - y * y))
            line(sprite, px - half, py + y, px + half, py + y, 8)
        end
    end
    local turn = zapTick * 0.37 + wave.born
    for k = 0, 3 do
        local a = turn + k * math.pi / 4
        local dx, dy = math.cos(a) * radius, math.sin(a) * radius
        if edge then bolt(sprite, px - dx, py - dy, px + dx, py + dy, wave.born + k * 11, 5, 7, edge, 3) end
        if core then bolt(sprite, px - dx, py - dy, px + dx, py + dy, wave.born + k * 11, 5, 7, core, 1) end
    end
end

local function drawField(sprite, wave, st, lead)
    local older = wave.field
    if not older then return end
    if older == "disk" then return drawDisk(sprite, wave, st, lead) end
    local edges = fieldEdges(older, wave)
    local flick = stepped(0.75 + 0.25 * jitter(wave.born, zapTick))
    local core, edge = tinted(st.arc, 0.85 * flick), tinted(st.arcOutline, 0.5 * flick)
    local fill = tinted(st.arc, 0.1)
    local screen = {}
    for k, e in ipairs(edges) do
        screen[k] = e and { round(sx0 + e[1] * scale), round(sy0 + e[2] * scale), round(sx0 + e[3] * scale),
            round(sy0 + e[4] * scale) } or false
    end
    -- a flat tint over the field, and currents running across it
    for _, t in ipairs({ 0.25, 0.5, 0.75 }) do
        for k = 1, #screen - 1 do
            local e, f = screen[k], screen[k + 1]
            if e and f then
                local ax, ay = e[3] + (e[1] - e[3]) * t, e[4] + (e[2] - e[4]) * t
                local bx, by = f[3] + (f[1] - f[3]) * t, f[4] + (f[2] - f[4]) * t
                if fill then
                    pen(sprite, fill)
                    line(sprite, ax, ay, bx, by, 10)
                end
                if edge then bolt(sprite, ax, ay, bx, by, k * 13 + t * 100, 4, 4, edge, 3) end
                if core then bolt(sprite, ax, ay, bx, by, k * 13 + t * 100, 4, 4, core, 1) end
            end
        end
    end
    -- bolts from front to front
    for k = 1, #screen, 2 do
        local e = screen[k]
        if e then
            if edge then bolt(sprite, e[3], e[4], e[1], e[2], k * 7, 6, 6, edge, 4) end
            if core then bolt(sprite, e[3], e[4], e[1], e[2], k * 7, 6, 6, core, 2) end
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
local function drawRings(sprite, frame)
    local kept = {}
    for _, ring in ipairs(rings) do
        if frame - ring.born <= styleOf(ring.style).ringFrames then kept[#kept + 1] = ring end
    end
    rings = kept
    local first = math.max(1, #kept - RING_DRAWN + 1)
    local rimmed = #kept - first + 1 <= RING_RIMMED
    for index = first, #kept do
        local ring = kept[index]
        local st = styleOf(ring.style)
        local age = frame - ring.born
        do
            local f = age / st.ringFrames
            local alpha = stepped(1 - f)
            local px, py = round(sx0 + ring.x * scale), round(sy0 + ring.y * scale)
            local radius = round(st.ringRadius * ring.size * (0.3 + 0.7 * f))
            local sides = math.max(6, math.min(12, math.floor(2 * math.pi * radius / 5)))
            -- a burst ring like a tear's splash: dark rim, body, then gone
            for pass = rimmed and 1 or 2, 2 do
                local color = pass == 1 and tinted(st.outline, st.outlineAlpha * alpha) or tinted(st.body, st.bodyAlpha * alpha)
                if color then
                    pen(sprite, color)
                    local ax, ay = px + radius, py
                    for step = 1, sides do
                        local a = step / sides * 2 * math.pi
                        local bx, by = round(px + math.cos(a) * radius), round(py + math.sin(a) * radius)
                        line(sprite, ax, ay, bx, by, pass == 1 and 4 or 2)
                        ax, ay = bx, by
                    end
                end
            end
        end
    end
end

function M.onRender()
    if (#waves == 0 and #sparks == 0 and #rings == 0) or isReflectionPass() then return end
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
    drawRings(sprite, frame)
    drawSparks(sprite, frame)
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
    for _, wave in ipairs(waves) do
        local st = styleOf(wave.style)
        local ripples = keepRipples and st.ripples or 0
        for k = ripples, 1, -1 do drawFront(sprite, wave, st, k, layers, phase * st.wobbleSpeed, lead) end
        drawFront(sprite, wave, st, 0, layers, phase * st.wobbleSpeed, lead)
        drawField(sprite, wave, st, lead)
        evidence.drawn = evidence.drawn + 1
    end
end

-- ------------------------------------------------------------------ lifecycle
local function reset()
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
    pending, falling, sparks, rings = {}, {}, {}, {}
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
if ModCallbacks and ModCallbacks.MC_POST_FIRE_TEAR and ConchBlessing.AddPriorityCallback then
    local late = (CallbackPriority and CallbackPriority.LATE) or 100
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_POST_FIRE_TEAR, late, M.onFireTear)
end
if ModCallbacks and ModCallbacks.MC_POST_TEAR_INIT then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_TEAR_INIT, M.onTearInit)
end
if ModCallbacks and ModCallbacks.MC_POST_LASER_INIT then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_LASER_INIT, M.onLaserInit)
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
