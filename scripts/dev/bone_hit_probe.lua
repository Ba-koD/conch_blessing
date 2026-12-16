local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- cb test bone_club hit | cb test bone_club forgotten: a measurement for
-- Mjolnir (docs/items/mjolnir.md), not a check of this mod. What a bone club hit
-- does, on Isaac given the club through REPENTOGON's EnableWeaponType (`hit`) and
-- on the real Forgotten (`forgotten`, the vanilla control). DIAG lines record:
--   1. a swing at the air: how far the player moves after it (the control);
--   2. swings into an enemy held next to the player: the damage each hit deals
--      against the player's Damage stat, and how far the player is pushed;
--   3. a full throw through an enemy: the damage of each hit going out and back;
--   4. the swing's reach: an enemy 50, 65 and 80 away, with the club and its
--      hitbox at their own scale and with EntityKnife.Scale 2 (and SpriteScale);
--   5. (Isaac) multishot: how many clubs the player owns with The Inner Eye.
-- Every hit records its Source and REPENTOGON's extra source entity.
local TestBench = require("scripts.dev.test_bench")
local H = require("scripts.dev.item_test_support")

local RIGHT = ButtonAction.ACTION_SHOOTRIGHT

-- The probe owns one player while it runs: { hash, bone = give Isaac the club,
-- hold = held action, target = GetPtrHash of the enemy, hits = recorded hits }.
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

local function label(ref)
    local e = ref and ref.Entity
    return e and (e.Type .. "." .. e.Variant .. "." .. e.SubType) or ("type " .. tostring(ref and ref.Type))
end

ConchBlessing:AddCallback(ModCallbacks.MC_ENTITY_TAKE_DMG, function(_, entity, amount, flags, source, _, extra)
    if not probe.hits or GetPtrHash(entity) ~= probe.target then return end
    probe.hits[#probe.hits + 1] = string.format("%.2f from %s extra %s flags=%d", amount, label(source),
        extra ~= nil and label(extra) or "nil", flags)
end)

local function num(v) return type(v) == "number" and string.format("%.1f", v) or tostring(v) end

local function place(player)
    local room = Game():GetRoom()
    local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
    player.Position = Vector(tl.X + 80, (tl.Y + br.Y) / 2)
    player.Velocity = Vector.Zero
end

local function holdTarget(player, ctx, distance)
    local npc = ctx.npc and ctx.npc.Ref
    if not npc or not npc:Exists() then return end
    npc.Position = player.Position + Vector(distance, 0)
    npc.Velocity = Vector.Zero
end

-- Press fire for `press` updates, then watch `watch` updates without touching
-- the player: the farthest the player got from where the press started.
local function swing(plan, label, distance, press, watch)
    plan.act(function(player, ctx)
        place(player)
        ctx.t, ctx.start, ctx.far, ctx.track = 0, Vector(player.Position.X, player.Position.Y), 0, {}
        probe.hits = {}
        probe.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        if ctx.t > press then probe.hold = nil end
        if distance then holdTarget(player, ctx, distance) end
        if ctx.scale ~= nil then
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE, 1)) do
                local k = e:ToKnife()
                local s = ctx.scale and 2 or 1
                pcall(function() k.Scale = s end)
                if k.SubType ~= 4 then k.SpriteScale = Vector(s, s) end
                if ctx.t == press + 1 then
                    ctx.track[#ctx.track + 1] = string.format("[knife %d.%d Scale=%s Size=%.1f]", k.Variant, k.SubType,
                        tostring(select(2, pcall(function() return k.Scale end))), k.Size)
                end
            end
        end
        local off = player.Position - ctx.start
        ctx.far = math.max(ctx.far, off:Length())
        if ctx.t % 3 == 0 then
            ctx.track[#ctx.track + 1] = string.format("%d:%s,%s v%s", ctx.t, num(off.X), num(off.Y), num(player.Velocity:Length()))
        end
        return ctx.t >= press + watch
    end, press + watch + 1, label)
    plan.note(label, function(player, ctx)
        return string.format("Damage stat %.2f; hits [%s]; player moved at most %s | %s", player.Damage,
            table.concat(probe.hits, "; "), num(ctx.far), table.concat(ctx.track, " "))
    end)
    plan.act(function() probe.hits = nil end)
end

local function build(forgotten)
    return function(plan)
        plan.section("bone_club hit / setup")
        if not forgotten then
            plan.require("REPENTOGON weapon API present", function(player)
                local ok = CacheFlag.CACHE_WEAPON and WeaponType and WeaponType.WEAPON_BONE and type(player.EnableWeaponType) == "function"
                return ok and true or nil, "CACHE_WEAPON, WEAPON_BONE and EnableWeaponType required"
            end)
        end
        plan.act(function(player)
            for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
            probe.hash, probe.bone = GetPtrHash(player), not forgotten
            player:AddCacheFlags(CacheFlag.CACHE_WEAPON)
            player:EvaluateItems()
            place(player)
        end)
        plan.wait(15)
        plan.note("player", function(player)
            return string.format("type %d, Damage %.2f, MaxFireDelay %.1f", player:GetPlayerType(), player.Damage, player.MaxFireDelay)
        end)

        plan.section("bone_club hit / 1. a swing at the air")
        swing(plan, "swing at the air", nil, 2, 25)

        plan.section("bone_club hit / 2. swings into an enemy next to the player")
        plan.act(function(player, ctx)
            local npc = H.target(player, true)
            ctx.npc = EntityPtr(npc)
            probe.target = GetPtrHash(npc)
            holdTarget(player, ctx, 36)
        end)
        plan.waitUntil(function(player, ctx)
            holdTarget(player, ctx, 36)
            return H.targetReady(ctx.npc and ctx.npc.Ref and ctx.npc.Ref:ToNPC())
        end, 60, "the enemy is ready")
        for i = 1, 3 do
            swing(plan, "swing " .. i .. " into the enemy 36 away", 36, 2, 25)
        end

        plan.section("bone_club hit / 3. a full throw through the enemy")
        plan.act(function(player, ctx)
            place(player)
            ctx.t = 0
            probe.hits = {}
            probe.hold = RIGHT
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            holdTarget(player, ctx, 120)
            if ctx.t == 90 then probe.hold = nil end
            return ctx.t >= 150
        end, 151, "charged, thrown and back")
        plan.note("full throw through the enemy 120 away", function(player)
            return string.format("Damage stat %.2f; hits [%s]", player.Damage, table.concat(probe.hits, "; "))
        end)
        plan.act(function() probe.hits = nil end)

        plan.section("bone_club hit / 4. the swing's reach, at the club's own scale and at Scale 2")
        for _, scale in ipairs({ false, true }) do
            plan.act(function(_, ctx) ctx.scale = scale end)
            for _, distance in ipairs({ 50, 65, 80 }) do
                swing(plan, string.format("%s, enemy %d away", scale and "Scale 2" or "own scale", distance), distance, 2, 12)
            end
        end
        plan.act(function(_, ctx) ctx.scale = nil end)

        if not forgotten then
            plan.section("bone_club hit / 5. multishot (The Inner Eye)")
            plan.act(function(player, ctx)
                local npc = ctx.npc and ctx.npc.Ref
                if npc then npc:Remove() end
                player:AddCollectible(CollectibleType.COLLECTIBLE_INNER_EYE, 0, false)
                place(player)
            end)
            plan.wait(20)
            plan.note("clubs with The Inner Eye", function(player)
                local rows = {}
                for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
                    local k = e:ToKnife()
                    local owner = (k.Parent and k.Parent:ToPlayer()) or (k.SpawnerEntity and k.SpawnerEntity:ToPlayer())
                    if owner and GetPtrHash(owner) == GetPtrHash(player) then rows[#rows + 1] = k.Variant .. "." .. k.SubType end
                end
                return #rows .. " knives [" .. table.concat(rows, " ") .. "]"
            end)
            plan.act(function(_, ctx) ctx.t = 0; probe.hold = RIGHT end)
            plan.waitUntil(function(_, ctx) ctx.t = ctx.t + 1; return ctx.t >= 4 end, 5, "a swing")
            plan.note("knives during a swing with The Inner Eye", function(player)
                local rows = {}
                for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
                    local k = e:ToKnife()
                    rows[#rows + 1] = k.Variant .. "." .. k.SubType
                end
                return #rows .. " knives [" .. table.concat(rows, " ") .. "]"
            end)
            plan.act(function() probe.hold = nil end)
        end
    end
end

local function cleanup(ctx)
    local player = Isaac.GetPlayer(0)
    local hadBone = probe.bone
    probe.hold, probe.bone, probe.hits, probe.target = nil, nil, nil, nil
    if hadBone and player and probe.hash == GetPtrHash(player) then
        player:AddCacheFlags(CacheFlag.CACHE_WEAPON)
        player:EvaluateItems()
    end
    probe.hash = nil
    H.cleanup(ctx)
end

TestBench.register({
    command = "cb test bone_club hit", tag = "BoneHit", restartCommand = "restart 0",
    duration = "about 35 seconds (a measurement)", cleanup = cleanup, build = build(false),
})
TestBench.register({
    command = "cb test bone_club forgotten", tag = "BoneHit", restartCommand = "restart 16",
    duration = "about 25 seconds (a measurement)", cleanup = cleanup, build = build(true),
})

return {}
