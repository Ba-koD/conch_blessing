-- Decisions: docs/items/mjolnir.md
-- A hammer carries the actual terrain-breaking tear flags of its attack.
-- Native melee hitboxes and flown clubs already have the rolled flags (including
-- Sulfuric Acid's chance); a lob without a club samples the bone's parameters.
-- DestroyGrid is the engine's grid destruction, including hidden secret doors.
local T = {}
local sourcedDestruction

local function has(flags, key)
    local flag = TearFlags and TearFlags[key]
    return flags ~= nil and flag ~= nil and (flags & flag) == flag
end

local function attack(flags)
    if has(flags, "TEAR_NO_GRID_DAMAGE") then return false end
    if has(flags, "TEAR_ACID") or has(flags, "TEAR_ROCK") or has(flags, "TEAR_EXPLOSIVE") then
        return { visited = {} }
    end
    return false
end

function T.forKnife(knife)
    local data = knife:GetData()
    if data.cbMjolnirTerrain == nil then data.cbMjolnirTerrain = attack(knife.TearFlags) end
    return data.cbMjolnirTerrain
end

function T.forLob(player)
    if WeaponType and WeaponType.WEAPON_BONE and type(player.GetTearHitParams) == "function" then
        local params = player:GetTearHitParams(WeaponType.WEAPON_BONE, 1, 1, nil)
        return attack(params and params.TearFlags)
    end
    return false
end

function T.newPass(terrain)
    if terrain then terrain.visited = {} end
end

local function distance(point, from, to)
    local segment = to - from
    local length = segment:LengthSquared()
    if length < 0.0001 then return point:Distance(from) end
    local t = math.max(0, math.min(1, (point - from):Dot(segment) / length))
    return point:Distance(from + segment * t)
end

-- Grid cells occupy 40 world units. Only sample the footprint of the contact
-- or swept flight, clipped to the room's physical bounds. Refuse cells behind
-- a swing's origin, matching the other hammer-contact synergies.
function T.hit(player, terrain, from, to, reach, origin)
    if not terrain then return end
    local room = Game():GetRoom()
    if type(room.GetGridIndex) ~= "function" or type(room.GetGridPosition) ~= "function"
        or type(room.GetGridEntity) ~= "function" or (type(room.DestroyGridWithSource) ~= "function"
        and type(room.DestroyGrid) ~= "function") then return end
    local direction = origin and to - origin
    local radius = reach + 20
    local minX, maxX = math.min(from.X, to.X) - radius, math.max(from.X, to.X) + radius
    local minY, maxY = math.min(from.Y, to.Y) - radius, math.max(from.Y, to.Y) + radius
    if type(room.GetTopLeftPos) == "function" and type(room.GetBottomRightPos) == "function" then
        local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
        minX, maxX = math.max(minX, tl.X - 40), math.min(maxX, br.X + 40)
        minY, maxY = math.max(minY, tl.Y - 40), math.min(maxY, br.Y + 40)
    end
    local sampled = {}
    local function try(index, position)
        if not index or index < 0 or terrain.visited[index] or sampled[index] then return end
        sampled[index] = true
        if distance(position, from, to) > radius then return end
        if direction and direction:LengthSquared() > 0.25 and (position - origin):Dot(direction) < 0 then return end
        terrain.visited[index] = true
        -- Some installed Lua environments expose the new method but supply
        -- EntityRef as a table which that binding rejects. Keep the canonical
        -- unsourced destruction available instead of failing the whole swing.
        if sourcedDestruction ~= false and type(room.DestroyGridWithSource) == "function" then
            local ok = pcall(room.DestroyGridWithSource, room, index, true, EntityRef(player))
            sourcedDestruction = ok
            if ok then return end
        end
        if type(room.DestroyGrid) == "function" then room:DestroyGrid(index, true) end
    end
    -- A concealed native door has a slot even while its wall is drawn. Use its
    -- actual grid index, with the same contact rule and native destruction.
    if type(room.GetDoor) == "function" then
        for slot = 0, 7 do
            local door = room:GetDoor(slot)
            if door and door.Position then try(room:GetGridIndex(door.Position), door.Position) end
        end
    end
    for x = minX, maxX + 20, 20 do
        for y = minY, maxY + 20, 20 do
            local index = room:GetGridIndex(Vector(x, y))
            if index and index >= 0 and room:GetGridEntity(index) then
                try(index, room:GetGridPosition(index))
            end
        end
    end
end

return T
