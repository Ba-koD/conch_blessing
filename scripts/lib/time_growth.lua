local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/items/earned_stats.md
local TimerClock = require("scripts.lib.timer_clock")
local Hits = require("scripts.lib.player_hits")
local TrinketUtils = ConchBlessing.TrinketUtils or require("scripts.lib.trinket_utils")
local SaveManager = ConchBlessing.SaveManager or require("scripts.lib.save_manager")

local M, items = {}, {}

local function advance(item, player, frame)
    local ps = item.owner.getPlayerState(player)
    local data, field = item.owner.data, item.field
    local id = item.id()
    local held = id and player:HasTrinket(id) or false
    local dropped = ps.hadTrinketLastFrame and not held
    ps.hadTrinketLastFrame = held
    if dropped then
        if data.keepOnDrop then
            ps.permanentBonus = (ps.permanentBonus or 0) + (ps[field] or 0)
        end
        ps[field], ps.lastApplied = 0.0, 0.0
        item.save(player)
        ConchBlessing.printDebug("[%s] %s", item.key,
            data.keepOnDrop and "Keep-on-drop: converted to permanent" or "Reset on drop")
        return item.flag
    end
    if not held or frame < ps.pausedUntilFrame then return 0 end
    if ps.recovering then
        ps.recovering = nil
        Hits.recover(player, {item.key})
    end
    local mult = TrinketUtils.getMultiplier(player, id)
    if mult <= 0 then return 0 end
    local fps = data.framesPerSecond or 30
    local perSecond = (data.increasePerSecond or 0) * mult
    local delta = perSecond / (fps > 0 and fps or 30)
    ps[field] = ps[field] + delta
    if ConchBlessing.Config and ConchBlessing.Config.debugMode and ps.lastLogKey ~= mult then
        ps.lastLogKey = mult
        local normal, golden, box = TrinketUtils.getTrinketCounts(player, id)
        ConchBlessing.printDebug("[%s] perSecond=%.6f perTick=%.6f (mult=%d: normal=%d golden=%d momsBox=%s)",
            item.key, perSecond, delta, mult, normal, golden, tostring(box))
    end
    if frame % 90 == 0 then item.save(player) end
    return item.flag
end

-- Grow every held stat on every tick. Only the engine's expensive cache
-- evaluation is shared, never the players' state, timers or multipliers.
local function tick(active)
    if type(SaveManager.IsLoaded) == "function" and not SaveManager.IsLoaded() then return end
    local game, frame = Game(), TimerClock.now()
    for i = 0, game:GetNumPlayers() - 1 do
        local player, flags = game:GetPlayer(i), 0
        for _, item in ipairs(active) do
            flags = flags | advance(item, player, frame)
        end
        if flags ~= 0 then
            player:AddCacheFlags(flags)
            player:EvaluateItems()
        end
    end
end

function M.onUpdate()
    tick(items)
end

function M.register(owner, key, field, flag, id, save)
    local item = {owner = owner, key = key, field = field, flag = flag, id = id, save = save}
    items[#items + 1] = item
    -- Preserve the single-item entry point for isolated runs.
    local single = {item}
    owner.onUpdate = function() tick(single) end
end

if ModCallbacks.MC_POST_UPDATE then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_UPDATE, M.onUpdate)
end
return M
