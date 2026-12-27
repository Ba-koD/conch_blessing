local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Megingjord, Jarngreipr and the Thor set (docs/systems/thor_set.md): their
-- lifecycle contracts and cases. They drive Mjolnir's bench rig (held keys,
-- the hits on tracked enemies; item_test_mjolnir.lua):
--   megingjord chests     a golden chest touched opens without its key, a stone
--                         chest without a bomb (controls: without the belt the
--                         golden chest takes the key, the stone one stays shut)
--   megingjord hammer     with Mjolnir a swing breaks open the chests it hits,
--                         a brown and a golden one, no key spent
--   jarngreipr firerate   with Mjolnir the club swings as often as the gloves'
--                         tears fire (Mjolnir's x0.5 gone); control: alone,
--                         Mjolnir swings at half the tear rate
--   jarngreipr parry_<w>  an enemy shot that the attack <w> touches goes back
--                         and hits its shooter for 2x damage: tears, brimstone,
--                         technology, techx, knife, sword, drfetus, epic,
--                         ludovico, mjolnir (the swing), throw (the thrown hammer)
--   jarngreipr hurl       with Megingjord an enemy touching the holder is
--                         hurled, it and an enemy in its way take 5x, the holder
--                         is not hurt; a touch in the next 60 s hurts as usual
--   jarngreipr boss       a boss is not thrown: it takes 5x, the holder unhurt
--   mjolnir thor_set      with ISP the three make the set: the opening plays
--                         (bolts and a harmless ring, the coils a while), flight, range x1.5,
--                         Stormbreaker on the club, a swing at luck -10 still
--                         strikes for 5x; losing one undoes it all
--   mjolnir thor_chain    a swing's bolt goes on to the nearest enemy not yet
--                         struck, within reach (proportional to range), each
--                         struck once, every hop with every roll failing;
--                         a bolt not from a swing goes on nowhere
--   mjolnir thor_empty    a swing that hits nothing calls no lightning, even
--                         with an enemy within the chain's reach
--   mjolnir thor_surge    a full gauge starts the surge; bolts strike twice;
--                         a killing blow does not kill; with no health back at
--                         the end the holder dies, with health back they live
--   mjolnir thor_complete completing the set strikes every enemy in the room
--                         once for 5x; no surge starts, the gauge stays empty
--   mjolnir thor_gauge    each of the holder's bolts fills 1 of the gauge's
--                         100; it holds 2 s after lightning, then what is
--                         left falls away in 2 s
--   mjolnir thor_volley   a full gauge opens the surge at once: bolts on the
--                         holder and the thunder ring, pushing and hurting the
--                         enemy near; then every enemy in the room, near and
--                         far, takes a 5x bolt every volley (3 a second), the
--                         held hammer crackles, and the surge still ends after
--                         its 5 s, the drain grown to 3x: the volleys fill
--                         no gauge
--   mjolnir thor_endless  striking slower than the drain's ceiling only
--                         stretches the surge; faster keeps it going, and it
--                         ends once the striking stops
--   mjolnir thor_steps    walking leaves footprints on the room's field, drawn
--                         under everything; standing, they fade and the field goes
local S = require("scripts.dev.item_scenarios")
local H = require("scripts.dev.item_test_support")
local C = {}

local function B() return ConchBlessing.mjolnirBench end
-- Our items' ids, read when a bench runs (the registry has them by then).
local function own(key) return ConchBlessing.ItemData[key].id end
-- An item by name: one of ours ("own:MJOLNIR") or vanilla ("BRIMSTONE").
local function item(name)
    local key = name:match("^own:(.+)$")
    if key then return own(key) end
    return CollectibleType["COLLECTIBLE_" .. name]
end

local function um() return ConchBlessing.stats and ConchBlessing.stats.unifiedMultipliers end
local function statOf(player, id, stat, kind)
    local state = ConchBlessing.getUnifiedMultiplierState and um() and ConchBlessing.getUnifiedMultiplierState(player, um())
    local rows = state and state[kind == "add" and "itemAdditions" or "itemMultipliers"]
    local row = rows and rows[id] and rows[id][stat]
    if not row then return nil end
    return kind == "add" and row.cumulative or row.value
end

-- ------------------------------------------------------------------ lifecycle
C.MEGINGJORD = { stage = function(plan, _, n)
    plan.wait(3)
    plan.check(n > 0 and "damage x1.5 while held" or "no damage multiplier left", function(player)
        local value = statOf(player, own("MEGINGJORD"), "Damage")
        if n > 0 then return value ~= nil and math.abs(value - 1.5) < 1e-6, "multiplier " .. tostring(value) end
        return value == nil, "multiplier " .. tostring(value)
    end)
end }

C.JARNGREIPR = { stage = function(plan, _, n)
    plan.wait(3)
    plan.check(string.format("tears +%.1f", 0.7 * n), function(player)
        local value = statOf(player, own("JARNGREIPR"), "Tears", "add")
        if n > 0 then return value ~= nil and math.abs(value - 0.7 * n) < 1e-6, "addition " .. tostring(value) end
        return value == nil or math.abs(value) < 1e-6, "addition " .. tostring(value)
    end)
end }

-- ------------------------------------------------------------------ shared
local function start(plan, ids)
    B().requireApi(plan)
    B().arm(plan)
    plan.act(function(player)
        for _, id in ipairs(ids) do B().give(player, id, 1) end
        B().place(player)
    end)
    plan.wait(10)
end

local function needIsp(plan)
    plan.require("ISP is loaded and the Thor set registered", function()
        local api = ConchBlessing.thor and ConchBlessing.thor.isp()
        if not api then return nil, "ISP not loaded" end
        local def = type(api.GetSetDefinition) == "function" and api:GetSetDefinition(ConchBlessing.thor.KEY)
        return def ~= nil, "definition " .. tostring(def)
    end)
end

local function chest(player, variant, offset)
    local pickup = Isaac.Spawn(EntityType.ENTITY_PICKUP, variant, ChestSubType and ChestSubType.CHEST_CLOSED or 1,
        player.Position + offset, Vector.Zero, nil):ToPickup()
    pickup.Wait = 0
    return EntityPtr(pickup)
end

local function closedOf(ptr)
    local pickup = ptr and ptr.Ref and ptr.Ref:ToPickup()
    return pickup ~= nil and pickup.SubType ~= 0
end

-- The player's touches of each pickup (MC_PRE_PICKUP_COLLISION), by hash.
local touches = {}
local chestResourcePlayer
if ModCallbacks.MC_PRE_PICKUP_COLLISION then ConchBlessing:AddCallback(ModCallbacks.MC_PRE_PICKUP_COLLISION, function(_, pickup, collider)
    if collider and collider.Type == EntityType.ENTITY_PLAYER then
        local hash = GetPtrHash(pickup)
        touches[hash] = (touches[hash] or 0) + 1
        -- Opening costs and the random contents of an opened chest are separate
        -- events. Keep loose keys and bombs from changing the resource fixture.
        if chestResourcePlayer == GetPtrHash(collider)
            and (pickup.Variant == PickupVariant.PICKUP_KEY or pickup.Variant == PickupVariant.PICKUP_BOMB) then
            return false
        end
    end
end) end

-- Walk onto a chest until it opens or `ticks` updates elapse, then step away.
local function touch(plan, label, key, ticks)
    plan.act(function(_, ctx) ctx.t = 0 end)
    plan.require(label .. ": chest starts closed", function(_, ctx)
        return closedOf(ctx[key]), "a closed chest must be present before the touch"
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        local pickup = ctx[key] and ctx[key].Ref
        if not closedOf(ctx[key]) then return true end
        if pickup then player.Position, player.Velocity = pickup.Position, Vector.Zero end
        return ctx.t >= ticks
    end, ticks + 5, label)
    plan.act(function(player) B().place(player) end)
    plan.note(label .. ": touches", function(player, ctx)
        local pickup = ctx[key] and ctx[key].Ref
        if not pickup then return "gone" end
        local p = pickup:ToPickup()
        return string.format("touches=%d subtype=%d wait=%d frame=%d dist=%.1f", touches[GetPtrHash(pickup)] or 0,
            pickup.SubType, p and p.Wait or -1, pickup.FrameCount, player.Position:Distance(pickup.Position))
    end)
end

-- ------------------------------------------------------------------ Megingjord
S.add("MEGINGJORD", "chests", { core = true }, function(plan, id)
    B().requireApi(plan)
    B().arm(plan)
    plan.require("REPENTOGON's EntityPickup:TryOpenChest", function()
        return type(EntityPickup) == "userdata" or type(EntityPickup) == "table", "EntityPickup " .. type(EntityPickup)
    end)
    plan.act(function(player, ctx)
        B().place(player)
        chestResourcePlayer = GetPtrHash(player)
        ctx.cleanupFns[#ctx.cleanupFns + 1] = function() chestResourcePlayer = nil end
        player:AddKeys(1 - player:GetNumKeys())
        player:AddBombs(1 - player:GetNumBombs())
        ctx.control = chest(player, PickupVariant.PICKUP_LOCKEDCHEST, Vector(120, 0))
        ctx.stoneControl = chest(player, PickupVariant.PICKUP_BOMBCHEST, Vector(120, 80))
    end)
    plan.wait(30) -- a chest takes no touch while it appears (about 20 updates)
    touch(plan, "touch a golden chest without the belt", "control", 12)
    touch(plan, "touch a stone chest without the belt", "stoneControl", 12)
    plan.require("control: the golden chest took the key, the stone chest stayed shut", function(player, ctx)
        return not closedOf(ctx.control) and player:GetNumKeys() == 0 and closedOf(ctx.stoneControl),
            string.format("golden closed=%s keys=%d stone closed=%s", tostring(closedOf(ctx.control)),
                player:GetNumKeys(), tostring(closedOf(ctx.stoneControl)))
    end)
    plan.act(function(player, ctx)
        if ctx.stoneControl.Ref then ctx.stoneControl.Ref:Remove() end
        B().give(player, id, 1)
        B().place(player)
        player:AddKeys(1 - player:GetNumKeys())
        player:AddBombs(1 - player:GetNumBombs())
        ctx.golden = chest(player, PickupVariant.PICKUP_LOCKEDCHEST, Vector(120, -80))
        ctx.stone = chest(player, PickupVariant.PICKUP_BOMBCHEST, Vector(200, 0))
        ctx.eternal = chest(player, PickupVariant.PICKUP_ETERNALCHEST, Vector(200, 80))
    end)
    plan.wait(30)
    touch(plan, "touch a golden chest with the belt", "golden", 12)
    touch(plan, "touch a stone chest with the belt", "stone", 12)
    touch(plan, "touch an eternal chest with the belt", "eternal", 12)
    plan.check("with the belt every chest opened and no key or bomb was spent", function(player, ctx)
        return not closedOf(ctx.golden) and not closedOf(ctx.stone) and not closedOf(ctx.eternal)
            and player:GetNumKeys() == 1 and player:GetNumBombs() == 1,
            string.format("golden=%s stone=%s eternal=%s keys=%d bombs=%d", tostring(closedOf(ctx.golden)),
                tostring(closedOf(ctx.stone)), tostring(closedOf(ctx.eternal)), player:GetNumKeys(), player:GetNumBombs())
    end)
end)

S.add("MEGINGJORD", "hammer", { core = true }, function(plan, id)
    start(plan, { id, own("MJOLNIR") })
    plan.act(function(player, ctx)
        player:AddKeys(1 - player:GetNumKeys())
        ctx.brown = chest(player, PickupVariant.PICKUP_CHEST, Vector(42, -8))
        ctx.golden = chest(player, PickupVariant.PICKUP_LOCKEDCHEST, Vector(42, 12))
        ctx.farChest = chest(player, PickupVariant.PICKUP_LOCKEDCHEST, Vector(0, 140))
    end)
    plan.wait(30)
    plan.require("the chests stand closed, away from the player", function(player, ctx)
        local ok = closedOf(ctx.brown) and closedOf(ctx.golden) and closedOf(ctx.farChest)
        return ok, string.format("brown=%s golden=%s far=%s", tostring(closedOf(ctx.brown)), tostring(closedOf(ctx.golden)),
            tostring(closedOf(ctx.farChest)))
    end)
    B().swing(plan, "a swing at the chests", {}, 2, 20)
    plan.check("the swing broke both chests open, no key spent; the far chest is shut", function(player, ctx)
        return not closedOf(ctx.brown) and not closedOf(ctx.golden) and closedOf(ctx.farChest) and player:GetNumKeys() == 1,
            string.format("brown=%s golden=%s far=%s keys=%d", tostring(closedOf(ctx.brown)), tostring(closedOf(ctx.golden)),
                tostring(closedOf(ctx.farChest)), player:GetNumKeys())
    end)
end, { "mjolnir" })

-- ------------------------------------------------------------------ Jarngreipr
-- Attacks counted for the fire-rate case: tears fired and swings begun.
local fired = { on = false, tears = {}, swings = {} }
ConchBlessing:AddCallback(ModCallbacks.MC_POST_FIRE_TEAR, function(_, tear)
    if fired.on then fired.tears[#fired.tears + 1] = Game():GetFrameCount() end
end)
-- Every attack the weapon fires (REPENTOGON): the club's swings, one a fire.
if ModCallbacks.MC_POST_TRIGGER_WEAPON_FIRED then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_TRIGGER_WEAPON_FIRED, function(_, _, _, owner, weapon)
        if not fired.on or not (owner and owner:ToPlayer()) or not weapon then return end
        if WeaponType and weapon:GetWeaponType() == WeaponType.WEAPON_BONE then
            fired.swings[#fired.swings + 1] = Game():GetFrameCount()
        end
    end)
end

local function median(list)
    if #list < 3 then return nil end
    local gaps = {}
    for i = 3, #list do gaps[#gaps + 1] = list[i] - list[i - 1] end
    table.sort(gaps)
    return gaps[math.floor((#gaps + 1) / 2)]
end

-- Hold fire `ticks` updates; ctx[key] is the median gap of tears (or swings).
-- Swings are tapped (pressed every other update): a held key charges Mjolnir's
-- throw instead, so a swing gap reads to within an update.
local function measure(plan, label, key, swings, ticks)
    plan.act(function(player, ctx)
        B().place(player)
        fired.on, fired.tears, fired.swings, ctx.t = true, {}, {}, 0
        B().rig.hold = B().RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if swings then B().rig.hold = ctx.t % 2 == 1 and B().RIGHT or nil end
        return ctx.t >= ticks
    end, ticks + 5, label)
    plan.act(function(_, ctx)
        B().rig.hold = nil
        fired.on = false
        local list = swings and fired.swings or fired.tears
        ctx[key], ctx[key .. "N"] = median(list), #list
        ctx[key .. "Frames"] = table.concat(list, ",", 1, math.min(#list, 12))
    end)
    plan.note(label .. ": frames", function(player, ctx)
        return string.format("%s n=%d gap=%s MaxFireDelay=%.2f first %s", key, ctx[key .. "N"], tostring(ctx[key]),
            player.MaxFireDelay, ctx[key .. "Frames"])
    end)
    plan.wait(30)
end

S.add("JARNGREIPR", "firerate", { core = true }, function(plan, id)
    start(plan, {})
    measure(plan, "tears, no item", "t0", false, 150)
    plan.act(function(player) B().give(player, own("MJOLNIR"), 1) end)
    plan.wait(10)
    measure(plan, "Mjolnir alone", "s0", true, 200)
    plan.require("control: alone, Mjolnir swings at half the tear rate", function(_, ctx)
        if not ctx.t0 or not ctx.s0 then return false, string.format("tears %s swings %s", tostring(ctx.t0N), tostring(ctx.s0N)) end
        return math.abs(ctx.s0 - 2 * ctx.t0) <= 3, string.format("tear gap %d, swing gap %d", ctx.t0, ctx.s0)
    end)
    plan.act(function(player)
        player:RemoveCollectible(own("MJOLNIR"))
        B().give(player, id, 1)
    end)
    plan.wait(10)
    measure(plan, "Jarngreipr alone", "t1", false, 150)
    plan.check("Jarngreipr alone fires faster than no item", function(_, ctx)
        return ctx.t1 ~= nil and ctx.t1 < ctx.t0, string.format("tear gap %s -> %s", tostring(ctx.t0), tostring(ctx.t1))
    end)
    plan.act(function(player) B().give(player, own("MJOLNIR"), 1) end)
    plan.wait(10)
    measure(plan, "Jarngreipr and Mjolnir", "s1", true, 200)
    plan.check("with Jarngreipr the club swings as often as its tears fire", function(_, ctx)
        return ctx.s1 ~= nil and ctx.t1 ~= nil and math.abs(ctx.s1 - ctx.t1) <= 2,
            string.format("tear gap %s, swing gap %s (Mjolnir alone %s)", tostring(ctx.t1), tostring(ctx.s1), tostring(ctx.s0))
    end)
end, { "mjolnir" })

-- What the parry cases saw of explosions: each BOMB_EXPLOSION effect, whether
-- its owner was known as it began and a update later, and the nearest shot.
local blasts = { on = false, rows = {} }
if ModCallbacks.MC_POST_EFFECT_INIT then ConchBlessing:AddCallback(ModCallbacks.MC_POST_EFFECT_INIT, function(_, effect)
    if not blasts.on or effect.Variant ~= EffectVariant.BOMB_EXPLOSION then return end
    local nearest
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_PROJECTILE)) do
        local d = e.Position:Distance(effect.Position)
        if not nearest or d < nearest then nearest = d end
    end
    local DP = require("scripts.lib.damage_provenance")
    blasts.rows[#blasts.rows + 1] = { ptr = EntityPtr(effect), atInit = DP.getPlayerOwner(effect) ~= nil,
        spawner = effect.SpawnerEntity and (effect.SpawnerEntity.Type .. "." .. effect.SpawnerEntity.Variant) or "nil",
        nearest = nearest, scale = effect.SpriteScale.X }
end) end

-- The parry: shots from a shooter in front, the holder attacking it.
local function parryCase(name, items, press, release, kinds, ticks, bolt, setupFn)
    S.add("JARNGREIPR", "parry_" .. name, { core = true }, function(plan, id)
        local list = { id }
        for _, name in ipairs(items) do list[#list + 1] = item(name) end
        start(plan, list)
        plan.act(function(player, ctx)
            B().enemy(player, ctx, "shooter", Vector(220, 0))
        end)
        B().ready(plan, { "shooter" })
        plan.act(function(player, ctx)
            B().place(player)
            if setupFn then setupFn(player) end
            blasts.on, blasts.rows = true, {}
            ctx.t, ctx.from = 0, Game():GetFrameCount()
            local log = ConchBlessing.jarngreipr._test.log
            ctx.parries0, ctx.returns0 = #log.parries, #log.returns
            for k in pairs(log.parries) do log.parries[k] = nil end
            for k in pairs(log.returns) do log.returns[k] = nil end
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            ctx.knives = ctx.knives or {}
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
                local k = e:ToKnife()
                local key = e.Variant .. "." .. e.SubType .. (k and k:IsFlying() and "f" or "")
                ctx.knives[key] = (ctx.knives[key] or 0) + 1
                local DP = require("scripts.lib.damage_provenance")
                ctx.owned = ctx.owned or {}
                ctx.owned[key] = ctx.owned[key] or (DP.getPlayerOwner(e) ~= nil)
                for _, q in ipairs(Isaac.FindByType(EntityType.ENTITY_PROJECTILE)) do
                    local gap = q.Position:Distance(e.Position) - q.Size - e.Size
                    if not ctx.gap or gap < ctx.gap then ctx.gap, ctx.gapKey = gap, key .. " size " .. e.Size end
                end
            end
            B().hold(player, ctx, { "shooter" })
            player.Velocity = Vector.Zero
            player:SetMinDamageCooldown(30)
            local cycle = press + release
            B().rig.hold = (release == 0 or ctx.t % cycle < press) and B().RIGHT or nil
            local shooter = B().npcOf(ctx, "shooter")
            if shooter and ctx.t % 8 == 0 then
                local dir = player.Position - shooter.Position
                local shot = Isaac.Spawn(EntityType.ENTITY_PROJECTILE, 0, 0, shooter.Position + dir:Resized(20),
                    dir:Resized(5), shooter):ToProjectile()
                if shot then shot.FallingSpeed, shot.FallingAccel = 0, -0.1 end
            end
            return ctx.t >= ticks
        end, ticks + 5, "shots come in while the holder attacks (" .. name .. ")")
        plan.act(function() B().rig.hold = nil end)
        plan.wait(30)
        plan.note(name .. ": explosions", function()
            blasts.on = false
            local DP = require("scripts.lib.damage_provenance")
            local parts = {}
            for i, row in ipairs(blasts.rows) do
                if i > 6 then break end
                local e = row.ptr.Ref
                parts[#parts + 1] = string.format("init-owner=%s now-owner=%s spawner=%s nearest=%s scale=%.2f",
                    tostring(row.atInit), tostring(e and DP.getPlayerOwner(e) ~= nil), row.spawner,
                    row.nearest and string.format("%.0f", row.nearest) or "-", row.scale)
            end
            return #blasts.rows .. " | " .. table.concat(parts, "; ")
        end)
        plan.note(name .. ": knives seen (variant.subtype, f = flying: updates)", function(_, ctx)
            local parts = {}
            for key, n in pairs(ctx.knives or {}) do parts[#parts + 1] = key .. ":" .. n .. " owned=" .. tostring(ctx.owned[key]) end
            return table.concat(parts, " ") .. string.format(" | closest gap to a shot %s (%s)",
                ctx.gap and string.format("%.1f", ctx.gap) or "-", tostring(ctx.gapKey))
        end)
        plan.check(name .. ": shots were parried by the attack", function(_, ctx)
            local seen, by = 0, {}
            for _, row in ipairs(ConchBlessing.jarngreipr._test.log.parries) do
                by[row.kind] = (by[row.kind] or 0) + 1
                for _, kind in ipairs(kinds) do if row.kind == kind then seen = seen + 1 end end
            end
            local parts = {}
            for kind, n in pairs(by) do parts[#parts + 1] = kind .. "=" .. n end
            return seen > 0, "parries by kind: " .. (#parts > 0 and table.concat(parts, ", ") or "none")
        end)
        plan.check(name .. ": a parried shot hit its shooter for 2x damage", function(player, ctx)
            local list = B().hitsOn("shooter", ctx.from)
            local n = B().count(list, 2 * player.Damage)
            return n > 0, string.format("Damage %.2f, 2x hits %d, returns %d, hits %d", player.Damage, n,
                #ConchBlessing.jarngreipr._test.log.returns, #list)
        end)
        if bolt then
            plan.check(name .. ": with Mjolnir a parried shot calls a 3x bolt on what it hits", function(player, ctx)
                local list = B().hitsOn("shooter", ctx.from)
                local n = B().count(list, 3 * player.Damage)
                return n > 0, string.format("Damage %.2f, 3x bolts %d, hits %d", player.Damage, n, #list)
            end)
        end
    end, bolt and { "mjolnir" } or nil)
end

parryCase("tears", {}, 1, 0, { "tear" }, 150)
parryCase("brimstone", { "BRIMSTONE" }, 70, 12, { "laser" }, 260)
parryCase("technology", { "TECHNOLOGY" }, 1, 0, { "laser" }, 150)
parryCase("techx", { "TECH_X" }, 40, 10, { "laser" }, 220)
parryCase("knife", { "MOMS_KNIFE" }, 30, 10, { "knife" }, 220)
-- below full health: no sword beams, the swing alone meets the shots
parryCase("sword", { "SPIRIT_SWORD" }, 8, 8, { "knife" }, 200, nil, function(player) player:AddHearts(-1) end)
parryCase("drfetus", { "DR_FETUS" }, 1, 0, { "bomb", "explosion" }, 200)
parryCase("epic", { "EPIC_FETUS" }, 8, 40, { "explosion" }, 300)
parryCase("ludovico", { "LUDOVICO_TECHNIQUE" }, 1, 0, { "tear" }, 180)
parryCase("mjolnir", { "own:MJOLNIR" }, 2, 16, { "knife", "hammer" }, 180, true)
parryCase("throw", { "own:MJOLNIR" }, 70, 70, { "knife", "hammer" }, 300, true)

-- Megingjord and Jarngreipr: the grab.
local function hearts(player) return player:GetHearts() + player:GetSoulHearts() end

S.add("JARNGREIPR", "hurl", { core = true }, function(plan, id)
    start(plan, { id, own("MEGINGJORD") })
    plan.act(function(player, ctx)
        B().enemy(player, ctx, "grabbed", Vector(60, 0))
        B().enemy(player, ctx, "bystander", Vector(170, 0))
    end)
    B().ready(plan, { "grabbed", "bystander" })
    plan.act(function(player, ctx)
        B().place(player)
        ctx.hearts, ctx.from = hearts(player), Game():GetFrameCount()
        local grabbed = B().npcOf(ctx, "grabbed")
        grabbed.CollisionDamage = 1
        grabbed.Position = player.Position + Vector(16, 0)
        ctx.grabStart = Vector(grabbed.Position.X, grabbed.Position.Y)
        ctx.t, ctx.far = 0, 0
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        B().hold(player, ctx, { "bystander" })
        local grabbed = B().npcOf(ctx, "grabbed")
        if grabbed then ctx.far = math.max(ctx.far, grabbed.Position.X - ctx.grabStart.X) end
        return ctx.t >= 45
    end, 50, "the enemy touches the holder")
    plan.check("the holder was not hurt", function(player, ctx)
        return hearts(player) == ctx.hearts, string.format("hearts %d -> %d", ctx.hearts, hearts(player))
    end)
    plan.check("the enemy was hurled away", function(_, ctx)
        return ctx.far >= 80, string.format("flew %.1f", ctx.far)
    end)
    plan.check("the hurled enemy and the one in its way each took 5x damage", function(player, ctx)
        local a, b = B().hitsOn("grabbed", ctx.from), B().hitsOn("bystander", ctx.from)
        return B().count(a, 5 * player.Damage) >= 1 and B().count(b, 5 * player.Damage) >= 1,
            string.format("Damage %.2f grabbed %s bystander %s", player.Damage, B().describe(a), B().describe(b))
    end)
    plan.act(function(player, ctx)
        B().place(player)
        B().enemy(player, ctx, "second", Vector(-16, 0)).CollisionDamage = 1
        ctx.hearts2, ctx.t = hearts(player), 0
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        B().hold(player, ctx, { "second" })
        return hearts(player) < ctx.hearts2 or ctx.t >= 60
    end, 65, "a second touch within 60 seconds")
    plan.check("within 60 seconds a touch hurts as usual", function(player, ctx)
        return hearts(player) < ctx.hearts2, string.format("hearts %d -> %d", ctx.hearts2, hearts(player))
    end)
end, { "megingjord" })

S.add("JARNGREIPR", "boss", { core = true }, function(plan, id)
    start(plan, { id, own("MEGINGJORD") })
    plan.act(function(player, ctx)
        local boss = Isaac.Spawn(EntityType.ENTITY_MONSTRO, 0, 0, player.Position + Vector(120, 0), Vector.Zero, nil):ToNPC()
        boss:ClearEntityFlags(EntityFlag.FLAG_APPEAR)
        boss.HitPoints, boss.MaxHitPoints = 100000, 100000
        ctx.enemies = ctx.enemies or {}
        ctx.enemies.boss = { ptr = EntityPtr(boss), offset = Vector(120, 0) }
        B().rig.tracked[GetPtrHash(boss)] = "boss"
    end)
    plan.wait(20)
    plan.act(function(player, ctx)
        B().place(player)
        local boss = B().npcOf(ctx, "boss")
        boss.CollisionDamage = 1
        boss.Position, boss.Velocity = player.Position + Vector(boss.Size + 8, 0), Vector.Zero
        ctx.hearts, ctx.from, ctx.t = hearts(player), Game():GetFrameCount(), 0
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        return B().count(B().hitsOn("boss", ctx.from), 5 * player.Damage) >= 1 or ctx.t >= 30
    end, 35, "the boss touches the holder")
    plan.check("the boss took 5x damage and was not thrown; the holder was not hurt", function(player, ctx)
        local list = B().hitsOn("boss", ctx.from)
        local thrown = next(ConchBlessing.jarngreipr._test.hurls()) ~= nil
        return B().count(list, 5 * player.Damage) >= 1 and not thrown and hearts(player) == ctx.hearts,
            string.format("Damage %.2f hits %s thrown=%s hearts %d -> %d", player.Damage, B().describe(list),
                tostring(thrown), ctx.hearts, hearts(player))
    end)
end)

-- ------------------------------------------------------------------ the Thor set
local function thorState(player) return ConchBlessing.thor._test.state(player) end

-- Whether the player wears the set's eye costume (ISP puts it on through the
-- set's `Costume`); nil where the engine cannot list costumes.
local function wearsEyes(player)
    if type(player.GetCostumeSpriteDescs) ~= "function" then return nil end
    for _, desc in ipairs(player:GetCostumeSpriteDescs() or {}) do
        local ok, sprite = pcall(function() return desc:GetSprite() end)
        local file = ok and sprite and type(sprite.GetFilename) == "function" and sprite:GetFilename() or ""
        if file:lower():find("conch_thor.anm2", 1, true) then return true end
    end
    return false
end

-- Which costume each player layer draws (the engine draws one a layer, the
-- highest priority, a tie to the one added last): "layer=file(priority)".
local LAYER_NAMES = { [0] = "glow", "body", "body0", "body1", "head", "head0", "head1", "head2", "head3", "head4",
    "head5", "top0", "extra", "ghost", "back" }
local function layerOwners(player)
    if type(player.GetCostumeLayerMap) ~= "function" or type(player.GetCostumeSpriteDescs) ~= "function" then return nil end
    local map, descs = player:GetCostumeLayerMap(), player:GetCostumeSpriteDescs() or {}
    local owners, parts = {}, {}
    for layer = 0, 14 do
        local row = map[layer + 1]
        local index = row and row.costumeIndex or -1
        local file = "-"
        if index >= 0 then
            local desc = descs[index + 1]
            local ok, sprite = pcall(function() return desc:GetSprite() end)
            file = ok and sprite and sprite:GetFilename():match("[^/\\]+$") or ("#" .. index)
        end
        owners[LAYER_NAMES[layer]] = file
        parts[#parts + 1] = string.format("%s=%s(%s)", LAYER_NAMES[layer], file, tostring(row and row.priority))
    end
    return owners, table.concat(parts, " ")
end

-- The set's costume sprite: its animation, overlay and frame, and the layer
-- map's rows for the layers it draws on.
local function costumeState(player)
    if type(player.GetCostumeSpriteDescs) ~= "function" then return "no API" end
    local map = type(player.GetCostumeLayerMap) == "function" and player:GetCostumeLayerMap() or {}
    for i, desc in ipairs(player:GetCostumeSpriteDescs() or {}) do
        local ok, sprite = pcall(function() return desc:GetSprite() end)
        if ok and sprite and sprite:GetFilename():lower():find("conch_thor.anm2", 1, true) then
            local rows = {}
            for _, layer in ipairs({ 0, 3, 10, 14 }) do
                local row = map[layer + 1] or {}
                rows[#rows + 1] = string.format("%s:idx %s layer %s body %s", LAYER_NAMES[layer], tostring(row.costumeIndex),
                    tostring(row.layerID), tostring(row.isBodyLayer))
            end
            local vis = {}
            for layer = 0, 2 do
                local ls = type(sprite.GetLayer) == "function" and sprite:GetLayer(layer)
                vis[#vis + 1] = ls and (ls:GetName() .. "=" .. tostring(ls:IsVisible())) or "?"
            end
            return string.format("desc %d anim %s frame %d overlay %s ovframe %d playing %s | %s | %s | body anim %s frame %d",
                i, sprite:GetAnimation(), sprite:GetFrame(), sprite:GetOverlayAnimation(), sprite:GetOverlayFrame(),
                tostring(sprite:IsPlaying(sprite:GetAnimation())), table.concat(rows, "; "), table.concat(vis, " "),
                player:GetSprite():GetAnimation(), player:GetSprite():GetFrame())
        end
    end
    return "no thor costume"
end

S.add("MJOLNIR", "thor_set", { core = true }, function(plan, id)
    start(plan, {})
    needIsp(plan)
    plan.act(function(player, ctx) ctx.range, ctx.fly = player.TearRange, player.CanFly end)
    plan.act(function(player, ctx)
        ctx.openings = ConchBlessing.thor._test.openings()
        B().give(player, id, 1); B().give(player, own("MEGINGJORD"), 1); B().give(player, own("JARNGREIPR"), 1)
    end)
    plan.wait(15)
    -- user: "세트 완성 이펙트도 이런식으로 가능한가?"
    plan.check("completing the set played the opening once, the coils wrapping a while", function(player, ctx)
        local st = thorState(player)
        local n = ConchBlessing.thor._test.openings() - ctx.openings
        return n == 1 and st and not st.surge and st.wrapUntil and st.wrapUntil > Game():GetFrameCount(),
            string.format("openings %d surge %s wrap until %s now %d", n, tostring(st and st.surge),
                tostring(st and st.wrapUntil), Game():GetFrameCount())
    end)
    plan.check("the set is on: flight and range x1.5", function(player, ctx)
        return ConchBlessing.thor.active(player) and player.CanFly and math.abs(player.TearRange - ctx.range * 1.5) < 1,
            string.format("active=%s fly=%s range %.1f -> %.1f", tostring(ConchBlessing.thor.active(player)),
                tostring(player.CanFly), ctx.range, player.TearRange)
    end)
    plan.check("the club wears Stormbreaker", function(player)
        local club = B().clubs(player)[1]
        local sheet = club and B().sheetOf(club) or "none"
        return sheet:lower():find("conch_mjolnir_storm", 1, true) ~= nil, sheet
    end)
    plan.check("the set wears the glowing eyes, the costume's eye nulls placed by the engine", function(player)
        local worn = wearsEyes(player)
        local eyes = ConchBlessing.thor._test.eyesAt(player, Vector.Zero)
        local where = {}
        for i, e in ipairs(eyes or {}) do where[i] = string.format("%.1f,%.1f", e.X, e.Y) end
        return worn ~= false and eyes ~= nil,
            string.format("costume %s head %s eyes %s", tostring(worn), tostring(player:GetSprite():GetOverlayAnimation()),
                table.concat(where, " "))
    end)
    -- What the set's costume sprite plays, standing and walking (DIAG).
    plan.note("thor costume sprite standing", function(player) return costumeState(player) end)
    plan.act(function(_, ctx) ctx.t = 0; B().rig.move = ButtonAction.ACTION_RIGHT end)
    plan.waitUntil(function(_, ctx) ctx.t = ctx.t + 1; return ctx.t >= 12 end, 30, "walking right")
    plan.note("thor costume sprite walking right", function(player) return costumeState(player) end)
    plan.act(function() B().rig.move = nil end)
    -- user: "코스튬 적용이안된거같은데? 망토랑 갑옷?"
    -- A flying player's body layers go only to isFlying costumes (the set flies).
    plan.check("the cape and armour draw: the set's costume holds the glow, body1 and head5 layers", function(player)
        local owners, all = layerOwners(player)
        if not owners then return true, "no GetCostumeLayerMap" end
        return owners.glow == "conch_thor.anm2" and owners.body1 == "conch_thor.anm2" and owners.head5 == "conch_thor.anm2", all
    end)
    -- Holding a layer is not drawing it: the engine plays a head layer with the
    -- Head animations and a body layer with the Walk ones, so each layer must be
    -- animated in the group the engine plays it in (costume.py puts glow and
    -- head5 in the Head animations, body1 in the Walk ones). The cape on "glow"
    -- in the Walk animations was held and never drawn.
    plan.check("each costume layer is animated where the engine plays it: glow and head5 head layers, body1 a body layer", function(player)
        if type(player.GetCostumeLayerMap) ~= "function" then return true, "no GetCostumeLayerMap" end
        local map, wrong, seen = player:GetCostumeLayerMap(), {}, {}
        for layer, body in pairs({ [0] = false, [3] = true, [10] = false }) do
            local row = map[layer + 1] or {}
            seen[#seen + 1] = string.format("%s body %s", LAYER_NAMES[layer], tostring(row.isBodyLayer))
            if row.isBodyLayer ~= body then wrong[#wrong + 1] = LAYER_NAMES[layer] end
        end
        return #wrong == 0, table.concat(seen, ", ") .. (#wrong > 0 and (" wrong: " .. table.concat(wrong, " ")) or "")
    end)
    plan.act(function(player, ctx)
        B().enemy(player, ctx, "near", Vector(36, 0))
    end)
    B().ready(plan, { "near" })
    plan.act(function(player) player.Luck = -10 end)
    B().swing(plan, "a swing at luck -10", { "near" }, 2, 12)
    plan.check("luck -10: the swing still calls a bolt of 5x damage", function(player, ctx)
        local list = B().hitsOn("near", ctx.from)
        return B().count(list, 5 * player.Damage) >= 1, string.format("Damage %.2f hits %s", player.Damage, B().describe(list))
    end)
    plan.act(function(player) player:RemoveCollectible(own("MEGINGJORD")) end)
    plan.wait(15)
    plan.check("without Megingjord the set is off: no flight, range, the hammer back and the eyes off", function(player, ctx)
        local club = B().clubs(player)[1]
        local sheet = club and B().sheetOf(club) or "none"
        local worn = wearsEyes(player)
        return not ConchBlessing.thor.active(player) and not player.CanFly and math.abs(player.TearRange - ctx.range) < 1
            and sheet:lower():find("conch_mjolnir_club", 1, true) ~= nil and worn ~= true,
            string.format("active=%s fly=%s range %.1f sheet %s costume %s", tostring(ConchBlessing.thor.active(player)),
                tostring(player.CanFly), player.TearRange, sheet, tostring(worn))
    end)
end)

local function thorStart(plan, id)
    start(plan, {})
    needIsp(plan)
    plan.act(function(player)
        B().give(player, id, 1); B().give(player, own("MEGINGJORD"), 1); B().give(player, own("JARNGREIPR"), 1)
        player.Luck = -10
    end)
    plan.wait(15)
    plan.require("the set is on", function(player) return ConchBlessing.thor.active(player), "inactive" end)
end

-- The set's swing always strikes and its hit always starts the chain without
-- Jacob's Ladder; every hop is a weak hit whose strong bolt always comes, rolling
-- nothing (user: "토르세트 연쇄번개는 100%라니깐 그냥 휘둘러 친 경우 번개가 옆
-- 적에게 연쇄됩니다", "토르는 기본으로 탑재", "토르는 100%니깐 무조건"); only a
-- swing's hit starts one (user: "\"휘두르는거에만\" 연쇄번개 가능하게해"). Every
-- Mjolnir roll fails throughout, with the gauge emptied so no surge strikes twice.
S.add("MJOLNIR", "thor_chain", { core = true }, function(plan, id)
    thorStart(plan, id)
    B().chainEnemies(plan)
    for i = 1, 2 do
        B().rollsAnswer(plan, false)
        plan.act(function(player) thorState(player).gauge = 0 end)
        B().swing(plan, "swing " .. i .. " at a, b and c beyond it, every roll failing", B().CHAIN, 2, 30)
        plan.check("swing " .. i .. ": a struck 5x; b and c each a weak hit and a 5x bolt, paralysed; far nothing; no roll", function(player, ctx)
            local w, b, text = B().chainTally(player, ctx, 5 * player.Damage)
            local freeze = 15 -- half a second at 30 updates/s
            return b.a == 1 and w.b == 1 and w.c == 1 and b.b == 1 and b.c == 1 and w.far + b.far == 0
                and ctx.frozen.b == freeze and ctx.frozen.c == freeze and ctx.rolled == 0, text
        end)
    end
    B().rollsAnswer(plan, false)
    plan.act(function(player, ctx)
        thorState(player).gauge = 0
        ctx.from = Game():GetFrameCount()
        ConchBlessing.mjolnir.strike(player, B().npcOf(ctx, "a"), 1)
    end)
    plan.wait(30)
    plan.check("a bolt not from a swing (a thrown hammer's mark) goes on nowhere", function(player, ctx)
        local w, b, text = B().chainTally(player, ctx, 5 * player.Damage)
        return b.a == 1 and w.b + w.c + b.b + b.c == 0 and ctx.rolled == 0, text
    end)
end)

S.add("MJOLNIR", "thor_empty", { core = true }, function(plan, id)
    thorStart(plan, id)
    plan.act(function(player, ctx)
        B().enemy(player, ctx, "beyond", Vector(36 + ConchBlessing.mjolnir.chain.reach(player) * 0.6, 0))
    end)
    B().ready(plan, { "beyond" })
    B().swing(plan, "a swing at nothing", { "beyond" }, 2, 30)
    -- user: "무조건 도끼에 맞아야됨" (the thrown hammer's marks still call theirs)
    plan.check("a swing that hit nothing called no lightning on the enemy beyond", function(player, ctx)
        local list = B().hitsOn("beyond", ctx.from)
        return #list == 0, string.format("Damage %.2f hits %s", player.Damage, B().describe(list))
    end)
end)

-- user: "토르세트 처음 완성하면 번개치는걸로하고" ("번개 피해만 추가"): the last item
-- taken with enemies near and far.
S.add("MJOLNIR", "thor_complete", { core = true }, function(plan, id)
    start(plan, {})
    needIsp(plan)
    plan.act(function(player, ctx)
        B().give(player, id, 1); B().give(player, own("MEGINGJORD"), 1)
        B().enemy(player, ctx, "near", Vector(60, 0))
        B().enemy(player, ctx, "far", Vector(360, -80))
    end)
    B().ready(plan, { "near", "far" })
    plan.act(function(player, ctx)
        ctx.from, ctx.t = Game():GetFrameCount(), 0
        B().give(player, own("JARNGREIPR"), 1)
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        B().hold(player, ctx, { "near", "far" })
        return ctx.t >= 40
    end, 50, "the completion plays")
    plan.check("completing the set struck every enemy in the room once for 5x, nothing else", function(player, ctx)
        local near, far = B().hitsOn("near", ctx.from), B().hitsOn("far", ctx.from)
        local bolt = 5 * player.Damage
        return ConchBlessing.thor.active(player) and #near == 1 and #far == 1 and B().count(near, bolt) == 1
            and B().count(far, bolt) == 1,
            string.format("Damage %.2f near %s far %s", player.Damage, B().describe(near), B().describe(far))
    end)
    plan.check("no surge started and the gauge stayed empty", function(player)
        local st = thorState(player)
        return st ~= nil and not st.surge and st.gauge == 0,
            string.format("surge=%s gauge %.2f", tostring(st and st.surge), st and st.gauge or -1)
    end)
end)

S.add("MJOLNIR", "thor_surge", { core = true }, function(plan, id)
    thorStart(plan, id)
    plan.act(function(player, ctx) B().enemy(player, ctx, "near", Vector(36, 0)) end)
    B().ready(plan, { "near" })
    plan.act(function(player)
        local st = thorState(player)
        st.gauge, st.gainAt = ConchBlessing.thor.gaugeFull() - 0.5, Game():GetFrameCount()
    end)
    B().swing(plan, "a swing fills the gauge", { "near" }, 2, 10)
    plan.check("the gauge filled and the surge started", function(player)
        local st = thorState(player)
        return st ~= nil and st.surge == true, string.format("surge=%s gauge %.1f", tostring(st and st.surge), st and st.gauge or -1)
    end)
    plan.act(function(player, ctx) player.Luck = -10; ctx.volleys = ConchBlessing.thor._test.volleys() end)
    B().swing(plan, "a swing in the surge", { "near" }, 2, 14)
    -- the surge's volley strikes the enemy too: its bolts are not the swing's
    plan.check("in the surge the swing's bolt struck twice", function(player, ctx)
        local list = B().hitsOn("near", ctx.from)
        local volleys = ConchBlessing.thor._test.volleys() - ctx.volleys
        return B().count(list, 5 * player.Damage) - volleys >= 2,
            string.format("Damage %.2f volleys %d hits %s", player.Damage, volleys, B().describe(list))
    end)
    plan.act(function(player, ctx)
        ctx.kills = 0
        ctx.realKill = ConchBlessing.thor.kill
        ConchBlessing.thor.kill = function() ctx.kills = ctx.kills + 1 end
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function() ConchBlessing.thor.kill = ctx.realKill end)
        player:AddHearts(-player:GetHearts() + 1)
        player:AddSoulHearts(-player:GetSoulHearts())
        thorState(player).gauge = ConchBlessing.thor.gaugeFull()
    end)
    plan.act(function(player) player:SetMinDamageCooldown(0); player:TakeDamage(2, 0, EntityRef(player), 0) end)
    plan.wait(3)
    plan.check("a killing blow in the surge does not kill", function(player)
        local st = thorState(player)
        return not player:IsDead() and st.doomed == true, string.format("dead=%s doomed=%s hearts=%d", tostring(player:IsDead()),
            tostring(st.doomed), player:GetHearts())
    end)
    plan.act(function(player) thorState(player).gauge = 2 end)
    plan.waitUntil(function(player) return not thorState(player).surge end, 30, "the surge ends")
    plan.check("with no health back the holder dies as the surge ends", function(_, ctx)
        return ctx.kills == 1, "kills " .. ctx.kills
    end)
    plan.act(function(player)
        player:AddHearts(2)
        thorState(player).gauge = ConchBlessing.thor.gaugeFull()
    end)
    plan.wait(3)
    plan.act(function(player)
        player:AddHearts(1 - player:GetHearts())
        player:SetMinDamageCooldown(0)
    end)
    plan.act(function(player) player:TakeDamage(2, 0, EntityRef(player), 0) end)
    plan.wait(3)
    plan.act(function(player)
        player:AddHearts(2)
        thorState(player).gauge = 2
    end)
    plan.waitUntil(function(player) return not thorState(player).surge end, 30, "the second surge ends")
    plan.check("with health back the holder lives on", function(player, ctx)
        ConchBlessing.thor.kill = ctx.realKill
        return ctx.kills == 1 and not player:IsDead(), string.format("kills %d dead=%s", ctx.kills, tostring(player:IsDead()))
    end)
end)

-- The gauge takes 100 of the holder's bolts (user: "번개데미지가 20이라면
-- 게이지는 2000정도로"), and short of full it holds 2 s after the last
-- lightning damage, then what is left falls away in 2 s (user: "2초간 타격
-- 없으면 2초만에 다 줄어들게"): half full, no enemy, nothing struck.
S.add("MJOLNIR", "thor_gauge", { core = true }, function(plan, id)
    thorStart(plan, id)
    plan.act(function(player, ctx) B().enemy(player, ctx, "near", Vector(36, 0)) end)
    B().ready(plan, { "near" })
    plan.act(function(player) thorState(player).gauge = 0 end)
    B().swing(plan, "a swing on an empty gauge", { "near" }, 2, 14)
    plan.check("each bolt filled 1 of the gauge's 100, whatever its damage", function(player, ctx)
        local list = B().hitsOn("near", ctx.from)
        local bolts, st, full = B().count(list, 5 * player.Damage), thorState(player), ConchBlessing.thor.gaugeFull()
        return full == 100 and bolts >= 1 and math.abs(st.gauge - bolts) < 0.001,
            string.format("bolts of %.1f: %d, gauge %.2f of %.0f (%.0f damage fills it)", 5 * player.Damage, bolts,
                st.gauge, full, full * 5 * player.Damage)
    end)
    plan.act(function(_, ctx)
        local npc = B().npcOf(ctx, "near")
        if npc then npc:Remove() end
    end)
    plan.wait(2)
    plan.act(function(player, ctx)
        local st = thorState(player)
        ctx.full = ConchBlessing.thor.gaugeFull()
        ctx.at = Game():GetFrameCount()
        st.gauge, st.gainAt, st.fallStep = ctx.full / 2, ctx.at, nil
    end)
    plan.wait(50)
    plan.check("it holds for 2 s after lightning", function(player, ctx)
        local st = thorState(player)
        return math.abs(st.gauge - ctx.full / 2) < 0.01, string.format("gauge %.1f of %.0f, %d updates on",
            st.gauge, ctx.full, Game():GetFrameCount() - ctx.at)
    end)
    plan.wait(40)
    plan.check("then it falls evenly, what was left gone in 2 s", function(player, ctx)
        local st = thorState(player)
        local d = ConchBlessing.thor.data
        local falling = Game():GetFrameCount() - ctx.at - d.gaugeRest
        local step = ctx.full / 2 / d.gaugeFadeTicks
        local fell, want = ctx.full / 2 - st.gauge, step * falling
        ctx.fell = string.format("fell %.1f in %d updates, %.1f expected", fell, falling, want)
        return not st.surge and math.abs(fell - want) <= step * 3, ctx.fell
    end)
    plan.wait(35)
    plan.check("empty within 2 s of starting to fall", function(player, ctx)
        local st = thorState(player)
        local falling = Game():GetFrameCount() - ctx.at - ConchBlessing.thor.data.gaugeRest
        return st.gauge == 0 and not st.surge, string.format("gauge %.1f after %d updates falling (%s)", st.gauge, falling, ctx.fell)
    end)
end)


S.add("MJOLNIR", "thor_volley", { core = true }, function(plan, id)
    thorStart(plan, id)
    plan.act(function(player, ctx)
        B().enemy(player, ctx, "near", Vector(60, 0))
        B().enemy(player, ctx, "far", Vector(360, -80))
    end)
    B().ready(plan, { "near", "far" })
    plan.act(function(player, ctx)
        local t = ConchBlessing.thor._test
        ctx.from, ctx.volleys, ctx.openings, ctx.crackled = Game():GetFrameCount(), t.volleys(), t.openings(), t.crackled()
        ctx.began, ctx.ended = nil, nil
        thorState(player).gauge = ConchBlessing.thor.gaugeFull()
    end)
    plan.waitUntil(function(player, ctx)
        local st, now = thorState(player), Game():GetFrameCount()
        if st.surge and not ctx.began then
            ctx.began, ctx.opened = now, ConchBlessing.thor._test.openings() - ctx.openings
            local near = B().npcOf(ctx, "near")
            ctx.pushed = near and near.Velocity:Length() or -1
            ctx.ringHits = B().count(B().hitsOn("near", ctx.from), player.Damage * ConchBlessing.mjolnir.data.ringDamage)
        end
        B().hold(player, ctx, { "near", "far" })
        if ctx.began and st.surge then
            if ctx.level and ctx.level > st.gauge then
                ctx.firstDrain = ctx.firstDrain or ctx.level - st.gauge
                ctx.lastDrain = ctx.level - st.gauge
            end
            ctx.level = st.gauge
        end
        if ctx.began and not st.surge and not ctx.ended then ctx.ended = now end
        return ctx.ended ~= nil
    end, 260, "the surge runs out")
    -- user: "동시에 번개 몇개가 나한테 치고 충격파 일어나면서 폭주모드 들어가는건데 번개휘감으면서"
    plan.check("the surge opened at once: the opening played, its thunder ring pushed and hurt the enemy near", function(_, ctx)
        return ctx.opened == 1 and ctx.pushed > 1 and ctx.ringHits >= 1,
            string.format("openings %s push %.1f ring hits %s", tostring(ctx.opened), ctx.pushed or -1, tostring(ctx.ringHits))
    end)
    -- user: "폭주게이지 충전하는데 쓰지말고": were the volleys filling it, the surge would never end
    plan.check("the surge lasted its 5 s while the volleys struck: they fill no gauge", function(_, ctx)
        local lasted = ctx.ended - ctx.began
        return math.abs(lasted - 150) <= 2, string.format("lasted %d updates of 150", lasted)
    end)
    -- user: "점점 소모폭이 커지게"
    plan.check("the drain grew to 3 times its start", function(_, ctx)
        local grown = ctx.lastDrain and ctx.lastDrain / ctx.firstDrain or 0
        return grown > 2.8 and grown <= 3.01, string.format("%.3f -> %.3f a update, x%.2f", ctx.firstDrain or -1,
            ctx.lastDrain or -1, grown)
    end)
    -- user: "폭주중에는 무기에도 번개가 감돌게해줘"
    plan.check("in the surge the held hammer crackled", function(_, ctx)
        local n = ConchBlessing.thor._test.crackled() - ctx.crackled
        return n > 0, "crackles drawn " .. n
    end)
    plan.check("every enemy in the room, near and far, took a 5x bolt in every volley", function(player, ctx)
        local d = ConchBlessing.thor.data
        local bolt = 5 * player.Damage
        local volleys = ConchBlessing.thor._test.volleys() - ctx.volleys
        local near, far = B().count(B().hitsOn("near", ctx.from), bolt), B().count(B().hitsOn("far", ctx.from), bolt)
        return volleys >= (d.surgeTicks - 1) // d.volleyEvery and near == volleys and far == volleys,
            string.format("volleys %d bolts near=%d far=%d; near %s", volleys, near, far,
                B().describe(B().hitsOn("near", ctx.from)))
    end)
end)

-- user: "게이지 닳는거 번개딜로 채우는데 점점 소모폭이 커지게", "많이 때리면
-- 무한", "좀 더 빡세게". The drain goes from 0.33 of the gauge's 100 an update
-- to 3.33 (at 22.5 s). Each bolt is struck again: one every 5 updates fills
-- 0.4 an update, one an update 2, two an update 4.
S.add("MJOLNIR", "thor_endless", { core = true }, function(plan, id)
    thorStart(plan, id)
    plan.act(function(player, ctx) B().enemy(player, ctx, "near", Vector(120, 0)) end)
    B().ready(plan, { "near" })
    local function surge(label, every, bolts, limit, watch)
        plan.act(function(player, ctx)
            local st = thorState(player)
            st.gauge, st.gainAt = ConchBlessing.thor.gaugeFull(), Game():GetFrameCount()
            ctx.began, ctx.lasted = nil, nil
        end)
        plan.waitUntil(function(player, ctx)
            local st, now = thorState(player), Game():GetFrameCount()
            B().hold(player, ctx, { "near" })
            -- thousands of bolts: they outlast even the target's 100000 health
            local npc = B().npcOf(ctx, "near")
            if npc then npc.HitPoints = npc.MaxHitPoints end
            if st.surge and not ctx.began then ctx.began = now end
            if not ctx.began then return false end
            ctx.lasted = now - ctx.began
            if not st.surge or ctx.lasted >= watch then return true end
            for _ = 1, ctx.lasted % every == 0 and bolts or 0 do
                ConchBlessing.mjolnir.strike(player, npc, 1)
            end
            return false
        end, limit, label)
    end
    surge("a bolt every 5 updates", 5, 1, 320, 300)
    plan.check("12 bolts a second: the surge outlasts its 5 s, then ends", function(player, ctx)
        return not thorState(player).surge and ctx.lasted > 180 and ctx.lasted < 240,
            string.format("lasted %d updates, surge %s", ctx.lasted, tostring(thorState(player).surge))
    end)
    plan.wait(10)
    surge("a bolt every update", 1, 1, 720, 700)
    plan.check("60 bolts a second, still under the ceiling: it lasts about 20 s, then ends", function(player, ctx)
        return not thorState(player).surge and ctx.lasted > 540 and ctx.lasted < 640,
            string.format("lasted %d updates, surge %s", ctx.lasted, tostring(thorState(player).surge))
    end)
    plan.wait(10)
    surge("two bolts every update", 1, 2, 820, 800)
    plan.check("120 bolts a second, over the ceiling: the surge goes on", function(player, ctx)
        local st = thorState(player)
        return st.surge == true and ctx.lasted >= 800 and st.gauge > 90,
            string.format("after %d updates surge %s gauge %.1f", ctx.lasted, tostring(st.surge), st.gauge)
    end)
    plan.act(function(_, ctx) ctx.stopped = Game():GetFrameCount() end)
    plan.waitUntil(function(player, ctx)
        B().hold(player, ctx, { "near" })
        return not thorState(player).surge
    end, 140, "the striking stopped")
    plan.check("the striking stopped: at the ceiling a full gauge is gone in about 1 s", function(_, ctx)
        local lasted = Game():GetFrameCount() - ctx.stopped
        return lasted >= 28 and lasted <= 42, string.format("ended %d updates after the last bolt", lasted)
    end)
end)

S.add("MJOLNIR", "thor_steps", { core = true }, function(plan, id)
    thorStart(plan, id)
    plan.act(function(_, ctx) ctx.t = 0; B().rig.move = ButtonAction.ACTION_RIGHT end)
    plan.waitUntil(function(_, ctx)
        ctx.t = ctx.t + 1
        if ctx.t == 20 then B().rig.move = ButtonAction.ACTION_LEFT end
        return ctx.t >= 40
    end, 60, "walking right and back")
    plan.act(function() B().rig.move = nil end)
    plan.check("walking left footprints on the room's field, drawn under everything", function()
        local steps, field = ConchBlessing.thor._test.steps(), ConchBlessing.thor._test.field()
        return #steps >= 4 and field ~= nil and field.DepthOffset <= -100000,
            string.format("steps %d field %s depth %s variant %d", #steps, tostring(field ~= nil),
                tostring(field and field.DepthOffset), ConchBlessing.thor._test.fieldVariant())
    end)
    plan.act(function(_, ctx) ctx.stood = Game():GetFrameCount() end)
    plan.waitUntil(function(_, ctx)
        return Game():GetFrameCount() - ctx.stood > ConchBlessing.thor.data.stepLife + 10
    end, 90, "standing still")
    plan.check("standing still, the footprints faded and the field went", function()
        local steps, field = ConchBlessing.thor._test.steps(), ConchBlessing.thor._test.field()
        return #steps == 0 and field == nil, string.format("steps %d field %s", #steps, tostring(field ~= nil))
    end)
end)

-- The look, for a recording of the game window (docs/rules/testing.md): the
-- set at rest, a held charge (the charge bar), a throw, and the surge, first in
-- the start room and then in a 2x2 room scrolled to its corner. DIAG lines
-- give each phase's start frame and where the player, the render offset and
-- the camera were, to read the recording against.
local seen = { on = false }
if ModCallbacks.MC_POST_PLAYER_RENDER then ConchBlessing:AddCallback(ModCallbacks.MC_POST_PLAYER_RENDER, function(_, player, offset)
    if not seen.on or not player or player.Variant ~= 0 then return end
    local room = Game():GetRoom()
    if RenderMode and type(room.GetRenderMode) == "function" and room:GetRenderMode() == RenderMode.RENDER_WATER_REFLECT then return end
    seen.offset = offset and Vector(offset.X, offset.Y) or Vector.Zero
    seen.screen = Isaac.WorldToScreen(player.Position)
    seen.scroll = type(room.GetRenderScrollOffset) == "function" and room:GetRenderScrollOffset() or Vector.Zero
end) end

-- The offset before any other mod's or ours (IMPORTANT runs first).
if ModCallbacks.MC_PRE_PLAYER_RENDER and CallbackPriority then
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_PRE_PLAYER_RENDER, CallbackPriority.IMPORTANT, function(_, player, offset)
        if seen.on and player and player.Variant == 0 then seen.incoming = offset and Vector(offset.X, offset.Y) or Vector.Zero end
    end)
end

local function lookNote(plan, label)
    plan.note("look: " .. label, function(player)
        local room = Game():GetRoom()
        return string.format("incoming %.1f,%.1f frame %d render %d shape %d pos %.0f,%.0f screen %.1f,%.1f offset %.1f,%.1f scroll %.1f,%.1f shake %.1f,%.1f surge %s",
            seen.incoming and seen.incoming.X or -1, seen.incoming and seen.incoming.Y or -1,
            Game():GetFrameCount(), Isaac.GetFrameCount(), room:GetRoomShape(), player.Position.X, player.Position.Y,
            seen.screen and seen.screen.X or -1, seen.screen and seen.screen.Y or -1,
            seen.offset and seen.offset.X or -1, seen.offset and seen.offset.Y or -1,
            seen.scroll and seen.scroll.X or -1, seen.scroll and seen.scroll.Y or -1,
            Game().ScreenShakeOffset.X, Game().ScreenShakeOffset.Y, tostring(thorState(player) and thorState(player).surge))
    end)
    -- The engine's eye positions (the costume's ConchThorEye nulls, the player's LeftEye beside them).
    plan.note("look: " .. label .. " eye nulls", function(player)
        if type(player.GetCostumeNullPos) ~= "function" then return "no GetCostumeNullPos" end
        local s = player:GetSprite()
        local out = { string.format("head %s frame %s dir %s scale %.2f,%.2f",
            tostring(s:GetOverlayAnimation()), tostring(s:GetOverlayFrame()), tostring(player:GetHeadDirection()),
            player.SpriteScale.X, player.SpriteScale.Y) }
        for _, name in ipairs({ "ConchThorEyeL", "ConchThorEyeR", "LeftEye" }) do
            for _, d in ipairs({ { "dn", Vector(0, 1) }, { "zero", Vector.Zero } }) do
                local ok, v = pcall(player.GetCostumeNullPos, player, name, true, d[2])
                out[#out + 1] = string.format("%s/%s %s", name, d[1], ok and v and string.format("%.1f,%.1f", v.X, v.Y) or tostring(v))
            end
        end
        return table.concat(out, " | ")
    end)
end

-- A walk round: down, right, up and left (the cape, the armour and the beard
-- from every side).
local function walkRound(plan, label)
    for _, name in ipairs({ "ACTION_DOWN", "ACTION_RIGHT", "ACTION_UP", "ACTION_LEFT" }) do
        plan.act(function() B().rig.move = ButtonAction[name] end)
        lookNote(plan, label .. " walking " .. name)
        plan.wait(16)
    end
    plan.act(function() B().rig.move = nil end)
    plan.wait(10)
end

local function lookPhase(plan, label)
    lookNote(plan, label .. " at rest")
    plan.wait(30)
    walkRound(plan, label)
    plan.act(function() B().rig.hold = B().RIGHT end)
    plan.wait(20)
    lookNote(plan, label .. " charging")
    plan.wait(40)
    lookNote(plan, label .. " charged")
    plan.act(function() B().rig.hold = nil end)
    plan.wait(45)
    plan.act(function(player) thorState(player).gauge = ConchBlessing.thor.gaugeFull() end)
    plan.wait(5)
    lookNote(plan, label .. " surge")
    plan.wait(20)
    walkRound(plan, label .. " surge")
end

S.add("MJOLNIR", "thor_look", { probe = true }, function(plan, id)
    thorStart(plan, id)
    plan.act(function(player, ctx)
        seen.on = true
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function() seen.on = false end)
        player.Luck = 20 -- every hop of the chain comes up (0.2 + 0.04 x luck)
        player:AddMaxHearts(4); player:AddHearts(8)
        B().enemy(player, ctx, "dummy", Vector(150, 0))
    end)
    plan.wait(20)
    -- the chain: a swing at a, its hop on to b
    plan.act(function(player, ctx)
        local reach = ConchBlessing.mjolnir.chain.reach(player)
        B().enemy(player, ctx, "a", Vector(36, 0))
        B().enemy(player, ctx, "b", Vector(36 + reach * 0.6, -40))
    end)
    B().ready(plan, { "a", "b" })
    B().swing(plan, "a swing at a, hopping to b", { "a", "b" }, 2, 30)
    lookNote(plan, "1x1 chain")
    lookPhase(plan, "1x1")
    plan.act(function() Isaac.ExecuteCommand("goto s.bossrush") end)
    plan.wait(30)
    plan.act(function(player)
        local room = Game():GetRoom()
        local br = room:GetBottomRightPos()
        player.Position = Vector(br.X - 120, br.Y - 100)
        player.Velocity = Vector.Zero
    end)
    plan.wait(40)
    lookPhase(plan, "2x2 corner")
end)
S.rows[#S.rows].manual = true

-- ISP's Codex stack editor (Q) sets a set's progress without its items
-- (user: "ISP에 등록한 토르 세트 q를 이용해서 강제로 만들면 제대로
-- 구현안되는거같은데"): what the Thor set does then, through the same calls
-- the editor makes (SetDebugSetProgress, SetSetEffectEnabled).
S.add("MJOLNIR", "thor_forced", { probe = true }, function(plan)
    start(plan, {})
    needIsp(plan)
    plan.act(function(player, ctx)
        local api = ConchBlessing.thor.isp()
        ctx.range, ctx.openings = player.TearRange, ConchBlessing.thor._test.openings()
        ctx.editable = api:CanEditSetProgress(player, ConchBlessing.thor.KEY)
        ctx.applied = api:SetDebugSetProgress(player, ConchBlessing.thor.KEY, 3)
        if ctx.applied then api:SetSetEffectEnabled(ConchBlessing.thor.KEY, true) end
    end)
    plan.wait(20)
    plan.note("thor forced by Q", function(player, ctx)
        local api, key = ConchBlessing.thor.isp(), ConchBlessing.thor.KEY
        return string.format("editable %s applied %s progress %d real %d complete %s active %s fly %s range %.0f->%.0f openings +%d gauge %.0f/%.0f items %d/%d/%d",
            tostring(ctx.editable), tostring(ctx.applied), api:GetSetProgress(player, key), api:GetRealSetProgress(player, key),
            tostring(api:IsSetComplete(player, key)), tostring(ConchBlessing.thor.active(player)), tostring(player.CanFly),
            ctx.range, player.TearRange, ConchBlessing.thor._test.openings() - ctx.openings,
            thorState(player).gauge or 0, ConchBlessing.thor.gaugeFull(),
            player:GetCollectibleNum(own("MJOLNIR")), player:GetCollectibleNum(own("MEGINGJORD")), player:GetCollectibleNum(own("JARNGREIPR")))
    end)
    plan.note("thor forced by Q: costume layers", function(player) return select(2, layerOwners(player)) or "no API" end)
    plan.act(function(player) ConchBlessing.thor.isp():SetDebugSetProgress(player, ConchBlessing.thor.KEY, 0) end)
    plan.wait(5)
    plan.note("thor Q back to 0", function(player)
        return string.format("active %s fly %s", tostring(ConchBlessing.thor.active(player)), tostring(player.CanFly))
    end)
end)
S.rows[#S.rows].manual = true

-- Poses for a recording: the player held at the room's centre, standing,
-- then walking in place down, right, up and left for 2 s each (the cape, the
-- armour and the beard from every side), at rest and then in the surge.
S.add("MJOLNIR", "thor_pose", { probe = true }, function(plan, id)
    thorStart(plan, id)
    plan.act(function(player, ctx)
        player.Luck = 0
        player:AddMaxHearts(4); player:AddHearts(8)
        ctx.centre = Game():GetRoom():GetCenterPos()
    end)
    local function pose(label, action, ticks)
        plan.act(function(_, ctx) ctx.t = 0; B().rig.move = action and ButtonAction[action] or nil end)
        lookNote(plan, label)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Position = ctx.centre
            return ctx.t >= ticks
        end, ticks + 10, label)
    end
    local function round(label)
        pose(label .. " standing", nil, 45)
        for _, action in ipairs({ "ACTION_DOWN", "ACTION_RIGHT", "ACTION_UP", "ACTION_LEFT" }) do
            pose(label .. " " .. action, action, 60)
        end
        plan.act(function() B().rig.move = nil end)
    end
    plan.act(function() seen.on = true end)
    round("rest")
    -- three gauges' worth: the surge outlasts the round
    plan.act(function(player) thorState(player).gauge = ConchBlessing.thor.gaugeFull() * 3 end)
    round("surge")
    plan.act(function() seen.on = false end)
end)
S.rows[#S.rows].manual = true

return C
