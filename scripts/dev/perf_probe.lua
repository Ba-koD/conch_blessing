local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Dev-only: `cb test perf` (by name only) measures what this mod costs. It
-- times every handler this mod registered (callback_profiler) through four
-- ten-second windows in a fresh run: Isaac standing in the start room with none
-- of our items; the same with ten harmless, sturdy enemies and Isaac firing at them;
-- then holding every released passive, familiar and trinket of ours, with and
-- without the enemies. Each window logs this mod's milliseconds per update (all
-- handlers, render ones included) and its heaviest handlers. Measurements, not
-- checks. The bench's own progress text and the profiler's wrapper (about a
-- microsecond a call) are counted too.
local TestBench = require("scripts.dev.test_bench")
local H = require("scripts.dev.item_test_support")
local Profiler = require("scripts.dev.callback_profiler")

local WINDOW = 300      -- updates per window (ten seconds)
local TOP = 16          -- handlers listed per window
local ENEMIES = 10

local function released(kind)
    local list = {}
    for key, row in pairs(ConchBlessing.ItemData or {}) do
        local id = row.id or -1
        if id > 0 and row.WorkingNow ~= true and row.console ~= true and row.hidden ~= true then
            if (kind == "trinket") == (row.type == "trinket") and row.type ~= "active" then
                list[#list + 1] = { key = key, id = id }
            end
        end
    end
    table.sort(list, function(a, b) return a.key < b.key end)
    return list
end

local function spawnEnemies(ctx)
    local room = Game():GetRoom()
    local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
    ctx.enemies = {}
    for i = 1, ENEMIES do
        local x = tl.X + 40 + (br.X - tl.X - 80) * (i - 1) / (ENEMIES - 1)
        -- like the benches' target (item_test_support): a maggot neither shoots
        -- nor spawns anything, and no contact damage keeps Isaac alive
        local npc = Isaac.Spawn(EntityType.ENTITY_MAGGOT, 0, 0, Vector(x, tl.Y + 40), Vector.Zero, nil):ToNPC()
        if npc then
            npc:ClearEntityFlags(EntityFlag.FLAG_APPEAR)
            npc.CollisionDamage = 0
            npc.MaxHitPoints, npc.HitPoints = 100000, 100000
            ctx.enemies[#ctx.enemies + 1] = EntityPtr(npc)
        end
    end
end

local function removeEnemies(ctx)
    for _, ref in ipairs(ctx.enemies or {}) do
        local npc = ref.Ref
        if npc and npc:Exists() then npc:Remove() end
    end
    ctx.enemies = nil
end

-- Damage cooldown does not prevent displacement. Keep both players away
-- from open exits in this isolated start room, including the settling gaps.
-- The room/age checks remain independent and must still reject transitions.
local function keepInside(ctx)
    local game = Game()
    local room = game:GetRoom()
    if type(room.GetClampedPosition) ~= "function" then return end
    for i = 0, game:GetNumPlayers() - 1 do
        local p = Isaac.GetPlayer(i)
        local position = p.Position
        local safe = room:GetClampedPosition(position, 52)
        if safe.X ~= position.X or safe.Y ~= position.Y then
            p.Position, p.Velocity = safe, Vector.Zero
            ctx.corrections = (ctx.corrections or 0) + 1
        end
    end
end

local function settle(plan, ticks)
    plan.act(function(_, ctx) ctx.settling = ticks end)
    plan.waitUntil(function(_, ctx)
        keepInside(ctx)
        ctx.settling = ctx.settling - 1
        return ctx.settling <= 0
    end, ticks + 5, "settle away from exits")
end

-- One window: start the profiler, let it run (firing a tear every 8 updates
-- at the enemies when asked), then log the totals and the heaviest handlers.
local function window(plan, label, firing, tables)
    plan.act(function(_, ctx)
        ctx.roomAge = Game():GetRoom():GetFrameCount()
        local thor = ConchBlessing.thor._test
        ctx.openings, ctx.volleys = thor.openings(), thor.volleys()
        ctx.handlers = tables and Profiler.startTables(tables()) or Profiler.start()
        ctx.updates = 0
    end)
    plan.waitUntil(function(player, ctx)
        ctx.updates = ctx.updates + 1
        if ctx.given then keepInside(ctx) end
        if firing and ctx.updates % 8 == 0 then
            player:FireTear(player.Position, Vector(0, -12), false, true, false)
        end
        return ctx.updates >= WINDOW, ctx.updates .. " updates"
    end, WINDOW + 5, label)
    plan.act(function(_, ctx)
        Profiler.stop()
        local top, total, clockName = Profiler.report()
        ctx.report = { top = top, total = total, clock = clockName }
        -- One damage event can reach many different handlers. Report the
        -- busiest single post-damage handler rather than adding them up.
        if firing then
            local maxCalls = 0
            for _, row in ipairs(top) do
                if row.label:find("@MC_POST_ENTITY_TAKE_DMG", 1, true) then
                    maxCalls = math.max(maxCalls, row.calls)
                end
            end
            local thor = ConchBlessing.thor._test
            ctx.report.combat = string.format("openings=%d volleys=%d max post-damage calls=%d",
                thor.openings() - ctx.openings, thor.volleys() - ctx.volleys, maxCalls)
        end
    end)
    -- A transition can silently turn a combat window into an empty room.
    -- Check outside the profiler so the validation is not timed.
    plan.require(label .. " stayed in the measured room with its targets", function(_, ctx)
        local level, room = Game():GetLevel(), Game():GetRoom()
        local alive = 0
        for _, ref in ipairs(ctx.enemies or {}) do
            local npc = ref.Ref
            if npc and npc:Exists() and not npc:IsDead() then alive = alive + 1 end
        end
        local expected = firing and ENEMIES or 0
        local index = level:GetCurrentRoomIndex()
        local age = room:GetFrameCount()
        local ok = ctx.roomIndex == index and age >= ctx.roomAge + WINDOW and alive == expected
        return ok, string.format("room %d -> %d, room age %d -> %d, targets %d/%d",
            ctx.roomIndex, index, ctx.roomAge, age, alive, expected)
    end)
    if firing then
        plan.note(label .. " combat activity", function(_, ctx) return ctx.report.combat end)
    end
    plan.note(label, function(_, ctx)
        local r = ctx.report
        return string.format("this mod %.3f ms per update over %d updates (%d handlers wrapped, %s); %d entities, %d players",
            r.total / ctx.updates, ctx.updates, ctx.handlers or 0, r.clock, #Isaac.GetRoomEntities(), Game():GetNumPlayers())
    end)
    for i = 1, TOP do
        plan.note(label .. " #" .. i, function(_, ctx)
            local row = ctx.report.top[i]
            if not row then return "-" end
            return string.format("%.4f ms/update, %d calls (%.2f us/call): %s", row.ms / ctx.updates, row.calls,
                row.calls > 0 and row.ms * 1000 / row.calls or 0, row.label)
        end)
    end
end

local function build(plan)
    plan.require("callback profiler available", function()
        return Profiler.available() or nil, "needs Isaac.GetCallbacks"
    end)
    plan.wait(30)
    plan.act(function(_, ctx) ctx.roomIndex = Game():GetLevel():GetCurrentRoomIndex() end)
    window(plan, "plain", false)
    plan.act(function(_, ctx) spawnEnemies(ctx) end)
    plan.wait(30)
    window(plan, "enemies", true)
    plan.act(function(player, ctx)
        ctx.given = {}
        for _, row in ipairs(released("collectible")) do
            player:AddCollectible(row.id, 0, false)
            ctx.given[#ctx.given + 1] = row.key
        end
        if type(player.AddSmeltedTrinket) == "function" then
            for _, row in ipairs(released("trinket")) do
                player:AddSmeltedTrinket(row.id, false)
                ctx.given[#ctx.given + 1] = row.key
            end
        end
    end)
    plan.note("given", function(_, ctx) return #ctx.given .. " items: " .. table.concat(ctx.given, ",") end)
    -- The items themselves can produce explosions even when every NPC has
    -- zero contact damage. A hit pauses the time trinkets, can knock a player
    -- into a door and can end the run. Protect the extra player as well.
    -- Apply outside measured windows, only in this isolated benchmark.
    plan.wait(5)
    plan.act(function()
        for i = 0, Game():GetNumPlayers() - 1 do
            Isaac.GetPlayer(i):SetMinDamageCooldown(WINDOW * 3 + 100)
        end
    end)
    settle(plan, 55)
    window(plan, "all items, enemies", true)
    plan.act(function(_, ctx) removeEnemies(ctx) end)
    settle(plan, 30)
    window(plan, "all items, empty room", false)
    -- inside the heaviest item modules: their namespace functions, inclusive
    window(plan, "item functions", false, function()
        return { kronos = ConchBlessing.kronos, dragon = ConchBlessing.dragon,
            neglect = ConchBlessing.hemispatialneglect, realeyes = ConchBlessing.realeyes }
    end)
    plan.note("player position corrections near exits", function(_, ctx) return ctx.corrections or 0 end)
end

-- Time the same physical bolts in a single synchronous damage window.
-- No profiler around individual callbacks here: nested work counts once.
local function lightning(plan)
    plan.require("water control and applied damage", function()
        local room = Game():GetRoom()
        return (type(room.SetWaterAmount) == "function" and type(room.HasWater) == "function"
            and type(ModCallbacks.MC_POST_ENTITY_TAKE_DMG) == "number") or nil, "requires REPENTOGON"
    end)
    plan.act(function(player, ctx)
        for _, key in ipairs({"MJOLNIR", "SOFLAM", "VOID_DAGGER", "KRONOS", "TIGER"}) do
            player:AddCollectible(ConchBlessing.ItemData[key].id, 0, false)
        end
        player:AddTrinket(ConchBlessing.ItemData.WRONG_ANSWER_NOTE.id, false)
        player:SetMinDamageCooldown(300)
        spawnEnemies(ctx)
        Game():GetRoom():SetWaterAmount(0)
    end)
    plan.wait(6)
    for _, wet in ipairs({false, true}) do
        local label = wet and "wet" or "dry"
        if wet then
            plan.act(function() Game():GetRoom():SetWaterAmount(1) end)
            plan.wait(1)
        end
        plan.require(label .. " ten live targets", function(_, ctx)
            local targets = {}
            for i, ref in ipairs(ctx.enemies) do
                local e = ref.Ref
                if e and e:Exists() and e:IsActiveEnemy(false) and e:IsVulnerableEnemy() then
                    targets[i] = e:ToNPC()
                else return false, "target unavailable " .. i end
            end
            ctx.targets = targets
            return #targets == ENEMIES and Game():GetRoom():HasWater() == wet, "targets=" .. #targets
        end)
        local rounds = 12
        plan.act(function(player, ctx)
            local mj = ConchBlessing.mjolnir
            local targets, before = ctx.targets, {}
            for i, npc in ipairs(targets) do before[i] = npc.HitPoints end
            -- Base bolt = 3x. Normalise to ten HP so each shock costs exactly
            -- one even at high dummy HP, independent of floating-point rounding.
            local scale = 10 / (3 * player.Damage)
            H.recordPlayerHits(true)
            local start = Isaac.GetTime()
            for _=1,rounds do
                for _, npc in ipairs(targets) do mj.strike(player, npc, scale, nil, true) end
            end
            ctx.elapsed = Isaac.GetTime() - start
            ctx.before, ctx.hits = before, H.playerHits()
            H.recordPlayerHits(false)
            H.isolateAttack(nil) -- remove spawned lasers before the next update
        end)
        -- TakeDamage settles HP on the engine update after the callback.
        plan.wait(2)
        plan.check(label .. " all direct hits and every separate water hit", function(_, ctx)
            local targets, before, elapsed = ctx.targets, ctx.before, ctx.elapsed
            local direct, shock = {}, {}
            for _, hit in ipairs(ctx.hits) do
                local counts = hit.amount == 10 and direct or hit.amount == 1 and shock
                if not counts or hit.flags & DamageFlag.DAMAGE_IGNORE_ARMOR == 0 then
                    return false, "unexpected amount or armor flags " .. hit.amount .. "/" .. hit.flags
                end
                counts[hit.hash] = (counts[hit.hash] or 0) + 1
            end
            local expected = rounds * (10 + (wet and #targets or 0))
            local expectedHits = rounds * #targets * (wet and #targets + 1 or 1)
            local loss, ok = {}, #ctx.hits == expectedHits
            for i, npc in ipairs(targets) do
                loss[i] = before[i] - npc.HitPoints
                local key = GetPtrHash(npc)
                if math.abs(loss[i] - expected) > 0.01 or direct[key] ~= rounds
                    or (shock[key] or 0) ~= (wet and rounds * #targets or 0) then ok = false end
            end
            return ok, string.format("%d bolts in %d ms, hits %d/%d, HP loss expected %d each, actual %s",
                rounds * #targets, elapsed, #ctx.hits, expectedHits, expected, table.concat(loss, "/"))
        end)
    end
end

TestBench.register({ command = "cb test perf lightning", tag = "PerfLightning", duration = "a few seconds",
    restartCommand = "restart 0", build = lightning, cleanup = function(ctx) H.recordPlayerHits(false); removeEnemies(ctx) end })

TestBench.register({ command = "cb test perf", tag = "PerfProbe", duration = "about one minute",
    restartCommand = "restart 0", build = build,
    cleanup = function(ctx) Profiler.stop(); removeEnemies(ctx) end })

return {}
