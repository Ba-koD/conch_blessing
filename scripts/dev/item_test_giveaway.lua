local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- 무료 배포 (Giveaway): the lifecycle contract and its cases. The expected
-- numbers are the user's design (2026-11-30), written out here: while a living
-- player holds it, each pickup for sale is given away free with chance 25% per
-- copy, judged once by its own seed the first time it is on sale with a living
-- holder, and the giveaway ends when the room is left (coming back, the item
-- has the engine's own price and is not judged again). Prices are read from
-- real pickups whose price the engine keeps (AutoUpdatePrice), and purchases
-- from the coins and hearts the player really pays.
local S = require("scripts.dev.item_scenarios")
local H = require("scripts.dev.item_test_support")
local C = {}

local function G() return ConchBlessing.giveaway end
local function T() return G()._test end

local FREE = PickupPrice and PickupPrice.PRICE_FREE or -1000
local CHANCE = 0.25
local CERTAIN = 4 -- copies at which every pickup is given away
local FIXTURES = 16

local function give(player, id, copies)
    while player:GetCollectibleNum(id) < copies do player:AddCollectible(id, 0, false) end
    while player:GetCollectibleNum(id) > copies do player:RemoveCollectible(id) end
end

local function requireModule(plan)
    plan.require("Giveaway module ready", function()
        if G() and G()._test then return true, "module loaded" end
        return nil, "module missing"
    end)
end

-- The engine's own coin price for a shop pedestal of `item`.
local function enginePrice(item)
    local config = Isaac.GetItemConfig():GetCollectible(item)
    local price = config and config.ShopPrice
    return (type(price) == "number" and price > 0) and math.floor(price) or 15
end

-- Shop pedestals the engine prices itself (ShopItemId -1, AutoUpdatePrice);
-- with shopItemId -2 they are one-heart deals.
local function spawnFixtures(player, count, shopItemId)
    local room, out = Game():GetRoom(), {}
    for i = 1, count do
        local column, row = (i - 1) % 8, math.floor((i - 1) / 8)
        local position = room:GetCenterPos() + Vector(-210 + column * 60, -90 + row * 80)
        local pickup = Isaac.Spawn(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COLLECTIBLE,
            CollectibleType.COLLECTIBLE_SAD_ONION, position, Vector.Zero, nil):ToPickup()
        pickup.ShopItemId = shopItemId or -1
        pickup.Price = shopItemId == -2 and PickupPrice.PRICE_ONE_HEART or 1
        pickup.AutoUpdatePrice = true
        out[#out + 1] = pickup
    end
    return out
end

-- How many of `list` have their engine price tag hidden (alpha 0), or nil
-- without REPENTOGON's price sprite.
local function hiddenTags(list)
    local hidden = 0
    for _, p in ipairs(list) do
        if type(p.GetPriceSprite) ~= "function" then return nil end
        local ok, sprite = pcall(p.GetPriceSprite, p)
        if not ok or not sprite then return nil end
        if sprite.Color.A == 0 then hidden = hidden + 1 end
    end
    return hidden
end

-- The roll a pickup was judged with this visit (the item counts earlier
-- judgments of the same seed), else its seed's first roll.
local function rollOf(p)
    local value = T().rolled(p)
    if value then return value end
    return T().roll(p.InitSeed)
end

local function removeAll(list)
    for _, pickup in ipairs(list or {}) do
        if pickup and pickup:Exists() then pickup:Remove() end
    end
end

-- Whether every fixture shows the price the design gives it with `copies`
-- held when it was judged: free when its own roll is under the chance, else
-- the engine's price.
local function pricesMatch(list, copies, engine)
    local chance = math.min(1, CHANCE * copies)
    local wrong, free, rows = 0, 0, {}
    for _, pickup in ipairs(list) do
        local want = (copies > 0 and rollOf(pickup) < chance) and FREE or engine
        if pickup.Price == FREE then free = free + 1 end
        if pickup.Price ~= want then
            wrong = wrong + 1
            rows[#rows + 1] = string.format("seed %d: %d (want %d)", pickup.InitSeed, pickup.Price, want)
        end
    end
    return wrong == 0, string.format("%d cop%s, engine price %d: %d of %d free, %d wrong%s", copies,
        copies == 1 and "y" or "ies", engine, free, #list, wrong, #rows > 0 and (" [" .. table.concat(rows, "; ") .. "]") or "")
end

-- A collectible purchase must empty the slot. An active already held would
-- instead be swapped onto the pedestal, so clear that fixture before buying.
local function prepareCollectiblePurchase(player, pickup)
    if not pickup or pickup.Variant ~= PickupVariant.PICKUP_COLLECTIBLE then return end
    local active = player:GetActiveItem(ActiveSlot.SLOT_PRIMARY)
    if active > 0 then player:RemoveCollectible(active, true, ActiveSlot.SLOT_PRIMARY) end
end

-- Walk onto a pickup until it is taken (an emptied pedestal or gone).
local function buy(plan, label, pickupOf)
    plan.act(function(player, ctx)
        ctx.buying = pickupOf(player, ctx)
        prepareCollectiblePurchase(player, ctx.buying)
        ctx.coins0, ctx.hearts0, ctx.max0, ctx.soul0 = player:GetNumCoins(), player:GetHearts(), player:GetMaxHearts(),
            player:GetSoulHearts()
        ctx.held0 = ctx.buying and ctx.buying.Variant == PickupVariant.PICKUP_COLLECTIBLE
            and player:GetCollectibleNum(ctx.buying.SubType) or nil
        ctx.boughtItem = ctx.buying and ctx.buying.SubType
        ctx.boughtPrice = ctx.buying and ctx.buying.Price
    end)
    plan.require(label .. ": something to buy", function(_, ctx)
        if ctx.buying then return true, string.format("%d.%d at price %d", ctx.buying.Variant, ctx.buying.SubType,
            ctx.buying.Price) end
        return nil, "no priced pickup found"
    end)
    plan.waitUntil(function(player, ctx)
        local p = ctx.buying
        local taken = not (p and p:Exists()) or (p.Variant == PickupVariant.PICKUP_COLLECTIBLE and p.SubType == 0)
        if not taken then player.Position = p.Position end
        return taken
    end, 120, label .. ": taken")
    plan.waitUntil(function(player)
        return not (player.QueuedItem and player.QueuedItem.Item), "item held up"
    end, 120, label .. ": hold-up ends")
    plan.act(function(player) player.Position = Game():GetRoom():GetCenterPos() + Vector(0, 140) end)
    plan.wait(3)
end

local function enterRoom(plan, command, roomType, label)
    plan.act(function() Isaac.ExecuteCommand(command) end)
    plan.waitUntil(function() return Game():GetRoom():GetType() == RoomType[roomType] end, 180, label .. " loaded")
    plan.wait(10)
end

local function pricedPickups(filter)
    local out = {}
    for _, e in ipairs(Isaac.GetRoomEntities()) do
        local p = e:ToPickup()
        if p and p.Price ~= 0 and not (p.Variant == PickupVariant.PICKUP_COLLECTIBLE and p.SubType == 0)
            and (not filter or filter(p)) then
            out[#out + 1] = p
        end
    end
    return out
end

-- n copies: every new fixture is given away by its own roll under 25% x n,
-- else it keeps the engine's price; with none every price is the engine's.
C.GIVEAWAY = { stage = function(plan, id, n)
    requireModule(plan)
    plan.act(function(player, ctx)
        ctx.fixtures = spawnFixtures(player, FIXTURES)
        ctx.engine = enginePrice(CollectibleType.COLLECTIBLE_SAD_ONION)
    end)
    plan.wait(4)
    plan.check(n > 0 and string.format("%d cop%s: each new item given away by its own roll (%d%%)", n,
        n == 1 and "y" or "ies", math.floor(math.min(1, CHANCE * n) * 100 + 0.5))
        or "without Giveaway every price is the engine's", function(_, ctx)
        return pricesMatch(ctx.fixtures, n, ctx.engine)
    end)
    plan.act(function(_, ctx) removeAll(ctx.fixtures); ctx.fixtures = nil end)
    plan.wait(2)
end }

-- A pickup that appears while Giveaway is held is judged on its first update
-- and keeps its answer for the rest of the visit.
S.add("GIVEAWAY", "new_spawn", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player, ctx)
        give(player, id, 1)
        ctx.engine = enginePrice(CollectibleType.COLLECTIBLE_SAD_ONION)
    end)
    plan.wait(2)
    plan.act(function(player, ctx) ctx.fixtures = spawnFixtures(player, FIXTURES) end)
    plan.wait(2)
    plan.check("new items are judged on their first updates", function(_, ctx)
        return pricesMatch(ctx.fixtures, 1, ctx.engine)
    end)
    plan.act(function(_, ctx)
        ctx.first = {}
        for i, p in ipairs(ctx.fixtures) do ctx.first[i] = p.Price end
    end)
    plan.wait(60)
    plan.check("each item keeps its answer for the visit", function(_, ctx)
        local changed = 0
        for i, p in ipairs(ctx.fixtures) do if p.Price ~= ctx.first[i] then changed = changed + 1 end end
        return changed == 0, string.format("%d of %d prices changed in 60 updates", changed, #ctx.fixtures)
    end)
    plan.act(function(player, ctx) removeAll(ctx.fixtures); give(player, id, 0) end)
end)

-- Buying: a given-away item costs nothing; one that is not given away costs
-- the engine's full price.
S.add("GIVEAWAY", "buy", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player, ctx)
        give(player, id, CERTAIN)
        player:AddCoins(99)
        ctx.fixtures = spawnFixtures(player, 2)
    end)
    plan.wait(4)
    buy(plan, "a given-away item", function(_, ctx) return ctx.fixtures[1] end)
    plan.check("a given-away item costs nothing and is received", function(player, ctx)
        return ctx.boughtPrice == FREE and player:GetNumCoins() == ctx.coins0
            and player:GetCollectibleNum(ctx.boughtItem) == ctx.held0 + 1,
            string.format("price %d, coins %d -> %d, held %d -> %d", ctx.boughtPrice, ctx.coins0, player:GetNumCoins(),
                ctx.held0, player:GetCollectibleNum(ctx.boughtItem))
    end)
    plan.act(function(player, ctx)
        give(player, id, 1)
        removeAll(ctx.fixtures)
        ctx.fixtures = spawnFixtures(player, FIXTURES)
        ctx.engine = enginePrice(CollectibleType.COLLECTIBLE_SAD_ONION)
    end)
    plan.wait(4)
    buy(plan, "an item not given away", function(_, ctx)
        for _, p in ipairs(ctx.fixtures) do if p.Price > 0 then return p end end
    end)
    plan.check("an item not given away costs the engine's full price", function(player, ctx)
        return ctx.coins0 - player:GetNumCoins() == ctx.engine,
            string.format("paid %d (want %d)", ctx.coins0 - player:GetNumCoins(), ctx.engine)
    end)
    plan.act(function(player, ctx) removeAll(ctx.fixtures); give(player, id, 0) end)
end)

-- Losing every copy mid-visit gives each item the engine's price back at
-- once; holding it again in the same visit gives them away again.
S.add("GIVEAWAY", "loss", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player, ctx)
        give(player, id, CERTAIN)
        ctx.fixtures = spawnFixtures(player, FIXTURES)
        ctx.deals = spawnFixtures(player, 4, -2)
        for i, p in ipairs(ctx.deals) do p.Position = Game():GetRoom():GetCenterPos() + Vector(-90 + i * 40, 90) end
        ctx.engine = enginePrice(CollectibleType.COLLECTIBLE_SAD_ONION)
    end)
    plan.wait(4)
    plan.check("with four copies every item and deal is given away", function(_, ctx)
        local free = 0
        for _, list in ipairs({ ctx.fixtures, ctx.deals }) do
            for _, p in ipairs(list) do if p.Price == FREE then free = free + 1 end end
        end
        return free == #ctx.fixtures + #ctx.deals, string.format("%d of %d free", free, #ctx.fixtures + #ctx.deals)
    end)
    plan.check("their engine price tags are hidden for the FREE! label", function(_, ctx)
        local n = hiddenTags(ctx.fixtures)
        if n == nil then return nil, "no price sprite accessor (REPENTOGON)" end
        local deals = hiddenTags(ctx.deals)
        return n == #ctx.fixtures and deals == #ctx.deals,
            string.format("%d of %d items and %d of %d deals hidden", n, #ctx.fixtures, deals, #ctx.deals)
    end)
    plan.section("GIVEAWAY / loss: FREE! label", "LOOK: every pedestal shows FREE! in gold where its price was")
    plan.act(function() T().resetEvidence() end)
    plan.wait(30)
    plan.check("the FREE! label is drawn on every given-away pickup", function(_, ctx)
        local e = T().evidence()
        local items = #ctx.fixtures + #ctx.deals
        return e.drawn >= items * 20 and e.noFont == 0,
            string.format("%d render calls, %d labels drawn (%d as the picture) over 30 updates for %d pickups,"
                .. " no font %d, price at render %s", e.renders, e.drawn, e.pictures, items, e.noFont, tostring(e.price))
    end)
    plan.check("the label is the FREE! picture, not the fallback font", function()
        local e = T().evidence()
        return e.pictures > 0 and e.pictures == e.drawn,
            string.format("%d of %d labels drawn as the picture (the font stands in until a game restart loads it)",
                e.pictures, e.drawn)
    end)
    plan.act(function(player) give(player, id, 0) end)
    plan.wait(2)
    plan.check("without Giveaway the price tags show again", function(_, ctx)
        local n = hiddenTags(ctx.fixtures)
        if n == nil then return nil, "no price sprite accessor (REPENTOGON)" end
        return n == 0 and hiddenTags(ctx.deals) == 0, string.format("%d items still hidden", n)
    end)
    plan.check("without Giveaway every price is the engine's again", function(_, ctx)
        local ok, detail = pricesMatch(ctx.fixtures, 0, ctx.engine)
        local deals = 0
        for _, p in ipairs(ctx.deals) do if p.Price ~= PickupPrice.PRICE_ONE_HEART then deals = deals + 1 end end
        return ok and deals == 0, detail .. string.format("; %d of %d deals without their one-heart price", deals, #ctx.deals)
    end)
    plan.act(function(player) give(player, id, CERTAIN) end)
    plan.wait(2)
    plan.check("held again in the same visit, they are given away again", function(_, ctx)
        local free = 0
        for _, p in ipairs(ctx.fixtures) do if p.Price == FREE then free = free + 1 end end
        return free == #ctx.fixtures, string.format("%d of %d free", free, #ctx.fixtures)
    end)
    plan.act(function(player, ctx) removeAll(ctx.fixtures); removeAll(ctx.deals); give(player, id, 0) end)
end)

-- The floor's own shop: with four copies every item is given away; leaving
-- and coming back, every item has the engine's price again and is not judged
-- a second time.
local function shopPrices()
    local out, n = {}, 0
    for _, p in ipairs(pricedPickups()) do out[p.InitSeed] = p.Price; n = n + 1 end
    return out, n
end

-- Teleport to a room of the floor, issuing the transition again every 45
-- updates until it lands (one issued right after a run starts can be lost).
local function goToRoom(plan, label, indexOf, isThere)
    plan.act(function(_, ctx) ctx.travel = 0 end)
    plan.waitUntil(function(_, ctx)
        if isThere(ctx) then return true end
        if ctx.travel % 45 == 0 then
            Game():StartRoomTransition(indexOf(ctx), Direction.NO_DIRECTION, RoomTransitionAnim.TELEPORT)
        end
        ctx.travel = ctx.travel + 1
        local level = Game():GetLevel()
        return false, string.format("in room %d (type %d), heading for %d", level:GetCurrentRoomIndex(),
            Game():GetRoom():GetType(), indexOf(ctx))
    end, 240, label)
    plan.wait(10)
end

S.add("GIVEAWAY", "revisit", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player, ctx)
        give(player, id, CERTAIN)
        local level = Game():GetLevel()
        ctx.startRoom = level:GetCurrentRoomIndex()
        ctx.shopRoom = level:QueryRoomTypeIndex(RoomType.ROOM_SHOP, false, RNG(), true)
        local desc = level:GetRoomByIdx(ctx.shopRoom)
        ctx.hasShop = desc and desc.Data and desc.Data.Type == RoomType.ROOM_SHOP
    end)
    plan.require("this floor has a shop", function(_, ctx)
        if ctx.hasShop then return true, "shop at grid " .. ctx.shopRoom end
        return nil, "no shop on this floor"
    end)
    local function inShop() return Game():GetRoom():GetType() == RoomType.ROOM_SHOP end
    goToRoom(plan, "in the floor's shop", function(ctx) return ctx.shopRoom end, inShop)
    plan.act(function(_, ctx) ctx.first, ctx.count = shopPrices() end)
    plan.check("on the first visit every shop item is given away", function(_, ctx)
        local free = 0
        for _, price in pairs(ctx.first) do if price == FREE then free = free + 1 end end
        return ctx.count > 0 and free == ctx.count, string.format("%d of %d free", free, ctx.count)
    end)
    goToRoom(plan, "back in the start room", function(ctx) return ctx.startRoom end,
        function(ctx) return Game():GetLevel():GetCurrentRoomIndex() == ctx.startRoom end)
    goToRoom(plan, "in the shop again", function(ctx) return ctx.shopRoom end, inShop)
    plan.check("coming back, the giveaway is over: the same items, none free", function(_, ctx)
        local now, n = shopPrices()
        local free, missing = 0, 0
        for seed in pairs(ctx.first) do
            if now[seed] == nil then missing = missing + 1 elseif now[seed] == FREE then free = free + 1 end
        end
        return n == ctx.count and missing == 0 and free == 0,
            string.format("%d items before, %d now, %d gone, %d still free", ctx.count, n, missing, free)
    end)
    plan.act(function(player) give(player, id, 0) end)
end)

-- A die reroll (user decision 2026-11-30): a given-away item stays given away
-- for the visit whatever it becomes; one that was not is a new item and is
-- judged by its new seed; leaving and coming back, none is free.
local function roster(list)
    local out = {}
    for i, p in ipairs(list) do
        out[i] = { hash = GetPtrHash(p), seed = p.InitSeed, item = p.SubType, free = p.Price == FREE }
    end
    return out
end

S.add("GIVEAWAY", "reroll", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player, ctx)
        give(player, id, 1)
        ctx.startRoom = Game():GetLevel():GetCurrentRoomIndex()
    end)
    plan.wait(2)
    plan.act(function(player, ctx) ctx.fixtures = spawnFixtures(player, FIXTURES) end)
    plan.wait(3)
    plan.act(function(_, ctx) ctx.before = roster(ctx.fixtures) end)
    plan.require("some fixtures given away and some not", function(_, ctx)
        local free = 0
        for _, r in ipairs(ctx.before) do if r.free then free = free + 1 end end
        if free > 0 and free < #ctx.before then return true, free .. " of " .. #ctx.before .. " free" end
        return nil, free .. " of " .. #ctx.before .. " free (need both kinds)"
    end)
    plan.act(function(player) player:UseActiveItem(CollectibleType.COLLECTIBLE_D6, UseFlag.USE_NOANIM, -1) end)
    plan.wait(4)
    plan.check("D6 rerolled every fixture (new seed on the same pedestal)", function(_, ctx)
        local same, changed = 0, 0
        for i, p in ipairs(ctx.fixtures) do
            if p:Exists() and GetPtrHash(p) == ctx.before[i].hash then
                same = same + 1
                if p.InitSeed ~= ctx.before[i].seed then changed = changed + 1 end
            end
        end
        return same == #ctx.fixtures and changed == #ctx.fixtures,
            string.format("%d of %d on the same pedestal, %d with a new seed", same, #ctx.fixtures, changed)
    end)
    plan.check("an item given away before the reroll is still given away", function(_, ctx)
        local kept, total = 0, 0
        for i, p in ipairs(ctx.fixtures) do
            if ctx.before[i].free then
                total = total + 1
                if p.Price == FREE then kept = kept + 1 end
            end
        end
        return kept == total, string.format("%d of %d still free", kept, total)
    end)
    plan.check("an item that was not given away is judged by its new seed", function(_, ctx)
        local bad, total, free = 0, 0, 0
        for i, p in ipairs(ctx.fixtures) do
            if not ctx.before[i].free then
                total = total + 1
                local want = rollOf(p) < CHANCE
                if p.Price == FREE then free = free + 1 end
                if want ~= (p.Price == FREE) then bad = bad + 1 end
            end
        end
        return bad == 0, string.format("%d rerolled, %d now free, %d against their new roll", total, free, bad)
    end)
    plan.act(function(_, ctx)
        local level = Game():GetLevel()
        ctx.away = level:QueryRoomTypeIndex(RoomType.ROOM_SHOP, false, RNG(), true)
    end)
    goToRoom(plan, "in another room", function(ctx) return ctx.away end,
        function(ctx) return Game():GetLevel():GetCurrentRoomIndex() ~= ctx.startRoom end)
    goToRoom(plan, "back in the start room", function(ctx) return ctx.startRoom end,
        function(ctx) return Game():GetLevel():GetCurrentRoomIndex() == ctx.startRoom end)
    plan.check("coming back, none of the rerolled items is free (and none is judged again)", function()
        local list = pricedPickups(function(p) return p.Variant == PickupVariant.PICKUP_COLLECTIBLE end)
        local free = 0
        for _, p in ipairs(list) do if p.Price == FREE then free = free + 1 end end
        return #list == FIXTURES and free == 0, string.format("%d items back, %d free", #list, free)
    end)
    plan.act(function(player) removeAll(pricedPickups()); give(player, id, 0) end)
end)

-- A die over priced consumables (D20): a die's reroll is no new item (user
-- rule 2026-11-30), so a given-away heart, bomb or key stays given away. The
-- note says whether the engine kept each pickup (pointer) or laid a new one.
S.add("GIVEAWAY", "reroll_d20", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player, ctx)
        give(player, id, CERTAIN)
        local room = Game():GetRoom()
        ctx.goods = {}
        local kinds = { { PickupVariant.PICKUP_HEART, 1 }, { PickupVariant.PICKUP_BOMB, 1 },
            { PickupVariant.PICKUP_KEY, 1 }, { PickupVariant.PICKUP_HEART, 3 }, { PickupVariant.PICKUP_BOMB, 2 },
            { PickupVariant.PICKUP_HEART, 2 } }
        for i, kind in ipairs(kinds) do
            local pickup = Isaac.Spawn(EntityType.ENTITY_PICKUP, kind[1], kind[2],
                room:GetCenterPos() + Vector(-150 + i * 50, -80), Vector.Zero, nil):ToPickup()
            pickup.ShopItemId = -1
            pickup.Price = 1
            pickup.AutoUpdatePrice = true
            ctx.goods[#ctx.goods + 1] = pickup
        end
    end)
    plan.wait(4)
    plan.act(function(_, ctx)
        ctx.before = {}
        for _, p in ipairs(ctx.goods) do
            ctx.before[#ctx.before + 1] = { hash = GetPtrHash(p), seed = p.InitSeed, kind = p.Variant .. "." .. p.SubType,
                pos = p.Position, free = p.Price == FREE }
        end
    end)
    plan.require("every priced consumable is given away", function(_, ctx)
        local free = 0
        for _, r in ipairs(ctx.before) do if r.free then free = free + 1 end end
        if free == #ctx.before then return true, free .. " free" end
        return false, free .. " of " .. #ctx.before .. " free"
    end)
    plan.act(function(player) player:UseActiveItem(CollectibleType.COLLECTIBLE_D20, UseFlag.USE_NOANIM, -1) end)
    plan.wait(6)
    plan.note("what D20 did", function(_, ctx)
        local list = pricedPickups(function(p) return p.Variant ~= PickupVariant.PICKUP_COLLECTIBLE end)
        local hashes, kept, reseeded, rows = {}, 0, 0, {}
        for _, p in ipairs(list) do hashes[GetPtrHash(p)] = p end
        for _, r in ipairs(ctx.before) do
            local p = hashes[r.hash]
            if p then
                kept = kept + 1
                if p.InitSeed ~= r.seed then reseeded = reseeded + 1 end
            end
        end
        for _, p in ipairs(list) do rows[#rows + 1] = string.format("%d.%d price %d", p.Variant, p.SubType, p.Price) end
        return string.format("%d priced consumables before, %d after: %d the same pickup (%d with a new seed), %d new;"
            .. " now [%s]", #ctx.before, #list, kept, reseeded, #list - kept, table.concat(rows, ", "))
    end)
    plan.check("after D20 every priced consumable is still given away", function()
        local list = pricedPickups(function(p) return p.Variant ~= PickupVariant.PICKUP_COLLECTIBLE end)
        local free = 0
        for _, p in ipairs(list) do if p.Price == FREE then free = free + 1 end end
        return #list > 0 and free == #list, string.format("%d of %d free", free, #list)
    end)
    plan.act(function(player) removeAll(pricedPickups()); give(player, id, 0) end)
end)

-- The shop's Restock machine, measured and checked (2026-11-30; widened at the
-- user's request): three real shops with two copies of Giveaway, one item
-- bought in each to empty a slot, then the machine used three times in a row.
-- Each use records what was on sale before (and what was given away) and after
-- (untouched, the same pickup with a new seed, or new pickups), and checks the
-- rule: what the machine lays is new and is given away only by its own roll,
-- and a pickup it left untouched keeps its answer. The machine lays each slot
-- with the same seed every time, so a seed laid again must roll anew.
local function snapshotSale()
    local out = {}
    for _, p in ipairs(pricedPickups()) do
        out[GetPtrHash(p)] = { seed = p.InitSeed, item = p.Variant .. "." .. p.SubType, free = p.Price == FREE }
    end
    return out
end

local function useMachine(plan, label)
    plan.act(function(player, ctx)
        ctx.before = snapshotSale()
        ctx.feed, ctx.changedAt = 0, nil
        if not (ctx.machine and ctx.machine:Exists()) then
            local variant = SlotVariant and SlotVariant.SHOP_RESTOCK_MACHINE or 10
            ctx.machine = Isaac.Spawn(EntityType.ENTITY_SLOT, variant, 0,
                Game():GetRoom():GetCenterPos() + Vector(0, 100), Vector.Zero, nil)
        end
    end)
    plan.wait(5)
    -- Keep feeding the machine (stepping off and on again) until something on
    -- sale changes: a pickup with a new seed or a new pickup.
    plan.waitUntil(function(player, ctx)
        ctx.feed = ctx.feed + 1
        for _, p in ipairs(pricedPickups()) do
            local was = ctx.before[GetPtrHash(p)]
            if not was or was.seed ~= p.InitSeed then
                ctx.changedAt = ctx.feed
                return true
            end
        end
        if ctx.machine and ctx.machine:Exists() then
            local phase = ctx.feed % 40
            player.Position = phase < 20 and (ctx.machine.Position + Vector(0, 12))
                or (Game():GetRoom():GetCenterPos() + Vector(0, -60))
        end
        if player:GetNumCoins() < 10 then player:AddCoins(20) end
        return false, string.format("coins %d, %d updates", player:GetNumCoins(), ctx.feed)
    end, 900, label .. ": the machine changes what is on sale")
    plan.act(function(player) player.Position = Game():GetRoom():GetCenterPos() + Vector(0, -60) end)
    plan.wait(40)
    plan.act(function(_, ctx)
        local nBefore, freeBefore = 0, 0
        for _, was in pairs(ctx.before) do
            nBefore = nBefore + 1
            if was.free then freeBefore = freeBefore + 1 end
        end
        local kept, reseeded, new, freeAfter, bad, wrong, laid = 0, 0, 0, 0, 0, {}, {}
        for _, p in ipairs(pricedPickups()) do
            local was = ctx.before[GetPtrHash(p)]
            local free = p.Price == FREE
            if free then freeAfter = freeAfter + 1 end
            laid[#laid + 1] = string.format("%d.%d seed %d roll %.2f%s", p.Variant, p.SubType, p.InitSeed,
                rollOf(p), free and " free" or "")
            local key = tostring(p.InitSeed)
            ctx.seedRolls[key] = ctx.seedRolls[key] or {}
            table.insert(ctx.seedRolls[key], rollOf(p))
            local want
            if not was then new = new + 1; want = rollOf(p) < CHANCE * 2
            elseif was.seed == p.InitSeed then kept = kept + 1; want = was.free
            elseif was.free then reseeded = reseeded + 1; want = true
            else reseeded = reseeded + 1; want = rollOf(p) < CHANCE * 2 end
            if want ~= free then
                bad = bad + 1
                wrong[#wrong + 1] = string.format("%d.%d price %d", p.Variant, p.SubType, p.Price)
            end
        end
        ctx.uses, ctx.bad, ctx.laid = ctx.uses + 1, ctx.bad + bad, ctx.laid + new + reseeded
        ctx.freeReplaced = ctx.freeReplaced + freeBefore
        ctx.rows[#ctx.rows + 1] = string.format("%s: after %d updates, %d on sale (%d free) -> %d untouched, %d same pickup"
            .. " new seed, %d new (%d free) [%s]%s", label, ctx.changedAt or -1, nBefore, freeBefore, kept, reseeded, new,
            freeAfter, table.concat(laid, ", "), bad > 0 and (" AGAINST THE RULE [" .. table.concat(wrong, "; ") .. "]") or "")
    end)
end

S.add("GIVEAWAY", "restock_machine", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player, ctx)
        give(player, id, 2)
        player:AddCoins(99)
        ctx.rows, ctx.uses, ctx.bad, ctx.laid, ctx.freeReplaced, ctx.seedRolls = {}, 0, 0, 0, 0, {}
    end)
    for shop = 1, 3 do
        enterRoom(plan, "goto s.shop", "ROOM_SHOP", "shop " .. shop)
        plan.act(function(_, ctx) ctx.machine = nil end)
        buy(plan, "shop " .. shop .. ": an item that empties a slot", function(player)
            player:AddCoins(99)
            return pricedPickups(function(p) return p.Variant == PickupVariant.PICKUP_COLLECTIBLE end)[1]
                or pricedPickups()[1]
        end)
        for use = 1, 3 do useMachine(plan, string.format("shop %d use %d", shop, use)) end
    end
    plan.note("what the machine did each time", function(_, ctx) return table.concat(ctx.rows, " | ") end)
    plan.check("everything the machine laid is given away only by its own roll", function(_, ctx)
        if ctx.laid == 0 then return nil, "the machine changed nothing on sale" end
        return ctx.bad == 0, string.format("%d uses, %d pickups laid, %d free items replaced, %d against the rule",
            ctx.uses, ctx.laid, ctx.freeReplaced, ctx.bad)
    end)
    -- The machine lays a slot with the same seed every time; each new pickup on
    -- it must still roll anew.
    plan.check("a seed the machine lays again is rolled anew each time", function(_, ctx)
        local repeated, same = 0, 0
        for _, rolls in pairs(ctx.seedRolls) do
            if #rolls >= 2 then
                repeated = repeated + 1
                local seen = {}
                for _, value in ipairs(rolls) do
                    if seen[value] then same = same + 1 end
                    seen[value] = true
                end
            end
        end
        if repeated == 0 then return nil, "no seed was laid twice" end
        return same == 0, string.format("%d seeds laid more than once, %d repeated rolls", repeated, same)
    end)
    plan.act(function(player, ctx)
        if ctx.machine and ctx.machine:Exists() then ctx.machine:Remove() end
        give(player, id, 0)
    end)
end)

-- A Restock refill is a new item with its own seed, judged by its own roll,
-- and when it is not given away it costs the engine's (raised) price.
S.add("GIVEAWAY", "restock", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player)
        give(player, id, 1)
        player:AddCollectible(CollectibleType.COLLECTIBLE_RESTOCK, 0, false)
        player:AddCoins(99)
    end)
    enterRoom(plan, "goto s.shop", "ROOM_SHOP", "shop")
    plan.act(function(_, ctx)
        ctx.seeds = {}
        for _, p in ipairs(pricedPickups()) do ctx.seeds[p.InitSeed] = true end
    end)
    -- not a heart: at full health the engine never sells one
    buy(plan, "a shop item with Restock held", function()
        return pricedPickups(function(p)
            return p.Variant ~= PickupVariant.PICKUP_HEART and (p.Price > 0 or p.Price == FREE)
        end)[1]
    end)
    plan.wait(30)
    plan.act(function(_, ctx)
        ctx.refills = {}
        for _, p in ipairs(pricedPickups()) do
            if not ctx.seeds[p.InitSeed] then ctx.refills[#ctx.refills + 1] = p end
        end
    end)
    plan.check("a refill is judged by its own new seed", function(_, ctx)
        local bad = 0
        for _, p in ipairs(ctx.refills) do
            if (rollOf(p) < CHANCE) ~= (p.Price == FREE) then bad = bad + 1 end
        end
        return #ctx.refills > 0 and bad == 0, string.format("%d refills, %d against their roll", #ctx.refills, bad)
    end)
    plan.act(function(player, ctx)
        ctx.withGiveaway = {}
        for _, p in ipairs(ctx.refills) do ctx.withGiveaway[#ctx.withGiveaway + 1] = p.Price end
        give(player, id, 0)
    end)
    plan.wait(2)
    plan.check("a refill not given away has the engine's own (raised) price, before and after", function(_, ctx)
        local rows, bad = {}, 0
        for i, p in ipairs(ctx.refills) do
            local had, engine = ctx.withGiveaway[i], p.Price
            if engine == FREE or (had ~= FREE and had ~= engine) then bad = bad + 1 end
            rows[#rows + 1] = tostring(had) .. " with / " .. engine .. " without"
        end
        return #ctx.refills > 0 and bad == 0, table.concat(rows, ", ")
    end)
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_RESTOCK) end)
end)

-- Restock refills of every kind (user report 2026-11-30: some refills did not
-- work; the user asked for tests as varied as possible). Four real shops with
-- Restock held and two copies of Giveaway: every slot is bought twice in turn
-- (what was there, then what filled its place), and each time the pickup that
-- fills the slot is recorded (the same pickup or a new one, its seed, its kind,
-- whether the purchase callback ran) and checked against the rule: a refill is
-- a new item, given away only by its own roll, whatever was bought there.
local function onSaleAt(position)
    for _, p in ipairs(pricedPickups()) do
        if p.Position:Distance(position) < 12 then return p end
    end
end

local purchases = { on = false, list = {} }
if ModCallbacks and ModCallbacks.MC_POST_PICKUP_SHOP_PURCHASE then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_PICKUP_SHOP_PURCHASE, function(_, pickup)
        if purchases.on then purchases.list[#purchases.list + 1] = GetPtrHash(pickup) end
    end)
end

-- Buy what is on sale at a slot if the player can (a full player cannot take
-- a heart): the pickup is gone, emptied, or turned into another item.
local function tryBuy(plan, label, slotOf)
    plan.act(function(player, ctx)
        player:AddCoins(99)
        player:AddKeys(5)
        -- Leave a full heart of room for a heart purchase but enough health
        -- to survive troll bombs released by purchased grab bags.
        player:AddMaxHearts(12 - player:GetMaxHearts())
        player:AddHearts(10 - player:GetHearts())
        local slot = slotOf(ctx)
        local p = slot and onSaleAt(slot)
        prepareCollectiblePurchase(player, p)
        ctx.was = p and { pickup = p, hash = GetPtrHash(p), seed = p.InitSeed, variant = p.Variant, subtype = p.SubType,
            free = p.Price == FREE, price = p.Price, slot = slot } or nil
        ctx.tries, purchases.list, purchases.on = 0, {}, true
    end)
    plan.waitUntil(function(player, ctx)
        local was = ctx.was
        if not was then return true end
        ctx.tries = ctx.tries + 1
        local p = was.pickup
        local taken = not p:Exists() or (p.Variant == PickupVariant.PICKUP_COLLECTIBLE and p.SubType == 0)
            or p.InitSeed ~= was.seed or p.Variant ~= was.variant or p.SubType ~= was.subtype
        if taken then was.taken = true; return true end
        if ctx.tries > 90 then was.taken = false; return true end
        player.Position = p.Position
        return false
    end, 100, label)
    plan.waitUntil(function(player)
        return not (player.QueuedItem and player.QueuedItem.Item), "item held up"
    end, 120, label .. ": hold-up ends")
    plan.act(function(player, ctx)
        player.Position = Game():GetRoom():GetCenterPos() + Vector(0, 140)
        ctx.refillWait = 0
    end)
    -- A refill may come a while after the purchase: wait for one (or 150 updates).
    plan.waitUntil(function(_, ctx)
        if not (ctx.was and ctx.was.taken) then return true end
        ctx.refillWait = ctx.refillWait + 1
        local p = onSaleAt(ctx.was.slot)
        return (p ~= nil and ctx.refillWait >= 3) or ctx.refillWait >= 150
    end, 160, label .. ": refill")
    plan.act(function(_, ctx)
        purchases.on = false
        local was = ctx.was
        if not was then return end
        local kind = string.format("%d.%d%s", was.variant, was.subtype, was.free and "(free)" or "")
        if not was.taken then
            ctx.rows[#ctx.rows + 1] = kind .. " not bought"
            return
        end
        local bought = false
        for _, hash in ipairs(purchases.list) do if hash == was.hash then bought = true end end
        local p = onSaleAt(was.slot)
        if not p then
            ctx.rows[#ctx.rows + 1] = kind .. " -> nothing on sale"
            return
        end
        ctx.refills = ctx.refills + 1
        local free, want = p.Price == FREE, rollOf(p) < CHANCE * G().copiesHeld()
        if free ~= want then ctx.bad = ctx.bad + 1 end
        if was.free and free then ctx.freeAfterFree = ctx.freeAfterFree + 1 end
        if p.Variant ~= PickupVariant.PICKUP_COLLECTIBLE then ctx.consumables = ctx.consumables + 1 end
        ctx.rows[#ctx.rows + 1] = string.format("%s -> %d.%d %s pickup, %s seed, price %d, after %d updates, purchase"
            .. " %s%s", kind, p.Variant, p.SubType, GetPtrHash(p) == was.hash and "same" or "new",
            p.InitSeed == was.seed and "same" or "new", p.Price, ctx.refillWait, bought and "seen" or "unseen",
            free ~= want and " AGAINST ITS ROLL" or "")
    end)
end

S.add("GIVEAWAY", "restock_kinds", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player, ctx)
        give(player, id, 2)
        player:AddCollectible(CollectibleType.COLLECTIBLE_RESTOCK, 0, false)
        player:AddMaxHearts(12 - player:GetMaxHearts())
        ctx.rows, ctx.bad, ctx.refills, ctx.freeAfterFree, ctx.consumables = {}, 0, 0, 0, 0
    end)
    for shop = 1, 4 do
        enterRoom(plan, "goto s.shop", "ROOM_SHOP", "shop " .. shop)
        plan.act(function(_, ctx)
            ctx.slots = {}
            for _, p in ipairs(pricedPickups()) do ctx.slots[#ctx.slots + 1] = p.Position end
            ctx.rows[#ctx.rows + 1] = string.format("[shop %d: %d slots]", shop, #ctx.slots)
        end)
        for round = 1, 8 do
            tryBuy(plan, string.format("shop %d purchase %d", shop, round), function(ctx)
                if #ctx.slots == 0 then return nil end
                return ctx.slots[(round - 1) % #ctx.slots + 1]
            end)
        end
    end
    plan.note("what each purchase left in its place", function(_, ctx) return table.concat(ctx.rows, " | ") end)
    plan.check("every refill is given away only by its own roll", function(_, ctx)
        return ctx.refills > 0 and ctx.bad == 0, string.format("%d refills (%d consumables), %d against their roll, %d"
            .. " free after a free item", ctx.refills, ctx.consumables, ctx.bad, ctx.freeAfterFree)
    end)
    plan.act(function(player)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_RESTOCK)
        give(player, id, 0)
    end)
end)

-- D100 over a real shop (collectibles and consumables at once). D100 also
-- rerolls what the player holds (measured 2026-11-30: Giveaway itself was
-- rerolled away), so afterwards nothing is given away; with Giveaway given
-- back in the same visit, what was given away is given away again and what
-- was not follows its new seed, whatever kind it became.
S.add("GIVEAWAY", "reroll_d100", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player) give(player, id, 2) end)
    enterRoom(plan, "goto s.shop", "ROOM_SHOP", "shop")
    plan.act(function(_, ctx)
        ctx.before = {}
        for _, p in ipairs(pricedPickups()) do
            ctx.before[GetPtrHash(p)] = { seed = p.InitSeed, kind = p.Variant .. "." .. p.SubType, free = p.Price == FREE }
        end
    end)
    plan.act(function(player) player:UseActiveItem(CollectibleType.COLLECTIBLE_D100, UseFlag.USE_NOANIM, -1) end)
    plan.wait(6)
    plan.check("D100 rerolled Giveaway away too, and then nothing is given away", function(player)
        local free = 0
        for _, p in ipairs(pricedPickups()) do if p.Price == FREE then free = free + 1 end end
        return player:GetCollectibleNum(id) == 0 and free == 0,
            string.format("Giveaway held %d, %d items free", player:GetCollectibleNum(id), free)
    end)
    plan.act(function(player) give(player, id, 2) end)
    plan.wait(4)
    plan.check("given back: the given-away stay free, the rest follow their new seeds", function(_, ctx)
        local rows, bad, n = {}, 0, 0
        for _, p in ipairs(pricedPickups()) do
            n = n + 1
            local was = ctx.before[GetPtrHash(p)]
            local want
            if was and was.free then want = true
            elseif was and was.seed == p.InitSeed then want = false
            else want = rollOf(p) < 2 * CHANCE end
            local free = p.Price == FREE
            if free ~= want then bad = bad + 1 end
            rows[#rows + 1] = string.format("%s%s -> %d.%d %s, %s%s", was and was.kind or "new",
                was and was.free and "(free)" or "", p.Variant, p.SubType,
                was and (was.seed == p.InitSeed and "same seed" or "new seed") or "new pickup",
                free and "free" or ("price " .. p.Price), free ~= want and " AGAINST THE RULE" or "")
        end
        return n > 0 and bad == 0, string.format("%d items, %d against the rule: %s", n, bad, table.concat(rows, " | "))
    end)
    plan.act(function(player) give(player, id, 0) end)
end)

-- A real devil room with four copies: every deal is given away, taking one
-- costs no health, and it still counts as a deal.
S.add("GIVEAWAY", "devil", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player)
        give(player, id, CERTAIN)
        player:AddMaxHearts(12 - player:GetMaxHearts())
        player:AddHearts(24)
    end)
    enterRoom(plan, "goto s.devil", "ROOM_DEVIL", "devil room")
    plan.check("every deal is given away", function()
        local list, free = pricedPickups(), 0
        for _, p in ipairs(list) do if p.Price == FREE then free = free + 1 end end
        return #list > 0 and free == #list, string.format("%d of %d deals free", free, #list)
    end)
    plan.act(function(_, ctx)
        local game = Game()
        local ok, deals = pcall(game.GetDevilRoomDeals, game)
        ctx.deals0 = ok and deals or nil
    end)
    buy(plan, "a free deal", function() return pricedPickups(function(p) return p.Variant == PickupVariant.PICKUP_COLLECTIBLE end)[1] end)
    -- The item taken may give health of its own, so the deal is checked for
    -- taking none: no heart count went down.
    plan.check("a free deal costs no health and is received", function(player, ctx)
        return player:GetMaxHearts() >= ctx.max0 and player:GetHearts() >= ctx.hearts0
            and player:GetSoulHearts() >= ctx.soul0 and player:GetCollectibleNum(ctx.boughtItem) == ctx.held0 + 1,
            string.format("max %d -> %d, red %d -> %d, soul %d -> %d, held %d -> %d", ctx.max0, player:GetMaxHearts(),
                ctx.hearts0, player:GetHearts(), ctx.soul0, player:GetSoulHearts(), ctx.held0,
                player:GetCollectibleNum(ctx.boughtItem))
    end)
    -- The engine counts a free deal as a deal (measured 2026-11-30 with cb test
    -- shop_price), which the user kept: it lowers the angel room chance.
    plan.check("a free deal still counts as a devil deal", function(_, ctx)
        local game = Game()
        local ok, deals = pcall(game.GetDevilRoomDeals, game)
        if not ok or ctx.deals0 == nil then return nil, "Game:GetDevilRoomDeals unavailable" end
        return deals == ctx.deals0 + 1, string.format("deals taken %d -> %d", ctx.deals0, deals)
    end)
    plan.act(function(player) give(player, id, 0) end)
end)

return C
