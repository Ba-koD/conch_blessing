-- Decisions: docs/items/mjolnir.md (Synergies)
-- The lasers the engine gives Mjolnir's thrown club, kept on the hammer once
-- the engine no longer flies it (user: "테크 X시너지로 망치 박혔을때도 그대로 테크
-- 레이저가 감긴다던가 테크가 나와 망치사이에 연결된다던가 해야하는데").
--
-- While a club flies out, `watch` puts down every update the lasers on it: a
-- ring round it (a circle laser riding on it, Tech X's) and a beam ending at
-- it (a line laser whose end is on it, Technology's), as the engine makes
-- them (`cb test mjolnir techlink`), whatever item gave them. Planted and
-- flying home, `keep` holds the same on the hammer: a ring of the same radius
-- and damage on it, a beam of the same damage from its thrower to it, each
-- made once with the engine's own laser (FireTechXLaser, FireTechLaser, so
-- the holder's tear effects ride on it, and Mjolnir's tint as the holder's
-- laser) and kept alive; `drop` takes them away with the hammer. The engine
-- already flew them with the club, so no new sound is made for them.
local L = {}

L.data = {
    near = 24,      -- a laser this close to a club is on it (techlink matched within it)
    hold = 10,      -- updates each kept laser is given, every update
    pastMost = 40,  -- the most a beam is believed to end past its MaxDistance
}

local LASER = EntityType and EntityType.ENTITY_LASER or 7
local TECH_OFFSET = LaserOffset and LaserOffset.LASER_TECH1_OFFSET or 0
local MUTE = SoundEffect and SoundEffect.SOUND_NULL or 0
local TECH_BEAM = LaserVariant and LaserVariant.THIN_RED or 2
local BRIM_BEAMS = {}
for _, name in ipairs({ "THICK_RED", "BRIM_TECH", "GIANT_RED", "THICKER_RED", "THICKER_BRIM_TECH", "GIANT_BRIM_TECH" }) do
    local variant = LaserVariant and LaserVariant[name]
    if variant then BRIM_BEAMS[variant] = true end
end

local function isCircle(laser)
    local ok, circle = pcall(laser.IsCircleLaser, laser)
    return ok and circle == true
end

local function endOf(laser)
    local ok, at = pcall(laser.GetEndPoint, laser)
    return ok and at or nil
end

-- A native tether's visual endpoint extends past the club (16 world units for
-- Technology). Its nominal MaxDistance ends at the club itself, which also
-- distinguishes the holder's hammer from a familiar flying beside it.
local function tetherEnd(laser)
    local length = tonumber(laser.MaxDistance)
    if laser.Timeout == -1 and length and length > 0 and laser.AngleDegrees ~= nil then
        local angle = math.rad(laser.AngleDegrees)
        return laser.Position + Vector(math.cos(angle), math.sin(angle)) * length
    end
    return endOf(laser)
end

local function alive(ptr)
    local e = ptr and ptr.Ref
    return e and e:Exists() and e:ToLaser() or nil
end

local function make(player, h, row, at)
    local laser
    if row.circle then
        if type(player.FireTechXLaser) ~= "function" then return nil end
        laser = player:FireTechXLaser(at, Vector.Zero, row.radius or 30, player, 1)
    else
        local from = h.home and h.home.Ref
        if not from then return nil end
        local to = at - from.Position
        local dir = to:Length() > 0.01 and to:Resized(1) or Vector(1, 0)
        if row.brim and type(player.FireBrimstone) == "function" then
            laser = player:FireBrimstone(dir, from, 1)
        elseif type(player.FireTechLaser) == "function" then
            laser = player:FireTechLaser(from.Position, TECH_OFFSET, dir, false, false, from, 1)
        end
    end
    laser = laser and laser:ToLaser()
    if not laser then return nil end
    local data = laser:GetData()
    data.cbMjolnirKept = true
    if laser.PositionOffset then data.cbMjolnirDefaultOffset = Vector(laser.PositionOffset.X, laser.PositionOffset.Y) end
    if type(laser.SetInitSound) == "function" then laser:SetInitSound(MUTE) end
    pcall(function() laser.DisableFollowParent = true end)
    return laser
end

local function hold(h, row, laser, at, ringOffset, flying)
    laser.CollisionDamage = row.damage
    laser.Timeout = L.data.hold
    if row.circle then
        laser.Position, laser.Velocity = Vector(at.X, at.Y), Vector.Zero
        if row.radius then laser.Radius = row.radius end
        local offset = ringOffset or laser:GetData().cbMjolnirDefaultOffset
        if offset then laser.PositionOffset = offset end
        return
    end
    local from = h.home and h.home.Ref
    if not from then return end
    local to = at - from.Position
    laser.Position = Vector(from.Position.X, from.Position.Y)
    laser.AngleDegrees = to:GetAngleDegrees()
    local offset = flying and row.offset or laser:GetData().cbMjolnirDefaultOffset
    if offset then laser.PositionOffset = offset end
    -- The beam ends past its MaxDistance (the engine's to the club 16 further,
    -- `techlink`: length 36 ended 52 out): by what it went past last update,
    -- it is set short, so it ends on the hammer.
    local data = laser:GetData()
    local tip, set = endOf(laser), tonumber(laser.MaxDistance)
    if tip and set and set > 0 then
        local past = (tip - laser.Position):Length() - set
        if past >= 0 and past <= L.data.pastMost then data.cbMjolnirPast = past end
    end
    local length = math.max(1, to:Length() - (data.cbMjolnirPast or 0))
    if type(laser.SetMaxDistance) == "function" then laser:SetMaxDistance(length)
    else laser.MaxDistance = length end
end

local function keepOne(player, h, key, row, at, ringOffset, flying)
    h.keptLasers = h.keptLasers or {}
    local laser = alive(h.keptLasers[key])
    if not laser then
        laser = make(player, h, row, at)
        h.keptLasers[key] = laser and EntityPtr(laser) or nil
    end
    if laser then hold(h, row, laser, at, ringOffset, flying) end
    return laser
end

local function belongsTo(laser, player, out)
    local home = out.hammer.home and out.hammer.home.Ref
    local function belongs(entity)
        if not entity then return false end
        local hash = GetPtrHash(entity)
        return hash == GetPtrHash(player) or hash == GetPtrHash(out.club) or (home and hash == GetPtrHash(home))
    end
    return belongs(laser.Parent) or belongs(laser.SpawnerEntity)
end

-- The ring follows its exact parent club. Pair tethers one to one by end
-- position and ownership, including the clubs swung round during a charge.
-- Brimstone replaces a matched native Technology tether with the engine's
-- own combined beam, retaining its damage and keeping the same connection
-- through the handoff to the planted and returning hammer.
function L.watch(player, outs, brim)
    if #outs == 0 then return end
    local seen, pairs_ = {}, {}
    local function add(i, laser, circle)
        local list = seen[i] or {}
        seen[i] = list
        list[#list + 1] = { circle = circle, damage = laser.CollisionDamage, native = laser,
            radius = circle and tonumber(laser.Radius) or nil,
            brim = not circle and (BRIM_BEAMS[laser.Variant] or brim and laser.Variant == TECH_BEAM and laser.Timeout == -1),
            replace = not circle and brim and laser.Variant == TECH_BEAM and laser.Timeout == -1
                and type(player.FireBrimstone) == "function",
            offset = laser.PositionOffset and Vector(laser.PositionOffset.X, laser.PositionOffset.Y) or nil }
    end
    for _, e in ipairs(Isaac.FindByType(LASER)) do
        local laser = e:ToLaser()
        if laser and laser:Exists() and not laser:GetData().cbMjolnirKept then
            if isCircle(laser) then
                local parent = laser.Parent and GetPtrHash(laser.Parent)
                for i, out in ipairs(outs) do
                    if parent == GetPtrHash(out.club) then add(i, laser, true) break end
                end
            else
                local at = tetherEnd(laser)
                for i, out in ipairs(outs) do
                    local distance = at and at:Distance(out.club.Position) or math.huge
                    if distance <= L.data.near and belongsTo(laser, player, out) then
                        pairs_[#pairs_ + 1] = { i = i, laser = laser, distance = distance }
                    end
                end
            end
        end
    end
    table.sort(pairs_, function(a, b) return a.distance < b.distance end)
    local clubTaken, beamTaken = {}, {}
    for _, pair in ipairs(pairs_) do
        local key = GetPtrHash(pair.laser)
        if not clubTaken[pair.i] and not beamTaken[key] then
            clubTaken[pair.i], beamTaken[key] = true, true
            add(pair.i, pair.laser, false)
        end
    end
    for i, out in ipairs(outs) do
        local h = out.hammer
        local count = { ring = 0, beam = 0 }
        for _, row in ipairs(seen[i] or {}) do
            local kind = row.circle and "ring" or "beam"
            count[kind] = count[kind] + 1
            h.engineLasers = h.engineLasers or {}
            local key = kind .. count[kind]
            h.engineLasers[key] = row
        end
        for key, row in pairs(h.engineLasers or {}) do
            if row.replace then
                local laser = keepOne(player, h, key, row, out.club.Position, nil, true)
                if laser and row.native and row.native:Exists() then row.native:Remove() end
            end
            row.native = nil
        end
    end
end

-- Planted at, or drawn flying home through, `at`: the lasers the engine gave
-- its club, made where missing and held there.
function L.keep(player, h, at, ringOffset)
    if not h.engineLasers then return end
    if ringOffset then
        local metric = type(Isaac.WorldToScreenDistance) == "function" and Isaac.WorldToScreenDistance(Vector(100, 100))
        local x = metric and metric.X > 0 and metric.X / 100 or 0.65
        local y = metric and metric.Y > 0 and metric.Y / 100 or 0.65
        ringOffset = Vector(ringOffset.X / x, ringOffset.Y / y)
    end
    for key, row in pairs(h.engineLasers) do
        keepOne(player, h, key, row, at, ringOffset, false)
    end
end

function L.drop(h)
    for _, ptr in pairs(h.keptLasers or {}) do
        local laser = alive(ptr)
        if laser then laser:Remove() end
    end
    h.keptLasers, h.engineLasers = nil, nil
end

return L
