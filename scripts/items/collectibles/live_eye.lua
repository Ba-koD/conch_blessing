local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/items/live_eye.md (read before changing this file)
ConchBlessing.liveeye = {}

local SaveManager = ConchBlessing.SaveManager or require("scripts.lib.save_manager")

ConchBlessing.liveeye.data = {
    -- Where every holder's multiplier starts. The live value is that holder's
    -- own (getMultiplier), kept in the player's run save.
    startDamageMultiplier = 1.0,
    -- The range one copy keeps the multiplier in. Every further copy raises the
    -- floor and the cap by these steps: two copies x1-x4, three x1.5-x5.
    minDamageMultiplier = 0.5,
    maxDamageMultiplier = 3.0,
    minPerExtraCopy = 0.5,
    maxPerExtraCopy = 1.0,
    hitMultiplierIncrease = 0.1,
    missMultiplierDecrease = 0.25,
    -- Chance that a miss leaves the multiplier alone: the base plus this much
    -- per point of luck, clamped to [0, 1] (Luck 20 forgives every miss). The
    -- base was 50% until the user removed it on 2026-12-02.
    missForgiveBaseChance = 0,
    missForgiveLuckBonus = 0.05,
    -- Without a tear attack there is nothing to score as a hit or miss, so the
    -- multiplier is fixed at this share of the current cap instead (x1.5 with one
    -- copy, x2 with two). Rock Bottom fixes it at the cap itself.
    nonTearMaxShare = 0.5,
}

local LIVE_EYE_ID = Isaac.GetItemIdByName("Live Eye")
local SAVE_KEY = "liveEye"

-- Runtime tallies read only by the dev test bench (scripts/dev/liveeye_probe.lua).
ConchBlessing.liveeye._counters = { misses = 0, forgiven = 0 }

-- Each holder's multiplier lives in that player's own run save, so co-op
-- holders, Esau or a second player of the same character move only their own,
-- and Continue brings it back. nil when the run save is not available.
local function getRecord(player, create)
    if not player then return nil end
    local save
    if create then save = SaveManager.GetRunSave(player) else save = SaveManager.TryGetRunSave(player) end
    if type(save) ~= "table" then return nil end
    local record = save[SAVE_KEY]
    if type(record) ~= "table" then
        if not create then return nil end
        record = {}
        save[SAVE_KEY] = record
    end
    if type(record.multiplier) ~= "number" then
        record.multiplier = ConchBlessing.liveeye.data.startDamageMultiplier
    end
    return record
end

--- The floor and cap of this player's multiplier for the copies they hold now
--- (one copy's range while they hold none).
local function getRange(player)
    local data = ConchBlessing.liveeye.data
    local copies = player and type(player.GetCollectibleNum) == "function" and player:GetCollectibleNum(LIVE_EYE_ID) or 0
    local extra = math.max(1, copies) - 1
    return data.minDamageMultiplier + data.minPerExtraCopy * extra,
        data.maxDamageMultiplier + data.maxPerExtraCopy * extra
end

local function clampMultiplier(player, value)
    local floor, cap = getRange(player)
    return math.max(floor, math.min(value, cap))
end

-- The saved value is kept as it was and read within the current range, so
-- losing a copy lowers the multiplier that applies and regaining the copy
-- brings the old value back. A hit or miss moves from the value that applies.

--- This player's hit/miss multiplier within the range of the copies they hold
--- (before Rock Bottom or a non-tear weapon fixes it).
function ConchBlessing.liveeye.getMultiplier(player)
    local record = getRecord(player, false)
    return clampMultiplier(player, record and record.multiplier or ConchBlessing.liveeye.data.startDamageMultiplier)
end

--- Sets this player's multiplier, clamped to its current range. Returns the
--- stored value, or nil when the run save is not available.
function ConchBlessing.liveeye.setMultiplier(player, value)
    local record = getRecord(player, true)
    if not record or type(value) ~= "number" then return nil end
    record.multiplier = clampMultiplier(player, value)
    return record.multiplier
end

---@param player table anything with a numeric Luck field
---@return number chance in [0, 1] that a miss does not lower the multiplier
local function getMissForgiveChance(player)
    local data = ConchBlessing.liveeye.data
    local luck = tonumber(player and player.Luck) or 0
    local chance = data.missForgiveBaseChance + data.missForgiveLuckBonus * luck
    return math.max(0, math.min(1, chance))
end

-- Weapon types that fire separate tears Live Eye can score as hits or misses.
-- Ludovico's single tear never leaves the room, so it can never miss and is
-- treated like every other non-tear attack.
local TEAR_WEAPONS = {
    [WeaponType.WEAPON_TEARS] = true,
    [WeaponType.WEAPON_MONSTROS_LUNGS] = true,
    [WeaponType.WEAPON_FETUS] = true,
}

--- true when the player attacks with tears only. Any other weapon type, even
--- alongside tears, counts as a non-tear attack.
local function usesTearAttacks(player)
    if type(player.HasWeaponType) ~= "function" then return true end
    local hasTears = false
    for weaponType = 1, (WeaponType.NUM_WEAPON_TYPES or 16) - 1 do
        if player:HasWeaponType(weaponType) then
            if not TEAR_WEAPONS[weaponType] then return false end
            hasTears = true
        end
    end
    return hasTears
end

--- The fixed multiplier, or nil while hits and misses drive it. Both follow the
--- current cap, so more copies raise them too.
local function getFixedMultiplier(player)
    local _, cap = getRange(player)
    if player:HasCollectible(CollectibleType.COLLECTIBLE_ROCK_BOTTOM) then
        return cap
    end
    if not usesTearAttacks(player) then
        return cap * ConchBlessing.liveeye.data.nonTearMaxShare
    end
    return nil
end

function ConchBlessing.liveeye.getEffectiveMultiplier(player)
    local fixed = getFixedMultiplier(player)
    if fixed then return fixed end
    return ConchBlessing.liveeye.getMultiplier(player)
end

local function getAboveOneGlowRatio(curM, maxM)
    if maxM <= 1.0 then
        return 0
    end
    if curM <= 1.0 then
        return 0
    end
    local t = (curM - 1.0) / (maxM - 1.0)
    if t < 0 then return 0 end
    if t > 1 then return 1 end
    return t
end

local function getBelowOneGlowRatio(curM, minM)
    if curM >= 1.0 then
        return 0
    end
    if 1.0 <= minM then
        return 0
    end
    if curM <= minM then
        return 1
    end
    local t = (1.0 - curM) / (1.0 - minM)
    if t < 0 then return 0 end
    if t > 1 then return 1 end
    return t
end

ConchBlessing.liveeye.onEvaluateCache = function(_, player, cacheFlag)
    if cacheFlag == CacheFlag.CACHE_DAMAGE then
        if player:HasCollectible(LIVE_EYE_ID) then
            local mult = ConchBlessing.liveeye.getEffectiveMultiplier(player)
            -- Runtime only: lets the test bench see the multiplier actually applied.
            player:GetData().__conchLiveEyeApplied = mult

            -- Apply damage multiplier using stats system
            ConchBlessing.stats.damage.applyMultiplier(player, mult, nil, true)
            
            -- Show detailed multiplier display
            ConchBlessing.stats.multiplierDisplay:ShowDetailedMultipliers(
                player, "Damage", mult, mult, "Live Eye"
            )
            
            ConchBlessing.printDebug("Live Eye final mult=%.2f -> damage=%.2f", mult, player.Damage)
        end
    end
end

-- Moves only this player's multiplier and refreshes only this player's damage.
local function shiftMultiplier(player, delta, label)
    local record = getRecord(player, true)
    if not record then
        ConchBlessing.printError("[Live Eye] run save unavailable; " .. label .. " not recorded")
        return
    end
    local old = clampMultiplier(player, record.multiplier)
    record.multiplier = clampMultiplier(player, old + delta)
    if record.multiplier ~= old then
        player:AddCacheFlags(CacheFlag.CACHE_DAMAGE)
        player:EvaluateItems()
    end
    ConchBlessing.printDebug("Live Eye: %s! multiplier %.2f -> %.2f", label, old, record.multiplier)
end

-- player: the owner of the tear that hit. A missing owner is rejected.
ConchBlessing.liveeye.handleHit = function(player)
    if not player then return end
    shiftMultiplier(player, ConchBlessing.liveeye.data.hitMultiplierIncrease, "hit")
end

-- player: the owner of the tear that missed; its luck sets the forgive chance.
-- A missing owner is rejected.
ConchBlessing.liveeye.handleMiss = function(player)
    if not player then return end
    local counters = ConchBlessing.liveeye._counters
    counters.misses = counters.misses + 1
    local chance = getMissForgiveChance(player)
    if player:GetCollectibleRNG(LIVE_EYE_ID):RandomFloat() < chance then
        counters.forgiven = counters.forgiven + 1
        ConchBlessing.printDebug("Live Eye: miss forgiven (chance %.0f%%), multiplier stays %.2f",
            chance * 100, ConchBlessing.liveeye.getMultiplier(player))
        return
    end
    shiftMultiplier(player, -ConchBlessing.liveeye.data.missMultiplierDecrease, "miss")
end

ConchBlessing.liveeye.onFireTear = function(_, tear)
    local parent = tear.Parent
    if parent and parent:ToPlayer() then
        local player = parent:ToPlayer()
        if player and player:HasCollectible(LIVE_EYE_ID) then
            -- A fixed multiplier ignores hits and misses, so its tears are not scored.
            if not getFixedMultiplier(player) then
                local data = tear:GetData()
                data.conch_liveeye = { hit = false, ignoreRemoval = false }
                ConchBlessing.printDebug("Live Eye: tear tracking started (init)")
            end

            local mult = ConchBlessing.liveeye.getEffectiveMultiplier(player)
            local floor, cap = getRange(player)
            local up = getAboveOneGlowRatio(mult, cap)
            local down = getBelowOneGlowRatio(mult, floor)
            
            if up > 0 then
                local r = 1.0 - 0.8 * up
                local g = 1.0 - 0.5 * up
                local b = 1.0
                local ro = 0.0
                local go = 0.5 * up
                local bo = 1.2 * up
                tear:SetColor(Color(r, g, b, 1.0, ro, go, bo), -1, 1, false, false)
                tear.Scale = tear.Scale * (1.0 + 0.15 * up)
            elseif down > 0 then
                local dim = 0.8 * down
                local r = 1.0 - dim
                local g = 1.0 - dim
                local b = 1.0 - dim
                tear:SetColor(Color(r, g, b, 1.0, 0, 0, 0), -1, 1, false, false)
                tear.Scale = tear.Scale * (1.0 - 0.1 * down)
            end
        end
    end
end

ConchBlessing.liveeye.onTearCollision = function(_, tear, collider, low)
    local parent = tear.Parent
    if not (parent and parent:ToPlayer()) then
        return nil
    end
    local player = parent:ToPlayer()
    if not (player and player:HasCollectible(LIVE_EYE_ID)) then
        return nil
    end

    local data = tear:GetData()
    -- A tear the player did not aim (an item's rain) is neither a hit nor a miss.
    if not data or not data.conch_liveeye or data.conch_liveeye.hit or data.__ConchBlessingUnaimed then
        return nil
    end

    if collider then
        local npc = collider:ToNPC()
        if npc and npc:IsVulnerableEnemy() and not npc:HasEntityFlags(EntityFlag.FLAG_FRIENDLY) then
            data.conch_liveeye.hit = true
            ConchBlessing.liveeye.handleHit(player)
            ConchBlessing.printDebug("Live Eye: player tear hit enemy! (HIT)")
            return nil
        end
    end
    if collider then
        local isFireEnt = (collider.Type == EntityType.ENTITY_FIREPLACE)
        local isPoopEnt = (collider.Type == EntityType.ENTITY_POOP)
        if not isPoopEnt then
            local ent = collider:ToNPC()
            if not ent then
                local name = tostring(collider:GetType()) .. ":" .. tostring(collider.Variant)
                if name:lower():find("poop") then
                    isPoopEnt = true
                end
            end
        end
        if isPoopEnt or isFireEnt then
            data.conch_liveeye.ignoreRemoval = true
            ConchBlessing.printDebug("Live Eye: tear hit poop/fire entity (IGNORED)")
            return nil
        end
        -- An active enemy that cannot be hurt (a Stone Grimace, a Poky, a
        -- Constant Stone Shooter) still stops the tear, and the real Dead Eye
        -- counts that as a hit; a prop (a TV, a generic prop) is an "enemy" too
        -- but not an active one, and Dead Eye neither raises nor resets on it,
        -- so it is neither here either (measured 2026-12-05 with
        -- cb test live_eye dead_eye_contacts; user decisions the same day).
        local npc = collider:ToNPC()
        if npc and not npc:HasEntityFlags(EntityFlag.FLAG_FRIENDLY) then
            if npc:IsActiveEnemy(false) then
                data.conch_liveeye.hit = true
                ConchBlessing.liveeye.handleHit(player)
                ConchBlessing.printDebug("Live Eye: player tear stopped by an invulnerable enemy (HIT)")
            else
                data.conch_liveeye.ignoreRemoval = true
                ConchBlessing.printDebug("Live Eye: tear hit a prop (IGNORED)")
            end
            return nil
        end
    end

    return nil
end

ConchBlessing.liveeye.onTearRemoved = function(_, entity)
    if entity.Type ~= EntityType.ENTITY_TEAR then
        return
    end
    local tear = entity:ToTear()
    if not tear then
        return
    end
    local parent = tear.Parent
    if not (parent and parent:ToPlayer()) then
        return
    end
    local player = parent:ToPlayer()
    if not (player and player:HasCollectible(LIVE_EYE_ID)) then
        return
    end

    local data = tear:GetData()
    if data and data.conch_liveeye and not data.conch_liveeye.hit and not data.__ConchBlessingUnaimed then
        if data.conch_liveeye.ignoreRemoval then
            ConchBlessing.printDebug("Live Eye: tear removed after hitting poop/fire (IGNORED)")
            data.conch_liveeye.hit = true
            return
        end
        local room = Game():GetRoom()
        local grid = room and room:GetGridEntityFromPos(tear.Position) or nil
        if grid then
            local gtype = (grid.GetType and grid:GetType()) or nil
            local isTNTGrid = (GridEntityType and gtype == GridEntityType.GRID_TNT) or false
            local isPoopGrid = (GridEntityType and gtype == GridEntityType.GRID_POOP) or false
            local isFireGrid = (GridEntityType and gtype == GridEntityType.GRID_FIREPLACE) or false
            if isTNTGrid or isPoopGrid or isFireGrid then
                ConchBlessing.printDebug("Live Eye: tear removed near TNT/POOP/FIRE grid (IGNORED)")
                data.conch_liveeye.hit = true
                return
            end
        end
        ConchBlessing.liveeye.handleMiss(player)
        ConchBlessing.printDebug("Live Eye: tear removed without hitting (MISS)")
        data.conch_liveeye.hit = true
    end
end

-- The base API has no weapon-changed callback, so a Live Eye holder's fixed
-- state (Rock Bottom, or a non-tear weapon such as Brimstone) is compared every
-- update and the damage cache is re-evaluated only when it changes.
ConchBlessing.liveeye.onPlayerUpdate = function(_, player)
    if not (player and player:HasCollectible(LIVE_EYE_ID)) then return end
    local state = getFixedMultiplier(player) or 0
    local pdata = player:GetData()
    if pdata.__conchLiveEyeFixedState == state then return end
    local first = pdata.__conchLiveEyeFixedState == nil
    pdata.__conchLiveEyeFixedState = state
    if not first then
        player:AddCacheFlags(CacheFlag.CACHE_DAMAGE)
        player:EvaluateItems()
    end
end

-- A new run starts every holder at the start multiplier (its run save is new);
-- Continue keeps each holder's saved one. Either way every holder's damage is
-- evaluated again from that player's own record.
ConchBlessing.liveeye.onGameStarted = function(_)
    local game = Game()
    for i = 0, game:GetNumPlayers() - 1 do
        local player = Isaac.GetPlayer(i)
        if player and player:HasCollectible(LIVE_EYE_ID) then
            player:AddCacheFlags(CacheFlag.CACHE_DAMAGE)
            player:EvaluateItems()
        end
    end
end

-- Test hooks for scripts/dev/rng_probe.lua. Pure helpers, no gameplay use.
ConchBlessing.liveeye._test = {
    getMissForgiveChance = getMissForgiveChance,
    getRange = getRange,
    getFixedMultiplier = getFixedMultiplier,
    usesTearAttacks = usesTearAttacks,
}
