-- Decisions: docs/items/mjolnir.md (Synergies)
-- The lasers the engine gives Mjolnir's thrown club, kept on the hammer once
-- the engine no longer flies it (user: "테크 X시너지로 망치 박혔을때도 그대로 테크
-- 레이저가 감긴다던가 테크가 나와 망치사이에 연결된다던가 해야하는데").
--
-- While a club flies out, `watch` puts down every update the lasers on it: a
-- ring round it (a circle laser riding on it, Tech X's) and a beam ending at
-- it (a line laser whose end is on it, Technology's), as the engine makes
-- them (`cb test mjolnir techlink`), whatever item gave them. Planted and
-- flying home, `keep` holds the same on the hammer: a ring at its release radius
-- and damage on it, a beam of the same damage from its thrower to it, each
-- made once with the engine's own laser (FireTechXLaser, FireTechLaser, so
-- the holder's tear effects ride on it, and Mjolnir's tint as the holder's
-- laser) and kept alive; `drop` takes them away with the hammer. The engine
-- already flew them with the club, so no new sound is made for them.
local L = {}

L.data = {
    bloodTint = { 3.2, 5.35, 7.1 }, -- compensate for the native red layer, including Burning Basement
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

-- Tech X's thin Laser loop cycles 255/180/100 brightness at 30 Hz.
-- Hold the middle exposure while attached. Leave the engine in control of
-- fades, Brimstone rings, and every projectile that is not a hammer ring.
function L.steadyRing(laser)
    if laser.Variant ~= TECH_BEAM or not isCircle(laser) then return end
    local sprite = laser:GetSprite()
    local anim = sprite:GetAnimation()
    if anim:match("^Laser%d+$") and sprite:GetFrame() ~= 1 then sprite:SetFrame(anim, 1) end
end

-- Shoot creates a parent-following ring with its *old* full-sized path
-- already sampled at the player. Its first real path on the club comes
-- during rendering. Do not flash the stale path while the engine catches up.
local starting, blood = {}, {}
-- The engine clears the sprite tint between updates. Applying it during
-- both Update and drawing doubles it on every other render. Keep the native
-- follower throughout and apply the tint only for drawing.
local function displayBlood(drawing)
    for key, ptr in pairs(blood) do
        local e = ptr.Ref
        if not e or not e:Exists() then blood[key] = nil
        else
            local laser = e:ToLaser()
            laser:GetSprite().Color = drawing and laser.Color or Color(1,1,1,1)
        end
    end
end
function L.showReady(reset)
    displayBlood(not reset)
    for key, row in pairs(starting) do
        local e = row.ptr.Ref
        local laser = e and e:Exists() and e:ToLaser()
        if not laser then
            starting[key] = nil
        else
            local path = laser:GetNonOptimizedSamples()
            -- Opposite samples measure the radius even while the path's
            -- centre is interpolating between two club positions.
            local ready = #path >= 4 and math.abs(path:Get(0):Distance(path:Get((#path - 1) // 2)) / 2 - laser.Radius) <= 1
            if ready or reset or laser.FrameCount > 0 then
                local old = row.previous and row.previous.Ref
                if old and old:Exists() then old.Visible = false end
                laser.Visible = true
                starting[key] = nil
            end
        end
    end
end

-- Only the actual ring parent has a charge. The native swing flash,
-- other weapons and rings around a different owner's clubs retain their size.
function L.fitRing(laser, radius)
    if not radius or laser.Variant ~= TECH_BEAM or not isCircle(laser) then return end
    if laser.FrameCount == 0 and L.tint then L.tint(laser) end
    if laser.Radius ~= radius then
        if laser.FrameCount == 0 and laser.Visible and type(laser.GetNonOptimizedSamples) == "function" then
            starting[GetPtrHash(laser)] = { ptr = EntityPtr(laser) }
            laser.Visible = false
        end
        laser.Radius = radius
        if type(laser.RecalculateSamplesNextUpdate) == "function" then laser:RecalculateSamplesNextUpdate() end
    end
    L.steadyRing(laser)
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

-- Removal alone still leaves the beam and its child impact in the render
-- list until the next update. Retire only this laser and its own impact.
local function retire(laser)
    starting[GetPtrHash(laser)], blood[GetPtrHash(laser)] = nil, nil
    laser.Visible = false
    local child = laser.Child
    if child and child.Type == EntityType.ENTITY_EFFECT and child.Variant == EffectVariant.LASER_IMPACT then
        child.Visible = false
    end
    laser:Remove()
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
    -- Fire* writes the engine colour after INIT. Reapply before its first draw.
    if L.tint then L.tint(laser) end
    -- Keep the club's circle type. A projectile regrows on release, and a
    -- controlled circle pushes the centre a full radius inside each wall.
    if row.circle and row.subType then
        laser.SubType = row.subType
        if BRIM_BEAMS[laser.Variant] then
            blood[GetPtrHash(laser)] = EntityPtr(laser)
        end
        if type(laser.RecalculateSamplesNextUpdate) == "function" then laser:RecalculateSamplesNextUpdate() end
    end
    if laser.PositionOffset then data.cbMjolnirDefaultOffset = Vector(laser.PositionOffset.X, laser.PositionOffset.Y) end
    if type(laser.SetInitSound) == "function" then laser:SetInitSound(MUTE) end
    pcall(function() laser.DisableFollowParent = true end)
    return laser
end

-- The native ring normally samples the previous position and radius
-- before the club moves. Defer that one engine update until the club has
-- moved. Never step twice on the frame the flying club becomes a plant.
local preLaser = ModCallbacks and ModCallbacks.MC_PRE_LASER_UPDATE
if preLaser then
    ConchBlessing:AddCallback(preLaser, function(_, laser)
        if not BRIM_BEAMS[laser.Variant] then return end
        local data = laser:GetData()
        if data.cbMjolnirDefer then
            data.cbMjolnirDefer, data.cbMjolnirDue = nil, true
            return true
        end
    end)
end

local function updateCircle(laser)
    if not BRIM_BEAMS[laser.Variant] or type(laser.Update) ~= "function" then return end
    local data = laser:GetData()
    if not data.cbMjolnirDue and (data.cbMjolnirDefer or laser.FrameCount ~= 0) then return end
    data.cbMjolnirDue = nil
    -- The engine eases a fully charged circle towards its target unless
    -- its samples are rebuilt. This also matters on the release frame.
    if type(laser.RecalculateSamplesNextUpdate) == "function" then laser:RecalculateSamplesNextUpdate() end
    laser:Update()
    local color, t = Color(1,1,1,1), L.data.bloodTint
    if type(color.SetColorize) == "function" then
        color:SetColorize(t[1], t[2], t[3], 1)
        laser.Color = color
    end
    laser:GetSprite().Color = Color(1,1,1,1)
    if preLaser then data.cbMjolnirDefer = true end
end

local function hold(h, row, laser, at, ringOffset, flying)
    laser.CollisionDamage = row.damage
    laser.Timeout = L.data.hold
    if row.circle then
        laser.Position, laser.Velocity = Vector(at.X, at.Y), Vector.Zero
        if row.radius and laser.Radius ~= row.radius then
            laser.Radius = row.radius
            if type(laser.RecalculateSamplesNextUpdate) == "function" then laser:RecalculateSamplesNextUpdate() end
        end
        L.steadyRing(laser)
        local offset = ringOffset or (row.replace and row.offset) or laser:GetData().cbMjolnirDefaultOffset
        if offset then laser.PositionOffset = offset end
        if row.replace then updateCircle(laser) end
        return
    end
    local from = h.home and h.home.Ref
    if not from then return end
    local to = at - from.Position
    laser.Position = Vector(from.Position.X, from.Position.Y)
    laser.AngleDegrees = to:GetAngleDegrees()
    local offset = (flying or row.replace) and row.offset or laser:GetData().cbMjolnirDefaultOffset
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
-- The bone emits the thin variant even with Brimstone. Ask the player's
-- weapon for the combined beam or blood circle on first contact with the
-- club. Keep that single laser through release, landing and recall.
function L.watch(player, outs, brim, releasing)
    if #outs == 0 then return end
    local seen, pairs_ = {}, {}
    local function add(i, laser, circle)
        local list = seen[i] or {}
        seen[i] = list
        list[#list + 1] = { circle = circle, damage = laser.CollisionDamage, native = laser,
            radius = circle and tonumber(laser.Radius) or nil, subType = circle and laser.SubType or nil,
            brim = not circle and (BRIM_BEAMS[laser.Variant] or brim and laser.Variant == TECH_BEAM and laser.Timeout == -1),
            replace = brim and laser.Variant == TECH_BEAM and (
                circle and type(player.FireTechXLaser) == "function"
                or not circle and laser.Timeout == -1 and type(player.FireBrimstone) == "function"),
            offset = laser.PositionOffset and Vector(laser.PositionOffset.X, laser.PositionOffset.Y) or nil }
    end
    for _, e in ipairs(Isaac.FindByType(LASER)) do
        local laser = e:ToLaser()
        if laser and laser:Exists() and not laser:GetData().cbMjolnirKept then
            if isCircle(laser) then
                local parent = laser.Parent and GetPtrHash(laser.Parent)
                for i, out in ipairs(outs) do
                    if parent == GetPtrHash(out.club) then
                        -- Include the creation frame, before the first laser update.
                        L.fitRing(laser, out.club:GetData().cbMjolnirRingRadius)
                        local old = out.hammer.previousRing
                        if old then
                            local waiting = starting[GetPtrHash(laser)]
                            if waiting then waiting.previous = old
                            elseif old.Ref and old.Ref:Exists() then old.Ref.Visible = false end
                            out.hammer.previousRing = nil
                        end
                        add(i, laser, true)
                        break
                    end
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
            if not row.replace then row.attached = EntityPtr(row.native) end
        end
        for key, row in pairs(h.engineLasers or {}) do
            if releasing and row.circle and row.replace then
                -- The release scan only retires the departing club. The
                -- throw below determines this tick's one actual update.
                if row.native and row.native:Exists() and alive(h.keptLasers and h.keptLasers[key]) then
                    retire(row.native)
                end
            elseif row.replace then
                -- Once the native circle is gone the club is still the
                -- source of the growing radius, frozen on the thrown club.
                if row.circle then row.radius = out.club:GetData().cbMjolnirRingRadius or row.radius end
                local laser = keepOne(player, h, key, row, row.circle and h.spinAt or out.club.Position, nil, true)
                if row.native and row.native:Exists() then
                    if laser then retire(row.native)
                    else row.attached = EntityPtr(row.native) end
                elseif laser and row.attached then
                    local native = alive(row.attached)
                    if native then retire(native) end
                    row.attached = nil
                end
            end
            row.native = nil
        end
    end
end

-- The club emits its last native tether before the release update. Match it
-- while its club still exists. Transfer only a replacement that was already
-- following this thrower, never a neighbouring player's or familiar's beam.
function L.releaseSpin(player, st)
    local outs = {}
    for key, link in pairs(st.spinLinks or {}) do
        local ptr = st.spinClubs and st.spinClubs[key]
        local k = ptr and ptr.Ref
        local rows = link.engineLasers or {}
        if ((rows.beam1 and rows.beam1.replace) or (rows.ring1 and rows.ring1.replace)) and k and k:Exists() then
            outs[#outs + 1] = { hammer = link, club = k }
        end
    end
    if #outs > 0 then L.watch(player, outs, true, true) end
    local pending
    for _, link in pairs(st.spinLinks or {}) do
        local rows = link.engineLasers or {}
        local ring = rows.ring1 and rows.ring1.attached
        local nextLink = { home = link.home, previousRing = ring }
        for key, ptr in pairs(link.keptLasers or {}) do
            if rows[key] and rows[key].replace and alive(ptr) then
                nextLink.keptLasers = nextLink.keptLasers or {}
                nextLink.engineLasers = nextLink.engineLasers or {}
                nextLink.keptLasers[key], nextLink.engineLasers[key] = ptr, rows[key]
                link.keptLasers[key] = nil
            end
        end
        if nextLink.keptLasers or alive(ring) then
            pending = pending or {}
            pending[#pending + 1] = nextLink
        end
    end
    return pending
end

function L.handoff(pending, hammers)
    for _, link in ipairs(pending) do
        local home = link.home.Ref
        for _, h in ipairs(hammers or {}) do
            if home and h.state == "out" and not h.auto and not h.keptLasers and not h.previousRing
                and h.home.Ref and GetPtrHash(home) == GetPtrHash(h.home.Ref) then
                h.keptLasers, h.engineLasers = link.keptLasers, link.engineLasers
                h.previousRing = link.previousRing
                link.keptLasers = nil
                break
            end
        end
        L.drop(link)
    end
end

local function ringOffset(offset)
    if not offset then return end
    if offset.X == 0 and offset.Y == 0 then return Vector.Zero end
    local metric = type(Isaac.WorldToScreenDistance) == "function" and Isaac.WorldToScreenDistance(Vector(100, 100))
    local x = metric and metric.X > 0 and metric.X / 100 or 0.65
    local y = metric and metric.Y > 0 and metric.Y / 100 or 0.65
    return Vector(offset.X / x, offset.Y / y)
end

-- Use the visible Spin sprite, including the intermediate render between
-- game updates. A knife's entity origin is behind the head as it turns.
function L.poseSpin(link, head)
    local row = link.engineLasers and link.engineLasers.ring1
    if not row then return end
    local l = alive(link.keptLasers and link.keptLasers.ring1) or alive(row.attached)
    if l then l.PositionOffset = ringOffset(head - Isaac.WorldToScreen(l.Position) - l.SpriteOffset) end
end

-- The slam moves at render speed. Set the visual offset before entities are
-- drawn, without moving the attack or firing a second laser.
function L.pose(h, offset)
    local ptr = h.keptLasers and h.keptLasers.ring1
    local laser = alive(ptr)
    if not laser then return end
    local delta = ringOffset(offset)
    laser.PositionOffset = delta
    local row = h.engineLasers and h.engineLasers.ring1
    local previous = row and alive(row.attached)
    if previous then previous.PositionOffset = delta end
end

function L.keep(player, h, at, offset)
    if not h.engineLasers then return end
    local delta = ringOffset(offset)
    for key, row in pairs(h.engineLasers) do
        local kept = keepOne(player, h, key, row, at, delta, false)
        if kept and row.attached then
            local native = alive(row.attached)
            if native and row.circle and kept.FrameCount == 0 and delta then
                -- The replacement has no samples on its creation frame. Let
                -- the departing club draw its final circle until the handoff.
                native.PositionOffset = delta
            else
                if native then retire(native) end
                row.attached = nil
            end
        end
    end
end

function L.drop(h)
    for _, ptr in pairs(h.keptLasers or {}) do
        local laser = alive(ptr)
        if laser then retire(laser) end
    end
    h.keptLasers, h.engineLasers = nil, nil
end

return L
