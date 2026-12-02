local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- 패치노트 (Patch Notes): the lifecycle contract and its cases. Every new floor
-- is a real one (the `stage` command, MC_POST_NEW_LEVEL), every copy enters and
-- leaves through the engine's own inventory, and every check reads the
-- player's displayed stats against the stats the case began with. The
-- expected numbers are the design (2026-12-02), written out here rather than
-- read from the module: a buff x1.2 and a nerf x0.8 for every change that
-- still applies, luck included like every stat (so Isaac's luck of 0 stays
-- 0), speed kept under the engine's 2.0. A
-- special patch is named through the module's test hook before the floor
-- starts; its stats still come from the floor's seed.
local S = require("scripts.dev.item_scenarios")
local H = require("scripts.dev.item_test_support")
local C = {}

local function N() return ConchBlessing.patchNotes end
local STATS = { "Damage", "Tears", "Range", "Speed", "ShotSpeed", "Luck" }
local SHOWN = { Damage = "Damage", Tears = "Tears", Range = "Range", Speed = "Speed", ShotSpeed = "ShotSpeed",
    Luck = "Luck" }
local SPEED_CAP = 2

local function give(player, id, copies)
    while player:GetCollectibleNum(id) < copies do player:AddCollectible(id, 0, false) end
    while player:GetCollectibleNum(id) > copies do player:RemoveCollectible(id) end
end

local function requireModule(plan)
    plan.require("Patch Notes module ready", function()
        return N() and N()._test and true or nil, "module missing"
    end)
end

-- What the record's changes that still apply make of each stat, from the
-- design's numbers: one multiplier per stat.
local function expected(record)
    local out = { Damage = 1, Tears = 1, Range = 1, Speed = 1, ShotSpeed = 1, Luck = 1 }
    for _, change in ipairs(record and record.changes or {}) do
        if change.active then out[change.stat] = out[change.stat] * (change.dir > 0 and 1.2 or 0.8) end
    end
    return out
end

local function list(record)
    local out = {}
    for _, change in ipairs(record and record.changes or {}) do
        if change.active then out[#out + 1] = change.stat .. (change.dir > 0 and "+" or "-") end
    end
    return table.concat(out, " ")
end

-- The displayed stats against the case's start and the record (`held`: the
-- patches apply; otherwise every stat is back where it began).
local function expectStats(plan, label, held)
    plan.check(label, function(player, ctx)
        local now, base = H.stats(player), ctx.base
        local record = N().record(player, false)
        local want = held and expected(record) or expected(nil)
        local ok, parts = true, {}
        for _, stat in ipairs(STATS) do
            local got, target
            if stat == "Luck" then
                got, target = now.Luck, base.Luck * want.Luck
            elseif stat == "Speed" then
                got, target = now.Speed, math.min(base.Speed * want.Speed, SPEED_CAP)
            else
                got, target = now[SHOWN[stat]] / base[SHOWN[stat]], want[stat]
            end
            if math.abs(got - target) > 0.003 then ok = false end
            parts[#parts + 1] = string.format("%s %.4f (want %.4f)", stat, got, target)
        end
        return ok, table.concat(parts, " ") .. " | patches: " .. list(record)
    end)
end

-- The next floor's patch, through the real new floor.
local function floor(plan, kind)
    plan.act(function(_, ctx)
        ctx.stage = (ctx.stage or 1) + 1
        if kind then N()._test.force(kind) end
    end)
    plan.act(function(_, ctx) Isaac.ExecuteCommand("stage " .. ctx.stage) end)
    plan.waitUntil(function(_, ctx) return Game():GetLevel():GetStage() == ctx.stage end, 180, "real new floor")
    plan.wait(6)
end

-- Patches written straight into the record (a fixture), then synced.
local function preset(plan, changes)
    plan.act(function(player)
        local record = N().record(player, true)
        for _, row in ipairs(changes) do
            record.changes[#record.changes + 1] = { stat = row[1], dir = row[2], active = true }
            record.floors[#record.floors + 1] = { kind = "patch", added = { #record.changes }, toggled = {} }
        end
        N()._test.sync(player)
    end)
    plan.wait(2)
end

local function lastKind(player)
    local record = N().record(player, false)
    local last = record and record.floors[#record.floors]
    return last and last.kind
end

local function expectKind(plan, kind)
    plan.check("the floor's patch is " .. kind, function(player)
        local got = lastKind(player)
        return got == kind, "kind " .. tostring(got)
    end)
end

-- The lifecycle: picking it up patches nothing; the first patch comes with
-- the next floor.
C.PATCH_NOTES = { stage = function(plan, id, n)
    requireModule(plan)
    plan.check(n > 0 and "picked up: no patch until the next floor" or "without it every stat is back", function(player, ctx)
        return H.sameStats(player, ctx.base)
    end)
end }

-- Three real floors: each patches its holder (two changes for an ordinary
-- patch), the stats follow every change that still applies, and the notes
-- show after the floor's own banner.
S.add("PATCH_NOTES", "floors", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player) give(player, id, 1) end)
    plan.wait(2)
    for i = 1, 3 do
        floor(plan, i == 1 and "patch" or nil)
        if i == 1 then
            plan.check("the first floor brings an ordinary patch of two different stats", function(player)
                local record = N().record(player, false)
                local last = record and record.floors[#record.floors]
                local a = last and record.changes[last.added[1]]
                local b = last and record.changes[last.added[2]]
                return last ~= nil and #last.added == 2 and a.stat ~= b.stat, list(record)
            end)
        end
        expectStats(plan, "after floor " .. i .. " the stats follow the patches", true)
    end
    plan.waitUntil(function() return #N()._test.banners() == 0 end, 300, "the notes shown")
    plan.check("the notes name the version and the patch", function(player)
        local banner = N()._test.lastBanner()
        local record = N().record(player, false)
        return banner ~= nil and banner.title:find(string.format("%d.%d", record.season, record.minor), 1, true) ~= nil,
            banner and (banner.title .. " / " .. banner.line) or "none"
    end)
end)

-- Every special patch the user listed, through a real new floor.
S.add("PATCH_NOTES", "specials", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player) give(player, id, 1) end)
    plan.wait(2)
    -- hotfix: the latest nerf is cancelled
    preset(plan, { { "Tears", -1 }, { "Range", 1 }, { "Damage", -1 } })
    floor(plan, "hotfix")
    expectKind(plan, "hotfix")
    plan.check("hotfix cancels the latest nerf (Damage) and keeps the rest", function(player)
        local got = list(N().record(player, false))
        return got == "Tears- Range+", got
    end)
    expectStats(plan, "the stats after the hotfix", true)
    -- working as intended: the latest nerf once more
    floor(plan, "intended")
    expectKind(plan, "intended")
    plan.check("working as intended nerfs Tears again", function(player)
        local got = list(N().record(player, false))
        return got == "Tears- Range+ Tears-", got
    end)
    expectStats(plan, "the stats after working as intended", true)
    -- rollback: the floor before is undone
    floor(plan, "rollback")
    expectKind(plan, "rollback")
    plan.check("rollback undoes working as intended", function(player)
        local got = list(N().record(player, false))
        return got == "Tears- Range+", got
    end)
    -- balance: the highest goes down, the lowest goes up
    floor(plan, "balance")
    expectKind(plan, "balance")
    plan.check("balance changes lower Range and raise Tears", function(player)
        local got = list(N().record(player, false))
        return got == "Tears- Range+ Range- Tears+", got
    end)
    expectStats(plan, "the stats after the balance changes", true)
    -- big update: four stats
    floor(plan, "big_update")
    expectKind(plan, "big_update")
    plan.check("a big update patches four different stats", function(player)
        local record = N().record(player, false)
        local last = record.floors[#record.floors]
        local seen, ok = {}, #last.added == 4
        for _, index in ipairs(last.added) do
            local stat = record.changes[index].stat
            if seen[stat] then ok = false end
            seen[stat] = true
        end
        return ok, list(record)
    end)
    expectStats(plan, "the stats after the big update", true)
    -- emergency maintenance: no patch, 5 coins, bombs and keys
    plan.act(function(player, ctx)
        ctx.pickups = { player:GetNumCoins(), player:GetNumBombs(), player:GetNumKeys() }
        ctx.before = list(N().record(player, false))
    end)
    floor(plan, "maintenance")
    expectKind(plan, "maintenance")
    plan.check("emergency maintenance patches nothing and gives 5 coins, bombs and keys", function(player, ctx)
        local p = ctx.pickups
        local ok = player:GetNumCoins() == p[1] + 5 and player:GetNumBombs() == p[2] + 5 and player:GetNumKeys() == p[3] + 5
            and list(N().record(player, false)) == ctx.before
        return ok, string.format("coins %d->%d bombs %d->%d keys %d->%d", p[1], player:GetNumCoins(), p[2],
            player:GetNumBombs(), p[3], player:GetNumKeys())
    end)
    -- season reset: every patch deleted
    floor(plan, "season_reset")
    expectKind(plan, "season_reset")
    plan.check("season reset deletes every patch and starts season 2", function(player)
        local record = N().record(player, false)
        return list(record) == "" and record.season == 2 and record.minor == 0, list(record) .. " season " .. record.season
    end)
    expectStats(plan, "after the season reset every stat is back", true)
end)

-- Bug fix removes the floor's curses: the new floor is given a curse first
-- (MC_POST_CURSE_EVAL), then the patch lifts it.
local curseFixture = false
local curseHooked = false
S.add("PATCH_NOTES", "bug_fix", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player, ctx)
        if not curseHooked then
            curseHooked = true
            ConchBlessing:AddCallback(ModCallbacks.MC_POST_CURSE_EVAL, function(_, curses)
                if curseFixture then return curses | LevelCurse.CURSE_OF_DARKNESS end
            end)
        end
        curseFixture = true
        ctx.cleanupFns = ctx.cleanupFns or {}
        ctx.cleanupFns[#ctx.cleanupFns + 1] = function() curseFixture = false end
        give(player, id, 1)
    end)
    plan.wait(2)
    floor(plan, "bug_fix")
    plan.act(function() curseFixture = false end)
    expectKind(plan, "bug_fix")
    plan.check("bug fix leaves the floor without curses", function()
        local curses = Game():GetLevel():GetCurses()
        return curses == 0, "curses " .. tostring(curses)
    end)
end)

-- A floor passed without it brings no patch; losing it takes every patch's
-- stats away and holding it again brings them back.
S.add("PATCH_NOTES", "loss", { conditions = true }, function(plan, id)
    requireModule(plan)
    preset(plan, {})
    floor(plan, nil)
    plan.check("a floor passed without it brings no patch", function(player)
        local record = N().record(player, false)
        return #record.floors == 0, tostring(#record.floors) .. " floors"
    end)
    plan.act(function(player) give(player, id, 1) end)
    plan.wait(2)
    floor(plan, "patch")
    expectStats(plan, "holding it, the patch applies", true)
    plan.act(function(player) give(player, id, 0) end)
    plan.wait(4)
    expectStats(plan, "without it every stat is back", false)
    plan.act(function(player) give(player, id, 1) end)
    plan.wait(4)
    expectStats(plan, "held again, the patches are back", true)
end)

return C
