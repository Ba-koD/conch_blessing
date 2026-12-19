-- Decisions: docs/items/mjolnir.md
-- Keep the native thrown club, its velocity, hit list and travel budget.
-- Native Continuum adds 100 units outside each wall, so shift
-- the club at the playable edge before it collides, without another Shoot.
local P = {}

-- A room's playable slice can be shorter than its box at an inside corner.
-- Measure the slice only on a crossing, using the last point inside it.
local function bounds(room, lo, hi, at, axis, across)
    if type(room.IsPositionInRoom) ~= "function" then return lo, hi end
    local function inside(x)
        return room:IsPositionInRoom(axis and Vector(x, across) or Vector(across, x), 0)
    end
    local function edge(a, b)
        while math.abs(a - b) > 0.05 do
            local mid = (a + b) / 2
            if inside(mid) then a = mid else b = mid end
        end
        return (a + b) / 2
    end
    if not inside(lo + 0.1) then lo = edge(at, lo) end
    if not inside(hi - 0.1) then hi = edge(at, hi) end
    return lo, hi
end

local function wrap(x, low, high)
    if high <= low or (x >= low and x <= high) then return x end
    return low + (x - low) % (high - low)
end

function P.project(room, prev, point)
    if room.IsPositionInRoom and room:IsPositionInRoom(point, 0) then return point end
    local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
    local x = wrap(point.X, bounds(room, tl.X, br.X, prev.X, true, prev.Y))
    local y = wrap(point.Y, bounds(room, tl.Y, br.Y, prev.Y, false, x))
    return Vector(x, y)
end

function P.move(h, k)
    local flag = TearFlags and TearFlags.TEAR_CONTINUUM
    if not flag or not k.HasTearFlags or not k.ClearTearFlags then return end
    local native = k:HasTearFlags(flag)
    if not h.passage and not native then return end
    local room = Game():GetRoom()
    if not (room.GetTopLeftPos and room.GetBottomRightPos) then return end
    if native then k:ClearTearFlags(flag) end
    local path = h.passage or { last = h.origin, shift = Vector.Zero }
    h.passage = path
    local raw = k.Position
    local pos = raw + path.shift
    local dest = P.project(room, path.last, pos)
    if pos:Distance(dest) > 0.01 then
        -- Two short sweeps at the edges, never across the skipped floor.
        path.exit, path.entry = pos, path.last + (dest - pos)
        path.shift = dest - raw
    end
    path.last = dest
    k.Position = dest
end

-- The field follows the living holder's shield, including gaining or
-- losing it while the hammer is already on the floor.
function P.shielded(player)
    local flag = TearFlags and TearFlags.TEAR_SHIELDED
    local flags = player.TearFlags
    if flag and flags and flags & flag == flag then return true end
    local item = CollectibleType and CollectibleType.COLLECTIBLE_LOST_CONTACT
    return item and player:HasCollectible(item)
end

function P.clearShots(center, radius)
    local friendly = ProjectileFlags and ProjectileFlags.CANT_HIT_PLAYER
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_PROJECTILE)) do
        local shot = e:Exists() and not e:IsDead() and e:ToProjectile()
        if shot and center:Distance(shot.Position) <= radius + shot.Size
            and not (friendly and shot:HasProjectileFlags(friendly))
            and not shot:HasEntityFlags(EntityFlag.FLAG_FRIENDLY) then
            shot:Die()
        end
    end
end

return P
