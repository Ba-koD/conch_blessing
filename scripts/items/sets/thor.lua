local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/systems/thor_set.md
-- The Thor set: Mjolnir, Megingjord and Jarngreipr, one each. It is ISP's
-- (Item Synergy Plus) kind of set, registered from here through ISP's external
-- API (`ISP_API_QUEUE`, `RegisterSet`); ISP's code is never touched. Every
-- effect is gated by `ISP:IsSetComplete`, so ISP's Codex switch, seals and
-- global switch work on it; without ISP the set is off.
--
-- With the set: flight and range x1.5; Mjolnir's bolts deal 5x the holder's
-- damage instead of 3x; every swing calls lightning (Mjolnir asks `always`);
-- a swing's bolt chains on, drawn as the planted hammer's current, to the
-- nearest enemy its chain has not struck, every hop (Mjolnir calls `struck`
-- after each bolt); and the
-- surge: lightning damage fills a gauge, and a full gauge
-- drains in 3 s while every bolt strikes twice, lightning damage meanwhile
-- filling it again, and lightning falls on every enemy in the room three
-- times a second (a volley that fills no gauge). During the surge the holder
-- cannot die; one left with no health when it ends dies then (Berserk!'s
-- rule, our own code).
--
-- The look, as picked in docs/previews/thor-set/look-preview.html: Mjolnir's
-- club wears Stormbreaker (Mjolnir's `sheetOf`); the set's costume
-- (costume.py) gives the eyes their sky-blue glow (E2), a red braided beard
-- (B2), a red cape and silver armour (C2); the eyes crackle and leave a trail
-- of light, every step leaves a crackling footprint (U3), a bar beside the
-- head shows the gauge (G2), and in the surge bolts coil round the body (U5),
-- the room darkens and lightning from the sky strikes the holder now and
-- then. ISP's mod-costume switch hides all of it but the hammer.
local DamageProvenance = require("scripts.lib.damage_provenance")
local RunSaveCache = require("scripts.lib.run_save_cache")
local Sound = require("scripts.lib.sound_volume")
local Locale = require("scripts.locale.init")
local definitions = require("scripts.entities.definitions")

local T = {}
ConchBlessing.thor = T

T.KEY = "CONCH_BLESSING_THOR"
local MJOLNIR = Isaac.GetItemIdByName("Mjolnir")
local MEGINGJORD = Isaac.GetItemIdByName("Megingjord")
local JARNGREIPR = Isaac.GetItemIdByName("Jarngreipr")
local SAVE_KEY = "thorSet"
local STAT_SOURCE = "ThorSet"
local PIXEL_ANM2 = "gfx/effects/conch_upgrade_pixel.anm2"
-- The set's costume (costume.py) marks each eye's middle with these nulls.
local EYE_NULLS = { "ConchThorEyeL", "ConchThorEyeR" }
local CALL_SOUND = "Conch Dragon Thunder"
local BOLT_SOUND = "Conch Dragon Bolt" -- Mjolnir's
local FIELD_DEPTH = -100000 -- the footprints' field draws before every other entity

T.data = {
    boltDamage = 5,           -- of the holder's damage, instead of Mjolnir's 3 (user: "번개 5배피해")
    range = 1.5,              -- user: "1.5배"
    -- How far a bolt reaches on to the next enemy: 120 screen px (185 world
    -- units) at the base TearRange 260, in proportion to the holder's range
    -- (user: "번개닿는거리는 사거리비례").
    chainReach = 185,
    chainBaseRange = 260,
    chainEvery = 3,           -- updates from one hop of a chain to the next
    currentTicks = 8,         -- updates a hop's current shows (Mjolnir's `addHop`)
    -- The gauge: this much lightning damage fills it on a floor, twice
    -- Berserk!'s charge (240 + 80 x the stage; user: "번개 게이지 좀 더 많이
    -- 채워야하게 할 수 있나?"); full, it drains in `surgeTicks`. Short of full,
    -- `gaugeRest` updates after the last lightning damage it starts to fall,
    -- what is left gone in `gaugeFadeTicks` (user: "서서히 감소되도록", then
    -- "더 빨리게 줄어들게해줘. 2초간 타격 없으면 2초만에 다 줄어들게").
    gaugeBase = 240,
    gaugePerStage = 80,
    gaugeRest = 60,
    gaugeFadeTicks = 60,
    surgeTicks = 90,          -- 3 s; it was 5 before the volley (user: "폭주 감소수치를 빠르게 떨구게")
    -- In the surge a bolt falls on every enemy in the room every `volleyEvery`
    -- updates, 3 a second (user: "방 전체에 폭주시간동안 번개를 무자비하게"; they
    -- thought of 5 and asked for advice: Mjolnir's bolt shows 14 updates, so at
    -- 5 a second the strikes on one enemy run together), each struck once, with
    -- one quiet sound a volley; it fills no gauge (user: "폭주게이지 충전하는데
    -- 쓰지말고") and goes on nowhere.
    volleyEvery = 10,
    volleyVolume = 0.35,
    secondStrike = 5,         -- updates from a bolt to its second strike in the surge
    callEvery = 75,           -- updates between the calls from the sky in the surge
    -- The surge opens at once: `openBolts` bolts strike the holder together,
    -- Mjolnir's thunder ring goes out from them, and the coils wrap the body
    -- (user: "동시에 번개 몇개가 나한테 치고 충격파 일어나면서 폭주모드
    -- 들어가는건데 번개휘감으면서"). The set's completion plays the same, the
    -- ring touching nothing and the coils for `completeWrap` updates (user:
    -- "세트 완성 이펙트도 이런식으로 가능한가?").
    openBolts = 4,
    openSpread = 14,          -- world units the outer bolts land off the holder's centre
    completeWrap = 45,
    callVolume = 0.5,
    darkness = 0.45,          -- Game:Darken while the surge lasts, renewed every `darkEvery`
    darkEvery = 5,
    flashTicks = 3,           -- render frames of the white flash as the surge starts
    flashAlpha = 0.4,
    -- The look (the preview's numbers, in screen px).
    trailLength = 9,          -- updates of the eyes' trail
    -- Footprints (U3), always with the set: one every `stepEvery` updates while
    -- the holder moves faster than `stepSpeed`, crackling for `crackleTicks`,
    -- a scorch gone after `stepLife`.
    stepEvery = 7,
    stepSpeed = 0.5,
    stepLife = 45,
    crackleTicks = 16,
    scorch = { 22 / 255, 16 / 255, 20 / 255 },
    coilStrands = 4,          -- the surge's coils (U5; user: "너무 많다 좀 줄여도될듯")
    crackleStrands = 3,       -- the surge's crackle round each hammer's head
    gaugeHeight = 16,
    gaugeOffset = { -15, -33 }, -- the bar's top left from the feet (left of the head)
    -- 진's lightning colours (as Mjolnir's), light to deep.
    core = { 236 / 255, 250 / 255, 1 },
    light = { 150 / 255, 224 / 255, 1 },
    mid = { 98 / 255, 196 / 255, 1 },
    deep = { 40 / 255, 112 / 255, 222 / 255 },
    empty = { 26 / 255, 32 / 255, 50 / 255 },
    ink = { 8 / 255, 0, 0 },
}

-- ------------------------------------------------------------------ state
local states = {}     -- player hash -> { gauge, surge, doomed, doomHealth, trail, ... }
local links = {}      -- chain hops waiting: { owner, from, target, struck, at, scale }
local seconds = {}    -- the surge's second strikes waiting: { owner, target, at, scale }
local flash = 0       -- render frames of white flash left
local steps = {}      -- this room's footprints: { at, t, dx }, oldest first
local field = nil     -- EntityPtr to the room's field effect, which draws them
local volleys = 0     -- volleys struck (the benches read it)
local openings = 0    -- openings played: the surge's and the completion's (the benches read it)
local crackled = 0    -- hammer heads the surge's crackle was drawn round (the benches read it)

-- Whether the coils wrap the holder: in the surge, or for a while after the
-- set's completion.
local function wrapped(st)
    return st and (st.surge or (st.wrapUntil and Game():GetFrameCount() < st.wrapUntil)) or false
end

-- A steady pseudo-random 0..1 for `n` (the look's flicker, the opening's spots).
local function hash01(n)
    local x = math.sin(n * 12.9898 + 78.233) * 43758.5453
    return x - math.floor(x)
end

local function isp()
    local api = rawget(_G, "ISP")
    if type(api) == "table" and type(api.IsSetComplete) == "function" then return api end
    return nil
end
T.isp = isp

-- The members' EID line about the set (user: "ISP가 감지 되지 않으면 ISP 모드
-- 설치시 세트 추가"): only without ISP; with it ISP's own member line shows the set.
ConchBlessing.EIDDynamicTokens = ConchBlessing.EIDDynamicTokens or {}
ConchBlessing.EIDDynamicTokens.THOR_ISP = function()
    if isp() then return "" end
    return Locale.text("ui.thor.isp_missing")
end

local completeCache, completeFrame = {}, -1
-- The set's effect is on for `player` (ISP's effect gate), read once a game frame.
function T.active(player)
    if not player then return false end
    local api = isp()
    if not api then return false end
    local frame = Game():GetFrameCount()
    if frame ~= completeFrame then completeCache, completeFrame = {}, frame end
    local hash = GetPtrHash(player)
    local on = completeCache[hash]
    if on == nil then
        local ok, result = pcall(api.IsSetComplete, api, player, T.KEY)
        on = ok and result == true
        completeCache[hash] = on
    end
    return on
end

-- ISP's mod-costume switch for our drawn looks (API 2); on where it is missing.
local function lookShown()
    local api = isp()
    if not api or type(api.IsSetModCostumeEnabled) ~= "function" then return true end
    local ok, on = pcall(api.IsSetModCostumeEnabled, api, T.KEY)
    return not ok or on ~= false
end

local function acting(player)
    return player and player:Exists() and not player:IsDead()
        and not (type(player.IsCoopGhost) == "function" and player:IsCoopGhost())
end

local function stateOf(player)
    local hash = GetPtrHash(player)
    local st = states[hash]
    if not st then
        st = { gauge = 0, surge = false, trail = {}, owner = EntityPtr(player) }
        local save = RunSaveCache.player(player, false)
        local saved = save and save[SAVE_KEY]
        if type(saved) == "table" then st.gauge, st.surge = tonumber(saved.gauge) or 0, saved.surge == true end
        states[hash] = st
    end
    return st
end

local function save(player, st)
    local run = RunSaveCache.player(player, true)
    if type(run) ~= "table" then return end
    local row = run[SAVE_KEY]
    if type(row) ~= "table" then row = {}; run[SAVE_KEY] = row end
    row.gauge, row.surge = st.gauge, st.surge
end

function T.gaugeFull()
    local stage = Game():GetLevel():GetStage()
    return T.data.gaugeBase + T.data.gaugePerStage * math.max(1, stage)
end

local function eligible(npc)
    return npc ~= nil and npc:Exists() and not npc:IsDead() and npc:IsVulnerableEnemy()
        and not npc:HasEntityFlags(EntityFlag.FLAG_FRIENDLY)
end

-- ------------------------------------------------------------------ Mjolnir's bolts
-- Mjolnir's bolt damage with the set, or nil without it.
function T.boltDamage(player)
    if T.active(player) then return T.data.boltDamage end
    return nil
end

-- Swings always call lightning with the set (user: "세트의 항상 번개는 유지하고").
function T.always(player) return T.active(player) end

-- Stormbreaker's sheets (docs/previews/thor-set/stormbreaker.py --install):
-- the Idle sheet's blade leads the club's counter-clockwise swings (Swing,
-- SwingDown2), the turned-over one the clockwise ones (Swing2, SwingDown, and
-- the spins Mjolnir draws), so the blade always leads (user: "날 항상 휘두르는
-- 방향대로하는거지?").
T.sheets = { idle = "gfx/effects/conch_mjolnir_storm.png", clockwise = "gfx/effects/conch_mjolnir_storm_cw.png" }
local CLOCKWISE = { Swing2 = true, SwingDown = true, Spin = true }
-- Planted, Stormbreaker stands in the ground by its blade with the haft toward
-- 2 o'clock (user: "스톰 브레이커는 시계로 봤을때 2시방향으로 손잡이가 가게?
-- 날로 박혀있고?"): a picture of its own (stormbreaker.py --install), its pivot
-- under the blade, `sink` rows of it in the ground.
-- `head`: its head's centre from the pivot, for the surge's crackle.
T.planted = { anm2 = "gfx/effects/conch_mjolnir_storm_planted.anm2", animation = "Planted", sink = 3,
    head = { -0.5, -15 }, headSize = 1.3 }

-- The sheet `player`'s club wears in `animation` with the set, or nil.
function T.sheetFor(player, animation)
    if not T.active(player) then return nil end
    return CLOCKWISE[animation] and T.sheets.clockwise or T.sheets.idle
end

-- How `player`'s planted hammer looks with the set, or nil (Mjolnir's own).
function T.plantedFor(player)
    if not T.active(player) then return nil end
    return T.planted
end

function T.chainReach(player)
    local d = T.data
    return d.chainReach * math.max(0.1, (player.TearRange or d.chainBaseRange) / d.chainBaseRange)
end

-- The nearest enemy to `spot` its chain (`struck`) has not struck, within reach.
local function nextLink(player, spot, struck)
    local reach = T.chainReach(player)
    local best, bestDistance
    for _, e in ipairs(Isaac.FindInRadius(spot, reach + 80, EntityPartition.ENEMY)) do
        local npc = e:ToNPC()
        if eligible(npc) and not struck[GetPtrHash(npc)] then
            local distance = npc.Position:Distance(spot) - npc.Size
            if distance <= reach and (not bestDistance or distance < bestDistance) then
                best, bestDistance = npc, distance
            end
        end
    end
    return best
end

-- After each Mjolnir bolt (and with `npc` nil, a bolt on the floor at
-- `spot`): its damage fills the gauge; in the surge a first strike is struck
-- again; and a swing's bolt or a hop of its chain (`chain`) goes on to the
-- nearest enemy not yet struck, every time: the set's lightning is sure, so is
-- its chain (user: "토르세트 연쇄번개는 100%라니깐 그냥 휘둘러 친 경우 번개가 옆
-- 적에게 연쇄됩니다"); only a swing's chains (user: "\"휘두르는거에만\" 연쇄번개
-- 가능하게해"; it once went on from every bolt). `link` is
-- the chain's struck set when the bolt was a hop of one; `second` marks the
-- surge's second strike, which goes on nowhere.
function T.struck(player, npc, spot, damage, scale, link, second, chain)
    if not T.active(player) then return end
    local d = T.data
    local st = stateOf(player)
    local full = T.gaugeFull()
    if damage and damage > 0 then
        st.gauge = math.min(full, st.gauge + damage)
        st.dirty, st.gainAt, st.fallStep = true, Game():GetFrameCount(), nil
    end
    if second then return end
    local now = Game():GetFrameCount()
    if st.surge and npc then
        seconds[#seconds + 1] = { owner = EntityPtr(player), target = EntityPtr(npc), at = now + d.secondStrike,
            scale = scale }
    end
    if not chain then return end
    local struck = link or {}
    if npc then struck[GetPtrHash(npc)] = true end
    local nextOne = nextLink(player, spot, struck)
    if nextOne then
        struck[GetPtrHash(nextOne)] = true
        links[#links + 1] = { owner = EntityPtr(player), from = Vector(spot.X, spot.Y), target = EntityPtr(nextOne),
            struck = struck, at = now + d.chainEvery, scale = scale }
    end
end

local function mjolnir() return ConchBlessing.mjolnir end

local function runLinks(now)
    local mj = mjolnir()
    local keep = {}
    for _, row in ipairs(links) do
        if row.at > now then
            keep[#keep + 1] = row
        else
            local owner = row.owner.Ref and row.owner.Ref:ToPlayer()
            local npc = row.target.Ref and row.target.Ref:ToNPC()
            if owner and acting(owner) and eligible(npc) and mj and mj.strike then
                if mj.addHop then mj.addHop(row.from, npc, T.data.currentTicks) end
                mj.strike(owner, npc, row.scale, row.struck)
            end
        end
    end
    links = keep
    keep = {}
    for _, row in ipairs(seconds) do
        if row.at > now then
            keep[#keep + 1] = row
        else
            local owner = row.owner.Ref and row.owner.Ref:ToPlayer()
            local npc = row.target.Ref and row.target.Ref:ToNPC()
            if owner and acting(owner) and eligible(npc) and mj and mj.strike then
                mj.strike(owner, npc, row.scale, nil, true)
            end
        end
    end
    seconds = keep
end

-- ------------------------------------------------------------------ stats
local function syncStats(player, on)
    local um = ConchBlessing.stats and ConchBlessing.stats.unifiedMultipliers
    if not um or type(um.SetPlayerMultiplier) ~= "function" then return end
    local st = stateOf(player)
    if st.statsOn == on then return end
    st.statsOn = on
    if on then
        um:SetPlayerMultiplier(player, STAT_SOURCE, "Range", T.data.range, "Thor set")
    elseif type(um.RemovePlayerMultiplier) == "function" then
        um:RemovePlayerMultiplier(player, STAT_SOURCE, "Range")
    end
    if um.QueueCacheUpdate then um:QueueCacheUpdate(player, "Range") end
    if um.SaveToSaveManager then um:SaveToSaveManager(player) end
    player:AddCacheFlags(CacheFlag.CACHE_FLYING)
    player:EvaluateItems()
end

function T.onEvaluateCache(_, player, flag)
    if flag == CacheFlag.CACHE_FLYING and T.active(player) then player.CanFly = true end
end

-- ------------------------------------------------------------------ the surge
local function healthOf(player)
    return player:GetHearts() + player:GetSoulHearts() + player:GetBoneHearts() * 2 + player:GetEternalHearts()
end

local function call(player)
    local mj = mjolnir()
    if mj and mj.addBolt then mj.addBolt(player.Position) end
    local id = Isaac.GetSoundIdByName and Isaac.GetSoundIdByName(CALL_SOUND)
    if type(id) == "number" and id > 0 then SFXManager():Play(id, Sound.volume(T.data.callVolume), 0, false, 1) end
end

-- The opening: `openBolts` bolts strike the holder at once, one on them and
-- the rest round them, the thunder ring goes out (`harmless`: drawn only),
-- and the room flashes white.
local function opening(player, harmless)
    local mj = mjolnir()
    local d = T.data
    if mj and mj.addBolt then
        local turn = hash01(Game():GetFrameCount() * 1.7) * math.pi * 2
        for i = 0, d.openBolts - 1 do
            local a = turn + (i - 1) / math.max(1, d.openBolts - 1) * math.pi * 2
            local spread = i == 0 and 0 or d.openSpread
            mj.addBolt(player.Position + Vector(math.cos(a), math.sin(a) * 0.6) * spread)
        end
    end
    if mj and mj.thunderRing then mj.thunderRing(player, 1, harmless) end
    flash = d.flashTicks
    openings = openings + 1
end

local function startSurge(player, st)
    st.surge, st.surgeAt, st.dirty = true, Game():GetFrameCount(), true
    opening(player, false)
end


-- The surge's volley: a bolt on every enemy in the room, struck once and
-- quietly through Mjolnir's own strike (`volley`), one sound for them all.
local function volley(player)
    local mj = mjolnir()
    if not (mj and mj.strike) then return 0 end
    local n = 0
    for _, entity in ipairs(Isaac.GetRoomEntities()) do
        local npc = entity:ToNPC()
        if eligible(npc) then
            mj.strike(player, npc, 1, nil, nil, true)
            n = n + 1
        end
    end
    volleys = volleys + 1
    local id = n > 0 and Isaac.GetSoundIdByName and Isaac.GetSoundIdByName(BOLT_SOUND)
    if type(id) == "number" and id > 0 then SFXManager():Play(id, Sound.volume(T.data.volleyVolume), 0, false, 1) end
    return n
end

-- The death the surge held off (the benches watch it here).
function T.kill(player) player:Kill() end

local function endSurge(player, st)
    st.surge, st.surgeAt, st.dirty = false, nil, true
    st.gauge = 0
    if st.doomed then
        st.doomed, st.doomHealth = nil, nil
        T.kill(player)
    end
end

local function updateSurge(player, st, now)
    local d = T.data
    local full = T.gaugeFull()
    if not st.surge then
        if st.gauge >= full then startSurge(player, st) return end
        -- short of full, once lightning has stopped (`gaugeRest`), what is
        -- left falls away evenly in `gaugeFadeTicks`
        st.gainAt = st.gainAt or now
        if st.gauge > 0 and now - st.gainAt >= d.gaugeRest then
            st.fallStep = st.fallStep or st.gauge / d.gaugeFadeTicks
            st.gauge, st.dirty = math.max(0, st.gauge - st.fallStep), true
            if st.gauge <= 0 then st.fallStep = nil end
        end
        return
    end
    st.gauge = st.gauge - full / d.surgeTicks
    st.dirty = true
    if st.doomed then
        local health = healthOf(player)
        if st.doomHealth == nil then st.doomHealth = health
        elseif health > st.doomHealth then st.doomed, st.doomHealth = nil, nil end
    end
    if (now - (st.surgeAt or now)) % d.callEvery == 0 and now ~= st.surgeAt then call(player) end
    if (now - (st.surgeAt or now)) % d.volleyEvery == 0 and now ~= st.surgeAt then volley(player) end
    if now % d.darkEvery == 0 then Game():Darken(d.darkness, d.darkEvery + 2) end
    if st.gauge <= 0 then endSurge(player, st) end
end

-- Whether a hit of `amount` half hearts leaves `player` with no health: soul,
-- red and eternal hearts take it, and while a bone heart is left it breaks
-- instead (the last one, empty, with nothing else, is the end too).
function T.lethal(player, amount)
    local rest = player:GetHearts() + player:GetSoulHearts() + player:GetEternalHearts()
    local bones = player:GetBoneHearts()
    if bones > 0 then return rest == 0 and bones == 1 end
    return rest <= amount
end

-- During the surge the holder lives on through a killing blow: the blow is
-- taken away before it lands (with a moment of invincibility), and with no
-- health gained back when the surge ends, they die then. Cancelling the death
-- itself (MC_PRE_TRIGGER_PLAYER_DEATH) was a revive: the death animation
-- played (`cb test mjolnir thor_surge`: "test player died"), and REPENTOGON
-- warns it can cost the run its save.
function T.onPlayerDamage(_, entity, amount, flags)
    local player = entity and entity:ToPlayer()
    if not player then return nil end
    local st = states[GetPtrHash(player)]
    if not (st and st.surge and T.active(player)) then return nil end
    if not T.lethal(player, amount) then return nil end
    if not st.doomed then st.doomed, st.doomHealth = true, nil end
    player:SetMinDamageCooldown(60)
    return false
end

-- ------------------------------------------------------------------ footprints
local fieldVariant = -1
if type(Isaac.GetEntityVariantByName) == "function" and definitions.THOR_FIELD then
    local ok, value = pcall(Isaac.GetEntityVariantByName, definitions.THOR_FIELD.name)
    if ok and type(value) == "number" and value > 0 then fieldVariant = value end
end

local function fieldEntity()
    local effect = field and field.Ref
    if effect and effect:Exists() then return effect end
    return nil
end

-- The room's one field, kept on the first player (where the camera looks, so
-- the engine never leaves it undrawn), drawn before everything else.
local function keepField()
    if fieldVariant <= 0 then return end
    local player = Isaac.GetPlayer(0)
    local at = player and player.Position or Game():GetRoom():GetCenterPos()
    local effect = fieldEntity()
    if not effect then
        effect = Isaac.Spawn(EntityType.ENTITY_EFFECT, fieldVariant, 0, at, Vector.Zero, nil)
        effect = effect and effect:ToEffect()
        if not effect then return end
        effect.DepthOffset = FIELD_DEPTH
        effect.Color = Color(1, 1, 1, 0) -- its own picture stays unseen; it draws the footprints
        field = EntityPtr(effect)
    end
    effect.Position, effect.Velocity = at, Vector.Zero
end

-- A footprint where a moving holder steps, every `stepEvery` updates, left
-- and right of the feet in turn (user: "기본은 번개발자국에").
local function footprint(player, st, now)
    local d = T.data
    if player.Velocity:Length() < d.stepSpeed then return end
    if st.lastStep and now - st.lastStep < d.stepEvery then return end
    st.lastStep, st.stepRight = now, not st.stepRight
    steps[#steps + 1] = { at = Vector(player.Position.X, player.Position.Y), t = now, dx = st.stepRight and 3 or -4 }
end

local function ageSteps(now)
    local life = T.data.stepLife
    local keep = 1
    while steps[keep] and now - steps[keep].t > life do keep = keep + 1 end
    if keep > 1 then
        local rest = {}
        for i = keep, #steps do rest[#rest + 1] = steps[i] end
        steps = rest
    end
    if #steps > 0 then
        keepField()
    else
        local effect = fieldEntity()
        if effect then effect:Remove() end
        field = nil
    end
end

-- ------------------------------------------------------------------ update
local function release(player, st)
    if player then syncStats(player, false) end
    states[GetPtrHash(player)] = nil
end

function T.onUpdate()
    local game = Game()
    local now = game:GetFrameCount()
    for i = 0, game:GetNumPlayers() - 1 do
        local player = Isaac.GetPlayer(i)
        local hash = player and GetPtrHash(player)
        local on = player and acting(player) and T.active(player)
        local st = hash and states[hash]
        if on then
            st = st or stateOf(player)
            syncStats(player, true)
            if lookShown() then footprint(player, st, now) end
            updateSurge(player, st, now)
            if st.dirty then st.dirty = nil; save(player, st) end
        elseif st and st.statsOn then
            syncStats(player, false)
        end
    end
    runLinks(now)
    ageSteps(now)
end

-- ------------------------------------------------------------------ drawing
local art = {}
local function sprite(key, build)
    if art[key] == nil then
        local ok, s = pcall(build)
        art[key] = ok and s or false
    end
    return art[key] or nil
end

local function pixelSprite()
    return sprite("pixel", function()
        local s = Sprite()
        s:Load(PIXEL_ANM2, true)
        s:SetFrame("Idle", 0)
        return s
    end)
end

local shades = {}
local function shade(rgb, alpha)
    local level = math.max(0, math.min(16, math.floor(alpha * 16 + 0.5)))
    local row = shades[rgb]
    if not row then row = {}; shades[rgb] = row end
    local color = row[level]
    if not color then color = Color(rgb[1], rgb[2], rgb[3], level / 16); row[level] = color end
    return color
end

local function lineXY(pixel, ax, ay, bx, by, width)
    local dx, dy = bx - ax, by - ay
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.5 then
        pixel.Scale, pixel.Rotation = Vector(width, width), 0
        pixel:Render(Vector(ax, ay))
        return
    end
    pixel.Scale = Vector(length, width)
    pixel.Rotation = math.deg(math.atan(dy, dx))
    pixel:Render(Vector(ax, ay))
end

-- A jagged bolt from (ax, ay) to (bx, by): a glow under a bright core.
local function zig(pixel, ax, ay, bx, by, seed, rough, step, alpha, glow)
    local d = T.data
    local length = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
    local n = math.max(2, math.floor(length / step + 0.5))
    local nx, ny = -(by - ay) / math.max(length, 0.01), (bx - ax) / math.max(length, 0.01)
    local lx, ly = ax, ay
    for i = 1, n do
        local t = i / n
        local j = i < n and (hash01(seed + i * 7.3) - 0.5) * 2 * rough or 0
        local px, py = ax + (bx - ax) * t + nx * j, ay + (by - ay) * t + ny * j
        if glow > 0 then
            pixel.Color = shade(d.mid, alpha * glow)
            lineXY(pixel, lx, ly, px, py, 3)
        end
        pixel.Color = shade(d.core, alpha)
        lineXY(pixel, lx, ly, px, py, 1)
        lx, ly = px, py
    end
end

-- One pixel at (x, y).
local function dot(pixel, x, y)
    pixel.Rotation, pixel.Scale = 0, Vector(1, 1)
    pixel:Render(Vector(x, y))
end

-- A segment of a bolt: a `halo` glow under a `core` line.
local function seg(pixel, ax, ay, bx, by, core, halo, alpha, glow)
    pixel.Color = shade(halo, alpha * glow)
    lineXY(pixel, ax, ay, bx, by, 3)
    pixel.Color = shade(core, alpha)
    lineXY(pixel, ax, ay, bx, by, 1)
end

-- The footprints (U3; the preview's drawSteps): a small scorched oval, with
-- two short arcs crackling out of it while it is new and a spark now and then.
local SCORCH = { { -1, -1 }, { 0, -1 }, { 1, -1 }, { -2, 0 }, { -1, 0 }, { 0, 0 }, { 1, 0 }, { 2, 0 },
    { -1, 1 }, { 0, 1 }, { 1, 1 } }
local function drawSteps(pixel, offset, now)
    local d = T.data
    local tick = now // 2
    for _, s in ipairs(steps) do
        local age = now - s.t
        if age >= 0 and age <= d.stepLife then
            local a = 1 - age / d.stepLife
            local at = Isaac.WorldToRenderPosition(s.at) + offset
            local x, y = math.floor(at.X + 0.5) + s.dx, math.floor(at.Y + 0.5) + 1
            pixel.Color = shade(d.scorch, 0.7 * a)
            for _, c in ipairs(SCORCH) do dot(pixel, x + c[1], y + c[2]) end
            if age < d.crackleTicks then
                local k = 1 - age / d.crackleTicks
                for side = -1, 1, 2 do
                    zig(pixel, x, y, x + side * (4 + math.floor(hash01(tick + s.t + side) * 3)),
                        y - 1 - math.floor(hash01(tick * 1.7 + s.t) * 3), s.t * 3.7 + tick + side, 1.3, 2, k, 0.5)
                end
                if hash01(tick + s.t) > 0.4 then
                    pixel.Color = shade(d.core, k)
                    dot(pixel, x + math.floor((hash01(tick * 1.3 + s.t) - 0.5) * 8 + 0.5),
                        y - 2 - math.floor(hash01(tick + s.t * 2) * 4))
                end
            end
        end
    end
    pixel.Rotation, pixel.Scale, pixel.Color = 0, Vector(1, 1), Color(1, 1, 1, 1)
end

-- The surge's coils (U5; the preview's wrapStrand and drawWrap): strands of
-- lightning tangled round the body and the head, each a piece of a coil at
-- its own height, size and tilt, crawling a little while it lives, then gone
-- and born again elsewhere (user: "온몸에 번개가 머물고있다는느낌으로", "좀 더
-- 무질서하게 감싼모양으로"). Its near side (sin > 0 before the tilt) is drawn
-- after the player, its far side before them, dimmer, so it wraps round.
local function coil(n, now)
    local life = 7 + (n * 5) % 9
    local e, age = (now + n * 13) // life, (now + n * 13) % life
    local seed = n * 101.3 + e * 7.31
    local head = hash01(seed + 3.7) < 0.4
    return {
        age = age, life = life, seed = seed,
        cx = (hash01(seed + 7.4) - 0.5) * 6,
        cy = head and -24 + hash01(seed + 11.1) * 10 or -11 + hash01(seed + 11.1) * 10,
        rx = head and 11 + hash01(seed + 14.8) * 5 or 7 + hash01(seed + 14.8) * 5,
        ry = 2 + hash01(seed + 18.5) * 5,
        tilt = (hash01(seed + 22.2) - 0.5) * 1.6,
        th0 = hash01(seed + 25.9) * math.pi * 2,
        span = (0.25 + hash01(seed + 29.6) * 0.45) * math.pi * 2,
        crawl = (hash01(seed + 33.3) < 0.5 and -1 or 1) * (0.08 + hash01(seed + 37) * 0.12),
        rough = 1.2 + hash01(seed + 40.7) * 1.6,
        fork = hash01(seed + 44.4) < 0.3 and hash01(seed + 48.1) or -1,
    }
end

local function reflecting()
    local room = Game():GetRoom()
    return RenderMode ~= nil and type(room.GetRenderMode) == "function"
        and room:GetRenderMode() == RenderMode.RENDER_WATER_REFLECT
end

-- `count` strands of `make(n, now)` round `at`, their near or far side.
local function drawStrands(pixel, at, now, front, scale, count, make)
    local d = T.data
    local tick = now // 2
    for n = 0, count - 1 do
        local w = make(n, now)
        local a = (w.age == 0 or w.age == w.life - 1) and 0.5 or 1
        local count = math.max(4, math.floor(w.span / (math.pi * 2) * 16 + 0.5))
        local ct, st = math.cos(w.tilt), math.sin(w.tilt)
        local core, halo = front and d.core or d.light, front and d.mid or d.deep
        local alpha, glow = front and a or a * 0.45, front and 0.5 or 0.25
        local forkAt = w.fork >= 0 and math.floor(w.fork * (count + 1)) or -1
        local sparkAt = front and hash01(w.seed + tick * 2.9) > 0.6 and math.floor(hash01(w.seed + tick * 4.1) * (count + 1)) or -1
        local cx, cy = at.X + w.cx * scale.X, at.Y + w.cy * scale.Y
        local lx, ly, lnear
        for i = 0, count do
            local th = w.th0 + w.age * w.crawl + i / count * w.span
            local j = (hash01(w.seed + tick * 1.7 + i * 3.1) - 0.5) * 2 * w.rough
            local ex, ey = math.cos(th) * (w.rx + j * 0.5), math.sin(th) * w.ry + j * 0.8
            local px = math.floor(cx + (ex * ct - ey * st) * scale.X + 0.5)
            local py = math.floor(cy + (ex * st + ey * ct) * scale.Y + 0.5)
            local near = math.sin(th) > 0
            if i > 0 and lnear == front then seg(pixel, lx, ly, px, py, core, halo, alpha, glow) end
            if front and near and i == forkAt then
                local ang = math.atan(py - cy, px - cx) + (hash01(w.seed + tick) - 0.5) * 1.2
                local len = 3 + math.floor(hash01(w.seed + tick * 2.3) * 4)
                zig(pixel, px, py, px + math.cos(ang) * len, py + math.sin(ang) * len, w.seed + tick, 1, 2, a * 0.8, 0.4)
            end
            if near and i == sparkAt then
                pixel.Color = shade(d.core, a)
                dot(pixel, px + (hash01(w.seed + tick) > 0.5 and 1 or -1), py - 1 - math.floor(hash01(w.seed + tick * 6.3) * 2))
            end
            lx, ly, lnear = px, py, near
        end
    end
    pixel.Rotation, pixel.Scale, pixel.Color = 0, Vector(1, 1), Color(1, 1, 1, 1)
end

-- The weapon's crackle in the surge (user: "폭주중에는 무기에도 번개가
-- 감돌게해줘", "던질때도 포함이야 박혀있을때도그렇고"): smaller strands round
-- the head of each hammer, wherever it is drawn.
local function spark(n, now)
    local life = 5 + (n * 3) % 6
    local e, age = (now + n * 7) // life, (now + n * 7) % life
    local seed = n * 57.7 + e * 5.13
    return {
        age = age, life = life, seed = seed,
        cx = (hash01(seed + 2.1) - 0.5) * 4, cy = (hash01(seed + 4.3) - 0.5) * 4,
        rx = 6 + hash01(seed + 6.5) * 4, ry = 3 + hash01(seed + 8.7) * 3,
        tilt = (hash01(seed + 10.9) - 0.5) * 2.4,
        th0 = hash01(seed + 13.1) * math.pi * 2,
        span = (0.3 + hash01(seed + 15.3) * 0.4) * math.pi * 2,
        crawl = (hash01(seed + 17.5) < 0.5 and -1 or 1) * (0.1 + hash01(seed + 19.7) * 0.15),
        rough = 1 + hash01(seed + 21.9) * 1.2,
        fork = hash01(seed + 24.1) < 0.35 and hash01(seed + 26.3) or -1,
    }
end

-- Mjolnir calls this right after one of `player`'s hammers is drawn, held,
-- swung, thrown, spun, planted or flying home, with its head's place on the
-- screen, its size and a number of its own.
function T.crackle(player, head, scale, seed)
    player = player and player.ToPlayer and player:ToPlayer()
    if not (player and head) or not wrapped(states[GetPtrHash(player)]) or not lookShown() or reflecting() then return end
    local pixel = pixelSprite()
    if not pixel then return end
    crackled = crackled + 1
    local now = Game():GetFrameCount() + (seed or 0) * 11
    local size = Vector(scale or 1, scale or 1)
    drawStrands(pixel, head, now, false, size, T.data.crackleStrands, spark)
    drawStrands(pixel, head, now, true, size, T.data.crackleStrands, spark)
end

-- Where the player is drawn: their render position plus the render offset
-- the player render callbacks pass. The offset holds the room's scroll (in a
-- 2x2 room scrolled to its corner it was -338, -182; `cb test mjolnir
-- thor_look`), so it goes on WorldToRenderPosition, not WorldToScreen (which
-- has the scroll already: the gauge was drawn a scroll away from the body).
local function drawnAt(player, offset)
    local at = Isaac.WorldToRenderPosition(player.Position + player.PositionOffset)
    if offset then at = at + offset end
    return at
end

local function headOf(player)
    local s = player:GetSprite()
    local anim = type(s.GetOverlayAnimation) == "function" and s:GetOverlayAnimation() or ""
    local frame = type(s.GetOverlayFrame) == "function" and s:GetOverlayFrame() or 0
    return anim, frame
end

-- The eyes' middles on screen for the player drawn at `at`: where the engine
-- says the costume's eye nulls are in the head's current frame
-- (GetCostumeNullPos, the current frame with no direction given; measured by
-- `cb test mjolnir thor_look`). One where both nulls meet (a head turned
-- aside), none where they are hidden (the head turned away) or the costume is
-- off (ISP's mod-costume switch).
local function eyesAt(player, at)
    if type(player.GetCostumeNullPos) ~= "function" then return nil end
    local out = {}
    for _, name in ipairs(EYE_NULLS) do
        local ok, v = pcall(player.GetCostumeNullPos, player, name, true, Vector.Zero)
        if ok and v and (v.X ~= 0 or v.Y ~= 0) then
            local spot = Vector(at.X + v.X, at.Y + v.Y)
            if not out[1] or out[#out]:Distance(spot) > 0.5 then out[#out + 1] = spot end
        end
    end
    return out[1] and out or nil
end

-- The glow itself is the costume the engine draws; here E2's electric tails
-- (user: "E2로 해줄수있나 빛나는 눈?"): off each eye's outer top corner (3
-- out, 1.5 up from its middle) a short bolt outward and a little up, drawn
-- anew every 2 updates two times in three (in the surge nine in ten, longer).
local function drawEyes(player, at, st, now)
    local anim = headOf(player)
    local pixel = pixelSprite()
    local eyes = eyesAt(player, at)
    if not pixel or not eyes then return end
    local step = now // 2
    for i, e in ipairs(eyes) do
        local outer = #eyes == 2 and (i == 1 and -1 or 1) or (anim == "HeadLeft" and -1 or 1)
        if hash01(step * 1.7 + i * 5) > (st.surge and 0.1 or 0.33) then
            local sx, sy = e.X + outer * 3, e.Y - 1.5
            local len = 4 + math.floor(hash01(step + i) * (st.surge and 5 or 3))
            local ey = sy - 1 - math.floor(hash01(step * 2.3 + i) * 3)
            zig(pixel, sx, sy, sx + outer * len, ey, step * 9.7 + i, 1.2, 2, 0.95, 0.45)
        end
    end
    pixel.Color = Color(1, 1, 1, 1)
end

-- The light the eyes leave: a line through where each has been, fading to
-- its oldest end (world spots kept each update, drawn on the screen).
local function drawTrail(pixel, st)
    local d = T.data
    local trail = st.trail
    for i = 2, #trail do
        local a, b = trail[i - 1], trail[i]
        if a.anim == b.anim and #a.eyes == #b.eyes then
            local alpha = 0.12 + 0.75 * i / #trail
            for k = 1, #a.eyes do
                local p, q = Isaac.WorldToScreen(a.eyes[k]), Isaac.WorldToScreen(b.eyes[k])
                if p:Distance(q) >= 0.5 then
                    pixel.Color = shade(d.mid, alpha * 0.35)
                    lineXY(pixel, p.X, p.Y, q.X, q.Y, 3)
                    pixel.Color = shade(i > #trail - 2 and d.core or d.light, alpha)
                    lineXY(pixel, p.X, p.Y, q.X, q.Y, 1)
                end
            end
        end
    end
    pixel.Color = Color(1, 1, 1, 1)
end

-- The gauge (G2): a bar of 16 beside the head, filling from the bottom.
local function drawGauge(pixel, at, st, now)
    local d = T.data
    local h = d.gaugeHeight
    local bx, by = math.floor(at.X + d.gaugeOffset[1] + 0.5), math.floor(at.Y + d.gaugeOffset[2] + 0.5)
    local flick = st.surge and (now % 4 < 2)
    local fill = st.surge and (flick and d.core or d.light) or d.mid
    local top = st.surge and d.core or d.light
    pixel.Color = shade(d.ink, 1)
    lineXY(pixel, bx - 1, by - 1, bx - 1, by + h + 1, 1)
    lineXY(pixel, bx + 3, by - 1, bx + 3, by + h + 1, 1)
    lineXY(pixel, bx, by - 1, bx + 3, by - 1, 1)
    lineXY(pixel, bx, by + h, bx + 3, by + h, 1)
    local n = math.floor(h * math.max(0, math.min(1, st.gauge / T.gaugeFull())) + 0.5)
    pixel.Color = shade(d.empty, 1)
    if n < h then lineXY(pixel, bx, by, bx + 3, by, h - n) end
    if n > 0 then
        pixel.Rotation, pixel.Scale = 0, Vector(1, n)
        pixel.Color = shade(top, 1)
        pixel:Render(Vector(bx, by + h - n))
        pixel.Scale = Vector(2, n)
        pixel.Color = shade(fill, 1)
        pixel:Render(Vector(bx + 1, by + h - n))
    end
    if st.surge then
        pixel.Rotation, pixel.Scale = 0, Vector(1, 1)
        pixel.Color = shade(d.core, 1)
        pixel:Render(Vector(bx + 4, by + math.floor(hash01(now // 2) * h)))
    end
    pixel.Rotation, pixel.Scale, pixel.Color = 0, Vector(1, 1), Color(1, 1, 1, 1)
end

-- Before the player is drawn: the far side of the surge's coils.
function T.onPrePlayerRender(_, player, offset)
    if not player or not player.Visible or not T.active(player) or reflecting() or not lookShown() then return end
    local pixel = wrapped(states[GetPtrHash(player)]) and pixelSprite()
    if pixel then
        drawStrands(pixel, drawnAt(player, offset), Game():GetFrameCount(), false, player.SpriteScale, T.data.coilStrands, coil)
    end
end

-- After the player is drawn: the near side of the coils, the eyes' crackles
-- over the head and the gauge beside it.
function T.onPostPlayerRender(_, player, offset)
    if not player or not player.Visible or not T.active(player) or reflecting() then return end
    local st = stateOf(player)
    local now = Isaac.GetFrameCount()
    local at = drawnAt(player, offset)
    if lookShown() then
        if wrapped(st) then
            local pixel = pixelSprite()
            if pixel then drawStrands(pixel, at, Game():GetFrameCount(), true, player.SpriteScale, T.data.coilStrands, coil) end
        end
        drawEyes(player, at, st, now)
        -- the trail's spots, in the world, once an update
        local game = Game():GetFrameCount()
        if st.trailFrame ~= game then
            st.trailFrame = game
            local eyes = eyesAt(player, at)
            if eyes then
                local spots = {}
                for i, e in ipairs(eyes) do spots[i] = Isaac.ScreenToWorld(e) end
                st.trail[#st.trail + 1] = { anim = (headOf(player)), eyes = spots }
                while #st.trail > T.data.trailLength do table.remove(st.trail, 1) end
            else
                st.trail = {}
            end
        end
    end
    local pixel = pixelSprite()
    if not pixel then return end
    if lookShown() then drawTrail(pixel, st) end
    drawGauge(pixel, at, st, now)
end

-- The footprints, on the room's field (drawn before every other entity).
function T.onFieldRender(_, effect, offset)
    local own = fieldEntity()
    if not own or GetPtrHash(effect) ~= GetPtrHash(own) or #steps == 0 or reflecting() then return end
    local pixel = pixelSprite()
    if pixel then drawSteps(pixel, offset or Vector.Zero, Game():GetFrameCount()) end
end

-- The surge's flash (the chain's hops are Mjolnir's currents, `addHop`).
function T.onRoomRender()
    if flash <= 0 then return end
    local pixel = pixelSprite()
    if not pixel then return end
    local d = T.data
    if flash > 0 then
        pixel.Rotation = 0
        pixel.Scale = Vector(Isaac.GetScreenWidth(), Isaac.GetScreenHeight())
        pixel.Color = Color(214 / 255, 242 / 255, 1, d.flashAlpha * flash / d.flashTicks)
        pixel:Render(Vector(0, 0))
        flash = flash - 1
    end
    pixel.Rotation, pixel.Scale, pixel.Color = 0, Vector(1, 1), Color(1, 1, 1, 1)
end

-- ------------------------------------------------------------------ ISP
-- The set's text lives in the locales (ui.thor), given to ISP in each language.
local function loc(path)
    return { en_us = Locale.textIn("en", path), ko_kr = Locale.textIn("kr", path),
        urimal = Locale.textIn("urimal", path) }
end

-- `reason` "progress" is the set completed by taking its items; the run's
-- start or continue ("bootstrap") and the switches plays no opening.
local function onComplete(player, _, isComplete, reason)
    completeFrame = -1
    if player and player.ToPlayer then
        local p = player:ToPlayer()
        if p then
            p:AddCacheFlags(CacheFlag.CACHE_FLYING)
            p:EvaluateItems()
            if isComplete and reason == "progress" then
                stateOf(p).wrapUntil = Game():GetFrameCount() + T.data.completeWrap
                opening(p, true)
            end
        end
    end
    if not isComplete and player then
        local st = states[GetPtrHash(player)]
        if st and st.surge then st.surge, st.surgeAt, st.doomed, st.dirty = false, nil, nil, true end
    end
end

function T.definition()
    return {
        DisplayName = "Thor",
        DisplayNameLoc = loc("ui.thor.set_name"),
        AllowDuplicates = false,
        Threshold = 3,
        Items = { MJOLNIR, MEGINGJORD, JARNGREIPR },
        EIDKey = "ConchBlessingThor",
        -- The set's own icon (a lightning bolt, user: "토르 아이콘 그냥
        -- 번개모양으로"; docs/previews/thor-set/icons.py), in EID and as the
        -- Codex's set icon; without one ISP drew the mod's source puzzle piece
        -- (user: "토르 세트 아이콘이 전달이 안됐나?").
        -- The look (the glowing eyes, the red braided beard, the red cape and
        -- the silver armour): a null costume ISP puts on while the set is
        -- complete and takes off with its mod-costume switch; the engine draws
        -- it with the head and the body (docs/previews/thor-set/costume.py).
        Costume = "gfx/characters/conch_thor.anm2",
        EIDIcon = "ConchThorSet",
        EIDIconConfig = { ImagePath = "gfx/ui/conch_thor_set.png", Animation = "Idle", Frame = 0,
            Width = 16, Height = 16, LeftOffset = 0, TopOffset = -1 },
        Effects = { [3] = loc("ui.thor.set_effect") },
        -- the completion banner's line (user: "토르 세트는 천둥의 신!!")
        CompletionData = { FlavorTextLoc = loc("ui.thor.set_flavor") },
    }
end

local function setup(api)
    if (api.API_VERSION or 0) < 1 or MJOLNIR <= 0 or MEGINGJORD <= 0 or JARNGREIPR <= 0 then return end
    api:RegisterSet(T.KEY, T.definition())
    if type(api.RegisterSetModLook) == "function" then api:RegisterSetModLook(T.KEY) end
    if type(api.AddSetCallback) == "function" then
        if type(api.RemoveSetCallback) == "function" then api:RemoveSetCallback("complete", onComplete) end
        api:AddSetCallback("complete", onComplete, T.KEY)
    end
end
T.setup = setup

-- ISP loads after us (mods load by metadata name, ISP's starts with "[RGON]"):
-- the queue runs our setup once it has loaded, or at once if it already has.
if not T.queued then
    T.queued = true
    ISP_API_QUEUE = ISP_API_QUEUE or {}
    table.insert(ISP_API_QUEUE, { Mod = ConchBlessing, Setup = setup })
end

-- ------------------------------------------------------------------ resets
function T.onNewRoom()
    links, seconds, flash, steps, field = {}, {}, 0, {}, nil
    for _, st in pairs(states) do st.trail = {} end
end

function T.onGameStarted()
    states, links, seconds, flash, steps, field = {}, {}, {}, 0, {}, nil
    completeFrame = -1
end

function T.onGameExit()
    states, links, seconds, flash, steps, field = {}, {}, {}, 0, {}, nil
end

-- Flight and range go back as the module goes.
function T.onModUnload()
    for _, st in pairs(states) do
        local player = st.owner and st.owner.Ref and st.owner.Ref:ToPlayer()
        if player then
            st.statsOn = true
            syncStats(player, false)
        end
    end
    local effect = fieldEntity()
    if effect then effect:Remove() end
    states, links, seconds, flash, steps, field = {}, {}, {}, 0, {}, nil
end

local function add(id, fn, param)
    if type(id) ~= "number" then return end
    if param ~= nil then ConchBlessing:AddCallback(id, fn, param) else ConchBlessing:AddCallback(id, fn) end
end
if type(ConchBlessing.AddCallback) == "function" and ModCallbacks then
    -- late, so a hit another mod (or Jarngreipr's grab) cancels never reaches it
    if ModCallbacks.MC_ENTITY_TAKE_DMG and type(ConchBlessing.AddPriorityCallback) == "function" and CallbackPriority then
        ConchBlessing:AddPriorityCallback(ModCallbacks.MC_ENTITY_TAKE_DMG, CallbackPriority.LATE, T.onPlayerDamage, EntityType.ENTITY_PLAYER)
    else
        add(ModCallbacks.MC_ENTITY_TAKE_DMG, T.onPlayerDamage, EntityType.ENTITY_PLAYER)
    end
    add(ModCallbacks.MC_POST_UPDATE, T.onUpdate)
    add(ModCallbacks.MC_EVALUATE_CACHE, T.onEvaluateCache, CacheFlag.CACHE_FLYING)
    add(ModCallbacks.MC_PRE_PLAYER_RENDER, T.onPrePlayerRender)
    add(ModCallbacks.MC_POST_PLAYER_RENDER, T.onPostPlayerRender)
    if fieldVariant > 0 then add(ModCallbacks.MC_POST_EFFECT_RENDER, T.onFieldRender, fieldVariant) end
    add(ModCallbacks.MC_POST_ROOM_RENDER_ENTITIES or ModCallbacks.MC_POST_RENDER, T.onRoomRender)
    add(ModCallbacks.MC_POST_NEW_ROOM, T.onNewRoom)
    add(ModCallbacks.MC_POST_GAME_STARTED, T.onGameStarted)
    add(ModCallbacks.MC_PRE_GAME_EXIT, T.onGameExit)
    add(ModCallbacks.MC_PRE_MOD_UNLOAD, T.onModUnload)
end

-- Hooks for the offline tests and the `cb test` benches.
T._test = {
    state = function(player) return player and states[GetPtrHash(player)] end,
    links = function() return links end,
    seconds = function() return seconds end,
    nextLink = nextLink,
    eyesAt = eyesAt,
    steps = function() return steps end,
    field = fieldEntity,
    fieldVariant = function() return fieldVariant end,
    volleys = function() return volleys end,
    openings = function() return openings end,
    crackled = function() return crackled end,
    coil = coil,
}

return T
