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
-- While it is on, each guard shows every pattern it has before it repeats any:
-- the calm ones first, and once he is under half health (his rage) every rage
-- pattern, the rage-only ones first, then he picks at random as usual. Rests
-- are kept. Fighting needs low health (a heart deal that leaves enough is just
-- paid), so a fight's start adds three soul hearts and its end puts the
-- player back on two red hearts and no coins for the next pedestal. The pattern
-- running is written at the bottom of the screen.

local Play = { on = false }

local GREED, FALLEN, SATAN = EntityType.ENTITY_GREED or 50, EntityType.ENTITY_FALLEN or 81,
    EntityType.ENTITY_SATAN or 84
local NAMES = { [GREED] = "Greed", [FALLEN] = "Fallen", [SATAN] = "Satan" }

local seen = {}       -- GetPtrHash(guard) -> { rage = bool, names = { name = true } }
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

local function nextUnseen(hash, rage, pool)
    local s = seen[hash]
    if not s or s.rage ~= rage then
        s = { rage = rage, names = {} }
        seen[hash] = s
    end
    local shown = 0
    for _, name in ipairs(pool) do if s.names[name] then shown = shown + 1 end end
    for _, name in ipairs(pool) do
        if not s.names[name] then
            s.names[name] = true
            return name, shown + 1, #pool
        end
    end
    return nil, shown, #pool
end

local function fightGuards(kind)
    local list = {}
    for _, e in ipairs(Isaac.FindByType(kind)) do
        local npc = e:ToNPC()
        if npc and not npc:IsDead() and P().isFightEnemy(npc) then list[#list + 1] = npc end
    end
    return list
end

local function idle(run, frame)
    return run and run.pattern == nil and run.linkTo == nil and run.waitFor == nil and run.forced == nil
        and not run.hold and frame + 1 >= (run.restUntil or 0)
end

local function show(npc, run, name, n, total)
    current[GetPtrHash(npc)] = { kind = npc.Type, name = name, n = n, total = total, rage = run.rage == true }
    out(string.format("%s: %s (%s %d/%d)", NAMES[npc.Type], name, run.rage and "rage" or "calm", n, total))
end

local function drive(frame)
    -- Greed
    local greedRuns = P().greed._test.runs()
    for _, npc in ipairs(fightGuards(GREED)) do
        local run = greedRuns[GetPtrHash(npc)]
        if idle(run, frame) then
            local name, n, total = nextUnseen(GetPtrHash(npc), run.rage == true, greedPool())
            if name then
                run.forced = name
                show(npc, run, name, n, total)
            end
        end
    end
    -- the Fallen: the leader picks for both
    local D = P().devils
    local runs = D._test.runs()
    local fallens = D._test.bound().fallens()
    local duo = #fallens >= 2
    local lead = fallens[1]
    if lead then
        local run = runs[GetPtrHash(lead)]
        local partner = duo and runs[GetPtrHash(fallens[2])] or nil
        local partnerFree = not duo or (partner and partner.pattern == nil and partner.waitFor == nil)
        if idle(run, frame) and partnerFree then
            local name, n, total = nextUnseen(GetPtrHash(lead), run.rage == true, devilPool(FALLEN, run.rage, duo))
            if name then
                run.forced = name
                show(lead, run, name, n, total)
            end
        end
    end
    -- Satan, once he has stood up
    for _, npc in ipairs(fightGuards(SATAN)) do
        local run = runs[GetPtrHash(npc)]
        if run and run.awake and idle(run, frame) then
            local name, n, total = nextUnseen(GetPtrHash(npc), run.rage == true, devilPool(SATAN, run.rage, false))
            if name then
                run.forced = name
                show(npc, run, name, n, total)
            end
        end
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
        seen, current = {}, {}
        out("The fight is over: back on two red hearts and no coins for the next pedestal.")
    end
    fightWas = fighting
    if fighting then drive(Game():GetFrameCount()) end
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
    Play.on, seen, current, fightWas = false, {}, {}, false
end)

function Play.command(words, player)
    local what = words[3]
    if what == "stop" then
        Play.on, seen, current, fightWas = false, {}, {}, false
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
    Play.on, seen, current, fightWas = true, {}, {}, false
    out("Left: Greed (15 coins). Middle: two Fallen (two hearts). Right: Satan (two hearts).")
end

Play._test = { seen = function() return seen end, nextUnseen = nextUnseen, devilPool = devilPool }

return Play
