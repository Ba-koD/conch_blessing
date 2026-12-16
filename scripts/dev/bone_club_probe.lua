local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- cb test bone_club: a measurement for Mjolnir (docs/items/mjolnir.md), not a
-- check of this mod. Isaac gets the Forgotten's bone club through REPENTOGON's
-- EnableWeaponType and the probe records, as DIAG lines:
--   1. the weapon's charge while fire is held, and a full throw's flight until
--      the club comes back by itself;
--   2. whether letting go before a full charge throws, and how far;
--   3. whether SetKnifeDistance/SetKnifeVelocity hold a thrown club in place,
--      and what a fire press does meanwhile;
--   4. whether EntityKnife:Shoot(charge, range) throws the held club as far
--      as asked;
--   5. what happens when the thrown club is removed: a new club in hand, and
--      whether it swings;
--   6. whether a pinned club stays at its spot in the room while Isaac walks,
--      first with the distance alone, then also turning it (Rotation) toward
--      the spot every update;
--   7. ways to call a club back while it is still flying out: Reset() and a
--      negative SetKnifeVelocity.
local TestBench = require("scripts.dev.test_bench")
local H = require("scripts.dev.item_test_support")

local RIGHT = ButtonAction.ACTION_SHOOTRIGHT
local BONE_CLUB = 1
local HITBOX = KnifeSubType and KnifeSubType.CLUB_HITBOX or 4

-- The probe owns one player while it runs: { hash, bone = weapon on, hold = held action }.
local probe = {}

ConchBlessing:AddCallback(ModCallbacks.MC_EVALUATE_CACHE, function(_, player, flag)
    if not probe.bone or not CacheFlag.CACHE_WEAPON or flag ~= CacheFlag.CACHE_WEAPON then return end
    if GetPtrHash(player) ~= probe.hash or type(player.EnableWeaponType) ~= "function" then return end
    player:EnableWeaponType(WeaponType.WEAPON_TEARS, false)
    player:EnableWeaponType(WeaponType.WEAPON_BONE, true)
end)

ConchBlessing:AddCallback(ModCallbacks.MC_INPUT_ACTION, function(_, entity, hook, action)
    if not probe.hold or action ~= probe.hold or not entity or GetPtrHash(entity) ~= probe.hash then return end
    if hook == InputHook.GET_ACTION_VALUE then return 1 end
    return true
end)

local function num(v)
    if type(v) ~= "number" then return tostring(v) end
    return string.format("%.1f", v)
end

local function call(obj, name, ...)
    if not obj or type(obj[name]) ~= "function" then return "n/a" end
    local ok, value = pcall(obj[name], obj, ...)
    return ok and value or ("err:" .. tostring(value))
end

local function weapon(player)
    if type(player.GetWeapon) ~= "function" then return nil end
    local ok, w = pcall(player.GetWeapon, player, 1)
    return ok and w or nil
end

local function owned(knife, player)
    local hash = GetPtrHash(player)
    return (knife.Parent and GetPtrHash(knife.Parent) == hash) or (knife.SpawnerEntity and GetPtrHash(knife.SpawnerEntity) == hash)
end

-- The player's bone clubs (not the swing hitboxes).
local function clubs(player)
    local rows = {}
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE, BONE_CLUB)) do
        local knife = e:ToKnife()
        if knife and knife.SubType ~= HITBOX and owned(knife, player) then rows[#rows + 1] = knife end
    end
    return rows
end

local function hitboxes(player)
    local n = 0
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE, BONE_CLUB, HITBOX)) do
        if owned(e:ToKnife(), player) then n = n + 1 end
    end
    return n
end

local function flying(player)
    for _, knife in ipairs(clubs(player)) do if knife:IsFlying() then return knife end end
    return nil
end

local function describe(knife, player)
    if not knife then return "none" end
    return string.format("seed=%d fly=%s dist=%s max=%s vel=%s charge=%s swing=%s rot=%s dx=%s dy=%s",
        knife.InitSeed % 100000, tostring(knife:IsFlying()), num(knife:GetKnifeDistance()), num(knife.MaxDistance),
        num(call(knife, "GetKnifeVelocity")), num(knife.Charge), tostring(call(knife, "GetIsSwinging")),
        num(knife.Rotation), num(knife.Position.X - player.Position.X), num(knife.Position.Y - player.Position.Y))
end

local function weaponLine(player)
    local w = weapon(player)
    if not w then return "no Weapon object" end
    return string.format("type=%s charge=%s/%s fireDelay=%s/%s", tostring(call(w, "GetWeaponType")),
        num(call(w, "GetCharge")), num(call(w, "GetMaxCharge")), num(call(w, "GetFireDelay")), num(call(w, "GetMaxFireDelay")))
end

local function place(player)
    local room = Game():GetRoom()
    local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
    player.Position = Vector(tl.X + 60, (tl.Y + br.Y) / 2)
    player.Velocity = Vector.Zero
end

-- Wait until no club is in the air, then a few quiet updates. A club still out
-- after 200 updates is called back with Reset() so the next section can run,
-- and that is logged.
local function idle(plan)
    plan.act(function(_, ctx) probe.hold = nil; ctx.quiet, ctx.idleT, ctx.forced = 0, 0, nil end)
    plan.waitUntil(function(player, ctx)
        player.Velocity = Vector.Zero
        ctx.idleT = ctx.idleT + 1
        local knife = flying(player)
        if knife and ctx.idleT == 200 then ctx.forced = describe(knife, player); call(knife, "Reset") end
        if knife then ctx.quiet = 0 else ctx.quiet = ctx.quiet + 1 end
        return ctx.quiet >= 12 or ctx.idleT >= 260, "a club is still flying"
    end, 261, "the club is back in hand")
    plan.note("back in hand", function(player, ctx)
        return (ctx.forced and ("still flying after 200 updates, Reset() called: " .. ctx.forced) or "came back by itself")
            .. "; clubs " .. #clubs(player) .. ", flying " .. tostring(flying(player) ~= nil)
    end)
end

-- Watch a thrown club for `limit` updates: when it took off, its farthest
-- distance and when it came back; a sample every 3 updates.
local function watchFlight(plan, label, limit)
    plan.act(function(_, ctx) ctx.t, ctx.flewAt, ctx.backAt, ctx.peak, ctx.track = 0, nil, nil, 0, {} end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        local knife = flying(player)
        if knife then
            ctx.flewAt = ctx.flewAt or ctx.t
            ctx.peak = math.max(ctx.peak, knife:GetKnifeDistance())
            ctx.maxAt = knife.MaxDistance
        elseif ctx.flewAt and not ctx.backAt then
            ctx.backAt = ctx.t
        end
        if ctx.t % 3 == 0 then
            ctx.track[#ctx.track + 1] = ctx.t .. ":" .. (knife and (num(knife:GetKnifeDistance()) .. "/" .. num(call(knife, "GetKnifeVelocity"))) or "held")
        end
        return ctx.backAt ~= nil or ctx.t >= limit
    end, limit + 1, label)
end

local function flightNote(plan, label)
    plan.note(label, function(_, ctx)
        return string.format("took off at update %s, farthest %s (MaxDistance %s), back in hand at %s | %s",
            tostring(ctx.flewAt), num(ctx.peak), num(ctx.maxAt), tostring(ctx.backAt), table.concat(ctx.track, " "))
    end)
end

local function holdFor(plan, updates)
    plan.act(function(player, ctx) place(player); ctx.held = 0; probe.hold = RIGHT end)
    plan.waitUntil(function(player, ctx)
        player.Velocity = Vector.Zero
        ctx.held = ctx.held + 1
        return ctx.held >= updates(ctx)
    end, 400, "fire held")
    plan.act(function() probe.hold = nil end)
end

local function cleanup(ctx)
    local player = Isaac.GetPlayer(0)
    probe.hold, probe.bone = nil, nil
    if player and probe.hash == GetPtrHash(player) then
        player:AddCacheFlags(CacheFlag.CACHE_WEAPON)
        player:EvaluateItems()
    end
    probe.hash = nil
    H.cleanup(ctx)
end

TestBench.register({
    command = "cb test bone_club", tag = "BoneClub", restartCommand = "restart 0",
    duration = "about 40 seconds (a measurement)", cleanup = cleanup,
    build = function(plan)
        plan.section("bone_club / setup")
        plan.require("REPENTOGON weapon API present", function(player)
            local ok = CacheFlag.CACHE_WEAPON and WeaponType and WeaponType.WEAPON_BONE
                and type(player.EnableWeaponType) == "function" and type(player.GetWeapon) == "function"
            return ok and true or nil, "CACHE_WEAPON, WEAPON_BONE, EnableWeaponType and GetWeapon required"
        end)
        plan.act(function(player)
            for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
            probe.hash, probe.bone = GetPtrHash(player), true
            player:AddCacheFlags(CacheFlag.CACHE_WEAPON)
            player:EvaluateItems()
            place(player)
        end)
        plan.wait(15)
        plan.note("weapon after EnableWeaponType(WEAPON_BONE)", function(player) return weaponLine(player) end)
        plan.require("a bone club is in hand", function(player)
            local list = clubs(player)
            return #list > 0 or nil, #list .. " clubs; " .. describe(list[1], player)
        end)
        plan.note("club in hand", function(player)
            local knife = clubs(player)[1]
            return describe(knife, player) .. " subtype=" .. tostring(knife and knife.SubType) .. " | API: SetKnifeDistance="
                .. type(knife and knife.SetKnifeDistance) .. " SetKnifeVelocity=" .. type(knife and knife.SetKnifeVelocity)
                .. " Shoot=" .. type(knife and knife.Shoot) .. " Reset=" .. type(knife and knife.Reset)
        end)

        -- 1. charge curve and a full throw
        plan.section("bone_club / 1. charge while held, then a full throw")
        plan.act(function(player, ctx) place(player); ctx.t, ctx.charges, ctx.fullAt = 0, {}, nil; probe.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            local w = weapon(player)
            local c, m = call(w, "GetCharge"), call(w, "GetMaxCharge")
            if ctx.t % 3 == 0 then
                ctx.charges[#ctx.charges + 1] = string.format("%d:%s/%s%s", ctx.t, num(c), num(m), hitboxes(player) > 0 and "S" or "")
            end
            if not ctx.fullAt and type(c) == "number" and type(m) == "number" and m > 0 and c >= m then ctx.fullAt = ctx.t end
            return ctx.t >= 75
        end, 76, "fire held 75 updates")
        plan.note("charge while held (update:charge/max, S = swing hitbox out)", function(_, ctx)
            return "full at update " .. tostring(ctx.fullAt) .. " | " .. table.concat(ctx.charges, " ")
        end)
        plan.act(function() probe.hold = nil end)
        watchFlight(plan, "the fully charged throw comes back by itself (or 6 s)", 180)
        flightNote(plan, "full throw")
        idle(plan)

        -- 2. letting go early
        for _, share in ipairs({ 0.25, 0.5, 0.75, 0.95 }) do
            plan.section(string.format("bone_club / 2. let go at %d%% of the full charge", share * 100))
            holdFor(plan, function(ctx) return math.max(1, math.floor((ctx.fullAt or 40) * share + 0.5)) end)
            watchFlight(plan, "a throw after an early release (or 2 s)", 60)
            flightNote(plan, string.format("released at %d%%", share * 100))
            idle(plan)
        end

        -- 3. holding the thrown club in place
        plan.section("bone_club / 3. pin a thrown club with SetKnifeDistance/SetKnifeVelocity")
        holdFor(plan, function(ctx) return (ctx.fullAt or 40) + 5 end)
        plan.act(function(_, ctx) ctx.t, ctx.last, ctx.pinned = 0, -1, nil end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            local knife = flying(player)
            if not knife then return ctx.t >= 60, "no club in the air" end
            local d = knife:GetKnifeDistance()
            if d <= ctx.last and d > 20 then ctx.pinned = EntityPtr(knife); ctx.pinDist = d; return true end
            ctx.last = d
            return false
        end, 60, "the thrown club reaches its farthest point")
        plan.require("a flying club to pin", function(_, ctx)
            return ctx.pinned ~= nil or nil, ctx.pinned and ("pinned at " .. num(ctx.pinDist)) or "no flying club found"
        end)
        plan.act(function(_, ctx) ctx.t, ctx.pinTrack, ctx.pinSwing = 0, {}, nil end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            local knife = ctx.pinned and ctx.pinned.Ref and ctx.pinned.Ref:ToKnife()
            if knife and knife:Exists() then
                call(knife, "SetKnifeDistance", ctx.pinDist)
                call(knife, "SetKnifeVelocity", 0)
            end
            -- a fire tap in the middle: does anything swing while the club is pinned?
            if ctx.t == 45 then probe.hold = RIGHT elseif ctx.t == 47 then probe.hold = nil end
            if ctx.t >= 45 and ctx.t <= 60 and hitboxes(player) > 0 then ctx.pinSwing = ctx.t end
            if ctx.t % 10 == 0 then ctx.pinTrack[#ctx.pinTrack + 1] = ctx.t .. ":" .. describe(knife, player) end
            return ctx.t >= 90
        end, 91, "pinned for 3 s")
        plan.note("pinned club every 10 updates", function(_, ctx)
            return "pinned at distance " .. num(ctx.pinDist) .. " | " .. table.concat(ctx.pinTrack, " | ")
        end)
        plan.note("fire tap while pinned", function(player, ctx)
            return "swing hitbox seen at update " .. tostring(ctx.pinSwing) .. "; clubs now " .. #clubs(player) .. "; " .. weaponLine(player)
        end)
        plan.check("the club stayed in the air, near the pinned distance, for 3 s", function(player, ctx)
            local knife = ctx.pinned and ctx.pinned.Ref and ctx.pinned.Ref:ToKnife()
            if not knife or not knife:Exists() then return false, "the pinned club is gone" end
            local d = knife:GetKnifeDistance()
            return knife:IsFlying() and math.abs(d - ctx.pinDist) <= 4, describe(knife, player)
        end)
        watchFlight(plan, "after the pin stops, the club comes back (or 4 s)", 120)
        flightNote(plan, "after unpinning")
        idle(plan)

        -- 4. throwing by call
        for _, row in ipairs({ { 0.5, 100 }, { 1, 300 }, { 1, 60 } }) do
            plan.section(string.format("bone_club / 4. club:Shoot(%s, %s)", row[1], row[2]))
            plan.act(function(player, ctx)
                place(player)
                local knife = clubs(player)[1]
                ctx.shot = knife and call(knife, "Shoot", row[1], row[2]) or "no club"
            end)
            watchFlight(plan, "a throw from Shoot (or 3 s)", 90)
            flightNote(plan, string.format("Shoot(%s, %s)", row[1], row[2]))
            plan.note("Shoot result", function(_, ctx) return tostring(ctx.shot) end)
            idle(plan)
        end

        -- 5. removing the thrown club
        plan.section("bone_club / 5. remove the thrown club mid-flight")
        holdFor(plan, function(ctx) return (ctx.fullAt or 40) + 5 end)
        plan.waitUntil(function(player)
            local knife = flying(player)
            return knife ~= nil and knife:GetKnifeDistance() > 40
        end, 40, "the thrown club is 40 out")
        plan.act(function(player, ctx)
            local knife = flying(player)
            ctx.removedSeed = knife and knife.InitSeed
            if knife then knife:Remove() end
            ctx.t, ctx.afterTrack, ctx.afterSwing = 0, {}, nil
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            if ctx.t == 20 then probe.hold = RIGHT elseif ctx.t == 22 then probe.hold = nil end
            if ctx.t >= 20 and hitboxes(player) > 0 then ctx.afterSwing = ctx.afterSwing or ctx.t end
            if ctx.t % 4 == 0 then
                local list, rows = clubs(player), {}
                for _, k in ipairs(list) do rows[#rows + 1] = describe(k, player) end
                ctx.afterTrack[#ctx.afterTrack + 1] = ctx.t .. ":" .. #list .. "[" .. table.concat(rows, ";") .. "]"
            end
            return ctx.t >= 40
        end, 41, "40 updates after the removal")
        plan.note("clubs after the removal (update:count[clubs])", function(_, ctx)
            return "removed seed " .. tostring(ctx.removedSeed and ctx.removedSeed % 100000) .. " | " .. table.concat(ctx.afterTrack, " ")
        end)
        plan.note("fire tap 20 updates after the removal", function(player, ctx)
            return "swing hitbox at update " .. tostring(ctx.afterSwing) .. "; " .. weaponLine(player)
        end)
        idle(plan)

        -- 6. a pinned club while Isaac walks
        for _, turn in ipairs({ false, true }) do
            local label = turn and "distance and Rotation toward the spot" or "distance only"
            plan.section("bone_club / 6. Isaac walks while the club is pinned (" .. label .. ")")
            holdFor(plan, function(ctx) return (ctx.fullAt or 40) + 5 end)
            plan.act(function(_, ctx) ctx.t, ctx.last, ctx.pinned = 0, -1, nil end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                player.Velocity = Vector.Zero
                local knife = flying(player)
                if not knife then return ctx.t >= 60, "no club in the air" end
                local d = knife:GetKnifeDistance()
                if d <= ctx.last and d > 20 then
                    ctx.pinned, ctx.pinDist = EntityPtr(knife), d
                    ctx.spot = Vector(knife.Position.X, knife.Position.Y)
                    ctx.start = Vector(player.Position.X, player.Position.Y)
                    return true
                end
                ctx.last = d
                return false
            end, 60, "the thrown club reaches its farthest point")
            plan.require("a flying club to pin", function(_, ctx)
                return ctx.pinned ~= nil or nil, ctx.spot and string.format("spot %s,%s", num(ctx.spot.X), num(ctx.spot.Y)) or "none"
            end)
            plan.act(function(_, ctx) ctx.t, ctx.walkTrack, ctx.worst = 0, {}, 0 end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                -- Isaac walks 3 a step down and then right, 40 updates in all
                local k = math.min(ctx.t, 40)
                player.Position = ctx.start + Vector(k > 20 and (k - 20) * 3 or 0, math.min(k, 20) * 3)
                player.Velocity = Vector.Zero
                local knife = ctx.pinned and ctx.pinned.Ref and ctx.pinned.Ref:ToKnife()
                if knife and knife:Exists() then
                    local to = ctx.spot - player.Position
                    if turn then
                        knife.Rotation = math.deg(math.atan(to.Y, to.X))
                        call(knife, "SetKnifeDistance", to:Length())
                    else
                        call(knife, "SetKnifeDistance", ctx.pinDist)
                    end
                    call(knife, "SetKnifeVelocity", 0)
                    if ctx.t > 2 then ctx.worst = math.max(ctx.worst, knife.Position:Distance(ctx.spot)) end
                    if ctx.t % 5 == 0 then
                        ctx.walkTrack[#ctx.walkTrack + 1] = string.format("%d: off %s rot %s fly %s", ctx.t,
                            num(knife.Position:Distance(ctx.spot)), num(knife.Rotation), tostring(knife:IsFlying()))
                    end
                end
                return ctx.t >= 50
            end, 51, "Isaac walked with the club pinned")
            plan.note("pinned club while walking (" .. label .. ")", function(_, ctx)
                return "farthest from its spot " .. num(ctx.worst) .. " | " .. table.concat(ctx.walkTrack, " | ")
            end)
            plan.act(function(player, ctx) ctx.pinned = nil; place(player) end)
            idle(plan)
        end

        -- 7. calling a club back while it is still flying out
        for _, way in ipairs({ "Reset()", "SetKnifeVelocity(-20)" }) do
            plan.section("bone_club / 7. call back mid-flight with " .. way)
            holdFor(plan, function(ctx) return (ctx.fullAt or 40) + 5 end)
            plan.waitUntil(function(player)
                local knife = flying(player)
                return knife ~= nil and knife:GetKnifeDistance() > 80
            end, 40, "the thrown club is 80 out")
            plan.act(function(player, ctx)
                local knife = flying(player)
                ctx.calledAt = knife and knife:GetKnifeDistance()
                if knife then
                    if way == "Reset()" then ctx.callResult = call(knife, "Reset")
                    else ctx.callResult = call(knife, "SetKnifeVelocity", -20) end
                end
            end)
            watchFlight(plan, "after the call (or 2 s)", 60)
            flightNote(plan, way .. " at distance")
            plan.note(way .. " called at distance", function(_, ctx) return num(ctx.calledAt) .. " result " .. tostring(ctx.callResult) end)
            idle(plan)
        end
    end,
})

return {}
