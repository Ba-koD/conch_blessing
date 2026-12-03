-- 약탈 (Plunder) played by hand (user request 2026-12-03): the automatic
-- benches stay as they are; this only sets up the current run so the user can
-- fight Greed, two Fallen and Satan themselves, with real damage.
--
--   cb test plunder play        Plunder held, no coins, two red hearts, and
--                               three pedestals: a 15-coin shop item (Greed),
--                               a two-heart deal guarded by two Fallen and one
--                               guarded by Satan
--   cb test plunder play stop   ends the play mode (the pedestals stay)
--
-- The guards pick their patterns themselves, as in a real fight (one never
-- picked first, and nothing sharing a part with the last one); the play mode
-- only names each one as it starts. Rests are kept. Fighting needs low health (a heart deal that leaves enough is just
-- paid), so a fight's start adds three soul hearts and its end puts the
-- player back on two red hearts and no coins for the next pedestal. The pattern
-- running is written at the bottom of the screen.

local Play = { on = false }

local GREED, FALLEN, SATAN = EntityType.ENTITY_GREED or 50, EntityType.ENTITY_FALLEN or 81,
    EntityType.ENTITY_SATAN or 84
local NAMES = { [GREED] = "Greed", [FALLEN] = "Fallen", [SATAN] = "Satan" }

local current = {}    -- GetPtrHash(guard) -> what he is doing, for the screen
local fightWas = false

local function P() return ConchBlessing.plunder end

local function out(text)
    print("[Plunder play] " .. text)
    Isaac.DebugString("[Plunder play] " .. text)
end

-- A seed whose deal is not the hidden free plunder and, for a heart deal,
-- whose guard is the one asked for.
local function seedFor(guard)
    local seed = 1
    while true do
        local free = P().freeRoll(seed) < P().data.freeChance
        local satan = P().satanRoll(seed) < P().data.satanChance
        if not free and (guard == nil or satan == (guard == "satan")) then return seed end
        seed = seed + 1
    end
end

local function pedestal(item, offset, guard)
    local room = Game():GetRoom()
    local at = room:FindFreePickupSpawnPosition(room:GetCenterPos() + offset, 0, true)
    local entity = Game():Spawn(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COLLECTIBLE, at, Vector.Zero, nil,
        item, seedFor(guard))
    local pickup = entity:ToPickup()
    if guard then
        -- a two-heart deal the engine keeps as written
        pickup.ShopItemId = -2
        pickup.AutoUpdatePrice = false
        pickup.Price = PickupPrice.PRICE_TWO_HEARTS
    else
        pickup.ShopItemId = -1
        pickup.AutoUpdatePrice = true
        pickup.Price = 1
    end
    return pickup
end

-- Two red hearts, no soul hearts and no coins: every pedestal here fights.
local function lowHealth(player)
    player:AddSoulHearts(-player:GetSoulHearts())
    player:AddMaxHearts(4 - player:GetMaxHearts())
    player:AddHearts(4 - player:GetHearts())
    player:AddCoins(-player:GetNumCoins())
end

-- ------------------------------------------------------------------ patterns
local function devilPool(kind, rage, duo)
    local c = kind == SATAN and P().devils.data.satan or P().devils.data.fallen
    local list = {}
    if rage then
        -- the rage-only ones first, so a short rage still shows them
        for _, name in ipairs(c.rageOnly or {}) do list[#list + 1] = name end
        if duo and c.duoRageOnly then
            for _, name in ipairs(c.duoRageOnly) do list[#list + 1] = name end
        end
    end
    for _, name in ipairs(c.patterns) do list[#list + 1] = name end
    for _, name in ipairs(c.comboOrder or {}) do list[#list + 1] = name end
    return list
end

local function greedPool()
    local g = P().greed.data
    local list = {}
    for _, name in ipairs(g.patterns) do list[#list + 1] = name end
    for _, name in ipairs(g.comboOrder) do list[#list + 1] = name end
    return list
end

local function fightGuards(kind)
    local list = {}
    for _, e in ipairs(Isaac.FindByType(kind)) do
        local npc = e:ToNPC()
        if npc and not npc:IsDead() and P().isFightEnemy(npc) then list[#list + 1] = npc end
    end
    return list
end

local shownPick = {}   -- GetPtrHash(guard) -> the pick last named

local function show(npc, run, pool)
    local hash = GetPtrHash(npc)
    if not run or not run.picks or not run.last or shownPick[hash] == run.picks then return end
    shownPick[hash] = run.picks
    local shown = 0
    for _, name in ipairs(pool) do
        if run.shown and run.shown[name] then shown = shown + 1 end
    end
    current[hash] = { kind = npc.Type, name = run.last, n = shown, total = #pool, rage = run.rage == true }
    out(string.format("%s: %s (%s, %d/%d seen)", NAMES[npc.Type], run.last, run.rage and "rage" or "calm", shown, #pool))
end

local function watch()
    local greedRuns = P().greed._test.runs()
    for _, npc in ipairs(fightGuards(GREED)) do
        show(npc, greedRuns[GetPtrHash(npc)], greedPool())
    end
    local runs = P().devils._test.runs()
    local duo = #fightGuards(FALLEN) >= 2
    for _, npc in ipairs(fightGuards(FALLEN)) do
        local run = runs[GetPtrHash(npc)]
        show(npc, run, devilPool(FALLEN, run and run.rage, duo))
    end
    for _, npc in ipairs(fightGuards(SATAN)) do
        local run = runs[GetPtrHash(npc)]
        show(npc, run, devilPool(SATAN, run and run.rage, false))
    end
end

ConchBlessing:AddCallback(ModCallbacks.MC_POST_UPDATE, function()
    if not Play.on or not P() or not P()._test then return end
    local player = Isaac.GetPlayer(0)
    local fighting = P()._test.fight() ~= nil
    if fighting and not fightWas then
        player:AddSoulHearts(6)
        out("A fight started: three soul hearts added.")
    elseif fightWas and not fighting then
        lowHealth(player)
        shownPick, current = {}, {}
        out("The fight is over: back on two red hearts and no coins for the next pedestal.")
    end
    fightWas = fighting
    if fighting then watch() end
end)

ConchBlessing:AddCallback(ModCallbacks.MC_POST_RENDER, function()
    if not Play.on then return end
    local lines = { "Plunder play (cb test plunder play stop)" }
    for hash, c in pairs(current) do
        local alive = false
        for _, e in ipairs(Isaac.FindByType(c.kind)) do if GetPtrHash(e) == hash and not e:IsDead() then alive = true end end
        if alive then
            lines[#lines + 1] = string.format("%s: %s  (%s %d/%d)", NAMES[c.kind], c.name, c.rage and "rage" or "calm",
                c.n, c.total)
        end
    end
    local w, h = Isaac.GetScreenWidth(), Isaac.GetScreenHeight()
    for i, line in ipairs(lines) do
        local y = h - 14 * (#lines - i + 1) - 6
        Isaac.RenderText(line, w / 2 - #line * 3, y, 1, 0.9, 0.4, 1)
    end
end)

ConchBlessing:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, function()
    Play.on, shownPick, current, fightWas = false, {}, {}, false
end)

function Play.command(words, player)
    local what = words[3]
    if what == "stop" then
        Play.on, shownPick, current, fightWas = false, {}, {}, false
        out("Play mode off.")
        return
    end
    if what ~= nil then out("Usage: cb test plunder play [stop]"); return end
    if not player then out("Start a run first."); return end
    if not (P() and P().devils and P().greed) then out("The Plunder module is not loaded."); return end
    local id = Isaac.GetItemIdByName("Plunder")
    if id <= 0 then out("Plunder is not registered."); return end
    if player:GetCollectibleNum(id) < 1 then player:AddCollectible(id, 0, false) end
    -- an earlier setup's pedestals still for sale go first
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COLLECTIBLE)) do
        local pickup = e:ToPickup()
        if pickup and pickup.Price ~= 0 then pickup:Remove() end
    end
    lowHealth(player)
    pedestal(CollectibleType.COLLECTIBLE_SAD_ONION, Vector(-140, -70), nil)
    pedestal(CollectibleType.COLLECTIBLE_WOODEN_SPOON, Vector(0, -70), "fallen")
    pedestal(CollectibleType.COLLECTIBLE_MOMS_UNDERWEAR, Vector(140, -70), "satan")
    Play.on, shownPick, current, fightWas = true, {}, {}, false
    out("Left: Greed (15 coins). Middle: two Fallen (two hearts). Right: Satan (two hearts).")
end

Play._test = { devilPool = devilPool }

return Play
