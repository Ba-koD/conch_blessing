-- Decisions: docs/items/mjolnir.md (Recall carries pickups)

-- The recall brings the room's pickups home (user: "꽂힌거 다시 돌아오게 시킬 때,
-- 아이템을 가져오게 가능한가?", "픽업만 다 끌고오게"): every pickup a hammer flying
-- home passes within its reach rides on it and is let go, at rest, where the
-- hammer lands, for the holder to take by touch as ever (the engine's own
-- pickup, not a grant). What is not a loose pickup stays: an item on its
-- pedestal, anything with a price (a shop's or a devil deal's), and the room's
-- fixtures a touch ends something with (the big chest, the trophy, the bed).
-- Mjolnir's `updateHammers` calls `along` and `carry` each update of a flight
-- home, and every hammer that ends goes through `drop` (`dropHammer`).

local C = {}

local STAYS = {}
for _, name in ipairs({ "PICKUP_COLLECTIBLE", "PICKUP_BIGCHEST", "PICKUP_TROPHY", "PICKUP_BED" }) do
    local variant = PickupVariant and PickupVariant[name]
    if variant then STAYS[variant] = true end
end

local by = {} -- pickup hash -> the hammer carrying it

-- A pickup being taken plays its "Collect" animation dead (IsDead true,
-- Touched still false: `cb test mjolnir fetch`) before it goes.
local function loose(pickup)
    return pickup ~= nil and pickup:Exists() and not pickup:IsDead() and not pickup.Touched
        and not STAYS[pickup.Variant] and (pickup.Price or 0) == 0
        and not (type(pickup.IsShopItem) == "function" and pickup:IsShopItem())
end

-- How far `point` is from the segment from `a` to `b`.
local function segmentDistance(point, a, b)
    local ab = b - a
    local length = ab:LengthSquared()
    if length < 0.0001 then return point:Distance(a) end
    local t = math.max(0, math.min(1, (point - a):Dot(ab) / length))
    return point:Distance(a + ab * t)
end

-- The loose pickups within `reach` of the hammer's step from `from` to `to`
-- join its load.
function C.along(h, from, to, reach)
    local partition = EntityPartition and EntityPartition.PICKUP
    if not partition then return end
    for _, e in ipairs(Isaac.FindInRadius((from + to) * 0.5, from:Distance(to) * 0.5 + reach + 40, partition)) do
        local pickup = e:ToPickup()
        local hash = pickup and GetPtrHash(pickup)
        if hash and not by[hash] and loose(pickup)
            and segmentDistance(pickup.Position, from, to) <= reach + (pickup.Size or 0) then
            by[hash] = h
            h.load = h.load or {}
            h.load[#h.load + 1] = { ptr = EntityPtr(pickup), hash = hash }
        end
    end
end

-- The load rides on the hammer, at `at`, moving `step` an update with it.
function C.carry(h, at, step)
    for _, row in ipairs(h.load or {}) do
        local pickup = row.ptr.Ref
        if pickup and pickup:Exists() then
            pickup.Position = Vector(at.X, at.Y)
            pickup.Velocity = step
        end
    end
end

-- Lets the load go where the hammer is, at rest.
function C.drop(h)
    for _, row in ipairs(h.load or {}) do
        by[row.hash] = nil
        local pickup = row.ptr.Ref
        if pickup and pickup:Exists() then pickup.Velocity = Vector.Zero end
    end
    h.load = nil
end

C._test = { carriedBy = function() return by end }

return C
