local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/items/infant_regression.md (read before changing this file)
-- 유아 퇴행 (Infant Regression), the Magic Conch's positive answer to Binky
-- (2026-12-01, made for the user's request to pair with Aging Curve). Isaac
-- himself goes back toward the cradle (user decision: "내가 돌아가는게"): the
-- rooms cleared since he first picked it up carry him through regression
-- stages, and each stage cries more and hits softer (user decision: tears up
-- and damage down as the stages pass) and makes him smaller.
--   child   (on pickup)      tears x1.25, damage x0.9,  size x0.9
--   toddler (25th room on)   tears x1.6,  damage x0.75, size x0.8
--   newborn (50th room on)   tears x2,    damage x0.6,  size x0.7
-- (the user moved the stages from the 10th and 25th room on 2026-12-01)
-- The stage follows the oldest copy's rooms (`scripts/lib/copy_ages.lua`, the
-- clock Aging Curve runs on); more copies change nothing, and losing every
-- copy starts the next pickup as a child again. Tears and damage are StatsAPI
-- item multipliers kept in step with the stage; the size is the engine's own
-- CACHE_SIZE evaluation of SpriteScale. Holding it with Aging Curve turns
-- Aging Curve's clock back (that rule lives in Aging Curve's module). Base API.
local CopyAges = require("scripts.lib.copy_ages")

local M = {}
ConchBlessing.infantRegression = M

local ID = Isaac.GetItemIdByName("Infant Regression")

M.data = {
    -- The regression stages, by rooms cleared since the oldest copy's pickup.
    stages = {
        { from = 0, key = "child", tears = 1.25, damage = 0.9, size = 0.9 },
        { from = 25, key = "toddler", tears = 1.6, damage = 0.75, size = 0.8 },
        { from = 50, key = "newborn", tears = 2, damage = 0.6, size = 0.7 },
    },
    sweep = 30,   -- updates between checks that need no event
}

local SIZE = CacheFlag.CACHE_SIZE
local ages = CopyAges.new({ key = "infantRegression", id = ID, flags = SIZE })
local seen = {}       -- player hash -> copies held at the last check
local shown = {}      -- player hash -> the stage index its size was evaluated for
local sweepTimer = 0

-- ------------------------------------------------------------------ pure rules
-- The stage index for `rooms` cleared.
local function stageAt(rooms)
    local found = 1
    for i, stage in ipairs(M.data.stages) do
        if (tonumber(rooms) or 0) >= stage.from then found = i end
    end
    return found
end

--- The stage this player is at (index and row), or nil while no copy is held
--- or the run save is not ready.
function M.stage(player)
    local rooms = ages.rooms(player)
    if not rooms or #rooms == 0 then return nil end
    local index = stageAt(rooms[1])
    return index, M.data.stages[index]
end

-- ------------------------------------------------------------------ stats
-- StatsAPI's tears and damage multipliers follow the stage; size follows
-- through the engine's own cache evaluation.
local function sync(player)
    local um = ConchBlessing.stats and ConchBlessing.stats.unifiedMultipliers
    local index, stage = M.stage(player)
    local hash = GetPtrHash(player)
    local evaluate = shown[hash] ~= index
    shown[hash] = index
    if um and type(um.SetItemMultiplier) == "function" then
        local state = ConchBlessing.getUnifiedMultiplierState and ConchBlessing.getUnifiedMultiplierState(player, um)
        local row = state and state.itemMultipliers and state.itemMultipliers[ID]
        local changed = false
        for stat, field in pairs({ Damage = "damage", Tears = "tears" }) do
            local entry = row and row[stat]
            local target = stage and stage[field] or nil
            local moved = false
            if target and (not entry or entry.value ~= target) then
                um:SetItemMultiplier(player, ID, stat, target, "Infant Regression")
                moved = true
            elseif not target and entry then
                um:RemoveItemMultiplier(player, ID, stat)
                moved = true
            end
            if moved then
                changed = true
                if um.QueueCacheUpdate then um:QueueCacheUpdate(player, stat) end
            end
        end
        if changed and um.SaveToSaveManager then um:SaveToSaveManager(player) end
        evaluate = evaluate or changed
    end
    -- only when the stage or a multiplier moved
    if evaluate then
        player:AddCacheFlags(SIZE | CacheFlag.CACHE_DAMAGE | CacheFlag.CACHE_FIREDELAY)
        player:EvaluateItems()
    end
end

function M.onEvaluateCache(_, player, flag)
    if ID <= 0 or flag ~= SIZE or not player then return end
    local _, stage = M.stage(player) -- also forgets the record once no copy is held
    if stage then player.SpriteScale = player.SpriteScale * stage.size end
end

-- ------------------------------------------------------------------ callbacks
-- A room was cleared: every holder is a room further back, and a new stage
-- changes their stats. Returns nothing so the room's reward is left alone.
function M.onRoomClear()
    if ID <= 0 then return end
    local game = Game()
    for i = 0, game:GetNumPlayers() - 1 do
        local player = Isaac.GetPlayer(i)
        if player and player:GetCollectibleNum(ID) > 0 then
            local before = M.stage(player)
            ages.advance(player, 1)
            if M.stage(player) ~= before then sync(player) end
        end
    end
end

-- A copy gained or lost (and a sweep for anything no event reports) brings
-- the multipliers in step.
function M.onUpdate()
    if ID <= 0 then return end
    sweepTimer = sweepTimer + 1
    local sweep = sweepTimer >= M.data.sweep
    if sweep then sweepTimer = 0 end
    local game = Game()
    for i = 0, game:GetNumPlayers() - 1 do
        local player = Isaac.GetPlayer(i)
        if player then
            local hash = GetPtrHash(player)
            local held = player:GetCollectibleNum(ID)
            if held ~= (seen[hash] or 0) or (sweep and held > 0) then
                local had = seen[hash] or 0
                seen[hash] = held
                if held > 0 or had > 0 then sync(player) end
            end
        end
    end
end

function M.onGameStarted()
    seen, shown, sweepTimer = {}, {}, 0
end

M._test = {
    stageAt = stageAt,
    sync = sync,
    tracker = ages,
}

return M
