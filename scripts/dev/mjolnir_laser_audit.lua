-- Decisions: docs/items/mjolnir.md (Technology and Tech X).
-- Observe the actual draw arguments and the room's render list. In particular,
-- FindByType omits some entities queued for removal that can still be drawn.
local A = {}
local active
local function fail(a, why)
    a.first = a.first or (tostring(Isaac.GetFrameCount()) .. " " .. why)
    a.errors = a.errors + 1
end

-- Independent sheet coordinates, not the weapon's positioning helper.
-- Stormbreaker: the head (12,17) relative to the planted ANM2 pivot (12.5,32).
-- Bone Club Spin: the centre of the steel block is 9 px below the pivot.
local function record(h, part, at, size)
    local a = active
    if not a or not a.ring then return end
    local f = Isaac.GetFrameCount()
    local draw = a.draws[h]
    if not draw or draw.frame ~= f then draw = { frame = f }; a.draws[h] = draw end
    if part == "rim" then draw.rim = at; return end
    draw.storm = part == "storm"
    draw.head = at + (draw.storm and Vector(-0.5 * size.X, -15 * size.Y) or Vector(0, 9 * size.Y))
end

local function blue(e)
    local c = e.Color
    local z = type(c.GetColorize) == "function" and c:GetColorize()
    return c.A > 0 and z and (z.A or z[4] or 0) > 0.5 and (z.B or z[3] or 0) > (z.R or z[1] or 0)
end

-- While the hammer moves, the sampled centre can trail Position by a
-- fraction of a step. Measure the diameter independently of that offset.
local function pathBounds(points)
    local left, right, top, bottom = math.huge, -math.huge, math.huge, -math.huge
    for i = 0, #points - 1 do
        local p = points:Get(i)
        left, right = math.min(left, p.X), math.max(right, p.X)
        top, bottom = math.min(top, p.Y), math.max(bottom, p.Y)
    end
    local rx, ry = (right - left) / 2, (bottom - top) / 2
    return left, top, rx, ry
end

local function ring(a, h)
    local draw = a.draws[h]
    local ptr = h.keptLasers and h.keptLasers.ring1
    local laser = ptr and ptr.Ref and ptr.Ref:ToLaser()
    if not draw or draw.frame ~= Isaac.GetFrameCount() or not draw.head or not draw.rim then
        return fail(a, "missing field or hammer draw")
    end
    if draw.storm ~= a.thor then return fail(a, "wrong planted sprite") end
    if not laser or not laser:Exists() or not laser.Visible or not laser:IsCircleLaser() or laser.Timeout <= 0 then
        return fail(a, "missing or fading circle")
    end
    -- The entity can stay blue while its sprite flashes native red.
    if not blue(laser) or not blue(laser:GetSprite()) then fail(a, "ring colour changed") end
    if laser.Variant == LaserVariant.THIN_RED then
        local spr = laser:GetSprite()
        if not spr:GetAnimation():match("^Laser%d+$") or spr:GetFrame() ~= 1 then
            fail(a, "pulsing circle frame " .. spr:GetFrame())
        end
    end
    local at = Isaac.WorldToScreen(laser.Position)
    local center = at + Isaac.WorldToScreenDistance(laser.PositionOffset) + laser.SpriteOffset
    local spot = Isaac.WorldToScreen(h.spot)
    local errorPx = math.max(center:Distance(draw.head), draw.rim:Distance(spot), at:Distance(spot))
    -- Radius alone stays nominal even when a new projectile shrinks and
    -- expands. Read the path itself, including the last outgoing circle on
    -- the render before the replacement has generated any samples.
    local points = laser:GetNonOptimizedSamples()
    local handoff = #points == 0 and h.tick == 0
    if handoff then
        local old = h.engineLasers.ring1.attached
        local native = old and old.Ref and old.Ref:ToLaser()
        if native and native:Exists() and native.Visible then points = native:GetNonOptimizedSamples() end
    end
    if #points < 4 then return fail(a, "no visible circle samples") end
    local left, top, rx, ry = pathBounds(points)
    local radiusError = math.max(math.abs(rx - laser.Radius), math.abs(ry - laser.Radius))
    if radiusError > 1 then fail(a, ("path radius %.1f/%.1f expected %.1f"):format(rx, ry, laser.Radius)) end
    if not handoff then
        local path = Isaac.WorldToScreen(Vector(left + rx, top + ry))
        errorPx = math.max(errorPx, path:Distance(spot))
    end
    -- Landing takes four render frames. Both the sprite and the ring follow
    -- the drop from the first draw. Once down, both must stay on the field.
    if draw.frame - h.landedAt >= 3 then
        a.settled = a.settled + 1
        errorPx = math.max(errorPx, center:Distance(draw.rim), draw.head:Distance(draw.rim))
    end
    a.worst = math.max(a.worst, errorPx)
    a.frames = a.frames + 1
    if errorPx > 1 then fail(a, ("ring/head/field %.2f px"):format(errorPx)) end
end

local function beam(a, st)
    local phase = st.spinLinks and "spin" or st.phase
    if phase == "hand" then return end
    local count, current = 0, nil
    for _, e in ipairs(Isaac.GetRoomEntities()) do
        if e.Visible and e.Type == EntityType.ENTITY_LASER then
            local l = e:ToLaser()
            if l and not l:IsCircleLaser() then
                count, current = count + 1, l
            end
        elseif e.Visible and e.Type == EntityType.ENTITY_EFFECT and e.Variant == EffectVariant.LASER_IMPACT
            and e.Parent and e.Parent.Type == EntityType.ENTITY_LASER and e.Parent.Variant == LaserVariant.THIN_RED then
            fail(a, "residual native impact in " .. phase)
        end
    end
    if phase == "spin" and not a.seed and count == 0 then return end -- waiting for the first native tether
    a.frames = a.frames + 1
    a.phases[phase] = true
    if count ~= 1 then return fail(a, phase .. " visible beams " .. count) end
    if not a.combined(current) or not blue(current) or not blue(current:GetSprite()) then fail(a, phase .. " wrong variant or colour") end
    if a.seed and a.seed ~= current.InitSeed then fail(a, "beam replaced in " .. phase) end
    if a.offset and a.offset:Distance(current.PositionOffset) > 0.1 then fail(a, "beam height jumped in " .. phase) end
    a.seed, a.offset = current.InitSeed, Vector(current.PositionOffset.X, current.PositionOffset.Y)
end

local function sample()
    local a = active
    if not a then return end
    local p = a.player.Ref
    local st = p and ConchBlessing.mjolnir._test.state(p:ToPlayer())
    if not st then return fail(a, "no holder state") end
    if a.ring then
        if a.charge and (st.spinLinks or st.phase == "out") then
            local count = 0
            for _, e in ipairs(Isaac.GetRoomEntities()) do
                local l = e.Visible and e.Type == EntityType.ENTITY_LASER and e:ToLaser()
                if l and l:IsCircleLaser() then
                    count = count + 1
                    if not blue(l) or not blue(l:GetSprite()) then fail(a, "untinted moving circle") end
                    if l.FrameCount == 0 then
                        local ps = l:GetNonOptimizedSamples()
                        if #ps < 4 then return fail(a, "no initial circle samples") end
                        local _, _, rx, ry = pathBounds(ps)
                        if math.max(math.abs(rx - l.Radius), math.abs(ry - l.Radius)) > 1 then
                            fail(a, ("initial path %.1f/%.1f expected %.1f"):format(rx, ry, l.Radius))
                        end
                    end
                end
            end
            if count > 0 then a.started = true end
            if a.started and count ~= 1 then fail(a, "moving circles " .. count) end
        end
        for _, h in ipairs(st.hammers or {}) do
            if h.state == "planted" then ring(a, h) end
        end
    else
        beam(a, st)
    end
end

local function observe()
    if not active or active.exception then return end
    local ok, err = pcall(sample)
    if not ok then
        active.exception = true
        fail(active, tostring(err))
    end
end

function A.stop()
    if not active then return end
    ConchBlessing.mjolnir.tracePlant = nil
    ConchBlessing:RemoveCallback(ModCallbacks.MC_POST_RENDER, observe)
    active = nil
end

function A.start(player, ctx, isRing, thor, combined)
    A.stop()
    local a = { player = EntityPtr(player), ring = isRing, thor = thor, combined = combined,
        draws = {}, frames = 0, phases = {}, worst = 0, settled = 0, errors = 0 }
    active, ctx.laserAudit = a, a
    ConchBlessing.mjolnir.tracePlant = record
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_RENDER, observe)
    table.insert(ctx.cleanupFns, A.stop)
end

function A.check(_, ctx)
    local a = ctx.laserAudit
    A.stop()
    local p = a.phases
    local covered = a.ring and a.settled > 0 and a.frames > a.settled or p.spin and p.out and p.planted and p.back
    return covered == true and (not a.charge or a.started == true) and a.errors == 0, ("samples=%d settled=%d max=%.2fpx errors=%d first=%s"):format(
        a.frames, a.settled, a.worst, a.errors, a.first or "-")
end

return A
