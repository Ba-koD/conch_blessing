local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/items/aging_curve.md (read before changing this file)
-- 에이징 커브 (Aging Curve), the Magic Conch's neutral answer to Growth Hormones
-- (user decision 2026-11-24). Growth Hormones gives the same stats all run;
-- this gives a player's prime at once and spends it as they go. Since the
-- user's change of 2026-12-01 it ages from its own pickup, one room cleared at
-- a time, rather than with the floor: a copy picked up late is a new prime.
-- Per copy at age a (rooms cleared since that copy was picked up), the
-- user's numbers of 2026-12-01: damage 10 - 0.2a, tears 5 - 0.1a (shots a
-- second), range 5 - 0.1a tiles, shot speed and speed 1 - 0.02a, nothing at 50
-- rooms (about the end of Depths I, measured with `cb test aging_curve
-- room_data`) and below nothing after it; luck +0.1 a room after the 30th
-- room (the veteran's know-how). The item sets no floor of its own:
-- the user leaves the lowest values to the engine. Copies each count their own
-- age and add up. While its holder also holds Infant Regression, the clock
-- runs backward: every room cleared makes each copy a room younger, so the
-- stats climb past the prime with no cap, while luck keeps rising with the
-- rooms cleared. Base API only.
local CopyAges = require("scripts.lib.copy_ages")

local M = {}
ConchBlessing.agingCurve = M

local ID = Isaac.GetItemIdByName("Aging Curve")
local INFANT_REGRESSION = Isaac.GetItemIdByName("Infant Regression")

M.data = {
    -- Per copy at its pickup (range in TearRange units: 40 is a tile).
    prime = { damage = 10, tears = 5, speed = 1, range = 200, shotSpeed = 1 },
    -- Per copy, lost each room cleared: nothing after 50 rooms.
    perRoom = { damage = 0.2, tears = 0.1, speed = 0.02, range = 4, shotSpeed = 0.02 },
    luckFrom = 30,        -- rooms before luck starts to rise (user change 2026-12-01: was 20)
    luckPerRoom = 0.1,
}

-- One entry per stat: StatsAPI's table and the cache flag it is evaluated on.
local RULES = {
    { field = "damage", flag = CacheFlag.CACHE_DAMAGE },
    { field = "tears", flag = CacheFlag.CACHE_FIREDELAY },   -- shots per second
    { field = "speed", flag = CacheFlag.CACHE_SPEED },
    { field = "range", flag = CacheFlag.CACHE_RANGE },
    { field = "shotSpeed", flag = CacheFlag.CACHE_SHOTSPEED },
    { field = "luck", flag = CacheFlag.CACHE_LUCK },
}
local ALL_FLAGS = 0
for _, rule in ipairs(RULES) do ALL_FLAGS = ALL_FLAGS | rule.flag end

local ages = CopyAges.new({ key = "agingCurve", id = ID, flags = ALL_FLAGS })

-- ------------------------------------------------------------------ pure rules
-- The change of `field` one copy gives at `age` rooms; luck follows the rooms
-- that copy has seen cleared instead, which never run backward (user decision
-- 2026-12-01: with Infant Regression the stats climb and luck keeps rising).
local function amount(field, age, rooms)
    local d = M.data
    age = tonumber(age) or 0
    if field == "luck" then return math.max(0, (tonumber(rooms) or age) - d.luckFrom) * d.luckPerRoom end
    return (d.prime[field] or 0) - (d.perRoom[field] or 0) * age
end

-- The change of `field` every copy gives together, one age (and room count)
-- per copy.
local function total(field, list, rooms)
    local sum = 0
    for i, age in ipairs(list or {}) do sum = sum + amount(field, age, rooms and rooms[i]) end
    return sum
end

-- Rooms a cleared room adds to each copy: one, or one back while Infant
-- Regression is held too.
local function stepFor(holdsInfant)
    return holdsInfant and -1 or 1
end

local function holdsInfant(player)
    return INFANT_REGRESSION > 0 and player:GetCollectibleNum(INFANT_REGRESSION) > 0
end

--- This player's ages, one per copy (nil while none is held or before the run
--- save is ready).
function M.ages(player)
    return ages.ages(player)
end

-- ------------------------------------------------------------------ callbacks
function M.onEvaluateCache(_, player, flag)
    if ID <= 0 or not player or flag & ALL_FLAGS == 0 then return end
    local list = ages.ages(player) -- also forgets the record once no copy is held
    if not list then return end
    for _, rule in ipairs(RULES) do
        if flag == rule.flag then
            local value = total(rule.field, list, ages.rooms(player))
            local stat = ConchBlessing.stats and ConchBlessing.stats[rule.field]
            if value ~= 0 and stat and stat.applyAddition then stat.applyAddition(player, value, nil) end
            return
        end
    end
end

-- A room was cleared (MC_PRE_SPAWN_CLEAN_AWARD): every holder's copies age a
-- room, or grow a room younger with Infant Regression. Returns nothing so
-- the room's reward is left alone.
function M.onRoomClear()
    if ID <= 0 then return end
    ages.roomCleared(function(player) return stepFor(holdsInfant(player)) end)
end

M._test = {
    amount = amount,
    total = total,
    stepFor = stepFor,
    rules = RULES,
    tracker = ages,
}

return M
