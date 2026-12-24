local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
local mod = RegisterMod("Conch's Blessing", 1)

-- dev-only:begin
-- Dev tooling (not in the Workshop package): note which module registers each
-- callback handler, for the profiler in scripts/dev/callback_profiler.lua.
local DevOrigins = ConchBlessingOptionalRequire and ConchBlessingOptionalRequire("scripts.dev.callback_origins")
if DevOrigins then DevOrigins.install(mod) end
-- dev-only:end

local function hasStatsAPIDependency()
    local statsAPI = rawget(_G, "StatsAPI")
    return type(statsAPI) == "table"
        and type(statsAPI.stats) == "table"
        and type(statsAPI.stats.unifiedMultipliers) == "table"
end

local function hasMinimapAPIDependency()
    local minimapAPI = rawget(_G, "MinimapAPI")
    return type(minimapAPI) == "table"
        and type(minimapAPI.AddRoom) == "function"
        and type(minimapAPI.GetRoomTypeIconID) == "function"
        and type(minimapAPI.GetUnknownRoomTypeIconID) == "function"
        and type(minimapAPI.RoomTypeDisplayFlagsAdjacent) == "table"
        and type(minimapAPI.GetLevel) == "function"
        and type(minimapAPI.SetLevel) == "function"
        and type(minimapAPI.SetPlayerPosition) == "function"
        and type(minimapAPI.AddPlayerPositionCallback) == "function"
        and type(minimapAPI.AddDimensionCallback) == "function"
        and type(minimapAPI.RemovePlayerPositionCallbacks) == "function"
        and type(minimapAPI.RemoveDimensionCallbacks) == "function"
end

local STAGEAPI_MINIMAP_COMPAT_MARKER = "__ConchBlessingMinimapCompatProvider"

local function ensureStageAPIMinimapCompatibility(stageAPI)
    local minimapAPI = rawget(_G, "MinimapAPI")
    if type(stageAPI) ~= "table"
        or type(stageAPI.LoadMinimapAPICompat) ~= "function"
        or not hasMinimapAPIDependency()
    then
        return false
    end

    local bridgedProvider = rawget(stageAPI, STAGEAPI_MINIMAP_COMPAT_MARKER)
    if stageAPI.LoadedMinimapAPICompat == true
        and bridgedProvider == minimapAPI
    then
        return true
    end

    -- StageAPI normally installs this bridge during MC_POST_GAME_STARTED, but
    -- either provider can be hot-reloaded independently. Remove the provider's
    -- stable callback key before installing it so the current object has exactly
    -- one dimension callback and one player-position callback.
    local reset = pcall(function()
        minimapAPI:RemovePlayerPositionCallbacks("StageAPI")
        minimapAPI:RemoveDimensionCallbacks("StageAPI")
    end)
    if not reset then return false end
    local loaded = pcall(function()
        stageAPI.LoadMinimapAPICompat()
    end)
    if not loaded then return false end

    stageAPI.LoadedMinimapAPICompat = true
    rawset(stageAPI, STAGEAPI_MINIMAP_COMPAT_MARKER, minimapAPI)
    return true
end

local function hasStageAPIDependency()
    local stageAPI = rawget(_G, "StageAPI")
    if type(stageAPI) ~= "table" or stageAPI.Loaded ~= true then
        return false
    end

    local callbacks = type(stageAPI.Enum) == "table"
        and stageAPI.Enum.Callbacks
        or nil

    return type(stageAPI.CustomDoor) == "table"
        and type(stageAPI.SpawnCustomDoor) == "function"
        and type(stageAPI.GetCustomDoors) == "function"
        and type(stageAPI.GetCustomDoorDataAtSlot) == "function"
        and type(stageAPI.SetDoorOpen) == "function"
        and type(stageAPI.LevelMap) == "table"
        and type(stageAPI.LevelMap.AddRoom) == "function"
        and type(stageAPI.LevelMap.RemoveRoom) == "function"
        and type(stageAPI.LevelMap.SetAllRoomDoors) == "function"
        and type(stageAPI.LevelMap.AddRoomToMinimap) == "function"
        and type(stageAPI.LevelMap.Destroy) == "function"
        and type(stageAPI.LevelRoom) == "table"
        and type(stageAPI.LevelRoom.GetNextPersistentIndex) == "function"
        and type(stageAPI.CreateEmptyRoomLayout) == "function"
        and type(stageAPI.RegisterLayout) == "function"
        and type(stageAPI.GetLevelRoom) == "function"
        and type(stageAPI.SetLevelRoom) == "function"
        and type(stageAPI.GetCurrentRoom) == "function"
        and type(stageAPI.GetCurrentLevelMap) == "function"
        and type(stageAPI.InExtraRoom) == "function"
        and type(stageAPI.InOrTransitioningToExtraRoom) == "function"
        and type(stageAPI.ExtraRoomTransition) == "function"
        and type(stageAPI.CheckPersistence) == "function"
        and type(stageAPI.GetEntityPersistenceData) == "function"
        and type(stageAPI.SetEntityPersistenceData) == "function"
        and type(stageAPI.AddCallback) == "function"
        and type(stageAPI.UnregisterCallbacks) == "function"
        and type(stageAPI.SaveModData) == "function"
        and type(stageAPI.LevelMaps) == "table"
        and type(stageAPI.LevelRooms) == "table"
        and type(stageAPI.RoomsToLoad) == "table"
        and type(stageAPI.LoadMinimapAPICompat) == "function"
        and type(callbacks) == "table"
        and callbacks.POST_STAGEAPI_LOAD_SAVE ~= nil
        and (
            not hasMinimapAPIDependency()
            or ensureStageAPIMinimapCompatibility(stageAPI)
        )
end

local requiredDependencies = {
    {
        name = "StatsAPI",
        isAvailable = hasStatsAPIDependency,
        reloadCommands = {
            "luamod statsapi",
        },
    },
    {
        name = "MiniMAPI",
        isAvailable = hasMinimapAPIDependency,
        reloadCommands = {
            "luamod minimapi",
            "luamod minimapi_1978904635",
        },
    },
    {
        name = "StageAPI",
        isAvailable = hasStageAPIDependency,
        reloadCommands = {
            "luamod stageapi15",
            "luamod stageapi15_1348031964",
        },
    },
}

local function getMissingRequiredDependencies()
    local missing = {}
    for _, dependency in ipairs(requiredDependencies) do
        if not dependency.isAvailable() then
            missing[#missing + 1] = dependency
        end
    end
    return missing
end

local function getDependencyNames(dependencies)
    local names = {}
    for _, dependency in ipairs(dependencies) do
        names[#names + 1] = dependency.name
    end
    return table.concat(names, ", ")
end

local missingDependencies = getMissingRequiredDependencies()
if #missingDependencies > 0 then
    local missingDepFont = Font()
    local missingDepMessages = {
        "",
        "Conch's Blessing is disabled.",
    }
    local missingDepScale = 1.1
    local dependencyCheckInterval = 10
    local dependencyCheckTimer = 0
    local reloadIntervalFrames = 180
    local reloadTimer = 0
    local reloadAttempts = 0
    local maxReloadAttempts = 0 -- 0 = infinite retries

    local function refreshMissingDependencies()
        missingDependencies = getMissingRequiredDependencies()
        if #missingDependencies == 0 then
            missingDepMessages[1] = "Required mods detected."
        else
            missingDepMessages[1] = "Missing or incompatible required mod(s): "
                .. getDependencyNames(missingDependencies)
        end
    end

    missingDepFont:Load("font/pftempestasevencondensed.fnt")
    refreshMissingDependencies()

    local function drawCenteredMessage(text, y, color)
        local width = missingDepFont:GetStringWidth(text) * missingDepScale
        local x = (Isaac.GetScreenWidth() - width) * 0.5
        missingDepFont:DrawStringScaledUTF8(text, x, y, missingDepScale, missingDepScale, color, 0, true)
    end

    local requestedReload = false

    mod:AddCallback(ModCallbacks.MC_POST_RENDER, function()
        local centerY = Isaac.GetScreenHeight() * 0.5
        drawCenteredMessage(missingDepMessages[1], centerY - 12, KColor(1, 0.2, 0.2, 1))
        drawCenteredMessage(missingDepMessages[2], centerY + 2, KColor(1, 1, 1, 1))
    end)

    mod:AddCallback(ModCallbacks.MC_POST_UPDATE, function()
        if requestedReload then
            return
        end

        dependencyCheckTimer = dependencyCheckTimer + 1
        if dependencyCheckTimer >= dependencyCheckInterval then
            dependencyCheckTimer = 0
            refreshMissingDependencies()
            if #missingDependencies == 0 then
                requestedReload = true
                Isaac.ConsoleOutput(
                    "[ConchBlessing] Required dependencies detected. Reloading Conch's Blessing...\n"
                )
                Isaac.ExecuteCommand("luamod conch_blessing")
                Isaac.ExecuteCommand("luamod conch_blessing_3545334858")
                return
            end
        end

        reloadTimer = reloadTimer + 1
        if reloadTimer < reloadIntervalFrames then
            return
        end
        reloadTimer = 0

        if maxReloadAttempts > 0 and reloadAttempts >= maxReloadAttempts then
            return
        end

        reloadAttempts = reloadAttempts + 1
        refreshMissingDependencies()
        local missingNames = getDependencyNames(missingDependencies)
        Isaac.ConsoleOutput(
            "[ConchBlessing] Missing or incompatible required mod(s): "
                .. missingNames
                .. ". Auto-reload attempt #"
                .. tostring(reloadAttempts)
                .. "\n"
        )
        for _, dependency in ipairs(missingDependencies) do
            for _, command in ipairs(dependency.reloadCommands) do
                Isaac.ExecuteCommand(command)
            end
        end
        if reloadAttempts % 5 == 0 then
            Isaac.ConsoleOutput(
                "[ConchBlessing] Required mod(s) still unavailable: "
                    .. missingNames
                    .. "; continuing retry loop.\n"
            )
        end
    end)

    Isaac.ConsoleOutput(
        "[ConchBlessing][ERROR] Missing or incompatible required mod(s): "
            .. getDependencyNames(missingDependencies)
            .. ". Initialization blocked.\n"
    )
    return
end

local ConchBlessing_Config = require("scripts.conch_blessing_config")
local ConchBlessing_MCM = require("scripts.conch_blessing_mcm")
local isc = require("scripts.lib.isaacscript-common")
local SaveManager = require("scripts.lib.save_manager")

if DevOrigins then DevOrigins.during("scripts.lib.isaacscript-common (upgradeMod)") end -- dev-only
-- No optional IsaacScript Common features: nothing here reads the player
-- inventory or room history they offer, and grid entity collision detection
-- walked every grid entity with collision and the entities touching it on every
-- update (about 0.3 ms an update, measured 2026-11-10 with cb test perf)
-- for a callback nothing registers. The custom callbacks used here
-- (PRE_ITEM_PICKUP, POST_ITEM_PICKUP) bring the features they need themselves.
ConchBlessing = isc:upgradeMod(mod, {})
if DevOrigins then DevOrigins.during(nil) end -- dev-only
-- ConchBlessing now contains the upgraded mod, but mod variable keeps the original RegisterMod reference
ConchBlessing.originalMod = mod

-- Debug: SaveManager initialization started
Isaac.ConsoleOutput("[Core] SaveManager initialization started\n")

-- Make SaveManager globally accessible
ConchBlessing.SaveManager = SaveManager
Isaac.ConsoleOutput("[Core] ConchBlessing.SaveManager set\n")

-- Initialize SaveManager with the original mod reference
Isaac.ConsoleOutput("[Core] SaveManager.Init() called\n")
SaveManager.Init(mod)
Isaac.ConsoleOutput("[Core] SaveManager.Init() completed\n")

-- Register SaveManager PRE_DATA_SAVE callback to clean EntityEffect objects
Isaac.ConsoleOutput("[Core] Registering SaveManager PRE_DATA_SAVE callback\n")
local callbackKey = SaveManager.SaveCallbacks.PRE_DATA_SAVE
mod:AddCallback(callbackKey, function(_, saveData)
    -- Clean dragon EntityEffect objects before saving
    if ConchBlessing.dragon and ConchBlessing.dragon.onPreDataSave then
        local sanitizedData = ConchBlessing.dragon.onPreDataSave(saveData)
        if type(sanitizedData) == "table" then
            return sanitizedData
        end
    end
    return saveData
end)
Isaac.ConsoleOutput("[Core] SaveManager PRE_DATA_SAVE callback registered\n")

-- Check SaveManager status
Isaac.ConsoleOutput("[Core] SaveManager.IsLoaded() = " .. tostring(SaveManager.IsLoaded()) .. "\n")
Isaac.ConsoleOutput("[Core] SaveManager.VERSION = " .. tostring(SaveManager.VERSION) .. "\n")

-- Initialize config after SaveManager is initialized
Isaac.ConsoleOutput("[Core] ConchBlessing_Config.Init() called\n")
ConchBlessing_Config.Init(ConchBlessing)
Isaac.ConsoleOutput("[Core] ConchBlessing_Config.Init() completed\n")

-- MCM setup
Isaac.ConsoleOutput("[Core] MCM.Setup() called\n")
ConchBlessing_MCM.Setup(ConchBlessing)
Isaac.ConsoleOutput("[Core] MCM.Setup() completed\n")

function ConchBlessing.getUnifiedPlayerKey(player)
    if not player then
        return nil
    end

    if StatsAPI and type(StatsAPI.GetPlayerInstanceKey) == "function" then
        return StatsAPI:GetPlayerInstanceKey(player)
    end

    return player:GetPlayerType()
end

function ConchBlessing.getUnifiedMultiplierState(player, unifiedMultipliers)
    if not player then
        return nil
    end

    local um = unifiedMultipliers
    if type(um) ~= "table" then
        um = ConchBlessing.stats and ConchBlessing.stats.unifiedMultipliers or nil
    end
    if type(um) ~= "table" then
        return nil
    end

    local playerKey = ConchBlessing.getUnifiedPlayerKey(player)
    if playerKey ~= nil and um[playerKey] ~= nil then
        return um[playerKey]
    end

    local legacyPlayerType = player:GetPlayerType()
    if um[legacyPlayerType] ~= nil then
        return um[legacyPlayerType]
    end

    if StatsAPI and type(StatsAPI.GetLegacyPlayerTypeKey) == "function" then
        local legacyStringKey = StatsAPI:GetLegacyPlayerTypeKey(player)
        if legacyStringKey ~= nil and um[legacyStringKey] ~= nil then
            return um[legacyStringKey]
        end
    end

    return nil
end

-- Takes this mod's own rows out of StatsAPI's table and leaves every other mod's.
-- StatsAPI has just loaded all of them when a run is continued; our items put
-- their own back afterwards, some by adding to what is there.
function ConchBlessing.clearOwnMultipliers(player, unifiedMultipliers)
    local state = ConchBlessing.getUnifiedMultiplierState(player, unifiedMultipliers)
    if not state then return end
    local own = {}
    for _, item in pairs(ConchBlessing.ItemData or {}) do
        if type(item) == "table" and type(item.id) == "number" and item.id > 0 then own[item.id] = true end
    end
    local rows = {}
    for _, field in ipairs({ "itemMultipliers", "itemAdditions", "itemAdditiveMultipliers" }) do
        for id, stats in pairs(state[field] or {}) do
            if own[id] then
                for stat in pairs(stats) do rows[#rows + 1] = { id = id, stat = stat } end
            end
        end
    end
    for _, row in ipairs(rows) do
        unifiedMultipliers:RemoveItemMultiplier(player, row.id, row.stat)
        unifiedMultipliers:RemoveItemAddition(player, row.id, row.stat)
    end
end

function ConchBlessing.getUnifiedStatTotal(player, statType, fallbackTotal, unifiedMultipliers)
    local total = fallbackTotal
    if type(total) ~= "number" then
        total = 1.0
    end

    if not player or type(statType) ~= "string" then
        return total
    end

    local perPlayer = ConchBlessing.getUnifiedMultiplierState(player, unifiedMultipliers)
    local statEntry = perPlayer and perPlayer.statMultipliers and perPlayer.statMultipliers[statType] or nil
    if type(statEntry) ~= "table" then
        return total
    end

    if type(statEntry.totalApply) == "number" then
        return statEntry.totalApply
    end
    if type(statEntry.total) == "number" then
        return statEntry.total
    end

    return total
end

-- Register callback for MCM config loading after game starts
Isaac.ConsoleOutput("[Core] Registering MC_POST_GAME_STARTED callback\n")
mod:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, function(_, isContinued)
    Isaac.ConsoleOutput("[Core] Game started, trying to load MCM config\n")
    
    -- The table and its HUD rows are shared with every StatsAPI mod, so only our
    -- rows are dropped; the items register theirs again. StatsAPI empties both
    -- between runs, except 1.0.7 and older (no GetPlayerSlot): there a new run on
    -- the last run's seed still holds that run's rows, and all of them must go.
    if ConchBlessing.stats and ConchBlessing.stats.unifiedMultipliers then
        local staleTable = not isContinued and type(StatsAPI.GetPlayerSlot) ~= "function"
        if staleTable and ConchBlessing.stats.multiplierDisplay then
            ConchBlessing.stats.multiplierDisplay:ResetForNewGame()
        end
        Isaac.ConsoleOutput("[Core] Resetting unified multiplier system\n")
        local um = ConchBlessing.stats.unifiedMultipliers
        local numPlayers = Game():GetNumPlayers()
        for i = 0, numPlayers - 1 do
            local player = Isaac.GetPlayer(i)
            if player then
                if staleTable then
                    um:ResetPlayer(player)
                else
                    ConchBlessing.clearOwnMultipliers(player, um)
                end
            end
        end
        -- Clear any pending deferred cache updates
        um._hasPending = false
        for i = 0, (Game():GetNumPlayers() - 1) do
            local player = Isaac.GetPlayer(i)
            if player then
                local perPlayer = ConchBlessing.getUnifiedMultiplierState(player, um)
                if perPlayer then
                    perPlayer.pendingCache = {}
                end
            end
        end
        -- Force a fresh cache rebuild to base values
        for i = 0, numPlayers - 1 do
            local player = Isaac.GetPlayer(i)
            if player then
                player:AddCacheFlags(CacheFlag.CACHE_ALL)
                player:EvaluateItems()
            end
        end
    end
    
    -- Reset all item tracking states for new game
    Isaac.ConsoleOutput("[Core] Resetting item tracking states\n")
    if ConchBlessing.oralsteroids and ConchBlessing.oralsteroids._lastItemCount then
        ConchBlessing.oralsteroids._lastItemCount = {}
        Isaac.ConsoleOutput("[Core] Reset oralsteroids._lastItemCount\n")
    end
    if ConchBlessing.injectablsteroids and ConchBlessing.injectablsteroids._lastUseCount then
        ConchBlessing.injectablsteroids._lastUseCount = {}
        Isaac.ConsoleOutput("[Core] Reset injectablsteroids._lastUseCount\n")
    end
    if ConchBlessing.powertraining and ConchBlessing.powertraining._lastUseCount then
        ConchBlessing.powertraining._lastUseCount = {}
        Isaac.ConsoleOutput("[Core] Reset powertraining._lastUseCount\n")
    end
    
    if ConchBlessing.SaveManager and ConchBlessing.SaveManager.IsLoaded() then
        Isaac.ConsoleOutput("[Core] SaveManager loaded, starting MCM config load\n")
        ConchBlessing_MCM.loadConfigFromSaveManager(ConchBlessing)
    else
        Isaac.ConsoleOutput("[Core] SaveManager not loaded, using default settings\n")
    end

    -- New run safeguard: if not continued, clear run-scoped saved multipliers to prevent carry-over
    if not isContinued and ConchBlessing.SaveManager then
        local player = Isaac.GetPlayer(0)
        if player then
            local SaveManager = ConchBlessing.SaveManager
            local playerSave = SaveManager.GetRunSave(player)
            if playerSave then
                playerSave.unifiedMultipliers = nil
                playerSave.oralSteroids = nil
                playerSave.injectableSteroids = nil
                playerSave.powerTraining = nil
                playerSave.dragon = nil
                -- Reset Time = Power trinket run-scoped data on new run (R key)
                playerSave.timePower = nil
                SaveManager.Save()
                Isaac.ConsoleOutput("[Core] Cleared run-scope saved multipliers for new run\n")
            end
        end
    end
end)

-- sound IDs
ConchBlessing.Sounds = {
    -- add sound IDs here (e.g., 1 = "sfx/sfx_item_pickup.wav")
}

-- debug print functions
-- printDebug(format, ...) formats only when debug mode is on: most calls sit
-- in update and cache paths, where building the string for nothing every time
-- cost more than the check. A lone string is written as it is.
ConchBlessing.printDebug = function(text, ...)
    if ConchBlessing.Config.debugMode then
        if select("#", ...) > 0 then text = string.format(text, ...) end
        local frame = (Game and Game():GetFrameCount()) or -1
        Isaac.DebugString("[ConchBlessing][DEBUG][F:" .. tostring(frame) .. "] " .. tostring(text))
        Isaac.ConsoleOutput("[ConchBlessing][DEBUG][F:" .. tostring(frame) .. "] " .. tostring(text) .. "\n")
    end
end

ConchBlessing.printError = function(text)
    local message = "[ConchBlessing][ERROR] " .. tostring(text)
    Isaac.DebugString(message)
    Isaac.ConsoleOutput(message .. "\n")
end

ConchBlessing.print = function(text)
    Isaac.ConsoleOutput("[ConchBlessing] " .. tostring(text) .. "\n")
end

-- Optional enum adapter for users referencing the @tboi namespace
do
    _G.tboi = _G.tboi or {}
    local ok, err = pcall(function()
        tboi.CollectibleType = tboi.CollectibleType or CollectibleType
        tboi.TrinketType = tboi.TrinketType or TrinketType
        tboi.ModCallbacks = tboi.ModCallbacks or ModCallbacks
        tboi.CacheFlag = tboi.CacheFlag or CacheFlag
        tboi.ItemType = tboi.ItemType or ItemType
        tboi.RoomType = tboi.RoomType or RoomType
    end)
    if ConchBlessing.Config and ConchBlessing.Config.debugMode then
        if ok then
            Isaac.ConsoleOutput("[Core] tboi enum adapter active\n")
        else
            Isaac.ConsoleOutput("[Core] tboi enum adapter error: " .. tostring(err) .. "\n")
        end
    end
end

-- Initialize HiddenItemManager
local HiddenItemManager = require("scripts.lib.hidden_item_manager")
HiddenItemManager:Init(mod)
ConchBlessing.HiddenItemManager = HiddenItemManager
ConchBlessing.print("HiddenItemManager initialized!")

-- Attach external StatsAPI tables only (Conch local stats libs removed).
do
    local sharedStatsAPI = rawget(_G, "StatsAPI")
    if type(sharedStatsAPI) == "table" and type(sharedStatsAPI.stats) == "table" then
        ConchBlessing.stats = sharedStatsAPI.stats
        ConchBlessing.VanillaMultipliers = sharedStatsAPI.VanillaMultipliers
        if type(sharedStatsAPI.DamageUtils) == "table" then
            ConchBlessing.DamageUtils = sharedStatsAPI.DamageUtils
        end
    else
        ConchBlessing.stats = nil
        ConchBlessing.VanillaMultipliers = nil
    end
end

if ConchBlessing.stats and ConchBlessing.stats.unifiedMultipliers then
    ConchBlessing.print("StatsAPI integration active.")
else
    ConchBlessing.printError("StatsAPI integration failed: StatsAPI not found or not ready.")
end

-- Load non-item room systems after shared managers and before item behavior.
local roomsSuccess, roomsErr = pcall(function()
    require("scripts/rooms/init")
end)
if not roomsSuccess then
    ConchBlessing.printError("Room system load failed: " .. tostring(roomsErr))
end

-- Appearance module loads before item renderers; all its dependencies load at
-- startup, including in the Workshop package without dev tooling.
require("scripts.lib.april_fools")

-- load items and management
local itemsSuccess, itemsErr = pcall(function()
    require("scripts/conch_blessing_items")
end)
if not itemsSuccess then
    ConchBlessing.printError("Item system load failed: " .. tostring(itemsErr))
end

-- load upgrade system
local upgradeSuccess, upgradeErr = pcall(function()
    require("scripts/conch_blessing_upgrade")
end)
if not upgradeSuccess then
    ConchBlessing.printError("Upgrade system load failed: " .. tostring(upgradeErr))
end

local highlightSuccess, highlightErr = pcall(function()
    require("scripts/conch_blessing_highlight")
end)
if not highlightSuccess then
    ConchBlessing.printError("Upgrade highlight system load failed: " .. tostring(highlightErr))
end

-- dev-only:begin
-- Dev tooling (scripts/dev: the cb test benches and probes, the conch_morph
-- viewer, the profiler and the command queue) is left out of the Workshop
-- package. It loads last, and only where that folder is present.
local devSuccess, devErr = pcall(function()
    if ConchBlessingOptionalRequire then ConchBlessingOptionalRequire("scripts.dev.init") end
end)
if not devSuccess then
    ConchBlessing.printError("Dev tooling load failed: " .. tostring(devErr))
end
-- dev-only:end

-- Initialize stats system after everything is loaded
if ConchBlessing.stats and ConchBlessing.stats.multiplierDisplay then
    ConchBlessing.stats.multiplierDisplay:Initialize()
    ConchBlessing.print("Stats system initialized!")
else
    ConchBlessing.printError("Stats system not found during initialization!")
end

-- print message when mode is loaded
ConchBlessing.print("Conch's Blessing v" .. ConchBlessing.Config.Version .. " mode loaded!") 
