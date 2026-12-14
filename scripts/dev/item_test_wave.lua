local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- 파동 (Wave): the lifecycle contract and its cases. The expected numbers are
-- the user's design (2026-12-12), written out here rather than read from the
-- module: every tear the holder fires becomes a 70-degree wave that sweeps out
-- to their range and strikes each target once for the tear's damage times
-- 0.25 + 1.25 x s(x), s being a 2D wave's 1/sqrt amplitude over x = distance /
-- reach (knee 0.35), so 150% at the source and 25% at the edge. Every case
-- fires real tears with the shooting key and reads the HP the targets really
-- lost and each hit the engine reports.
local S = require("scripts.dev.item_scenarios")
local H = require("scripts.dev.item_test_support")
local C = {}

local function W() return ConchBlessing.wave end
local function T() return W()._test end
local function evidence() return T().evidence() end

local TARGET_HP = 1000

-- The design's falloff (2026-12-13), independent of the module's copy: full
-- at the source, nothing at the end of the reach.
local function expectedShare(at, reach)
    local x = math.max(0, math.min(1, at / reach))
    return 1 - x * x
end

-- ------------------------------------------------------------------ observers
-- Every hit while `hits` is a table: { target, amount, carrier, source }.
local hits
-- Every tear the player fires while `fired` is a table: { ref, x, y, damage }.
local fired

local function on(id, fn, priority)
    if type(id) ~= "number" then return end
    if priority and ConchBlessing.AddPriorityCallback then
        ConchBlessing:AddPriorityCallback(id, priority, fn)
    else
        ConchBlessing:AddCallback(id, fn)
    end
end

on(ModCallbacks.MC_POST_ENTITY_TAKE_DMG or ModCallbacks.MC_ENTITY_TAKE_DMG, function(_, entity, amount, flags, source)
    if not hits or entity.Type == EntityType.ENTITY_PLAYER then return end
    local from = source and source.Entity
    hits[#hits + 1] = { target = GetPtrHash(entity), amount = amount, flags = flags,
        carrier = from and from.Type == EntityType.ENTITY_TEAR and from:GetData()[W().CARRIER] == true or false,
        source = from and string.format("%d.%d", from.Type, from.Variant) or "none", frame = Game():GetFrameCount() }
end)

-- Default priority: before the wave takes the tear (LATE), so it is still as fired.
on(ModCallbacks.MC_POST_FIRE_TEAR, function(_, tear)
    local spawner = fired and tear.SpawnerEntity
    if spawner and spawner:ToPlayer() then
        fired[#fired + 1] = { ref = EntityPtr(tear), x = tear.Position.X, y = tear.Position.Y,
            damage = tear.CollisionDamage }
    end
end)

-- ------------------------------------------------------------------ helpers
local function give(player, id, copies)
    while player:GetCollectibleNum(id) < copies do player:AddCollectible(id, 0, false) end
    while player:GetCollectibleNum(id) > copies do player:RemoveCollectible(id) end
end

local function requireModule(plan)
    plan.require("Wave module ready", function()
        return W() and W()._test and true or nil, "module missing"
    end)
end

local function visibleTears(player)
    local count = 0
    for _, entity in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do
        local owner = entity.SpawnerEntity
        if entity.Visible and owner and GetPtrHash(owner) == GetPtrHash(player) then count = count + 1 end
    end
    return count
end

local function clear(ctx)
    H.stopShooting()
    hits, fired = nil, nil
    for _, t in ipairs(ctx.targets or {}) do
        if t.npc and t.npc:Exists() then t.npc:Remove() end
    end
    ctx.targets = nil
    for _, tear in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do tear:Remove() end
    if W() then T().reset() end
end

local function setup(plan, id, copies)
    requireModule(plan)
    plan.act(function(player, ctx)
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function() clear(ctx) end)
        if copies then give(player, id, copies) end
        T().reset()
        T().resetEvidence()
    end)
    plan.wait(2)
end

-- Where the player stands: the left middle of the room, shooting right.
local function spotOf(room) return Vector(room:GetTopLeftPos().X + 60, room:GetCenterPos().Y) end

local function pinAll(player, ctx)
    if ctx.spot then player.Position, player.Velocity = ctx.spot, Vector.Zero end
    for _, t in ipairs(ctx.targets or {}) do
        if t.npc and t.npc:Exists() then t.npc.Position, t.npc.Velocity = t.spot, Vector.Zero end
    end
end

-- Harmless 1000-HP targets pinned at `offsets` ({ x, y } pairs) from the player's spot.
local function withTargets(plan, offsets, spotFn)
    plan.act(function(player, ctx)
        ctx.spot = (spotFn or spotOf)(Game():GetRoom())
        player.Position, player.Velocity = ctx.spot, Vector.Zero
        ctx.targets = {}
        for i, pair in ipairs(offsets) do
            local offset = Vector(pair[1], pair[2])
            local npc = H.target(player, true)
            npc.HitPoints, npc.MaxHitPoints = TARGET_HP, TARGET_HP
            ctx.targets[i] = { npc = npc, spot = ctx.spot + offset, offset = offset }
            npc.Position = ctx.targets[i].spot
        end
    end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        for _, t in ipairs(ctx.targets) do
            local ready, why = H.targetReady(t.npc)
            if not ready then return false, why end
        end
        return true
    end, 40, "the targets are ready")
    plan.require("the targets stand where the case put them", function(_, ctx)
        for i, t in ipairs(ctx.targets) do
            if not t.npc:Exists() or t.npc.Position:Distance(t.spot) > 1 then
                return nil, string.format("target %d at %.1f,%.1f (want %.1f,%.1f)", i, t.npc.Position.X,
                    t.npc.Position.Y, t.spot.X, t.spot.Y)
            end
            t.hash = GetPtrHash(t.npc)
        end
        return true
    end)
end

-- Fires `shots` real tears to the right and waits until every wave has run
-- its course and no tear of the player's is left.
local function fire(plan, shots)
    plan.act(function(player, ctx)
        hits, fired = {}, {}
        ctx.hits, ctx.fired = hits, fired
        ctx.visible = 0
        for _, t in ipairs(ctx.targets or {}) do t.before = t.npc.HitPoints end
        H.shoot(player, "$tears", ctx, shots)
    end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        ctx.visible = math.max(ctx.visible, visibleTears(player))
        return #fired >= shots, string.format("%d of %d tears fired", #fired, shots)
    end, 120, string.format("%d tear%s fired", shots, shots == 1 and "" or "s"))
    plan.act(function() H.stopShooting() end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        ctx.visible = math.max(ctx.visible, visibleTears(player))
        if #W().waves() > 0 then return false, #W().waves() .. " waves still spreading" end
        local tears = #Isaac.FindByType(EntityType.ENTITY_TEAR)
        return tears == 0, tears .. " tears left"
    end, 150, "every wave has run its course")
    plan.wait(3) -- the engine's HP buffer settles
    plan.act(function(player, ctx)
        pinAll(player, ctx)
        hits, fired = nil, nil
        for _, t in ipairs(ctx.targets or {}) do t.lost = t.before - t.npc.HitPoints end
    end)
end

local function hitsOn(ctx, hash)
    local list = {}
    for _, hit in ipairs(ctx.hits) do
        if hit.target == hash then list[#list + 1] = hit end
    end
    return list
end

-- The share a target at `t` should take from the first tear's wave.
local function expectedFor(player, ctx, t)
    local origin = ctx.fired[1]
    local dx, dy = t.spot.X - origin.x, t.spot.Y - origin.y
    local at = math.max(0, math.sqrt(dx * dx + dy * dy) - t.npc.Size)
    local reach = math.max(60, player.TearRange)
    return expectedShare(at, reach), at, reach
end

local function sum(list)
    local total = 0
    for _, hit in ipairs(list) do total = total + hit.amount end
    return total
end

-- ------------------------------------------------------------------ lifecycle
-- n copies: a tear becomes an unseen carrier and its wave strikes a target
-- 140 to the right once for the falloff share of the tear's damage; with
-- none, the tear is an ordinary visible tear and hits for its full damage.
C.WAVE = { stage = function(plan, id, n)
    setup(plan, id)
    withTargets(plan, { { 140, 0 } })
    fire(plan, 1)
    if n > 0 then
        plan.check(string.format("%d cop%s: the tear became a wave that struck the target once", n,
            n == 1 and "y" or "ies"), function(player, ctx)
            local t = ctx.targets[1]
            local list = hitsOn(ctx, t.hash)
            local share, at = expectedFor(player, ctx, t)
            local want = ctx.fired[1].damage * share
            local got = list[1] and list[1].amount or 0
            return #list == 1 and list[1].carrier and math.abs(got - want) <= 0.01 * want
                and math.abs(t.lost - got) <= 0.01,
                string.format("hits=%d amount=%.3f want=%.3f (damage %.2f x %.3f at %.1f) carrier=%s lost=%.3f",
                    #list, got, want, ctx.fired[1].damage, share, at, tostring(list[1] and list[1].carrier), t.lost)
        end)
        plan.check("no tear of the holder's was ever seen, and the carrier is gone", function(_, ctx)
            local e = evidence()
            return ctx.visible == 0 and e.fired == 1 and e.ended == 1 and e.lost == 0 and e.fallback == 0,
                string.format("visible=%d fired=%d ended=%d lost=%d fallback=%d forced=%d skipped=%d", ctx.visible,
                    e.fired, e.ended, e.lost, e.fallback, e.forced, e.skipped)
        end)
    else
        plan.check("without Wave the tear is an ordinary tear", function(_, ctx)
            local t = ctx.targets[1]
            local list = hitsOn(ctx, t.hash)
            local want = ctx.fired[1] and ctx.fired[1].damage or 0
            return evidence().fired == 0 and ctx.visible >= 1 and #list == 1 and not list[1].carrier
                and math.abs(list[1].amount - want) <= 0.01,
                string.format("waves=%d visible=%d hits=%d amount=%.3f want=%.3f", evidence().fired, ctx.visible,
                    #list, list[1] and list[1].amount or 0, want)
        end)
    end
    plan.act(function(_, ctx)
        for _, t in ipairs(ctx.targets or {}) do
            if t.npc:Exists() then t.npc:Remove() end
        end
        ctx.targets = nil
    end)
end }

-- ------------------------------------------------------------------ cases
-- Three targets in a line: the wave passes through all, nearest first, each
-- once, each for the design's share at its distance.
S.add("WAVE", "falloff", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    withTargets(plan, { { 50, 0 }, { 130, 0 }, { 210, 0 } })
    fire(plan, 1)
    for i = 1, 3 do
        plan.check(string.format("target %d struck once for its share", i), function(player, ctx)
            local t = ctx.targets[i]
            local list = hitsOn(ctx, t.hash)
            local share, at, reach = expectedFor(player, ctx, t)
            local want = ctx.fired[1].damage * share
            local got = list[1] and list[1].amount or 0
            return #list == 1 and math.abs(got - want) <= 0.01 * want and math.abs(t.lost - got) <= 0.01,
                string.format("hits=%d amount=%.3f want=%.3f (x%.3f at %.1f of %.0f) lost=%.3f", #list, got, want,
                    share, at, reach, t.lost)
        end)
    end
    plan.check("nearer targets were struck first and harder", function(_, ctx)
        local order, amounts = {}, {}
        for _, hit in ipairs(ctx.hits) do
            for i, t in ipairs(ctx.targets) do
                if hit.target == t.hash then order[#order + 1] = i; amounts[i] = hit.amount end
            end
        end
        local ok = order[1] == 1 and order[2] == 2 and order[3] == 3
            and (amounts[1] or 0) > (amounts[2] or 0) and (amounts[2] or 0) > (amounts[3] or 0)
        return ok, string.format("order=%s amounts=%.3f %.3f %.3f", table.concat(order, ","), amounts[1] or 0,
            amounts[2] or 0, amounts[3] or 0)
    end)
end)

-- The fan is 70 degrees wide: a target 20 degrees off the line is struck,
-- one 50 degrees off and one behind the player are not.
-- A test-only damage for the fan's width (restored at cleanup).
local benchDamage
if ConchBlessing.AddPriorityCallback then
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_EVALUATE_CACHE, 10000, function(_, player, flag)
        if benchDamage and flag == CacheFlag.CACHE_DAMAGE then player.Damage = benchDamage end
    end)
end
local function setDamage(player, value)
    benchDamage = value
    player:AddCacheFlags(CacheFlag.CACHE_DAMAGE)
    player:EvaluateItems()
end

-- The fan widens with the holder's damage: at Isaac's 3.5 it is 33 degrees
-- wide, at 30 about 57; it never reaches 50 degrees to a side.
S.add("WAVE", "cone", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    local function at(degrees, distance)
        local r = math.rad(degrees)
        return { math.cos(r) * distance, math.sin(r) * distance }
    end
    plan.act(function(player, ctx)
        table.insert(ctx.cleanupFns, function() setDamage(player, nil) end)
        setDamage(player, 3.5)
    end)
    withTargets(plan, { at(8, 140), at(30, 140), at(50, 140), { -40, 0 } })
    fire(plan, 1)
    plan.check("damage 3.5: 8 degrees off struck, 30 and 50 degrees off untouched", function(player, ctx)
        local t = ctx.targets
        local a, b, c = #hitsOn(ctx, t[1].hash), #hitsOn(ctx, t[2].hash), #hitsOn(ctx, t[3].hash)
        return a == 1 and b == 0 and c == 0 and t[1].lost > 0,
            string.format("width %.1f deg | 8deg hits=%d 30deg hits=%d 50deg hits=%d", T().angleOf(player), a, b, c)
    end)
    plan.act(function(player) setDamage(player, 30) end)
    plan.wait(2)
    fire(plan, 1)
    plan.check("damage 30: 30 degrees off struck, 50 degrees off and behind untouched", function(player, ctx)
        local t = ctx.targets
        local b, c, d = #hitsOn(ctx, t[2].hash), #hitsOn(ctx, t[3].hash), #hitsOn(ctx, t[4].hash)
        return b == 1 and c == 0 and d == 0 and t[2].lost > 0 and t[3].lost == 0 and t[4].lost == 0,
            string.format("width %.1f deg | 30deg hits=%d lost=%.3f 50deg hits=%d behind hits=%d", T().angleOf(player),
                b, t[2].lost, c, d)
    end)
end)

-- The holder's damage x0.4, tears x2 and range x2, gone with the item.
S.add("WAVE", "stats", { conditions = true }, function(plan, id)
    local function read(player)
        return { damage = player.Damage, tears = 30 / (player.MaxFireDelay + 1), range = player.TearRange }
    end
    plan.act(function(player, ctx)
        ctx.cleanupFns = ctx.cleanupFns or {}
        ctx.base = read(player)
        give(player, id, 1)
    end)
    plan.wait(3)
    plan.check("held: damage x0.4, tears x2, range x2", function(player, ctx)
        local now, base = read(player), ctx.base
        local d, t, r = now.damage / base.damage, now.tears / base.tears, now.range / base.range
        return math.abs(d - 0.4) < 0.01 and math.abs(t - 2) < 0.02 and math.abs(r - 2) < 0.01,
            string.format("damage %.2f -> %.2f (x%.3f) tears %.2f -> %.2f (x%.3f) range %.1f -> %.1f (x%.3f)",
                base.damage, now.damage, d, base.tears, now.tears, t, base.range, now.range, r)
    end)
    plan.act(function(player) give(player, id, 0) end)
    plan.wait(3)
    plan.check("lost: every stat back", function(player, ctx)
        local now, base = read(player), ctx.base
        return math.abs(now.damage - base.damage) < 0.01 and math.abs(now.tears - base.tears) < 0.02
            and math.abs(now.range - base.range) < 0.5,
            string.format("damage %.2f/%.2f tears %.2f/%.2f range %.1f/%.1f", now.damage, base.damage, now.tears,
                base.tears, now.range, base.range)
    end)
end)

-- Knockback (user request 2026-12-13): the strike is the tear forced into the
-- target heading outward, so the engine's own knockback pushes it away from
-- the shooter, and Pisces' knockback tears push it further. The target is
-- held until it is struck and then let go; how far it went in the next 8
-- updates is the push. Plain tears with and without Pisces are the control.
S.add("WAVE", "knockback", { conditions = true }, function(plan, id)
    local PISCES = CollectibleType.COLLECTIBLE_PISCES
    local function arm(label, wave, pisces)
        plan.act(function(player, ctx)
            give(player, id, wave and 1 or 0)
            while player:GetCollectibleNum(PISCES) < (pisces and 1 or 0) do player:AddCollectible(PISCES, 0, false) end
            while player:GetCollectibleNum(PISCES) > (pisces and 1 or 0) do player:RemoveCollectible(PISCES) end
            T().reset()
            T().resetEvidence()
        end)
        plan.wait(3)
        withTargets(plan, { { 100, 0 } })
        plan.act(function(player, ctx)
            hits, fired = {}, {}
            ctx.hits, ctx.fired = hits, fired
            ctx.struckAt = nil
            H.shoot(player, "$tears", ctx, 1)
        end)
        plan.waitUntil(function(player, ctx)
            player.Position, player.Velocity = ctx.spot, Vector.Zero
            local t = ctx.targets[1]
            if not ctx.struckAt then
                if #hitsOn(ctx, t.hash) > 0 then
                    ctx.struckAt = Game():GetFrameCount()
                    H.stopShooting()
                else
                    t.npc.Position, t.npc.Velocity = t.spot, Vector.Zero
                end
            end
            return ctx.struckAt ~= nil and Game():GetFrameCount() >= ctx.struckAt + 8, "waiting for the strike"
        end, 150, label .. ": the target is struck")
        plan.act(function(_, ctx)
            local t = ctx.targets[1]
            ctx.push = ctx.push or {}
            ctx.push[label] = { x = t.npc.Position.X - t.spot.X, y = t.npc.Position.Y - t.spot.Y }
            hits, fired = nil, nil
            if t.npc:Exists() then t.npc:Remove() end
            ctx.targets = nil
            for _, tear in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do tear:Remove() end
        end)
        plan.wait(3)
    end
    requireModule(plan)
    plan.act(function(player, ctx)
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function()
            clear(ctx)
            while player:GetCollectibleNum(PISCES) > 0 do player:RemoveCollectible(PISCES) end
        end)
    end)
    arm("tear", false, false)
    arm("tear+pisces", false, true)
    arm("wave", true, false)
    arm("wave+pisces", true, true)
    local function fmt(p) return p and string.format("%.1f,%.1f", p.x, p.y) or "none" end
    plan.note("KNOCKBACK", function(_, ctx)
        local p = ctx.push or {}
        return string.format("pushed (x,y) | tear %s | tear+Pisces %s | wave %s | wave+Pisces %s", fmt(p.tear),
            fmt(p["tear+pisces"]), fmt(p.wave), fmt(p["wave+pisces"]))
    end)
    plan.check("a wave's strike pushes the target away from the shooter", function(_, ctx)
        local w = ctx.push and ctx.push.wave
        return w ~= nil and w.x > 0, "wave push " .. fmt(w)
    end)
    plan.check("with Pisces the wave pushes it clearly further, as Pisces does to a tear", function(_, ctx)
        local p = ctx.push or {}
        local w, wp, t, tp = p.wave, p["wave+pisces"], p.tear, p["tear+pisces"]
        local ok = w and wp and t and tp and wp.x > w.x + 5 and wp.x > 0.5 * (tp.x - t.x) + w.x
        return ok and true or false, string.format("wave %s -> wave+Pisces %s (tear %s -> tear+Pisces %s)", fmt(w),
            fmt(wp), fmt(t), fmt(tp))
    end)
end)

-- A measurement (by name only): where the real Continuum's tear goes out of
-- the room and comes back in. One plain tear fired right; its x and y logged
-- every update beside the room's inner corners.
-- Real shooting keys for probes: { hash = player, action = ButtonAction }.
local probeShoot
on(ModCallbacks.MC_INPUT_ACTION, function(_, entity, hook, action)
    if not probeShoot or not entity or GetPtrHash(entity) ~= probeShoot.hash or action ~= probeShoot.action then
        return
    end
    if hook == InputHook.GET_ACTION_VALUE then return 1 end
    return true
end)

-- Manual measurement (no checks): how real Tractor Beam tears move when the
-- player moves sideways after firing, and when the aim turns while they fly.
S.add("WAVE", "tractor_probe", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player, ctx)
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function()
            probeShoot = nil
            while player:GetCollectibleNum(CollectibleType.COLLECTIBLE_TRACTOR_BEAM) > 0 do
                player:RemoveCollectible(CollectibleType.COLLECTIBLE_TRACTOR_BEAM)
            end
        end)
        give(player, id, 0)
        player:AddCollectible(CollectibleType.COLLECTIBLE_TRACTOR_BEAM, 0, false)
        local room = Game():GetRoom()
        local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
        ctx.spot = Vector(tl.X + 80, (tl.Y + br.Y) / 2 - 40)
        player.Position = ctx.spot
    end)
    plan.wait(20)
    local function phase(label, steer)
        plan.act(function(player, ctx)
            for _, t in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do t:Remove() end
            player.Position, player.Velocity = ctx.spot, Vector.Zero
            ctx.first, ctx.updates, ctx.track = nil, 0, {}
            ctx.known = {}
            probeShoot = { hash = GetPtrHash(player), action = ButtonAction.ACTION_SHOOTRIGHT }
        end)
        plan.waitUntil(function(player, ctx)
            ctx.updates = ctx.updates + 1
            if not ctx.first then
                for _, t in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do
                    if t.SpawnerEntity and GetPtrHash(t.SpawnerEntity) == GetPtrHash(player) then
                        ctx.first = EntityPtr(t)
                        ctx.firstAt = ctx.updates
                        break
                    end
                end
            end
            steer(player, ctx)
            local t = ctx.first and ctx.first.Ref
            if t and t:Exists() then
                local tear = t:ToTear()
                ctx.track[#ctx.track + 1] = string.format("%d:t%.0f,%.0f p%.0f,%.0f v%.1f,%.1f", ctx.updates,
                    t.Position.X, t.Position.Y, player.Position.X, player.Position.Y, t.Velocity.X, t.Velocity.Y)
            end
            return ctx.updates >= 36, "tracking"
        end, 40, label .. " tracked")
        plan.act(function() probeShoot = nil end)
        plan.note("TRACTOR " .. label, function(_, ctx)
            return string.format("first tear at update %s | %s", tostring(ctx.firstAt), table.concat(ctx.track, " "))
        end)
        plan.wait(30)
    end
    -- the player walks down 4 a step from update 8, still shooting right
    phase("move", function(player, ctx)
        if ctx.updates >= 8 and ctx.updates <= 28 then
            player.Position = Vector(ctx.spot.X, ctx.spot.Y + 4 * (ctx.updates - 7))
        else
            player.Position = player.Position
        end
        player.Velocity = Vector.Zero
    end)
    -- the player stands still and stops shooting at update 4
    phase("release", function(player, ctx)
        player.Position, player.Velocity = ctx.spot, Vector.Zero
        if ctx.updates >= 4 then probeShoot = nil end
    end)
    -- the aim turns up at update 8
    phase("turn", function(player, ctx)
        player.Position, player.Velocity = ctx.spot, Vector.Zero
        if ctx.updates >= 8 and probeShoot then probeShoot.action = ButtonAction.ACTION_SHOOTUP end
    end)
end)
S.rows[#S.rows].manual = true

-- Manual measurement (no checks): real Tech X rings without the wave, charged
-- for a few lengths, alone and with Brimstone or Technology: when the ring
-- appears and its radius, speed and kind.
local laserLog
on(ModCallbacks.MC_POST_LASER_INIT, function(_, laser)
    if not laserLog then return end
    laserLog[#laserLog + 1] = string.format("init f%d %d.%d.%d circle=%s r=%.1f", Game():GetFrameCount(),
        laser.Type, laser.Variant, laser.SubType, tostring(laser:IsCircleLaser()), laser.Radius or -1)
end)
-- Manual measurement (no checks): Tech X fired standing and while moving,
-- without the wave (the real ring tracked over its life) and with it (each
-- ring wave as made): radius, speed, direction and where it starts.
S.add("WAVE", "techx_move_probe", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player, ctx)
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function()
            probeShoot = nil
            while player:GetCollectibleNum(CollectibleType.COLLECTIBLE_TECH_X) > 0 do
                player:RemoveCollectible(CollectibleType.COLLECTIBLE_TECH_X)
            end
        end)
        player:AddCollectible(CollectibleType.COLLECTIBLE_TECH_X, 0, false)
        local room = Game():GetRoom()
        ctx.center = room:GetCenterPos()
    end)
    local function shot(label, wave, vx, vy)
        plan.act(function(player, ctx)
            give(player, id, wave and 1 or 0)
            for _, l in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do l:Remove() end
            player.Position, player.Velocity = ctx.center + Vector(-200, -vy * 12), Vector.Zero
            ctx.updates, ctx.track, ctx.seen, ctx.made = 0, {}, {}, {}
            ctx.waves0 = #W().waves()
            probeShoot = { hash = GetPtrHash(player), action = ButtonAction.ACTION_SHOOTRIGHT }
        end)
        plan.wait(5)
        plan.waitUntil(function(player, ctx)
            ctx.updates = ctx.updates + 1
            player.Velocity = Vector(vx, vy)
            if ctx.updates == 30 then probeShoot = nil end
            for _, l in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do
                local laser = l:ToLaser()
                local h = GetPtrHash(l)
                ctx.seen[h] = (ctx.seen[h] or 0) + 1
                local k = ctx.seen[h]
                if laser:IsCircleLaser() and (k <= 3 or k % 8 == 0) then
                    ctx.track[#ctx.track + 1] = string.format("age%d r=%.1f off%.0f,%.0f v%.1f,%.1f", k, laser.Radius,
                        l.Position.X - player.Position.X, l.Position.Y - player.Position.Y, l.Velocity.X, l.Velocity.Y)
                end
            end
            for _, w in ipairs(W().waves()) do
                if w.ringRadius and not ctx.made[w] then
                    ctx.made[w] = true
                    ctx.track[#ctx.track + 1] = string.format("WAVE r=%.1f speed=%.2f dir %.2f,%.2f centre off %.0f,%.0f player v%.1f,%.1f",
                        w.ringRadius, w.speed, w.ux, w.uy, w.ox - player.Position.X, w.oy - player.Position.Y,
                        player.Velocity.X, player.Velocity.Y)
                end
            end
            return ctx.updates >= 70, "tracking"
        end, 90, label .. " tracked")
        plan.note("TECHX MOVE " .. label, function(_, ctx) return table.concat(ctx.track, " ; ") end)
        plan.act(function(player) probeShoot = nil; player.Velocity = Vector.Zero end)
        plan.wait(15)
    end
    shot("real, standing", false, 0, 0)
    shot("real, moving down", false, 0, 4)
    shot("real, moving left", false, -4, 0)
    shot("wave, standing", true, 0, 0)
    shot("wave, moving down", true, 0, 4)
    shot("wave, moving left", true, -4, 0)
end)
S.rows[#S.rows].manual = true

S.add("WAVE", "techx_probe", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player, ctx)
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function()
            probeShoot, laserLog = nil, nil
            for _, item in ipairs({ "TECH_X", "BRIMSTONE", "TECHNOLOGY" }) do
                local c = CollectibleType["COLLECTIBLE_" .. item]
                while player:GetCollectibleNum(c) > 0 do player:RemoveCollectible(c) end
            end
        end)
        give(player, id, 0)
        player:AddCollectible(CollectibleType.COLLECTIBLE_TECH_X, 0, false)
        local room = Game():GetRoom()
        local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
        ctx.spot = Vector(tl.X + 60, (tl.Y + br.Y) / 2)
    end)
    plan.wait(10)
    local function shot(label, charge, extra)
        if extra then
            plan.act(function(player) player:AddCollectible(CollectibleType["COLLECTIBLE_" .. extra], 0, false) end)
            plan.wait(5)
        end
        plan.act(function(player, ctx)
            for _, l in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do l:Remove() end
            player.Position, player.Velocity = ctx.spot, Vector.Zero
            ctx.updates, ctx.track, ctx.seen = 0, {}, {}
            laserLog = {}
            probeShoot = { hash = GetPtrHash(player), action = ButtonAction.ACTION_SHOOTRIGHT }
        end)
        plan.waitUntil(function(player, ctx)
            ctx.updates = ctx.updates + 1
            player.Position, player.Velocity = ctx.spot, Vector.Zero
            if ctx.updates == charge then
                probeShoot = nil
                ctx.release = Game():GetFrameCount()
            end
            for _, l in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do
                local laser = l:ToLaser()
                local h = GetPtrHash(l)
                ctx.seen[h] = (ctx.seen[h] or 0) + 1
                if ctx.seen[h] <= 6 or ctx.seen[h] % 10 == 0 then
                    ctx.track[#ctx.track + 1] = string.format("u%d %d.%d circle=%s r=%.1f p%.0f,%.0f v%.1f,%.1f to=%d vis=%s dmg=%.2f",
                        ctx.updates, l.Variant, l.SubType, tostring(laser:IsCircleLaser()), laser.Radius,
                        l.Position.X, l.Position.Y, l.Velocity.X, l.Velocity.Y, laser.Timeout, tostring(l.Visible),
                        l.CollisionDamage)
                end
            end
            return ctx.updates >= charge + 45, "tracking"
        end, charge + 60, label .. " tracked")
        plan.act(function() probeShoot = nil end)
        plan.note("TECHX " .. label, function(player, ctx)
            local track = {}
            for i = 1, math.min(3, #ctx.track) do track[i] = ctx.track[i] end
            return string.format("charge %d, released f%s, maxdelay %.1f, brimstone=%d technology=%d | %s | %s", charge,
                tostring(ctx.release), player.MaxFireDelay, player:GetCollectibleNum(CollectibleType.COLLECTIBLE_BRIMSTONE),
                player:GetCollectibleNum(CollectibleType.COLLECTIBLE_TECHNOLOGY), table.concat(laserLog or {}, " ; "),
                table.concat(track, " ; "))
        end)
        plan.act(function() laserLog = nil end)
        plan.wait(20)
    end
    shot("short", 6)
    shot("mid", 20)
    shot("full", 60)
    shot("technology full", 60, "TECHNOLOGY")
    shot("technology + brimstone full", 60, "BRIMSTONE")
    plan.act(function(player)
        while player:GetCollectibleNum(CollectibleType.COLLECTIBLE_TECHNOLOGY) > 0 do
            player:RemoveCollectible(CollectibleType.COLLECTIBLE_TECHNOLOGY)
        end
    end)
    plan.wait(5)
    shot("brimstone full", 60)
end)
S.rows[#S.rows].manual = true

S.add("WAVE", "continuum_probe", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player, ctx)
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function()
            H.stopShooting()
            while player:GetCollectibleNum(CollectibleType.COLLECTIBLE_CONTINUUM) > 0 do
                player:RemoveCollectible(CollectibleType.COLLECTIBLE_CONTINUUM)
            end
        end)
        give(player, id, 0)
        player:AddCollectible(CollectibleType.COLLECTIBLE_CONTINUUM, 0, false)
        local room = Game():GetRoom()
        local br = room:GetBottomRightPos()
        ctx.spot = Vector(br.X - 100, spotOf(room).Y)
        player.Position = ctx.spot
    end)
    plan.wait(3)
    plan.act(function(player, ctx)
        ctx.track, ctx.updates = {}, 0
        local room = Game():GetRoom()
        local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
        -- one right from 100 short of the right wall, one down from 60 short of the bottom
        ctx.right = EntityPtr(player:FireTear(Vector(br.X - 100, (tl.Y + br.Y) / 2), Vector(10, 0), false, true, false))
        ctx.down = EntityPtr(player:FireTear(Vector((tl.X + br.X) / 2, br.Y - 60), Vector(0, 10), false, true, false))
        ctx.trackDown = {}
    end)
    plan.waitUntil(function(player, ctx)
        player.Position, player.Velocity = ctx.spot, Vector.Zero
        ctx.updates = ctx.updates + 1
        for _, pair in ipairs({ { ctx.right, ctx.track }, { ctx.down, ctx.trackDown } }) do
            local tear = pair[1].Ref and pair[1].Ref:ToTear()
            if tear and tear:Exists() then
                local list = pair[2]
                list[#list + 1] = string.format("%d:%.0f,%.0f", ctx.updates, tear.Position.X, tear.Position.Y)
            end
        end
        return ctx.updates >= 60, "tracking"
    end, 70, "the tears are tracked")
    plan.note("CONTINUUM", function(_, ctx)
        local room = Game():GetRoom()
        local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
        return string.format("room inner %.0f,%.0f - %.0f,%.0f width %d | right %s | down %s", tl.X, tl.Y, br.X,
            br.Y, room:GetGridWidth(), table.concat(ctx.track, " "), table.concat(ctx.trackDown, " "))
    end)
end)
S.rows[#S.rows].manual = true

local ctxSpot
-- Diffraction (user decision 2026-12-13): a homing tear's wave bends round a
-- wall's edge. A wall is raised from the top wall down to just above the
-- player's line; a target hides behind it. Without Spoon Bender the wave stops
-- at the wall and the target is untouched; with it the target is struck.
S.add("WAVE", "diffraction", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    plan.act(function(player, ctx)
        local room = Game():GetRoom()
        ctx.spot = spotOf(room)
        ctx.walls = {}
        local tl = room:GetTopLeftPos()
        for y = tl.Y + 20, ctx.spot.Y - 30, 40 do
            local index = room:GetGridIndex(Vector(ctx.spot.X + 240, y))
            if Isaac.GridSpawn(GridEntityType.GRID_WALL, 0, room:GetGridPosition(index), true) then
                ctx.walls[#ctx.walls + 1] = index
            end
        end
        table.insert(ctx.cleanupFns, function()
            for _, index in ipairs(ctx.walls or {}) do room:RemoveGridEntity(index, 0, false) end
            W()._test.reset()
        end)
        W()._test.reset()
    end)
    plan.wait(2)
    plan.require("a wall stands from the top down to just above the player's line", function(_, ctx)
        local room = Game():GetRoom()
        local walls = 0
        for _, index in ipairs(ctx.walls) do
            local c = room:GetGridCollision(index)
            if c == GridCollisionClass.COLLISION_WALL or c == GridCollisionClass.COLLISION_WALL_EXCEPT_PLAYER then
                walls = walls + 1
            end
        end
        return walls >= 2 and walls == #ctx.walls or nil, string.format("%d of %d wall cells", walls, #ctx.walls)
    end)
    local function shot(label, spoon)
        plan.act(function(player, ctx)
            if spoon then player:AddCollectible(CollectibleType.COLLECTIBLE_SPOON_BENDER, 0, false) end
            T().resetEvidence()
        end)
        plan.wait(3)
        withTargets(plan, { { 320, -80 } }, function() return ctxSpot end)
        fire(plan, 1)
        plan.act(function(player, ctx)
            ctx.result = ctx.result or {}
            ctx.result[label] = { hits = #hitsOn(ctx, ctx.targets[1].hash), made = evidence().diffracted }
            for _, t in ipairs(ctx.targets) do if t.npc:Exists() then t.npc:Remove() end end
            ctx.targets = nil
            if spoon then player:RemoveCollectible(CollectibleType.COLLECTIBLE_SPOON_BENDER) end
        end)
        plan.wait(2)
    end
    plan.act(function(_, ctx) ctxSpot = ctx.spot end)
    shot("plain", false)
    shot("homing", true)
    plan.check("without homing the wall hides the target", function(_, ctx)
        local r = ctx.result.plain
        return r.hits == 0 and r.made == 0, string.format("hits=%d diffracted rays=%d", r.hits, r.made)
    end)
    plan.check("with Spoon Bender the wave bends round the wall's end and strikes it", function(_, ctx)
        local r = ctx.result.homing
        return r.hits == 1 and r.made > 0, string.format("hits=%d diffracted rays=%d", r.hits, r.made)
    end)
    -- the wall comes down; then an enemy's body and a flat wall met at an angle
    plan.act(function(player, ctx)
        local room = Game():GetRoom()
        for _, index in ipairs(ctx.walls or {}) do room:RemoveGridEntity(index, 0, false) end
        ctx.walls = {}
        W()._test.reset()
        player:AddCollectible(CollectibleType.COLLECTIBLE_SPOON_BENDER, 0, false)
        T().resetEvidence()
    end)
    plan.wait(3)
    withTargets(plan, { { 100, 0 }, { 160, 0 } }, function() return ctxSpot end)
    fire(plan, 1)
    plan.check("with Spoon Bender the front strictly pierces monsters without stopping rays", function(_, ctx)
        local front, back = #hitsOn(ctx, ctx.targets[1].hash), #hitsOn(ctx, ctx.targets[2].hash)
        local e = evidence()
        return (e.bodyStops or 0) == 0 and (e.edges or 0) == 0 and front == 1 and back == 1,
            string.format("body stops=%d, edges=%d (rays %d), enemy struck %d, one behind it %d",
                e.bodyStops or 0, e.edges or 0, e.diffracted, front, back)
    end)
    plan.act(function(_, ctx)
        for _, t in ipairs(ctx.targets) do if t.npc:Exists() then t.npc:Remove() end end
        ctx.targets = nil
        T().resetEvidence()
        local room = Game():GetRoom()
        ctx.spot = Vector(room:GetTopLeftPos().X + 60, room:GetBottomRightPos().Y - 45)
        ctxSpot = ctx.spot
    end)
    plan.wait(3)
    -- (the bench's target stands behind the shooter, out of the fan: a body in
    -- it would bend the front on its own)
    withTargets(plan, { { -40, -200 } }, function() return ctxSpot end)
    fire(plan, 1)
    plan.check("a flat wall met at an angle stops the rays and bends nothing", function(_, ctx)
        local e = evidence()
        return e.walled > 0 and e.diffracted == 0 and (e.bodyStops or 0) == 0,
            string.format("rays stopped at the bottom wall=%d, diffracted rays=%d, body stops=%d", e.walled,
                e.diffracted, e.bodyStops or 0)
    end)
    plan.act(function(player, ctx)
        for _, t in ipairs(ctx.targets or {}) do if t.npc:Exists() then t.npc:Remove() end end
        ctx.targets = nil
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_SPOON_BENDER)
    end)
end)

-- Poop and a fireplace in the wave's path take its hit as they take a tear's;
-- a rock behind the poop stays whole.
S.add("WAVE", "props", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    plan.act(function(player, ctx)
        local room = Game():GetRoom()
        ctx.spot = spotOf(room)
        player.Position, player.Velocity = ctx.spot, Vector.Zero
        local function cell(dx) return room:GetGridPosition(room:GetGridIndex(ctx.spot + Vector(dx, 0))) end
        ctx.poop, ctx.rock = room:GetGridIndex(cell(100)), room:GetGridIndex(cell(180))
        Isaac.GridSpawn(GridEntityType.GRID_POOP, 0, cell(100), true)
        Isaac.GridSpawn(GridEntityType.GRID_ROCK, 0, cell(180), true)
        ctx.fire = EntityPtr(Isaac.Spawn(EntityType.ENTITY_FIREPLACE, 0, 0, cell(240), Vector.Zero, nil))
        table.insert(ctx.cleanupFns, function()
            local r = Game():GetRoom()
            r:RemoveGridEntity(ctx.poop, 0, false)
            r:RemoveGridEntity(ctx.rock, 0, false)
            if ctx.fire.Ref then ctx.fire.Ref:Remove() end
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_PICKUP)) do e:Remove() end
        end)
    end)
    plan.wait(4)
    plan.require("the poop, the rock and the fireplace stand in the line", function(_, ctx)
        local room = Game():GetRoom()
        local poop, rock, fire = room:GetGridEntity(ctx.poop), room:GetGridEntity(ctx.rock), ctx.fire.Ref
        if not (poop and poop:GetType() == GridEntityType.GRID_POOP and poop.State == 0) then return nil, "no poop" end
        if not (rock and rock:GetType() == GridEntityType.GRID_ROCK) then return nil, "no rock" end
        if not (fire and fire:Exists()) then return nil, "no fireplace" end
        ctx.fireHp, ctx.rockState = fire.HitPoints, rock.State
        return true
    end)
    plan.act(function(player, ctx) player.Position = ctx.spot end)
    fire(plan, 1)
    plan.check("the poop takes the wave's hit", function(_, ctx)
        local poop = Game():GetRoom():GetGridEntity(ctx.poop)
        local state = poop and poop:GetType() == GridEntityType.GRID_POOP and poop.State or -1
        return state > 0 and evidence().gridHits >= 1, string.format("poop state=%d grid hits=%d", state,
            evidence().gridHits)
    end)
    plan.check("the rock stays whole", function(_, ctx)
        local rock = Game():GetRoom():GetGridEntity(ctx.rock)
        return rock and rock:GetType() == GridEntityType.GRID_ROCK and rock.State == ctx.rockState,
            string.format("rock %s", rock and string.format("type %d state %d", rock:GetType(), rock.State) or "gone")
    end)
    plan.check("the carrier rides on past the props (no tear splash)", function(_, ctx)
        return evidence().lost == 0 and (evidence().propHits or 0) >= 1,
            string.format("carriers lost=%d, props struck with the carrier as source=%d", evidence().lost,
                evidence().propHits or 0)
    end)
    plan.check("the fireplace burns lower", function(_, ctx)
        local fire = ctx.fire.Ref
        local hp = fire and fire:Exists() and fire.HitPoints or 0
        return hp < ctx.fireHp, string.format("fireplace HP %.1f -> %.1f", ctx.fireHp, hp)
    end)
end)

-- 60 units short of the right wall, shooting right at it.
local function byRightWall(room) return Vector(room:GetBottomRightPos().X - 60, room:GetCenterPos().Y) end

-- The front breaks off against the wall: it is spent long before its reach,
-- and nothing behind the shooter is struck.
S.add("WAVE", "walls", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    withTargets(plan, { { -120, 0 } }, byRightWall)
    fire(plan, 1)
    plan.check("the front stops at the wall", function(player, ctx)
        local e = evidence()
        return e.walled > 0 and (e.spentAt or 999) < 120 and (e.bounced or 0) == 0,
            string.format("rays stopped=%d spent at %.1f of %.1f bounced=%d", e.walled, e.spentAt or -1,
                player.TearRange, e.bounced or 0)
    end)
    plan.check("nothing behind the shooter is struck", function(_, ctx)
        local list = hitsOn(ctx, ctx.targets[1].hash)
        return #list == 0 and ctx.targets[1].lost == 0, string.format("hits=%d lost=%.3f", #list, ctx.targets[1].lost)
    end)
end)

-- With Rubber Cement the front bounces off the wall and comes back past the
-- shooter to strike what is behind them.
S.add("WAVE", "bounce", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    plan.act(function(player, ctx)
        player:AddCollectible(CollectibleType.COLLECTIBLE_RUBBER_CEMENT, 0, false)
        table.insert(ctx.cleanupFns, function() player:RemoveCollectible(CollectibleType.COLLECTIBLE_RUBBER_CEMENT) end)
    end)
    plan.wait(3)
    withTargets(plan, { { -120, 0 } }, byRightWall)
    fire(plan, 1)
    plan.check("the front bounced off the wall", function(_, ctx)
        local e = evidence()
        return (e.bounced or 0) > 0, string.format("rays bounced=%d stopped=%d", e.bounced or 0, e.walled)
    end)
    plan.check("the bounced front struck the target behind the shooter", function(_, ctx)
        local list = hitsOn(ctx, ctx.targets[1].hash)
        return #list == 1 and ctx.targets[1].lost > 0 and list[1].carrier,
            string.format("hits=%d lost=%.3f carrier=%s", #list, ctx.targets[1].lost,
                tostring(list[1] and list[1].carrier))
    end)
end)

-- Rose of the Rainmaker's rain falls from the sky with no direction: each
-- drop makes a ring where it lands, and nothing is shot.
S.add("WAVE", "rings", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    plan.require("Rose of the Rainmaker exists", function(_, ctx)
        local rose = ConchBlessing.ItemData.RAINMAKERS_ROSE and ConchBlessing.ItemData.RAINMAKERS_ROSE.id or 0
        ctx.rose = rose > 0 and rose or nil
        return ctx.rose ~= nil, "id=" .. tostring(rose)
    end)
    plan.act(function(player, ctx)
        player:AddCollectible(ctx.rose, 0, false)
        table.insert(ctx.cleanupFns, function() player:RemoveCollectible(ctx.rose) end)
    end)
    withTargets(plan, { { 140, 0 } })
    plan.act(function(_, ctx)
        hits, fired = {}, {}
        ctx.hits, ctx.fired = hits, fired
        ctx.targets[1].before = ctx.targets[1].npc.HitPoints
        T().resetEvidence()
    end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        local e = evidence()
        return e.rings >= 2 and #hitsOn(ctx, ctx.targets[1].hash) >= 1,
            string.format("rings=%d falling=%d hits=%d", e.rings, e.falling, #hitsOn(ctx, ctx.targets[1].hash))
    end, 600, "two drops landed and a ring struck the target")
    plan.wait(3)
    plan.check("the rain made rings where it landed and struck the target", function(_, ctx)
        local e = evidence()
        local list = hitsOn(ctx, ctx.targets[1].hash)
        local lost = ctx.targets[1].before - ctx.targets[1].npc.HitPoints
        return e.rings >= 2 and e.falling >= e.rings and #list >= 1 and lost > 0 and e.fired == 0,
            string.format("rings=%d falling=%d fans=%d hits=%d lost=%.3f", e.rings, e.falling, e.fired, #list, lost)
    end)
    plan.act(function() hits, fired = nil, nil end)
end)

-- The tear's own firing sound is silenced and each wave sounds instead
-- (REPENTOGON's MC_PRE_SFX_PLAY sees every sound the engine is asked to play;
-- whether it is heard is a listening check).
local sfxSeen
if ModCallbacks.MC_PRE_SFX_PLAY then
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_SFX_PLAY, function(_, sound, volume, _, _, pitch)
        if sfxSeen then
            sfxSeen[sound] = (sfxSeen[sound] or 0) + 1
            sfxSeen.how = sfxSeen.how or {}
            sfxSeen.how[sound] = string.format("volume %.3f pitch %.3f", tonumber(volume) or -1, tonumber(pitch) or -1)
        end
    end)
end

S.add("WAVE", "sound", { conditions = true }, function(plan, id)
    setup(plan, id, 0)
    withTargets(plan, { { 140, 0 } })
    plan.act(function() sfxSeen = {} end)
    fire(plan, 3)
    plan.act(function(player, ctx)
        ctx.plainSfx, sfxSeen = sfxSeen, nil
        give(player, id, 1)
        T().resetEvidence()
    end)
    plan.wait(3)
    plan.act(function() sfxSeen = {} end)
    fire(plan, 3)
    plan.act(function(_, ctx) ctx.waveSfx, sfxSeen = sfxSeen, nil end)
    plan.check("without the item every tear makes its firing sound", function(_, ctx)
        local n = ctx.plainSfx[SoundEffect.SOUND_TEARS_FIRE] or 0
        local how = ctx.plainSfx.how and ctx.plainSfx.how[SoundEffect.SOUND_TEARS_FIRE] or "-"
        return n >= 3, string.format("tear sounds=%d of 3 shots (%s)", n, how)
    end)
    plan.check("with it the firing sound is silenced and each wave sounds", function(_, ctx)
        -- the waves turn through the numbered voices, each a sound of its own
        local voices, made, used = {}, 0, {}
        for i = 1, W().data.soundVoices do
            local v = Isaac.GetSoundIdByName("Conch Wave " .. i)
            if v >= 0 then
                voices[v] = true
                if (ctx.waveSfx[v] or 0) > 0 then
                    made = made + ctx.waveSfx[v]
                    used[#used + 1] = i .. "x" .. ctx.waveSfx[v]
                end
            end
        end
        local TEAR = SoundEffect.SOUND_TEARS_FIRE
        local tear = ctx.waveSfx[TEAR] or 0
        -- every other sound the engine played meanwhile, by name
        local names = {}
        for name, value in pairs(SoundEffect) do names[value] = name end
        local others = {}
        for id, n in pairs(ctx.waveSfx) do
            if type(id) == "number" and not voices[id] then others[#others + 1] = (names[id] or tostring(id)) .. "x" .. n end
        end
        table.sort(others)
        local distinct = #used
        return tear == 0 and next(voices) ~= nil and made >= 3 and distinct >= 3,
            string.format("tear sounds=%d wave plays=%d of 3 waves on voices %s | other sounds: %s", tear, made,
                table.concat(used, ", "), #others > 0 and table.concat(others, ", ") or "none")
    end)
end)

-- The holder's attack shapes the wave (user decisions 2026-12-13): Brimstone
-- strikes each target repeatedly in a red band, Technology strikes as hard
-- near as far, Tech X sends a ring that travels whole (it sweeps a band 52
-- either side, so a target 40 off the line at 140 is struck, which a fan at
-- damage 3.5 misses), Mom's Knife gives way to plain waves.
local function addItem(plan, name)
    plan.act(function(player, ctx)
        ctx.item = CollectibleType["COLLECTIBLE_" .. name]
        player:AddCollectible(ctx.item, 0, false)
    end)
    plan.wait(3)
end
local function dropItem(plan)
    plan.act(function(player, ctx)
        if ctx.item then player:RemoveCollectible(ctx.item) end
        ctx.item = nil
        for _, t in ipairs(ctx.targets or {}) do if t.npc:Exists() then t.npc:Remove() end end
        ctx.targets = nil
        T().resetEvidence()
    end)
    plan.wait(3)
end

S.add("WAVE", "weapons", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    addItem(plan, "BRIMSTONE")
    withTargets(plan, { { 140, 0 } })
    fire(plan, 1)
    plan.check("Brimstone: the red band strikes the target every 2 updates while it touches", function(player, ctx)
        local target = ctx.targets[1]
        local list = hitsOn(ctx, target.hash)
        local w = T().weaponsOf()[GetPtrHash(player)] or {}
        -- touched from the front reaching its near edge until the band's back
        -- passes its far edge: (band + 2 x size) / speed updates
        local speed = 9 * math.max(0.45, player.ShotSpeed)
        local window = (W().data.brimstoneBand + 2 * target.npc.Size) / speed
        local gaps, steady = {}, true
        for i = 2, #list do
            gaps[#gaps + 1] = list[i].frame - list[i - 1].frame
            if gaps[#gaps] ~= W().data.brimstoneGap then steady = false end
        end
        local same = true
        for i = 2, #list do if math.abs(list[i].amount - list[1].amount) > list[1].amount * 0.02 then same = false end end
        return player:HasWeaponType(WeaponType.WEAPON_TEARS) and w.brimstone and steady and same
                and #list >= math.floor(window / 2) and #list <= math.floor(window / 2) + 2
                and math.abs(target.lost - sum(list)) <= 0.01,
            string.format("tears=%s brimstone=%s hits=%d (window %.1f updates) gaps %s amounts %s..%s lost=%.3f",
                tostring(player:HasWeaponType(WeaponType.WEAPON_TEARS)), tostring(w.brimstone), #list, window,
                table.concat(gaps, ","), list[1] and string.format("%.2f", list[1].amount) or "-",
                list[#list] and string.format("%.2f", list[#list].amount) or "-", target.lost)
    end)
    dropItem(plan)
    addItem(plan, "TECHNOLOGY")
    withTargets(plan, { { 60, 0 }, { 220, 0 } })
    fire(plan, 1)
    plan.check("Technology: near and far take the same strike", function(_, ctx)
        local a, b = hitsOn(ctx, ctx.targets[1].hash), hitsOn(ctx, ctx.targets[2].hash)
        local x, y = a[1] and a[1].amount or 0, b[1] and b[1].amount or -1
        local want = (ctx.fired[1] and ctx.fired[1].damage or 0) * W().data.flatShare
        return #a == 1 and #b == 1 and math.abs(x - want) < 0.01 and math.abs(y - want) < 0.01,
            string.format("near %.3f far %.3f want %.3f", x, y, want)
    end)
    dropItem(plan)
    -- Tech X stays the weapon: a charged ring becomes a ring wave of its own
    -- size (user request 2026-12-13); a short charge makes a smaller one
    addItem(plan, "TECH_X")
    -- the player stands left of the middle, with room behind for a target
    local function middleSpot(room)
        local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
        return Vector((tl.X + br.X) / 2 - 80, (tl.Y + br.Y) / 2)
    end
    local function chargeRing(label, charge, offsets, style)
        plan.act(function(_, ctx)
            for _, t in ipairs(ctx.targets or {}) do if t.npc:Exists() then t.npc:Remove() end end
            ctx.targets = nil
        end)
        withTargets(plan, offsets, middleSpot)
        plan.act(function(player, ctx)
            hits, fired = {}, {}
            ctx.hits, ctx.fired = hits, fired
            T().resetEvidence()
            ctx.held, ctx.styleSeen, ctx.lasersSeen, ctx.ringBase = 0, nil, 0, nil
            for _, target in ipairs(ctx.targets) do target.before = target.npc.HitPoints end
            probeShoot = { hash = GetPtrHash(player), action = ButtonAction.ACTION_SHOOTRIGHT }
            table.insert(ctx.cleanupFns, function() probeShoot = nil end)
        end)
        plan.waitUntil(function(player, ctx)
            pinAll(player, ctx)
            ctx.held = ctx.held + 1
            if ctx.held >= charge then probeShoot = nil end
            for _, l in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do
                if l.Visible then ctx.lasersSeen = ctx.lasersSeen + 1 end
            end
            for _, w in ipairs(W().waves()) do
                if style and w.style and w.style:find(style, 1, true) then ctx.styleSeen = true end
                if w.ringRadius then ctx.ringBase = w.base end
            end
            return evidence().techRings >= 1, string.format("held %d, rings %d", ctx.held, evidence().techRings)
        end, charge + 40, label .. ": the charged ring became a wave")
        plan.waitUntil(function(player, ctx)
            pinAll(player, ctx)
            for _, w in ipairs(W().waves()) do
                if style and w.style and w.style:find(style, 1, true) then ctx.styleSeen = true end
            end
            return #W().waves() == 0, #W().waves() .. " waves"
        end, 150, label .. ": the ring wave has run its course")
        plan.wait(3)
        plan.act(function(_, ctx)
            ctx.radii = ctx.radii or {}
            ctx.radii[label] = evidence().ringRadius
            ctx.ringDamage = ctx.ringDamage or {}
            ctx.ringDamage[label] = ctx.ringBase
        end)
    end
    local function ringHits(label, flatMultiplier)
        plan.check("Tech X " .. label .. ": the same ring hits near and far targets repeatedly", function(_, ctx)
            local near, far = hitsOn(ctx, ctx.targets[1].hash), hitsOn(ctx, ctx.targets[2].hash)
            local reference = ctx.ringDamage.technology or ctx.ringDamage[label] or 0
            local want = flatMultiplier and reference * flatMultiplier
            local ok = #near >= 2 and #far >= 2 and ctx.lasersSeen == 0
            for i, list in ipairs({ near, far }) do
                local t = ctx.targets[i]
                ok = ok and math.abs(t.before - t.npc.HitPoints - sum(list)) < 0.05
                for j, hit in ipairs(list) do
                    ok = ok and (not want or math.abs(hit.amount - want) < 0.02)
                        and (j == 1 or hit.frame - list[j - 1].frame >= 2)
                end
            end
            local nearAmount, farAmount = near[1] and near[1].amount or 0, far[1] and far[1].amount or 0
            if not want then ok = ok and nearAmount > farAmount and farAmount > 0 end
            return ok, string.format("near %d hits at %.3f; far %d hits at %.3f; full-charge baseline %.3f%s",
                #near, nearAmount, #far, farAmount, reference, want and string.format("; expected %.3f", want) or "")
        end)
    end
    -- the band a ring of radius r sweeps reaches a target whose edge is within r
    local function bandCheck(label)
        plan.check("Tech X " .. label .. ": the wave sweeps its ring's band and no laser shows",
            function(_, ctx)
                -- inside by a margin: struck; outside past the strike tolerance: untouched
                local r = evidence().ringRadius
                local parts, ok = {}, r > 0 and ctx.lasersSeen == 0
                for i, t in ipairs(ctx.targets) do
                    -- the ring starts round the player (measured): ahead, the band it sweeps;
                    -- behind, only what the starting circle covers
                    local behind = t.spot.X < ctx.spot.X
                    local off = behind and math.abs(t.spot.X - ctx.spot.X) or math.abs(t.spot.Y - ctx.spot.Y)
                    local edge = off - t.npc.Size
                    local want = edge <= r - 4 and 1 or (edge >= r + 10 and 0 or nil)
                    local list = hitsOn(ctx, t.hash)
                    local got = #list
                    if want ~= nil and math.min(got, 1) ~= want then ok = false end
                    local from = {}
                    for _, hit in ipairs(list) do from[#from + 1] = hit.source .. (hit.carrier and "c" or "") end
                    parts[#parts + 1] = string.format("%s %d off (edge %.0f): %d [%s] (want %s)", behind and "behind" or "ahead",
                        off, edge, got, table.concat(from, " "), tostring(want))
                end
                return ok, string.format("radius %.1f, visible lasers %d; %s", r, ctx.lasersSeen, table.concat(parts, ", "))
            end)
    end
    chargeRing("short", 10, { { 160, 15 }, { 160, 50 }, { 160, 80 }, { -100, 0 } })
    bandCheck("short")
    local ringTargets = { { 120, 0 }, { 200, 0 }, { 160, 50 }, { 160, 80 }, { -100, 0 }, { -50, 0 } }
    chargeRing("full", 60, ringTargets)
    bandCheck("full")
    ringHits("full")
    plan.check("Tech X: a longer charge makes a bigger ring wave", function(_, ctx)
        return ctx.radii.full > ctx.radii.short + 5,
            string.format("short %.1f, full %.1f", ctx.radii.short, ctx.radii.full)
    end)
    addItem(plan, "BRIMSTONE")
    chargeRing("brimstone", 60, ringTargets, "brimstone")
    ringHits("brimstone")
    plan.check("Tech X + Brimstone: the ring wave is the red band", function(_, ctx)
        return ctx.styleSeen == true and #hitsOn(ctx, ctx.targets[1].hash) >= 1,
            string.format("red seen=%s hits=%d", tostring(ctx.styleSeen), #hitsOn(ctx, ctx.targets[1].hash))
    end)
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE) end)
    addItem(plan, "TECHNOLOGY")
    chargeRing("technology", 60, ringTargets, "laser")
    ringHits("technology", 1)
    plan.check("Tech X + Technology: the ring wave crackles", function(_, ctx)
        return ctx.styleSeen == true and #hitsOn(ctx, ctx.targets[1].hash) >= 1,
            string.format("electric seen=%s hits=%d", tostring(ctx.styleSeen), #hitsOn(ctx, ctx.targets[1].hash))
    end)
    addItem(plan, "BRIMSTONE")
    chargeRing("brimstone + technology", 60, ringTargets, "brimstone+zap")
    ringHits("brimstone + technology", 1.5)
    plan.act(function(player, ctx)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_TECHNOLOGY)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE)
        ctx.item = CollectibleType.COLLECTIBLE_TECH_X
    end)
    dropItem(plan)
    addItem(plan, "MOMS_KNIFE")
    withTargets(plan, { { 140, 0 } })
    fire(plan, 1)
    plan.check("Mom's Knife: the shot became a plain wave", function(player, ctx)
        local list = hitsOn(ctx, ctx.targets[1].hash)
        return player:HasWeaponType(WeaponType.WEAPON_TEARS) and #list == 1 and list[1].carrier,
            string.format("tears=%s hits=%d", tostring(player:HasWeaponType(WeaponType.WEAPON_TEARS)), #list)
    end)
    dropItem(plan)
end)

-- Monstro's Lung and Ludovico keep their weapons: the Lung's tears each make
-- a fan, Ludovico's ball pulses rings.
S.add("WAVE", "tear_weapons", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    addItem(plan, "MONSTROS_LUNG")
    withTargets(plan, { { 120, 0 } })
    plan.act(function(player, ctx)
        hits, fired = {}, {}
        ctx.hits, ctx.fired = hits, fired
        H.shoot(player, "$tears", ctx, 1)
    end)
    -- the Lung charges while the key is held and bursts when it is let go
    plan.wait(120)
    plan.act(function() H.stopShooting() end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        return evidence().fired >= 3, evidence().fired .. " waves"
    end, 60, "the Lung's burst made waves")
    plan.wait(30)
    plan.check("Monstro's Lung: its weapon stays and its tears make fans", function(player, ctx)
        local list = hitsOn(ctx, ctx.targets[1].hash)
        return player:HasWeaponType(WeaponType.WEAPON_MONSTROS_LUNGS) and evidence().fired >= 3 and #list >= 1,
            string.format("lung=%s waves=%d hits=%d", tostring(player:HasWeaponType(WeaponType.WEAPON_MONSTROS_LUNGS)),
                evidence().fired, #list)
    end)
    plan.act(function(player, ctx) clear(ctx) end)
    dropItem(plan)
    addItem(plan, "LUDOVICO_TECHNIQUE")
    withTargets(plan, { { 80, 0 } })
    plan.act(function(player, ctx)
        hits, fired = {}, {}
        ctx.hits, ctx.fired = hits, fired
        H.shoot(player, "$tears", ctx, 1)
    end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        return evidence().pulses >= 2, evidence().pulses .. " pulses"
    end, 200, "Ludovico's ball pulsed")
    plan.act(function() H.stopShooting() end)
    plan.check("Ludovico: its weapon stays, its ball pulses rings that strike", function(player, ctx)
        local list = hitsOn(ctx, ctx.targets[1].hash)
        return player:HasWeaponType(WeaponType.WEAPON_LUDOVICO_TECHNIQUE)
            and not player:HasWeaponType(WeaponType.WEAPON_TEARS) and evidence().emitters >= 1 and #list >= 1,
            string.format("ludovico=%s tears=%s emitters=%d pulses=%d hits=%d", tostring(player:HasWeaponType(
                WeaponType.WEAPON_LUDOVICO_TECHNIQUE)), tostring(player:HasWeaponType(WeaponType.WEAPON_TEARS)),
                evidence().emitters, evidence().pulses, #list)
    end)
    plan.act(function(player, ctx) clear(ctx) end)
    -- with Brimstone, Technology or Tech X the engine makes Ludovico a laser
    -- ring; the wave turns it into the tear ball, which pulses waves in the
    -- replaced weapon's look (user idea 2026-12-13)
    for _, row in ipairs({ { "BRIMSTONE", "WEAPON_BRIMSTONE", "brimstone" }, { "TECHNOLOGY", "WEAPON_LASER", "laser" },
        { "TECH_X", "WEAPON_TECH_X", nil } }) do
        local name, style = row[1], row[3]
        plan.act(function(player, ctx)
            player:AddCollectible(CollectibleType["COLLECTIBLE_" .. name], 0, false)
            T().resetEvidence()
            ctx.styleSeen = nil
        end)
        plan.wait(5)
        withTargets(plan, { { 80, 0 } })
        plan.act(function(player, ctx)
            hits, fired = {}, {}
            ctx.hits, ctx.fired = hits, fired
            H.shoot(player, "$tears", ctx, 1)
        end)
        plan.waitUntil(function(player, ctx)
            pinAll(player, ctx)
            for _, w in ipairs(W().waves()) do
                if style and w.style and w.style:find(style, 1, true) then ctx.styleSeen = true end
            end
            -- the same ball may carry on from the row before, so pulses count, not emitters
            return evidence().pulses >= 2, string.format("pulses %d", evidence().pulses)
        end, 240, row[1] .. " + Ludovico: the ball pulsed waves")
        plan.act(function(player, ctx)
            H.stopShooting()
            local ball = player:GetActiveWeaponEntity()
            ctx.ballKind = ball and string.format("%d.%d", ball.Type, ball.Variant) or "none"
            ctx.lasers = #Isaac.FindByType(EntityType.ENTITY_LASER)
        end)
        plan.check(row[1] .. " + Ludovico: the tear ball replaces the ring and its waves strike", function(player, ctx)
            local weapon = WeaponType[row[2]]
            -- an emitter strikes through itself: the hit's source is the ball, a tear
            local carried = 0
            for _, hit in ipairs(hitsOn(ctx, ctx.targets[1].hash)) do
                if hit.source:sub(1, 2) == "2." then carried = carried + 1 end
            end
            return player:HasWeaponType(WeaponType.WEAPON_LUDOVICO_TECHNIQUE) and not player:HasWeaponType(weapon)
                and not player:HasWeaponType(WeaponType.WEAPON_TEARS) and ctx.lasers == 0
                and ctx.ballKind:sub(1, 2) == "2." and carried >= 1 and (style == nil or ctx.styleSeen),
                string.format("ludovico=%s %s=%s tears=%s ball=%s lasers=%d emitters=%d pulses=%d hits through the ball=%d style %s seen=%s",
                    tostring(player:HasWeaponType(WeaponType.WEAPON_LUDOVICO_TECHNIQUE)), row[2],
                    tostring(player:HasWeaponType(weapon)), tostring(player:HasWeaponType(WeaponType.WEAPON_TEARS)),
                    ctx.ballKind, ctx.lasers, evidence().emitters, evidence().pulses, carried, tostring(style),
                    tostring(ctx.styleSeen))
        end)
        plan.act(function(player, ctx)
            clear(ctx)
            player:RemoveCollectible(CollectibleType["COLLECTIBLE_" .. name])
        end)
        plan.wait(5)
    end
    dropItem(plan)
end)

-- Overlapping weapons (user check 2026-12-13): the engine reports only the
-- winner, so the items held decide. Each locked weapon with Brimstone or
-- Technology fires tears whose waves take that look; with Tech X the Tech X
-- ring comes back as a ring wave; Monstro's Lung with Brimstone or Technology
-- stays the Lung, its burst making waves in that look.
S.add("WAVE", "weapon_combos", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    local rows = {
        { { "MOMS_KNIFE", "BRIMSTONE" }, "WEAPON_TEARS", "brimstone" },
        { { "MOMS_KNIFE", "TECHNOLOGY" }, "WEAPON_TEARS", "laser" },
        { { "MOMS_KNIFE", "TECH_X" }, "WEAPON_TECH_X", nil },
        { { "DR_FETUS", "BRIMSTONE" }, "WEAPON_TEARS", "brimstone" },
        { { "DR_FETUS", "TECH_X" }, "WEAPON_TECH_X", nil },
        { { "EPIC_FETUS", "TECHNOLOGY" }, "WEAPON_TEARS", "laser" },
        { { "EPIC_FETUS", "TECH_X" }, "WEAPON_TECH_X", nil },
        { { "SPIRIT_SWORD", "BRIMSTONE" }, "WEAPON_TEARS", "brimstone" },
        { { "C_SECTION", "TECHNOLOGY" }, "WEAPON_TEARS", "laser" },
        { { "MONSTROS_LUNG", "BRIMSTONE" }, "WEAPON_MONSTROS_LUNGS", "brimstone" },
        { { "MONSTROS_LUNG", "TECHNOLOGY" }, "WEAPON_MONSTROS_LUNGS", "laser" },
    }
    for _, row in ipairs(rows) do
        local items, weaponName, style = row[1], row[2], row[3]
        local label = table.concat(items, " + ")
        -- how long the key is held, and what shows the attack went out
        local charge = weaponName == "WEAPON_TEARS" and 3 or (weaponName == "WEAPON_TECH_X" and 45 or 60)
        plan.act(function(player)
            for _, item in ipairs(items) do player:AddCollectible(CollectibleType["COLLECTIBLE_" .. item], 0, false) end
        end)
        plan.wait(5)
        withTargets(plan, { { 120, 0 } })
        plan.act(function(player, ctx)
            hits, fired = {}, {}
            ctx.hits, ctx.fired = hits, fired
            T().resetEvidence()
            ctx.held, ctx.styleSeen = 0, nil
            ctx.weapons = {}
            for name, value in pairs(WeaponType) do
                if type(value) == "number" and player:HasWeaponType(value) then ctx.weapons[#ctx.weapons + 1] = name end
            end
            table.sort(ctx.weapons)
            probeShoot = { hash = GetPtrHash(player), action = ButtonAction.ACTION_SHOOTRIGHT }
            table.insert(ctx.cleanupFns, function() probeShoot = nil end)
        end)
        plan.waitUntil(function(player, ctx)
            pinAll(player, ctx)
            ctx.held = ctx.held + 1
            if ctx.held >= charge then probeShoot = nil end
            for _, w in ipairs(W().waves()) do
                if style and w.style and w.style:find(style, 1, true) then ctx.styleSeen = true end
            end
            local went = weaponName == "WEAPON_TECH_X" and evidence().techRings >= 1
                or (weaponName == "WEAPON_MONSTROS_LUNGS" and evidence().fired >= 3) or evidence().fired >= 1
            return went and ctx.held >= charge, string.format("held %d, waves %d, rings %d", ctx.held,
                evidence().fired, evidence().techRings)
        end, charge + 60, label .. ": the attack went out as waves")
        plan.waitUntil(function(player, ctx)
            pinAll(player, ctx)
            for _, w in ipairs(W().waves()) do
                if style and w.style and w.style:find(style, 1, true) then ctx.styleSeen = true end
            end
            return #W().waves() == 0, #W().waves() .. " waves"
        end, 150, label .. ": the waves have run their course")
        plan.wait(3)
        plan.check(label .. ": " .. weaponName .. (style and (", " .. style .. " look") or ", ring wave"), function(_, ctx)
            local list = hitsOn(ctx, ctx.targets[1].hash)
            local only = #ctx.weapons == 1 and ctx.weapons[1] == weaponName
            local ok = only and #list >= 1 and (style == nil and evidence().techRings >= 1 or ctx.styleSeen == true)
            return ok, string.format("weapons=[%s] waves=%d rings=%d look seen=%s hits=%d",
                table.concat(ctx.weapons, ","), evidence().fired, evidence().techRings, tostring(ctx.styleSeen), #list)
        end)
        plan.act(function(player, ctx)
            for _, t in ipairs(ctx.targets or {}) do if t.npc:Exists() then t.npc:Remove() end end
            ctx.targets = nil
            for _, item in ipairs(items) do
                local c = CollectibleType["COLLECTIBLE_" .. item]
                while player:GetCollectibleNum(c) > 0 do player:RemoveCollectible(c) end
            end
            for _, l in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do l:Remove() end
            for _, b in ipairs(Isaac.FindByType(EntityType.ENTITY_BOMB)) do b:Remove() end
        end)
        plan.wait(10)
    end
    -- Tech X with Technology Zero: the ring's inside is the field (user
    -- request 2026-12-13), hitting what it passes over every 2 updates
    plan.act(function(player)
        player:AddCollectible(CollectibleType.COLLECTIBLE_TECH_X, 0, false)
        player:AddCollectible(CollectibleType.COLLECTIBLE_TECHNOLOGY_ZERO, 0, false)
    end)
    plan.wait(5)
    withTargets(plan, { { 200, 0 }, { 200, 120 } })
    plan.act(function(player, ctx)
        hits, fired = {}, {}
        ctx.hits, ctx.fired = hits, fired
        T().resetEvidence()
        ctx.held = 0
        probeShoot = { hash = GetPtrHash(player), action = ButtonAction.ACTION_SHOOTRIGHT }
    end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        ctx.held = ctx.held + 1
        if ctx.held >= 45 then probeShoot = nil end
        return ctx.held >= 45 and evidence().techRings >= 1, string.format("held %d rings %d", ctx.held,
            evidence().techRings)
    end, 100, "Tech X + Technology Zero: the ring went out")
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        return #W().waves() == 0, #W().waves() .. " waves"
    end, 150, "the ring has run its course")
    plan.wait(3)
    plan.check("Tech X + Technology Zero: the ring's inside is a field", function(player, ctx)
        local want = player.Damage * 0.3
        local field, off = 0, #hitsOn(ctx, ctx.targets[2].hash)
        for _, hit in ipairs(hitsOn(ctx, ctx.targets[1].hash)) do
            if math.abs(hit.amount - want) <= want * 0.01 + 0.001 then field = field + 1 end
        end
        return field >= 2 and off == 0 and evidence().diskHits >= 2,
            string.format("field hits on the target in its path=%d (%.2f each), target 120 off hits=%d, disk hits=%d",
                field, want, off, evidence().diskHits)
    end)
    plan.act(function(player, ctx)
        for _, t in ipairs(ctx.targets or {}) do if t.npc:Exists() then t.npc:Remove() end end
        ctx.targets = nil
        for _, item in ipairs({ "TECH_X", "TECHNOLOGY_ZERO" }) do
            local c = CollectibleType["COLLECTIBLE_" .. item]
            while player:GetCollectibleNum(c) > 0 do player:RemoveCollectible(c) end
        end
    end)
    -- Brimstone + Technology together: keeps Brimstone's multi-hit red band AND
    -- Technology's flat no-falloff damage and electric crackle (`sonic+brimstone+zap`)
    plan.act(function(player)
        player:AddCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE, 0, false)
        player:AddCollectible(CollectibleType.COLLECTIBLE_TECHNOLOGY, 0, false)
    end)
    plan.wait(5)
    withTargets(plan, { { 80, 0 }, { 240, 0 } })
    fire(plan, 1)
    plan.check("Brimstone + Technology: each multi-hit deals 1.5x damage near and far", function(_, ctx)
        local a, b = hitsOn(ctx, ctx.targets[1].hash), hitsOn(ctx, ctx.targets[2].hash)
        local nearDmg = a[1] and a[1].amount or 0
        local farDmg = b[1] and b[1].amount or -1
        local want = (ctx.fired[1] and ctx.fired[1].damage or 0) * 1.5
        local ok = #a >= 3 and #b >= 3
        for i, list in ipairs({ a, b }) do
            ok = ok and math.abs(ctx.targets[i].lost - sum(list)) < 0.05
            for _, hit in ipairs(list) do ok = ok and math.abs(hit.amount - want) < 0.02 end
        end
        return ok,
            string.format("near=%d hits (%.2f) far=%d hits (%.2f) want=%.2f", #a, nearDmg, #b, farDmg, want)
    end)
    -- Brimstone + Spoon Bender: pierces monsters and keeps full multi-hits
    plan.act(function(player, ctx)
        for _, t in ipairs(ctx.targets or {}) do if t.npc:Exists() then t.npc:Remove() end end
        ctx.targets = nil
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_TECHNOLOGY)
        player:AddCollectible(CollectibleType.COLLECTIBLE_SPOON_BENDER, 0, false)
    end)
    plan.wait(5)
    withTargets(plan, { { 120, 0 }, { 190, 0 } })
    fire(plan, 1)
    plan.check("Brimstone + Spoon Bender: pierces monsters and keeps multi-hits", function(_, ctx)
        local a, b = hitsOn(ctx, ctx.targets[1].hash), hitsOn(ctx, ctx.targets[2].hash)
        return #a >= 3 and #b >= 3 and (evidence().bodyStops or 0) == 0,
            string.format("front=%d hits back=%d hits bodyStops=%d", #a, #b, evidence().bodyStops or 0)
    end)
    -- Tractor Beam + Rubber Cement and Tractor Beam + Continuum
    plan.act(function(player, ctx)
        for _, t in ipairs(ctx.targets or {}) do if t.npc:Exists() then t.npc:Remove() end end
        ctx.targets = nil
        for _, item in ipairs({ "BRIMSTONE", "SPOON_BENDER" }) do
            local c = CollectibleType["COLLECTIBLE_" .. item]
            while player:GetCollectibleNum(c) > 0 do player:RemoveCollectible(c) end
        end
        player:AddCollectible(CollectibleType.COLLECTIBLE_TRACTOR_BEAM, 0, false)
        player:AddCollectible(CollectibleType.COLLECTIBLE_RUBBER_CEMENT, 0, false)
    end)
    plan.wait(5)
    withTargets(plan, { { -120, 0 } }, byRightWall)
    fire(plan, 1)
    plan.check("Tractor Beam + Rubber Cement: bounces off the wall and strikes behind", function(_, ctx)
        local list = hitsOn(ctx, ctx.targets[1].hash)
        return #list == 1 and (evidence().bounced or 0) >= 1 and (evidence().bounced or 0) < 10,
            string.format("hits=%d bounced=%d", #list, evidence().bounced or 0)
    end)
    plan.act(function(player, ctx)
        for _, t in ipairs(ctx.targets or {}) do if t.npc:Exists() then t.npc:Remove() end end
        ctx.targets = nil
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_RUBBER_CEMENT)
        player:AddCollectible(CollectibleType.COLLECTIBLE_CONTINUUM, 0, false)
    end)
    plan.wait(5)
    withTargets(plan, { { -320, 0 } }, byRightWall)
    fire(plan, 1)
    plan.check("Tractor Beam + Continuum: wraps across to the opposite wall", function(_, ctx)
        local list = hitsOn(ctx, ctx.targets[1].hash)
        return #list == 1 and (evidence().wrapped or 0) >= 1 and (evidence().wrapped or 0) < 10,
            string.format("hits=%d wrapped=%d", #list, evidence().wrapped or 0)
    end)
    -- Tiny Planet near left wall: only rays hitting the wall stop; forward wave strikes ahead
    plan.act(function(player, ctx)
        for _, t in ipairs(ctx.targets or {}) do if t.npc:Exists() then t.npc:Remove() end end
        ctx.targets = nil
        for _, item in ipairs({ "TRACTOR_BEAM", "CONTINUUM" }) do
            local c = CollectibleType["COLLECTIBLE_" .. item]
            while player:GetCollectibleNum(c) > 0 do player:RemoveCollectible(c) end
        end
        player:AddCollectible(CollectibleType.COLLECTIBLE_TINY_PLANET, 0, false)
    end)
    plan.wait(5)
    withTargets(plan, { { 220, 0 } }, function(room)
        local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
        return Vector(tl.X + 20, (tl.Y + br.Y) / 2)
    end)
    fire(plan, 1)
    plan.check("Tiny Planet near wall: forward wave survives wall behind and strikes ahead", function(_, ctx)
        local list = hitsOn(ctx, ctx.targets[1].hash)
        return #list == 1 and (evidence().walled or 0) > 0,
            string.format("hits=%d walled=%d spentAt=%.1f", #list, evidence().walled or 0, evidence().spentAt or -1)
    end)
    -- Brimstone + Continuum: keeps 2-update multi-hit ticks even across a wrap boundary
    plan.act(function(player, ctx)
        for _, t in ipairs(ctx.targets or {}) do if t.npc:Exists() then t.npc:Remove() end end
        ctx.targets = nil
        while player:GetCollectibleNum(CollectibleType.COLLECTIBLE_TINY_PLANET) > 0 do
            player:RemoveCollectible(CollectibleType.COLLECTIBLE_TINY_PLANET)
        end
        player:AddCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE, 0, false)
        player:AddCollectible(CollectibleType.COLLECTIBLE_CONTINUUM, 0, false)
    end)
    plan.wait(5)
    withTargets(plan, { { -430, 0 } }, byRightWall)
    fire(plan, 1)
    plan.check("Brimstone + Continuum: keeps interval multi-hits after wrapping", function(_, ctx)
        local list = hitsOn(ctx, ctx.targets[1].hash)
        local steady = #list >= 3
        for i = 2, #list do
            if list[i].frame - list[i - 1].frame < W().data.brimstoneGap then steady = false end
        end
        return steady and (evidence().wrapped or 0) > 0 and (evidence().multi or 0) >= 2,
            string.format("hits=%d wrapped=%d multi=%d", #list, evidence().wrapped or 0, evidence().multi or 0)
    end)
    plan.act(function(player, ctx)
        for _, t in ipairs(ctx.targets or {}) do if t.npc:Exists() then t.npc:Remove() end end
        ctx.targets = nil
        for _, item in ipairs({ "BRIMSTONE", "CONTINUUM" }) do
            local c = CollectibleType["COLLECTIBLE_" .. item]
            while player:GetCollectibleNum(c) > 0 do player:RemoveCollectible(c) end
        end
    end)
end)

-- Measurement only (run by name): what waves cost at a fast fire rate (user
-- question 2026-12-13). For each scene, shooting at ten pinned targets the
-- whole time: this mod's own handlers (callback_profiler), the waves and rays
-- alive, and the frame's headroom (the method of `cb test landmine headroom`:
-- every render frame gets extra busy work from a loop calibrated against the
-- wall clock, and a search finds the largest load that keeps updates on time;
-- the headroom idle less the headroom of a scene is what the scene costs each
-- frame, engine and every mod included).
local Profiler = require("scripts.dev.callback_profiler")
local spinLoops, spinSink = 0, 0
local function spin(loops)
    local x = spinSink
    for i = 1, loops do x = x + i % 7 end
    spinSink = x
end
on(ModCallbacks.MC_POST_RENDER, function() if spinLoops > 0 then spin(spinLoops) end end)
local HEADROOM = { settle = 10, window = 90, late = 34.0, top = 32, steps = 9 }

-- Every damage event on a non-player while `dmgEvents` is a table, by source,
-- amount and flags (a measurement: run by name only).
local dmgEvents
on(ModCallbacks.MC_ENTITY_TAKE_DMG, function(_, entity, amount, flags, source)
    if not dmgEvents or entity.Type == EntityType.ENTITY_PLAYER then return end
    local from = source and source.Entity
    local key = string.format("%s amount %s flags %d%s", from and string.format("%d.%d.%d", from.Type, from.Variant,
        from.SubType) or "no source", amount == 0 and "0" or ">0", flags,
        from and from.Type == EntityType.ENTITY_TEAR and from:GetData()[W().CARRIER] == true and " carrier" or "")
    dmgEvents[key] = (dmgEvents[key] or 0) + 1
end)

-- Manual measurement (no checks): a real Brimstone beam without the wave,
-- charged fully and let go at a pinned target: when each hit lands, how much
-- against the player's damage, and the beam's own timeout.
local brimLog
on(ModCallbacks.MC_ENTITY_TAKE_DMG, function(_, entity, amount, flags, source)
    if not brimLog or entity.Type == EntityType.ENTITY_PLAYER then return end
    local from = source and source.Entity
    brimLog[#brimLog + 1] = string.format("f%d %.2f%s", Game():GetFrameCount(), amount,
        from and string.format(" from %d.%d", from.Type, from.Variant) or "")
end)
S.add("WAVE", "brim_probe", { conditions = true }, function(plan, id)
    setup(plan, id, 0)
    withTargets(plan, { { 150, 0 } })
    plan.act(function(player, ctx)
        table.insert(ctx.cleanupFns, 1, function()
            brimLog, probeShoot = nil, nil
            while player:GetCollectibleNum(CollectibleType.COLLECTIBLE_BRIMSTONE) > 0 do
                player:RemoveCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE)
            end
        end)
        player:AddCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE, 0, false)
    end)
    plan.wait(10)
    for _, charge in ipairs({ 90, 90 }) do
        plan.act(function(player, ctx)
            ctx.n, ctx.lasers = 0, {}
            probeShoot = { hash = GetPtrHash(player), action = ButtonAction.ACTION_SHOOTRIGHT }
        end)
        plan.waitUntil(function(player, ctx)
            pinAll(player, ctx)
            ctx.n = ctx.n + 1
            if ctx.n == charge then
                probeShoot = nil
                brimLog = {}
                ctx.release = Game():GetFrameCount()
            end
            if brimLog then
                for _, l in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do
                    local h = GetPtrHash(l)
                    if not ctx.lasers[h] then
                        local laser = l:ToLaser()
                        ctx.lasers[h] = true
                        brimLog[#brimLog + 1] = string.format("LASER f%d v%d timeout %d", Game():GetFrameCount(),
                            l.Variant, laser.Timeout)
                    end
                end
            end
            return ctx.n >= charge + 60, ctx.n .. " updates"
        end, charge + 70, "charged and let go")
        plan.note("BRIM", function(player, ctx)
            return string.format("damage %.2f, MaxFireDelay %.2f, released f%d: %s", player.Damage, player.MaxFireDelay,
                ctx.release, table.concat(brimLog or {}, " ; "))
        end)
        plan.act(function() brimLog = nil end)
        plan.wait(20)
    end
end)
S.rows[#S.rows].manual = true

S.add("WAVE", "damage_events", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    local offsets = {}
    for i = 0, 9 do offsets[#offsets + 1] = { 120 + (i % 5) * 50, (i < 5) and -40 or 40 } end
    withTargets(plan, offsets)
    plan.act(function(player, ctx)
        table.insert(ctx.cleanupFns, 1, function() dmgEvents, probeShoot = nil, nil end)
        probeShoot = { hash = GetPtrHash(player), action = ButtonAction.ACTION_SHOOTRIGHT }
        ctx.n = 0
    end)
    plan.wait(30)
    plan.act(function(player, ctx) dmgEvents = {}; ctx.strikes0 = evidence().hits end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        for _, t in ipairs(ctx.targets or {}) do if t.npc:Exists() then t.npc.HitPoints = TARGET_HP end end
        ctx.n = ctx.n + 1
        return ctx.n >= 90, ctx.n .. " updates"
    end, 100, "fired for 90 updates")
    plan.note("damage events in 90 updates", function(_, ctx)
        local list = {}
        for key, count in pairs(dmgEvents) do list[#list + 1] = string.format("%d x %s", count, key) end
        table.sort(list, function(a, b) return tonumber(a:match("^%d+")) > tonumber(b:match("^%d+")) end)
        return string.format("wave strikes %d; %s", evidence().hits - ctx.strikes0, table.concat(list, " ; "))
    end)
    plan.act(function() dmgEvents, probeShoot = nil, nil end)
end)
S.rows[#S.rows].manual = true

-- For a loopback recording of the speakers (a measurement: run by name only):
-- 2 s quiet, 5 s of waves fired right, 2 s quiet, 5 s of the wave sound alone
-- every 6 updates (the base fire rate), 2 s quiet, 4 s of it every 30 updates
-- (no overlap), 2 s quiet, 5 s of plain tears without Wave, 2 s quiet. The
-- music is paused throughout.
S.add("WAVE", "sound_record", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    local function quiet(seconds) plan.wait(seconds * 30) end
    plan.act(function(player, ctx)
        local music = MusicManager()
        pcall(function() music:Pause() end)
        table.insert(ctx.cleanupFns, 1, function()
            probeShoot = nil
            pcall(function() MusicManager():Resume() end)
        end)
        ctx.spot = Game():GetRoom():GetCenterPos() + Vector(-200, 0)
        player.Position, player.Velocity = ctx.spot, Vector.Zero
        ctx.sound = Isaac.GetSoundIdByName("Conch Wave")
    end)
    plan.note("marks", function() return "START quiet 2, waves 5, quiet 2, sound/6 5, quiet 2, sound/30 4, quiet 2, tears 5, quiet 2" end)
    quiet(2)
    plan.act(function(player, ctx) ctx.n = 0; probeShoot = { hash = GetPtrHash(player), action = ButtonAction.ACTION_SHOOTRIGHT } end)
    plan.waitUntil(function(player, ctx)
        player.Position, player.Velocity = ctx.spot, Vector.Zero
        ctx.n = ctx.n + 1
        return ctx.n >= 150, ctx.n .. " updates"
    end, 160, "waves for 5 s")
    plan.act(function(player, ctx) probeShoot = nil; ctx.sounds = evidence().sounds end)
    quiet(2)
    for _, gap in ipairs({ 6, 30 }) do
        plan.act(function(player, ctx) ctx.n = 0 end)
        plan.waitUntil(function(player, ctx)
            if ctx.n % gap == 0 then SFXManager():Play(ctx.sound, 0.75, 0, false, 1) end
            ctx.n = ctx.n + 1
            return ctx.n >= (gap == 6 and 150 or 120), ctx.n .. " updates"
        end, 160, "the sound every " .. gap .. " updates")
        quiet(2)
    end
    plan.act(function(player, ctx)
        player:RemoveCollectible(id)
        ctx.n = 0
        probeShoot = { hash = GetPtrHash(player), action = ButtonAction.ACTION_SHOOTRIGHT }
    end)
    plan.waitUntil(function(player, ctx)
        player.Position, player.Velocity = ctx.spot, Vector.Zero
        ctx.n = ctx.n + 1
        return ctx.n >= 150, ctx.n .. " updates"
    end, 160, "plain tears for 5 s")
    plan.act(function() probeShoot = nil end)
    quiet(2)
    plan.note("END marks", function(_, ctx) return "wave sounds played " .. tostring(ctx.sounds) end)
end)
S.rows[#S.rows].manual = true

-- Manual showcase (no checks): fires the waves of each weapon for a few
-- seconds, turning the aim every two seconds, so the drawing can be looked at
-- in game; the player walks freely meanwhile (the movement keys are theirs).
-- Each scene's name is the step shown on screen.
S.add("WAVE", "show", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player, ctx)
        ctx.aims = { ButtonAction.ACTION_SHOOTRIGHT, ButtonAction.ACTION_SHOOTDOWN,
            ButtonAction.ACTION_SHOOTLEFT, ButtonAction.ACTION_SHOOTUP }
        ctx.cleanupFns = ctx.cleanupFns or {}
        ctx.added = {}
        table.insert(ctx.cleanupFns, function()
            probeShoot = nil
            for _, item in ipairs(ctx.added) do
                if player:GetCollectibleNum(item) > 0 then player:RemoveCollectible(item) end
            end
        end)
        give(player, id, 1)
        ctx.center = Game():GetRoom():GetCenterPos()
        player.Position = ctx.center
    end)
    plan.wait(15)
    local function scene(label, items, opts)
        opts = opts or {}
        plan.act(function(player, ctx)
            for _, item in ipairs(ctx.added) do
                if player:GetCollectibleNum(item) > 0 then player:RemoveCollectible(item) end
            end
            ctx.added = {}
            for _, name in ipairs(items) do
                local item = CollectibleType["COLLECTIBLE_" .. name]
                player:AddCollectible(item, 0, false)
                ctx.added[#ctx.added + 1] = item
            end
            ctx.updates = 0
        end)
        plan.wait(10)
        plan.waitUntil(function(player, ctx)
            ctx.updates = ctx.updates + 1
            local u = ctx.updates
            local aim = ctx.aims[math.floor(u / 60) % 4 + 1]
            local hold = true
            if opts.charge then hold = u % (opts.charge + 8) < opts.charge end
            probeShoot = hold and { hash = GetPtrHash(player), action = aim } or nil
            return u >= (opts.length or 240), label .. " (walk freely)"
        end, (opts.length or 240) + 30, label)
        plan.act(function() probeShoot = nil end)
        plan.wait(20)
    end
    scene("plain tears", {})
    scene("Soy Milk (crowded)", { "SOY_MILK" })
    scene("Brimstone", { "BRIMSTONE" })
    scene("Technology", { "TECHNOLOGY" })
    scene("Brimstone + Technology", { "BRIMSTONE", "TECHNOLOGY" })
    scene("Technology Zero", { "TECHNOLOGY_ZERO" })
    scene("Tech X", { "TECH_X" }, { charge = 25, length = 360 })
    scene("Tech X + Soy Milk (fast rings)", { "TECH_X", "SOY_MILK" }, { charge = 12, length = 360 })
end)
S.rows[#S.rows].manual = true

-- Manual measurement (no checks): what a line costs drawn the way the waves
-- draw it (the 1-pixel sprite with its colour, scale and rotation set, then
-- rendered) against REPENTOGON's Isaac.DrawLine, `count` lines a render frame:
-- the Lua time of the drawing and the game's update interval, which takes the
-- engine's own drawing in too.
local drawProbe
on(ModCallbacks.MC_POST_RENDER, function()
    local d = drawProbe
    if not d or d.mode == "none" then return end
    local t0 = os.clock()
    local a, b = d.a, d.b
    local n, w, h = d.count, 400, 220
    if d.mode == "sprite" then
        local sprite, scale = d.sprite, d.scale
        for i = 1, n do
            local x0, y0 = 40 + (i * 37) % w, 30 + (i * 53) % h
            local dx, dy = 6 + i % 5, (i % 7) - 3
            local length = math.sqrt(dx * dx + dy * dy)
            sprite.Color = d.colors[i % 3 + 1]
            a.X, a.Y = x0 + dy / length, y0 - dx / length
            scale.X, scale.Y = length + 1, 2
            sprite.Scale = scale
            sprite.Rotation = math.deg(math.atan(dy, dx))
            sprite:Render(a)
        end
    else
        local colors = d.kcolors
        for i = 1, n do
            local x0, y0 = 40 + (i * 37) % w, 30 + (i * 53) % h
            a.X, a.Y = x0, y0
            b.X, b.Y = x0 + 6 + i % 5, y0 + (i % 7) - 3
            local c = colors[i % 3 + 1]
            Isaac.DrawLine(a, b, c, c, 2)
        end
    end
    d.lua = d.lua + (os.clock() - t0)
    d.frames = d.frames + 1
end)
S.add("WAVE", "draw_probe", { conditions = true }, function(plan, id)
    plan.require("Isaac.DrawLine available", function()
        return type(Isaac.DrawLine) == "function" and type(KColor) ~= "nil" or nil, "needs REPENTOGON's Isaac.DrawLine"
    end)
    plan.act(function(player, ctx)
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function() drawProbe = nil end)
        local sprite = Sprite()
        sprite:Load("gfx/effects/conch_upgrade_pixel.anm2", true)
        sprite:Play("Idle", true)
        ctx.base = { sprite = sprite, scale = Vector(1, 1), a = Vector(0, 0), b = Vector(0, 0),
            colors = { Color(0.73, 0.81, 0.99, 0.8), Color(1, 1, 1, 1), Color(0.37, 0.47, 0.69, 0.5) },
            kcolors = { KColor(0.73, 0.81, 0.99, 0.8), KColor(1, 1, 1, 1), KColor(0.37, 0.47, 0.69, 0.5) } }
        ctx.rows = {}
    end)
    local function scene(mode, count)
        plan.act(function(player, ctx)
            local d = {}
            for k, v in pairs(ctx.base) do d[k] = v end
            d.mode, d.count, d.lua, d.frames = mode, count, 0, 0
            drawProbe = d
            ctx.n = 0
        end)
        plan.wait(15)
        plan.act(function(player, ctx)
            drawProbe.lua, drawProbe.frames = 0, 0
            ctx.n, ctx.t0 = 0, Isaac.GetTime()
        end)
        plan.waitUntil(function(player, ctx)
            ctx.n = ctx.n + 1
            return ctx.n >= 90, ctx.n .. " updates"
        end, 100, mode .. " " .. count .. " measured")
        plan.act(function(player, ctx)
            local d = drawProbe
            ctx.rows[#ctx.rows + 1] = string.format("%s x%d: lua %.3f ms a frame (%.2f us a line), update %.1f ms",
                mode, count, d.lua * 1000 / math.max(1, d.frames), count > 0 and d.lua * 1e6 / math.max(1, d.frames) / count or 0,
                (Isaac.GetTime() - ctx.t0) / 90)
            drawProbe = nil
        end)
        plan.wait(10)
    end
    scene("none", 0)
    for _, count in ipairs({ 1000, 3000, 6000 }) do
        scene("sprite", count)
        scene("drawline", count)
    end
    scene("none", 0)
    plan.note("DRAW", function(_, ctx) return table.concat(ctx.rows, " ; ") end)
end)
S.rows[#S.rows].manual = true

S.add("WAVE", "perf", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    plan.require("wall clock and callback list available", function()
        return (type(Isaac.GetTime) == "function" and Profiler.available()) or nil, "needs Isaac.GetTime and GetCallbacks"
    end)
    local offsets = {}
    for i = 0, 9 do offsets[#offsets + 1] = { 120 + (i % 5) * 50, (i < 5) and -40 or 40 } end
    withTargets(plan, offsets)
    plan.act(function(player, ctx)
        table.insert(ctx.cleanupFns, 1, function()
            spinLoops, probeShoot = 0, nil
            Profiler.stop()
            -- Soy Milk under Wave's x0.4 takes damage under 0.5, where the
            -- installed Stat Change Commands lifts it and keeps the difference
            -- for the rest of the run (it threw the next knockback check off)
            pcall(Isaac.ExecuteCommand, "cancelstatchanges")
            for _, item in ipairs({ "SOY_MILK", "MUTANT_SPIDER", "BRIMSTONE", "TECHNOLOGY" }) do
                local c = CollectibleType["COLLECTIBLE_" .. item]
                while player:GetCollectibleNum(c) > 0 do player:RemoveCollectible(c) end
            end
        end)
        local loops, t0 = 200000, Isaac.GetTime()
        while true do
            local start = Isaac.GetTime()
            spin(loops)
            local took = Isaac.GetTime() - start
            if took >= 300 then ctx.loopsPerMs = loops / took break end
            loops = loops * 2
            if Isaac.GetTime() - t0 > 5000 then error("calibration took too long") end
        end
        ctx.headroom = {}
    end)
    plan.note("busy loop", function(_, ctx) return string.format("%.0f loops per ms", ctx.loopsPerMs) end)
    local function keep(player, ctx)
        pinAll(player, ctx)
        for _, t in ipairs(ctx.targets or {}) do
            if t.npc:Exists() then t.npc.HitPoints = TARGET_HP end
        end
        local waves, rays = W().waves(), 0
        for _, w in ipairs(waves) do rays = rays + #w.rays end
        ctx.stat.n = ctx.stat.n + 1
        ctx.stat.waves = ctx.stat.waves + #waves
        ctx.stat.rays = ctx.stat.rays + rays
        if #waves > ctx.stat.maxWaves then ctx.stat.maxWaves = #waves end
        if rays > ctx.stat.maxRays then ctx.stat.maxRays = rays end
    end
    local function scene(label, items, shoot)
        plan.act(function(player, ctx)
            for _, item in ipairs(items) do player:AddCollectible(CollectibleType["COLLECTIBLE_" .. item], 0, false) end
            if shoot then probeShoot = { hash = GetPtrHash(player), action = ButtonAction.ACTION_SHOOTRIGHT } end
            ctx.stat = { n = 0, waves = 0, rays = 0, maxWaves = 0, maxRays = 0 }
        end)
        plan.wait(45)
        -- the mod's handlers over 150 updates
        plan.act(function(player, ctx)
            Profiler.start()
            W().timeSections = true
            local sec = evidence().sections
            ctx.prof = { updates = 0, cpu0 = os.clock(), fired0 = evidence().fired, hits0 = evidence().hits,
                lines0 = evidence().lines, frame0 = Isaac.GetFrameCount(), tears0 = 0,
                sec0 = { scan = sec.scan, emit = sec.emit, advance = sec.advance, zero = sec.zero } }
            ctx.stat = { n = 0, waves = 0, rays = 0, maxWaves = 0, maxRays = 0 }
        end)
        plan.waitUntil(function(player, ctx)
            keep(player, ctx)
            ctx.prof.updates = ctx.prof.updates + 1
            return ctx.prof.updates >= 150, ctx.prof.updates .. " updates"
        end, 160, label .. ": profiled")
        plan.act(function(player, ctx)
            Profiler.stop()
            W().timeSections = false
            local p = ctx.prof
            local sec = evidence().sections
            p.sections = string.format("scan %.3f, emitters %.3f, waves %.3f, field %.3f ms/update",
                (sec.scan - p.sec0.scan) * 1000 / p.updates, (sec.emit - p.sec0.emit) * 1000 / p.updates,
                (sec.advance - p.sec0.advance) * 1000 / p.updates, (sec.zero - p.sec0.zero) * 1000 / p.updates)
            p.linesPerFrame = (evidence().lines - p.lines0) / math.max(1, Isaac.GetFrameCount() - p.frame0)
            p.top, p.total = Profiler.report(5)
            p.fired, p.hits = evidence().fired - p.fired0, evidence().hits - p.hits0
            p.stat = ctx.stat
            p.delay = player.MaxFireDelay
        end)
        plan.note(label, function(_, ctx)
            local p, st = ctx.prof, ctx.prof.stat
            local tops = {}
            for i, row in ipairs(p.top) do
                tops[i] = string.format("%.3f ms %s (%d calls)", row.ms / p.updates, row.label, row.calls)
            end
            return string.format("MaxFireDelay %.2f, %.1f waves a second, %d strikes; waves alive %.1f avg %d max, rays %.0f avg %d max;"
                .. " %.0f lines a frame; %s; this mod %.3f ms/update | %s", p.delay, p.fired * 30 / p.updates, p.hits,
                st.waves / math.max(1, st.n), st.maxWaves, st.rays / math.max(1, st.n), st.maxRays, p.linesPerFrame,
                p.sections, p.total / p.updates, table.concat(tops, " ; "))
        end)
        -- the frame's headroom
        plan.act(function(_, ctx)
            ctx.search = { lo = 0, hi = HEADROOM.top, step = 0, load = 0, base = true, log = {} }
            spinLoops = 0
        end)
        plan.waitUntil(function(player, ctx)
            keep(player, ctx)
            local s, now = ctx.search, Isaac.GetTime()
            local w = s.window
            if not w then
                s.window = { from = nil, count = -HEADROOM.settle }
                return false, "settling"
            end
            w.count = w.count + 1
            if w.count == 0 then w.from = now end
            if w.count < HEADROOM.window then return false, string.format("load %.2f ms", s.load) end
            s.window = nil
            local interval = (now - w.from) / HEADROOM.window
            s.log[#s.log + 1] = string.format("%.2f->%.1f", s.load, interval)
            local onTime = interval <= HEADROOM.late
            if s.base then
                s.base, s.baseInterval, s.baseOnTime = false, interval, onTime
                if not onTime then spinLoops = 0 return true end
            else
                if onTime then s.lo = s.load else s.hi = s.load end
                s.step = s.step + 1
                if s.step >= HEADROOM.steps then spinLoops = 0 return true end
            end
            s.load = (s.lo + s.hi) / 2
            spinLoops = math.floor(s.load * ctx.loopsPerMs + 0.5)
            return false, string.format("load %.2f ms", s.load)
        end, (HEADROOM.window + HEADROOM.settle + 5) * (HEADROOM.steps + 2) * 2, label .. ": headroom found")
        plan.act(function(player, ctx)
            spinLoops = 0
            local s = ctx.search
            ctx.headroom[label] = s.baseOnTime and s.lo or 0
            ctx.last = { headroom = ctx.headroom[label], base = s.baseInterval, onTime = s.baseOnTime,
                log = table.concat(s.log, " "), entities = #Isaac.GetRoomEntities() }
        end)
        plan.note(label .. " headroom", function(_, ctx)
            local l, idle = ctx.last, ctx.headroom.idle
            local cost = idle and l.onTime and string.format(", so it costs %.2f ms of each frame", idle - l.headroom) or ""
            return string.format("%d entities: %s %.1f ms/update unloaded; headroom %.2f ms a frame%s [%s]", l.entities,
                l.onTime and "on time" or "LATE", l.base, l.headroom, cost, l.log)
        end)
        plan.act(function() probeShoot = nil end)
        plan.wait(40)
    end
    scene("idle", {}, false)
    -- controls: the same shooting without the wave (its x2 tears given by
    -- Wave's own multiplier are gone too, so a second control adds them back)
    plan.act(function(player) player:RemoveCollectible(id) end)
    plan.wait(10)
    scene("base fire, no wave", {}, true)
    scene("Soy Milk, no wave", { "SOY_MILK" }, true)
    plan.act(function(player)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_SOY_MILK)
        player:AddCollectible(id, 0, false)
    end)
    plan.wait(10)
    scene("base fire", {}, true)
    scene("Soy Milk", { "SOY_MILK" }, true)
    scene("Soy Milk + Mutant Spider", { "MUTANT_SPIDER" }, true)
    scene("Soy Milk + Mutant Spider + Brimstone + Technology", { "BRIMSTONE", "TECHNOLOGY" }, true)
end)
S.rows[#S.rows].manual = true

-- Tear flags that shape the wave (user decisions 2026-12-13).
S.add("WAVE", "tear_shapes", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    addItem(plan, "TINY_PLANET")
    withTargets(plan, { { -60, 0 } })
    fire(plan, 1)
    plan.check("Tiny Planet: the wave goes all round (behind struck)", function(_, ctx)
        local list = hitsOn(ctx, ctx.targets[1].hash)
        return #list == 1, string.format("behind hits=%d", #list)
    end)
    dropItem(plan)
    addItem(plan, "TRACTOR_BEAM")
    withTargets(plan, { { 140, 0 }, { 140, 40 } })
    fire(plan, 1)
    plan.check("Tractor Beam: a line (on it struck, 40 off untouched)", function(_, ctx)
        local a, b = hitsOn(ctx, ctx.targets[1].hash), hitsOn(ctx, ctx.targets[2].hash)
        return #a == 1 and #b == 0, string.format("on hits=%d off hits=%d", #a, #b)
    end)
    -- the line rides the beam: the player steps 60 down once the tear is out,
    -- and the line follows, striking at the tear's full damage (no falloff)
    withTargets(plan, { { 160, 60 }, { 160, 0 } })
    plan.act(function(player, ctx)
        hits, fired = {}, {}
        ctx.hits, ctx.fired = hits, fired
        T().resetEvidence()
        H.shoot(player, "$tears", ctx, 1)
    end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        return #fired >= 1, #fired .. " tears fired"
    end, 120, "the beam's tear fired")
    plan.act(function(player, ctx)
        H.stopShooting()
        ctx.spot = ctx.spot + Vector(0, 60)
    end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        return #W().waves() == 0, #W().waves() .. " waves"
    end, 150, "the line has run its course")
    plan.wait(3)
    plan.check("Tractor Beam: the line follows the player down and strikes at full damage", function(_, ctx)
        local a, b = hitsOn(ctx, ctx.targets[1].hash), hitsOn(ctx, ctx.targets[2].hash)
        local want = ctx.fired[1] and ctx.fired[1].damage or 0
        local got = a[1] and a[1].amount or 0
        return #a == 1 and #b == 0 and math.abs(got - want) <= want * 0.01 + 0.01 and evidence().beamed > 0,
            string.format("moved line hits=%d (%.2f, tear %.2f) old line hits=%d beamed=%d", #a, got, want, #b,
                evidence().beamed)
    end)
    withTargets(plan, { { 105, 0 } }, function(room) return room:GetCenterPos() end)
    plan.act(function(player, ctx)
        hits, fired = {}, {}
        ctx.hits, ctx.fired = hits, fired
        ctx.beforeRetreat = ctx.targets[1].npc.HitPoints
        ctx.retreatWave, ctx.retreatUpdates = nil, 0
        H.shoot(player, "$tears", ctx, 1)
    end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        for _, wave in ipairs(W().waves()) do
            if wave.beam then
                ctx.retreatWave, ctx.retreatStart = wave, wave.rays[1].x
                return true
            end
        end
        return false, "waiting for the beam wave"
    end, 120, "the beam wave fired")
    plan.act(function() H.stopShooting() end)
    plan.waitUntil(function(player, ctx)
        ctx.retreatUpdates = ctx.retreatUpdates + 1
        ctx.spot = ctx.spot - Vector(ctx.retreatWave.speed, 0)
        pinAll(player, ctx)
        return ctx.retreatUpdates >= 12
    end, 20, "the player walks against the beam")
    plan.wait(3)
    plan.check("Tractor Beam: a retreating player still sends the wave forward", function(_, ctx)
        local target = ctx.targets[1]
        local distance = ctx.retreatWave.rays[1].x - ctx.retreatStart
        local lost = ctx.beforeRetreat - target.npc.HitPoints
        local count = #hitsOn(ctx, target.hash)
        local want = ctx.fired[1].damage
        return distance >= ctx.retreatWave.speed * 10 and count == 1 and math.abs(lost - want) <= 0.02,
            string.format("forward=%.1f after %d retreat updates, hits=%d HP lost=%.3f want=%.3f",
                distance, ctx.retreatUpdates, count, lost, want)
    end)
    -- the aim turns up once the tear is out: the line turns with it
    withTargets(plan, { { 0, -140 } })
    plan.act(function(player, ctx)
        hits, fired = {}, {}
        ctx.hits, ctx.fired = hits, fired
        H.shoot(player, "$tears", ctx, 1)
    end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        return #fired >= 1, #fired .. " tears fired"
    end, 120, "the beam's tear fired")
    plan.act(function(player, ctx)
        H.stopShooting()
        probeShoot = { hash = GetPtrHash(player), action = ButtonAction.ACTION_SHOOTUP }
        table.insert(ctx.cleanupFns, function() probeShoot = nil end)
    end)
    plan.wait(2)
    plan.act(function(player, ctx)
        local w = W().waves()[1]
        local ray = w and w.rays[1]
        ctx.turned = ray and string.format("%.2f,%.2f", ray.dx, ray.dy) or "none"
        ctx.turnedUp = ray ~= nil and math.abs(ray.dx) < 0.05 and ray.dy < -0.95
        probeShoot = nil
    end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        return #W().waves() == 0, #W().waves() .. " waves"
    end, 150, "the line has run its course")
    plan.check("Tractor Beam: the line turns with the aim", function(_, ctx)
        local a = hitsOn(ctx, ctx.targets[1].hash)
        return ctx.turnedUp and #a >= 1, string.format("first line heading %s, target above hits=%d", ctx.turned, #a)
    end)
    dropItem(plan)
    addItem(plan, "CONTINUUM")
    withTargets(plan, { { -430, 0 } }, byRightWall)
    fire(plan, 1)
    plan.check("Continuum: out through the right wall, in through the left", function(_, ctx)
        local list = hitsOn(ctx, ctx.targets[1].hash)
        return #list == 1 and evidence().wrapped >= 1, string.format("hits=%d wrapped=%d", #list, evidence().wrapped)
    end)
    plan.act(function(player, ctx)
        for _, t in ipairs(ctx.targets) do if t.npc:Exists() then t.npc:Remove() end end
        local lipstick = CollectibleType.COLLECTIBLE_MOMS_LIPSTICK
        ctx.lipstickBefore = player:GetCollectibleNum(lipstick)
        give(player, lipstick, ctx.lipstickBefore + 1)
        table.insert(ctx.cleanupFns, function() give(player, lipstick, ctx.lipstickBefore) end)
        T().resetEvidence()
    end)
    withTargets(plan, { { 90, 0 } })
    plan.require("Continuum: the tear has range to reach this enemy after a full loop", function(player)
        local room = Game():GetRoom()
        local loop = room:GetBottomRightPos().X - room:GetTopLeftPos().X + 200
        return player.TearRange >= loop + 90, string.format("range %.1f, target after loop %.1f", player.TearRange, loop + 90)
    end)
    fire(plan, 1)
    plan.check("Continuum: the same wave hits once before and once after wrapping", function(_, ctx)
        local t = ctx.targets[1]
        local list = hitsOn(ctx, t.hash)
        return #list == 2 and evidence().fired == 1 and evidence().wrapped >= 1
                and list[1].carrier and list[2].amount < list[1].amount and math.abs(t.lost - sum(list)) < 0.05,
            string.format("hits=%d wraps=%d HP lost=%.3f, amounts %.3f and %.3f", #list, evidence().wrapped, t.lost,
                list[1] and list[1].amount or 0, list[2] and list[2].amount or 0)
    end)
    plan.act(function(player, ctx) give(player, CollectibleType.COLLECTIBLE_MOMS_LIPSTICK, ctx.lipstickBefore) end)
    dropItem(plan)
    addItem(plan, "MY_REFLECTION")
    withTargets(plan, { { 140, 0 } })
    fire(plan, 1)
    plan.check("My Reflection: out and back, the target struck twice, harder going out", function(_, ctx)
        local list = hitsOn(ctx, ctx.targets[1].hash)
        local a, b = list[1] and list[1].amount or 0, list[2] and list[2].amount or 0
        return #list == 2 and evidence().turned == 1 and a > b,
            string.format("hits=%d out %.2f back %.2f turned=%d", #list, a, b, evidence().turned)
    end)
    dropItem(plan)
    addItem(plan, "LOST_CONTACT")
    plan.act(function(player, ctx)
        local room = Game():GetRoom()
        ctx.spot = spotOf(room)
        player.Position = ctx.spot
        ctx.blockShots = {}
        for i, dx in ipairs({ 90, 170 }) do
            local p = Isaac.Spawn(EntityType.ENTITY_PROJECTILE, 0, 0, ctx.spot + Vector(dx, 0), Vector.Zero, nil)
            p = p:ToProjectile()
            p.FallingSpeed, p.FallingAccel, p.Height = 0, -0.1, -20
            ctx.blockShots[i] = EntityPtr(p)
        end
    end)
    plan.wait(2)
    fire(plan, 1)
    plan.check("Lost Contact: the first shot is blocked, the second stays", function(_, ctx)
        local a, b = ctx.blockShots[1].Ref, ctx.blockShots[2].Ref
        local first = not (a and a:Exists() and not a:IsDead())
        local second = b and b:Exists() and not b:IsDead()
        return first and second and evidence().blocked == 1, string.format("first gone=%s second left=%s blocked=%d",
            tostring(first), tostring(second), evidence().blocked)
    end)
    plan.act(function(_, ctx)
        for _, p in ipairs(ctx.blockShots or {}) do if p.Ref then p.Ref:Remove() end end
    end)
    dropItem(plan)
    addItem(plan, "TECHNOLOGY_ZERO")
    withTargets(plan, { { 110, 0 } })
    fire(plan, 3)
    plan.check("Technology Zero: the area between waves is a field hitting every 2 updates", function(player, ctx)
        local zero, sum, list, perFrame, ok = 0, 0, {}, {}, true
        for _, h in ipairs(ctx.hits) do
            if h.target == ctx.targets[1].hash and h.source == "1.0" and (h.flags & 8) ~= 0 then
                zero, sum = zero + 1, sum + h.amount
                list[#list + 1] = tostring(h.frame)
                -- each field keeps its own 2-update clock (as each of the real
                -- one's lasers did), so two fields may land in one update
                perFrame[h.frame] = (perFrame[h.frame] or 0) + 1
                if perFrame[h.frame] > 2 then ok = false end
            end
        end
        local each = player.Damage * 0.3
        return zero >= 2 and ok and math.abs(sum / math.max(zero, 1) - each) < 0.01 and evidence().zeroHits >= zero,
            string.format("field hits on target=%d (%.2f each, want %.2f) frames %s | field dealt %s zeroHits=%d",
                zero, sum / math.max(zero, 1), each, table.concat(list, ","), tostring(evidence().zeroAmount),
                evidence().zeroHits)
    end)
    dropItem(plan)
end)

-- ------------------------------------------------------------------ probe
-- A measurement (by name only): for each tear item, three tears through two
-- pinned targets, logging what the carrier's strikes did: each hit's amount
-- against the falloff share, the statuses the targets showed, every entity
-- that appeared (splits, lasers, effects), and whether the carrier survived.
local PROBE_ITEMS = { "NONE", "SCORPIO", "FIRE_MIND", "MOMS_CONTACTS", "HOLY_LIGHT", "JACOBS_LADDER", "PARASITE",
    "CRICKETS_BODY", "IPECAC", "PROPTOSIS", "LUMP_OF_COAL", "GODHEAD", "STRANGE_ATTRACTOR", "SPOON_BENDER",
    "EXPLOSIVO", "MYSTERIOUS_LIQUID", "DEAD_EYE", "EUTHANASIA", "HEAD_OF_THE_KEEPER", "TOUGH_LOVE" }
local STATUS_FLAGS = { "FLAG_POISON", "FLAG_BURN", "FLAG_FREEZE", "FLAG_SLOW", "FLAG_CHARM", "FLAG_CONFUSION",
    "FLAG_FEAR", "FLAG_MIDAS_FREEZE", "FLAG_SHRINK", "FLAG_BAITED", "FLAG_MAGNETIZED", "FLAG_BLEED_OUT",
    "FLAG_ICE" }

local function statusOf(npc)
    local parts = {}
    for _, name in ipairs(STATUS_FLAGS) do
        local flag = EntityFlag[name]
        if flag and npc:HasEntityFlags(flag) then parts[#parts + 1] = name:gsub("^FLAG_", "") end
    end
    return parts
end

S.add("WAVE", "carrier_probe", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    for _, name in ipairs(PROBE_ITEMS) do
        local item = name ~= "NONE" and CollectibleType["COLLECTIBLE_" .. name] or nil
        if name == "NONE" or (type(item) == "number" and item > 0) then
            plan.act(function(player) if item then player:AddCollectible(item, 0, false) end end)
            plan.wait(3)
            withTargets(plan, { { 90, 0 }, { 170, 0 } })
            plan.act(function(_, ctx)
                ctx.statuses, ctx.spawned, ctx.known = {}, {}, {}
                for _, e in ipairs(Isaac.GetRoomEntities()) do ctx.known[GetPtrHash(e)] = true end
                T().resetEvidence()
                ctx.deadEye = nil
            end)
            plan.act(function(player, ctx)
                if type(player.GetDeadEyeCharge) == "function" then ctx.deadEye = { player:GetDeadEyeCharge() } end
            end)
            -- watch every update of the window for statuses and new entities
            plan.act(function(player, ctx)
                ctx.watch = function()
                    for i, t in ipairs(ctx.targets or {}) do
                        if t.npc:Exists() then
                            for _, s in ipairs(statusOf(t.npc)) do ctx.statuses[s] = (ctx.statuses[s] or 0) + 1 end
                        end
                    end
                    for _, e in ipairs(Isaac.GetRoomEntities()) do
                        local hash = GetPtrHash(e)
                        if not ctx.known[hash] then
                            ctx.known[hash] = true
                            local carrier = e.Type == EntityType.ENTITY_TEAR and e:GetData()[W().CARRIER]
                            if not carrier then
                                local key = string.format("%d.%d", e.Type, e.Variant)
                                ctx.spawned[key] = (ctx.spawned[key] or 0) + 1
                            end
                        end
                    end
                end
            end)
            plan.act(function(player, ctx)
                hits, fired = {}, {}
                ctx.hits, ctx.fired = hits, fired
                for _, t in ipairs(ctx.targets) do t.before = t.npc.HitPoints end
                H.shoot(player, "$tears", ctx, 3)
            end)
            plan.waitUntil(function(player, ctx)
                pinAll(player, ctx)
                ctx.watch()
                return #fired >= 3, #fired .. " of 3 tears fired"
            end, 200, name .. ": 3 tears fired")
            plan.act(function() H.stopShooting() end)
            plan.waitUntil(function(player, ctx)
                pinAll(player, ctx)
                ctx.watch()
                return #W().waves() == 0, #W().waves() .. " waves"
            end, 200, name .. ": the waves are done")
            plan.waitUntil(function(player, ctx)
                pinAll(player, ctx)
                ctx.watch()
                ctx.after = (ctx.after or 0) + 1
                return ctx.after >= 45, "watching the aftermath"
            end, 60, name .. ": aftermath")
            plan.note(name, function(player, ctx)
                ctx.after = 0
                local e = evidence()
                local parts = {}
                for i, t in ipairs(ctx.targets) do
                    local list = hitsOn(ctx, t.hash)
                    local carrierHits, other = 0, 0
                    for _, hit in ipairs(list) do
                        if hit.carrier then carrierHits = carrierHits + 1 else other = other + 1 end
                    end
                    local share = expectedFor(player, ctx, t)
                    parts[#parts + 1] = string.format("t%d hits=%d(carrier %d, other %d) lost=%.2f firstAmount=%.3f"
                        .. " want=%.3f", i, #list, carrierHits, other, t.before - (t.npc:Exists() and t.npc.HitPoints
                        or 0), list[1] and list[1].amount or 0, (ctx.fired[1] and ctx.fired[1].damage or 0) * share)
                end
                local statuses, spawned = {}, {}
                for k, v in pairs(ctx.statuses) do statuses[#statuses + 1] = k .. "x" .. v end
                for k, v in pairs(ctx.spawned) do spawned[#spawned + 1] = k .. "x" .. v end
                table.sort(statuses); table.sort(spawned)
                local deadEye = ""
                if ctx.deadEye and type(player.GetDeadEyeCharge) == "function" then
                    deadEye = string.format(" deadEye %s->%s", tostring(ctx.deadEye[1]), tostring(player:GetDeadEyeCharge()))
                end
                local sources = {}
                for _, hit in ipairs(ctx.hits) do sources[hit.source] = (sources[hit.source] or 0) + 1 end
                local src = {}
                for k, v in pairs(sources) do src[#src + 1] = k .. "x" .. v end
                table.sort(src)
                return string.format("waves=%d strikes=%d forced=%d skipped=%d lost=%d fallback=%d | %s | statuses %s"
                    .. " | spawned %s | hit sources %s%s", e.fired, e.hits, e.forced, e.skipped, e.lost, e.fallback,
                    table.concat(parts, " ; "), #statuses > 0 and table.concat(statuses, " ") or "none",
                    #spawned > 0 and table.concat(spawned, " ") or "none", #src > 0 and table.concat(src, " ") or "none",
                    deadEye)
            end)
            plan.act(function(player, ctx)
                if item then player:RemoveCollectible(item) end
                for _, t in ipairs(ctx.targets or {}) do if t.npc:Exists() then t.npc:Remove() end end
                ctx.targets = nil
                for _, e in ipairs(Isaac.GetRoomEntities()) do
                    if e.Type == EntityType.ENTITY_TEAR or e.Type == EntityType.ENTITY_LASER
                        or (e.Type == EntityType.ENTITY_EFFECT and e.Variant ~= EffectVariant.PLAYER_CREEP_RED
                            and (e.SpawnerEntity and e.SpawnerEntity:ToPlayer())) then
                        e:Remove()
                    end
                end
            end)
            plan.wait(10)
        end
    end
end)
S.rows[#S.rows].manual = true

-- ------------------------------------------------------------------ summoned tears
-- Tears no shot made stay ordinary tears and become emitters: one spawned
-- straight into the room (Epiphany, Revelations, Sacred Dreams spawn theirs)
-- and one placed with FireTear and no speed (Astro's Linen Shroud, Rose of
-- the Rainmaker). With a target in reach each sends a wave of half the range
-- through itself, and is put back where it was.
S.add("WAVE", "summoned", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    withTargets(plan, { { 90, 0 } })
    plan.act(function(player, ctx)
        local spot = ctx.spot
        hits = {}
        ctx.hits = hits
        ctx.targets[1].before = ctx.targets[1].npc.HitPoints
        local spawned = Isaac.Spawn(EntityType.ENTITY_TEAR, TearVariant.BLUE, 0, spot + Vector(40, 40),
            Vector.Zero, player):ToTear()
        spawned.FallingSpeed, spawned.FallingAcceleration, spawned.Height = 0, 0, -23
        local placed = player:FireTear(spot + Vector(40, -40), Vector.Zero, false, true, false)
        placed.FallingSpeed, placed.FallingAcceleration, placed.Height = 0, 0, -23
        ctx.spawnedTear, ctx.placedTear = EntityPtr(spawned), EntityPtr(placed)
        ctx.spawnedAt = Vector(spawned.Position.X, spawned.Position.Y)
        ctx.placedAt = Vector(placed.Position.X, placed.Position.Y)
        ctx.updates = 0
    end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        for _, ref in ipairs({ ctx.spawnedTear, ctx.placedTear }) do
            local tear = ref.Ref
            -- kept up: with tears x2 the emitters pulse often and the wait
            -- runs past the 30 updates a tear takes to fall (measured)
            if tear and tear:Exists() then
                tear.Velocity = Vector.Zero
                tear = tear:ToTear()
                if tear then tear.Height, tear.FallingSpeed = -23, 0 end
            end
        end
        ctx.updates = ctx.updates + 1
        ctx.alive = ctx.alive or {}
        local a, b = ctx.spawnedTear.Ref, ctx.placedTear.Ref
        ctx.alive[#ctx.alive + 1] = string.format("%d:%s%s/h%d", ctx.updates, a and a:Exists() and "A" or "-",
            b and b:Exists() and "B" or "-", evidence().hits)
        -- emitters pulse while they live, so waves never run out: two pulses each
        return ctx.updates >= 25 and evidence().pulses >= 4, string.format("%d pulses", evidence().pulses)
    end, 80, "the emitters pulse")
    plan.check("a spawned tear and a tear placed with no speed stay tears and become emitters", function(_, ctx)
        local a, b = ctx.spawnedTear.Ref, ctx.placedTear.Ref
        local function plain(tear)
            return tear and tear:Exists() and tear.Visible and not tear:GetData()[W().CARRIER]
        end
        return plain(a) and plain(b) and evidence().fired == 0 and evidence().emitters == 2,
            string.format("spawned visible=%s placed visible=%s shots=%d emitters=%d", tostring(a and a.Visible),
                tostring(b and b.Visible), evidence().fired, evidence().emitters)
    end)
    plan.check("each emitter sent a wave that struck the target through itself", function(_, ctx)
        local t = ctx.targets[1]
        local list = hitsOn(ctx, t.hash)
        local through = 0
        for _, hit in ipairs(list) do if hit.source == "2.0" then through = through + 1 end end
        local lost = t.before - t.npc.HitPoints
        return evidence().pulses >= 2 and through >= 2 and lost > 0,
            string.format("pulses=%d hits=%d (through a tear %d) lost=%.3f", evidence().pulses, #list, through, lost)
    end)
    plan.check("the emitters are back where they were", function(_, ctx)
        local a, b = ctx.spawnedTear.Ref, ctx.placedTear.Ref
        local da = a and a.Position:Distance(ctx.spawnedAt) or -1
        local db = b and b.Position:Distance(ctx.placedAt) or -1
        return da >= 0 and da < 1 and db >= 0 and db < 1, string.format("moved %.2f and %.2f | %s", da, db,
            table.concat(ctx.alive or {}, " "))
    end)
    plan.act(function()
        hits = nil
        for _, tear in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do tear:Remove() end
    end)
end)

-- ------------------------------------------------------------------ tear matrix
-- A measurement (by name only): every vanilla tear flag and tear variant, put
-- on a tear the player fires (FireTear, straight right), first as an ordinary
-- tear and then as a wave, each against a sturdy target (what a hit does) and
-- a one-HP target (what a kill does). Logged per flag: the hits the target
-- took, its statuses, how far it was moved, every entity that appeared, and
-- for the wave its carrier evidence. The player takes no damage meanwhile.
local FLAG_BITS = { SPECTRAL = 0, PIERCING = 1, HOMING = 2, SLOW = 3, POISON = 4, FREEZE = 5, SPLIT = 6, GROW = 7,
    BOOMERANG = 8, PERSISTENT = 9, WIGGLE = 10, MULLIGAN = 11, EXPLOSIVE = 12, CHARM = 13, CONFUSION = 14,
    HP_DROP = 15, ORBIT = 16, WAIT = 17, QUAD_SPLIT = 18, BOUNCE = 19, FEAR = 20, SHRINK = 21, BURN = 22,
    ATTRACTOR = 23, KNOCKBACK = 24, PULSE = 25, SPIRAL = 26, FLAT = 27, SAD_BOMB = 28, BUTT_BOMB = 29, SQUARE = 30,
    GLOW = 31, GISH = 32, MYSTERIOUS_LIQUID_CREEP = 33, SHIELDED = 34, GLITTER_BOMB = 35, SCATTER_BOMB = 36,
    STICKY = 37, CONTINUUM = 38, LIGHT_FROM_HEAVEN = 39, COIN_DROP = 40, BLACK_HP_DROP = 41, TRACTOR_BEAM = 42,
    GODS_FLESH = 43, GREED_COIN = 44, CROSS_BOMB = 45, BIG_SPIRAL = 46, PERMANENT_CONFUSION = 47, BOOGER = 48,
    EGG = 49, ACID = 50, BONE = 51, BELIAL = 52, MIDAS = 53, NEEDLE = 54, JACOBS = 55, HORN = 56, LASER = 57,
    POP = 58, ABSORB = 59, LASER_SHOT = 60, HYDRO_BOUNCE = 61, BURST_SPLIT = 62, CREEP_TRAIL = 63, PUNCH = 64,
    ICE = 65, MAGNETIZE = 66, BAIT = 67, OCCULT = 68, ORBIT_ADVANCED = 69, ROCK = 70, TURN_HORIZONTAL = 71,
    BLOOD_BOMB = 72, ECOLI = 73, COIN_DROP_DEATH = 74, BRIMSTONE_BOMB = 75, RIFT = 76, SPORE = 77, GHOST_BOMB = 78,
    CARD_DROP_DEATH = 79, RUNE_DROP_DEATH = 80, TELEPORT = 81, TEAR_DECELERATE = 82, TEAR_ACCELERATE = 83,
    BOUNCE_WALLS_ONLY = 104, NO_GRID_DAMAGE = 105, BACKSTAB = 106, FETUS_SWORD = 107, FETUS_BONE = 108,
    FETUS_KNIFE = 109, FETUS_TECH_X = 110, FETUS_TECH = 111, FETUS_BRIMSTONE = 112, FETUS_BOMBER = 113, FETUS = 114,
    REROLL_ROCK_WISP = 115, MOM_STOMP_WISP = 116, ENEMY_TO_WISP = 117, REROLL_ENEMY = 118, GIGA_BOMB = 119,
    EXTRA_GORE = 120, RAINBOW = 121, DETONATE = 122, CHAIN = 123, DARK_MATTER = 124, GOLDEN_BOMB = 125,
    FAST_BOMB = 126, LUDOVICO = 127 }
local VARIANTS = { "BLUE", "BLOOD", "TOOTH", "METALLIC", "BOBS_HEAD", "FIRE_MIND", "DARK_MATTER", "MYSTERIOUS",
    "SCHYTHE", "CHAOS_CARD", "LOST_CONTACT", "CUPID_BLUE", "CUPID_BLOOD", "NAIL", "PUPULA", "PUPULA_BLOOD",
    "GODS_FLESH", "GODS_FLESH_BLOOD", "DIAMOND", "EXPLOSIVO", "COIN", "MULTIDIMENSIONAL", "STONE", "NAIL_BLOOD",
    "GLAUCOMA", "GLAUCOMA_BLOOD", "BOOGER", "EGG", "RAZOR", "BONE", "BLACK_TOOTH", "NEEDLE", "BELIAL", "EYE",
    "EYE_BLOOD", "BALLOON", "HUNGRY", "BALLOON_BRIMSTONE", "BALLOON_BOMB", "FIST", "ICE", "ROCK", "KEY",
    "KEY_BLOOD", "FIRE", "SWORD_BEAM", "SPORE", "TECH_SWORD_BEAM", "FETUS",
    "ERASER" } -- GRID_ENTITY (40) needs a grid; the Eraser goes last, since it erases the target's kind from the room
-- Stage ambience that comes and goes by itself (see Verification).
local AMBIENCE = { ["1000.87"] = true, ["1000.120"] = true, ["1000.121"] = true, ["1000.122"] = true,
    ["1000.123"] = true, ["1000.138"] = true, ["1000.33"] = true }

local function flagSet(bit)
    if bit < 64 then return BitSet128(1 << bit, 0) end
    return BitSet128(0, 1 << (bit - 64))
end

local matrix = { active = false, inject = nil, tear = nil }
on(ModCallbacks.MC_POST_FIRE_TEAR, function(_, tear)
    local inject = matrix.inject
    if not inject then return end
    matrix.inject = nil
    if inject.bit then tear:AddTearFlags(flagSet(inject.bit)) end
    local variant = inject.variantName and TearVariant[inject.variantName]
    if type(variant) == "number" and type(tear.ChangeVariant) == "function" then tear:ChangeVariant(variant) end
    matrix.tear = EntityPtr(tear)
end)
if ModCallbacks.MC_ENTITY_TAKE_DMG and ConchBlessing.AddPriorityCallback then
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_ENTITY_TAKE_DMG, (CallbackPriority and CallbackPriority.IMPORTANT)
        or -200, function(_, entity)
        if matrix.active and entity.Type == EntityType.ENTITY_PLAYER then return false end
    end, EntityType.ENTITY_PLAYER)
end

local function counted(map)
    local keys = {}
    for key in pairs(map) do keys[#keys + 1] = key end
    table.sort(keys)
    local out = {}
    for _, key in ipairs(keys) do out[#out + 1] = key .. "x" .. map[key] end
    return #out > 0 and table.concat(out, ",") or "-"
end

-- One shot: a target (sturdy or one HP) 100 to the right, one tear with
-- `inject`, and everything it led to until the room is quiet again.
local function matrixShot(plan, label, inject, fragile, slot)
    plan.act(function(player, ctx)
        local room = Game():GetRoom()
        ctx.spot = spotOf(room)
        player.Position, player.Velocity = ctx.spot, Vector.Zero
        local npc = H.target(player, true)
        npc.HitPoints, npc.MaxHitPoints = fragile and 1 or TARGET_HP, fragile and 1 or TARGET_HP
        ctx.targets = { { npc = npc, spot = ctx.spot + Vector(100, 0) } }
        npc.Position = ctx.targets[1].spot
        ctx.known = {}
        for _, e in ipairs(Isaac.GetRoomEntities()) do ctx.known[GetPtrHash(e)] = true end
    end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        return H.targetReady(ctx.targets[1].npc)
    end, 40, label .. ": target ready")
    plan.act(function(player, ctx)
        local t = ctx.targets[1]
        t.hash = GetPtrHash(t.npc)
        ctx.shot = { hits = 0, damage = 0, sources = {}, statuses = {}, spawned = {}, moved = 0, dead = false,
            updates = 0, quiet = 0 }
        hits = {}
        ctx.hits = hits
        T().resetEvidence()
        matrix.inject = inject
        matrix.tear = nil
        player:FireTear(ctx.spot, Vector(10, 0), false, true, false)
        matrix.inject = nil
    end)
    plan.waitUntil(function(player, ctx)
        local shot, t = ctx.shot, ctx.targets[1]
        shot.updates = shot.updates + 1
        if t.npc:Exists() and not t.npc:IsDead() then
            shot.moved = math.max(shot.moved, t.npc.Position:Distance(t.spot))
            for _, name in ipairs(statusOf(t.npc)) do shot.statuses[name] = (shot.statuses[name] or 0) + 1 end
        elseif not shot.dead then
            shot.dead = true
        end
        pinAll(player, ctx)
        player.Position, player.Velocity = ctx.spot, Vector.Zero
        for _, e in ipairs(Isaac.GetRoomEntities()) do
            local hash = GetPtrHash(e)
            if not ctx.known[hash] then
                ctx.known[hash] = true
                local carrier = e.Type == EntityType.ENTITY_TEAR and e:GetData()[W().CARRIER]
                local mine = matrix.tear and matrix.tear.Ref and GetPtrHash(matrix.tear.Ref) == hash
                local key = string.format("%d.%d", e.Type, e.Variant)
                if not carrier and not mine and not AMBIENCE[key] then
                    shot.spawned[key] = (shot.spawned[key] or 0) + 1
                end
            end
        end
        local own = matrix.tear and matrix.tear.Ref
        local busy = #W().waves() > 0 or (own and own:Exists())
        if busy and shot.updates < 75 then shot.quiet = 0; return false, "the shot is still going" end
        shot.quiet = shot.quiet + 1
        return shot.quiet >= 20, "aftermath"
    end, 140, label)
    plan.act(function(player, ctx)
        local shot = ctx.shot
        for _, hit in ipairs(ctx.hits) do
            if hit.target == ctx.targets[1].hash then
                shot.hits, shot.damage = shot.hits + 1, shot.damage + hit.amount
                shot.sources[hit.source] = (shot.sources[hit.source] or 0) + 1
            end
        end
        local own = matrix.tear and matrix.tear.Ref
        shot.lasted = own and own:Exists() and "75+" or tostring(shot.updates - shot.quiet)
        local e = evidence()
        shot.wave = string.format("w%d f%d l%d fb%d", e.fired, e.forced, e.lost, e.fallback)
        ctx.matrixRow[slot] = shot
        hits = nil
        -- leave the room as it was: every entity the shot made goes
        for _, entity in ipairs(Isaac.GetRoomEntities()) do
            if not ctx.known0[GetPtrHash(entity)] and entity.Type ~= EntityType.ENTITY_PLAYER then entity:Remove() end
        end
        T().reset()
        ctx.targets = nil
    end)
    plan.wait(4)
end

local function describeShot(shot)
    if not shot then return "?" end
    return string.format("hits %d dmg %.2f src %s | st %s | moved %.0f | dead %s | spawned %s | lasted %s | %s",
        shot.hits, shot.damage, counted(shot.sources), counted(shot.statuses), shot.moved, tostring(shot.dead),
        counted(shot.spawned), shot.lasted or "?", shot.wave or "")
end

local function matrixRows(plan, id, rows)
    plan.act(function(player, ctx)
        matrix.active = true
        table.insert(ctx.cleanupFns, function() matrix.active, matrix.inject = false, nil end)
        player:AddHearts(24)
        ctx.known0 = {}
        for _, e in ipairs(Isaac.GetRoomEntities()) do ctx.known0[GetPtrHash(e)] = true end
    end)
    for _, row in ipairs(rows) do
        plan.act(function(player, ctx) ctx.matrixRow = {}; give(player, id, 0) end)
        plan.wait(2)
        matrixShot(plan, row.name .. " plain", row.inject, false, "plainHit")
        matrixShot(plan, row.name .. " plain kill", row.inject, true, "plainKill")
        plan.act(function(player) give(player, id, 1) end)
        plan.wait(2)
        matrixShot(plan, row.name .. " wave", row.inject, false, "waveHit")
        matrixShot(plan, row.name .. " wave kill", row.inject, true, "waveKill")
        plan.note(row.name, function(_, ctx)
            local r = ctx.matrixRow
            return string.format("MATRIX %s || PLAIN %s || PLAINKILL %s || WAVE %s || WAVEKILL %s", row.name,
                describeShot(r.plainHit), describeShot(r.plainKill), describeShot(r.waveHit), describeShot(r.waveKill))
        end)
    end
    plan.act(function(player) give(player, id, 1) end)
end

-- The rows are split into cases a bench can finish within its update budget.
local function flagRows(from, to)
    local names = {}
    for name in pairs(FLAG_BITS) do names[#names + 1] = name end
    table.sort(names, function(a, b) return FLAG_BITS[a] < FLAG_BITS[b] end)
    local rows = {}
    for index = from, math.min(to, #names) do
        rows[#rows + 1] = { name = "FLAG_" .. names[index], inject = { bit = FLAG_BITS[names[index]] } }
    end
    return rows
end
local function variantRows(from, to)
    local rows = {}
    for index = from, math.min(to, #VARIANTS) do
        rows[#rows + 1] = { name = "VARIANT_" .. VARIANTS[index], inject = { variantName = VARIANTS[index] } }
    end
    return rows
end
for _, part in ipairs({
    { "tear_flags", function() local r = flagRows(1, 47); table.insert(r, 1, { name = "NONE" }); return r end },
    { "tear_flags_2", function() return flagRows(48, 94) end },
    { "tear_flags_3", function() return flagRows(95, 200) end },
    { "tear_variants", function() return variantRows(1, 25) end },
    { "tear_sticking", function()
        return { { name = "FLAG_STICKY", inject = { bit = FLAG_BITS.STICKY } },
            { name = "FLAG_BOOGER", inject = { bit = FLAG_BITS.BOOGER } },
            { name = "FLAG_SPORE", inject = { bit = FLAG_BITS.SPORE } } }
    end },
    { "tear_variants_2", function() return variantRows(26, 44) end },
    { "tear_variants_3", function() return variantRows(45, 200) end },
}) do
    S.add("WAVE", part[1], { conditions = true }, function(plan, id)
        setup(plan, id, 1)
        matrixRows(plan, id, part[2]())
    end)
    S.rows[#S.rows].manual = true
end

-- A measurement (by name only): one wave with each flag through two pinned
-- targets in a line, to see which flags leave the carrier unable to strike the
-- second (it died on the first strike, so the second gets a plain hit).
local function chainRows(plan, id, rows)
    plan.act(function(player, ctx)
        matrix.active = true
        table.insert(ctx.cleanupFns, function() matrix.active, matrix.inject = false, nil end)
        player:AddHearts(24)
    end)
    for _, row in ipairs(rows) do
        withTargets(plan, { { 100, 0 }, { 170, 0 } })
        plan.act(function(player, ctx)
            hits, fired = {}, {}
            ctx.hits, ctx.fired = hits, fired
            T().resetEvidence()
            for _, t in ipairs(ctx.targets) do t.before = t.npc.HitPoints end
            matrix.inject = row.inject
            H.shoot(player, "$tears", ctx, 1)
        end)
        plan.waitUntil(function(player, ctx)
            pinAll(player, ctx)
            return #fired >= 1, #fired .. " fired"
        end, 60, row.name .. ": the tear is fired")
        plan.act(function() H.stopShooting() end)
        plan.waitUntil(function(player, ctx)
            pinAll(player, ctx)
            return #W().waves() == 0, #W().waves() .. " waves"
        end, 90, row.name .. ": the wave has ended")
        plan.wait(3)
        plan.note("CHAIN", function(_, ctx)
            local e, parts = evidence(), {}
            for i, t in ipairs(ctx.targets) do
                local carrier, other = 0, 0
                for _, hit in ipairs(hits) do
                    if hit.target == t.hash then
                        if hit.carrier then carrier = carrier + 1 else other = other + 1 end
                    end
                end
                parts[#parts + 1] = string.format("t%d -%.1f carrier %d other %d", i,
                    t.before - (t.npc:Exists() and t.npc.HitPoints or 0), carrier, other)
            end
            return string.format("CHAIN %s || strikes %d forced %d lost %d fallback %d || %s", row.name, e.hits,
                e.forced, e.lost, e.fallback, table.concat(parts, " ; "))
        end)
        plan.act(function(player, ctx)
            hits, fired, matrix.inject = nil, nil, nil
            for _, t in ipairs(ctx.targets or {}) do if t.npc:Exists() then t.npc:Remove() end end
            ctx.targets = nil
            for _, kind in ipairs({ EntityType.ENTITY_TEAR, EntityType.ENTITY_BOMB, EntityType.ENTITY_POOP }) do
                for _, entity in ipairs(Isaac.FindByType(kind)) do entity:Remove() end
            end
            for _, variant in ipairs({ EffectVariant.BIG_HORN_HAND, EffectVariant.RIFT }) do
                for _, entity in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, variant)) do entity:Remove() end
            end
            T().reset()
        end)
        plan.wait(10)
    end
end
for _, part in ipairs({
    { "tear_chain", function() local r = flagRows(1, 54); table.insert(r, 1, { name = "NONE" }); return r end },
    { "tear_chain_2", function() return flagRows(58, 74) end }, -- from LASER: Little Horn's hand outlives its row
    { "tear_chain_3", function() return flagRows(75, 200) end }, -- after E. Coli, whose poop outlives its row
}) do
    S.add("WAVE", part[1], { conditions = true }, function(plan, id)
        setup(plan, id, 1)
        chainRows(plan, id, part[2]())
    end)
    S.rows[#S.rows].manual = true
end

-- ------------------------------------------------------------------ attack modes
-- A measurement (by name only): every way of attacking that is not a tear
-- flag, each measured twice, without the item and with it, shooting right at
-- one pinned 1000-HP target for four seconds: which weapons are on, how many
-- tears the fire event reported, the waves, emitters, pulses and strikes, the
-- target's HP loss and its hits by source, the most visible tears at once and
-- every kind of entity that appeared.
local ATTACK_PARTS = {
    { "attack_weapons", {
        { "BRIMSTONE" }, { "TECHNOLOGY" }, { "MOMS_KNIFE" }, { "DR_FETUS" }, { "EPIC_FETUS" }, { "TECH_X" },
        { "SPIRIT_SWORD" }, { "MONSTROS_LUNG" }, { "LUDOVICO_TECHNIQUE" }, { "C_SECTION" } } },
    { "attack_shots", {
        { "TECHNOLOGY_2" }, { "TECH_5" }, { "TECHNOLOGY_ZERO" }, { "TRISAGION" }, { "20_20" }, { "INNER_EYE" },
        { "MUTANT_SPIDER" }, { "THE_WIZ", alt = "WIZ" }, { "LOKIS_HORNS" }, { "MOMS_EYE" }, { "EYE_SORE" } } },
    { "attack_modes_fire", {
        { "CHOCOLATE_MILK", charge = true }, { "CURSED_EYE", charge = true }, { "SOY_MILK" }, { "ALMOND_MILK" },
        { "NEPTUNUS", charge = true }, { "KIDNEY_STONE" }, { "HAEMOLACRIA" }, { "MARKED" },
        { "EYE_OF_THE_OCCULT" } } },
    { "attack_placed", {
        { "ANTI_GRAVITY" }, { "TINY_PLANET" }, { "SATURNUS" }, { "IMMACULATE_HEART" }, { "LEAD_PENCIL" },
        { "TRACTOR_BEAM" }, { "TAMMYS_HEAD", use = true }, { "ISAACS_TEARS", use = true },
        { "BOBS_ROTTEN_HEAD", use = true }, { "GHOST_PEPPER" }, { "BIRDS_EYE" }, { "EVIL_EYE" } } },
    { "attack_rest", {
        { "MARKED" }, { "EYE_OF_THE_OCCULT" }, { mod = "LANDMINE" }, { mod = "RAINMAKERS_ROSE" }, { mod = "LIVE_EYE" },
        { mod = "HEMISPATIAL_NEGLECT" }, { mod = "DRAGON" }, { name = "Copernicus" }, { name = "Ptolemaeus" } } },
    { "attack_others", {
        { "BROTHER_BOBBY" }, { "INCUBUS" }, { mod = "LANDMINE" }, { mod = "RAINMAKERS_ROSE" }, { mod = "LIVE_EYE" },
        { mod = "HEMISPATIAL_NEGLECT" }, { mod = "DRAGON" }, { name = "Copernicus" }, { name = "Ptolemaeus" } } },
}

local ATTACK_UPDATES = 120

local function attackItem(row)
    if row.mod then
        local data = ConchBlessing.ItemData and ConchBlessing.ItemData[row.mod]
        return data and data.id or -1, row.mod
    end
    if row.name then return Isaac.GetItemIdByName(row.name), row.name end
    local id = CollectibleType["COLLECTIBLE_" .. row[1]] or (row.alt and CollectibleType["COLLECTIBLE_" .. row.alt])
    return id or -1, row[1]
end

local function weaponList(player)
    local on = {}
    for name, value in pairs(WeaponType) do
        if type(value) == "number" and value > 0 and player:HasWeaponType(value) then
            on[#on + 1] = (name:gsub("^WEAPON_", ""))
        end
    end
    table.sort(on)
    return #on > 0 and table.concat(on, ",") or "-"
end

local attackSeen

local function censusInto(ctx, player)
    for _, entity in ipairs(Isaac.GetRoomEntities()) do
        local hash = GetPtrHash(entity)
        if not attackSeen[hash] then
            attackSeen[hash] = true
            local key = string.format("%d.%d", entity.Type, entity.Variant)
            if entity.Type ~= EntityType.ENTITY_PLAYER and not AMBIENCE[key] then
                ctx.attackKinds[key] = (ctx.attackKinds[key] or 0) + 1
            end
        end
    end
    local tears = 0
    for _, tear in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do
        if tear.Visible then tears = tears + 1 end
    end
    ctx.attackVisible = math.max(ctx.attackVisible, tears)
end

-- One arm: shoot right for ATTACK_UPDATES updates (a charge item lets go every
-- 40 updates), then wait for the waves to end.
local function attackArm(plan, id, row, slot)
    withTargets(plan, { { 140, 0 } })
    plan.act(function(player, ctx)
        hits, fired = {}, {}
        ctx.hits, ctx.fired = hits, fired
        T().resetEvidence()
        attackSeen, ctx.attackKinds, ctx.attackVisible, ctx.attackT = {}, {}, 0, 0
        for _, entity in ipairs(Isaac.GetRoomEntities()) do attackSeen[GetPtrHash(entity)] = true end
        ctx.targets[1].before = ctx.targets[1].npc.HitPoints
        ctx.attackWeapons = weaponList(player)
        if ctx.attackItem and row.use then H.use(player, ctx.attackItem) end
        H.shoot(player, "$tears", ctx)
    end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        ctx.attackT = ctx.attackT + 1
        if row.charge then
            local phase = ctx.attackT % 40
            if phase == 30 then H.stopShooting() elseif phase == 0 then H.shoot(player, "$tears", ctx) end
        end
        censusInto(ctx, player)
        return ctx.attackT >= ATTACK_UPDATES, ctx.attackT .. " updates"
    end, ATTACK_UPDATES + 10, "four seconds of shooting")
    plan.act(function(_, ctx) H.stopShooting(); ctx.attackWait = 0 end)
    -- Waves still spreading after three seconds (a long range, or an item that
    -- keeps firing on its own) are counted and cut short.
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        censusInto(ctx, player)
        ctx.attackWait = ctx.attackWait + 1
        ctx.attackLeft = #W().waves()
        return ctx.attackLeft == 0 or ctx.attackWait >= 90, ctx.attackLeft .. " waves still spreading"
    end, 100, "the waves have ended or been cut short")
    plan.wait(3)
    plan.act(function(player, ctx)
        local t = ctx.targets[1]
        local sources = {}
        for _, hit in ipairs(hits) do
            if hit.target == t.hash then
                local key = hit.carrier and "wave" or hit.source
                sources[key] = (sources[key] or 0) + 1
            end
        end
        local e = evidence()
        ctx.matrixRow[slot] = string.format(
            "weapons %s | shots %d | waves %d emitters %d pulses %d strikes %d lost %d fallback %d cut %d | target -%.1f hits %s | visible %d | new %s",
            ctx.attackWeapons, #fired, e.fired, e.emitters, e.pulses, e.hits, e.lost, e.fallback, ctx.attackLeft or 0,
            t.before - t.npc.HitPoints, counted(sources), ctx.attackVisible, counted(ctx.attackKinds))
        hits, fired, attackSeen = nil, nil, nil
        t.npc:Remove()
        ctx.targets = nil
        for _, kind in ipairs({ EntityType.ENTITY_TEAR, EntityType.ENTITY_BOMB }) do
            for _, entity in ipairs(Isaac.FindByType(kind)) do entity:Remove() end
        end
        T().reset()
    end)
    plan.wait(3)
end

local function attackRows(plan, id, rows)
    plan.act(function(player, ctx)
        matrix.active = true
        table.insert(ctx.cleanupFns, function() matrix.active = false end)
        player:AddHearts(24)
    end)
    for _, row in ipairs(rows) do
        local label
        plan.act(function(player, ctx)
            local item
            item, label = attackItem(row)
            ctx.matrixRow, ctx.attackItem = {}, item > 0 and item or nil
            give(player, id, 0)
            if ctx.attackItem then
                if row.use then
                    local active = player:GetActiveItem(ActiveSlot.SLOT_PRIMARY)
                    if active > 0 then player:RemoveCollectible(active, true, ActiveSlot.SLOT_PRIMARY) end
                end
                player:AddCollectible(ctx.attackItem, 0, false)
            end
            ctx.matrixRow.label = label
        end)
        plan.wait(4)
        attackArm(plan, id, row, "plain")
        plan.act(function(player) give(player, id, 1) end)
        plan.wait(4)
        attackArm(plan, id, row, "wave")
        plan.note("ATTACK", function(_, ctx)
            local r = ctx.matrixRow
            if not ctx.attackItem then return string.format("ATTACK %s || SKIP the item does not exist", r.label) end
            return string.format("ATTACK %s || PLAIN %s || WAVE %s", r.label, r.plain, r.wave)
        end)
        plan.act(function(player, ctx)
            if ctx.attackItem then
                while player:GetCollectibleNum(ctx.attackItem) > 0 do player:RemoveCollectible(ctx.attackItem) end
            end
            ctx.attackItem = nil
        end)
        plan.wait(3)
    end
    plan.act(function(player) give(player, id, 1) end)
end

for _, part in ipairs(ATTACK_PARTS) do
    S.add("WAVE", part[1], { conditions = true }, function(plan, id)
        setup(plan, id, 1)
        attackRows(plan, id, part[2])
    end)
    S.rows[#S.rows].manual = true
end

-- ------------------------------------------------------------------ Astro tear makers
-- A measurement (by name only): the installed Astro Items that make tears of
-- their own, each without Wave and with it, shooting right for five seconds at
-- three pinned targets (one ahead, two off to the sides), with luck raised so
-- their chances always come up and the room counted as not cleared (Strawberry
-- Milk fires only then). Per target: HP lost and hits by source (a wave's
-- carrier, any other tear, anything else).
local ASTRO_ROWS = {
    { name = "Aquarius EX" }, { name = "Copernicus" }, { name = "Ptolemaeus" }, { name = "Strawberry Milk" },
    { name = "Heart Bloom" }, { name = "Abortion" }, { name = "Godtech" },
    { name = "Skeleton Guppy", flies = true }, { name = "Love Letter", use = true },
}
local ASTRO_UPDATES = 150
local astroLuck
if ConchBlessing.AddPriorityCallback then
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_EVALUATE_CACHE, 10000, function(_, player, flag)
        if astroLuck and flag == CacheFlag.CACHE_LUCK then player.Luck = astroLuck end
    end)
end

local function setLuck(player, value)
    astroLuck = value
    player:AddCacheFlags(CacheFlag.CACHE_LUCK)
    player:EvaluateItems()
end

local function astroArm(plan, row, slot)
    withTargets(plan, { { 140, 0 }, { 230, -80 }, { 230, 80 } })
    plan.act(function(player, ctx)
        hits, fired = {}, {}
        ctx.hits, ctx.fired = hits, fired
        T().resetEvidence()
        attackSeen, ctx.attackKinds, ctx.attackVisible, ctx.attackT = {}, {}, 0, 0
        for _, entity in ipairs(Isaac.GetRoomEntities()) do attackSeen[GetPtrHash(entity)] = true end
        for _, t in ipairs(ctx.targets) do t.before = t.npc.HitPoints end
        local room = Game():GetRoom()
        ctx.wasClear = room:IsClear()
        room:SetClear(false)
        if ctx.attackItem and row.use then H.use(player, ctx.attackItem) end
        if row.flies then player:AddBlueFlies(4, player.Position, nil) end
        H.shoot(player, "$tears", ctx)
    end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        ctx.attackT = ctx.attackT + 1
        censusInto(ctx, player)
        return ctx.attackT >= ASTRO_UPDATES, ctx.attackT .. " updates"
    end, ASTRO_UPDATES + 10, "five seconds of shooting")
    plan.act(function(_, ctx) H.stopShooting(); ctx.attackWait = 0 end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        censusInto(ctx, player)
        ctx.attackWait = ctx.attackWait + 1
        ctx.attackLeft = #W().waves()
        return ctx.attackLeft == 0 or ctx.attackWait >= 90, ctx.attackLeft .. " waves still spreading"
    end, 100, "the waves have ended or been cut short")
    plan.wait(3)
    plan.act(function(player, ctx)
        local parts = {}
        for i, t in ipairs(ctx.targets) do
            local sources = {}
            for _, hit in ipairs(hits) do
                if hit.target == t.hash then
                    local key = hit.carrier and "wave" or hit.source
                    sources[key] = (sources[key] or 0) + 1
                end
            end
            parts[#parts + 1] = string.format("t%d -%.1f %s", i,
                t.before - (t.npc:Exists() and t.npc.HitPoints or 0), counted(sources))
        end
        local e = evidence()
        local tears = 0
        for _, tear in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do
            if tear.Visible then tears = tears + 1 end
        end
        ctx.matrixRow[slot] = string.format(
            "shots %d | waves %d emitters %d pulses %d strikes %d lost %d fallback %d cut %d | %s | visible max %d end %d | new %s",
            #fired, e.fired, e.emitters, e.pulses, e.hits, e.lost, e.fallback, ctx.attackLeft or 0,
            table.concat(parts, " ; "), ctx.attackVisible, tears, counted(ctx.attackKinds))
        hits, fired, attackSeen = nil, nil, nil
        for _, t in ipairs(ctx.targets) do if t.npc:Exists() then t.npc:Remove() end end
        ctx.targets = nil
        for _, kind in ipairs({ EntityType.ENTITY_TEAR, EntityType.ENTITY_BOMB }) do
            for _, entity in ipairs(Isaac.FindByType(kind)) do entity:Remove() end
        end
        for _, fly in ipairs(Isaac.FindByType(EntityType.ENTITY_FAMILIAR, FamiliarVariant.BLUE_FLY)) do fly:Remove() end
        Game():GetRoom():SetClear(ctx.wasClear)
        T().reset()
    end)
    plan.wait(5)
end

S.add("WAVE", "astro_tears", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    plan.act(function(player, ctx)
        matrix.active = true
        table.insert(ctx.cleanupFns, function()
            matrix.active = false
            setLuck(player, nil)
        end)
        player:AddHearts(24)
        setLuck(player, 100)
    end)
    for _, row in ipairs(ASTRO_ROWS) do
        -- an item another mod does not provide here is skipped, not shot at
        if (Isaac.GetItemIdByName and Isaac.GetItemIdByName(row.name) or 0) <= 0 then
            plan.note("ASTRO", function() return string.format("ASTRO %s || SKIP the item does not exist", row.name) end)
            goto continue
        end
        plan.act(function(player, ctx)
            local item = Isaac.GetItemIdByName(row.name)
            ctx.matrixRow, ctx.attackItem = { label = row.name }, item > 0 and item or nil
            give(player, id, 0)
            if ctx.attackItem then
                if row.use then
                    local active = player:GetActiveItem(ActiveSlot.SLOT_PRIMARY)
                    if active > 0 then player:RemoveCollectible(active, true, ActiveSlot.SLOT_PRIMARY) end
                end
                player:AddCollectible(ctx.attackItem, 0, false)
            end
        end)
        plan.wait(4)
        astroArm(plan, row, "plain")
        plan.act(function(player, ctx)
            give(player, id, 1)
            if ctx.attackItem and row.use then player:FullCharge(ActiveSlot.SLOT_PRIMARY, true) end
            player:AddHearts(24)
        end)
        plan.wait(4)
        astroArm(plan, row, "wave")
        plan.note("ASTRO", function(_, ctx)
            local r = ctx.matrixRow
            if not ctx.attackItem then return string.format("ASTRO %s || SKIP the item does not exist", r.label) end
            return string.format("ASTRO %s || PLAIN %s || WAVE %s", r.label, r.plain, r.wave)
        end)
        plan.act(function(player, ctx)
            if ctx.attackItem then
                while player:GetCollectibleNum(ctx.attackItem) > 0 do player:RemoveCollectible(ctx.attackItem) end
            end
            ctx.attackItem = nil
        end)
        plan.wait(3)
        ::continue::
    end
    plan.act(function(player) give(player, id, 1) end)
end)
S.rows[#S.rows].manual = true

-- ------------------------------------------------------------------ props
-- A measurement (by name only): what plain tears, Wave's tears and
-- Room:DamageGrid do to poop, TNT, rocks and fireplaces 160 to the right of
-- the player. Per object and arm the trace of its state (grids: State, or
-- "gone"; entities: HP, or "gone").
local PROP_ROWS = {
    { label = "poop", grid = "GRID_POOP", variant = 0 }, { label = "red poop", grid = "GRID_POOP", variant = 1 },
    { label = "golden poop", grid = "GRID_POOP", variant = 3 }, { label = "black poop", grid = "GRID_POOP", variant = 5 },
    { label = "white poop", grid = "GRID_POOP", variant = 6 }, { label = "tnt", grid = "GRID_TNT", variant = 0 },
    { label = "rock", grid = "GRID_ROCK", variant = 0 }, { label = "tinted rock", grid = "GRID_ROCKT", variant = 0 },
    { label = "fireplace", entity = { 33, 0 } }, { label = "red fireplace", entity = { 33, 1 } },
    { label = "blue fireplace", entity = { 33, 2 } }, { label = "purple fireplace", entity = { 33, 3 } },
    { label = "movable tnt", entity = { 292, 0 } },
}
-- Grids Wave never hit before: does Room:DamageGrid do to them only what a
-- plain tear does? (No wave arm: until waves hit grids it shows nothing.)
local PROP_GRID_ROWS = {}
for _, name in ipairs({ "GRID_SPIDERWEB", "GRID_LOCK", "GRID_SPIKES", "GRID_SPIKES_ONOFF", "GRID_PILLAR",
    "GRID_ROCK_BOMB", "GRID_ROCK_ALT", "GRID_ROCK_ALT2", "GRID_ROCK_SPIKED", "GRID_ROCK_GOLD", "GRID_ROCK_SS",
    "GRID_ROCKB", "GRID_STATUE", "GRID_PRESSURE_PLATE", "GRID_FIREPLACE", "GRID_GRAVITY", "GRID_TELEPORTER" }) do
    PROP_GRID_ROWS[#PROP_GRID_ROWS + 1] = { label = name, grid = name, variant = 0, noWave = true }
end
for _, v in ipairs({ 2, 4, 11 }) do
    PROP_GRID_ROWS[#PROP_GRID_ROWS + 1] = { label = "poop variant " .. v, grid = "GRID_POOP", variant = v, noWave = true }
end
local props = { trace = nil, row = nil, index = nil, entity = nil, last = nil }

local function propState()
    local row = props.row
    if not row then return "-" end
    if row.grid then
        if not GridEntityType[row.grid] then return "no-such-type" end
        local g = Game():GetRoom():GetGridEntity(props.index)
        if not g or g:GetType() ~= GridEntityType[row.grid] then return "gone" end
        return tostring(g.State)
    end
    local e = props.entity and props.entity.Ref
    if not e or not e:Exists() or e:IsDead() then return "gone" end
    return string.format("%.1f", e.HitPoints)
end

on(ModCallbacks.MC_POST_UPDATE, function()
    if not props.trace then return end
    local now = propState()
    if now ~= props.last then props.trace[#props.trace + 1] = now; props.last = now end
end)

local function propClear()
    local room = Game():GetRoom()
    if props.index then room:RemoveGridEntity(props.index, 0, false) end
    if props.entity and props.entity.Ref then props.entity.Ref:Remove() end
    for _, kind in ipairs({ EntityType.ENTITY_PICKUP, EntityType.ENTITY_TEAR }) do
        for _, e in ipairs(Isaac.FindByType(kind)) do e:Remove() end
    end
    props.trace, props.row, props.index, props.entity, props.last = nil, nil, nil, nil, nil
end

local function propArm(plan, id, row, arm)
    plan.act(function(player, ctx)
        give(player, id, arm == "wave" and 1 or 0)
        player:AddHearts(24)
        T().reset()
    end)
    plan.wait(4)
    plan.act(function(player, ctx)
        local room = Game():GetRoom()
        ctx.spot = spotOf(room)
        player.Position, player.Velocity = ctx.spot, Vector.Zero
        local pos = room:GetGridPosition(room:GetGridIndex(ctx.spot + Vector(160, 0)))
        props.row = row
        if row.grid then
            props.index = room:GetGridIndex(pos)
            if GridEntityType[row.grid] then
                local g = Isaac.GridSpawn(GridEntityType[row.grid], row.variant, pos, true)
                local at = room:GetGridEntity(props.index)
                ctx.propSpawn = string.format("want %d spawned %s at %s", GridEntityType[row.grid],
                    g and tostring(g:GetType()) or "nil", at and tostring(at:GetType()) or "nil")
            end
        else
            local e = Isaac.Spawn(row.entity[1], row.entity[2], 0, pos, Vector.Zero, nil)
            props.entity = EntityPtr(e)
        end
    end)
    plan.wait(4)
    plan.act(function(player, ctx)
        props.last = propState()
        props.trace = { props.last }
        if arm == "damagegrid" then
            local room = Game():GetRoom()
            local out = {}
            for _, amount in ipairs({ 1, 1, 1, 10 }) do
                local ok = room:DamageGrid(props.index or -1, amount)
                out[#out + 1] = string.format("%d:%s>%s", amount, tostring(ok), propState())
            end
            ctx.propCalls = table.concat(out, " ")
        end
    end)
    if arm == "damagegrid" then
        plan.wait(4)
    else
        fire(plan, 3)
        plan.wait(6)
    end
    plan.act(function(player, ctx)
        local trace = table.concat(props.trace or {}, ">") .. (ctx.propSpawn and (" [" .. ctx.propSpawn .. "]") or "")
        ctx.propSpawn = nil
        ctx.propResult = ctx.propResult or {}
        ctx.propResult[arm] = arm == "damagegrid" and (ctx.propCalls or "-") .. " | trace " .. trace or trace
        ctx.propCalls = nil
        propClear()
    end)
    plan.wait(4)
end

S.add("WAVE", "props_grid_probe", { conditions = true }, function(plan, id)
    setup(plan, id, 0)
    plan.act(function(player, ctx)
        matrix.active = true
        table.insert(ctx.cleanupFns, function() matrix.active = false; propClear() end)
    end)
    for _, row in ipairs(PROP_GRID_ROWS) do
        propArm(plan, id, row, "plain")
        propArm(plan, id, row, "damagegrid")
        plan.note("PROP", function(_, ctx)
            local r = ctx.propResult or {}
            ctx.propResult = nil
            return string.format("PROP %s || PLAIN %s || DAMAGEGRID %s", row.label, r.plain or "-", r.damagegrid or "-")
        end)
    end
    plan.act(function(player) give(player, id, 1) end)
end)
S.rows[#S.rows].manual = true

S.add("WAVE", "props_probe", { conditions = true }, function(plan, id)
    setup(plan, id, 0)
    plan.act(function(player, ctx)
        matrix.active = true
        table.insert(ctx.cleanupFns, function() matrix.active = false; propClear() end)
    end)
    local rows = {}
    for _, row in ipairs(PROP_ROWS) do rows[#rows + 1] = row end
    for _, row in ipairs(PROP_GRID_ROWS) do rows[#rows + 1] = row end
    for _, row in ipairs(rows) do
        propArm(plan, id, row, "plain")
        if not row.noWave then propArm(plan, id, row, "wave") end
        if row.grid then propArm(plan, id, row, "damagegrid") end
        plan.note("PROP", function(_, ctx)
            local r = ctx.propResult or {}
            ctx.propResult = nil
            return string.format("PROP %s || PLAIN %s || WAVE %s%s", row.label, r.plain or "-", r.wave or "-",
                row.grid and (" || DAMAGEGRID " .. (r.damagegrid or "-")) or "")
        end)
    end
    plan.act(function(player) give(player, id, 1) end)
end)
S.rows[#S.rows].manual = true

-- A measurement (by name only): how hard a plain tear hits poop and TNT at
-- damage 3.5, 10, 30 and 100, beside Room:DamageGrid at 1 to 5, to find what
-- a wave's grid hit should pass.
local SCALE_ROWS = { { label = "poop", grid = "GRID_POOP", variant = 0 },
    { label = "white poop", grid = "GRID_POOP", variant = 6 }, { label = "tnt", grid = "GRID_TNT", variant = 0 } }
S.add("WAVE", "props_scale_probe", { conditions = true }, function(plan, id)
    setup(plan, id, 0)
    plan.act(function(player, ctx)
        matrix.active = true
        table.insert(ctx.cleanupFns, function() matrix.active = false; propClear(); setDamage(player, nil) end)
    end)
    for _, row in ipairs(SCALE_ROWS) do
        for _, damage in ipairs({ 3.5, 10, 30, 100 }) do
            plan.act(function(player) setDamage(player, damage) end)
            propArm(plan, id, row, "plain")
            plan.note("SCALE", function(_, ctx)
                local r = ctx.propResult or {}
                ctx.propResult = nil
                return string.format("SCALE %s tear damage %.1f || %s", row.label, damage, r.plain or "-")
            end)
        end
        plan.act(function(player) setDamage(player, nil) end)
        for amount = 1, 5 do
            plan.act(function(player, ctx)
                local room = Game():GetRoom()
                ctx.spot = spotOf(room)
                local pos = room:GetGridPosition(room:GetGridIndex(ctx.spot + Vector(160, 0)))
                props.row, props.index = row, room:GetGridIndex(pos)
                Isaac.GridSpawn(GridEntityType[row.grid], row.variant, pos, true)
            end)
            plan.wait(4)
            plan.act(function(player, ctx)
                local room, out = Game():GetRoom(), {}
                for _ = 1, 4 do
                    room:DamageGrid(props.index, amount)
                    out[#out + 1] = propState()
                end
                ctx.scaleTrace = table.concat(out, ">")
                propClear()
            end)
            plan.wait(4)
            plan.note("SCALE", function(_, ctx)
                return string.format("SCALE %s DamageGrid %d x4 || %s", row.label, amount, ctx.scaleTrace or "-")
            end)
        end
    end
    plan.act(function(player) give(player, id, 1) end)
end)
S.rows[#S.rows].manual = true

-- A measurement (by name only), without Wave: Technology Zero's own lasers
-- between tears (variant, damage, timeout, length, flags) and what they took
-- off a pinned target on the line, beside the tears' own hits.
local zeroLasers
on(ModCallbacks.MC_POST_LASER_INIT, function(_, laser)
    if not zeroLasers then return end
    zeroLasers[#zeroLasers + 1] = { ref = EntityPtr(laser), variant = laser.Variant, subtype = laser.SubType,
        born = Game():GetFrameCount(), parent = laser.Parent and string.format("%d.%d", laser.Parent.Type,
            laser.Parent.Variant) or "-", spawner = laser.SpawnerEntity and laser.SpawnerEntity.Type or -1 }
end)
S.add("WAVE", "zero_probe", { conditions = true }, function(plan, id)
    setup(plan, id, 0)
    plan.act(function(player, ctx)
        player:AddCollectible(CollectibleType.COLLECTIBLE_TECHNOLOGY_ZERO, 0, false)
        zeroLasers = {}
        table.insert(ctx.cleanupFns, function()
            zeroLasers = nil
            player:RemoveCollectible(CollectibleType.COLLECTIBLE_TECHNOLOGY_ZERO)
        end)
    end)
    plan.wait(3)
    withTargets(plan, { { 200, 0 } })
    plan.act(function(player, ctx)
        hits, fired = {}, {}
        ctx.hits, ctx.fired = hits, fired
        ctx.before = ctx.targets[1].npc.HitPoints
        H.shoot(player, "$tears", ctx, 4)
    end)
    plan.waitUntil(function(player, ctx)
        pinAll(player, ctx)
        for _, l in ipairs(zeroLasers) do
            local e = l.ref.Ref and l.ref.Ref:ToLaser()
            if e and not l.read then
                l.read = true
                l.damage = e.CollisionDamage
                l.timeout = e.Timeout
                local ok, dist = pcall(function() return e:GetMaxDistance() end)
                l.maxDistance = ok and dist or e.MaxDistance
                local okf, flags = pcall(function() return tostring(e.TearFlags) end)
                l.flags = okf and flags or "?"
                l.radius = e.Radius
            end
        end
        return #fired >= 4, #fired .. " tears"
    end, 150, "four tears fired")
    plan.act(function() H.stopShooting() end)
    plan.wait(60)
    plan.note("ZERO", function(player, ctx)
        local bySource = {}
        for _, h in ipairs(ctx.hits) do
            if h.target == ctx.targets[1].hash then
                local b = bySource[h.source] or { n = 0, sum = 0, amounts = {} }
                b.n, b.sum = b.n + 1, b.sum + h.amount
                if #b.amounts < 8 then b.amounts[#b.amounts + 1] = string.format("%.2f/f%d", h.amount, h.flags) end
                bySource[h.source] = b
            end
        end
        local parts = { string.format("player damage %.2f tears fired %d lasers %d", player.Damage, #ctx.fired,
            #zeroLasers) }
        for i, l in ipairs(zeroLasers) do
            if i <= 6 then
                parts[#parts + 1] = string.format("laser v%d.%d dmg %s timeout %s max %s flags %s parent %s",
                    l.variant, l.subtype, tostring(l.damage), tostring(l.timeout), tostring(l.maxDistance),
                    tostring(l.flags), l.parent)
            end
        end
        for source, b in pairs(bySource) do
            parts[#parts + 1] = string.format("hits from %s: %d total %.2f [%s]", source, b.n, b.sum,
                table.concat(b.amounts, " "))
        end
        return "ZERO " .. table.concat(parts, " || ")
    end)
end)
S.rows[#S.rows].manual = true

-- ------------------------------------------------------------------ tear origins
-- A measurement (by name only), without Wave: where each source's tears come
-- from and how they move, to find the rule that tells a tear fired toward
-- somewhere (a fan) from one that bursts, falls or appears in place (a circle).
-- Per tear: the event that showed it (fire = MC_POST_FIRE_TEAR, spawn = first
-- seen in the room), its distance to the player (dP) and to the nearest of the
-- player's familiars (dF), its speed and angle off the aim at that moment (s0,
-- a0), whether the player's weapon triggered in that frame, and one update
-- later (after the maker has set them) height, falling speed and acceleration,
-- speed and angle (h, fs, fa, s1, a1). Grouped by event and by where it came
-- from: P near the player, F near a familiar, X anywhere else.
local ORIGIN_ROWS = {
    { label = "plain" },
    { label = "The Wiz", ct = "COLLECTIBLE_THE_WIZ" }, { label = "20/20", ct = "COLLECTIBLE_20_20" },
    { label = "Mom's Eye", ct = "COLLECTIBLE_MOMS_EYE" }, { label = "Loki's Horns", ct = "COLLECTIBLE_LOKIS_HORNS" },
    { label = "Eye Sore", ct = "COLLECTIBLE_EYE_SORE" }, { label = "Incubus", ct = "COLLECTIBLE_INCUBUS" },
    { label = "Tiny Planet", ct = "COLLECTIBLE_TINY_PLANET" }, { label = "Anti-Gravity", ct = "COLLECTIBLE_ANTI_GRAVITY" },
    { label = "Haemolacria", ct = "COLLECTIBLE_HAEMOLACRIA" }, { label = "Cricket's Body", ct = "COLLECTIBLE_CRICKETS_BODY" },
    { label = "The Parasite", ct = "COLLECTIBLE_PARASITE" },
    { label = "Rose of the Rainmaker", mod = "RAINMAKERS_ROSE" },
    { label = "Aquarius EX", name = "Aquarius EX" }, { label = "Strawberry Milk", name = "Strawberry Milk" },
    { label = "Copernicus", name = "Copernicus" }, { label = "Ptolemaeus", name = "Ptolemaeus" },
    { label = "Heart Bloom", name = "Heart Bloom" }, { label = "Skeleton Guppy", name = "Skeleton Guppy", flies = true },
}
local origin

local function nearestFamiliar(player, pos)
    local best
    local own = GetPtrHash(player)
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_FAMILIAR)) do
        local f = e:ToFamiliar()
        if f and f.Player and GetPtrHash(f.Player) == own then
            local d = e.Position:Distance(pos)
            if not best or d < best then best = d end
        end
    end
    return best
end

local function aimAngle(player, v)
    local aim = player:GetAimDirection()
    local s, a = v:Length(), aim:Length()
    if s < 0.01 or a < 0.01 then return nil end
    return math.deg(math.acos(math.max(-1, math.min(1, (v.X * aim.X + v.Y * aim.Y) / (s * a)))))
end

local function recordTear(tear, event)
    local player = origin.player
    local spawner = tear.SpawnerEntity
    local rec = { event = event, frame = Game():GetFrameCount(), dP = tear.Position:Distance(player.Position),
        dF = nearestFamiliar(player, tear.Position), s0 = tear.Velocity:Length(), a0 = aimAngle(player, tear.Velocity),
        sp = spawner and (spawner.Type .. "." .. spawner.Variant) or "-" }
    origin.recs[GetPtrHash(tear)] = rec
    return rec
end

ConchBlessing:AddCallback(ModCallbacks.MC_POST_FIRE_TEAR, function(_, tear)
    if origin and tear then recordTear(tear, "fire") end
end)
if ModCallbacks.MC_POST_TRIGGER_WEAPON_FIRED then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_TRIGGER_WEAPON_FIRED, function(_, _, _, owner)
        if origin and owner and GetPtrHash(owner) == GetPtrHash(origin.player) then
            origin.triggerFrames[Game():GetFrameCount()] = true
            origin.triggers = origin.triggers + 1
        end
    end)
end

local function originCensus()
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do
        local tear = e:ToTear()
        local hash = GetPtrHash(e)
        local rec = origin.recs[hash]
        if not rec and not origin.old[hash] then rec = recordTear(tear, "spawn") end
        if rec and not rec.late then
            rec.late = true
            rec.h, rec.fs, rec.fa = tear.Height, tear.FallingSpeed, tear.FallingAcceleration
            rec.s1, rec.a1 = tear.Velocity:Length(), aimAngle(origin.player, tear.Velocity)
        end
    end
end

local function span(list)
    if #list == 0 then return "-" end
    local lo, hi = math.huge, -math.huge
    for _, v in ipairs(list) do lo, hi = math.min(lo, v), math.max(hi, v) end
    return string.format("%.1f~%.1f", lo, hi)
end

local function originSummary()
    local groups, order = {}, {}
    for _, rec in pairs(origin.recs) do
        local near = rec.dP <= 30 and "P" or ((rec.dF and rec.dF <= 30) and "F" or "X")
        local key = rec.event .. "/" .. near
        local g = groups[key]
        if not g then
            g = { n = 0, trig = 0, sp = {}, dP = {}, dF = {}, s0 = {}, a0 = {}, h = {}, fs = {}, fa = {}, s1 = {}, a1 = {} }
            groups[key], order[#order + 1] = g, key
        end
        g.n = g.n + 1
        if origin.triggerFrames[rec.frame] then g.trig = g.trig + 1 end
        g.sp[rec.sp] = (g.sp[rec.sp] or 0) + 1
        for _, f in ipairs({ "dP", "dF", "s0", "a0", "h", "fs", "fa", "s1", "a1" }) do
            if rec[f] then g[f][#g[f] + 1] = rec[f] end
        end
    end
    table.sort(order)
    local parts = {}
    for _, key in ipairs(order) do
        local g = groups[key]
        parts[#parts + 1] = string.format("%s n%d trig%d sp %s dP %s dF %s s0 %s a0 %s | h %s fs %s fa %s s1 %s a1 %s",
            key, g.n, g.trig, counted(g.sp), span(g.dP), span(g.dF), span(g.s0), span(g.a0),
            span(g.h), span(g.fs), span(g.fa), span(g.s1), span(g.a1))
    end
    return string.format("triggers %d || %s", origin.triggers, #parts > 0 and table.concat(parts, " || ") or "no tears")
end

S.add("WAVE", "tear_origins", { conditions = true }, function(plan, id)
    setup(plan, id, 1)
    plan.act(function(player, ctx)
        matrix.active = true
        table.insert(ctx.cleanupFns, function()
            matrix.active = false
            origin = nil
            setLuck(player, nil)
        end)
        give(player, id, 0)
        player:AddHearts(24)
        setLuck(player, 100)
    end)
    for _, row in ipairs(ORIGIN_ROWS) do
        plan.act(function(player, ctx)
            local item = 0
            if row.ct then item = CollectibleType[row.ct] or 0
            elseif row.mod then
                local d = ConchBlessing.ItemData[row.mod]
                item = d and d.id or 0
            elseif row.name then item = Isaac.GetItemIdByName(row.name) end
            ctx.originItem = (item and item > 0) and item or nil
            ctx.originSkip = (row.ct or row.mod or row.name) and not ctx.originItem
            if ctx.originItem then player:AddCollectible(ctx.originItem, 0, false) end
        end)
        plan.wait(10)
        withTargets(plan, { { 140, 0 }, { 230, -80 }, { 230, 80 } })
        plan.act(function(player, ctx)
            origin = { player = player, recs = {}, old = {}, triggerFrames = {}, triggers = 0 }
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do origin.old[GetPtrHash(e)] = true end
            local room = Game():GetRoom()
            ctx.wasClear = room:IsClear()
            room:SetClear(false)
            if row.flies then player:AddBlueFlies(4, player.Position, nil) end
            H.shoot(player, "$tears", ctx)
            ctx.originT = 0
        end)
        plan.waitUntil(function(player, ctx)
            pinAll(player, ctx)
            originCensus()
            ctx.originT = ctx.originT + 1
            return ctx.originT >= 150, ctx.originT .. " updates"
        end, 160, "five seconds of shooting")
        plan.act(function() H.stopShooting() end)
        plan.waitUntil(function(player, ctx)
            pinAll(player, ctx)
            originCensus()
            ctx.originT = ctx.originT + 1
            return ctx.originT >= 200, ctx.originT .. " updates"
        end, 60, "late tears")
        plan.note("ORIGIN", function(_, ctx)
            if ctx.originSkip then return "ORIGIN " .. row.label .. " || SKIP the item does not exist" end
            return "ORIGIN " .. row.label .. " || " .. originSummary()
        end)
        plan.act(function(player, ctx)
            origin = nil
            for _, t in ipairs(ctx.targets or {}) do if t.npc:Exists() then t.npc:Remove() end end
            ctx.targets = nil
            for _, tear in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do tear:Remove() end
            for _, fly in ipairs(Isaac.FindByType(EntityType.ENTITY_FAMILIAR, FamiliarVariant.BLUE_FLY)) do fly:Remove() end
            if ctx.originItem then
                while player:GetCollectibleNum(ctx.originItem) > 0 do player:RemoveCollectible(ctx.originItem) end
            end
            Game():GetRoom():SetClear(ctx.wasClear)
        end)
        plan.wait(8)
    end
end)
S.rows[#S.rows].manual = true

-- Every selectable character with Wave, each from a fresh run of its own:
-- the character's own attack, without Wave and with it.
local WAVE_CHARACTERS = {
    { "isaac", 0 }, { "magdalene", 1 }, { "cain", 2 }, { "judas", 3 }, { "blue_baby", 4 }, { "eve", 5 },
    { "samson", 6 }, { "azazel", 7 }, { "lazarus", 8 }, { "eden", 9 }, { "the_lost", 10 }, { "lilith", 13 },
    { "keeper", 14 }, { "apollyon", 15 }, { "the_forgotten", 16 }, { "bethany", 18 }, { "jacob_esau", 19 },
    { "t_isaac", 21 }, { "t_magdalene", 22 }, { "t_cain", 23 }, { "t_judas", 24 }, { "t_blue_baby", 25 },
    { "t_eve", 26 }, { "t_samson", 27 }, { "t_azazel", 28 }, { "t_lazarus", 29 }, { "t_eden", 30 },
    { "t_the_lost", 31 }, { "t_lilith", 32 }, { "t_keeper", 33 }, { "t_apollyon", 34 }, { "t_the_forgotten", 35 },
    { "t_bethany", 36 }, { "t_jacob", 37 },
}
C.characterCommands = {}
for _, character in ipairs(WAVE_CHARACTERS) do
    local name = "character_" .. character[1]
    local command = "cb test wave " .. name
    local function build(plan)
        plan.section("WAVE / " .. name)
        plan.waitUntil(function(player)
            return player:Exists() and ConchBlessing.SaveManager.GetRunSave(player) ~= nil
        end, 60, "player and run save ready")
        local id = ConchBlessing.ItemData.WAVE.id
        setup(plan, id, 0)
        plan.act(function(player, ctx)
            matrix.active = true
            table.insert(ctx.cleanupFns, function() matrix.active = false end)
            ctx.matrixRow, ctx.attackItem = { label = name }, nil
        end)
        local row = {}
        attackArm(plan, id, row, "plain")
        plan.act(function(player) give(player, id, 1) end)
        plan.wait(4)
        attackArm(plan, id, row, "wave")
        plan.note("ATTACK", function(_, ctx)
            local r = ctx.matrixRow
            return string.format("ATTACK %s || PLAIN %s || WAVE %s", r.label, r.plain, r.wave)
        end)
    end
    S.rows[#S.rows + 1] = { key = "WAVE", name = name, command = command, groups = { waveCharacters = true },
        build = build, manual = true }
    require("scripts.dev.test_bench").register({ command = command, tag = "ItemTest:WAVE",
        duration = "a fresh run as one character", restartCommand = "restart " .. character[2],
        finalRestartCommand = "restart 0", resetReason = "every character needs its own fresh run",
        cleanup = H.cleanup, build = build })
    C.characterCommands[#C.characterCommands + 1] = command
end


-- The EID synergy lines and the case that checks each in game.
for command, names in pairs({
    ["cb test wave weapons"] = { "brimstone", "technology", "tech_x" },
    ["cb test wave tear_weapons"] = { "ludovico_technique", "monstros_lung" },
    ["cb test wave diffraction"] = { "spoon_bender" },
    ["cb test wave bounce"] = { "rubber_cement" },
    ["cb test wave tear_shapes"] = { "tiny_planet", "tractor_beam", "continuum", "my_reflection", "lost_contact",
        "technology_zero" },
}) do
    S.coverage.WAVE = S.coverage.WAVE or {}
    for _, name in ipairs(names) do S.coverage.WAVE[name] = command end
end

return C
