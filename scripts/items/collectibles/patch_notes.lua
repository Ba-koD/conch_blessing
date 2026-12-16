local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/items/patch_notes.md (read before changing this file)
-- 패치노트 (Patch Notes), the Magic Conch's neutral answer to Dataminer (user
-- design 2026-12-02): every new floor brings a "balance patch" for its holder.
-- An ordinary patch rolls two different stats of six, each up (x1.2) or down
-- (x0.8) on its own, the same for every stat, luck included (user decisions
-- 2026-12-02: one rule for every stat, so a patch averages out to no change),
-- and patches add up for the rest of the run. Now and then a special patch comes instead (the
-- user's list, 2026-12-02):
--   hotfix        the most recent nerf is cancelled
--   big update    four stats are patched
--   rollback      the previous floor's patch is undone
--   maintenance   no patch; 5 coins, 5 bombs and 5 keys
--   intended      the most recent nerf is applied once more
--   balance       the stat patched highest goes down, the lowest goes up
--   season reset  every patch so far is deleted
--   bug fix       the floor's curses are removed
-- A special patch that has nothing to act on (no nerf yet, no curse...) is an
-- ordinary patch instead. Every roll is a hash of the floor's stage seed and
-- the holder's InitSeed, so the same floor always gets the same patch and no
-- gameplay RNG is spent. The patches are the player's run save `patchNotes`:
-- each change once made, whether it still applies, and each floor's patch, so
-- a rollback can undo exactly what the floor before did. They apply only while
-- the item is held and come back with it. Every stat's patches are one StatsAPI
-- item multiplier kept in step with them, luck exactly like the rest (user
-- decision 2026-12-02: StatsAPI multiplies luck as it is, so luck of 0 stays 0
-- and luck below 0 grows further below on a buff). Copies change nothing.
-- Base API only.
local SaveManager = ConchBlessing.SaveManager or require("scripts.lib.save_manager")

local M = {}
ConchBlessing.patchNotes = M

local ID = Isaac.GetItemIdByName("Patch Notes")

M.data = {
    up = 1.2,                       -- multiplier of a buff
    down = 0.8,                     -- multiplier of a nerf
    picks = 2,                      -- stats an ordinary patch rolls
    bigPicks = 4,                   -- stats a big update rolls
    maintenance = 5,                -- coins, bombs and keys of an emergency maintenance
    -- Special patches and their chance a floor; the rest is an ordinary patch.
    specials = {
        { key = "hotfix", chance = 0.04 },
        { key = "big_update", chance = 0.04 },
        { key = "rollback", chance = 0.03 },
        { key = "maintenance", chance = 0.03 },
        { key = "intended", chance = 0.02 },
        { key = "balance", chance = 0.02 },
        { key = "bug_fix", chance = 0.015 },
        { key = "season_reset", chance = 0.005 },
    },
    salt = 0x7f4a7c15,
    -- updates after a floor starts before its patch notes show, so the
    -- floor's own name banner is not covered; each further holder's notes
    -- follow after as long again
    bannerDelay = 90,
}
M.STATS = { "Damage", "Tears", "Range", "Speed", "ShotSpeed", "Luck" }

local started = false
local shown = {}   -- player hash -> the multipliers last handed to StatsAPI (a key string)

-- ------------------------------------------------------------------ pure rules
-- A roll in [0, 1) from a seed and a draw number (murmur3's finaliser).
local function roll(seed, n)
    local h = (math.floor(tonumber(seed) or 0) ~ M.data.salt ~ ((n or 0) * 0x9e3779b9)) & 0xffffffff
    h = h ~ (h >> 16); h = (h * 0x85ebca6b) & 0xffffffff
    h = h ~ (h >> 13); h = (h * 0xc2b2ae35) & 0xffffffff
    h = h ~ (h >> 16)
    return h / 4294967296
end

-- The kind of patch a roll in [0, 1) falls on: a special's key or "patch".
local function kindOf(value)
    local edge = 0
    for _, special in ipairs(M.data.specials) do
        edge = edge + special.chance
        if value < edge then return special.key end
    end
    return "patch"
end

-- `count` different stats with their directions (+1 up, -1 down), drawn from
-- the seed starting at draw `n`.
local function pickStats(seed, count, n)
    local pool = {}
    for i, stat in ipairs(M.STATS) do pool[i] = stat end
    local out = {}
    for k = 1, math.min(count, #pool) do
        local index = math.floor(roll(seed, n + 2 * k) * #pool) + 1
        local stat = table.remove(pool, index)
        out[#out + 1] = { stat = stat, dir = roll(seed, n + 2 * k + 1) < 0.5 and 1 or -1 }
    end
    return out
end

-- Each stat's patch level from the changes that still apply: ups and downs.
local function levels(record)
    local out = {}
    for _, stat in ipairs(M.STATS) do out[stat] = { up = 0, down = 0 } end
    for _, change in ipairs(record and record.changes or {}) do
        local row = change.active and out[change.stat]
        if row then
            if change.dir > 0 then row.up = row.up + 1 else row.down = row.down + 1 end
        end
    end
    return out
end

-- A stat's multiplier from its level.
local function effect(stat, level)
    return M.data.up ^ level.up * M.data.down ^ level.down
end

-- How far patches have moved a stat, comparable across stats.
local function score(level)
    return level.up * math.log(M.data.up) + level.down * math.log(M.data.down)
end

-- The most recent change that still applies and lowered a stat, or nil.
local function lastNerf(record)
    for i = #record.changes, 1, -1 do
        local change = record.changes[i]
        if change.active and change.dir < 0 then return i, change end
    end
    return nil
end

-- ------------------------------------------------------------------ the record
local function saveReady()
    return started and SaveManager and (type(SaveManager.IsLoaded) ~= "function" or SaveManager.IsLoaded())
end

--- This player's patches, or nil before the run save is ready (`create` makes
--- an empty record when there is none).
function M.record(player, create)
    if not player or not saveReady() then return nil end
    local save = SaveManager.GetRunSave(player)
    if type(save) ~= "table" then return nil end
    local record = save.patchNotes
    if type(record) ~= "table" then
        if not create then return nil end
        record = { changes = {}, floors = {}, season = 1, minor = 0 }
        save.patchNotes = record
    end
    record.changes = type(record.changes) == "table" and record.changes or {}
    record.floors = type(record.floors) == "table" and record.floors or {}
    record.season = tonumber(record.season) or 1
    record.minor = tonumber(record.minor) or 0
    return record
end

-- One floor's work: new changes (`added`) and changes switched on or off
-- (`toggled`, { index, active }), so a rollback can undo it.
local function add(record, floor, stat, dir)
    record.changes[#record.changes + 1] = { stat = stat, dir = dir, active = true }
    floor.added[#floor.added + 1] = #record.changes
end

local function toggle(record, floor, index, active)
    local change = record.changes[index]
    if not change or change.active == active then return end
    change.active = active
    floor.toggled[#floor.toggled + 1] = { index, active }
end

-- The patch a floor gets: the rolled kind (or `kind` when a bench names it),
-- or an ordinary patch when the special has nothing to act on. Returns the
-- floor entry.
local function applyFloor(record, seed, hasCurse, kind)
    local floor = { kind = kind or kindOf(roll(seed, 0)), added = {}, toggled = {} }
    local function ordinary(count)
        for _, pick in ipairs(pickStats(seed, count, 1)) do add(record, floor, pick.stat, pick.dir) end
    end
    kind = floor.kind
    if kind == "hotfix" then
        local index = lastNerf(record)
        if index then toggle(record, floor, index, false) else kind = "patch" end
    elseif kind == "intended" then
        local _, change = lastNerf(record)
        if change then add(record, floor, change.stat, -1) else kind = "patch" end
    elseif kind == "rollback" then
        local last = record.floors[#record.floors]
        if last and (#last.added > 0 or #last.toggled > 0) then
            for _, index in ipairs(last.added) do toggle(record, floor, index, false) end
            for i = #last.toggled, 1, -1 do
                local row = last.toggled[i]
                toggle(record, floor, row[1], not row[2])
            end
        else
            kind = "patch"
        end
    elseif kind == "balance" then
        local lv, high, low = levels(record), nil, nil
        for _, stat in ipairs(M.STATS) do
            local s = score(lv[stat])
            if not high or s > high.s then high = { stat = stat, s = s } end
            if not low or s < low.s then low = { stat = stat, s = s } end
        end
        if high and low and high.s > low.s then
            add(record, floor, high.stat, -1)
            add(record, floor, low.stat, 1)
            floor.high, floor.low = high.stat, low.stat
        else
            kind = "patch"
        end
    elseif kind == "season_reset" then
        local any = false
        for index, change in ipairs(record.changes) do
            if change.active then any = true; toggle(record, floor, index, false) end
        end
        if not any then kind = "patch" end
    elseif kind == "bug_fix" then
        if not hasCurse then kind = "patch" end
    elseif kind == "big_update" then
        ordinary(M.data.bigPicks)
    end
    if kind == "patch" then ordinary(M.data.picks) end
    floor.kind = kind
    if kind == "season_reset" then
        record.season, record.minor = record.season + 1, 0
    else
        record.minor = record.minor + 1
    end
    record.floors[#record.floors + 1] = floor
    return floor
end

-- ------------------------------------------------------------------ stats
local function living(player)
    if not player or not player:Exists() or player:IsDead() then return false end
    return not (type(player.IsCoopGhost) == "function" and player:IsCoopGhost())
end

-- StatsAPI's multipliers follow the patches while the item is held.
local function sync(player)
    local um = ConchBlessing.stats and ConchBlessing.stats.unifiedMultipliers
    if not (um and type(um.SetItemMultiplier) == "function") then return end
    local record = player:GetCollectibleNum(ID) > 0 and M.record(player, false) or nil
    local lv = record and levels(record)
    local state = ConchBlessing.getUnifiedMultiplierState and ConchBlessing.getUnifiedMultiplierState(player, um)
    local row = state and state.itemMultipliers and state.itemMultipliers[ID]
    local changed = false
    local parts = {}
    local hash = GetPtrHash(player)
    for _, stat in ipairs(M.STATS) do
        local target = lv and effect(stat, lv[stat]) or nil
        if target == 1 then target = nil end
        parts[#parts + 1] = tostring(target)
        local entry = row and row[stat]
        if target and (not entry or math.abs(entry.value - target) > 1e-9) then
            um:SetItemMultiplier(player, ID, stat, target, "Patch Notes")
            changed = true
            if um.QueueCacheUpdate then um:QueueCacheUpdate(player, stat) end
        elseif not target and entry then
            um:RemoveItemMultiplier(player, ID, stat)
            changed = true
            if um.QueueCacheUpdate then um:QueueCacheUpdate(player, stat) end
        end
    end
    if changed and um.SaveToSaveManager then um:SaveToSaveManager(player) end
    local key = table.concat(parts, ",")
    if changed or shown[hash] ~= key then
        shown[hash] = key
        player:AddCacheFlags(CacheFlag.CACHE_ALL)
        player:EvaluateItems()
    end
end

-- ------------------------------------------------------------------ the banner
local function text(path, ...) return ConchBlessing.Locale.text(path, ...) end
local function statName(stat) return text("ui.patch_notes.stats." .. stat) end

local function changeText(change)
    return text(change.dir > 0 and "ui.patch_notes.up" or "ui.patch_notes.down", statName(change.stat))
end

-- The title and the line under it for a floor's patch.
local function bannerOf(record, floor)
    local title = text("ui.patch_notes.title", string.format("%d.%d", record.season, record.minor))
    local list = {}
    for _, index in ipairs(floor.added) do list[#list + 1] = changeText(record.changes[index]) end
    local joined = table.concat(list, text("ui.patch_notes.join"))
    local kind = floor.kind
    local line
    if kind == "patch" then
        line = joined
    elseif kind == "hotfix" then
        local index = floor.toggled[1] and floor.toggled[1][1]
        line = text("ui.patch_notes.kinds.hotfix", index and statName(record.changes[index].stat) or "")
    elseif kind == "intended" then
        line = text("ui.patch_notes.kinds.intended", statName(record.changes[floor.added[1]].stat))
    elseif kind == "balance" then
        line = text("ui.patch_notes.kinds.balance", statName(floor.high), statName(floor.low))
    elseif kind == "big_update" then
        line = text("ui.patch_notes.kinds.big_update", joined)
    else
        line = text("ui.patch_notes.kinds." .. kind)
    end
    return title, line
end

local banners = {}   -- patch notes waiting to show: { title, line }
local bannerTimer = 0

local function showBanner(title, line)
    local hud = Game():GetHUD()
    if hud and type(hud.ShowItemText) == "function" then pcall(hud.ShowItemText, hud, title, line, false) end
end

-- One waiting banner every `bannerDelay` updates.
local function tickBanners()
    if #banners == 0 then return end
    bannerTimer = bannerTimer + 1
    if bannerTimer < M.data.bannerDelay then return end
    bannerTimer = 0
    local next = table.remove(banners, 1)
    showBanner(next.title, next.line)
end

-- ------------------------------------------------------------------ EID icons
-- The icons that open the special patch lines in place of real item icons,
-- which read like synergies (user request 2026-12-02). The art and its sheet
-- belong to docs/previews/patch-notes/author.py, whose EID_ICONS these match:
-- each frame is 11 rows with the icon in rows 1-9, laid out like EID's own
-- ArrowUp (two columns wider than the frame, nine high, one in from the left).
M.EID_ICONS = {
    ConchPatchRollback = { anim = "Rollback", width = 10 },
    ConchPatchBalance = { anim = "Balance", width = 11 },
    ConchPatchSeasonReset = { anim = "SeasonReset", width = 7 },
    ConchPatchBugFix = { anim = "BugFix", width = 9 },
}
local iconSprite, iconProvider

-- Registers them with EID once per EID table (EID is optional).
function M.addEIDIcons()
    if type(EID) ~= "table" or type(EID.addIcon) ~= "function" or iconProvider == EID then return end
    if not iconSprite then
        local ok, sprite = pcall(Sprite)
        if not ok or not sprite then
            ConchBlessing.printError("[Patch Notes] could not create the EID icon sprite")
            return
        end
        sprite:Load("gfx/ui/conch_patch_notes_eid.anm2", false)
        -- The sheet is named here too, so a sheet path the game resolves
        -- differently (or an anm2 it kept from before a luamod) still finds it.
        sprite:ReplaceSpritesheet(0, "gfx/ui/conch_patch_notes_eid.png")
        sprite:LoadGraphics()
        iconSprite = sprite
    end
    for name, icon in pairs(M.EID_ICONS) do
        EID:addIcon(name, icon.anim, 0, icon.width + 2, 9, 1, 0, iconSprite)
    end
    iconProvider = EID
end
M.addEIDIcons()

-- ------------------------------------------------------------------ callbacks
local function stageSeed()
    local game = Game()
    local seeds, level = game:GetSeeds(), game:GetLevel()
    if seeds and type(seeds.GetStageSeed) == "function" then return seeds:GetStageSeed(level:GetStage()) end
    return seeds and seeds:GetStartSeed() or 0
end

local forced = nil   -- a kind the next patch takes (benches only)
local lastBanner = nil
local lastFloor = nil

-- A new floor patches every living holder.
function M.onNewLevel()
    if ID <= 0 or not saveReady() then return end
    local game = Game()
    local level = game:GetLevel()
    local seed = stageSeed()
    for i = 0, game:GetNumPlayers() - 1 do
        local player = Isaac.GetPlayer(i)
        if player and living(player) and player:GetCollectibleNum(ID) > 0 then
            local record = M.record(player, true)
            if record then
                local playerSeed = (seed ~ ((player.InitSeed or 0) * 0x27d4eb2d)) & 0xffffffff
                local floor = applyFloor(record, playerSeed, level:GetCurses() ~= 0, forced)
                forced = nil
                lastFloor = floor
                if floor.kind == "maintenance" then
                    local n = M.data.maintenance
                    player:AddCoins(n); player:AddBombs(n); player:AddKeys(n)
                elseif floor.kind == "bug_fix" then
                    level:RemoveCurses(level:GetCurses())
                    if type(level.UpdateVisibility) == "function" then level:UpdateVisibility() end
                end
                sync(player)
                local title, line = bannerOf(record, floor)
                lastBanner = { title = title, line = line }
                banners[#banners + 1] = lastBanner
                bannerTimer = 0
            end
        end
    end
end

-- A copy gained or lost brings the multipliers in step.
local held = {}
function M.onUpdate()
    if ID <= 0 or not saveReady() then return end
    tickBanners()
    local game = Game()
    for i = 0, game:GetNumPlayers() - 1 do
        local player = Isaac.GetPlayer(i)
        if player then
            local hash = GetPtrHash(player)
            local now = player:GetCollectibleNum(ID) > 0
            if held[hash] ~= now then
                held[hash] = now
                sync(player)
            end
        end
    end
end

function M.onGameStarted()
    started = true
    M.addEIDIcons()
    held, shown, banners, bannerTimer = {}, {}, {}, 0
end

function M.onGameExit()
    started = false
    held, shown, banners, bannerTimer = {}, {}, {}, 0
end

do
    local sm, mod = SaveManager, ConchBlessing.originalMod
    if sm and mod and mod.__SAVEMANAGER_UNIQUE_KEY and sm.SaveCallbacks and sm.SaveCallbacks.POST_DATA_LOAD then
        -- a luamod reload in the middle of a run never sees game start
        mod:AddCallback(sm.SaveCallbacks.POST_DATA_LOAD, function(_, _, isLuamod)
            if isLuamod then M.onGameStarted() end
        end)
    end
end

M._test = {
    roll = roll,
    kindOf = function(value) return kindOf(value) end,
    pickStats = pickStats,
    levels = levels,
    effect = effect,
    applyFloor = applyFloor,
    bannerOf = bannerOf,
    sync = sync,
    force = function(kind) forced = kind end,
    lastBanner = function() return lastBanner end,
    lastFloor = function() return lastFloor end,
    banners = function() return banners end,
    setStarted = function(value) started = value and true or false end,
}

return M
