local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/systems/magic_conch_upgrades.md (read before changing this file)
-- Conch's Blessing - Upgrade System
-- Item conversion system using Magic Conch API

local Exclusions = require("scripts.lib.upgrade_exclusions")

ConchBlessing.printDebug("Upgrade system loaded!")

-- Upgrade job queue (ensures BEFORE fully completes before AFTER)
ConchBlessing._upgradeJobs = ConchBlessing._upgradeJobs or {}

local function _resolveFunction(path)
    if type(path) ~= "string" then
        return nil
    end
    
    ConchBlessing.printDebug("_resolveFunction called with path: " .. tostring(path))
    
    -- Try to use CallbackManager first if available
    if ConchBlessing.CallbackManager and ConchBlessing.CallbackManager.getFunctionByPath then
        local func = ConchBlessing.CallbackManager.getFunctionByPath(path)
        ConchBlessing.printDebug("  CallbackManager result: " .. tostring(func))
        if func then
            return func
        end
    end
    
    -- Fallback: direct function lookup
    local parts = {}
    for part in path:gmatch("[^%.]+") do
        table.insert(parts, part)
    end
    
    ConchBlessing.printDebug("  Direct lookup parts: " .. table.concat(parts, ", "))
    
    local current = ConchBlessing
    for _, part in ipairs(parts) do
        if current and current[part] then
            current = current[part]
            ConchBlessing.printDebug("    Found part: " .. part .. " -> " .. tostring(current))
        else
            ConchBlessing.printDebug("    Missing part: " .. part)
            return nil
        end
    end
    
    ConchBlessing.printDebug("  Final result: " .. tostring(current))
    return current
end

local VALID_UPGRADE_FLAGS = {
    positive = true,
    neutral = true,
    negative = true,
}

local PENDING_UPGRADE_DATA_KEY = "__ConchBlessingUpgradeJob"
local PICKUP_LOCK_DATA_KEY = "__ConchBlessingUpgradePickupLock"
local MAX_COLLECTIBLE_CYCLE_ITEMS = 8
-- A pedestal mid-upgrade is written to its room's save, so leaving the room or
-- the game never loses the answer: the next visit finds it already evolved
-- (user decision 2026-11-07). Pedestals do not move, so seed and place find it.
local PENDING_SAVE_KEY = "conchUpgrades"
local PENDING_MATCH_DISTANCE = 16

local function _callUpgradeFunction(label, fn, ...)
    if type(fn) ~= "function" then
        return 0
    end

    local ok, result = pcall(fn, ...)
    if not ok then
        ConchBlessing.printError("[Upgrade] " .. label .. " failed: " .. tostring(result))
        return 0
    end

    return tonumber(result) or 0
end

local function _callConfiguredHook(path, label, ...)
    if path == nil then
        return 0
    end

    local fn = _resolveFunction(path)
    if type(fn) ~= "function" then
        ConchBlessing.printError("[Upgrade] " .. label .. " is not callable: " .. tostring(path))
        return 0
    end

    return _callUpgradeFunction(label, fn, ...)
end

local function _getUpgradeTemplate(flag, itemKey)
    if not VALID_UPGRADE_FLAGS[flag] then
        return nil
    end

    local templateRoot = ConchBlessing.template
    local template = templateRoot and templateRoot[flag] or nil
    if itemKey and templateRoot and type(templateRoot.forItem) == "function" then
        template = templateRoot.forItem(itemKey, flag)
    end
    if type(template) ~= "table"
        or type(template.onBeforeChange) ~= "function"
        or type(template.onAfterChange) ~= "function" then
        ConchBlessing.printError("[Upgrade] Missing template for flag: " .. tostring(flag))
        return nil
    end

    return template
end

-- Normalize origin declaration (number | string | table) to numeric id and trinket/collectible type
local function _resolveOriginAny(originDecl, fallbackItemType)
    local explicitType = nil
    local resolvedId = nil

    -- Accept simple number id directly
    if type(originDecl) == "number" then
        resolvedId = originDecl
    elseif type(originDecl) == "string" then
        -- Try by name; prefer collectible first, then trinket
        local ok1, idCol = pcall(function()
            return Isaac.GetItemIdByName and Isaac.GetItemIdByName(originDecl) or nil
        end)
        if ok1 and type(idCol) == "number" and idCol > 0 then
            resolvedId = idCol
            explicitType = "collectible"
        else
            local ok2, idTr = pcall(function()
                return Isaac.GetTrinketIdByName and Isaac.GetTrinketIdByName(originDecl) or nil
            end)
            if ok2 and type(idTr) == "number" and idTr > 0 then
                resolvedId = idTr
                explicitType = "trinket"
            end
        end
    elseif type(originDecl) == "table" then
        explicitType = originDecl.type
        resolvedId = originDecl.id
        if not resolvedId then
            if originDecl.collectible then
                explicitType = explicitType or "collectible"
                local okC, idC = pcall(function()
                    return Isaac.GetItemIdByName and Isaac.GetItemIdByName(originDecl.collectible) or nil
                end)
                if okC and type(idC) == "number" and idC > 0 then
                    resolvedId = idC
                end
            elseif originDecl.trinket then
                explicitType = explicitType or "trinket"
                local okT, idT = pcall(function()
                    return Isaac.GetTrinketIdByName and Isaac.GetTrinketIdByName(originDecl.trinket) or nil
                end)
                if okT and type(idT) == "number" and idT > 0 then
                    resolvedId = idT
                end
            elseif originDecl.name then
                if explicitType == "trinket" then
                    local okTN, idTN = pcall(function()
                        return Isaac.GetTrinketIdByName and Isaac.GetTrinketIdByName(originDecl.name) or nil
                    end)
                    if okTN and type(idTN) == "number" and idTN > 0 then
                        resolvedId = idTN
                    end
                elseif explicitType == "collectible" then
                    local okCN, idCN = pcall(function()
                        return Isaac.GetItemIdByName and Isaac.GetItemIdByName(originDecl.name) or nil
                    end)
                    if okCN and type(idCN) == "number" and idCN > 0 then
                        resolvedId = idCN
                    end
                else
                    -- No explicit type: try collectible then trinket
                    local okCN, idCN = pcall(function()
                        return Isaac.GetItemIdByName and Isaac.GetItemIdByName(originDecl.name) or nil
                    end)
                    if okCN and type(idCN) == "number" and idCN > 0 then
                        resolvedId = idCN
                        explicitType = "collectible"
                    else
                        local okTN, idTN = pcall(function()
                            return Isaac.GetTrinketIdByName and Isaac.GetTrinketIdByName(originDecl.name) or nil
                        end)
                        if okTN and type(idTN) == "number" and idTN > 0 then
                            resolvedId = idTN
                            explicitType = "trinket"
                        end
                    end
                end
            end
        end
    end

    -- Decide trinket vs collectible
    local isTrinket = nil
    if type(explicitType) == "string" then
        local t = string.lower(explicitType)
        if t == "trinket" then isTrinket = true end
        if t == "collectible" then isTrinket = false end
    end
    if isTrinket == nil and type(fallbackItemType) == "string" then
        local t = string.lower(fallbackItemType)
        if t == "trinket" then isTrinket = true end
        if t == "collectible" then isTrinket = false end
    end
    if isTrinket == nil and resolvedId then
        local cfg = Isaac and Isaac.GetItemConfig and Isaac.GetItemConfig()
        if cfg then
            if cfg:GetTrinket(resolvedId) then
                isTrinket = true
            elseif cfg:GetCollectible(resolvedId) then
                isTrinket = false
            end
        end
    end

    ConchBlessing.printDebug("_resolveOriginAny: origin=" .. tostring(originDecl) .. ", id=" .. tostring(resolvedId) .. ", isTrinket=" .. tostring(isTrinket))
    return resolvedId, isTrinket
end

local function _spawnEffects(list, pos)
    if not list then return end
    for _, eff in ipairs(list) do
        local count = eff.count or 1
        local spread = eff.spread or 0
        local etype = eff.entityType or EntityType.ENTITY_EFFECT
        local evar = eff.variant or EffectVariant.POOF01
        local esub = eff.subType or 0
        for i = 1, count do
            local offset = spread > 0 and Vector(math.random(-spread, spread), math.random(-spread, spread)) or Vector.Zero
            local ent = Isaac.Spawn(etype, evar, esub, pos + offset, Vector.Zero, nil)
            local effObj = ent:ToEffect()
            if effObj then
                if eff.timeout and eff.timeout > 0 then effObj.Timeout = eff.timeout end
                if eff.depthOffset then effObj.DepthOffset = eff.depthOffset end
                if eff.scale then effObj.SpriteScale = Vector(eff.scale, eff.scale) end
                if eff.color then
                    local c = eff.color
                    effObj:SetColor(Color(c.r or 1, c.g or 1, c.b or 1, c.a or 1, c.ro or 0, c.go or 0, c.bo or 0), -1, 1, false, false)
                end
            end
        end
    end
end

local Pending = {}

local function _saveManager()
    local sm = ConchBlessing.SaveManager
    if type(sm) ~= "table" or type(sm.IsLoaded) ~= "function" or type(sm.GetRoomSave) ~= "function" then
        return nil
    end
    local ok, loaded = pcall(sm.IsLoaded)
    return ok and loaded == true and sm or nil
end

-- The current room's records, keyed by id; nil without a loaded save.
function Pending.records(create)
    local sm = _saveManager()
    if not sm then return nil end
    local getter = create and sm.GetRoomSave or sm.TryGetRoomSave
    if type(getter) ~= "function" then return nil end
    local ok, save = pcall(getter, nil, false)
    if not ok or type(save) ~= "table" then return nil end
    if create and type(save[PENDING_SAVE_KEY]) ~= "table" then save[PENDING_SAVE_KEY] = {} end
    local records = save[PENDING_SAVE_KEY]
    return type(records) == "table" and records or nil, save
end

function Pending.flush()
    local sm = _saveManager()
    if sm and type(sm.Save) == "function" then pcall(sm.Save) end
end

function Pending.add(record)
    local records, save = Pending.records(true)
    if not records then return nil end
    save.conchUpgradeSerial = (tonumber(save.conchUpgradeSerial) or 0) + 1
    local id = "u" .. tostring(save.conchUpgradeSerial)
    records[id] = record
    Pending.flush()
    return id
end

function Pending.remove(id)
    if not id then return end
    local records = Pending.records(false)
    if records and records[id] ~= nil then
        records[id] = nil
        Pending.flush()
    end
end

local function _trackJobPickup(job, pickup)
    job.pickup = pickup
    job.pickupPtr = EntityPtr(pickup)
    job.pickupHash = GetPtrHash(pickup)
end

local function _jobMatchesPickup(job, pickup)
    local live = job.pickupPtr and job.pickupPtr.Ref
    -- During the exact Morph call, init callbacks can already see the new
    -- wrapper while the old EntityPtr has expired. This short lease ends as
    -- soon as Morph returns; ordinary updates require the live reference.
    -- A native Morph proven at MC_PRE_PICKUP_MORPH holds the same lease.
    return pickup and pickup:Exists() and (job.morphing or job.nativeMorphLease or (live and live:Exists()))
        and GetPtrHash(pickup) == job.pickupHash
end

local function _isPickupPending(pickup)
    if not pickup then
        return false
    end

    local data = pickup:GetData()
    if data and data[PENDING_UPGRADE_DATA_KEY] ~= nil then
        return true
    end

    for _, job in ipairs(ConchBlessing._upgradeJobs) do
        if _jobMatchesPickup(job, pickup) and (job.phase == 0 or job.phase == 1) then
            return true
        end
    end

    return false
end

local function _copySequence(values)
    local copy = {}
    for index, value in ipairs(values or {}) do
        copy[index] = value
    end
    return copy
end

local function _sequencesMatch(left, right)
    if type(left) ~= "table" or type(right) ~= "table" or #left ~= #right then
        return false
    end

    for index, value in ipairs(left) do
        if right[index] ~= value then
            return false
        end
    end
    return true
end

local function _cyclesMatch(left, right)
    if type(left) ~= "table" or type(right) ~= "table" or #left ~= #right then
        return false
    end
    if #left == 0 then
        return true
    end

    for offset = 0, #right - 1 do
        local matches = true
        for index, value in ipairs(left) do
            local rightIndex = ((index + offset - 1) % #right) + 1
            if right[rightIndex] ~= value then
                matches = false
                break
            end
        end
        if matches then
            return true
        end
    end
    return false
end

local function _readCollectibleCycle(pickup)
    if not pickup or pickup.Variant ~= PickupVariant.PICKUP_COLLECTIBLE then
        return { supported = false, items = {} }
    end
    if type(pickup.GetCollectibleCycle) ~= "function" then
        return { supported = false, items = {} }
    end

    local ok, cycle = pcall(function()
        return pickup:GetCollectibleCycle()
    end)
    if not ok or type(cycle) ~= "table" then
        return nil, "GetCollectibleCycle failed: " .. tostring(cycle)
    end

    local queue = {}
    for index, itemId in ipairs(cycle) do
        if type(itemId) ~= "number" or itemId <= 0 then
            return nil, "invalid collectible cycle entry at " .. tostring(index)
        end
        queue[index] = itemId
    end
    if #queue > MAX_COLLECTIBLE_CYCLE_ITEMS then
        return nil, "collectible cycle exceeds capacity"
    end
    if type(pickup.SubType) ~= "number" or pickup.SubType <= 0 then
        return nil, "invalid displayed collectible"
    end

    -- REPENTOGON exposes only the queued entries. The currently displayed
    -- SubType is the head of the same logical circle; every native display step
    -- rotates that head into the tail of the queue.
    local items = { pickup.SubType }
    for _, itemId in ipairs(queue) do
        table.insert(items, itemId)
    end

    return { supported = true, items = items, queue = queue }
end

local function _mapCycleItem(itemId, resultType)
    local maps = Exclusions.maps()
    local mappings = maps and maps["C:" .. tostring(itemId)]
    return mappings and mappings[resultType] or nil
end

-- Only the choice on show when the answer comes evolves (user decision
-- 2026-10-29): the player has to time the Conch to the choice they want, even
-- when the circle holds other evolvable ones. So a pedestal whose shown item has
-- no evolution is no cycle job, nor an error.
local function _buildCollectibleCyclePlan(pickup, resultType)
    local upgradeData = _mapCycleItem(pickup.SubType, resultType)
    if not upgradeData then return nil end
    local snapshot, snapshotError = _readCollectibleCycle(pickup)
    if not snapshot then
        return nil, snapshotError
    end
    if not snapshot.supported or #snapshot.queue == 0 then
        return nil
    end
    if type(pickup.RemoveCollectibleCycle) ~= "function"
        or type(pickup.AddCollectibleCycle) ~= "function" then
        return nil, "collectible cycle mutation methods are unavailable"
    end

    if upgradeData.itemData and upgradeData.itemData.type == "trinket" then
        return nil, "a collectible cycle target cannot be a trinket"
    end

    return {
        sourceCycle = _copySequence(snapshot.items),
        primaryUpgradeData = upgradeData,
        replacements = { [pickup.SubType] = upgradeData.upgradeId },
    }
end

-- Where the choice that was on show at the answer sits in the live circle. The
-- circle keeps turning, so it may be anywhere by the commit. A circle that
-- repeats itself (A,B,A,B) fits several turns; those places hold the same
-- item, so the one on show now wins.
local function _shownChoicePosition(sourceCycle, liveItems)
    local count = #liveItems
    local found = nil
    for offset = 0, count - 1 do
        local fits = true
        for index, itemId in ipairs(sourceCycle) do
            if liveItems[((index + offset - 1) % count) + 1] ~= itemId then
                fits = false
                break
            end
        end
        if fits then
            if offset == 0 then return 1 end
            found = found or offset + 1
        end
    end
    return found
end

-- Morph may reinitialize native lifetime/pointer bookkeeping even when its
-- seed is preserved. Notify an exact job observer synchronously, while the
-- pickup supplied to this canonical operation is still in hand. Never recover
-- a replacement by scanning for matching positions, subtypes or seeds.
local function _morphUpgradePickup(job, pickup, variant, subtype)
    if job then job.morphing = true end
    local ok, err = pcall(function()
        pickup:Morph(EntityType.ENTITY_PICKUP, variant, subtype, true, true, true)
    end)
    if job then
        job.morphing = false
        _trackJobPickup(job, pickup)
    end
    -- Also rebind after a partial Morph failure so cancellation can clean up
    -- the very entity that the failed operation may already have reinitialized.
    if job and job.onPickupReinitialized then
        local observed, observeError = pcall(job.onPickupReinitialized, pickup)
        if not observed then return false, "pickup rebind failed: " .. tostring(observeError) end
    end
    return ok, err
end

local function _rebuildCollectibleCycle(pickup, fullCycle, job)
    if not pickup
        or type(pickup.RemoveCollectibleCycle) ~= "function"
        or type(pickup.AddCollectibleCycle) ~= "function"
        or type(pickup.GetCollectibleCycle) ~= "function" then
        return false, "collectible cycle API is unavailable"
    end
    local displayedItemId = fullCycle and fullCycle[1] or nil
    if type(displayedItemId) ~= "number" or displayedItemId <= 0 then
        return false, "invalid displayed collectible"
    end
    if #fullCycle - 1 > MAX_COLLECTIBLE_CYCLE_ITEMS then
        return false, "collectible cycle exceeds capacity"
    end

    local morphOk, morphError = _morphUpgradePickup(job, pickup, PickupVariant.PICKUP_COLLECTIBLE, displayedItemId)
    if not morphOk then
        return false, "Morph failed: " .. tostring(morphError)
    end

    -- Morph can let an owned/native modifier initialize a fresh list. Clear it
    -- once more before restoring the exact ordered snapshot.
    local clearOk, clearError = pcall(function()
        pickup:RemoveCollectibleCycle()
    end)
    if not clearOk then
        return false, "post-Morph RemoveCollectibleCycle failed: " .. tostring(clearError)
    end

    for index = 2, #fullCycle do
        local itemId = fullCycle[index]
        local addOk, added = pcall(function()
            return pickup:AddCollectibleCycle(itemId)
        end)
        if not addOk or added == false then
            return false, "AddCollectibleCycle failed at " .. tostring(index - 1) .. ": " .. tostring(added)
        end
    end

    local rebuilt, readError = _readCollectibleCycle(pickup)
    if not rebuilt or not rebuilt.supported then
        return false, readError or "rebuilt cycle cannot be read"
    end
    if pickup.Variant ~= PickupVariant.PICKUP_COLLECTIBLE
        or not _sequencesMatch(rebuilt.items, fullCycle) then
        return false, "rebuilt collectible cycle did not match the requested state"
    end

    return true
end

local function _clearPendingMarker(job)
    local pickup = job and job.pickup and job.pickup:ToPickup() or nil
    if not pickup then
        return
    end

    local data = pickup:GetData()
    if data and data[PENDING_UPGRADE_DATA_KEY] == job.token then
        data[PENDING_UPGRADE_DATA_KEY] = nil
    end
    if data and data[PICKUP_LOCK_DATA_KEY] == job.token then
        data[PICKUP_LOCK_DATA_KEY] = nil
    end
end

local _thawCycle -- defined with the cycle helpers below

local function _removeUpgradeJob(index, job, cancelAnimation, reason)
    job.status = cancelAnimation and "cancelled" or "complete"
    job.endReason = reason or job.status
    local live = _jobMatchesPickup(job, job.pickup)
    if cancelAnimation and live
        and ConchBlessing.template
        and type(ConchBlessing.template.cancelForPickup) == "function" then
        ConchBlessing.template.cancelForPickup(job and job.pickup or nil)
    end
    -- A cancelled frozen circle gets its queue back, unless the pedestal became
    -- something else: a reroll is a new pedestal with choices of its own.
    local keepRecord = false
    if cancelAnimation and not job.committed then
        local thawed = job.frozenTail ~= nil and job.endReason ~= "source-changed"
            and _thawCycle(job, job.pickup and job.pickup:ToPickup() or nil, live)
        -- A reference lost without proof leaves the pedestal unproven; its
        -- record finishes the upgrade when the room is entered again.
        keepRecord = job.endReason == "expired"
    end
    if not keepRecord then Pending.remove(job.recordId) end
    _clearPendingMarker(job)
    table.remove(ConchBlessing._upgradeJobs, index)
end

-- A room change or game exit ends the presentation, not the upgrade: the job's
-- record stays and the next visit (or Continue) finds the pedestal evolved.
local function _dropJobsAtBoundary(reason)
    for i = #ConchBlessing._upgradeJobs, 1, -1 do
        local job = ConchBlessing._upgradeJobs[i]
        job.status = "cancelled"
        job.endReason = reason
        _clearPendingMarker(job)
        table.remove(ConchBlessing._upgradeJobs, i)
    end
end

local function _enqueueUpgradeJob(entityPickup, upgradeData, savedFields, cyclePlan, preview)
    if not entityPickup or _isPickupPending(entityPickup) then
        return false
    end

    local itemData = upgradeData.itemData or {}
    local targetVariant = PickupVariant.PICKUP_COLLECTIBLE
    if itemData.type == "trinket" then
        targetVariant = PickupVariant.PICKUP_TRINKET
    end

    local job = {
        pickup = entityPickup,
        pos = Vector(entityPickup.Position.X, entityPickup.Position.Y),
        sourceVariant = entityPickup.Variant,
        sourceSubType = entityPickup.SubType,
        sourceInitSeed = entityPickup.InitSeed,
        upgradeId = upgradeData.upgradeId,
        itemKey = upgradeData.itemKey,
        itemData = itemData,
        saved = savedFields or {},
        phase = 0,
        counter = 0,
        beforeFrames = math.max(0, tonumber(itemData.beforeFrames) or 0),
        afterFrames = math.max(0, tonumber(itemData.afterFrames) or 0),
        targetVariant = targetVariant,
        cyclePlan = cyclePlan,
        preview = preview == true,
        templateState = {},
        token = {},
        status = "queued",
    }

    local data = entityPickup:GetData()
    _trackJobPickup(job, entityPickup)
    data[PENDING_UPGRADE_DATA_KEY] = job.token
    data[PICKUP_LOCK_DATA_KEY] = job.token
    table.insert(ConchBlessing._upgradeJobs, job)
    -- Relinquish the eligibility tint before either template snapshots color.
    local highlight = ConchBlessing.UpgradeHighlight
    if highlight and highlight.StopForPickup then highlight.StopForPickup(entityPickup) end
    return job
end

local function _sourceStillMatches(job, pickup)
    local basicIdentityMatches = pickup
        and pickup:Exists()
        and pickup.Variant == job.sourceVariant
        and pickup.InitSeed == job.sourceInitSeed
    if not basicIdentityMatches then
        return false
    end
    if not job.cyclePlan then
        return pickup.SubType == job.sourceSubType
    end

    -- A frozen circle shows only the evolving choice; anything another mod
    -- appends meanwhile is kept and goes back after the saved queue.
    local liveCycle = _readCollectibleCycle(pickup)
    return liveCycle ~= nil and liveCycle.supported and pickup.SubType == job.frozenShown
end

local function _cycleText(pickup)
    local cycle = _readCollectibleCycle(pickup)
    return cycle and cycle.supported and table.concat(cycle.items, ",") or tostring(pickup and pickup.SubType)
end

-- A native Morph reinitializes the pickup: its EntityPtr expires while the
-- entity lives on under the same pointer hash. A reroll, another mod or a
-- rotating pedestal turning its choices can morph a pickup in the middle of a
-- transaction. REPENTOGON's pickup Morph callbacks bracket that exact
-- operation: PRE proves the job's live identity before the reinitialization,
-- POST rebinds that very pickup. The source check then decides whether the job
-- goes on (the same circle, turned) or is cancelled (a reroll).
local nativeMorphs = {}

local function _onPrePickupMorph(_, pickup)
    if not pickup or #ConchBlessing._upgradeJobs == 0 then return end
    local hash = GetPtrHash(pickup)
    local jobs = {}
    for _, job in ipairs(ConchBlessing._upgradeJobs) do
        -- Only the live reference proves identity: an earlier lease on this
        -- address ends here. The transaction's own Morph rebinds itself in
        -- _morphUpgradePickup.
        if job.pickupHash == hash then job.nativeMorphLease = nil end
        if not job.morphing and _jobMatchesPickup(job, pickup) then jobs[#jobs + 1] = job end
    end
    for _, job in ipairs(jobs) do job.nativeMorphLease = true end
    local template = ConchBlessing.template
    local anims = #jobs > 0 and template and type(template.animationsForPickup) == "function"
        and template.animationsForPickup(pickup) or {}
    nativeMorphs[hash] = #jobs > 0 and { jobs = jobs, anims = anims } or nil
end

local function _onPostPickupMorph(_, pickup)
    local hash = pickup and GetPtrHash(pickup)
    local proven = hash and nativeMorphs[hash]
    if not proven then return end
    nativeMorphs[hash] = nil
    local template = ConchBlessing.template
    if template and type(template.rebindAnimations) == "function" then
        template.rebindAnimations(proven.anims, pickup)
    end
    for _, job in ipairs(proven.jobs) do
        job.nativeMorphLease = nil
        -- A room change may have ended the job while the Morph ran.
        if job.status ~= "queued" then goto nextJob end
        _trackJobPickup(job, pickup)
        if not job.committed then
            -- The reinitialization may replace GetData; keep the pending lock.
            local data = pickup:GetData()
            data[PENDING_UPGRADE_DATA_KEY] = job.token
            data[PICKUP_LOCK_DATA_KEY] = job.token
        end
        if job.onPickupReinitialized then
            local observed, observeError = pcall(job.onPickupReinitialized, pickup)
            if not observed then
                ConchBlessing.printError("[Upgrade] Pickup rebind observer failed: " .. tostring(observeError))
            end
        end
        ConchBlessing.printDebug("[Upgrade] Native Morph rebound " .. tostring(job.itemKey or job.upgradeId)
            .. " to its pickup; now " .. _cycleText(pickup))
        ::nextJob::
    end
end

local function _preventPendingUpgradePickup(_, pickup, collider)
    if not pickup or not collider or not collider:ToPlayer() then
        return
    end

    local data = pickup:GetData()
    if data and data[PICKUP_LOCK_DATA_KEY] ~= nil then
        return true
    end
end

local function _restorePickupFields(pickup, saved)
    local restoredWithMakeShopItem = false
    if saved.isShopItem and type(pickup.MakeShopItem) == "function" then
        restoredWithMakeShopItem = pcall(function()
            pickup:MakeShopItem(saved.shopId)
        end)
    end
    if not restoredWithMakeShopItem and saved.shopId ~= nil then
        pickup.ShopItemId = saved.shopId
    end
    if saved.price ~= nil then
        pickup.Price = saved.price
    end
    if saved.autoUpdatePrice ~= nil and pickup.AutoUpdatePrice ~= nil then
        pickup.AutoUpdatePrice = saved.autoUpdatePrice
    end

    local fields = {
        { "OptionsPickupIndex", "options" },
        { "Wait", "wait" },
        { "Timeout", "timeout" },
        { "Touched", "touched" },
        { "State", "state" },
    }

    for _, field in ipairs(fields) do
        local savedValue = saved[field[2]]
        if savedValue ~= nil then
            pickup[field[1]] = savedValue
        end
    end
end

local function _pickupIsShopItem(pickup)
    if not pickup or type(pickup.IsShopItem) ~= "function" then
        return false
    end
    local ok, isShopItem = pcall(function()
        return pickup:IsShopItem()
    end)
    return ok and isShopItem == true
end

local function _notifyCycleRewritten(pickup, replacements)
    local severedOath = ConchBlessing.severedoath
    if severedOath and type(severedOath.onCollectibleCycleRewritten) == "function" then
        local notifyOk, notifyError = pcall(severedOath.onCollectibleCycleRewritten, pickup, replacements)
        if not notifyOk then
            ConchBlessing.printError("[Upgrade] Collectible cycle owner notification failed: " .. tostring(notifyError))
        end
    end
end

local function _appendCycle(pickup, ids)
    for index, itemId in ipairs(ids or {}) do
        local ok, added = pcall(pickup.AddCollectibleCycle, pickup, itemId)
        if not ok or added == false then
            return false, "AddCollectibleCycle failed at " .. tostring(index) .. ": " .. tostring(added)
        end
    end
    return true
end

local function _near(position, x, y)
    local dx, dy = position.X - (tonumber(x) or 0), position.Y - (tonumber(y) or 0)
    return dx * dx + dy * dy <= PENDING_MATCH_DISTANCE * PENDING_MATCH_DISTANCE
end

-- A rotating pedestal stops on the evolving choice while its upgrade plays
-- (user request 2026-11-07). Its queue waits in the job and the room record;
-- with an empty queue the engine has nothing to turn to.
local function _freezeCycle(job, pickup)
    local snapshot, readError = _readCollectibleCycle(pickup)
    if not snapshot or not snapshot.supported then
        return false, readError or "collectible cycle unreadable"
    end
    local tail = _copySequence(snapshot.queue)
    local removed, removeError = pcall(pickup.RemoveCollectibleCycle, pickup)
    local after = _readCollectibleCycle(pickup)
    if removed and after and after.supported and #after.queue == 0 and pickup.SubType == snapshot.items[1] then
        job.frozenShown = snapshot.items[1]
        job.frozenTail = tail
        return true
    end
    -- Put back what the pedestal had if the queue went missing anyway.
    if after and after.supported and #after.queue == 0 then _appendCycle(pickup, tail) end
    return false, "the queue could not be held: " .. tostring(removeError)
end

-- The queue goes back only onto the very pedestal the job froze. Without the
-- live reference that needs the same native pointer, seed, place and choice.
_thawCycle = function(job, pickup, proven)
    if not job.frozenTail or job.committed or job.thawed then return false end
    if not (pickup and pickup:Exists()) then return false end
    -- A reroll rebinds the live pointer before the next update. An immediate
    -- cancellation must still reject the new choice at that address.
    if pickup.InitSeed ~= job.sourceInitSeed or pickup.Variant ~= job.sourceVariant
        or pickup.SubType ~= job.frozenShown then return false end
    if not proven and (GetPtrHash(pickup) ~= job.pickupHash
        or not _near(pickup.Position, job.pos.X, job.pos.Y)) then
        return false
    end
    local ok, appendError = _appendCycle(pickup, job.frozenTail)
    job.thawed = true
    if not ok then
        ConchBlessing.printError("[Upgrade] A held collectible cycle could not be put back: " .. tostring(appendError))
    end
    return ok
end

-- The evolved item takes the shown choice's place and the held queue follows
-- in its own order; what another mod appended meanwhile goes last.
local function _finishFrozenCycle(pickup, shown, tail, upgradeId, job)
    local live, liveError = _readCollectibleCycle(pickup)
    if not live or not live.supported or pickup.SubType ~= shown then
        return false, liveError or "the held choice changed before the change"
    end
    local source, target, dropped = { shown }, { upgradeId }, 0
    for _, list in ipairs({ tail or {}, live.queue }) do
        for _, itemId in ipairs(list) do
            if #target <= MAX_COLLECTIBLE_CYCLE_ITEMS then
                source[#source + 1] = itemId
                target[#target + 1] = itemId
            else
                dropped = dropped + 1
            end
        end
    end
    if dropped > 0 then
        ConchBlessing.printDebug("[Upgrade] " .. dropped .. " choices added while held did not fit the circle")
    end
    local rebuilt, rebuildError = _rebuildCollectibleCycle(pickup, target, job)
    if rebuilt then return true end
    local rolledBack, rollbackError = _rebuildCollectibleCycle(pickup, source, job)
    if not rolledBack then
        return false, tostring(rebuildError) .. "; rollback failed: " .. tostring(rollbackError)
    end
    return false, tostring(rebuildError) .. "; original cycle restored"
end

local function _commitCycleUpgrade(job, pickup)
    local upgradeData = job.cyclePlan.primaryUpgradeData
    local ok, finishError = _finishFrozenCycle(pickup, job.frozenShown, job.frozenTail, upgradeData.upgradeId, job)
    -- Changed or rolled back, the held queue is on the pedestal again.
    job.thawed = true
    if not ok then
        _restorePickupFields(pickup, job.saved)
        return false, finishError
    end
    _notifyCycleRewritten(pickup, job.cyclePlan.replacements)
    return true, upgradeData.itemData
end

local function _recordFor(job)
    local saved = {}
    for key, value in pairs(job.saved or {}) do
        if type(value) == "number" or type(value) == "boolean" then saved[key] = value end
    end
    return {
        seed = job.sourceInitSeed, x = job.pos.X, y = job.pos.Y,
        variant = job.sourceVariant, subtype = job.sourceSubType,
        targetVariant = job.targetVariant, upgradeId = job.upgradeId, itemKey = job.itemKey,
        saved = saved,
        shown = job.frozenShown,
        tail = job.frozenTail and _copySequence(job.frozenTail) or nil,
        circle = job.cyclePlan and _copySequence(job.cyclePlan.sourceCycle) or nil,
    }
end

-- Finish a recorded upgrade at once, with no presentation: the room was left
-- (or the game closed) before the change. Returns true, or false and why.
local function _completeRecord(record, pickup)
    if not Exclusions.matches(record.variant, record.subtype, record.itemKey, record.upgradeId) then
        -- The saved room may contain the frozen head only, or the full,
        -- possibly rotated circle. Never Morph a rejected result into either
        -- the head or a queued slot, and never append a second copy.
        if type(record.tail) == "table" and pickup.Variant == record.variant and pickup.SubType == record.shown then
            local live = _readCollectibleCycle(pickup)
            if live and live.supported and #live.queue == 0 then
                local restored, why = _appendCycle(pickup, record.tail)
                if not restored then ConchBlessing.printError("[Upgrade] Restoring a blocked cycle failed: " .. tostring(why)) end
            end
        end
        return false, "the saved evolution is no longer available"
    end
    local itemData = record.itemKey and ConchBlessing.ItemData and ConchBlessing.ItemData[record.itemKey]
    local isTrinket = record.targetVariant == PickupVariant.PICKUP_TRINKET
    local config = Isaac.GetItemConfig()
    local registered = config and (isTrinket and config:GetTrinket(record.upgradeId)
        or not isTrinket and config:GetCollectible(record.upgradeId))
    if type(itemData) ~= "table" or itemData.id ~= record.upgradeId or not registered then
        return false, "the evolved item is no longer registered"
    end
    if type(record.tail) == "table" then
        local live = _readCollectibleCycle(pickup)
        if not live or not live.supported then return false, "collectible cycle unreadable" end
        local ok, finishError
        if type(record.circle) == "table" and _cyclesMatch(record.circle, live.items) then
            -- The game saved the room before the queue was held: change the
            -- choice in place even if the original head is still showing.
            local target = _copySequence(live.items)
            target[_shownChoicePosition(record.circle, live.items)] = record.upgradeId
            ok, finishError = _rebuildCollectibleCycle(pickup, target, nil)
        elseif pickup.SubType == record.shown then
            ok, finishError = _finishFrozenCycle(pickup, record.shown, record.tail, record.upgradeId, nil)
        elseif pickup.SubType == record.upgradeId then
            return true, "already evolved"
        else
            return false, "the pedestal changed while nobody was there"
        end
        if not ok then return false, finishError end
        _notifyCycleRewritten(pickup, { [record.shown] = record.upgradeId })
    else
        local morphId = record.upgradeId
        if isTrinket and type(record.saved) == "table" and record.saved.wasGoldenTrinket then morphId = morphId + 32768 end
        if pickup.Variant == record.targetVariant and pickup.SubType == morphId then return true, "already evolved" end
        if pickup.Variant ~= record.variant or pickup.SubType ~= record.subtype then
            return false, "the pedestal changed while nobody was there"
        end
        local morphOk, morphError = _morphUpgradePickup(nil, pickup, record.targetVariant, morphId)
        if not morphOk or pickup.Variant ~= record.targetVariant or pickup.SubType ~= morphId then
            return false, "Morph failed: " .. tostring(morphError)
        end
    end
    _restorePickupFields(pickup, record.saved or {})
    local showItemText = ConchBlessing.EID and ConchBlessing.EID.showItemText or nil
    if type(showItemText) == "function" then showItemText(itemData) end
    _callConfiguredHook(itemData.onAfterChange or itemData.onUpgrade,
        tostring(record.itemKey) .. ".onAfterChange", pickup.Position, pickup, itemData)
    return true
end

-- Records of the room just entered: each finds its pedestal by seed and place.
local function _completeRoomRecords(reason)
    local records = Pending.records(false)
    if not records or next(records) == nil then return 0 end
    local pickups = {}
    for _, entity in ipairs(Isaac.GetRoomEntities()) do
        if entity.Type == EntityType.ENTITY_PICKUP
            and (entity.Variant == PickupVariant.PICKUP_COLLECTIBLE or entity.Variant == PickupVariant.PICKUP_TRINKET) then
            local pickup = entity:ToPickup()
            if pickup and pickup:Exists() then pickups[#pickups + 1] = pickup end
        end
    end
    local ids = {}
    for id in pairs(records) do ids[#ids + 1] = id end
    table.sort(ids)
    local finished = 0
    for _, id in ipairs(ids) do
        local record = records[id]
        local match, count = nil, 0
        for _, pickup in ipairs(pickups) do
            if type(record) == "table" and pickup.InitSeed == record.seed and _near(pickup.Position, record.x, record.y) then
                match, count = pickup, count + 1
            end
        end
        local ok, detail = false, count == 0 and "the pedestal is gone" or "several pedestals match"
        if count == 1 then
            local called, result, why = pcall(_completeRecord, record, match)
            ok, detail = called and result == true, called and why or result
            if not called then ConchBlessing.printError("[Upgrade] Finishing a recorded upgrade failed: " .. tostring(result)) end
        end
        if ok then finished = finished + 1 end
        ConchBlessing.printDebug("[Upgrade] %s: recorded upgrade %s of %s %s (%s)", tostring(reason),
            tostring(id), tostring(type(record) == "table" and record.itemKey), ok and "finished" or "dropped",
            tostring(detail))
        records[id] = nil
    end
    Pending.flush()
    return finished
end

local function _processUpgradeJobs()
    if Game():IsPaused() then return end
    -- A Morph cancelled by another mod never reaches POST; its proof ends here.
    if next(nativeMorphs) ~= nil then nativeMorphs = {} end
    for _, job in ipairs(ConchBlessing._upgradeJobs) do job.nativeMorphLease = nil end
    if #ConchBlessing._upgradeJobs == 0 then
        return
    end

    for i = #ConchBlessing._upgradeJobs, 1, -1 do
        local job = ConchBlessing._upgradeJobs[i]
        local pickup = job.pickup and job.pickup:ToPickup() or nil
        if not pickup or not _jobMatchesPickup(job, pickup) then
            ConchBlessing.printDebug("[Upgrade] Pickup reference expired; dropping " .. tostring(job.itemKey or job.upgradeId)
                .. " (exists=" .. tostring(pickup ~= nil and pickup:Exists()) .. ")")
            _removeUpgradeJob(i, job, true, "expired")
            goto continue
        end
        if (job.phase == 0 or job.phase == 1) and not _sourceStillMatches(job, pickup) then
            ConchBlessing.printDebug("[Upgrade] Source pickup changed; cancelling " .. tostring(job.itemKey or job.upgradeId)
                .. " (source " .. table.concat(job.cyclePlan and job.cyclePlan.sourceCycle or { job.sourceSubType }, ",")
                .. ", now " .. _cycleText(pickup) .. ")")
            _removeUpgradeJob(i, job, true, "source-changed")
            goto continue
        end

        local advanced = true
        while advanced do
            advanced = false

            if job.phase == 0 then
                _spawnEffects(job.itemData.upgradeEffectsBefore, job.pos)

                job.template = _getUpgradeTemplate(job.itemData.flag, job.itemKey)
                local templateDelay = 0
                if job.template then
                    templateDelay = _callUpgradeFunction(
                        "template." .. job.itemData.flag .. ".onBeforeChange",
                        job.template.onBeforeChange,
                        job.pos,
                        pickup,
                        job.templateState
                    )
                end

                local hookDelay = _callConfiguredHook(
                    job.itemData.onBeforeChange,
                    tostring(job.itemKey or job.upgradeId) .. ".onBeforeChange",
                    job.pos,
                    pickup,
                    job.itemData
                )

                job.counter = math.max(job.beforeFrames, templateDelay, hookDelay)
                job.phase = 1
                advanced = (job.counter <= 0)

            elseif job.phase == 1 then
                job.counter = job.counter - 1
                if job.counter <= 0 then
                    if not Exclusions.matches(job.sourceVariant, job.sourceSubType, job.itemKey, job.upgradeId) then
                        _removeUpgradeJob(i, job, true, "excluded")
                        goto continue
                    end
                    if not _sourceStillMatches(job, pickup) then
                        ConchBlessing.printDebug("[Upgrade] Source pickup changed before morph; cancelling " .. tostring(job.itemKey or job.upgradeId))
                        _removeUpgradeJob(i, job, true, "source-changed")
                        goto continue
                    end

                    if ConchBlessing.template and type(ConchBlessing.template.cancelForPickup) == "function" then
                        -- Retire the before phase only; this commit continues the same scene.
                        ConchBlessing.template.cancelForPickup(pickup, true)
                    end

                    local titleItemData = job.itemData
                    if job.cyclePlan then
                        local cycleOk, cycleResult = _commitCycleUpgrade(job, pickup)
                        if not cycleOk then
                            ConchBlessing.printError(
                                "[Upgrade] Collectible cycle conversion failed for "
                                    .. tostring(job.itemKey or job.upgradeId)
                                    .. ": "
                                    .. tostring(cycleResult)
                            )
                            _removeUpgradeJob(i, job, true, "cycle-failed")
                            goto continue
                        end
                        titleItemData = cycleResult or titleItemData
                    else
                        local variantToUse = job.targetVariant
                        local morphId = job.upgradeId
                        if variantToUse == PickupVariant.PICKUP_TRINKET and job.saved.wasGoldenTrinket then
                            morphId = morphId + 32768
                        end

                        ConchBlessing.printDebug("[Upgrade] Morphing pickup to variant=" .. tostring(variantToUse) .. ", id=" .. tostring(morphId))
                        local morphOk, morphError = _morphUpgradePickup(job, pickup, variantToUse, morphId)
                        if not morphOk then
                            ConchBlessing.printError("[Upgrade] Morph failed for " .. tostring(job.itemKey or job.upgradeId) .. ": " .. tostring(morphError))
                            _removeUpgradeJob(i, job, true)
                            goto continue
                        end
                        if pickup.Variant ~= variantToUse or pickup.SubType ~= morphId then
                            ConchBlessing.printError("[Upgrade] Morph result mismatch for " .. tostring(job.itemKey or job.upgradeId))
                            _removeUpgradeJob(i, job, true)
                            goto continue
                        end
                    end

                    _restorePickupFields(pickup, job.saved)
                    job.committed = true
                    Pending.remove(job.recordId)
                    job.recordId = nil
                    _clearPendingMarker(job)

                    -- A pedestal morph is not an acquisition, so the engine
                    -- does not announce the new subtype. Add the localized
                    -- target title only after the conversion has committed;
                    -- it can then stack with Magic Conch's result streak.
                    local showItemText = ConchBlessing.EID and ConchBlessing.EID.showItemText or nil
                    if type(showItemText) == "function" then
                        showItemText(titleItemData)
                    end

                    _spawnEffects(job.itemData.upgradeEffectsAfter or job.itemData.upgradeEffects, job.pos)

                    local templateDelay = 0
                    if job.template then
                        templateDelay = _callUpgradeFunction(
                            "template." .. job.itemData.flag .. ".onAfterChange",
                            job.template.onAfterChange,
                            job.pos,
                            pickup,
                            job.templateState
                        )
                    end

                    local hookDelay = _callConfiguredHook(
                        job.itemData.onAfterChange or job.itemData.onUpgrade,
                        tostring(job.itemKey or job.upgradeId) .. ".onAfterChange",
                        job.pos,
                        pickup,
                        job.itemData
                    )

                    job.counter = math.max(job.afterFrames, templateDelay, hookDelay)
                    job.phase = 3
                    advanced = (job.counter <= 0)
                end

            elseif job.phase == 3 then
                job.counter = job.counter - 1
                if job.counter <= 0 then
                    _removeUpgradeJob(i, job, false)
                end
            end
        end

        ::continue::
    end
end

-- Check if ModCallbacks is defined
if not ModCallbacks then
    ConchBlessing.printError("ModCallbacks is not defined!")
    return
end

-- Define item conversion map (generated from ItemData)
ConchBlessing.ItemMaps = {}
ConchBlessing._itemMapsReady = false

local function _getConfiguredItem(itemConfig, itemId, isTrinket)
    if isTrinket then
        return itemConfig:GetTrinket(itemId)
    end
    return itemConfig:GetCollectible(itemId)
end

-- Automatically generate conversion map based on ItemData
local function generateItemMaps()
    ConchBlessing.printDebug("Generating conversion map based on ItemData...")
    
    if not ConchBlessing.ItemData or not ConchBlessing.ItemDataReady then
        ConchBlessing.printDebug("ConchBlessing.ItemData not ready yet (ItemData: " .. tostring(ConchBlessing.ItemData ~= nil) .. ", ItemDataReady: " .. tostring(ConchBlessing.ItemDataReady) .. "), skipping conversion map generation")
        return false
    end

    local itemConfig = Isaac.GetItemConfig()
    if not itemConfig then
        ConchBlessing.printError("[Upgrade] ItemConfig is unavailable; conversion map was not built")
        ConchBlessing.ItemMaps = {}
        ConchBlessing._itemMapsReady = false
        return false
    end

    local newMaps = {}
    local invalidSlots = {}
    local hasErrors = false

    local function addMapping(itemKey, itemData)
        if itemData.origin ~= nil or itemData.flag ~= nil then
            if itemData.origin == nil or not VALID_UPGRADE_FLAGS[itemData.flag] then
                ConchBlessing.printError("[Upgrade] Invalid origin/flag declaration for " .. tostring(itemKey))
                return false
            end

            local originId, originIsTrinket = _resolveOriginAny(itemData.origin, itemData.type)
            if type(originId) ~= "number" or originId <= 0 or originIsTrinket == nil then
                ConchBlessing.printError("[Upgrade] Unresolved origin for " .. tostring(itemKey) .. ": " .. tostring(itemData.origin))
                return false
            end

            if not _getConfiguredItem(itemConfig, originId, originIsTrinket) then
                ConchBlessing.printError("[Upgrade] Origin ItemConfig entry is missing for " .. tostring(itemKey) .. ": " .. tostring(originId))
                return false
            end

            local targetIsTrinket = itemData.type == "trinket"
            if itemData.type ~= "active"
                and itemData.type ~= "passive"
                and itemData.type ~= "familiar"
                and not targetIsTrinket then
                ConchBlessing.printError("[Upgrade] Unsupported target item type for " .. tostring(itemKey) .. ": " .. tostring(itemData.type))
                return false
            end

            if type(itemData.id) ~= "number" or itemData.id <= 0
                or not _getConfiguredItem(itemConfig, itemData.id, targetIsTrinket) then
                ConchBlessing.printError("[Upgrade] Target ItemConfig entry is missing for " .. tostring(itemKey) .. ": " .. tostring(itemData.id))
                return false
            end

            if not _getUpgradeTemplate(itemData.flag) then
                return false
            end

            local originKeyPrefix = (originIsTrinket == true) and "T:" or "C:"
            local originKey = originKeyPrefix .. tostring(originId)
            local slotKey = originKey .. ":" .. itemData.flag
            if not newMaps[originKey] then
                newMaps[originKey] = {}
            end

            if invalidSlots[slotKey] or newMaps[originKey][itemData.flag] then
                local previous = newMaps[originKey][itemData.flag]
                ConchBlessing.printError(
                    "[Upgrade] Duplicate origin/flag mapping: "
                        .. slotKey
                        .. " ("
                        .. tostring(previous and previous.itemKey or "duplicate")
                        .. ", "
                        .. tostring(itemKey)
                        .. ")"
                )
                newMaps[originKey][itemData.flag] = nil
                invalidSlots[slotKey] = true
                return false
            end

            newMaps[originKey][itemData.flag] = {
                upgradeId = itemData.id,
                flag = itemData.flag,
                itemKey = itemKey,
                itemData = itemData,
            }

            ConchBlessing.printDebug("  Added to conversion map: " .. originKey .. "[" .. itemData.flag .. "] -> " .. tostring(itemData.id))
        end

        return true
    end

    for itemKey, itemData in pairs(ConchBlessing.ItemData) do
        if not addMapping(itemKey, itemData) then
            hasErrors = true
        end
    end

    if hasErrors then
        ConchBlessing.ItemMaps = {}
        ConchBlessing._itemMapsReady = false
        ConchBlessing.printError("[Upgrade] Conversion map validation failed; transformations remain disabled")
        return false
    end

    ConchBlessing.ItemMaps = newMaps
    ConchBlessing._itemMapsReady = true
    ConchBlessing.printDebug("Conversion map created! Total " .. ConchBlessing.tableLength(newMaps) .. " origin mappings created.")
    return true
end

-- Table length helper function
ConchBlessing.tableLength = function(t)
    local count = 0
    for _ in pairs(t) do count = count + 1 end
    return count
end

-- Check if Delete Mode is enabled in Magic Conch
local function isDeleteModeEnabled()
    -- Check via API Config
    if MagicConch and MagicConch.API and MagicConch.API.Config then
        return MagicConch.API.Config.deleteMode == true
    end
    -- Check via direct Config
    if MagicConch and MagicConch.Config then
        return MagicConch.Config.deleteMode == true
    end
    return false
end

-- Delete a pickup item with effect
local function deletePickupWithEffect(entity)
    local sfxManager = SFXManager()
    sfxManager:Play(SoundEffect.SOUND_THUMBS_DOWN, require("scripts.lib.sound_volume").volume(0.7))
    
    -- Spawn poof effect at item position
    Isaac.Spawn(EntityType.ENTITY_EFFECT, EffectVariant.POOF01, 0, entity.Position, Vector.Zero, nil)
    
    -- Remove the entity
    entity:Remove()
    ConchBlessing.printDebug("Delete Mode: Item removed at position " .. tostring(entity.Position.X) .. ", " .. tostring(entity.Position.Y))
end

-- The Conch Debris a failed evolution leaves behind (scripts/items/trinkets/conch_debris.lua).
local function isConchDebris(entity)
    local debris = ConchBlessing.conchdebris
    return entity.Variant == PickupVariant.PICKUP_TRINKET and debris ~= nil
        and type(debris.isDebris) == "function" and debris.isDebris(entity.SubType)
end

-- Magic Conch result handling function
local function queueResult(result, explicitPickups)
    if type(result) ~= "table" or not VALID_UPGRADE_FLAGS[result.type] then
        ConchBlessing.printError("[Upgrade] Ignoring invalid Magic Conch result")
        return
    end

    if not ConchBlessing._itemMapsReady and not generateItemMaps() then
        ConchBlessing.printError("[Upgrade] Ignoring Magic Conch result because the conversion map is unavailable")
        return
    end

    local resultType = result.type
    ConchBlessing.printDebug("Magic Conch result received: " .. tostring(result.text) .. " (type: " .. resultType .. ")")

    -- Check all entities in the current room (field items)
    local entities = explicitPickups or Isaac.GetRoomEntities()
    local queuedJobs = {}
    local transformed = false
    local upgradeCount = 0
    local deleteCount = 0
    
    -- Check if Delete Mode is enabled
    local deleteModeActive = not explicitPickups and isDeleteModeEnabled()
    ConchBlessing.printDebug("Delete Mode active: " .. tostring(deleteModeActive))
    
    ConchBlessing.printDebug("Number of entities in room: " .. tostring(#entities))
    
    -- Collect items for upgrade and delete
    local upgradeableItems = {}
    local deleteableItems = {}
    local failedItems = {}
    -- Whether the room holds any evolvable item (one this answer evolves, one
    -- it fails, or one still in an earlier answer's upgrade), and whether one is
    -- evolving (this answer's or an earlier one's): Delete Mode's rule for the
    -- items that cannot evolve depends on both (see below).
    local evolvablePresent = false
    local evolving = false
    local viewer = ConchBlessing.morphViewer
    local function ownedByViewer(entity)
        return viewer ~= nil and type(viewer.ownsPickup) == "function" and viewer.ownsPickup(entity) == true
    end
    
    for _, entity in ipairs(entities) do
        -- check if it's a pickup (collectible or trinket)
        local itemPickup = entity.Type == EntityType.ENTITY_PICKUP
            and (entity.Variant == PickupVariant.PICKUP_COLLECTIBLE or entity.Variant == PickupVariant.PICKUP_TRINKET)
            -- The room-wide result owns gameplay pickups only. A preview may
            -- enter this same pipeline only through its explicit target list,
            -- including before queueing and after its pending lock is released.
            and (explicitPickups or not ownedByViewer(entity))
        -- A pedestal whose item was taken stays in the room showing item 0.
        local emptied = itemPickup and entity.Variant == PickupVariant.PICKUP_COLLECTIBLE and entity.SubType == 0
        if itemPickup and _isPickupPending(entity:ToPickup()) then
            evolvablePresent, evolving = true, true
        elseif itemPickup and not emptied then
            local pickup = entity:ToPickup()
            local cycleHandled = false
            if pickup and entity.Variant == PickupVariant.PICKUP_COLLECTIBLE then
                local cyclePlan, cycleError = _buildCollectibleCyclePlan(pickup, resultType)
                if cycleError then
                    ConchBlessing.printError(
                        "[Upgrade] Skipping an incompatible collectible cycle: " .. tostring(cycleError)
                    )
                    cycleHandled = true
                elseif cyclePlan then
                    evolvablePresent = true
                    table.insert(upgradeableItems, {
                        entity = entity,
                        upgradeData = cyclePlan.primaryUpgradeData,
                        wasGoldenTrinket = false,
                        isTrinketPickup = false,
                        cyclePlan = cyclePlan,
                    })
                    cycleHandled = true
                    ConchBlessing.printDebug(
                        "[Upgrade] Queued rotating collectible pedestal with "
                            .. tostring(#cyclePlan.sourceCycle)
                            .. " choices"
                    )
                end
            end

            if not cycleHandled then
                local rawId = entity.SubType
                local isTrinketPickup = (entity.Variant == PickupVariant.PICKUP_TRINKET)
                local baseId = rawId
                local wasGoldenTrinket = false
                if isTrinketPickup and rawId >= 32768 then
                    baseId = rawId - 32768
                    wasGoldenTrinket = true
                end
                local variantName = isTrinketPickup and "TRINKET" or "COLLECTIBLE"
                ConchBlessing.printDebug("Field item found: variant=" .. variantName .. ", id=" .. tostring(rawId) .. ", baseId=" .. tostring(baseId))

                -- find item in conversion map by type + id (trinket/collectible 구분)
                local originKey = (isTrinketPickup and "T:" or "C:") .. tostring(baseId)
                local originMappings = Exclusions.maps()[originKey]

                if originMappings then
                    -- This item HAS evolution possibilities
                    evolvablePresent = true
                    ConchBlessing.printDebug("Convertible item found: originKey=" .. originKey)

                    local availableFlags = {}
                    for flag, _ in pairs(originMappings) do
                        table.insert(availableFlags, flag)
                    end
                    ConchBlessing.printDebug("  Available flags: " .. table.concat(availableFlags, ", "))
                    ConchBlessing.printDebug("  Current result type: " .. resultType)

                    local upgradeData = originMappings[resultType]
                    if upgradeData then
                        -- Flag matches - perform upgrade
                        ConchBlessing.printDebug("Flag matches! Item conversion: id=" .. tostring(baseId) .. " -> " .. tostring(upgradeData.upgradeId))
                        ConchBlessing.printDebug("  Flag type: " .. upgradeData.flag .. ", Result type: " .. resultType)

                        -- Queue upgrade info
                        table.insert(upgradeableItems, {
                            entity = entity,
                            upgradeData = upgradeData,
                            wasGoldenTrinket = wasGoldenTrinket,
                            isTrinketPickup = isTrinketPickup,
                        })
                    else
                        -- Flag does NOT match: a failed evolution. In Delete Mode the
                        -- item is deleted and a Conch Debris lies where it stood.
                        ConchBlessing.printDebug("Flag does not match. No conversion.")
                        if deleteModeActive then
                            ConchBlessing.printDebug("Delete Mode: Item has evolution but result type doesn't match any flag. Marking for deletion.")
                            table.insert(failedItems, entity)
                        end
                    end
                else
                    -- This item has NO evolution possibilities in ConchBlessing:
                    -- a candidate for Delete Mode, decided once the room is
                    -- known (the debris failed evolutions leave is never deleted).
                    if deleteModeActive and not isConchDebris(entity) then
                        table.insert(deleteableItems, entity)
                    end
                end
            end
        end
    end
    
    -- 수집된 모든 아이템을 한꺼번에 업그레이드
    if #upgradeableItems > 0 then
        ConchBlessing.printDebug("Found " .. #upgradeableItems .. " upgradeable items. Processing all upgrades...")
        
        for _, itemInfo in ipairs(upgradeableItems) do
            local entity = itemInfo.entity
            local upgradeData = itemInfo.upgradeData

            -- Save original item properties (including pedestal)
            local pickup = entity:ToPickup()

            if pickup then
                local queued = _enqueueUpgradeJob(pickup, upgradeData, {
                    autoUpdatePrice = pickup.AutoUpdatePrice,
                    isShopItem = _pickupIsShopItem(pickup),
                    price = pickup.Price,
                    options = pickup.OptionsPickupIndex,
                    wait = pickup.Wait,
                    timeout = pickup.Timeout,
                    touched = pickup.Touched,
                    shopId = pickup.ShopItemId,
                    state = pickup.State,
                    wasGoldenTrinket = itemInfo.wasGoldenTrinket,
                }, itemInfo.cyclePlan, ownedByViewer(entity))

                if queued and itemInfo.cyclePlan then
                    local held, holdError = _freezeCycle(queued, pickup)
                    if not held then
                        ConchBlessing.printError("[Upgrade] A rotating pedestal could not be held for its upgrade: "
                            .. tostring(holdError))
                        for index, job in ipairs(ConchBlessing._upgradeJobs) do
                            if job == queued then _removeUpgradeJob(index, job, true, "hold-failed") break end
                        end
                        queued = nil
                    end
                end
                -- A preview fixture is removed with the viewer; only a gameplay
                -- pedestal keeps its answer through a room change or exit.
                if queued and not queued.preview then queued.recordId = Pending.add(_recordFor(queued)) end

                if queued then
                    queuedJobs[#queuedJobs + 1] = queued
                    SFXManager():Play(SoundEffect.SOUND_POWERUP_SPEWER, require("scripts.lib.sound_volume").volume(0.5))
                    ConchBlessing.printDebug("Item conversion in progress for item " .. tostring(entity.SubType))

                    upgradeCount = upgradeCount + 1
                    transformed = true

                    ConchBlessing.printDebug("Item conversion queued for item " .. tostring(entity.SubType))
                end
            else
                ConchBlessing.printError("[Upgrade] Queued entity is no longer a pickup")
            end
        end
        
        ConchBlessing.printDebug("Total " .. upgradeCount .. " items queued for upgrade!")
    end
    
    -- Delete Mode and the items that cannot evolve (user rules 2026-11-21): in a
    -- room without an evolvable item they are deleted on a negative answer, as
    -- Delete Mode always did. In a room with one, the evolvable items this
    -- answer fails are deleted (each leaving a debris), and the items that
    -- cannot evolve stay while anything evolves (this answer or an earlier one
    -- still playing) and are deleted with them when every evolution failed,
    -- whatever the answer.
    if upgradeCount > 0 then evolving = true end
    local deletePlain
    if evolvablePresent then
        deletePlain = #failedItems > 0 and not evolving
    else
        deletePlain = resultType == "negative"
    end
    if #deleteableItems > 0 and not deletePlain then
        ConchBlessing.printDebug("Delete Mode: %d items that cannot evolve stay (evolvable %s, evolving %s, failed %d)",
            #deleteableItems, tostring(evolvablePresent), tostring(evolving), #failedItems)
        deleteableItems = {}
    end

    -- Process deleteable items (Delete Mode)
    if #deleteableItems > 0 then
        ConchBlessing.printDebug("Delete Mode: Processing " .. #deleteableItems .. " items for deletion...")
        for _, entity in ipairs(deleteableItems) do
            deletePickupWithEffect(entity)
            deleteCount = deleteCount + 1
        end
        ConchBlessing.printDebug("Delete Mode: Total " .. deleteCount .. " items deleted!")
    end

    -- Failed evolutions (Delete Mode): each is deleted and leaves one Conch
    -- Debris on its spot, free whatever the item cost.
    for _, entity in ipairs(failedItems) do
        local position, seed = Vector(entity.Position.X, entity.Position.Y), entity.InitSeed
        deletePickupWithEffect(entity)
        deleteCount = deleteCount + 1
        local debris = ConchBlessing.conchdebris
        if debris and type(debris.dropAt) == "function" then
            local ok, err = pcall(debris.dropAt, position, seed)
            if not ok then ConchBlessing.printError("[Upgrade] Conch Debris drop failed: " .. tostring(err)) end
        end
    end

    if not transformed and deleteCount == 0 then
        ConchBlessing.printDebug("No convertible field item found or conditions not met.")
    end
    return queuedJobs
end

-- Other parts of the mod hear the same answer here, by name, so the provider
-- keeps one registration for the whole mod (축 listens for praise).
ConchBlessing.conchResultListeners = ConchBlessing.conchResultListeners or {}

local function handleMagicConchResult(result)
    queueResult(result)
    for name, listener in pairs(ConchBlessing.conchResultListeners) do
        local ok, err = pcall(listener, result)
        if not ok then ConchBlessing.printError("Magic Conch listener " .. tostring(name) .. " failed: " .. tostring(err)) end
    end
end

-- Targeted entry into the same validated transaction used by Magic Conch.
-- It never scans or deletes unrelated room pickups; callers own their fixture.
ConchBlessing.upgrade = {}
function ConchBlessing.upgrade.isAnimatingPickup(pickup)
    if not pickup or not pickup:Exists() then return false end
    if _isPickupPending(pickup) then return true end
    -- Include the committed after-phase: its acquisition lock is already
    -- released, and native Morph may have replaced GetData entirely.
    for _, job in ipairs(ConchBlessing._upgradeJobs) do
        if _jobMatchesPickup(job, pickup) then return true end
    end
    local template = ConchBlessing.template
    return template and template.isAnimatingPickup(pickup) or false
end

-- True while an upgrade holds this rotating pedestal on its evolving choice.
-- Code that adds choices waits: the queue is not on the pedestal meanwhile.
function ConchBlessing.upgrade.isCycleFrozen(pickup)
    if not pickup or not pickup:Exists() then return false end
    for _, job in ipairs(ConchBlessing._upgradeJobs) do
        if job.frozenTail and not job.committed and not job.thawed and _jobMatchesPickup(job, pickup) then
            return true
        end
    end
    return false
end

function ConchBlessing.upgrade.queuePickup(pickup, itemKey, visualOwner)
    local item = ConchBlessing.ItemData[itemKey]
    if not item or not pickup or not pickup:Exists() then return nil, "missing item or pickup" end
    if not ConchBlessing._itemMapsReady and not generateItemMaps() then return nil, "conversion map unavailable" end
    local isTrinket = pickup.Variant == PickupVariant.PICKUP_TRINKET
    local id = isTrinket and pickup.SubType % 32768 or pickup.SubType
    local mappings = Exclusions.maps()[(isTrinket and "T:" or "C:") .. tostring(id)]
    local mapping = mappings and mappings[item.flag]
    if not mapping or mapping.itemKey ~= itemKey then return nil, "source does not map to " .. tostring(itemKey) end
    local jobs = queueResult({ type = item.flag }, { pickup })
    local job = jobs and jobs[1]
    if not job then return nil, "pickup is already pending or incompatible" end
    job.templateState.visualOwner = visualOwner
    return job
end

-- Test hook: the room-wide result path limited to the given pickups.
ConchBlessing.upgrade._test = { queueResult = queueResult, records = function() return Pending.records(false) end,
    completeRoomRecords = function(reason) return _completeRoomRecords(reason or "test") end }

function ConchBlessing.upgrade.cancel(job)
    if not job then return end
    for i = #ConchBlessing._upgradeJobs, 1, -1 do
        if ConchBlessing._upgradeJobs[i] == job then
            _removeUpgradeJob(i, job, true)
            return
        end
    end
    -- The transaction may have completed one tick ahead of its final drawing.
    ConchBlessing.template.cancelForPickup(job.pickup)
end

-- Register Magic Conch API
local MAGIC_CONCH_CALLBACK_NAME = "Conch's Blessing"
local apiCheckTimer = 0
local maxRetries = 60
local retryCount = 0
local retryExhausted = false

ConchBlessing.magicConchApiRegistered = false

-- Check if Magic Conch API is ready
local function isMagicConchAPIReady()
    if not MagicConch
        or type(MagicConch.API) ~= "table"
        or type(MagicConch.API.RegisterCallback) ~= "function"
        or type(MagicConch.API.IsReady) ~= "function" then
        return false
    end

    local ok, ready = pcall(MagicConch.API.IsReady)
    return ok and ready == true
end

local function registerMagicConchAPI()
    if not ConchBlessing._itemMapsReady or not isMagicConchAPIReady() then
        return false
    end

    ConchBlessing.printDebug("Registering Magic Conch API callbacks...")
    local callOk, registered = pcall(
        MagicConch.API.RegisterCallback,
        handleMagicConchResult,
        MAGIC_CONCH_CALLBACK_NAME
    )
    local success = callOk and registered == true

    if success then
        ConchBlessing.magicConchApiRegistered = true
        retryExhausted = false
        ConchBlessing.printDebug("Magic Conch API callback registration successful!")
    else
        ConchBlessing.magicConchApiRegistered = false
        ConchBlessing.printError("Magic Conch API callback registration failed: " .. tostring(registered))
    end

    return success
end

local function unregisterMagicConchAPI()
    local api = MagicConch and MagicConch.API or nil
    if type(api) ~= "table" or type(api.UnregisterCallback) ~= "function" then
        ConchBlessing.magicConchApiRegistered = false
        return false
    end

    local callOk, unregistered = pcall(api.UnregisterCallback, MAGIC_CONCH_CALLBACK_NAME)
    ConchBlessing.magicConchApiRegistered = false
    if not callOk then
        ConchBlessing.printError("[Upgrade] Magic Conch callback cleanup failed: " .. tostring(unregistered))
        return false
    end

    return unregistered == true
end

local function resetRegistrationAttempts()
    apiCheckTimer = 0
    retryCount = 0
    retryExhausted = false
end

-- Records are run state: read only once this run's game start has been seen
-- (a Continue can enter its room before SaveManager holds this run's save).
local lifecycleOpen = false

-- Public integration API. Providers own independent snapshots of target IDs.
-- Changing a list never undoes a committed transformation.
function ConchBlessing.upgrade.setExclusions(owner, ids)
    local ok, changed = Exclusions.replace(owner, ids)
    if not ok or not changed then return ok, changed end
    if ConchBlessing._itemMapsReady then
        for i = #ConchBlessing._upgradeJobs, 1, -1 do
            local job = ConchBlessing._upgradeJobs[i]
            if not job.committed and not job.morphing
                and not Exclusions.matches(job.sourceVariant, job.sourceSubType, job.itemKey, job.upgradeId) then
                _removeUpgradeJob(i, job, true, "excluded")
            end
        end
    end
    ConchBlessing._conchDescCache = {}
    if EID and type(EID.ResetDescCache) == "function" then EID:ResetDescCache() end
    local highlight = ConchBlessing.UpgradeHighlight
    if highlight and highlight.refresh and (lifecycleOpen or _saveManager()) then highlight.refresh() end
    return true, true
end

function ConchBlessing.upgrade.clearExclusions(owner)
    return ConchBlessing.upgrade.setExclusions(owner, nil)
end

ConchBlessing.upgrade.isExcluded = Exclusions.isExcluded

-- A reload drops this module's jobs: finish every gameplay upgrade at once so
-- no pedestal is left held, and put a preview's queue back.
local function finishJobsNow(reason)
    for i = #ConchBlessing._upgradeJobs, 1, -1 do
        local job = ConchBlessing._upgradeJobs[i]
        local pickup = job.pickup and job.pickup:ToPickup() or nil
        if not job.committed and not job.preview and job.recordId and _jobMatchesPickup(job, pickup) then
            local template = ConchBlessing.template
            if template and type(template.cancelForPickup) == "function" then template.cancelForPickup(pickup) end
            local called, finished, detail = pcall(_completeRecord, _recordFor(job), pickup)
            if not called then ConchBlessing.printError("[Upgrade] Finishing an upgrade at unload failed: " .. tostring(finished)) end
            if called and finished == true then job.committed = true end
            -- A rebuild that ran (or rolled back) already put the queue back.
            local live = _readCollectibleCycle(pickup)
            if job.frozenTail and not (live and live.supported and #live.queue == 0 and pickup.SubType == job.frozenShown) then
                job.thawed = true
            end
            ConchBlessing.printDebug("[Upgrade] " .. tostring(reason) .. ": " .. tostring(job.itemKey)
                .. (job.committed and " finished at once" or " left as it was (" .. tostring(detail or finished) .. ")"))
        end
        _removeUpgradeJob(i, job, true, reason)
    end
end

-- API Registration Callback
local function apiRegistrationCallback()
    if ConchBlessing.magicConchApiRegistered or retryExhausted then
        return
    end

    apiCheckTimer = apiCheckTimer + 1
    if apiCheckTimer < 10 then
        return
    end

    apiCheckTimer = 0
    retryCount = retryCount + 1
    ConchBlessing.printDebug("Checking Magic Conch API readiness (attempt " .. retryCount .. "/" .. maxRetries .. ")")

    if not ConchBlessing._itemMapsReady and not generateItemMaps() then
        unregisterMagicConchAPI()
    end
    if ConchBlessing._itemMapsReady and isMagicConchAPIReady() then
        registerMagicConchAPI()
    end

    if not ConchBlessing.magicConchApiRegistered and retryCount >= maxRetries then
        retryExhausted = true
        ConchBlessing.printError("[Upgrade] Magic Conch API registration retries exhausted; will retry on the next game or floor")
    end
end

local awaitingStart = false
local function finishGameStart()
    if not awaitingStart then return end
    awaitingStart = false
    lifecycleOpen = true
    _completeRoomRecords("continue")
end

local priorityStart = type(ConchBlessing.AddPriorityCallback) == "function"
local function onGameStarted(_, continued)
    _dropJobsAtBoundary("game-start")
    ConchBlessing.magicConchApiRegistered = false
    resetRegistrationAttempts()
    lifecycleOpen, awaitingStart = false, true

    if not generateItemMaps() then
        unregisterMagicConchAPI()
    elseif isMagicConchAPIReady() then
        registerMagicConchAPI()
    end
    if not priorityStart and not continued then finishGameStart() end
end

local function onNewLevel()
    if ConchBlessing.magicConchApiRegistered then
        return
    end

    resetRegistrationAttempts()
    if not ConchBlessing._itemMapsReady and not generateItemMaps() then
        unregisterMagicConchAPI()
        return
    end
    if ConchBlessing._itemMapsReady and isMagicConchAPIReady() then
        registerMagicConchAPI()
    end
end

ConchBlessing:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, onGameStarted)
-- Publish the map at normal priority. Item Pool Manager 1.7 filters it at
-- LATE, so restore only after that callback, before the first native turn.
if priorityStart then
    local late = CallbackPriority and CallbackPriority.LATE or 100
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_POST_GAME_STARTED, late + 1, finishGameStart)
end

ConchBlessing:AddCallback(ModCallbacks.MC_POST_UPDATE, function()
    if awaitingStart then finishGameStart() end
    apiRegistrationCallback()
    _processUpgradeJobs()
end)

ConchBlessing:AddCallback(ModCallbacks.MC_POST_NEW_LEVEL, onNewLevel)
ConchBlessing:AddCallback(
    ModCallbacks.MC_PRE_PICKUP_COLLISION,
    _preventPendingUpgradePickup,
    PickupVariant.PICKUP_COLLECTIBLE
)
ConchBlessing:AddCallback(
    ModCallbacks.MC_PRE_PICKUP_COLLISION,
    _preventPendingUpgradePickup,
    PickupVariant.PICKUP_TRINKET
)
ConchBlessing:AddCallback(ModCallbacks.MC_POST_NEW_ROOM, function()
    _dropJobsAtBoundary("room-change")
    if lifecycleOpen then _completeRoomRecords("room entry") end
end)
ConchBlessing:AddCallback(ModCallbacks.MC_PRE_GAME_EXIT, function()
    _dropJobsAtBoundary("game-exit")
    lifecycleOpen, awaitingStart = false, false
    Exclusions.reset()
    ConchBlessing._conchDescCache = {}
end)
-- A reload (luamod) drops this module's state: restore every pedestal it was
-- converting and let the next load register with Magic Conch afresh.
if ModCallbacks.MC_PRE_MOD_UNLOAD then
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_MOD_UNLOAD, function(_, unloaded)
        if unloaded ~= ConchBlessing and unloaded ~= ConchBlessing.originalMod then
            ConchBlessing.upgrade.clearExclusions(unloaded)
            return
        end
        finishJobsNow("unload")
        local template = ConchBlessing.template
        if template and type(template.clearAnimations) == "function" then template.clearAnimations() end
        unregisterMagicConchAPI()
    end)
end
-- REPENTOGON only. Without it a native Morph still ends the job (fail closed).
-- PRE observes last, after any other mod had the chance to cancel the Morph.
if ModCallbacks.MC_PRE_PICKUP_MORPH and ModCallbacks.MC_POST_PICKUP_MORPH then
    local late = CallbackPriority and CallbackPriority.LATE or 100
    if type(ConchBlessing.AddPriorityCallback) == "function" then
        ConchBlessing:AddPriorityCallback(ModCallbacks.MC_PRE_PICKUP_MORPH, late, _onPrePickupMorph)
    else
        ConchBlessing:AddCallback(ModCallbacks.MC_PRE_PICKUP_MORPH, _onPrePickupMorph)
    end
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_PICKUP_MORPH, _onPostPickupMorph)
end

-- The conch_morph console viewer (scripts/dev/morph_viewer.lua, dev tooling)
-- drives a real, viewer-owned pickup through the transaction above.
