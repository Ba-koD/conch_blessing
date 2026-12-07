local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- cb test live_eye dead_eye: a measurement, not a check (run by name only).
-- Isaac holds Dead Eye and Live Eye together, so every tear is judged by both
-- at once: the vanilla item's own charge (REPENTOGON GetDeadEyeCharge, 0-4,
-- +25% damage a step) and Live Eye's multiplier (a hit +0.1, a miss -0.25; at
-- luck 0 no miss is forgiven). Each trial fires one real volley with the
-- shooting key and waits until every tear and bomb is gone. Dead Eye's charge
-- is sampled every update and around every tear contact and removal, so a hit
-- followed by a reset reads 2>3>0.
-- The cases are the user's questions of 2026-12-05: a double or triple volley
-- that hits only in part, invulnerable enemies, a prop, obstacles, Euthanasia's needle
-- and the ten tears a kill bursts into, split tears and Dr. Fetus bombs. Only
-- a fired tear's lane is set (its Y and a level heading, as it is fired), so it
-- is known which tears can hit; nothing else about an attack changes, except
-- that Euthanasia's needle is forced onto the first tear (TearFlags.TEAR_NEEDLE
-- is what makes the instant kill and the burst; the natural chance is 3.3%).
-- Before the cases, ClearDeadEyeCharge(false) - the roll a miss makes - is
-- repeated at each charge and over a streak, to measure the reset chance.
local S = require("scripts.dev.item_scenarios")
local H = require("scripts.dev.item_test_support")

local TRIALS = 8
local LE_START = 2.0
local MISS = 80 -- a missing lane's distance from the hit lane
local ROLLS = 300 -- ClearDeadEyeCharge rolls per charge
local TRIAL_LIMIT = 300 -- updates a trial may take before it is written off

local probe = { on = false, pins = {} }

local function sample(t, player)
    local charge = player:GetDeadEyeCharge()
    if charge ~= t.deSeq[#t.deSeq] then t.deSeq[#t.deSeq + 1] = charge end
end

local function newRec(t, tear)
    local spawner = tear.SpawnerEntity
    local rec = { entity = tear, fired = false,
        spawner = spawner and string.format("%d.%d", spawner.Type, spawner.Variant) or nil }
    t.live[GetPtrHash(tear)] = rec
    t.list[#t.list + 1] = rec
    return rec
end

if ModCallbacks.MC_POST_TEAR_INIT then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_TEAR_INIT, function(_, tear)
        local t = probe.on and probe.trial
        if t and not t.live[GetPtrHash(tear)] then newRec(t, tear) end
    end)
end

if ModCallbacks.MC_POST_FIRE_TEAR then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_FIRE_TEAR, function(_, tear)
        local t = probe.on and probe.trial
        if not t then return end
        local rec = t.live[GetPtrHash(tear)] or newRec(t, tear)
        if rec.fired then return end
        rec.fired = true
        t.fired = t.fired + 1
        local index = t.fired
        if t.needle and index == 1 and TearFlags and TearFlags.TEAR_NEEDLE then
            tear:AddTearFlags(TearFlags.TEAR_NEEDLE)
            if TearVariant and TearVariant.NEEDLE then tear:ChangeVariant(TearVariant.NEEDLE) end
        end
        local lane = t.lanes and t.lanes[index]
        if lane then
            local speed = math.max(tear.Velocity:Length(), 1)
            tear.Position = Vector(tear.Position.X, t.laneY + lane)
            tear.Velocity = Vector(speed, 0)
        end
    end)
end

-- First of every handler, so the contact is seen whatever another mod answers.
local IMPORTANT = CallbackPriority and CallbackPriority.IMPORTANT or -200
if ModCallbacks.MC_PRE_TEAR_COLLISION then
    local function onContact(_, tear, collider)
        local t = probe.on and probe.trial
        local rec = t and t.live[GetPtrHash(tear)]
        if not rec or not collider then return end
        sample(t, probe.player)
        local kind = string.format("%d.%d", collider.Type, collider.Variant)
        local npc = collider:ToNPC()
        if npc then
            kind = kind .. (npc:IsVulnerableEnemy() and " vulnerable" or " invulnerable")
                .. (npc:IsEnemy() and " enemy" or " not-enemy")
                .. (npc:IsActiveEnemy(false) and " active" or " inactive")
                .. (npc.CanShutDoors and " shuts-doors" or " leaves-doors")
                .. string.format(" hp %.0f/%.0f flags %s class %s", npc.HitPoints, npc.MaxHitPoints,
                    tostring(npc:GetEntityFlags()), tostring(npc.EntityCollisionClass))
        end
        rec.seen = rec.seen or {}
        if not rec.seen[kind] then
            rec.seen[kind] = true
            rec.contacts = rec.contacts or {}
            rec.contacts[#rec.contacts + 1] = kind
        end
    end
    if ConchBlessing.AddPriorityCallback then
        ConchBlessing:AddPriorityCallback(ModCallbacks.MC_PRE_TEAR_COLLISION, IMPORTANT, onContact)
    else
        ConchBlessing:AddCallback(ModCallbacks.MC_PRE_TEAR_COLLISION, onContact)
    end
end

if ModCallbacks.MC_POST_ENTITY_REMOVE then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_ENTITY_REMOVE, function(_, entity)
        local t = probe.on and probe.trial
        local hash = GetPtrHash(entity)
        local rec = t and t.live[hash]
        if not rec then return end
        t.live[hash] = nil
        rec.entity = nil
        rec.tracked = rec.tracked or entity:GetData().conch_liveeye ~= nil
        local room = Game():GetRoom()
        local grid = room:GetGridEntityFromPos(entity.Position)
        if not grid or grid:GetType() <= 1 then grid = room:GetGridEntityFromPos(entity.Position + entity.Velocity) end
        rec.grid = grid and grid:GetType() or nil
        sample(t, probe.player)
    end, EntityType.ENTITY_TEAR)
end

ConchBlessing:AddCallback(ModCallbacks.MC_POST_UPDATE, function()
    if not probe.on then return end
    local player = probe.player
    if not (player and player:Exists()) then return end
    -- Stone Grimaces shoot along the row; nothing in this measurement may hurt Isaac.
    player:SetMinDamageCooldown(30)
    for _, pin in ipairs(probe.pins) do
        local entity = pin.entity
        if entity:Exists() then
            entity.Position = pin.pos
            entity.Velocity = Vector.Zero
        end
    end
    local t = probe.trial
    if not t then return end
    sample(t, player)
    for _, rec in pairs(t.live) do
        local entity = rec.entity
        if entity and entity:Exists() then
            if not rec.tracked and entity:GetData().conch_liveeye ~= nil then rec.tracked = true end
            if not rec.spawner and entity.SpawnerEntity then
                rec.spawner = string.format("%d.%d", entity.SpawnerEntity.Type, entity.SpawnerEntity.Variant)
            end
            if TearVariant and entity.Variant == TearVariant.NEEDLE then rec.needle = true end
        end
    end
    if t.started then
        local busy = next(t.live) ~= nil or #Isaac.FindByType(EntityType.ENTITY_BOMB) > 0
        t.quiet = busy and 0 or t.quiet + 1
    end
end)

local function gridName(kind)
    local G = GridEntityType or {}
    local names = { [G.GRID_ROCK or -1] = "rock", [G.GRID_ROCKB or -1] = "block", [G.GRID_ROCKT or -1] = "tinted rock",
        [G.GRID_TNT or -1] = "tnt", [G.GRID_POOP or -1] = "poop", [G.GRID_WALL or -1] = "wall",
        [G.GRID_DOOR or -1] = "door", [G.GRID_PIT or -1] = "pit" }
    return kind and names[kind] or nil
end

local function describeTear(rec)
    local ending = gridName(rec.grid) or (rec.contacts and "at contact") or "floor"
    return string.format("%s%s %s, contact %s, end %s",
        rec.fired and "fired" or ("derived from " .. tostring(rec.spawner or "?")), rec.needle and " needle" or "",
        rec.tracked and "LE-tracked" or "LE-untracked",
        rec.contacts and table.concat(rec.contacts, "+") or "none", ending)
end

local function tally(map, key) map[key] = (map[key] or 0) + 1 end

local function listed(map)
    local rows = {}
    for key, n in pairs(map) do rows[#rows + 1] = { key = key, n = n } end
    table.sort(rows, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.key < b.key
    end)
    local out = {}
    for _, row in ipairs(rows) do out[#out + 1] = string.format("[%s] x%d", row.key, row.n) end
    return #out > 0 and table.concat(out, "; ") or "none"
end

local function scenarios()
    local C = CollectibleType
    local G = GridEntityType or {}
    return {
        { name = "single_hit", what = "one tear into a vulnerable fly", target = "fly", lanes = { 0 }, deStart = 2 },
        { name = "single_miss", what = "one tear into the empty room", lanes = { 0 }, deStart = 3 },
        { name = "double_all", what = "20/20, both tears into the fly", items = { C.COLLECTIBLE_20_20 },
            target = "fly", lanes = { 0, 0 }, deStart = 1 },
        { name = "double_one", what = "20/20, one tear into the fly and one past it", items = { C.COLLECTIBLE_20_20 },
            target = "fly", lanes = { 0, MISS }, deStart = 2 },
        { name = "triple_all", what = "The Inner Eye, all three tears into the fly", items = { C.COLLECTIBLE_INNER_EYE },
            target = "fly", lanes = { 0, 0, 0 }, deStart = 0 },
        { name = "triple_one", what = "The Inner Eye, one tear into the fly and two past it",
            items = { C.COLLECTIBLE_INNER_EYE }, target = "fly", lanes = { 0, -MISS, MISS }, deStart = 2 },
        { name = "stone_grimace", what = "one tear into a Stone Grimace (42.0, invulnerable)", target = "grimace",
            lanes = { 0 }, deStart = 3 },
        { name = "stoney", what = "one tear into a Stoney (302.0, invulnerable)", target = "stoney", lanes = { 0 },
            deStart = 3 },
        { name = "prop", what = "one tear into a TV (960.4, a generic prop)", target = "prop", lanes = { 0 },
            deStart = 3 },
        { name = "host", what = "one tear into a Host (27.0, its skull shut while it hides)", target = "host",
            lanes = { 0 }, deStart = 3 },
        { name = "poky", what = "one tear into a Poky (44.0, invulnerable)", target = "poky", lanes = { 0 },
            deStart = 3 },
        { name = "stone_shooter", what = "one tear into a Constant Stone Shooter (202.0, invulnerable)",
            target = "stone_shooter", lanes = { 0 }, deStart = 3 },
        { name = "prop_plain", what = "one tear into a Generic Prop (960.0)", target = "prop_plain", lanes = { 0 },
            deStart = 3 },
        { name = "rock", what = "one tear into a rock", grid = G.GRID_ROCK, lanes = { 0 }, deStart = 3 },
        { name = "poop", what = "one tear into a poop", grid = G.GRID_POOP, lanes = { 0 }, deStart = 3 },
        { name = "euthanasia", what = "Euthanasia, a needle kills the fly and its ten tears fly into the empty room",
            items = { C.COLLECTIBLE_EUTHANASIA }, target = "fly", needle = true, lanes = { 0 }, deStart = 2 },
        { name = "euthanasia_ring", what = "Euthanasia, a needle kills the fly inside a ring of seven flies",
            items = { C.COLLECTIBLE_EUTHANASIA }, target = "fly", ring = true, needle = true, lanes = { 0 }, deStart = 0 },
        { name = "parasite", what = "The Parasite, the tear hits the fly and splits; the halves fly off",
            items = { C.COLLECTIBLE_PARASITE }, target = "fly", lanes = { 0 }, deStart = 2 },
        { name = "fetus_hit", what = "Dr. Fetus + 20/20, two bombs at the fly",
            items = { C.COLLECTIBLE_DR_FETUS, C.COLLECTIBLE_20_20 }, target = "fly", deStart = 2 },
        { name = "fetus_miss", what = "Dr. Fetus + 20/20, two bombs into the empty room",
            items = { C.COLLECTIBLE_DR_FETUS, C.COLLECTIBLE_20_20 }, deStart = 2 },
    }
end

local function spawnTarget(player, ctx, kind, pos)
    local npc
    if kind == "fly" then
        npc = H.target(player)
    else
        local ids = { grimace = { EntityType.ENTITY_STONEHEAD or 42, 0 }, stoney = { EntityType.ENTITY_STONEY or 302, 0 },
            prop = { EntityType.ENTITY_GENERIC_PROP or 960, 4 }, host = { EntityType.ENTITY_HOST or 27, 0 },
            poky = { EntityType.ENTITY_POKY or 44, 0 }, stone_shooter = { EntityType.ENTITY_CONSTANT_STONE_SHOOTER or 202, 0 },
            prop_plain = { EntityType.ENTITY_GENERIC_PROP or 960, 0 } }
        local id = assert(ids[kind], "unknown target " .. tostring(kind))
        local spawned = assert(Isaac.Spawn(id[1], id[2], 0, pos, Vector.Zero, nil), "could not spawn " .. kind)
        npc = spawned:ToNPC() or spawned
        npc:ClearEntityFlags(EntityFlag.FLAG_APPEAR)
        npc.CollisionDamage = 0
    end
    npc.Position = pos
    npc.Velocity = Vector.Zero
    probe.pins[#probe.pins + 1] = { entity = npc, pos = pos }
    ctx.spawned[#ctx.spawned + 1] = npc
    return npc
end

local function setup(player, ctx, sc)
    ctx.spawned, probe.pins = {}, {}
    for _, id in ipairs(sc.items or {}) do player:AddCollectible(id, 0, false) end
    if sc.target then ctx.target = spawnTarget(player, ctx, sc.target, ctx.targetPos) end
    if sc.ring then
        for _, angle in ipairs({ 0, 45, 90, 135, 225, 270, 315 }) do
            spawnTarget(player, ctx, "fly", ctx.targetPos + Vector.FromAngle(angle):Resized(70))
        end
    end
    if sc.grid then Isaac.GridSpawn(sc.grid, 0, ctx.gridPos, true) end
    ctx.results = { de = {}, le = {}, tears = {}, timeouts = 0 }
end

local function teardown(player, ctx, sc)
    for _, id in ipairs(sc.items or {}) do
        if player:HasCollectible(id) then player:RemoveCollectible(id) end
    end
    for _, npc in ipairs(ctx.spawned or {}) do if npc:Exists() then npc:Remove() end end
    ctx.spawned, ctx.target, probe.pins = {}, nil, {}
    if sc.grid then Game():GetRoom():RemoveGridEntity(ctx.gridIndex, 0, false) end
end

-- A poop breaks after a few tears; give each trial an intact one.
local function gridBroken(sc, ctx)
    local grid = Game():GetRoom():GetGridEntity(ctx.gridIndex)
    if not grid or grid:GetType() ~= sc.grid then return true end
    return sc.grid == GridEntityType.GRID_POOP and grid.State >= 1000
end

local function trial(plan, sc, i)
    if sc.grid then
        plan.act(function(_, ctx)
            ctx.regrow = gridBroken(sc, ctx)
            if ctx.regrow then Game():GetRoom():RemoveGridEntity(ctx.gridIndex, 0, false) end
        end)
        plan.wait(2)
        plan.act(function(_, ctx) if ctx.regrow then Isaac.GridSpawn(sc.grid, 0, ctx.gridPos, true) end end)
        plan.wait(1)
    end
    plan.act(function(player, ctx)
        if sc.target and not (ctx.target and ctx.target:Exists() and not ctx.target:IsDead()) then
            ctx.target = spawnTarget(player, ctx, sc.target, ctx.targetPos)
        end
        player.Position = ctx.playerPos
        player.Velocity = Vector.Zero
        player:ClearDeadEyeCharge(true)
        for _ = 1, sc.deStart do player:AddDeadEyeCharge() end
        ConchBlessing.liveeye.setMultiplier(player, LE_START)
        ctx.leMisses = ConchBlessing.liveeye._counters.misses
        ctx.waited = 0
        probe.trial = { live = {}, list = {}, fired = 0, lanes = sc.lanes, laneY = ctx.laneY, needle = sc.needle,
            deSeq = { player:GetDeadEyeCharge() }, quiet = 0, started = false }
        H.shoot(player, "$tears", ctx, 1)
    end)
    plan.waitUntil(function(_, ctx)
        ctx.waited = ctx.waited + 1
        return ctx.shots.triggers >= 1 or ctx.waited > 150
    end, 160, sc.name .. " trial " .. i .. ": the weapon fires")
    plan.act(function(_, ctx)
        H.stopShooting()
        probe.trial.started = true
        ctx.timedOut = ctx.waited > 150
        ctx.waited = 0
    end)
    plan.waitUntil(function(_, ctx)
        ctx.waited = ctx.waited + 1
        return probe.trial.quiet >= 10 or ctx.waited > TRIAL_LIMIT
    end, TRIAL_LIMIT + 10, sc.name .. " trial " .. i .. ": every tear and bomb gone")
    plan.act(function(player, ctx)
        local t = probe.trial
        probe.trial = nil
        local res = ctx.results
        if ctx.timedOut or ctx.waited > TRIAL_LIMIT then res.timeouts = res.timeouts + 1 end
        tally(res.de, table.concat(t.deSeq, ">"))
        local after = ConchBlessing.liveeye.getMultiplier(player)
        local misses = ConchBlessing.liveeye._counters.misses - ctx.leMisses
        local delta = after - LE_START
        local hits = math.floor((delta + 0.25 * misses) / 0.1 + 0.5)
        tally(res.le, string.format("%+.2f: hits %d, misses %d", delta, hits, misses))
        for _, rec in ipairs(t.list) do tally(res.tears, describeTear(rec)) end
    end)
end

local function build(plan, id, only)
    plan.require("REPENTOGON Dead Eye charge and weapon-trigger APIs", function(player)
        return type(player.GetDeadEyeCharge) == "function" and type(player.AddDeadEyeCharge) == "function"
            and ModCallbacks.MC_POST_TRIGGER_WEAPON_FIRED ~= nil or nil,
            "GetDeadEyeCharge (REPENTOGON), AddDeadEyeCharge and MC_POST_TRIGGER_WEAPON_FIRED"
    end)
    plan.act(function(player, ctx)
        player:AddCollectible(CollectibleType.COLLECTIBLE_DEAD_EYE, 0, false)
        player:AddCollectible(id, 0, false)
        local room = Game():GetRoom()
        local center = room:GetCenterPos()
        ctx.gridIndex = room:GetGridIndex(center + Vector(-40, 0))
        ctx.gridPos = room:GetGridPosition(ctx.gridIndex)
        ctx.laneY = ctx.gridPos.Y
        ctx.playerPos = Vector(ctx.gridPos.X - 120, ctx.laneY)
        ctx.targetPos = Vector(ctx.gridPos.X + 20, ctx.laneY)
        probe.on, probe.player, probe.pins, probe.trial = true, player, {}, nil
        ctx.cleanupFns = ctx.cleanupFns or {}
        ctx.cleanupFns[#ctx.cleanupFns + 1] = function()
            probe.on, probe.player, probe.pins, probe.trial = false, nil, {}, nil
        end
    end)
    plan.wait(10)
    plan.require("AddDeadEyeCharge adds one charge", function(player)
        player:ClearDeadEyeCharge(true)
        player:AddDeadEyeCharge()
        player:AddDeadEyeCharge()
        local two = player:GetDeadEyeCharge()
        for _ = 1, 4 do player:AddDeadEyeCharge() end
        local capped = player:GetDeadEyeCharge()
        player:ClearDeadEyeCharge(true)
        return two == 2 or nil, string.format("two adds read %d, six adds read %d", two, capped)
    end)

    plan.section("LIVE_EYE / dead_eye / Dead Eye's miss roll")
    plan.act(function(player, ctx)
        local parts = {}
        for start = 1, 4 do
            local after = {}
            for _ = 1, ROLLS do
                player:ClearDeadEyeCharge(true)
                for _ = 1, start do player:AddDeadEyeCharge() end
                player:ClearDeadEyeCharge(false)
                tally(after, tostring(player:GetDeadEyeCharge()))
            end
            parts[#parts + 1] = string.format("from %d: reset %d/%d (%.1f%%), after %s", start, after["0"] or 0, ROLLS,
                (after["0"] or 0) * 100 / ROLLS, listed(after))
        end
        ctx.rolls = table.concat(parts, " | ")
        local resetAt = {}
        for _ = 1, ROLLS do
            player:ClearDeadEyeCharge(true)
            for _ = 1, 4 do player:AddDeadEyeCharge() end
            local n = 0
            repeat
                n = n + 1
                player:ClearDeadEyeCharge(false)
            until player:GetDeadEyeCharge() == 0 or n >= 30
            resetAt[n] = (resetAt[n] or 0) + 1
        end
        local alive, rows = ROLLS, {}
        for k = 1, 5 do
            local reset = resetAt[k] or 0
            rows[#rows + 1] = string.format("miss %d: %d/%d (%.0f%%)", k, reset, alive, alive > 0 and reset * 100 / alive or 0)
            alive = alive - reset
        end
        ctx.streak = table.concat(rows, ", ")
        player:ClearDeadEyeCharge(true)
    end)
    plan.note("one roll at each charge", function(_, ctx) return ctx.rolls end)
    plan.note("consecutive rolls from charge 4 (no hit between)", function(_, ctx) return ctx.streak end)

    for _, sc in ipairs(scenarios()) do if not only or only[sc.name] then
        plan.section("LIVE_EYE / dead_eye / " .. sc.name)
        plan.act(function(player, ctx) setup(player, ctx, sc) end)
        plan.wait(10)
        plan.note(sc.name .. ": setup", function(player, ctx)
            local target = ctx.target
            return string.format("%s; target %s; Live Eye %s, luck %.1f, Dead Eye from %d, Live Eye from x%.2f",
                sc.what, target and string.format("%d.%d vulnerable=%s", target.Type, target.Variant,
                    tostring(target:IsVulnerableEnemy())) or "none",
                ConchBlessing.liveeye._test.getFixedMultiplier(player)
                    and string.format("fixed at x%.2f", ConchBlessing.liveeye.getEffectiveMultiplier(player))
                    or "scored by hits and misses", player.Luck, sc.deStart, LE_START)
        end)
        for i = 1, TRIALS do trial(plan, sc, i) end
        plan.note(sc.name .. ": Dead Eye charge per trial", function(_, ctx) return listed(ctx.results.de) end)
        plan.note(sc.name .. ": Live Eye change per trial", function(_, ctx) return listed(ctx.results.le) end)
        plan.note(sc.name .. ": tears over all trials", function(_, ctx)
            return listed(ctx.results.tears) .. (ctx.results.timeouts > 0
                and string.format("; %d trials timed out", ctx.results.timeouts) or "")
        end)
        plan.act(function(player, ctx) teardown(player, ctx, sc) end)
        plan.wait(10)
    end end
end

S.add("LIVE_EYE", "dead_eye", { conditions = true }, function(plan, id) build(plan, id) end)
S.rows[#S.rows].manual = true
-- Only what a tear can be stopped by: the enemies that cannot be hurt, the
-- props, a Host and a vulnerable fly as the control.
S.add("LIVE_EYE", "dead_eye_contacts", { conditions = true }, function(plan, id)
    build(plan, id, { single_hit = true, stone_grimace = true, stoney = true, poky = true, stone_shooter = true,
        host = true, prop = true, prop_plain = true, poop = true })
end)
S.rows[#S.rows].manual = true

return {}
