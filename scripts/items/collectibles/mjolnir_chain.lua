local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/items/mjolnir.md (Chain), docs/systems/thor_set.md
local Thor = require("scripts.items.sets.thor")

-- Mjolnir's chain lightning. With Jacob's Ladder, and always with the Thor set
-- (user: "야곱의 사다리 + 묠니르는 연쇄번개 가능한거고 토르는 기본으로 탑재"), an
-- enemy a swing hits passes the current, the weak lightning, on to the nearest
-- enemy within reach that the chain has not reached yet, and that one to the
-- next, each enemy once (user: "가장 가까운 적으로 계속"). Every hop is a weak
-- hit, which rolls the strong lightning as every weak hit does (user: "야곱의
-- 사다리 연쇄번개는 약한번개를 튕기면서 확률적으로 강한번개를 내려치는거야", "약한
-- 항상 + 강한 확률"; the set's chance is 100%). Only a swing's hit starts one
-- (user: "\"휘두르는거에만\" 연쇄번개 가능하게해"), the familiars' swings too, at
-- their share. Jacob's Ladder's own arcs off the club stay the engine's.
local C = {}

C.data = {
    reach = 185,       -- world units at the base range, in proportion to the holder's range
    baseRange = 260,
    -- updates from one hop to the next; each hop's current shows while its
    -- enemy is paralysed (`weakFreeze`), so the chain reads as one
    -- (user: "약한 번개는 실제 지금 연쇄번개 이펙트로 쓰여야하는데 잘 안보이는거같아서")
    every = 6,
}

local LADDER = CollectibleType and CollectibleType.COLLECTIBLE_JACOBS_LADDER or 494

local links = {} -- hops waiting: { owner, from, source, target, struck, at, scale }

-- Whether `player`'s swings start a chain.
function C.has(player)
    return player ~= nil and (Thor.active(player) or player:HasCollectible(LADDER))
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
local function nextLink(player, spot, struck)
    local reach = C.reach(player)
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

-- The next hop from `source` (at `spot`), if an enemy is in reach.
local function queue(player, source, spot, struck, scale, now)
    local nextOne = nextLink(player, spot, struck)
    if not nextOne then return end
    struck[GetPtrHash(nextOne)] = true
    links[#links + 1] = { owner = EntityPtr(player), from = Vector(spot.X, spot.Y), source = EntityPtr(source),
        target = EntityPtr(nextOne), struck = struck, at = now + C.data.every, scale = scale }
end

-- A swing of `player`'s hit `npc`: the chain starts there, if it has one.
function C.start(player, npc, scale)
    if not (C.has(player) and npc) then return end
    queue(player, npc, npc.Position, { [GetPtrHash(npc)] = true }, scale, Game():GetFrameCount())
end

-- Every update (Mjolnir's): the hops due are struck and passed on; `acting`
-- tells whether their owner can still act (alive, not a co-op ghost).
function C.update(acting)
    local mj = ConchBlessing.mjolnir
    if not mj then return end
    local now = Game():GetFrameCount()
    local keep, due = {}, {}
    for _, row in ipairs(links) do
        if row.at > now then keep[#keep + 1] = row else due[#due + 1] = row end
    end
    links = keep
    for _, row in ipairs(due) do
        local owner = row.owner.Ref and row.owner.Ref:ToPlayer()
        local npc = row.target.Ref and row.target.Ref:ToNPC()
        if owner and acting(owner) and eligible(npc) then
            local source = row.source.Ref
            local from = source and source:Exists() and source.Position or row.from
            local spot = Vector(npc.Position.X, npc.Position.Y)
            mj.addHop(from, npc, mj.data.weakFreeze, source)
            mj.weakHit(owner, npc, row.scale)
            queue(owner, npc, spot, row.struck, row.scale, now) -- on from where it was, killed or not
        end
    end
end

function C.reset() links = {} end

-- Hooks for the offline tests and the `cb test` benches.
C._test = {
    links = function() return links end,
    nextLink = nextLink,
}

return C
