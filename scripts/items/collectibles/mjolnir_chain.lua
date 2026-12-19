local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/items/mjolnir.md (Chain), docs/systems/thor_set.md
local Thor = require("scripts.items.sets.thor")
local Provenance = require("scripts.lib.damage_provenance")

-- Mjolnir's chain lightning. With Jacob's Ladder, and always with the Thor set
-- (user: "야곱의 사다리 + 묠니르는 연쇄번개 가능한거고 토르는 기본으로 탑재"), an
-- enemy a swing hits passes the current, the weak lightning, on to the nearest
-- enemy within reach that the chain has not reached yet, and that one to the
-- next, each enemy once (user: "가장 가까운 적으로 계속"). Every hop is a weak
-- hit, which rolls the strong lightning as every weak hit does (user: "야곱의
-- 사다리 연쇄번개는 약한번개를 튕기면서 확률적으로 강한번개를 내려치는거야", "약한
-- 항상 + 강한 확률"; the set's chance is 100%). Only a swing's hit starts one
-- (user: "\"휘두르는거에만\" 연쇄번개 가능하게해"), the familiars' swings too, at
-- their share. Use one real Jacob's Ladder laser per hop, controlling its
-- endpoint ourselves so range scales and there is no four-hop cutoff.
local C = {}

C.data = {
    reach = 185,       -- world units at the base range, in proportion to the holder's range
    baseRange = 260,
    every = 1,         -- one update between hits, as on a Jacob's Ladder tear
    -- 120 Volt on a moving tear. Its first jump is short even in water.
    voltDistance = 80, voltInterval = 6, voltTargets = 4, voltDamage = 0.75,
}

local LADDER = CollectibleType and CollectibleType.COLLECTIBLE_JACOBS_LADDER or 494

local ELECTRIC = LaserVariant and LaserVariant.ELECTRIC or 10
local JACOBS = TearFlags and TearFlags.TEAR_JACOBS
local KEY = "mjolnir_current"
local links = {}

-- Whether `player`'s swings start a chain.
function C.has(player)
    return player ~= nil and (Thor.active(player) or player:HasCollectible(LADDER))
end

-- The club uses 3x base damage before its swing override. Its automatic
-- arc would deal 1.5x and can kill the next target before our 0.5x arc.
-- Clear only the swing's short-lived hitbox, never the club or player.
function C.prepare(knife, player)
    if JACOBS and knife.HasTearFlags and knife.ClearTearFlags and knife:HasTearFlags(JACOBS) and C.has(player) then
        knife:ClearTearFlags(JACOBS)
        knife:GetData().cbMjolnirJacobs = true
    end
end

function C.restore(knife)
    local data = knife:GetData()
    if data.cbMjolnirJacobs and knife.AddTearFlags then
        knife:AddTearFlags(JACOBS)
        data.cbMjolnirJacobs = nil
    end
end

function C.reach(player)
    local d = C.data
    return d.reach * math.max(0.1, (player.TearRange or d.baseRange) / d.baseRange)
end

local function eligible(npc)
    return npc ~= nil and npc:Exists() and not npc:IsDead() and npc:IsVulnerableEnemy()
        and not npc:HasEntityFlags(EntityFlag.FLAG_FRIENDLY)
end

-- The nearest enemy to `spot` the chain (`struck`) has not reached, within reach.
local function nextLink(player, spot, struck, limit)
    local reach = limit or C.reach(player)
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

local function hop(owner, source, spot, struck, scale, now, snapshot)
    return { owner = owner, from = Vector(spot.X, spot.Y), source = source,
        struck = struck, at = now + C.data.every, scale = scale, snapshot = snapshot }
end

-- A swing of `player`'s hit `npc`: the chain starts there, if it has one.
function C.start(player, npc, scale, snapshot)
    if not (C.has(player) and npc) then return end
    links[#links + 1] = hop(EntityPtr(player), EntityPtr(npc), npc.Position,
        { [GetPtrHash(npc)] = true }, scale, Game():GetFrameCount(), snapshot)
end

-- The electric laser intersects its source and may cross other NPCs. Only
-- the chosen endpoint can accept damage, once. REPENTOGON identifies the
-- beam in ExtraSource even when the damage source is the player.
function C.arc(source, extra)
    local e = (extra and extra.Entity) or (source and source.Entity)
    if e and e.Type == EntityType.ENTITY_LASER and e.Variant == ELECTRIC then
        return e:GetData().cbMjolnirArc
    end
end

function C.damage(row, entity, flags, acting)
    local target = row.target.Ref
    local player = row.owner.Ref and row.owner.Ref:ToPlayer()
    if row.closed or row.hit or not target or GetPtrHash(target) ~= GetPtrHash(entity)
        or not acting(player) or (row.voltDamage and not Thor.active(player)) or not eligible(target) then return false end
    if DamageFlag and DamageFlag.DAMAGE_IGNORE_ARMOR then
        return { DamageFlags = flags | DamageFlag.DAMAGE_IGNORE_ARMOR }
    end
end

local function fire(row, owner, from, npc, mj)
    if not (EntityLaser and type(EntityLaser.ShootAngle) == "function") then return false end
    local delta = npc.Position - from
    local laser = EntityLaser.ShootAngle(ELECTRIC, from, delta:GetAngleDegrees(), 3, Vector(0, -10), owner)
    if not laser then return false end
    laser.DisableFollowParent = true
    laser:SetMaxDistance(math.max(1, delta:Length()))
    laser:SetOneHit(true)
    if JACOBS and laser.ClearTearFlags then laser:ClearTearFlags(JACOBS) end
    laser.CollisionDamage = row.voltDamage or owner.Damage * mj.data.weakShare * row.scale
    row.target, row.laser = EntityPtr(npc), EntityPtr(laser)
    laser:GetData().cbMjolnirArc = row
    Provenance.markTriggeredAttack(laser, KEY, row.snapshot, KEY)
    return true
end

-- Use the actual tear position, including for a stationary Ludovico tear.
-- This is a discharge, not a swing. It cannot freeze, call a bolt or feed Thor.
function C.discharge(player, tear, data)
    local now = Game():GetFrameCount()
    if data.cbMjolnirZap and now < data.cbMjolnirZap then return end
    local npc = nextLink(player, tear.Position, {}, C.data.voltDistance)
    if not npc then return end
    data.cbMjolnirZap = now + C.data.voltInterval
    local row = hop(EntityPtr(player), EntityPtr(tear), tear.Position, { [GetPtrHash(npc)] = true }, 1, now)
    local share = C.data.voltDamage
    local items = CollectibleType or {}
    local plug = items.COLLECTIBLE_SHARP_PLUG and player:HasCollectible(items.COLLECTIBLE_SHARP_PLUG)
    local battery = items.COLLECTIBLE_CAR_BATTERY and player:HasCollectible(items.COLLECTIBLE_CAR_BATTERY)
    if plug or battery then share = plug and battery and 1.5 or 1 end
    row.voltDamage, row.remaining = player.Damage * share, C.data.voltTargets - 1
    local mj = ConchBlessing.mjolnir
    if not fire(row, player, tear.Position, npc, mj) then
        row.target, row.hit = EntityPtr(npc), Vector(npc.Position.X, npc.Position.Y)
        mj.addHop(tear.Position, npc, 3, tear)
        Provenance.withTriggeredSource(player, KEY, nil, KEY, function() mj.lightning.hit(npc, row.voltDamage, player) end)
    end
    links[#links + 1] = row
end

-- Commit only applied damage, outside the damage callback. The next hop
-- can still leave the impact point if the laser or its bolt killed the NPC.
local function advance(row, now, acting, mj)
    local owner = row.owner.Ref and row.owner.Ref:ToPlayer()
    if not acting(owner) or (row.voltDamage and not Thor.active(owner)) then row.closed = true; return end
    if row.laser or (row.voltDamage and row.hit) then
        row.closed = true
        if not row.hit then return end
        local npc = row.target.Ref and row.target.Ref:ToNPC()
        if row.voltDamage then
            if row.remaining <= 0 then return end
        elseif eligible(npc) then mj.finishWeakHit(owner, npc, row.scale) end
        -- Launch the next laser in this very update. Its collision is one
        -- update later. Keep the old laser bound to its own closed record.
        local last = row
        row = hop(last.owner, last.target, last.hit, last.struck, last.scale, now, last.snapshot)
        if last.voltDamage then row.voltDamage, row.remaining = last.voltDamage, last.remaining - 1 end
    end
    local lead = EntityLaser and type(EntityLaser.ShootAngle) == "function" and 1 or 0
    if row.at > now + lead then
        links[#links + 1] = row
        return
    end
    local source = row.source.Ref
    local from = source and source:Exists() and source.Position or row.from
    local reach
    if row.voltDamage then
        local room = Game():GetRoom()
        reach = C.data.reach * (room.HasWater and room:HasWater() and 2 or 1)
    end
    local npc = nextLink(owner, from, row.struck, reach)
    if not npc then return end
    row.struck[GetPtrHash(npc)] = true
    if fire(row, owner, from, npc, mj) then
        links[#links + 1] = row
    elseif row.voltDamage then
        row.target, row.hit = EntityPtr(npc), Vector(npc.Position.X,npc.Position.Y)
        mj.addHop(from, npc, 3, source)
        Provenance.withTriggeredSource(owner, KEY, nil, KEY, function() mj.lightning.hit(npc, row.voltDamage, owner) end)
        links[#links + 1] = row
    else
        -- Older runtimes without the laser constructor retain the current.
        local spot = Vector(npc.Position.X, npc.Position.Y)
        mj.addHop(from, npc, mj.data.weakFreeze, source)
        mj.weakHit(owner, npc, row.scale)
        links[#links + 1] = hop(row.owner, EntityPtr(npc), spot, row.struck, row.scale, now, row.snapshot)
    end
end

-- Every update (Mjolnir's): the hops due are struck and passed on; `acting`
-- tells whether their owner can still act (alive, not a co-op ghost).
function C.update(acting)
    local mj = ConchBlessing.mjolnir
    if not mj or #links == 0 then return end
    local now = Game():GetFrameCount()
    local pending = links
    links = {}
    for _, row in ipairs(pending) do
        if row.laser and row.at > now then links[#links + 1] = row
        else advance(row, now, acting, mj) end
    end
end

function C.reset()
    for _, row in ipairs(links) do
        row.closed = true
        local laser = row.laser and row.laser.Ref
        if laser and laser:Exists() then laser:Remove() end
    end
    links = {}
end

-- Hooks for the offline tests and the `cb test` benches.
C._test = {
    links = function() return links end,
    nextLink = nextLink,
}

return C
