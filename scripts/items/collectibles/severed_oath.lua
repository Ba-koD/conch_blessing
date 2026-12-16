local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/items/severed_oath.md (read before changing this file)
local RoomKey = require("scripts.lib.room_key")
ConchBlessing.severedoath = ConchBlessing.severedoath or {}
local M = ConchBlessing.severedoath

local SEVERED_OATH_ID = Isaac.GetItemIdByName("Severed Oath")
local SPLIT_SPACING = 40
local MIN_PICKUP_WAIT = 20
local MAX_COLLECTIBLE_CYCLE_ITEMS = 8
local EXTRA_CYCLE_PICK_ATTEMPTS = 12
local SPLIT_MARKER = "__conchBlessingSeveredOathSplit"
local SPLIT_ITEM_MARKER = "__conchBlessingSeveredOathSplitItem"
local SPLIT_SEED_MARKER = "__conchBlessingSeveredOathSplitSeed"
local CYCLE_ELIGIBLE_MARKER = "__conchBlessingSeveredOathCycleEligible"
local CYCLE_DONE_MARKER = "__conchBlessingSeveredOathCycleDone"
local CYCLE_POOL_MARKER = "__conchBlessingSeveredOathCyclePool"
local SAVE_KEY = "severedOath"
-- Death Certificate rooms: StageID HOME with these room subtypes, dimension 2.
local HOME_STAGE_ID = 35
local DEATH_CERTIFICATE_SUBTYPES = { [33] = true, [34] = true }
local DEATH_CERTIFICATE_DIMENSION = 2

local ACTIVE_SLOTS = {
    (ActiveSlot and (ActiveSlot.SLOT_PRIMARY or ActiveSlot.PRIMARY)) or 0,
    (ActiveSlot and (ActiveSlot.SLOT_SECONDARY or ActiveSlot.SECONDARY)) or 1,
    (ActiveSlot and (ActiveSlot.SLOT_POCKET or ActiveSlot.POCKET)) or 2,
    (ActiveSlot and (ActiveSlot.SLOT_POCKET2 or ActiveSlot.POCKET_SINGLE_USE)) or 3,
}

M.data = M.data or {}
M._cyclePickupStates = M._cyclePickupStates or {}
M._cycleRoomKey = M._cycleRoomKey or nil
M._pendingPoolChecks = M._pendingPoolChecks or {}
M._cycleRoomSnapshotReady = false
M._roomFirstVisit = false
M._gameStartResolved = false
-- Scoped native calls may replace GetData/EntityPtr and re-enter callbacks.
local grantInFlight = {}
local identityErrorReported = false
-- Seeds of the pickups this room has already classified, by pointer hash.
local seenPickups = {}
-- Fresh same-seed copies (Diplopia, Crooked Penny) that SaveManager handed a
-- copy of their source's record, by pointer hash.
local copiedPickups = {}

local function isValidCollectibleId(itemId)
    if type(itemId) ~= "number" or itemId <= 0 then
        return false
    end

    local config = Isaac.GetItemConfig()
    return config and config:GetCollectible(itemId) ~= nil
end

local function addUniqueItem(ids, seen, itemId)
    if not isValidCollectibleId(itemId) or seen[itemId] then
        return
    end

    seen[itemId] = true
    table.insert(ids, itemId)
end

local function getCollectibleCycleValues(pickup)
    if not pickup or pickup.Variant ~= PickupVariant.PICKUP_COLLECTIBLE then
        return {}, false
    end

    if type(pickup.GetCollectibleCycle) ~= "function" then
        return {}, false
    end

    local ok, cycle = pcall(function()
        return pickup:GetCollectibleCycle()
    end)
    if not ok or type(cycle) ~= "table" then
        return {}, false
    end

    local ids = {}
    for _, itemId in ipairs(cycle) do
        if not isValidCollectibleId(itemId) then return {}, false end
        ids[#ids + 1] = itemId
    end
    for key in pairs(cycle) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > #ids then
            return {}, false -- Never reconstruct a filtered/reordered foreign queue.
        end
    end
    if #ids > MAX_COLLECTIBLE_CYCLE_ITEMS then return {}, false end

    return ids, true
end

local function getRawCycleItems(pickup)
    local ids = {}
    local seen = {}

    for _, itemId in ipairs(getCollectibleCycleValues(pickup)) do
        addUniqueItem(ids, seen, itemId)
    end

    return ids
end

local function getCycleItems(pickup)
    local ids = {}
    local seen = {}

    for _, itemId in ipairs(getRawCycleItems(pickup)) do
        addUniqueItem(ids, seen, itemId)
    end
    addUniqueItem(ids, seen, pickup and pickup.SubType)

    return ids
end

local function formatItemList(items)
    local parts = {}
    for _, itemId in ipairs(items or {}) do
        table.insert(parts, tostring(itemId))
    end
    return table.concat(parts, ",")
end

local function getPickupOptionsIndex(pickup)
    return math.max(0, tonumber(pickup and pickup.OptionsPickupIndex) or 0)
end

-- "placementSeed:stage:stageType:roomIndex:dimension", rebuilt only when the
-- room changes (scripts/lib/room_key.lua).
local function getCurrentRoomKey()
    return RoomKey.current()
end

local function ensureCycleRoomState()
    local roomKey = getCurrentRoomKey()
    if M._cycleRoomKey ~= roomKey then
        M._cyclePickupStates = {}
        M._cycleRoomKey = roomKey
        M._cycleRoomSnapshotReady = false
        seenPickups, copiedPickups = {}, {}
    end
end

-- Isaac's Birthright gives no choice to the items in the Death Certificate area.
local function inDeathCertificateArea()
    local level = Game():GetLevel()
    local ok, data = pcall(function() return level:GetCurrentRoomDesc().Data end)
    local stage = ok and data and tonumber(data.StageID)
    if stage then
        return stage == HOME_STAGE_ID and DEATH_CERTIFICATE_SUBTYPES[tonumber(data.Subtype)] == true
    end
    if type(level.GetDimension) == "function" then
        local dimOk, dimension = pcall(level.GetDimension, level)
        return dimOk and dimension == DEATH_CERTIFICATE_DIMENSION
    end
    return false
end

local function getPickupCycleKey(pickup)
    if not pickup then
        return nil
    end

    -- Diplopia siblings can have the same seed. Native callback wrappers can
    -- differ for one entity, so neither seed nor Lua wrapper equality is identity.
    if type(GetPtrHash) == "function" then
        return tostring(GetPtrHash(pickup)) .. ":" .. tostring(pickup.InitSeed)
    end
    return nil
end

local function captureRoomPickupSnapshot()
    ensureCycleRoomState()

    local pickups = {}
    for _, entity in ipairs(Isaac.GetRoomEntities()) do
        if entity.Type == EntityType.ENTITY_PICKUP
            and entity.Variant == PickupVariant.PICKUP_COLLECTIBLE then
            local pickup = entity:ToPickup()
            if pickup and pickup:Exists() then
                table.insert(pickups, pickup)
            end
        end
    end

    M._cycleRoomSnapshotReady = true
    return pickups
end

local function getPickupSaveState(pickup, create)
    local saveManager = ConchBlessing and ConchBlessing.SaveManager
    local methodName = create and "GetNoRerollPickupSave" or "TryGetNoRerollPickupSave"
    if not saveManager or type(saveManager[methodName]) ~= "function" then
        return nil
    end

    local ok, pickupSave = pcall(function()
        return saveManager[methodName](pickup)
    end)
    if not ok or type(pickupSave) ~= "table" then
        return nil
    end

    if create then
        pickupSave[SAVE_KEY] = pickupSave[SAVE_KEY] or {}
    end
    return pickupSave[SAVE_KEY]
end

local function saveManagerSave()
    local saveManager = ConchBlessing and ConchBlessing.SaveManager
    if saveManager and type(saveManager.Save) == "function" then
        pcall(function()
            saveManager.Save()
        end)
    end
end

local function getSavedSplitItem(pickup)
    local save = getPickupSaveState(pickup, false)
    if type(save) ~= "table" or save.split ~= true then
        return nil
    end
    local splitItem = tonumber(save.splitItem)
    if not splitItem and isValidCollectibleId(tonumber(pickup and pickup.SubType)) then
        splitItem = tonumber(pickup.SubType)
        save.splitItem = splitItem
        saveManagerSave()
    end
    return splitItem
end

local function markSavedSplitPickup(pickup, itemId)
    local save = getPickupSaveState(pickup, true)
    if type(save) ~= "table" then
        return
    end

    save.split = true
    save.splitItem = tonumber(itemId) or tonumber(pickup and pickup.SubType)
    save.eligible = false
    save.poolType = nil
    save.bonusItem = nil
    save.bonusItems = nil
    save.bonusSeen = nil
    save.pendingSwap = nil
    saveManagerSave()
end

local function copyBonusItems(state)
    local items = {}
    if type(state and state.bonusItems) == "table" then
        for _, id in ipairs(state.bonusItems) do
            if isValidCollectibleId(id) then items[#items + 1] = id end
        end
    elseif isValidCollectibleId(state and state.bonusItem) then
        items[1] = state.bonusItem -- Saves made before Golden Items support.
    end
    return items
end

local function getSavedBonusState(pickup)
    local save = getPickupSaveState(pickup, false)
    if type(save) ~= "table" or #copyBonusItems(save) == 0 then
        return nil
    end
    return save
end

local function markSavedBonusState(pickup, state)
    if not (state and state.bonusItems and #state.bonusItems > 0) then
        return
    end

    local save = getPickupSaveState(pickup, true)
    if type(save) ~= "table" then
        return
    end

    save.split = false
    save.eligible = true
    save.poolType = tonumber(state.poolType) or 0
    save.bonusItem = tonumber(state.bonusItem)
    save.bonusItems = copyBonusItems(state)
    save.bonusSeen = state.bonusSeen == true
    local swap = state.pendingSwap
    save.pendingSwap = swap and {from=swap.from, to=swap.to, slot=swap.slot} or nil
    saveManagerSave()
end

local function writeCycleStateToPickup(pickup, state)
    if not pickup or not state then
        return
    end

    local data = pickup:GetData()
    data[CYCLE_ELIGIBLE_MARKER] = state.eligible
    data[CYCLE_DONE_MARKER] = state.done
    data[CYCLE_POOL_MARKER] = state.poolType
end

local function setPickupCycleState(pickup, state)
    ensureCycleRoomState()

    local key = getPickupCycleKey(pickup)
    if key then
        local ok, ref = pcall(function()
            local pointer = EntityPtr(pickup)
            assert(pointer and pointer.Ref, "missing live pickup reference")
            return pointer
        end)
        if not ok then
            if not identityErrorReported then
                identityErrorReported = true
                ConchBlessing.printError("[Severed Oath] Cannot bind pickup identity: " .. tostring(ref))
            end
            return
        end
        state.pickupPtr = ref
        M._cyclePickupStates[key] = state
        seenPickups[GetPtrHash(pickup)] = pickup.InitSeed
    end
    writeCycleStateToPickup(pickup, state)
end

local function getPickupCycleState(pickup)
    ensureCycleRoomState()

    local key = getPickupCycleKey(pickup)
    local state = key and M._cyclePickupStates[key]
    if state and state.pickupPtr and state.pickupPtr.Ref
        and getPickupCycleKey(state.pickupPtr.Ref) == key then
        return state
    end
    -- A native Morph can expire the reference; reload this pickup's own save.
    -- An expired reference must never claim a later entity at a reused address.
    if key then M._cyclePickupStates[key] = nil end
    return nil
end

local function updateBonusSeen(pickup, state)
    if not (pickup and state and state.bonusItem) then
        return
    end
    if state.bonusSeen or pickup.SubType ~= state.bonusItem then
        return
    end

    state.bonusSeen = true
    writeCycleStateToPickup(pickup, state)
    markSavedBonusState(pickup, state)
end

local function getRoomPoolType()
    local game = Game()
    local pool = game:GetItemPool()
    local room = game:GetRoom()
    if not pool or not room then
        return 0
    end

    local ok, poolType = pcall(function()
        return pool:GetPoolForRoom(room:GetType(), room:GetSpawnSeed())
    end)
    if ok and type(poolType) == "number" and poolType >= 0 then
        return poolType
    end

    return 0
end

local function getLastPoolType()
    local pool = Game():GetItemPool()
    if pool and type(pool.GetLastPool) == "function" then
        local ok, poolType = pcall(function()
            return pool:GetLastPool()
        end)
        if ok and type(poolType) == "number" and poolType >= 0 then
            return poolType
        end
    end

    return getRoomPoolType()
end

local function countMapEntries(map)
    local count = 0
    if type(map) ~= "table" then
        return count
    end

    for _ in pairs(map) do
        count = count + 1
    end
    return count
end

local function getPoolItemField(poolItem, lowerName, upperName, fallbackIndex)
    if type(poolItem) ~= "table" then
        return nil
    end

    local value = poolItem[lowerName]
    if value == nil then
        value = poolItem[upperName]
    end
    if value == nil and fallbackIndex then
        value = poolItem[fallbackIndex]
    end
    return value
end

local function getPoolItemId(poolItem)
    return tonumber(getPoolItemField(poolItem, "itemID", "ItemID", 1))
        or tonumber(getPoolItemField(poolItem, "itemId", "ItemId", nil))
        or tonumber(getPoolItemField(poolItem, "id", "ID", nil))
        or tonumber(getPoolItemField(poolItem, "collectible", "Collectible", nil))
end

local function copyRemovedCollectibles(pool, method)
    method = method or "GetRemovedCollectibles"
    local removedItems = {}
    if not pool or type(pool[method]) ~= "function" then
        return removedItems, nil
    end

    local removedOk, removed = pcall(function()
        return pool[method](pool)
    end)
    if not removedOk or type(removed) ~= "table" then
        return removedItems, nil
    end

    local count = 0
    for itemId, value in pairs(removed) do
        local numericId
        if value == true or value == "true" then
            numericId = tonumber(itemId)
        elseif type(value) == "number" then
            numericId = value
        elseif type(value) == "string" then
            numericId = tonumber(value)
        end
        if numericId then
            removedItems[numericId] = true
            count = count + 1
        end
    end
    return removedItems, count
end

local function getPoolStats(poolType)
    local stats = {
        poolType = tonumber(poolType) or 0,
        ok = false,
        entries = 0,
        available = 0,
        totalWeight = 0,
        removedAll = nil,
        removedItems = {},
        items = {},
        error = nil,
    }

    local pool = Game():GetItemPool()
    if not pool or type(pool.GetCollectiblesFromPool) ~= "function" then
        stats.error = "missing_GetCollectiblesFromPool"
        return stats
    end

    local ok, poolItems = pcall(function()
        return pool:GetCollectiblesFromPool(stats.poolType)
    end)
    if not ok or type(poolItems) ~= "table" then
        stats.error = tostring(poolItems)
        return stats
    end

    stats.removedItems, stats.removedAll = copyRemovedCollectibles(pool)
    stats.roomBlacklistedItems, stats.roomBlacklistedCount = copyRemovedCollectibles(pool, "GetRoomBlacklistedCollectibles")
    stats.eligibilityKnown = stats.removedAll ~= nil and stats.roomBlacklistedCount ~= nil
    stats.ok = true
    for _, poolItem in pairs(poolItems) do
        if type(poolItem) == "table" then
            local itemId = getPoolItemId(poolItem)
            local weight = tonumber(getPoolItemField(poolItem, "weight", "Weight", 3)) or 0
            local removeOn = tonumber(getPoolItemField(poolItem, "removeOn", "RemoveOn", 5)) or 0
            local isUnlocked = getPoolItemField(poolItem, "isUnlocked", "IsUnlocked", 6)
            stats.entries = stats.entries + 1
            stats.totalWeight = stats.totalWeight + weight
            if isUnlocked ~= false and weight > removeOn
                and not stats.removedItems[itemId] and not stats.roomBlacklistedItems[itemId] then
                stats.available = stats.available + 1
            end
            if itemId then
                local itemStats = stats.items[itemId] or {
                    entries = 0,
                    available = 0,
                    totalWeight = 0,
                    removeOn = removeOn,
                    unlocked = false,
                }
                itemStats.entries = itemStats.entries + 1
                itemStats.totalWeight = itemStats.totalWeight + weight
                itemStats.removeOn = math.max(tonumber(itemStats.removeOn) or 0, removeOn)
                if isUnlocked ~= false then
                    itemStats.unlocked = true
                end
                if isUnlocked ~= false and weight > removeOn
                    and not stats.removedItems[itemId] and not stats.roomBlacklistedItems[itemId] then
                    itemStats.available = itemStats.available + 1
                end
                stats.items[itemId] = itemStats
            end
        end
    end

    return stats
end

local function collectPoolTypesFromEntries(entries)
    local seen = {}
    local poolTypes = {}

    local function addPoolType(poolType)
        poolType = tonumber(poolType)
        if not poolType or poolType < 0 or seen[poolType] then
            return
        end

        seen[poolType] = true
        table.insert(poolTypes, poolType)
    end

    for _, entry in ipairs(entries or {}) do
        local cycleState = getPickupCycleState(entry.pickup)
        addPoolType(cycleState and cycleState.poolType)
    end
    addPoolType(getRoomPoolType())
    addPoolType(getLastPoolType())

    table.sort(poolTypes)
    return poolTypes
end

local function collectAllPoolTypes()
    local pool = Game():GetItemPool()
    if not pool or type(pool.GetNumItemPools) ~= "function" then
        return collectPoolTypesFromEntries({})
    end

    local ok, count = pcall(function()
        return pool:GetNumItemPools()
    end)
    if not ok or type(count) ~= "number" or count <= 0 then
        return collectPoolTypesFromEntries({})
    end

    local poolTypes = {}
    for poolType = 0, count - 1 do
        table.insert(poolTypes, poolType)
    end
    return poolTypes
end

local function capturePoolStats(poolTypes)
    local statsByPool = {}
    for _, poolType in ipairs(poolTypes or {}) do
        statsByPool[poolType] = getPoolStats(poolType)
    end
    return statsByPool
end

local function formatMaybeNumber(value, digits)
    if value == nil then
        return "n/a"
    end
    if digits then
        return string.format("%." .. tostring(digits) .. "f", value)
    end
    return tostring(value)
end

local function formatDelta(before, after, digits)
    if before == nil or after == nil then
        return "n/a"
    end

    local delta = after - before
    if digits then
        return string.format("%+." .. tostring(digits) .. "f", delta)
    end
    return string.format("%+d", delta)
end

local collectSortedIds
local writeIdChunks
local getUnexpectedItems

local function logPoolStatsDelta(label, beforeStats, afterStats, poolTypes, allowedItems)
    local function writeLog(text)
        local message = "[Severed Oath][Pool] " .. tostring(text)
        ConchBlessing.printDebug(message)
    end

    local function logItemDiffs(poolType, before, after)
        local seen = {}
        local changed = {}
        local changedMap = {}

        for itemId in pairs(before.items or {}) do
            seen[itemId] = true
        end
        for itemId in pairs(after.items or {}) do
            seen[itemId] = true
        end
        for itemId in pairs(before.removedItems or {}) do
            seen[itemId] = true
        end
        for itemId in pairs(after.removedItems or {}) do
            seen[itemId] = true
        end

        for itemId in pairs(seen) do
            local beforeItem = before.items and before.items[itemId] or {}
            local afterItem = after.items and after.items[itemId] or {}
            local beforeRemoved = before.removedItems and before.removedItems[itemId] == true
            local afterRemoved = after.removedItems and after.removedItems[itemId] == true
            local beforeWeight = tonumber(beforeItem.totalWeight) or 0
            local afterWeight = tonumber(afterItem.totalWeight) or 0
            local beforeAvailable = tonumber(beforeItem.available) or 0
            local afterAvailable = tonumber(afterItem.available) or 0
            local beforeEntries = tonumber(beforeItem.entries) or 0
            local afterEntries = tonumber(afterItem.entries) or 0

            if beforeWeight ~= afterWeight
                or beforeAvailable ~= afterAvailable
                or beforeEntries ~= afterEntries
                or beforeRemoved ~= afterRemoved then
                table.insert(changed, {
                    itemId = itemId,
                    beforeWeight = beforeWeight,
                    afterWeight = afterWeight,
                    beforeAvailable = beforeAvailable,
                    afterAvailable = afterAvailable,
                    beforeEntries = beforeEntries,
                    afterEntries = afterEntries,
                    beforeRemoved = beforeRemoved,
                    afterRemoved = afterRemoved,
                })
                changedMap[itemId] = true
            end
        end

        table.sort(changed, function(left, right)
            return left.itemId < right.itemId
        end)

        if #changed <= 0 then
            writeLog(string.format("%s pool=%s item-diff none", tostring(label), tostring(poolType)))
            writeIdChunks(string.format("%s pool=%s item-diff unattributed count=0", tostring(label), tostring(poolType)), {})
            return
        end

        for _, diff in ipairs(changed) do
            writeLog(string.format(
                "%s pool=%s item-diff item=%s weight %s -> %s (%s), available %s -> %s (%s), entries %s -> %s (%s), removed %s -> %s",
                tostring(label),
                tostring(poolType),
                tostring(diff.itemId),
                formatMaybeNumber(diff.beforeWeight, 2),
                formatMaybeNumber(diff.afterWeight, 2),
                formatDelta(diff.beforeWeight, diff.afterWeight, 2),
                tostring(diff.beforeAvailable),
                tostring(diff.afterAvailable),
                formatDelta(diff.beforeAvailable, diff.afterAvailable),
                tostring(diff.beforeEntries),
                tostring(diff.afterEntries),
                formatDelta(diff.beforeEntries, diff.afterEntries),
                tostring(diff.beforeRemoved),
                tostring(diff.afterRemoved)
            ))
        end
        local unexpected = getUnexpectedItems(changedMap, allowedItems)
        writeIdChunks(string.format("%s pool=%s item-diff unattributed count=%d", tostring(label), tostring(poolType), #collectSortedIds(unexpected)), collectSortedIds(unexpected))
    end

    for _, poolType in ipairs(poolTypes or {}) do
        local before = beforeStats and beforeStats[poolType] or nil
        local after = afterStats and afterStats[poolType] or nil
        if not (before and after and before.ok and after.ok) then
            writeLog(string.format(
                "%s pool=%s unavailable before=%s after=%s",
                tostring(label),
                tostring(poolType),
                tostring(before and before.error),
                tostring(after and after.error)
            ))
        else
            writeLog(string.format(
                "%s pool=%s available %s -> %s (%s), entries %s -> %s (%s), weight %s -> %s (%s), removedAll %s -> %s (%s)",
                tostring(label),
                tostring(poolType),
                tostring(before.available),
                tostring(after.available),
                formatDelta(before.available, after.available),
                tostring(before.entries),
                tostring(after.entries),
                formatDelta(before.entries, after.entries),
                formatMaybeNumber(before.totalWeight, 2),
                formatMaybeNumber(after.totalWeight, 2),
                formatDelta(before.totalWeight, after.totalWeight, 2),
                formatMaybeNumber(before.removedAll),
                formatMaybeNumber(after.removedAll),
                formatDelta(before.removedAll, after.removedAll)
            ))
            logItemDiffs(poolType, before, after)
        end
    end
end

local function logVerify(text)
    local message = "[Severed Oath][Verify] " .. tostring(text)
    ConchBlessing.printDebug(message)
end

local function writePoolDump(text)
    local message = "[Severed Oath][PoolDump] " .. tostring(text)
    Isaac.DebugString(message)
    ConchBlessing.print(message)
    Isaac.ConsoleOutput(message .. "\n")
end

local manualPoolOutput = false
local function writePoolTrack(text)
    if manualPoolOutput then writePoolDump(text); return end
    ConchBlessing.printDebug("[Severed Oath][PoolTrack] " .. tostring(text))
end

collectSortedIds = function(map)
    local ids = {}
    for itemId in pairs(map or {}) do
        table.insert(ids, tonumber(itemId) or itemId)
    end
    table.sort(ids, function(left, right)
        return tonumber(left) < tonumber(right)
    end)
    return ids
end

writeIdChunks = function(prefix, ids)
    ids = ids or {}
    if #ids <= 0 then
        writePoolTrack(prefix .. " []")
        return
    end

    local chunkSize = 80
    for startIndex = 1, #ids, chunkSize do
        local parts = {}
        local endIndex = math.min(startIndex + chunkSize - 1, #ids)
        for index = startIndex, endIndex do
            table.insert(parts, tostring(ids[index]))
        end
        writePoolTrack(string.format(
            "%s [%s] part=%d-%d/%d",
            prefix,
            table.concat(parts, ","),
            startIndex,
            endIndex,
            #ids
        ))
    end
end

local function getPoolExcludedItems(stats)
    local excluded = {}
    if not stats or not stats.ok then
        return excluded
    end

    for itemId, itemStats in pairs(stats.items or {}) do
        local removed = stats.removedItems and stats.removedItems[itemId] == true
        local available = tonumber(itemStats.available) or 0
        local weight = tonumber(itemStats.totalWeight) or 0
        local removeOn = tonumber(itemStats.removeOn) or 0
        local unlocked = itemStats.unlocked == true
        if removed or (stats.roomBlacklistedItems and stats.roomBlacklistedItems[itemId])
            or not unlocked or available <= 0 or weight <= removeOn then
            excluded[itemId] = true
        end
    end

    return excluded
end

local function diffIdMaps(beforeMap, afterMap)
    local added = {}
    local removed = {}

    for itemId in pairs(afterMap or {}) do
        if not (beforeMap and beforeMap[itemId]) then
            added[itemId] = true
        end
    end
    for itemId in pairs(beforeMap or {}) do
        if not (afterMap and afterMap[itemId]) then
            removed[itemId] = true
        end
    end

    return added, removed
end

local function collectPoolChangedItems(beforeStatsByPool, afterStatsByPool, poolTypes)
    local changed = {}

    for _, poolType in ipairs(poolTypes or {}) do
        local before = beforeStatsByPool and beforeStatsByPool[poolType] or nil
        local after = afterStatsByPool and afterStatsByPool[poolType] or nil
        if before and after and before.ok and after.ok then
            local seen = {}
            for itemId in pairs(before.items or {}) do
                seen[itemId] = true
            end
            for itemId in pairs(after.items or {}) do
                seen[itemId] = true
            end
            for itemId in pairs(before.removedItems or {}) do
                seen[itemId] = true
            end
            for itemId in pairs(after.removedItems or {}) do
                seen[itemId] = true
            end

            for itemId in pairs(seen) do
                local beforeItem = before.items and before.items[itemId] or {}
                local afterItem = after.items and after.items[itemId] or {}
                if (tonumber(beforeItem.totalWeight) or 0) ~= (tonumber(afterItem.totalWeight) or 0)
                    or (tonumber(beforeItem.available) or 0) ~= (tonumber(afterItem.available) or 0)
                    or (tonumber(beforeItem.entries) or 0) ~= (tonumber(afterItem.entries) or 0)
                    or ((before.removedItems and before.removedItems[itemId] == true) ~= (after.removedItems and after.removedItems[itemId] == true)) then
                    changed[itemId] = true
                end
            end
        end
    end

    return changed
end

local function makeItemSet(items)
    local set = {}
    for _, itemId in ipairs(items or {}) do
        itemId = tonumber(itemId)
        if itemId then
            set[itemId] = true
        end
    end
    return set
end

local function getEntryCycleItemSet(entries)
    local set = {}
    for _, entry in ipairs(entries or {}) do
        for _, itemId in ipairs(entry.cycleItems or {}) do
            itemId = tonumber(itemId)
            if itemId then
                set[itemId] = true
            end
        end
    end
    return set
end

getUnexpectedItems = function(items, allowedItems)
    local unexpected = {}
    allowedItems = allowedItems or {}
    for itemId in pairs(items or {}) do
        if not allowedItems[itemId] then
            unexpected[itemId] = true
        end
    end
    return unexpected
end

local function logPoolChangeValidation(label, beforeStatsByPool, afterStatsByPool, poolTypes, allowedItems)
    local changed = collectPoolChangedItems(beforeStatsByPool, afterStatsByPool, poolTypes)
    local unexpectedChanged = getUnexpectedItems(changed, allowedItems)
    writeIdChunks(string.format("%s changed count=%d", tostring(label), #collectSortedIds(changed)), collectSortedIds(changed))
    writeIdChunks(string.format("%s unattributed changed count=%d", tostring(label), #collectSortedIds(unexpectedChanged)), collectSortedIds(unexpectedChanged))

    local beforeAny = nil
    local afterAny = nil
    for _, poolType in ipairs(poolTypes or {}) do
        beforeAny = beforeAny or (beforeStatsByPool and beforeStatsByPool[poolType])
        afterAny = afterAny or (afterStatsByPool and afterStatsByPool[poolType])
    end
    local removedAdded = diffIdMaps(beforeAny and beforeAny.removedItems or {}, afterAny and afterAny.removedItems or {})
    local unexpectedRemoved = getUnexpectedItems(removedAdded, allowedItems)
    writeIdChunks(string.format("%s removed added count=%d", tostring(label), #collectSortedIds(removedAdded)), collectSortedIds(removedAdded))
    writeIdChunks(string.format("%s unattributed removed count=%d", tostring(label), #collectSortedIds(unexpectedRemoved)), collectSortedIds(unexpectedRemoved))

    local excludedAddedAll = {}
    for _, poolType in ipairs(poolTypes or {}) do
        local before = beforeStatsByPool and beforeStatsByPool[poolType] or nil
        local after = afterStatsByPool and afterStatsByPool[poolType] or nil
        if before and after and before.ok and after.ok then
            local excludedAdded = diffIdMaps(getPoolExcludedItems(before), getPoolExcludedItems(after))
            for itemId in pairs(excludedAdded) do
                excludedAddedAll[itemId] = true
            end
        end
    end
    local unexpectedExcluded = getUnexpectedItems(excludedAddedAll, allowedItems)
    writeIdChunks(string.format("%s excluded added count=%d", tostring(label), #collectSortedIds(excludedAddedAll)), collectSortedIds(excludedAddedAll))
    writeIdChunks(string.format("%s unattributed excluded count=%d", tostring(label), #collectSortedIds(unexpectedExcluded)), collectSortedIds(unexpectedExcluded))
end

local function logRemovedSnapshot(label, statsByPool, poolTypes)
    local pool = Game():GetItemPool()
    local removedItems, removedCount = copyRemovedCollectibles(pool)
    local removedIds = collectSortedIds(removedItems)
    writeIdChunks(string.format("%s removed-global count=%s", tostring(label), formatMaybeNumber(removedCount)), removedIds)

    local blocked, blockedCount = copyRemovedCollectibles(pool, "GetRoomBlacklistedCollectibles")
    writeIdChunks(string.format("%s room-blacklisted count=%s", tostring(label), formatMaybeNumber(blockedCount)), collectSortedIds(blocked))
    for _, poolType in ipairs(poolTypes or {}) do
        local stats = statsByPool and statsByPool[poolType] or getPoolStats(poolType)
        if stats and stats.ok then
            local excludedIds = collectSortedIds(getPoolExcludedItems(stats))
            writeIdChunks(string.format("%s pool=%s excluded count=%d coverage=%s", tostring(label), tostring(poolType), #excludedIds,
                stats.eligibilityKnown and "native-pool-and-blacklists" or "partial-unavailable-blacklist"), excludedIds)
        else
            writePoolTrack(string.format(
                "%s pool=%s excluded unavailable error=%s",
                tostring(label),
                tostring(poolType),
                tostring(stats and stats.error)
            ))
        end
    end
end

local function logRemovedDelta(label, beforeStatsByPool, afterStatsByPool, poolTypes, allowedItems)
    local beforeAny = nil
    local afterAny = nil
    for _, poolType in ipairs(poolTypes or {}) do
        beforeAny = beforeAny or (beforeStatsByPool and beforeStatsByPool[poolType])
        afterAny = afterAny or (afterStatsByPool and afterStatsByPool[poolType])
    end

    local beforeRemoved = beforeAny and beforeAny.removedItems or {}
    local afterRemoved = afterAny and afterAny.removedItems or {}
    local globalAdded, globalRestored = diffIdMaps(beforeRemoved, afterRemoved)
    writeIdChunks(string.format("%s removed-global added count=%d", tostring(label), #collectSortedIds(globalAdded)), collectSortedIds(globalAdded))
    writeIdChunks(string.format("%s removed-global unattributed count=%d", tostring(label), #collectSortedIds(getUnexpectedItems(globalAdded, allowedItems))), collectSortedIds(getUnexpectedItems(globalAdded, allowedItems)))
    writeIdChunks(string.format("%s removed-global restored count=%d", tostring(label), #collectSortedIds(globalRestored)), collectSortedIds(globalRestored))

    for _, poolType in ipairs(poolTypes or {}) do
        local before = beforeStatsByPool and beforeStatsByPool[poolType] or nil
        local after = afterStatsByPool and afterStatsByPool[poolType] or nil
        if before and after and before.ok and after.ok then
            local excludedAdded, excludedRestored = diffIdMaps(getPoolExcludedItems(before), getPoolExcludedItems(after))
            writeIdChunks(string.format("%s pool=%s excluded added count=%d", tostring(label), tostring(poolType), #collectSortedIds(excludedAdded)), collectSortedIds(excludedAdded))
            writeIdChunks(string.format("%s pool=%s excluded unattributed count=%d", tostring(label), tostring(poolType), #collectSortedIds(getUnexpectedItems(excludedAdded, allowedItems))), collectSortedIds(getUnexpectedItems(excludedAdded, allowedItems)))
            writeIdChunks(string.format("%s pool=%s excluded restored count=%d", tostring(label), tostring(poolType), #collectSortedIds(excludedRestored)), collectSortedIds(excludedRestored))
        else
            writePoolTrack(string.format(
                "%s pool=%s excluded-diff unavailable before=%s after=%s",
                tostring(label),
                tostring(poolType),
                tostring(before and before.error),
                tostring(after and after.error)
            ))
        end
    end
end

local function parseCommandParams(params)
    local args = {}
    for part in tostring(params or ""):gmatch("%S+") do
        table.insert(args, part)
    end
    return args
end

local function dumpPoolItem(poolType, itemId)
    local stats = getPoolStats(poolType)
    if not stats.ok then
        writePoolDump(string.format("pool=%s unavailable error=%s", tostring(poolType), tostring(stats.error)))
        return
    end

    local itemStats = stats.items[tonumber(itemId)] or {}
    local removed = stats.removedItems and stats.removedItems[tonumber(itemId)] == true
    writePoolDump(string.format(
        "pool=%s item=%s weight=%s available=%s entries=%s removed=%s roomBlacklisted=%s",
        tostring(poolType),
        tostring(itemId),
        formatMaybeNumber(tonumber(itemStats.totalWeight) or 0, 2),
        stats.eligibilityKnown and tostring(tonumber(itemStats.available) or 0) or "n/a",
        tostring(tonumber(itemStats.entries) or 0),
        stats.removedAll ~= nil and tostring(removed) or "n/a",
        stats.roomBlacklistedCount ~= nil and tostring(stats.roomBlacklistedItems[tonumber(itemId)] == true) or "n/a"
    ))
end

local function dumpPool(poolType, dumpAll)
    local stats = getPoolStats(poolType)
    if not stats.ok then
        writePoolDump(string.format("pool=%s unavailable error=%s", tostring(poolType), tostring(stats.error)))
        return
    end

    writePoolDump(string.format(
        "pool=%s available=%s entries=%s weight=%s removedAll=%s roomBlacklisted=%s",
        tostring(poolType),
        stats.eligibilityKnown and tostring(stats.available) or "n/a",
        tostring(stats.entries),
        formatMaybeNumber(stats.totalWeight, 2),
        formatMaybeNumber(stats.removedAll),
        formatMaybeNumber(stats.roomBlacklistedCount)
    ))

    local items = {}
    for itemId, itemStats in pairs(stats.items or {}) do
        table.insert(items, {
            itemId = itemId,
            totalWeight = tonumber(itemStats.totalWeight) or 0,
            available = tonumber(itemStats.available) or 0,
            entries = tonumber(itemStats.entries) or 0,
            removed = stats.removedItems and stats.removedItems[itemId] == true,
            roomBlacklisted = stats.roomBlacklistedItems[itemId] == true,
        })
    end
    table.sort(items, function(left, right)
        return left.itemId < right.itemId
    end)

    local limit = dumpAll and #items or math.min(#items, 40)
    for index = 1, limit do
        local itemStats = items[index]
        writePoolDump(string.format(
            "pool=%s item=%s weight=%s available=%s entries=%s removed=%s roomBlacklisted=%s",
            tostring(poolType),
            tostring(itemStats.itemId),
            formatMaybeNumber(itemStats.totalWeight, 2),
            stats.eligibilityKnown and tostring(itemStats.available) or "n/a",
            tostring(itemStats.entries),
            stats.removedAll ~= nil and tostring(itemStats.removed) or "n/a",
            stats.roomBlacklistedCount ~= nil and tostring(itemStats.roomBlacklisted) or "n/a"
        ))
    end

    if not dumpAll and #items > limit then
        writePoolDump(string.format("pool=%s omitted=%s use 'cb_pool %s all' for full dump", tostring(poolType), tostring(#items - limit), tostring(poolType)))
    end
end

local function queueDelayedPoolCheck(label, beforeStats, poolTypes, delayFrames, allowedItems)
    table.insert(M._pendingPoolChecks, {
        label = label,
        beforeStats = beforeStats,
        poolTypes = poolTypes,
        allowedItems = allowedItems,
        targetFrame = Game():GetFrameCount() + (tonumber(delayFrames) or 1),
    })
end

local function processPendingPoolChecks()
    if #M._pendingPoolChecks <= 0 then
        return
    end

    local frame = Game():GetFrameCount()
    for index = #M._pendingPoolChecks, 1, -1 do
        local check = M._pendingPoolChecks[index]
        if frame >= (tonumber(check.targetFrame) or frame) then
            local afterStats = capturePoolStats(check.poolTypes)
            logPoolStatsDelta(check.label, check.beforeStats, afterStats, check.poolTypes, check.allowedItems)
            logRemovedDelta(check.label, check.beforeStats, afterStats, check.poolTypes, check.allowedItems)
            table.remove(M._pendingPoolChecks, index)
        end
    end
end

-- The slots of this player's actives that hold the Oath.
local function oathSlots(player)
    local slots = {}
    if not player or not SEVERED_OATH_ID or SEVERED_OATH_ID <= 0
        or type(player.GetActiveItem) ~= "function" then return slots end
    for _, slot in ipairs(ACTIVE_SLOTS) do
        local ok, itemId = pcall(player.GetActiveItem, player, slot)
        if ok and itemId == SEVERED_OATH_ID then slots[#slots + 1] = slot end
    end
    return slots
end

-- A full gauge (user rule 2026-12-07): the slot's own charge has reached its
-- maximum. The Battery's second bar only comes on top of a full one, and
-- Bethany's soul charges are no part of the gauge.
local function isGaugeFull(player, slot)
    local maxCharge
    if type(player.GetActiveMaxCharge) == "function" then
        local ok, value = pcall(player.GetActiveMaxCharge, player, slot)
        maxCharge = ok and tonumber(value) or nil
    end
    if not maxCharge then
        local config = Isaac.GetItemConfig():GetCollectible(SEVERED_OATH_ID)
        maxCharge = tonumber(config and config.MaxCharges)
    end
    local ok, charge = pcall(player.GetActiveCharge, player, slot)
    charge = ok and tonumber(charge) or nil
    return maxCharge ~= nil and charge ~= nil and charge >= maxCharge
end

local function anyoneHoldsSeveredOath()
    local game = Game()
    for i = 0, game:GetNumPlayers() - 1 do
        if #oathSlots(game:GetPlayer(i)) > 0 then return true end
    end
    return false
end

-- Choices a new pedestal gains now: only an Oath with a full gauge counts.
local function heldBonusCount()
    -- Golden state belongs to the held active, never the target pedestal.
    -- Epiphany's API is player/slot scoped; the standalone Golden Items fork
    -- accepts only the ID and deliberately shares that upgrade across the run.
    -- Use the owning provider's public query without editing its saved state.
    local provider = Epiphany and type(Epiphany.HasGoldenItem) == "function" and Epiphany
        or GoldenItems
    local game, full = Game(), false
    for i = 0, game:GetNumPlayers() - 1 do
        local player = game:GetPlayer(i)
        for _, slot in ipairs(oathSlots(player)) do
            if isGaugeFull(player, slot) then
                full = true
                if provider and type(provider.HasGoldenItem) == "function" then
                    local ok, golden = pcall(provider.HasGoldenItem, provider, SEVERED_OATH_ID, player, slot)
                    if ok and golden == true then return 2 end
                end
            end
        end
    end
    return full and 1 or 0
end

local function getExtraCycleItem(pickup, excludedItems)
    local pool = Game():GetItemPool()
    if not pool or type(pool.GetCollectible) ~= "function" then return nil end
    -- GetLastPool is process-wide draw history, not this room's source. A saved
    -- bonus pool describes a past grant; it must not route a new/top-up grant.
    local poolType = getRoomPoolType()
    local seed = tonumber(pickup.InitSeed) or 0
    local defaultItem = (CollectibleType and CollectibleType.COLLECTIBLE_NULL) or 0
    for attempt = 1, EXTRA_CYCLE_PICK_ATTEMPTS do
        local pickSeed = seed + 7919 + ((attempt - 1) * 104729)
        local ok, id = pcall(pool.GetCollectible, pool, poolType, false, pickSeed, defaultItem)
        if not ok then return nil end
        if isValidCollectibleId(id) and not excludedItems[id] then
            return id, pickSeed, poolType
        end
    end
    return nil
end

-- Like Isaac's Birthright, the extra choice belongs to a pedestal created
-- while someone holds the Oath with a full gauge: the stock of a room's first visit, or one that
-- appears later (a reward, a copy, a reroll with a new seed). Items seen
-- before, an item a player dropped onto a pedestal, a shown item that changes
-- (a turn, a swap, an upgrade) and the Death Certificate area never gain one.
local function isNewPedestal(pickup, atRoomEntry)
    if pickup.Touched == true then return false end
    if inDeathCertificateArea() then return false end
    if atRoomEntry then return M._roomFirstVisit == true end
    return true
end

local function decidePickupCycleState(pickup, atRoomEntry, atInit)
    local isNew = isNewPedestal(pickup, atRoomEntry)
    local eligible = isNew and heldBonusCount() > 0
    -- A room clear makes its reward and charges the actives in one go, so a
    -- pedestal made while the held gauge is short is judged on its first
    -- update, when the charge of that same clear is in.
    if atInit and isNew and not eligible and anyoneHoldsSeveredOath() then return end
    setPickupCycleState(pickup, {
        eligible = eligible,
        done = not eligible,
        poolType = getRoomPoolType(),
        item = tonumber(pickup.SubType),
        bonusItem = nil,
        bonusItems = {},
        bonusSeen = false,
    })
    -- Kept with the pedestal so a revisit, Continue or native turn reads the
    -- same answer. SaveManager drops it when a reroll changes the seed.
    local save = getPickupSaveState(pickup, true)
    if type(save) == "table" then save.eligible = eligible end
end

local function markPickupCycleState(pickup, atRoomEntry, atInit)
    if not pickup or pickup.Variant ~= PickupVariant.PICKUP_COLLECTIBLE then
        return
    end

    local existingState = getPickupCycleState(pickup)
    if existingState then
        updateBonusSeen(pickup, existingState)
        writeCycleStateToPickup(pickup, existingState)
        return
    end

    local hash = type(GetPtrHash) == "function" and GetPtrHash(pickup) or nil
    -- A native turn re-initializes a pedestal SaveManager may also treat as a
    -- copy, so only a pickup this room has not classified yet is one.
    if hash and copiedPickups[hash] == pickup.InitSeed and seenPickups[hash] ~= pickup.InitSeed
        and not atRoomEntry and M._cycleRoomSnapshotReady == true then
        -- The copy is a pedestal of its own; the copied record is its source's.
        copiedPickups[hash] = nil
        local save = getPickupSaveState(pickup, false)
        if type(save) == "table" then
            for field in pairs(save) do save[field] = nil end
        end
        logVerify(string.format("cycle-copy new pedestal seed=%s subtype=%s",
            tostring(pickup.InitSeed), tostring(pickup.SubType)))
        decidePickupCycleState(pickup, false, atInit)
        return
    end

    local data = pickup:GetData()
    local currentItem = tonumber(pickup.SubType)
    local savedSplitItem = getSavedSplitItem(pickup)
    local dataSplit = data[SPLIT_MARKER] == true and data[SPLIT_SEED_MARKER] == pickup.InitSeed
    if savedSplitItem ~= nil or dataSplit then
        -- A split product stays one item, whatever is later dropped onto it.
        setPickupCycleState(pickup, {
            eligible = false,
            done = true,
            poolType = getRoomPoolType(),
            item = currentItem,
            splitItem = savedSplitItem or tonumber(data[SPLIT_ITEM_MARKER]) or currentItem,
        })
        return
    end
    if data[SPLIT_MARKER] then
        -- Rerolled to a new seed: no longer the split product.
        data[SPLIT_MARKER] = nil
        data[SPLIT_ITEM_MARKER] = nil
        data[SPLIT_SEED_MARKER] = nil
    end

    local savedBonusState = getSavedBonusState(pickup)
    if type(savedBonusState) == "table" then
        local bonusItems = copyBonusItems(savedBonusState)
        local state = {
            eligible = true,
            done = true,
            poolType = tonumber(savedBonusState.poolType) or getRoomPoolType(),
            item = currentItem,
            bonusItems = bonusItems,
            bonusItem = bonusItems[1],
            bonusSeen = savedBonusState.bonusSeen == true,
        }
        local swap = savedBonusState.pendingSwap
        if type(swap) == "table" and isValidCollectibleId(swap.from) and isValidCollectibleId(swap.to)
            and bonusItems[swap.slot] == swap.from then
            state.pendingSwap = {from=swap.from, to=swap.to, slot=swap.slot}
        end
        setPickupCycleState(pickup, state)
        updateBonusSeen(pickup, state)
        logVerify(string.format(
            "cycle-skip saved bonus seed=%s subtype=%s bonus=%s seen=%s raw=%d",
            tostring(pickup.InitSeed),
            tostring(pickup.SubType),
            tostring(state.bonusItem),
            tostring(state.bonusSeen),
            #getRawCycleItems(pickup)
        ))
        return
    end

    local save = getPickupSaveState(pickup, false)
    if type(save) == "table" and type(save.eligible) == "boolean" then
        setPickupCycleState(pickup, {
            eligible = save.eligible,
            done = not save.eligible,
            poolType = getRoomPoolType(),
            item = currentItem,
            bonusItem = nil,
            bonusItems = {},
            bonusSeen = false,
        })
        return
    end

    -- Pickup init callbacks can run before the room boundary callback. Wait for
    -- that boundary to classify the pedestals which already belonged to the room.
    if M._cycleRoomSnapshotReady ~= true then
        return
    end
    decidePickupCycleState(pickup, atRoomEntry, atInit)
end

local function sameTail(a, b)
    if #a ~= #b then return false end
    for i, id in ipairs(a) do if b[i] ~= id then return false end end
    return true
end

local function rewriteTail(pickup, tail)
    local ok = pcall(function()
        pickup:RemoveCollectibleCycle()
        for _, id in ipairs(tail) do
            assert(pickup:AddCollectibleCycle(id) ~= false, "cycle append rejected")
        end
    end)
    local actual, readable = getCollectibleCycleValues(pickup)
    return ok and readable and sameTail(tail, actual)
end

-- A paid draw can differ from its preview (including a legitimate duplicate).
-- Replace only the reserved, unique bonus occurrence; never deduplicate foreign
-- entries or redraw. The native tail API has no single-slot setter.
local function settleBonusSwap(pickup, state)
    local swap = state.pendingSwap
    if not swap then return end
    local tail, readable = getCollectibleCycleValues(pickup)
    if not readable then return end
    local count, index = pickup.SubType == swap.from and 1 or 0, nil
    for i, id in ipairs(tail) do
        if id == swap.from then count = count + 1; index = i end
    end
    if count ~= 1 then
        -- A foreign rewrite/removal or duplication ended our exact reservation.
        -- The already delivered bonus stays spent; never resurrect its old ID.
        state.pendingSwap = nil
        markSavedBonusState(pickup, state)
        return
    end
    if not index then return end -- Displayed head: wait for native rotation.
    local replacement = {}
    for i, id in ipairs(tail) do replacement[i] = i == index and swap.to or id end
    if rewriteTail(pickup, replacement) then
        state.bonusItems[swap.slot] = swap.to
        state.bonusItem = state.bonusItems[1]
        state.pendingSwap = nil
        markSavedBonusState(pickup, state)
    elseif not rewriteTail(pickup, tail) then
        -- Do not attempt to regenerate foreign choices on a later update.
        state.pendingSwap = nil
        markSavedBonusState(pickup, state)
        ConchBlessing.printError("[Severed Oath] Cycle rewrite and rollback failed.")
    end
end

local function addHeldBonusCycle(pickup, state)
    if not isValidCollectibleId(pickup.SubType) then return false, "invalid_subtype" end
    local tail, readable = getCollectibleCycleValues(pickup)
    if not readable then return false, "unreadable_cycle" end
    if type(pickup.AddCollectibleCycle) ~= "function"
        or type(pickup.RemoveCollectibleCycle) ~= "function" then
        return false, "missing_cycle_api"
    end
    if #tail >= MAX_COLLECTIBLE_CYCLE_ITEMS then return false, "cycle_full" end

    local beforeHead, beforeSeed = pickup.SubType, pickup.InitSeed
    local extra, seed, poolType = getExtraCycleItem(pickup, makeItemSet(getCycleItems(pickup)))
    if not extra then return false, "no_pool_item" end
    -- Preview callbacks are external code too. Do not charge or edit a changed
    -- source, even if a callback changed it to another valid collectible.
    local before, beforeReadable = getCollectibleCycleValues(pickup)
    if not beforeReadable or not sameTail(tail, before)
        or pickup.SubType ~= beforeHead or pickup.InitSeed ~= beforeSeed then
        return false, "source_changed"
    end
    pcall(pickup.AddCollectibleCycle, pickup, extra)
    local after, afterReadable = getCollectibleCycleValues(pickup)
    local expected = {}
    for i, id in ipairs(tail) do expected[i] = id end
    expected[#expected + 1] = extra
    -- The observed append is authoritative even if an interceptor throws after it.
    if not (afterReadable and sameTail(expected, after)
        and pickup.SubType == beforeHead and pickup.InitSeed == beforeSeed) then
        return false, "add_failed"
    end

    -- Delivery precedes depletion. A failed append never makes a decreasing
    -- draw. Record the delivered slot before calling other mods' pool callbacks.
    state.bonusItems[#state.bonusItems + 1] = extra
    state.bonusItem = state.bonusItems[1]
    state.poolType = poolType
    markSavedBonusState(pickup, state)
    local pool = Game():GetItemPool()
    local paid, actual = pcall(pool.GetCollectible, pool, poolType, true, seed,
        (CollectibleType and CollectibleType.COLLECTIBLE_NULL) or 0)
    if paid and isValidCollectibleId(actual) then
        if actual ~= extra then
            state.pendingSwap = {from=extra, to=actual, slot=#state.bonusItems}
            markSavedBonusState(pickup, state)
            -- Only exchange the exact staged queue. A foreign callback's
            -- transformation is authoritative and must not be overwritten.
            local current, valid = getCollectibleCycleValues(pickup)
            if valid and pickup.SubType == beforeHead and pickup.InitSeed == beforeSeed
                and sameTail(expected, current) then
                settleBonusSwap(pickup, state)
            else
                state.pendingSwap = nil
                markSavedBonusState(pickup, state)
            end
        end
    else
        -- Keep the delivered choice: a throwing pool callback may already have
        -- depleted stock. Retrying the draw would charge this reward twice.
        ConchBlessing.printError("[Severed Oath] Pool commit failed after bonus delivery; draw will not be repeated.")
    end
    return true, extra
end

local function retrySignature(pickup, target)
    local ids = getCollectibleCycleValues(pickup)
    ids[#ids + 1] = pickup.SubType
    table.sort(ids)
    return tostring(target) .. ":" .. table.concat(ids, ",") .. ":"
        .. tostring(pickup.AddCollectibleCycle) .. ":" .. tostring(pickup.GetCollectibleCycle)
        .. ":" .. tostring(pickup.RemoveCollectibleCycle)
end

local function finishHeldBonusCycle(pickup, state, target)
    if state.grantBusy then return end
    local hash = GetPtrHash(pickup)
    if grantInFlight[hash] then return end
    grantInFlight[hash] = true
    state.grantBusy = true
    state.bonusItems = state.bonusItems or {}
    for _ = #state.bonusItems + 1, target do
        local added, detail = addHeldBonusCycle(pickup, state)
        if not added then
            state.retrySignature = retrySignature(pickup, target)
            state.retryFrame = Game():GetFrameCount() + 30
            ConchBlessing.printDebug(
                "[Severed Oath] Deferred bonus for %s: %s.", tostring(pickup.InitSeed), tostring(detail))
            break
        end
        if state.pendingSwap then break end
    end
    state.done = #state.bonusItems >= target
    state.grantBusy = nil
    grantInFlight[hash] = nil
    writeCycleStateToPickup(pickup, state)
    updateBonusSeen(pickup, state)
end

local function getSplitCycleItems(pickup)
    local items = getCycleItems(pickup)
    local state = getPickupCycleState(pickup)
    updateBonusSeen(pickup, state)
    return items
end

local function spawnCleaverSlashEffect(pos, player)
    if not pos then
        return
    end

    local variant = EffectVariant.CLEAVER_SLASH
        or EffectVariant.SCYTHE_BREAK
        or EffectVariant.POOF01
        or EffectVariant.POOF_1
        or 15
    Isaac.Spawn(EntityType.ENTITY_EFFECT, variant, 0, pos, Vector.Zero, player)
end

local function savePickupState(pickup)
    return {
        autoUpdatePrice = pickup.AutoUpdatePrice,
        charge = pickup.Charge,
        isShopItem = pickup:IsShopItem(),
        price = pickup.Price,
        shopItemId = pickup.ShopItemId,
        timeout = pickup.Timeout,
        wait = pickup.Wait,
    }
end

local function restorePickupShopState(pickup, state)
    local restoredWithMakeShopItem = false
    -- Initialize engine-owned shop/deal state when available; older runtimes
    -- still receive the exact exposed fields through the fallback below.
    if state.isShopItem and type(pickup.MakeShopItem) == "function" then
        restoredWithMakeShopItem = pcall(function()
            pickup:MakeShopItem(state.shopItemId)
        end)
    end

    if not restoredWithMakeShopItem and state.shopItemId ~= nil then
        pickup.ShopItemId = state.shopItemId
    end

    if state.price ~= nil then
        pickup.Price = state.price
    end
    if state.autoUpdatePrice ~= nil and pickup.AutoUpdatePrice ~= nil then
        pickup.AutoUpdatePrice = state.autoUpdatePrice
    end
end

local function applyPickupState(pickup, state, optionsPickupIndex)
    if not pickup or not state then
        return
    end

    restorePickupShopState(pickup, state)
    pickup.OptionsPickupIndex = tonumber(optionsPickupIndex) or 0
    if state.timeout ~= nil then
        pickup.Timeout = state.timeout
    end
    if state.charge ~= nil then
        pickup.Charge = state.charge
    end

    local wait = tonumber(state.wait) or 0
    pickup.Wait = math.max(wait, MIN_PICKUP_WAIT)

    pickup.Touched = false
end

local function getSplitPosition(room, basePos, index, count)
    local centeredIndex = index - ((count + 1) / 2)
    local target = basePos + Vector(centeredIndex * SPLIT_SPACING, 0)
    local ok, pos = pcall(function()
        return room:FindFreePickupSpawnPosition(target, 0, true)
    end)
    if ok and pos then
        return pos
    end
    return target
end

local function spawnSplitPickup(itemId, pos, state, player, optionsPickupIndex)
    -- Spawn as a non-collectible first so Glitched Crown/Birthright/Binge Eater
    -- do not initialize a fresh cycle and consume extra pool entries.
    local entity = Isaac.Spawn(
        EntityType.ENTITY_PICKUP,
        PickupVariant.PICKUP_COIN,
        (CoinSubType and CoinSubType.COIN_PENNY) or 1,
        pos,
        Vector.Zero,
        player
    )
    local pickup = entity and entity:ToPickup() or nil
    if not pickup then
        return nil
    end

    local data = pickup:GetData()
    data[SPLIT_MARKER] = true
    data[SPLIT_ITEM_MARKER] = itemId
    data[SPLIT_SEED_MARKER] = pickup.InitSeed -- the Morph below keeps this seed
    data[CYCLE_DONE_MARKER] = true

    local ok = pcall(function()
        pickup:Morph(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COLLECTIBLE, itemId, true, true, true)
    end)
    if not ok or pickup.Variant ~= PickupVariant.PICKUP_COLLECTIBLE then
        pickup:Remove()
        return nil
    end
    data = pickup:GetData()
    data[SPLIT_MARKER] = true
    data[SPLIT_ITEM_MARKER] = itemId
    data[SPLIT_SEED_MARKER] = pickup.InitSeed
    if type(pickup.RemoveCollectibleCycle) == "function" then
        pcall(function()
            pickup:RemoveCollectibleCycle()
        end)
    end

    applyPickupState(pickup, state, optionsPickupIndex)
    setPickupCycleState(pickup, {
        eligible = false,
        done = true,
        poolType = getRoomPoolType(),
        item = itemId,
        splitItem = itemId,
    })
    markSavedSplitPickup(pickup, itemId)
    return pickup
end

local function splitPickup(entry, player)
    local pickup = entry.pickup
    local cycleItems = entry.cycleItems
    local room = Game():GetRoom()
    local basePos = entry.basePos
    local state = entry.state
    local count = #cycleItems

    spawnCleaverSlashEffect(basePos, player)
    ConchBlessing.printDebug(
        "[Severed Oath] Spawning split items from seed=%s items=[%s].",
        tostring(pickup.InitSeed),
        formatItemList(cycleItems)
    )
    pickup:Remove()

    for index, itemId in ipairs(cycleItems) do
        local pos = getSplitPosition(room, basePos, index, count)
        local optionsPickupIndex = entry.splitOptions and entry.splitOptions[index] or 0
        spawnSplitPickup(itemId, pos, state, player, optionsPickupIndex)
    end

    return count
end

local function collectSplitEntries()
    local entries = {}
    local maxOptionsPickupIndex = 0

    for _, entity in ipairs(Isaac.GetRoomEntities()) do
        if entity.Type == EntityType.ENTITY_PICKUP
            and entity.Variant == PickupVariant.PICKUP_COLLECTIBLE then
            local pickup = entity:ToPickup()
            if pickup and pickup:Exists() then
                markPickupCycleState(pickup)
                if not pickup:GetData()[SPLIT_MARKER] then

                    local optionsPickupIndex = getPickupOptionsIndex(pickup)
                    maxOptionsPickupIndex = math.max(maxOptionsPickupIndex, optionsPickupIndex)

                    local rawCycleValues = getCollectibleCycleValues(pickup)
                    local rawCycleItems = getCycleItems(pickup)
                    local cycleItems = getSplitCycleItems(pickup)
                    local state = getPickupCycleState(pickup)
                    if #rawCycleItems > 1 or (state and state.bonusItem) then
                        logVerify(string.format(
                            "split-check seed=%s subtype=%s options=%s cycleRaw=[%s] unique=[%s] split=[%s] bonus=%s seen=%s",
                            tostring(pickup.InitSeed),
                            tostring(pickup.SubType),
                            tostring(optionsPickupIndex),
                            formatItemList(rawCycleValues),
                            formatItemList(rawCycleItems),
                            formatItemList(cycleItems),
                            tostring(state and state.bonusItem),
                            tostring(state and state.bonusSeen)
                        ))
                    end
                    if #cycleItems > 1 then
                        table.insert(entries, {
                            pickup = pickup,
                            basePos = pickup.Position,
                            cycleItems = cycleItems,
                            optionsPickupIndex = optionsPickupIndex,
                            state = savePickupState(pickup),
                            splitOptions = {},
                        })
                    end
                end
            end
        end
    end

    return entries, maxOptionsPickupIndex
end

local function assignSplitOptions(entries, firstFreeOptionsPickupIndex)
    local optionGroups = {}
    for _, entry in ipairs(entries) do
        if entry.optionsPickupIndex > 0 then
            local key = entry.optionsPickupIndex
            optionGroups[key] = optionGroups[key] or {}
            table.insert(optionGroups[key], entry)
        end
    end

    local nextOptionsPickupIndex = firstFreeOptionsPickupIndex
    for _, group in pairs(optionGroups) do
        if #group > 1 then
            local maxCycleCount = 0
            for _, entry in ipairs(group) do
                maxCycleCount = math.max(maxCycleCount, #entry.cycleItems)
            end

            for cycleIndex = 1, maxCycleCount do
                local linkedCount = 0
                for _, entry in ipairs(group) do
                    if entry.cycleItems[cycleIndex] then
                        linkedCount = linkedCount + 1
                    end
                end

                if linkedCount > 1 then
                    for _, entry in ipairs(group) do
                        if entry.cycleItems[cycleIndex] then
                            entry.splitOptions[cycleIndex] = nextOptionsPickupIndex
                        end
                    end
                    nextOptionsPickupIndex = nextOptionsPickupIndex + 1
                end
            end
        end
    end
end

local function splitRoomCycles(player)
    local splitCount = 0
    local spawnedCount = 0
    local entries, maxOptionsPickupIndex = collectSplitEntries()
    local poolTypes = collectAllPoolTypes()
    local visibleItems = getEntryCycleItemSet(entries)
    local beforePoolStats = capturePoolStats(poolTypes)
    logVerify(string.format("active-before entries=%d pools=all(%d) visible=[%s]", #entries, #poolTypes, formatItemList(collectSortedIds(visibleItems))))
    assignSplitOptions(entries, maxOptionsPickupIndex + 1)

    for _, entry in ipairs(entries) do
        if entry.pickup and entry.pickup:Exists() then
            local count = splitPickup(entry, player)
            splitCount = splitCount + 1
            spawnedCount = spawnedCount + count
        end
    end

    local afterPoolStats = capturePoolStats(poolTypes)
    if splitCount > 0 then
        logPoolStatsDelta("after-active", beforePoolStats, afterPoolStats, poolTypes, visibleItems)
        logRemovedDelta("after-active", beforePoolStats, afterPoolStats, poolTypes, visibleItems)
        queueDelayedPoolCheck("after-active+2f", beforePoolStats, poolTypes, 2, visibleItems)
    else
        logVerify("active-after no split targets")
        logRemovedDelta("after-active", beforePoolStats, afterPoolStats, poolTypes, visibleItems)
    end

    return splitCount, spawnedCount
end

function M.onUseItem(_, collectibleId, rng, player, useFlags, activeSlot, varData)
    if collectibleId ~= SEVERED_OATH_ID then
        return
    end

    -- Reject a use that names no player instead of borrowing player 0, whose
    -- position and ownership belong to someone else in co-op.
    if not player or not player.Position then
        ConchBlessing.printError("[Severed Oath] Use rejected: the callback named no player.")
        return { Discharge = false, Remove = false, ShowAnim = false }
    end

    local splitCount, spawnedCount = splitRoomCycles(player)
    if splitCount <= 0 then
        logVerify("active-result no cycling collectible pickups found")
        ConchBlessing.printDebug("[Severed Oath] No cycling collectible pickups found.")
        return { Discharge = false, Remove = false, ShowAnim = false }
    end

    SFXManager():Play(SoundEffect.SOUND_POWERUP_SPEWER, require("scripts.lib.sound_volume").volume(1.0), 0, false, 1.0, 0)
    logVerify(string.format("active-result split=%d spawned=%d", splitCount, spawnedCount))
    ConchBlessing.printDebug("[Severed Oath] Split %d cycling pickups into %d items.", splitCount, spawnedCount)
    return { Discharge = true, Remove = false, ShowAnim = true }
end

-- Native rotations preserve the complete circular sequence. Absence alone is
-- not evidence of a dropped bonus: external rerolls/morphs may intentionally
-- replace or clear it. Keep the grant ledger, but never re-add historical IDs.

-- Keep this item's owned bonus identity aligned when the central Magic Conch
-- transaction rewrites a member of the same collectible cycle. It may change
-- only one copy of an item the circle holds twice, so a bonus entry follows the
-- rewrite only when the circle no longer holds enough of the old item for it.
function M.onCollectibleCycleRewritten(pickup, replacements)
    if not pickup or type(replacements) ~= "table" then
        return
    end

    markPickupCycleState(pickup)
    local state = getPickupCycleState(pickup)
    if not (state and state.bonusItems) then return end
    local left = {}
    for _, itemId in ipairs(getCollectibleCycleValues(pickup)) do left[itemId] = (left[itemId] or 0) + 1 end
    left[pickup.SubType] = (left[pickup.SubType] or 0) + 1
    local changed = false
    for i, oldBonus in ipairs(state.bonusItems) do
        local newBonus = replacements[oldBonus]
        local stillThere = (left[oldBonus] or 0) > 0
        if stillThere then left[oldBonus] = left[oldBonus] - 1 end
        if not stillThere and newBonus ~= oldBonus and isValidCollectibleId(newBonus) then
            state.bonusItems[i] = newBonus
            changed = true
        end
    end
    if not changed then return end
    state.pendingSwap = nil
    state.bonusItem = state.bonusItems[1]
    writeCycleStateToPickup(pickup, state)
    markSavedBonusState(pickup, state)
    logVerify(string.format(
        "cycle-upgrade bonuses seed=%s items=%s",
        tostring(pickup.InitSeed),
        formatItemList(state.bonusItems)
    ))
end

-- SaveManager copies a source's record onto a fresh same-seed copy before
-- this item's own init callback; note the copy so only its record is dropped.
-- It forgets the pairing every update, so a native turn or Morph of a pedestal
-- with a same-seed twin would overwrite that pedestal's own record with the
-- twin's; refuse the copy for a pedestal this room already classified.
function M.onDupePickupDataLoad(_, _, duped)
    if not (duped and type(GetPtrHash) == "function") then return end
    ensureCycleRoomState()
    local hash = GetPtrHash(duped)
    if seenPickups[hash] == duped.InitSeed then return true end
    copiedPickups[hash] = duped.InitSeed
end

do
    local mod = ConchBlessing.originalMod
    local saveManager = ConchBlessing.SaveManager or SaveManager
    local callback = saveManager and saveManager.SaveCallbacks and saveManager.SaveCallbacks.DUPE_PICKUP_DATA_LOAD
    if mod and mod.__SAVEMANAGER_UNIQUE_KEY and callback and type(mod.AddCallback) == "function" then
        mod:AddCallback(callback, M.onDupePickupDataLoad)
    end
end

function M.onPostPickupInit(_, pickup)
    if M._gameStartResolved ~= true then return end
    if pickup and type(GetPtrHash) == "function" and grantInFlight[GetPtrHash(pickup)] then return end
    markPickupCycleState(pickup, false, true)
end

function M.onPostPickupUpdate(_, pickup)
    if M._gameStartResolved ~= true then return end
    if not pickup or pickup.Variant ~= PickupVariant.PICKUP_COLLECTIBLE then
        return
    end
    if type(GetPtrHash) == "function" and grantInFlight[GetPtrHash(pickup)] then return end
    -- A Magic Conch upgrade holds this pedestal's queue while it plays; the
    -- Oath waits until the queue is back.
    local upgrade = ConchBlessing.upgrade
    if upgrade and type(upgrade.isCycleFrozen) == "function" and upgrade.isCycleFrozen(pickup) then return end

    markPickupCycleState(pickup)
    local state = getPickupCycleState(pickup)
    if not state then
        return
    end
    writeCycleStateToPickup(pickup, state)
    if state.grantBusy then return end
    settleBonusSwap(pickup, state)

    if pickup:GetData()[SPLIT_MARKER] then
        state.done = true
        writeCycleStateToPickup(pickup, state)
        return
    end
    if not state.eligible then
        state.done = true
        writeCycleStateToPickup(pickup, state)
        return
    end

    local target = heldBonusCount()
    -- The provider may upgrade the held active after this pickup's callback.
    -- Grow our contribution once from one to two; never roll it again on
    -- rotation, owner loss, downgrade, revisit, or continue. Granted choices stay.
    local granted = #(state.bonusItems or {})
    if not state.pendingSwap and target > granted then
        local signature = retrySignature(pickup, target)
        if state.retrySignature ~= signature or Game():GetFrameCount() >= (state.retryFrame or 0) then
            finishHeldBonusCycle(pickup, state, target)
        end
    end
end

local function isFirstVisit()
    local room = Game():GetRoom()
    local ok, first = pcall(function() return room:IsFirstVisit() end)
    return ok and first == true
end

function M.onGameStarted(_, isContinued)
    M._cyclePickupStates = {}
    M._cycleRoomKey = nil
    M._pendingPoolChecks = {}
    M._gameStartResolved = true

    local pickups = captureRoomPickupSnapshot()
    -- A continued room was seen before the save; only a new run's room is new.
    M._roomFirstVisit = isContinued ~= true and isFirstVisit()
    for _, pickup in ipairs(pickups) do
        markPickupCycleState(pickup, true)
    end
    logVerify(string.format(
        "game-start continued=%s pickups=%d",
        tostring(isContinued == true),
        #pickups
    ))

    local poolTypes = collectPoolTypesFromEntries({})
    logRemovedSnapshot("game-start", capturePoolStats(poolTypes), poolTypes)
end

function M.onPostNewRoom()
    ensureCycleRoomState()
    if M._gameStartResolved ~= true then
        return
    end

    local pickups = captureRoomPickupSnapshot()
    M._roomFirstVisit = isFirstVisit()
    for _, pickup in ipairs(pickups) do
        markPickupCycleState(pickup, true)
    end
    logVerify(string.format("room-snapshot pickups=%d first=%s", #pickups, tostring(M._roomFirstVisit)))
end

function M.onExecuteCmd(_, command, params)
    if command == "cb_removed" or command == "cb_excluded" then
        local args = parseCommandParams(params)
        local poolTypes
        if args[1] == "all" then
            poolTypes = collectAllPoolTypes()
        else
            local poolType = tonumber(args[1]) or getRoomPoolType()
            poolTypes = { poolType }
        end
        manualPoolOutput = true
        logRemovedSnapshot("cmd", capturePoolStats(poolTypes), poolTypes)
        manualPoolOutput = false
        return
    end

    if command ~= "cb_pool" and command ~= "cb_pooldump" then
        return
    end

    local args = parseCommandParams(params)
    local poolType = tonumber(args[1]) or getRoomPoolType()
    local secondArg = args[2]
    if secondArg and secondArg ~= "all" then
        local itemId = tonumber(secondArg)
        if itemId then
            dumpPoolItem(poolType, itemId)
            return
        end
    end

    dumpPool(poolType, secondArg == "all" or args[1] == "all")
end

function M.onUpdate()
    ensureCycleRoomState()
    processPendingPoolChecks()
end
