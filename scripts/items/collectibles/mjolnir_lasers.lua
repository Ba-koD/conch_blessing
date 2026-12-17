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

local function isCircle(laser)
    local ok, circle = pcall(laser.IsCircleLaser, laser)
    return ok and circle == true
end

local function endOf(laser)
    local ok, at = pcall(laser.GetEndPoint, laser)
    return ok and at or nil
end

local function alive(ptr)
    local e = ptr and ptr.Ref
    return e and e:Exists() and e:ToLaser() or nil
end

-- `outs`: { hammer, club } for every hammer the engine flies now. A ring
-- goes to the club it rides on, its parent (Tech X's: parent the club,
-- subtype 3, `techlink`), never by nearness: a swing's ring round the holder
-- is no club's. Beams and clubs are paired one to one, the nearest end to a
-- club first, within `near`: the engine joins one beam to each club, and
-- Monstro's Lung's clubs fly close enough for one end to be near two
-- (`techlink`: 24 beams kept on 14 hammers before). Each hammer keeps the
-- last it was seen with, by kind and count.
function L.watch(outs)
    if #outs == 0 then return end
    local near = L.data.near
    local seen, pairs_ = {}, {}
    local function add(i, laser, circle)
        local list = seen[i] or {}
        seen[i] = list
        list[#list + 1] = { circle = circle, damage = laser.CollisionDamage,
            radius = circle and tonumber(laser.Radius) or nil }
    end
    for _, e in ipairs(Isaac.FindByType(LASER)) do
        local laser = e:ToLaser()
        if laser and not laser:GetData().cbMjolnirKept then
            if isCircle(laser) then
                local parent = laser.Parent and GetPtrHash(laser.Parent)
                for i, out in ipairs(outs) do
                    if parent == GetPtrHash(out.club) then add(i, laser, true) break end
                end
            else
                local at = endOf(laser)
                for i, out in ipairs(outs) do
                    local distance = at and at:Distance(out.club.Position) or math.huge
                    if distance <= near then pairs_[#pairs_ + 1] = { i = i, laser = laser, distance = distance } end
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
            h.engineLasers[kind .. count[kind]] = row
        end
    end
end

local function make(player, h, row, at)
    local laser
    if row.circle then
        if type(player.FireTechXLaser) ~= "function" then return nil end
        laser = player:FireTechXLaser(at, Vector.Zero, row.radius or 30, player, 1)
    else
        local from = h.home and h.home.Ref
        if not from or type(player.FireTechLaser) ~= "function" then return nil end
        local to = at - from.Position
        laser = player:FireTechLaser(from.Position, TECH_OFFSET, to:Length() > 0.01 and to:Resized(1) or Vector(1, 0),
            false, false, player, 1)
    end
    laser = laser and laser:ToLaser()
    if not laser then return nil end
    laser:GetData().cbMjolnirKept = true
    if type(laser.SetInitSound) == "function" then laser:SetInitSound(MUTE) end
    pcall(function() laser.DisableFollowParent = true end)
    return laser
end

local function hold(h, row, laser, at)
    laser.CollisionDamage = row.damage
    laser.Timeout = L.data.hold
    if row.circle then
        laser.Position, laser.Velocity = Vector(at.X, at.Y), Vector.Zero
        if row.radius then laser.Radius = row.radius end
        return
    end
    local from = h.home and h.home.Ref
    if not from then return end
    local to = at - from.Position
    laser.Position = Vector(from.Position.X, from.Position.Y)
    laser.AngleDegrees = to:GetAngleDegrees()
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

-- Planted at, or drawn flying home through, `at`: the lasers the engine gave
-- its club, made where missing and held there.
function L.keep(player, h, at)
    if not h.engineLasers then return end
    h.keptLasers = h.keptLasers or {}
    for key, row in pairs(h.engineLasers) do
        local laser = alive(h.keptLasers[key])
        if not laser then
            laser = make(player, h, row, at)
            h.keptLasers[key] = laser and EntityPtr(laser) or nil
        end
        if laser then hold(h, row, laser, at) end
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
