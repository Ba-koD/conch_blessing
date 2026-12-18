-- Decisions: docs/items/giveaway.md (read before changing this file)
-- 무료 배포 (Giveaway): Steam Sale's positive Magic Conch answer (user design
-- 2026-11-30, after the weekly free games a game store gives away, which are
-- free only for a limited time). While a living player holds it, each pickup
-- for sale (shop items, devil deals, anything priced in coins or hearts) is
-- given away for free with chance 25% for every copy the living players hold
-- together, and the giveaway ends when the room is left: coming back, the item
-- has its own price again and is not judged a second time.
--
-- A pickup is judged once, the first time it is on sale while someone living
-- holds the item (a new deal item, a Restock refill, a rerolled item that was
-- not given away, which all come with a new seed and a new pickup record; an
-- item already in the room when Giveaway is picked up is judged then). The
-- roll comes from the pickup's own seed, so it spends no gameplay RNG, and the
-- "judged" mark is kept in the pickup's own no-reroll save, so leaving and
-- coming back fishes for nothing. A given-away item stays given away for the
-- rest of the visit when a die rerolls it (user decision 2026-11-30): the
-- giveaway belongs to the pickup itself (the engine's reroll changes the item
-- and its seed on the same entity), and its new seed is marked judged so a
-- later visit does not judge it again. Bought, it gives its giveaway up, so a
-- Restock refill on that pedestal is judged as the new item it is.
--
-- The engine's own pricing is never changed: a free pickup has its price
-- written over the engine's after the engine's update of it, and only while
-- its room visit lasts and someone living holds the item. Otherwise the
-- engine's own price (with every rise it made meanwhile) is on it the next
-- update. Pickups whose price the engine does not keep (AutoUpdatePrice false:
-- Angel's Crown's deals, other mods' fixed prices) are left alone.
--
-- The engine's price font has digits, coin signs, hearts and Your Soul's icon,
-- but no word for free, so a given-away pickup's price tag is hidden (through
-- REPENTOGON's price sprite) and "FREE!" is drawn in its place, the same for
-- coin prices and heart deals (user question 2026-11-30: "FREE!" or the price
-- crossed out with -100%; "FREE!" was recommended, as one short word that reads
-- the same over coins and hearts). The label is a picture lettered like the
-- engine's price digits and tinted like a sale price (the user asked for a
-- picture over a font); until the game has loaded that picture (a new file
-- needs a restart) the vanilla font writes it instead. It is cosmetic and drawn
-- only.
ConchBlessing.giveaway = {}
local M = ConchBlessing.giveaway

local ITEM_ID = Isaac.GetItemIdByName("Giveaway")
local FREE = PickupPrice and PickupPrice.PRICE_FREE or -1000

M.data = {
    freeChance = 0.25,      -- per copy, every living player's copies together (20% until the user raised it 2026-12-02)
    salt = 0x6a09e667,      -- keeps this roll apart from other rolls on the same seed
    label = "FREE!",
    labelAnm2 = "gfx/items/shop/conch_giveaway_free.anm2",
    labelY = 12,            -- the price tag's middle below the pickup, as the engine draws it
    -- A sale-price red a little brighter than the engine's (180, 0, 0), over the
    -- picture's dark rim, so it reads on dark floors too.
    labelColor = { 235 / 255, 45 / 255, 45 / 255 },
}

local function isActingPlayer(player)
    if not player then return false end
    if type(player.IsDead) == "function" and player:IsDead() then return false end
    if type(player.IsCoopGhost) == "function" and player:IsCoopGhost() then return false end
    return true
end

-- Copies every living player holds, counted together, worked out once a game
-- frame: every pickup asks on every update.
local held = { frame = -1, copies = 0 }
function M.copiesHeld()
    if ITEM_ID <= 0 then return 0 end
    local frame = Game():GetFrameCount()
    if held.frame == frame then return held.copies end
    local copies = 0
    for index = 0, Game():GetNumPlayers() - 1 do
        local player = Isaac.GetPlayer(index)
        if isActingPlayer(player) then copies = copies + player:GetCollectibleNum(ITEM_ID) end
    end
    held.frame, held.copies = frame, copies
    return copies
end

-- The chance a pickup is given away with `copies` held: freeChance each, at most 1.
local function chanceFor(copies)
    return math.min(1, M.data.freeChance * math.max(0, copies or 0))
end
M.chanceFor = chanceFor

-- A pickup's own roll in [0, 1), from its seed and how many pickups of this
-- room were judged with that same seed before it (`earlier`, 0 for the first).
-- The count matters because the shop's Restock machine lays each slot's new
-- pickup with the same seed every time (measured 2026-11-30: three uses gave
-- three different items on one seed), and a new item must roll anew. The seed
-- is mixed first: the engine's RNG returns a small first value for a small
-- seed, and a plain seed fraction would follow the seed's low bits.
local function roll(seed, earlier)
    local h = (math.floor(tonumber(seed) or 0) ~ M.data.salt ~ ((earlier or 0) * 0x9e3779b9)) & 0xffffffff
    h = ((h ~ (h >> 16)) * 0x85ebca6b) & 0xffffffff
    h = ((h ~ (h >> 13)) * 0xc2b2ae35) & 0xffffffff
    h = h ~ (h >> 16)
    return h / 4294967296
end
M.roll = roll

-- This room visit: every pickup looked at (pointer -> seed), the ones given
-- away (pointer -> the seed last marked judged; a reroll keeps the giveaway)
-- and the ones whose price tag is hidden (pointer -> { ref, color }). All go
-- on every new room, game start and exit; a removed pickup's go with it.
local visit = { seen = {}, free = {}, hidden = {}, rolled = {} }

-- The engine's price tag of a pickup, or nil without REPENTOGON's accessor.
local function priceSprite(pickup)
    if type(pickup.GetPriceSprite) ~= "function" then return nil end
    local ok, sprite = pcall(pickup.GetPriceSprite, pickup)
    if ok and sprite then return sprite end
    return nil
end

local function hidePrice(pickup, hash)
    local sprite = priceSprite(pickup)
    if not sprite then return end
    if not visit.hidden[hash] then
        local c = sprite.Color
        visit.hidden[hash] = { ref = EntityPtr(pickup), seed = pickup.InitSeed,
            color = { c.R, c.G, c.B, c.A, c.RO, c.GO, c.BO } }
    end
    local c = visit.hidden[hash].color
    sprite.Color = Color(c[1], c[2], c[3], 0, c[5], c[6], c[7])
end

-- Put a hidden price tag back as it was (on `pickup` when given: a reroll may
-- have expired the kept reference).
local function showPrice(hash, pickup)
    local record = visit.hidden[hash]
    visit.hidden[hash] = nil
    if not record then return end
    if not pickup then
        local ref = record.ref and record.ref.Ref
        pickup = ref and ref:Exists() and ref:ToPickup()
    end
    if not pickup then return end
    local sprite = priceSprite(pickup)
    if sprite then
        local c = record.color
        sprite.Color = Color(c[1], c[2], c[3], c[4], c[5], c[6], c[7])
    end
end

function M.reset()
    for hash in pairs(visit.hidden) do showPrice(hash) end
    visit.seen, visit.free, visit.hidden, visit.rolled = {}, {}, {}, {}
end

-- The pickup's own judged mark, kept for the floor in its no-reroll save (a
-- reroll is a new item and is judged anew). nil when the save is not loaded.
local function judgedSave(pickup)
    local SaveManager = ConchBlessing.SaveManager
    if not (SaveManager and SaveManager.IsLoaded and SaveManager.IsLoaded()) then return nil end
    local ok, save = pcall(SaveManager.GetNoRerollPickupSave, pickup)
    if ok and type(save) == "table" then return save end
    return nil
end

-- Whether a pickup's price is the engine's to keep and is on sale now.
local function onSale(pickup)
    local price = pickup.Price
    return price ~= 0 and price ~= FREE and pickup.AutoUpdatePrice == true
end

-- How many pickups of this room were judged with each seed, kept in the
-- room's own save for the floor (keys are strings for the save file). nil
-- when the save is not loaded.
local function seedCounts()
    local SaveManager = ConchBlessing.SaveManager
    if not (SaveManager and SaveManager.IsLoaded and SaveManager.IsLoaded()) then return nil end
    local ok, save = pcall(SaveManager.GetRoomSave)
    if not (ok and type(save) == "table") then return nil end
    save.giveawaySeeds = save.giveawaySeeds or {}
    return save.giveawaySeeds
end

-- The first look at a pickup this visit: judge it unless it was judged before.
local function look(pickup, hash, seed)
    visit.seen[hash] = seed
    local save, counts = judgedSave(pickup), seedCounts()
    if not (save and counts) then
        visit.seen[hash] = nil -- the save is not ready: look again next update
        return
    end
    if save.giveaway then return end
    local key = tostring(seed)
    local earlier = counts[key] or 0
    counts[key] = earlier + 1
    save.giveaway = true
    local value = roll(seed, earlier)
    visit.rolled[hash] = value
    if value < chanceFor(M.copiesHeld()) then visit.free[hash] = seed end
end

-- Whether a given-away pickup is gone from sale: bought (an emptied pedestal or
-- no price any more) or no longer priced by the engine.
local function soldOut(pickup)
    return pickup.Price == 0 or pickup.AutoUpdatePrice ~= true
        or (pickup.Variant == PickupVariant.PICKUP_COLLECTIBLE and pickup.SubType == 0)
end

-- MC_POST_PICKUP_UPDATE: judge a pickup on sale the first time it is seen with
-- a living holder, and write FREE over the engine's price on a given-away one.
local calls = {} -- dev-only
function M.onPickupUpdate(_, pickup)
    local hash = GetPtrHash(pickup)
    calls[hash] = (calls[hash] or 0) + 1 -- dev-only
    if M.copiesHeld() <= 0 then
        if visit.hidden[hash] then showPrice(hash, pickup) end
        return
    end
    local seed = pickup.InitSeed
    local freeSeed = visit.free[hash]
    if freeSeed and soldOut(pickup) then
        -- Bought: the giveaway is used up; whatever fills the pedestal is new.
        visit.free[hash] = nil
        if visit.hidden[hash] then showPrice(hash, pickup) end
        return
    end
    if not freeSeed then
        if visit.seen[hash] == seed or not onSale(pickup) then return end
        look(pickup, hash, seed)
        if not visit.free[hash] then return end
    elseif freeSeed ~= seed then
        -- Rerolled while given away: it stays given away, and its new seed is
        -- judged so a later visit does not judge it again.
        local save = judgedSave(pickup)
        if save then
            save.giveaway = true
            visit.free[hash], visit.seen[hash] = seed, seed
        end
    end
    pickup.Price = FREE
    hidePrice(pickup, hash)
end

-- MC_POST_ENTITY_REMOVE: a removed pickup's pointer may be handed to another.
function M.onEntityRemove(_, entity)
    if entity.Type ~= EntityType.ENTITY_PICKUP then return end
    local hash = GetPtrHash(entity)
    visit.seen[hash], visit.free[hash], visit.hidden[hash], visit.rolled[hash] = nil, nil, nil, nil
end

-- Whether a pickup is given away now (the label, benches).
-- The price the engine shows may be set again before the pickup is drawn, so
-- this asks the visit, not the price.
function M.isFree(pickup)
    return pickup ~= nil and M.copiesHeld() > 0 and visit.free[GetPtrHash(pickup)] ~= nil and not soldOut(pickup)
end

-- What the label did, for the bench: render calls for a given-away pickup,
-- labels drawn, and the last price seen while drawing one.
local evidence = { renders = 0, drawn = 0, pictures = 0, price = nil, noFont = 0 }

-- Font is a callable table, not a Lua function, so it is constructed under
-- pcall instead of being tested with type(); a failure is reported once.
local font, fontFailed
local function loadFont()
    if font then return font end
    if fontFailed then return nil end
    local ok, f = pcall(Font)
    if ok and f then
        f:Load("font/luaminioutlined.fnt")
        if f:IsLoaded() then
            font = f
            return font
        end
    end
    fontFailed = true
    ConchBlessing.printError("[Giveaway] the vanilla font did not load; FREE! is not drawn")
    return nil
end

-- The "FREE!" picture, or nil while the game cannot load it (Sprite is a
-- callable table, so it is constructed under pcall too).
local labelSprite, labelFailed
local function loadLabel()
    if labelSprite then return labelSprite end
    if labelFailed then return nil end
    labelFailed = true
    local ok, sprite = pcall(Sprite)
    if not (ok and sprite) then return nil end
    -- IsLoaded() said true for a file the game could not open (a new file
    -- before a restart, measured 2026-11-30), so the label is only taken as
    -- loaded once its animation was actually read.
    local loaded = pcall(sprite.Load, sprite, M.data.labelAnm2, true)
    local okAnim, default = pcall(sprite.GetDefaultAnimation, sprite)
    if not loaded or not okAnim or default ~= "Idle" then return nil end
    sprite:SetFrame("Idle", 0)
    local c = M.data.labelColor
    sprite.Color = Color(c[1], c[2], c[3], 1)
    labelSprite, labelFailed = sprite, false
    return sprite
end

local function isReflectionPass()
    if RenderMode == nil then return false end
    local room = Game():GetRoom()
    return type(room.GetRenderMode) == "function" and room:GetRenderMode() == RenderMode.RENDER_WATER_REFLECT
end

-- MC_POST_PICKUP_RENDER: "FREE!" where the price tag of a given-away pickup is.
function M.onPickupRender(_, pickup, offset)
    if not M.isFree(pickup) or isReflectionPass() then return end
    evidence.renders = evidence.renders + 1
    evidence.price = pickup.Price
    local d = M.data
    -- The callback's offset is the camera's scroll, which WorldToScreen already
    -- holds (ISAAC_DOCS_REFERENCE.md, Common Cautions): one or the other.
    local world = pickup.Position + pickup.PositionOffset
    local at = offset and Isaac.WorldToRenderPosition(world) + offset or Isaac.WorldToScreen(world)
    local sprite = loadLabel()
    if sprite then
        sprite:Render(Vector(math.floor(at.X + 0.5), math.floor(at.Y + d.labelY + 0.5)))
        evidence.drawn, evidence.pictures = evidence.drawn + 1, evidence.pictures + 1
        return
    end
    local f = loadFont()
    if not f then
        evidence.noFont = evidence.noFont + 1
        return
    end
    local width = f:GetStringWidth(d.label)
    local line = f.GetLineHeight and f:GetLineHeight() or 8
    local x = at.X - width / 2
    local y = at.Y + d.labelY - line / 2
    local c = d.labelColor
    f:DrawStringScaled(d.label, math.floor(x + 0.5), math.floor(y + 0.5), 1, 1, KColor(c[1], c[2], c[3], 1), 0, false)
    evidence.drawn = evidence.drawn + 1
end

-- Price tags borrowed on live pickups go back on this mod's own unload.
if ModCallbacks and ModCallbacks.MC_PRE_MOD_UNLOAD then
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_MOD_UNLOAD, function(_, mod)
        if mod == ConchBlessing or mod == ConchBlessing.originalMod then M.reset() end
    end)
end

M._test = {
    roll = roll,
    chanceFor = chanceFor,
    resetHeld = function() held.frame, held.copies = -1, 0 end,
    visit = function() return visit end,
    -- The roll a pickup was judged with this visit, or nil.
    rolled = function(pickup) return visit.rolled[GetPtrHash(pickup)] end,
    -- What the item knows about a pickup: seen seed, given-away seed, judged mark.
    inspect = function(pickup)
        local hash = GetPtrHash(pickup)
        local save = judgedSave(pickup)
        return visit.seen[hash], visit.free[hash], save and save.giveaway, calls[hash] or 0, M.copiesHeld()
    end,
    evidence = function() return evidence end,
    resetEvidence = function()
        evidence.renders, evidence.drawn, evidence.pictures, evidence.price, evidence.noFont = 0, 0, 0, nil, 0
    end,
    FREE = FREE,
}

return M
