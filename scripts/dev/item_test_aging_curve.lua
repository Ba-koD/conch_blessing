local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- 에이징 커브 (Aging Curve) and 유아 퇴행 (Infant Regression): their lifecycle
-- contracts and cases. Every copy enters and leaves through the engine's own
-- inventory, every room clear is the engine's own (a real kill in an
-- uncleared room, or Room:SpawnClearAward, which runs the same
-- MC_PRE_SPAWN_CLEAN_AWARD), and every check reads the player's displayed
-- stats against the stats the case began with. The expected numbers are the
-- design (2026-12-01), written out here rather than read from the modules:
-- Aging Curve per copy at age a (rooms cleared since that copy's pickup)
-- damage 10 - 0.2a, tears 5 - 0.1a, range 5 - 0.1a tiles, shot speed and
-- speed 1 - 0.02a, luck 0.1 a room past 30 rooms (the engine keeps speed at
-- 2.0 at most, so the speed expected is capped there); Infant Regression's
-- stages by the rooms cleared since its oldest copy's pickup: child tears
-- x1.25, damage x0.9, size x0.9; toddler from the 25th room x1.6, x0.75, x0.8;
-- newborn from the 50th x2, x0.6, x0.7; with both held, Aging Curve's copies
-- grow a room younger with every clear.
local S = require("scripts.dev.item_scenarios")
local H = require("scripts.dev.item_test_support")
local C = {}

local function A() return ConchBlessing.agingCurve end
local function I() return ConchBlessing.infantRegression end

local STATS = { "Damage", "Tears", "Range", "Luck", "Speed", "ShotSpeed" }
local SPEED_CAP = 2

-- Aging Curve's share of each displayed stat for one copy at `age` rooms;
-- its luck follows the rooms it has seen cleared (`rooms`, the age when nil),
-- which keep rising while Infant Regression turns the age back.
local function aging(age, rooms)
    return { Damage = 10 - 0.2 * age, Tears = 5 - 0.1 * age, Range = 5 - 0.1 * age,
        Speed = 1 - 0.02 * age, ShotSpeed = 1 - 0.02 * age, Luck = math.max(0, (rooms or age) - 30) * 0.1 }
end

-- Infant Regression's stages: tears, damage and size multipliers.
local STAGES = {
    child = { tears = 1.25, damage = 0.9, size = 0.9 },
    toddler = { tears = 1.6, damage = 0.75, size = 0.8 },
    newborn = { tears = 2, damage = 0.6, size = 0.7 },
}

-- The expected share of every stat for Aging Curve copies at `agingAges`.
local function expected(agingAges, agingRooms)
    local out = { Damage = 0, Tears = 0, Range = 0, Luck = 0, Speed = 0, ShotSpeed = 0 }
    for i, age in ipairs(agingAges or {}) do
        for stat, value in pairs(aging(age, agingRooms and agingRooms[i])) do out[stat] = out[stat] + value end
    end
    return out
end

local function give(player, id, copies)
    while player:GetCollectibleNum(id) < copies do player:AddCollectible(id, 0, false) end
    while player:GetCollectibleNum(id) > copies do player:RemoveCollectible(id) end
end

local function describe(share, want)
    local parts = {}
    for _, stat in ipairs(STATS) do
        parts[#parts + 1] = string.format("%s %+.4f (want %+.4f)", stat, share[stat] or 0, want[stat] or 0)
    end
    return table.concat(parts, " ")
end

local function list(ages)
    local out = {}
    for i, age in ipairs(ages or {}) do out[i] = tostring(age) end
    return "{" .. table.concat(out, ",") .. "}"
end

-- The stats now, less the stats the case began with, against the design.
local function expectShare(plan, label, agingAges, agingRooms)
    plan.check(label, function(player, ctx)
        local now, want, ok, share = H.stats(player), expected(agingAges, agingRooms), true, {}
        -- the engine's speed cap: Isaac's 1.0 plus 1.0 is already 2.0
        want.Speed = math.min(ctx.base.Speed + want.Speed, SPEED_CAP) - ctx.base.Speed
        for _, stat in ipairs(STATS) do
            share[stat] = now[stat] - ctx.base[stat]
            if math.abs(share[stat] - want[stat]) > 0.002 then ok = false end
        end
        return ok, describe(share, want)
    end)
end

-- The ages a module keeps for this player, against the copies' own ages.
local function expectAges(plan, label, module, want)
    plan.check(label, function(player)
        local got = module().ages(player)
        local ok = (got and #got or 0) == #want
        for i, age in ipairs(want) do ok = ok and got and got[i] == age end
        return ok, string.format("ages %s (want %s)", got and list(got) or "none", list(want))
    end)
end

-- `count` rooms cleared through the engine's own award (its pickups are held
-- untouchable and removed so nothing is picked up), then the stats settle.
local function clearRooms(plan, count)
    plan.require("engine award API available", function()
        return type(Game():GetRoom().SpawnClearAward) == "function" or nil, "Room:SpawnClearAward"
    end)
    plan.act(function(_, ctx)
        ctx.awardCapture = H.capturePickups(nil, true)
        local room = Game():GetRoom()
        for _ = 1, count do room:SpawnClearAward() end
    end)
    plan.wait(2)
    plan.act(function(_, ctx)
        for _, row in ipairs(ctx.awardCapture and ctx.awardCapture.rows or {}) do
            if row.entity and row.entity:Exists() then row.entity:Remove() end
        end
    end)
    plan.wait(2)
end

local function requireModules(plan)
    plan.require("Aging Curve and Infant Regression modules ready", function()
        return A() and A()._test and I() and I()._test and true or nil, "module missing"
    end)
end

-- The lifecycle gives copies without clearing a room, so every copy is at its
-- prime: n copies give n times it.
C.AGING_CURVE = { stage = function(plan, id, n)
    requireModules(plan)
    local ages = {}
    for i = 1, n do ages[i] = 0 end
    expectShare(plan, n > 0 and "every copy at its prime, once per copy" or "without it no stat moves", ages)
end }

-- Infant Regression's tears, damage and size against the case's start: a
-- stage's multipliers (nil: none), the other stats unmoved.
local function expectStage(plan, label, stage)
    plan.check(label, function(player, ctx)
        local now, want = H.stats(player), stage and STAGES[stage] or { tears = 1, damage = 1, size = 1 }
        local tears, damage = now.Tears / ctx.base.Tears, now.Damage / ctx.base.Damage
        local size = player.SpriteScale.X / (ctx.baseScale or 1)
        local others = math.abs(now.Range - ctx.base.Range) < 0.002 and math.abs(now.Speed - ctx.base.Speed) < 0.002
            and math.abs(now.ShotSpeed - ctx.base.ShotSpeed) < 0.002 and math.abs(now.Luck - ctx.base.Luck) < 0.002
        local ok = math.abs(tears - want.tears) < 0.002 and math.abs(damage - want.damage) < 0.002
            and math.abs(size - want.size) < 0.002 and others
        return ok, string.format("tears x%.4f (want x%.2f) damage x%.4f (want x%.2f) size x%.4f (want x%.2f) "
            .. "hitbox %.2f, other stats %s", tears, want.tears, damage, want.damage, size, want.size, player.Size,
            others and "unmoved" or "moved")
    end)
end

local function noteBaseScale(plan)
    plan.act(function(player, ctx) ctx.baseScale = ctx.baseScale or player.SpriteScale.X end)
end

-- The lifecycle gives copies without clearing a room: every holder is a
-- child, however many copies (more change nothing).
C.INFANT_REGRESSION = { prepare = function(plan) noteBaseScale(plan) end, stage = function(plan, id, n)
    requireModules(plan)
    plan.wait(2)
    expectStage(plan, n > 0 and "a child at pickup, whatever the copies" or "without it everything is back",
        n > 0 and "child" or nil)
end }

-- One copy ages with the rooms cleared since its pickup: a real kill in an
-- uncleared room first, then the engine's award: the prime, a room older,
-- ten rooms, nothing but luck +2 at 50 rooms and below nothing at 60.
S.add("AGING_CURVE", "rooms", { conditions = true }, function(plan, id)
    requireModules(plan)
    plan.act(function(player) give(player, id, 1) end)
    plan.wait(2)
    expectShare(plan, "the prime at pickup", { 0 })
    H.clearAward(plan, true)
    plan.wait(4)
    expectAges(plan, "a real room clear is a room older", A, { 1 })
    expectShare(plan, "one room cleared", { 1 })
    clearRooms(plan, 9)
    expectShare(plan, "ten rooms cleared", { 10 })
    clearRooms(plan, 40)
    expectAges(plan, "fifty rooms", A, { 50 })
    expectShare(plan, "fifty rooms: nothing but luck +2", { 50 })
    clearRooms(plan, 10)
    expectShare(plan, "sixty rooms: below nothing, luck +3", { 60 })
end)

-- Copies count their own rooms: a second copy picked up late is a new prime,
-- losing one takes the newest, and losing every copy forgets the record so
-- the next pickup starts fresh.
S.add("AGING_CURVE", "copies", { conditions = true }, function(plan, id)
    requireModules(plan)
    plan.act(function(player) give(player, id, 1) end)
    plan.wait(2)
    clearRooms(plan, 10)
    plan.act(function(player) give(player, id, 2) end)
    plan.wait(2)
    expectAges(plan, "a copy picked up later starts at its prime", A, { 10, 0 })
    expectShare(plan, "an old copy and a new one add up", { 10, 0 })
    clearRooms(plan, 10)
    expectShare(plan, "both copies age", { 20, 10 })
    plan.act(function(player) give(player, id, 1) end)
    plan.wait(2)
    expectAges(plan, "a lost copy takes the newest age", A, { 20 })
    expectShare(plan, "one copy left", { 20 })
    plan.act(function(player) give(player, id, 0) end)
    plan.wait(2)
    expectShare(plan, "without it no stat moves", {})
    plan.act(function(player) give(player, id, 1) end)
    plan.wait(2)
    expectAges(plan, "picked up again: a new prime", A, { 0 })
    expectShare(plan, "the prime again", { 0 })
end)

-- Infant Regression's stages follow the rooms cleared since its pickup: a
-- child up to the 24th room (one real room clear first), a toddler from the
-- 25th, a newborn from the 50th and still at the 100th; a second copy changes
-- nothing; lost and picked up again, a child.
S.add("INFANT_REGRESSION", "stages", { conditions = true }, function(plan, id)
    requireModules(plan)
    noteBaseScale(plan)
    plan.act(function(player) give(player, id, 1) end)
    plan.wait(2)
    H.clearAward(plan, true)
    plan.wait(4)
    clearRooms(plan, 23)
    expectStage(plan, "24 rooms: still a child", "child")
    clearRooms(plan, 1)
    expectStage(plan, "the 25th room: a toddler", "toddler")
    plan.act(function(player) give(player, id, 2) end)
    plan.wait(4)
    expectStage(plan, "a second copy changes nothing", "toddler")
    clearRooms(plan, 24)
    expectStage(plan, "the 49th room: still a toddler", "toddler")
    clearRooms(plan, 1)
    expectStage(plan, "the 50th room: a newborn", "newborn")
    clearRooms(plan, 50)
    expectStage(plan, "the 100th room: still a newborn", "newborn")
    plan.act(function(player) give(player, id, 0) end)
    plan.wait(4)
    expectStage(plan, "without it everything is back", nil)
    plan.act(function(player) give(player, id, 1) end)
    plan.wait(4)
    expectStage(plan, "picked up again: a child", "child")
end)

-- The synergy: Aging Curve twenty rooms old, then Infant Regression: every
-- room cleared makes Aging Curve a room younger, past its prime with no cap,
-- while its luck keeps rising with the rooms cleared. Losing Infant
-- Regression starts the clock forward again from where it stood.
S.add("INFANT_REGRESSION", "aging_curve", { conditions = true, synergies = true }, function(plan, id)
    requireModules(plan)
    local agingId = ConchBlessing.ItemData.AGING_CURVE.id
    plan.act(function(player) give(player, agingId, 1) end)
    plan.wait(2)
    clearRooms(plan, 20)
    expectShare(plan, "Aging Curve twenty rooms old", { 20 })
    plan.act(function(player) give(player, id, 1) end)
    plan.wait(2)
    H.clearAward(plan, true)
    plan.wait(4)
    expectAges(plan, "a real room clear makes Aging Curve a room younger", A, { 19 })
    clearRooms(plan, 29)
    expectAges(plan, "thirty rooms later Aging Curve is ten rooms past its prime", A, { -10 })
    plan.note("both held (Infant Regression a toddler)", function(player)
        local s = H.stats(player)
        return string.format("Damage %.4f Tears %.4f Range %.4f Luck %.4f Speed %.4f ShotSpeed %.4f", s.Damage, s.Tears,
            s.Range, s.Luck, s.Speed, s.ShotSpeed)
    end)
    plan.act(function(player) give(player, id, 0) end)
    plan.wait(4)
    expectShare(plan, "Infant Regression gone: Aging Curve ten rooms past its prime, luck +2 for fifty rooms",
        { -10 }, { 50 })
    clearRooms(plan, 5)
    expectAges(plan, "without Infant Regression the clock runs forward again", A, { -5 })
    expectShare(plan, "Aging Curve alone, five rooms past its prime, luck +2.5 for 55 rooms", { -5 }, { 55 })
end, { "aging_curve" })

-- A measurement (run by name, user request 2026-12-01): how many rooms a run
-- clears, the number Aging Curve's curve is set by. Each floor of the main
-- path (stage 1-11: Basement to Dark Room) is read the moment it is entered,
-- from the level's room list and each room's layout (`Level:GetRooms()`,
-- `RoomDescriptor.Data.Spawns`), without visiting any room: a room is a fight
-- when its layout holds an NPC (types 10-999) that keeps the doors shut. Each
-- run of `cb test aging_curve room_data` is a new seed.
--
-- The rule was checked on 2026-12-01 by touring two floors (every room
-- entered, its enemies killed, the engine's own clear awards counted): the
-- engine's clear award came exactly once per room that was uncleared on
-- arrival, and REPENTOGON's EntityConfig CanShutDoors reads true for pickups
-- and slots too (pedestals, shop items, beggars), so only NPC types count.
local ROOM_KIND = nil

-- Entity types that never keep a room's doors shut, for a build without
-- REPENTOGON's EntityConfig (shopkeepers, fireplaces, stone grimaces, pokies,
-- stone and brimstone heads, wall huggers, gaping maws, movable TNT ...).
local NO_SHUT = { [17] = true, [33] = true, [42] = true, [44] = true, [201] = true, [202] = true, [203] = true,
    [218] = true, [235] = true, [236] = true, [291] = true, [292] = true, [804] = true, [809] = true }

-- Whether an entity of a layout keeps the doors shut until it is dead: an NPC
-- (types 10-999; pickups, slots and grid entities never do), then the
-- engine's own entity flag where REPENTOGON reads it, else the type list.
local function shutsDoors(t, v, sub)
    if t < 10 or t >= 1000 then return false end
    if EntityConfig and type(EntityConfig.GetEntity) == "function" then
        local ok, config = pcall(EntityConfig.GetEntity, t, v, sub)
        if ok and config and type(config.CanShutDoors) == "function" then
            local fine, shut = pcall(config.CanShutDoors, config)
            if fine then return shut == true end
        end
    end
    return not NO_SHUT[t]
end

-- Whether a room's layout holds a fight: some spawn spot that may hold an
-- NPC keeping the doors shut.
local function layoutFights(data)
    local spawns = data and data.Spawns
    if not spawns or type(spawns.Get) ~= "function" then return false end
    for i = 0, spawns.Size - 1 do
        local spawn = spawns:Get(i)
        local entries = spawn and tonumber(spawn.EntryCount) or 0
        for k = 0, entries - 1 do
            local entry = spawn:PickEntry((k + 0.5) / entries)
            if entry and shutsDoors(entry.Type, entry.Variant, entry.Subtype) then return true end
        end
    end
    return false
end

-- The floor's rooms read from their layouts: how many hold a fight, by kind.
local function countFloor()
    if not ROOM_KIND then
        ROOM_KIND = {}
        for name, value in pairs(RoomType) do ROOM_KIND[value] = name:gsub("^ROOM_", ""):lower() end
    end
    local level = Game():GetLevel()
    local rooms = level:GetRooms()
    local out = { rooms = 0, fights = 0, byKind = {} }
    for i = 0, rooms.Size - 1 do
        local desc = rooms:Get(i)
        if desc and desc.Data and desc.SafeGridIndex >= 0 then
            out.rooms = out.rooms + 1
            if layoutFights(desc.Data) then
                local kind = ROOM_KIND[desc.Data.Type] or tostring(desc.Data.Type)
                out.fights = out.fights + 1
                out.byKind[kind] = (out.byKind[kind] or 0) + 1
            end
        end
    end
    local labyrinth = LevelCurse and LevelCurse.CURSE_OF_LABYRINTH or 0
    out.xl = labyrinth ~= 0 and level:GetCurses() & labyrinth ~= 0
    return out
end

local function kinds(byKind)
    local list = {}
    for kind, n in pairs(byKind) do list[#list + 1] = kind .. " " .. n end
    table.sort(list)
    return table.concat(list, ", ")
end

S.add("AGING_CURVE", "room_data", { conditions = true }, function(plan)
    plan.act(function(_, ctx) ctx.total = 0 end)
    for stage = 1, 11 do
        plan.act(function() Isaac.ExecuteCommand("stage " .. stage) end)
        plan.waitUntil(function() return Game():GetLevel():GetStage() == stage end, 180, "stage " .. stage)
        plan.wait(3)
        plan.note("stage " .. stage, function(_, ctx)
            local c = countFloor()
            ctx.total = ctx.total + c.fights
            return string.format("%s%s: rooms %d, fights %d (%s), run total %d", Game():GetLevel():GetName(),
                c.xl and " [XL]" or "", c.rooms, c.fights, kinds(c.byKind), ctx.total)
        end)
    end
end)
S.rows[#S.rows].manual = true

return C
