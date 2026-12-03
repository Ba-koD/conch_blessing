local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- 약탈 (Plunder)'s Greed: the patterns of the Greed a Plunder fight brings
-- (user design 2026-12-02: "좀 어려웠으면", then "패턴 사이 너무 딜레이 짧게
-- 가져가지말고, 연계패턴 추가해서 어렵지만 패턴 파악하면 피하기 쉽게"). Only
-- that Greed is touched: the module asks Plunder whether a Greed belongs to its
-- fight and leaves every other Greed to the engine.
--
-- Measured that day with a Greed in the start room: the engine walks him in
-- state 4, shoots three normal shots in state 8 (Attack01, its fourth frame)
-- and summons two Hoppers in state 13 (`STATE_SUMMON`, Attack02, its fourth
-- frame). While MC_PRE_NPC_UPDATE returns true his own AI is skipped but his
-- animation still steps one frame an update and his Velocity still moves him,
-- undamped. Plunder already turns his normal shots into coins; here, the
-- moment the engine picks the summon, one of these runs instead, picked by his
-- own seeded RNG and never the same twice in a row:
--
--   ring       two rings of ten coin shots, the second half a step turned
--   spiral     he stands and fires three arms of coins that turn for 2 s
--   boomerang  a ring of twelve aimed at the player that slows, stops and
--              flies back at him
--   rain       marks at the player and ahead of them; a second later Ultra
--              Greedier's own falling bomb coins (293.2, measured: what his
--              Tantrum drops) land on them, three waves
--   rush       two dashes at the player (four in a rage; user request
--              2026-12-03, "돌진패턴 기본 두번에 분노때는 4번"), each re-aimed,
--              leaving hovering coins that split sideways a moment later
--   combos     fixed chains of two of them (ring then boomerang, rush then
--              spiral, rain then ring), a short pause with its own sound
--              between the two
--
-- Every pattern opens with its own tell (a sound, a flash and a pose) and a
-- windup before its first shot, so it can be learnt; after it he only walks
-- and shoots for `rest` updates, and an engine summon in that time is turned
-- back into walking. Under half health he rages (user choice the same day):
-- every pattern has more coins, faster, combos come twice as often, the rest
-- is shorter and a pattern also starts by itself once it is over; he glows
-- red meanwhile. Coin shots that must hover use FallingSpeed 0 and FallingAccel
-- -0.1 (a plain coin shot falls to the floor in about 30 updates, measured).
-- Every sound is vanilla and goes through the mod's sound setting.

local Sound = require("scripts.lib.sound_volume")

local G = {}

local SUMMON = NpcState and NpcState.STATE_SUMMON or 13
local MOVE = NpcState and NpcState.STATE_MOVE or 4
local PROJECTILE = EntityType and EntityType.ENTITY_PROJECTILE or 9
local COIN = ProjectileVariant and ProjectileVariant.PROJECTILE_COIN or 7
-- His coins fly through rocks and other obstacles (user request 2026-12-03,
-- "동전 지형관통으로해줘"). Measured that day: a coin shot with the GHOST flag
-- went through a rock a plain one broke on, and through the room's wall and
-- out of the room too, while a coin set to collide with walls only still broke
-- on the rock. So his coins carry GHOST and fly on out of the room (the user's
-- answer when they broke at the wall: "그니깐 방밖으로 날아가게하라고"); one
-- far outside, where nobody sees it, is removed.
-- GHOST also tints a coin grey and half see-through, and the engine paints that
-- tint again in every update of the coin (measured the same day: a colour set
-- back held only until the coin's next update); the user wants the coins to
-- keep their own yellow ("spectral 한다해도 기본 노란색은 유지해줘"), so each
-- update, after the engine's, gives the coin back the colour it had before.
local GHOST = ProjectileFlags and ProjectileFlags.GHOST or 16
local ULTRA_COIN = EntityType and EntityType.ENTITY_ULTRA_COIN or 293
local BOMB_COIN = 2
local TARGET = EffectVariant and EffectVariant.TARGET or 30
local SE = SoundEffect or {}

G.data = {
    patterns = { "ring", "spiral", "boomerang", "rain", "rush" },
    combos = {
        ring_boomerang = { "ring", "boomerang" },
        rush_spiral = { "rush", "spiral" },
        rain_ring = { "rain", "ring" },
    },
    comboOrder = { "ring_boomerang", "rush_spiral", "rain_ring" },
    rageAt = 0.5,          -- health share at which he rages
    rest = 75,             -- updates he only walks and shoots after a pattern (2.5 s)
    rageRest = 60,         -- in a rage (2 s); then a pattern also starts by itself
    link = 12,             -- the pause between the two parts of a combo
    life = 240,            -- a coin shot of his patterns goes after this many updates
    outside = 200,         -- or once it is this far outside the room's walls
    ring = { first = 12, coins = 10, waves = 2, gap = 8, speed = 7, length = 26,
        rage = { coins = 14, waves = 3, speed = 8.5 } },
    spiral = { windup = 12, length = 60, every = 3, arms = 3, turn = 11, speed = 6, recover = 12,
        rage = { length = 75, every = 2, arms = 4, speed = 7 } },
    boomerang = { first = 10, coins = 12, speed = 10, slow = 0.92, back = 26, backSpeed = 9, length = 30,
        rage = { coins = 16, speed = 11, backSpeed = 10.5 } },
    rain = { first = 6, waves = 3, gap = 24, marks = 2, warn = 30, lead = 20, spread = 60, length = 26,
        rage = { waves = 4, marks = 3 } },
    rush = { dashes = 2, windup = 14, speed = 14, longest = 22, drop = 3, split = 14, splitSpeed = 6,
        rage = { dashes = 4, speed = 16 } },
    -- the sounds (vanilla; volumes at 100% of the mod's sound setting)
    sounds = {
        ring = { SE.SOUND_ULTRA_GREED_PULL_SLOT or 435, 0.8 },     -- the lever: a ring is coming
        spit = { SE.SOUND_ULTRA_GREED_SPIT or 434, 0.7 },          -- coins fired (ring waves, boomerang)
        spiral = { SE.SOUND_ULTRA_GREED_SPINNING or 440, 0.8 },
        back = { SE.SOUND_CASH_REGISTER or 274, 0.9 },             -- the boomerang turns back
        rain = { SE.SOUND_ULTRA_GREED_ROAR_1 or 432, 0.7 },
        marks = { SE.SOUND_ULTRA_GREED_COINS_FALLING or 428, 0.6 },
        rush = { SE.SOUND_ULTRA_GREED_TURN_GOLD_1 or 430, 0.7 },   -- each dash's windup
        split = { SE.SOUND_ULTRA_GREED_COIN_DESTROY or 427, 0.4 }, -- trail coins splitting
        link = { SE.SOUND_ULTRA_GREED_SLOT_STOP or 437, 0.8 },     -- between a combo's two parts
        rage = { SE.SOUND_ULTRA_GREED_ROAR_2 or 433, 1.0 },
    },
}

G.evidence = { ring = 0, spiral = 0, boomerang = 0, rain = 0, rush = 0, coins = 0, bombs = 0, marks = 0, rage = 0,
    ring_boomerang = 0, rush_spiral = 0, rain_ring = 0, links = 0, rested = 0, sounds = 0,
    byPattern = { ring = 0, spiral = 0, boomerang = 0, rain = 0, rush = 0 } }
local current -- the pattern whose coins are being fired, for the count above

local bound = { isOurs = function() return false end }
local runs = {}    -- GetPtrHash(Greed) -> his pattern state
local shots = {}   -- coin shots a pattern still steers: { ptr, kind, born, ... }
local waves = {}   -- coin rain waves still to come: { at, greed, rage }
local drops = {}   -- marked spots a bomb coin falls on: { at, x, y, mark }
local minions = {} -- bomb coins that fell: EntityPtr
local soundFrame = {} -- sound key -> the update it last played (one a sound an update)

-- Plunder tells the module which Greed is its fight's.
function G.bind(opts) bound = opts end

local function param(name, key, rage)
    local p = G.data[name]
    if rage and p.rage and p.rage[key] ~= nil then return p.rage[key] end
    return p[key]
end

local function play(key)
    local s = G.data.sounds[key]
    if not s then return end
    local frame = Game():GetFrameCount()
    if soundFrame[key] == frame then return end
    soundFrame[key] = frame
    G.evidence.sounds = G.evidence.sounds + 1
    SFXManager():Play(s[1], Sound.volume(s[2]), 0, false, 1)
end

local function live(ptr)
    local e = ptr and ptr.Ref
    if e and e:Exists() and not e:IsDead() then return e end
    return nil
end

local function targetOf(npc)
    local t = type(npc.GetPlayerTarget) == "function" and npc:GetPlayerTarget() or nil
    return t or Isaac.GetPlayer(0)
end

local function towards(from, to)
    local d = to - from
    if d:Length() < 1 then return Vector(0, 1) end
    return d:Resized(1)
end

local function flash(npc, r, g, b)
    npc:SetColor(Color(1, 1, 1, 1, r, g, b), 6, 3, true, false)
end

-- Gives the coin GHOST and returns the colour it had, by value, to put back.
local function passRocks(p)
    local c = p.Color
    local own = c and { c.R, c.G, c.B, c.A, c.RO, c.GO, c.BO } or nil
    if type(p.AddProjectileFlags) == "function" then p:AddProjectileFlags(GHOST) end
    return own
end

local function keepColour(p, own)
    if own then p.Color = Color(own[1], own[2], own[3], own[4], own[5], own[6], own[7]) end
end

-- Whether a coin has flown far out of the room.
local function farOut(p)
    local room = Game():GetRoom()
    if type(room.GetTopLeftPos) ~= "function" or type(room.GetBottomRightPos) ~= "function" then return false end
    local tl, br, at, m = room:GetTopLeftPos(), room:GetBottomRightPos(), p.Position, G.data.outside
    return at.X < tl.X - m or at.X > br.X + m or at.Y < tl.Y - m or at.Y > br.Y + m
end

-- A coin shot of his, hovering at shot height through rocks and walls.
local function coin(npc, at, velocity, kind, extra)
    local e = Isaac.Spawn(PROJECTILE, COIN, 0, at, velocity, npc)
    local p = e and e:ToProjectile()
    if not p then return nil end
    p.FallingSpeed = 0
    p.FallingAccel = -0.1
    p:GetData().__ConchBlessingPlunderCoin = true
    local own = passRocks(p)
    G.evidence.coins = G.evidence.coins + 1
    if current then G.evidence.byPattern[current] = G.evidence.byPattern[current] + 1 end
    local record = extra or {}
    record.ptr, record.kind, record.born = EntityPtr(p), kind or "plain", Game():GetFrameCount()
    record.colour = own
    shots[#shots + 1] = record
    return p
end

local function ring(npc, count, speed, turn)
    local step = 360 / count
    for i = 0, count - 1 do
        coin(npc, npc.Position, Vector.FromAngle(turn + i * step):Resized(speed))
    end
end

local function frameOf(sprite, anim, frame)
    sprite:SetFrame(anim, frame)
end

-- ------------------------------------------------------------------ patterns
-- Each runs once an update while it lasts and returns true when it is over.
-- t is 1 on its first update.
local PATTERNS = {}

function PATTERNS.ring(npc, run, t)
    local rage = run.rage
    local first, gap = param("ring", "first", rage), param("ring", "gap", rage)
    local n, count = param("ring", "waves", rage), param("ring", "coins", rage)
    npc.Velocity = Vector(0, 0)
    frameOf(npc:GetSprite(), "Attack02", math.min(t, 25))
    if t == 1 then
        play("ring")
        flash(npc, 0.5, 0.4, 0)
    end
    if t >= first and (t - first) % gap == 0 and (t - first) // gap < n then
        local wave = (t - first) // gap
        ring(npc, count, param("ring", "speed", rage), (wave % 2) * (180 / count))
        play("spit")
    end
    return t >= math.max(param("ring", "length", rage), first + (n - 1) * gap + 2)
end

function PATTERNS.spiral(npc, run, t)
    local rage = run.rage
    local windup, length = param("spiral", "windup", rage), param("spiral", "length", rage)
    local recover = param("spiral", "recover", rage)
    local sprite = npc:GetSprite()
    npc.Velocity = Vector(0, 0)
    if t == 1 then flash(npc, 0.5, 0.4, 0) end
    if t < windup then
        frameOf(sprite, "Attack02", t)
    elseif t < windup + length then
        if t == windup then play("spiral") end
        frameOf(sprite, "Attack02", windup)
        if (t - windup) % param("spiral", "every", rage) == 0 then
            local arms = param("spiral", "arms", rage)
            for i = 0, arms - 1 do
                coin(npc, npc.Position,
                    Vector.FromAngle(run.angle + i * 360 / arms):Resized(param("spiral", "speed", rage)))
            end
            run.angle = run.angle + run.dir * param("spiral", "turn", rage)
        end
    else
        frameOf(sprite, "Attack02", math.min(25, 13 + (t - windup - length)))
    end
    return t >= windup + length + recover
end

function PATTERNS.boomerang(npc, run, t)
    local rage = run.rage
    npc.Velocity = Vector(0, 0)
    frameOf(npc:GetSprite(), "Attack02", math.min(t, 25))
    if t == 1 then flash(npc, 0.5, 0.4, 0) end
    if t == param("boomerang", "first", rage) then
        local count, speed = param("boomerang", "coins", rage), param("boomerang", "speed", rage)
        local base = towards(npc.Position, targetOf(npc).Position):GetAngleDegrees()
        for i = 0, count - 1 do
            coin(npc, npc.Position, Vector.FromAngle(base + i * 360 / count):Resized(speed), "boomerang",
                { greed = EntityPtr(npc), back = param("boomerang", "back", rage),
                    backSpeed = param("boomerang", "backSpeed", rage), slow = param("boomerang", "slow", rage) })
        end
        play("spit")
    end
    return t >= param("boomerang", "length", rage)
end

function PATTERNS.rain(npc, run, t)
    local rage = run.rage
    npc.Velocity = Vector(0, 0)
    frameOf(npc:GetSprite(), "Attack02", math.min(t, 25))
    if t == 1 then
        play("rain")
        flash(npc, 0.5, 0.4, 0)
    end
    if t == param("rain", "first", rage) then
        local now = Game():GetFrameCount()
        for w = 0, param("rain", "waves", rage) - 1 do
            waves[#waves + 1] = { at = now + w * param("rain", "gap", rage), greed = EntityPtr(npc), rage = rage,
                seed = (npc.InitSeed or 1) + run.count * 31 + w }
        end
    end
    return t >= param("rain", "length", rage)
end

local function walkFrame(sprite, dir, t)
    local anim = math.abs(dir.X) >= math.abs(dir.Y) and "WalkHori" or "WalkVert"
    sprite.FlipX = anim == "WalkHori" and dir.X < 0
    frameOf(sprite, anim, (t * 2) % 22)
end

function PATTERNS.rush(npc, run, t)
    local rage = run.rage
    local sprite = npc:GetSprite()
    run.rush = run.rush or { dash = 0, phase = "windup", start = t }
    local r = run.rush
    local since = t - r.start
    if r.phase == "windup" then
        npc.Velocity = Vector(0, 0)
        r.dir = towards(npc.Position, targetOf(npc).Position)
        walkFrame(sprite, r.dir, 0)
        if not r.told then
            r.told = true
            play("rush")
        end
        if since % 4 < 2 then npc:SetColor(Color(1, 1, 1, 1, 0.5, 0.4, 0), 2, 2, false, false) end
        if since >= param("rush", "windup", rage) then
            r.phase, r.start = "dash", t
        end
        return false
    end
    -- the dash
    npc.Velocity = r.dir * param("rush", "speed", rage)
    walkFrame(sprite, r.dir, since)
    if since % param("rush", "drop", rage) == 0 then
        coin(npc, npc.Position, Vector(0, 0), "trail",
            { split = Game():GetFrameCount() + param("rush", "split", rage), dir = r.dir,
                splitSpeed = param("rush", "splitSpeed", rage), greed = EntityPtr(npc) })
    end
    local stopped = since >= param("rush", "longest", rage)
        or (since > 2 and type(npc.CollidesWithGrid) == "function" and npc:CollidesWithGrid())
    if not stopped then return false end
    npc.Velocity = Vector(0, 0)
    r.dash = r.dash + 1
    if r.dash >= param("rush", "dashes", rage) then return true end
    r.phase, r.start, r.told = "windup", t, false
    return false
end

-- ------------------------------------------------------------------ the run
local function runOf(npc)
    local hash = GetPtrHash(npc)
    local run = runs[hash]
    if not run then
        local rng = RNG()
        rng:SetSeed(math.max(1, npc.InitSeed or 1), 35)
        run = { rng = rng, count = 0, restUntil = 0 }
        runs[hash] = run
    end
    return run
end

-- What comes next (user requests 2026-12-03: "같은 패턴은 최대한 같이 쓰지말고",
-- then "패턴도 최대한 같은패턴 사용하지말고 다양하게"): never anything sharing a
-- pattern with the last one (a combo shares its own two), one never picked
-- first, otherwise one of the half picked longest ago, at random. Simulated on
-- 300 seeds of 60 picks each: every pattern comes about as often as the others
-- and none comes back with only one other between.
local function partsOf(name, combos)
    local parts = { name }
    local combo = combos and combos[name]
    if combo then
        for _, part in ipairs(combo) do parts[#parts + 1] = part end
    end
    return parts
end

local function noteChoice(run, name, combos)
    run.picks = (run.picks or 0) + 1
    run.shown = run.shown or {}
    run.shown[name] = run.picks
    run.lastParts = {}
    for _, part in ipairs(partsOf(name, combos)) do run.lastParts[part] = true end
end

local function sharesLast(run, name, combos)
    if not run.lastParts then return false end
    for _, part in ipairs(partsOf(name, combos)) do
        if run.lastParts[part] then return true end
    end
    return false
end

local function pickVaried(run, list, combos)
    run.shown = run.shown or {}
    local all, cands, seen = {}, {}, {}
    for _, name in ipairs(list) do
        if not seen[name] then
            seen[name] = true
            local entry = { name = name, at = run.shown[name] or -1, key = run.rng:RandomFloat() }
            all[#all + 1] = entry
            if not sharesLast(run, name, combos) then cands[#cands + 1] = entry end
        end
    end
    if #cands == 0 then
        for _, entry in ipairs(all) do
            if entry.name ~= run.last then cands[#cands + 1] = entry end
        end
        if #cands == 0 then cands = all end
    end
    local fresh = {}
    for _, entry in ipairs(cands) do
        if entry.at < 0 then fresh[#fresh + 1] = entry end
    end
    local from = fresh
    if #fresh == 0 then
        table.sort(cands, function(a, b)
            if a.at ~= b.at then return a.at < b.at end
            return a.key < b.key
        end)
        from = {}
        for i = 1, math.max(1, math.ceil(#cands / 2)) do from[i] = cands[i] end
    end
    local name = from[run.rng:RandomInt(#from) + 1].name
    noteChoice(run, name, combos)
    return name
end

local function choose(run)
    if run.forced then
        local name = run.forced
        run.forced = nil
        noteChoice(run, name, G.data.combos)
        return name
    end
    local list = {}
    for _, name in ipairs(G.data.patterns) do list[#list + 1] = name end
    for _, name in ipairs(G.data.comboOrder) do list[#list + 1] = name end
    return pickVaried(run, list, G.data.combos)
end

local function begin(npc, run, name)
    run.pattern, run.t, run.count = name, 0, run.count + 1
    run.patternRage = run.rage == true
    run.angle = run.rng:RandomFloat() * 360
    run.dir = run.rng:RandomInt(2) == 0 and 1 or -1
    run.rush = nil
    G.evidence[name] = G.evidence[name] + 1
    ConchBlessing.printDebug("[Plunder] Greed: %s%s", name, run.rage and " (rage)" or "")
end

local function start(npc, run, name)
    run.last = name
    local combo = G.data.combos[name]
    if combo then
        G.evidence[name] = G.evidence[name] + 1
        run.queue = { table.unpack(combo, 2) }
        begin(npc, run, combo[1])
    else
        run.queue = nil
        begin(npc, run, name)
    end
end

-- A part is over: the combo's next part after a pause, else back to walking
-- with a rest.
local function finish(npc, run, frame)
    run.pattern = nil
    npc.Velocity = Vector(0, 0)
    if run.queue and #run.queue > 0 then
        run.linkTo = table.remove(run.queue, 1)
        run.linkUntil = frame + G.data.link
        G.evidence.links = G.evidence.links + 1
        play("link")
        flash(npc, 0.6, 0.5, 0.1)
        return
    end
    run.queue = nil
    npc.State = MOVE
    npc.StateFrame = 0
    npc:GetSprite().FlipX = false
    run.restUntil = frame + (run.rage and G.data.rageRest or G.data.rest)
end

local function checkRage(npc, run)
    if run.rage or (npc.MaxHitPoints or 0) <= 0 then return end
    if npc.HitPoints <= npc.MaxHitPoints * G.data.rageAt then
        run.rage = true
        G.evidence.rage = G.evidence.rage + 1
        npc:SetColor(Color(1, 1, 1, 1, 0.8, 0, 0), 12, 3, true, false)
        play("rage")
        ConchBlessing.printDebug("[Plunder] Greed rages")
    end
end

function G.onPreNpcUpdate(_, npc)
    if npc.Variant ~= 0 or not bound.isOurs(npc) then return nil end
    local frame = Game():GetFrameCount()
    local run = runOf(npc)
    checkRage(npc, run)
    if run.rage then npc:SetColor(Color(1, 0.6, 0.6, 1, 0.2, 0, 0), 2, 1, false, false) end
    if run.linkTo then
        -- the pause between a combo's two parts: he holds his pose
        npc.Velocity = Vector(0, 0)
        frameOf(npc:GetSprite(), "Attack02", 0)
        if frame < run.linkUntil then return true end
        local name = run.linkTo
        run.linkTo = nil
        begin(npc, run, name)
    elseif not run.pattern then
        local resting = frame < run.restUntil
        if run.forced == nil and (resting or run.hold) then
            -- no summon while he rests (or a bench holds him): he walks on
            if npc.State == SUMMON then
                npc.State = MOVE
                npc.StateFrame = 0
                G.evidence.rested = G.evidence.rested + 1
            end
            return nil
        end
        local wants = npc.State == SUMMON or run.forced ~= nil or (run.rage and npc.State == MOVE)
        if not wants then return nil end
        start(npc, run, choose(run))
    end
    run.t = run.t + 1
    current = run.pattern
    -- a pattern keeps the rage it began with; a rage reached mid-pattern
    -- counts from the next one (as the Fallen and Satan do, 2026-12-03)
    local rage = run.rage
    if run.patternRage ~= nil then run.rage = run.patternRage end
    local done = PATTERNS[run.pattern](npc, run, run.t)
    run.rage = rage
    current = nil
    if done then finish(npc, run, frame) end
    return true
end

-- ------------------------------------------------------------------ the update
local function steer(record, frame)
    local p = live(record.ptr)
    p = p and p:ToProjectile()
    if not p then return false end
    local age = frame - record.born
    if age > G.data.life then
        p:Remove()
        return false
    end
    if farOut(p) then
        p:Remove()
        return false
    end
    keepColour(p, record.colour)
    if age < 1 then return true end -- a shot flies its first update as fired
    if record.kind == "boomerang" then
        if age < record.back then
            p.Velocity = p.Velocity * record.slow
        elseif age == record.back then
            local greed = live(record.greed)
            local home = greed and greed.Position or p.Position + p.Velocity
            p.Velocity = towards(p.Position, home) * record.backSpeed
            play("back")
        end
    elseif record.kind == "trail" and frame >= record.split then
        local side = Vector(-record.dir.Y, record.dir.X) * record.splitSpeed
        local greed = live(record.greed)
        current = "rush"
        coin(greed, p.Position, side)
        coin(greed, p.Position, side * -1)
        current = nil
        play("split")
        p:Remove()
        return false
    end
    return true
end

local function markSpot(at)
    local mark = Isaac.Spawn(EntityType.ENTITY_EFFECT, TARGET, 0, at, Vector(0, 0), nil)
    G.evidence.marks = G.evidence.marks + 1
    return mark and EntityPtr(mark) or nil
end

local function rainWave(wave, frame)
    local greed = live(wave.greed)
    if not greed then return end
    local room = Game():GetRoom()
    local player = targetOf(greed:ToNPC() or greed)
    local rng = RNG()
    rng:SetSeed(math.max(1, wave.seed), 35)
    local spots = { player.Position, player.Position + player.Velocity * param("rain", "lead", wave.rage) }
    local marks = param("rain", "marks", wave.rage)
    while #spots < marks do
        local spread = param("rain", "spread", wave.rage)
        spots[#spots + 1] = player.Position + Vector(rng:RandomFloat() * 2 - 1, rng:RandomFloat() * 2 - 1) * spread
    end
    for i = 1, marks do
        local at = room:GetClampedPosition(spots[i], 20)
        drops[#drops + 1] = { at = frame + param("rain", "warn", wave.rage), x = at.X, y = at.Y, mark = markSpot(at) }
    end
    play("marks")
end

local function dropBomb(drop)
    local mark = drop.mark and drop.mark.Ref
    if mark and mark:Exists() then mark:Remove() end
    local npc = Isaac.Spawn(ULTRA_COIN, BOMB_COIN, 0, Vector(drop.x, drop.y), Vector(0, 0), nil)
    if not npc then return end
    if bound.mark then bound.mark(npc) end
    minions[#minions + 1] = EntityPtr(npc)
    G.evidence.bombs = G.evidence.bombs + 1
end

-- Run from Plunder's MC_POST_UPDATE.
-- His own three-shot attack comes out as coins (plunder.lua); they pass
-- rocks and walls like the rest.
local function adoptShots(frame)
    if next(runs) == nil or type(Isaac.FindByType) ~= "function" then return end
    for _, e in ipairs(Isaac.FindByType(PROJECTILE, COIN)) do
        local data = e:GetData()
        if not data.__ConchBlessingPlunderCoin and e.SpawnerEntity and bound.isOurs(e.SpawnerEntity) then
            data.__ConchBlessingPlunderCoin = true
            local p = e:ToProjectile()
            if p then
                shots[#shots + 1] = { ptr = EntityPtr(p), kind = "own", born = frame, colour = passRocks(p) }
            end
        end
    end
end

function G.update(frame)
    adoptShots(frame)
    if #shots > 0 then
        local keep = {}
        for _, record in ipairs(shots) do
            if steer(record, frame) then keep[#keep + 1] = record end
        end
        shots = keep
    end
    if #waves > 0 then
        local keep = {}
        for _, wave in ipairs(waves) do
            if frame >= wave.at then rainWave(wave, frame) else keep[#keep + 1] = wave end
        end
        waves = keep
    end
    if #drops > 0 then
        local keep = {}
        for _, drop in ipairs(drops) do
            if frame >= drop.at then dropBomb(drop) else keep[#keep + 1] = drop end
        end
        drops = keep
    end
end

-- The fight is over (won, or the room left): every coin, mark and bomb coin
-- of his goes with it.
function G.clear()
    for _, record in ipairs(shots) do
        local p = record.ptr and record.ptr.Ref
        if p and p:Exists() then p:Remove() end
    end
    for _, drop in ipairs(drops) do
        local mark = drop.mark and drop.mark.Ref
        if mark and mark:Exists() then mark:Remove() end
    end
    for _, ptr in ipairs(minions) do
        local npc = ptr.Ref
        if npc and npc:Exists() then npc:Remove() end
    end
    runs, shots, waves, drops, minions, soundFrame = {}, {}, {}, {}, {}, {}
end

G._test = {
    bound = function() return bound end,
    runs = function() return runs end,
    shots = function() return shots end,
    drops = function() return drops end,
    waves = function() return waves end,
    minions = function() return minions end,
    -- the next pattern or combo this Greed starts, whatever the engine picks
    force = function(npc, name) runOf(npc).forced = name end,
    -- a bench holds him: only forced patterns run
    hold = function(npc, on) runOf(npc).hold = on end,
    patterns = PATTERNS,
    pickVaried = pickVaried,
}

return G
