local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- How old each held copy of an item is, counted in rooms cleared since that
-- copy was picked up (user decision 2026-12-01 for Aging Curve and Infant
-- Regression: an item ages from its own pickup, not with the floor).
--
-- A tracker keeps one age per copy in the holder's run save (`<key>.ages`,
-- oldest first), and beside it the rooms each copy has seen cleared
-- (`<key>.rooms`, which only ever grows, while an age may run backward), so
-- Continue and Glowing Hourglass keep them. The list follows
-- the copies held whenever it is read: a new copy joins at age 0, a lost copy
-- takes the newest age with it, and losing every copy forgets the record, so
-- a later pickup starts fresh. A room clear (MC_PRE_SPAWN_CLEAN_AWARD, which
-- the item modules hand on) moves every copy of every holder by the step the
-- tracker's owner gives for that player, +1 normally. Nothing is read or
-- written before this run's game start (or a mid-run luamod's POST_DATA_LOAD),
-- because SaveManager may still expose the previous run's table before then.
local SaveManager = ConchBlessing.SaveManager or require("scripts.lib.save_manager")

local CopyAges = {}
local trackers = {}
local started = false

local function ready()
    return started and SaveManager ~= nil and (type(SaveManager.IsLoaded) ~= "function" or SaveManager.IsLoaded())
end
CopyAges.ready = ready

-- A co-op ghost does not act for its items.
local function acting(player)
    if not player or not player:Exists() then return false end
    return not (type(player.IsCoopGhost) == "function" and player:IsCoopGhost())
end

local function evaluate(player, flags)
    player:AddCacheFlags(flags)
    player:EvaluateItems()
end

-- Every holder of every tracker evaluates its stats again.
local function refreshAll()
    local game = Game()
    for i = 0, game:GetNumPlayers() - 1 do
        local player = Isaac.GetPlayer(i)
        if player then
            for _, tracker in ipairs(trackers) do
                if tracker.id > 0 and player:GetCollectibleNum(tracker.id) > 0 then evaluate(player, tracker.flags) end
            end
        end
    end
end

--- A tracker for one collectible: `spec.key` (the run-save key), `spec.id`,
--- `spec.flags` (the cache flags its stats are evaluated on).
function CopyAges.new(spec)
    local tracker = { key = spec.key, id = tonumber(spec.id) or -1, flags = spec.flags or 0 }

    -- This player's record, its lists following the copies held; nil before
    -- the save is ready or while no copy is held (the record is then dropped).
    local function record(player)
        if tracker.id <= 0 or not player or not ready() then return nil end
        local save = SaveManager.GetRunSave(player)
        if type(save) ~= "table" then return nil end
        local copies = player:GetCollectibleNum(tracker.id)
        if copies <= 0 then
            save[tracker.key] = nil
            return nil
        end
        local data = save[tracker.key]
        if type(data) ~= "table" or type(data.ages) ~= "table" then
            data = { ages = {} }
            save[tracker.key] = data
        end
        if type(data.rooms) ~= "table" then data.rooms = {} end
        local ages, rooms = data.ages, data.rooms
        for i = 1, #ages do
            ages[i] = tonumber(ages[i]) or 0
            rooms[i] = tonumber(rooms[i]) or math.max(0, ages[i])
        end
        while #ages < copies do ages[#ages + 1] = 0; rooms[#ages] = 0 end
        while #ages > copies do ages[#ages] = nil end
        while #rooms > #ages do rooms[#rooms] = nil end
        return data
    end

    --- This player's ages, one per copy held, oldest first (nil while none).
    function tracker.ages(player)
        local data = record(player)
        return data and data.ages
    end

    --- The rooms each copy this player holds has seen cleared, in the same
    --- order (nil while none). Unlike an age it never runs backward.
    function tracker.rooms(player)
        local data = record(player)
        return data and data.rooms
    end

    --- Every copy this player holds grows `step` rooms older (younger when
    --- negative); their stats are evaluated again. Returns the ages.
    function tracker.advance(player, step)
        if not acting(player) then return nil end
        local data = record(player)
        if not data then return nil end
        for i = 1, #data.ages do
            data.ages[i] = data.ages[i] + step
            data.rooms[i] = data.rooms[i] + 1
        end
        evaluate(player, tracker.flags)
        return data.ages
    end

    --- A room was cleared: every holder ages by `stepOf(player)` (1 when nil).
    function tracker.roomCleared(stepOf)
        local game = Game()
        for i = 0, game:GetNumPlayers() - 1 do
            local player = Isaac.GetPlayer(i)
            if player and tracker.id > 0 and player:GetCollectibleNum(tracker.id) > 0 then
                tracker.advance(player, stepOf and stepOf(player) or 1)
            end
        end
    end

    trackers[#trackers + 1] = tracker
    return tracker
end

local function onGameStarted()
    started = true
    -- a Continue's first cache pass ran before the run save was readable
    refreshAll()
end

local function onGameExit()
    started = false
end

ConchBlessing:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, onGameStarted)
ConchBlessing:AddCallback(ModCallbacks.MC_PRE_GAME_EXIT, onGameExit)
do
    local sm, mod = SaveManager, ConchBlessing.originalMod
    if sm and mod and mod.__SAVEMANAGER_UNIQUE_KEY and sm.SaveCallbacks and sm.SaveCallbacks.POST_DATA_LOAD then
        -- a luamod reload in the middle of a run never sees game start
        mod:AddCallback(sm.SaveCallbacks.POST_DATA_LOAD, function(_, _, isLuamod)
            if isLuamod then onGameStarted() end
        end)
    end
end

CopyAges._test = {
    setStarted = function(value) started = value and true or false end,
    trackers = function() return trackers end,
}

return CopyAges
