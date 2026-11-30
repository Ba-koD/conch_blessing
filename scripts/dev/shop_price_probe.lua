local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- cb test shop_price: a measurement, not a check of this mod. It records how
-- the engine prices shop items and deals, to design Giveaway (Steam Sale's
-- Magic Conch answer): whether AutoUpdatePrice recomputes a price on every
-- update (so a price written after the update is never compounded), what Steam
-- Sale does to a price, which pickups REPENTOGON's MC_GET_SHOP_ITEM_PRICE sees,
-- what PRICE_FREE shows and charges, and whether a free devil deal still counts
-- as a deal (event counter, deal count, angel chance, state flags).
local TestBench = require("scripts.dev.test_bench")
local H = require("scripts.dev.item_test_support")

local C = CollectibleType
local probe = { on = false, free = {}, half = {}, trail = {}, rgonFree = false, calls = {}, callCount = 0,
    purchases = {} }

local function try(fn, ...)
    local ok, value = pcall(fn, ...)
    if ok then return value end
    return "n/a"
end

ConchBlessing:AddCallback(ModCallbacks.MC_POST_PICKUP_UPDATE, function(_, pickup)
    if not probe.on then return end
    local hash = GetPtrHash(pickup)
    if probe.free[hash] then pickup.Price = PickupPrice.PRICE_FREE end
    if probe.half[hash] then
        if pickup.Price > 0 then pickup.Price = math.max(1, math.floor(pickup.Price / 2)) end
        local trail = probe.trail[hash] or {}
        trail[#trail + 1] = pickup.Price
        probe.trail[hash] = trail
    end
end)

if ModCallbacks.MC_GET_SHOP_ITEM_PRICE then
    ConchBlessing:AddCallback(ModCallbacks.MC_GET_SHOP_ITEM_PRICE, function(_, variant, subtype, shopItemId, price)
        if not probe.on then return end
        probe.callCount = probe.callCount + 1
        local key = string.format("v%s id%s p%s", tostring(variant), tostring(shopItemId), tostring(price))
        probe.calls[key] = (probe.calls[key] or 0) + 1
        if probe.rgonFree then return PickupPrice.PRICE_FREE end
    end)
end

-- Every pickup created while measuring: pointer, seed and price at init.
ConchBlessing:AddCallback(ModCallbacks.MC_POST_PICKUP_INIT, function(_, pickup)
    if not probe.on or not probe.inits then return end
    probe.inits[#probe.inits + 1] = string.format("%d.%d ptr=%d seed=%d price=%d shopId=%d", pickup.Variant,
        pickup.SubType, GetPtrHash(pickup), pickup.InitSeed, pickup.Price, pickup.ShopItemId)
end)

if ModCallbacks.MC_POST_PICKUP_SHOP_PURCHASE then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_PICKUP_SHOP_PURCHASE, function(_, pickup, player, spent)
        if not probe.on then return end
        probe.purchases[#probe.purchases + 1] = string.format("%d.%d price=%d spent=%s", pickup.Variant, pickup.SubType,
            pickup.Price, tostring(spent))
    end)
end

local function priceSprite(pickup)
    local sprite = try(pickup.GetPriceSprite, pickup)
    if type(sprite) ~= "userdata" then return tostring(sprite) end
    return string.format("%s/%s/%s", tostring(try(sprite.GetFilename, sprite)), tostring(try(sprite.GetAnimation, sprite)),
        tostring(try(sprite.GetFrame, sprite)))
end

local function describe(pickup)
    if not (pickup and pickup:Exists()) then return "gone" end
    return string.format("%d.%d price=%d auto=%s shopId=%d shop=%s sprite=%s", pickup.Variant, pickup.SubType,
        pickup.Price, tostring(pickup.AutoUpdatePrice), pickup.ShopItemId, tostring(try(pickup.IsShopItem, pickup)),
        priceSprite(pickup))
end

local function flags(enum, get)
    local out = {}
    for name, value in pairs(enum or {}) do
        local upper = tostring(name)
        if type(value) == "number" and (upper:find("DEVIL") or upper:find("ANGEL") or upper:find("DEAL")
            or upper:find("SATAN")) then
            local on = try(get, value)
            if on == true then out[#out + 1] = upper end
        end
    end
    table.sort(out)
    return #out > 0 and table.concat(out, ",") or "none"
end

local function counters(player)
    local game, level = Game(), Game():GetLevel()
    local pgd = Isaac.GetPersistentGameData and try(Isaac.GetPersistentGameData)
    local devilCounter, angelCounter = "n/a", "n/a"
    if type(pgd) == "userdata" and EventCounter then
        devilCounter = try(pgd.GetEventCounter, pgd, EventCounter.DEVIL_DEALS_TAKEN)
        angelCounter = try(pgd.GetEventCounter, pgd, EventCounter.ANGEL_DEALS_TAKEN)
    end
    return string.format("devilCounter=%s angelCounter=%s GetDevilRoomDeals=%s angelChance=%s gameFlags=%s"
        .. " levelFlags=%s hearts=%d/%d soul=%d coins=%d", tostring(devilCounter), tostring(angelCounter),
        tostring(try(game.GetDevilRoomDeals, game)), tostring(try(level.GetAngelRoomChance, level)),
        flags(GameStateFlag, function(f) return game:GetStateFlag(f) end),
        flags(LevelStateFlag, function(f) return level:GetStateFlag(f) end),
        player:GetHearts(), player:GetMaxHearts(), player:GetSoulHearts(), player:GetNumCoins())
end

local function spawnItem(player, offset, shopItemId, price)
    local room = Game():GetRoom()
    local pickup = Isaac.Spawn(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COLLECTIBLE, C.COLLECTIBLE_SAD_ONION,
        room:GetCenterPos() + offset, Vector.Zero, nil):ToPickup()
    pickup.ShopItemId = shopItemId
    pickup.Price = price
    pickup.AutoUpdatePrice = true
    return pickup
end

local function callSummary()
    local keys = {}
    for key in pairs(probe.calls) do keys[#keys + 1] = key end
    table.sort(keys)
    local out = {}
    for _, key in ipairs(keys) do out[#out + 1] = key .. " x" .. probe.calls[key] end
    return string.format("%d calls: %s", probe.callCount, #out > 0 and table.concat(out, "; ") or "none")
end

local function resetCalls() probe.calls, probe.callCount = {}, 0 end

-- Walk the player onto a pickup and wait until it is taken (or 60 updates).
local function buy(plan, label, pickupOf)
    plan.act(function(player, ctx)
        ctx.buyTarget = pickupOf(ctx)
        ctx.before = counters(player)
        probe.purchases = {}
        if ctx.buyTarget and ctx.buyTarget:Exists() then player.Position = ctx.buyTarget.Position end
    end)
    plan.waitUntil(function(player, ctx)
        local p = ctx.buyTarget
        if p and p:Exists() and p.Variant == PickupVariant.PICKUP_COLLECTIBLE and p.SubType ~= 0 then
            player.Position = p.Position
        end
        return not (p and p:Exists()) or (p.Variant == PickupVariant.PICKUP_COLLECTIBLE and p.SubType == 0)
    end, 90, label .. ": taken")
    plan.wait(40)
    plan.note(label, function(player, ctx)
        return string.format("before [%s] after [%s] purchase callbacks [%s] queued=%s", ctx.before, counters(player),
            table.concat(probe.purchases, "; "), tostring(player.QueuedItem and player.QueuedItem.Item ~= nil))
    end)
    plan.act(function(player)
        player.Position = Game():GetRoom():GetCenterPos() + Vector(0, 120)
    end)
    plan.wait(5)
end

local function listRoom(plan, label)
    plan.note(label, function()
        local rows = {}
        for _, e in ipairs(Isaac.GetRoomEntities()) do
            local p = e:ToPickup()
            if p and p.Price ~= 0 then rows[#rows + 1] = describe(p) end
        end
        return #rows .. " priced pickups: " .. table.concat(rows, " | ")
    end)
end

local function firstPriced(variantWanted, avoid)
    for _, e in ipairs(Isaac.GetRoomEntities()) do
        local p = e:ToPickup()
        if p and p.Price ~= 0 and (not variantWanted or p.Variant == variantWanted)
            and not (avoid and avoid[GetPtrHash(p)]) and not (p.Variant == PickupVariant.PICKUP_COLLECTIBLE and p.SubType == 0) then
            return p
        end
    end
end

TestBench.register({
    command = "cb test shop_price", tag = "ShopPrice", restartCommand = "restart 0",
    duration = "about a minute (a measurement)", cleanup = function(ctx)
        probe.on, probe.free, probe.half, probe.trail, probe.rgonFree = false, {}, {}, {}, false
        return H.cleanup(ctx)
    end,
    build = function(plan)
        plan.section("shop_price / fixtures in the start room")
        plan.act(function(player, ctx)
            probe.on = true
            probe.free, probe.half, probe.trail, probe.rgonFree = {}, {}, {}, false
            player:AddCoins(99)
            player:AddMaxHearts(12 - player:GetMaxHearts())
            player:AddHearts(24)
            ctx.shop = spawnItem(player, Vector(-80, 0), -1, 1)
            ctx.deal = spawnItem(player, Vector(80, 0), -2, PickupPrice.PRICE_ONE_HEART)
            resetCalls()
        end)
        plan.wait(4)
        plan.note("fresh fixtures", function(_, ctx)
            return "shop: " .. describe(ctx.shop) .. " || deal: " .. describe(ctx.deal)
        end)
        plan.note("MC_GET_SHOP_ITEM_PRICE over 4 updates", function()
            return ModCallbacks.MC_GET_SHOP_ITEM_PRICE and callSummary() or "callback missing"
        end)
        plan.act(function(_, ctx) ctx.shop.Price = 3; resetCalls() end)
        plan.wait(1)
        plan.note("one update after writing 3 into the shop price", function(_, ctx) return describe(ctx.shop) end)
        plan.wait(1)
        plan.note("two updates after", function(_, ctx) return describe(ctx.shop) end)
        plan.act(function(player) player:AddCollectible(C.COLLECTIBLE_STEAM_SALE, 0, false) end)
        plan.wait(3)
        plan.note("one Steam Sale", function(_, ctx) return "shop: " .. describe(ctx.shop) .. " || deal: " .. describe(ctx.deal) end)
        plan.act(function(player) player:AddCollectible(C.COLLECTIBLE_STEAM_SALE, 0, false) end)
        plan.wait(3)
        plan.note("two Steam Sales", function(_, ctx) return "shop: " .. describe(ctx.shop) end)
        plan.act(function(player)
            player:RemoveCollectible(C.COLLECTIBLE_STEAM_SALE)
            player:RemoveCollectible(C.COLLECTIBLE_STEAM_SALE)
        end)
        plan.wait(3)
        plan.note("Steam Sales removed", function(_, ctx) return "shop: " .. describe(ctx.shop) end)
        plan.act(function(player)
            player:GetEffects():AddCollectibleEffect(C.COLLECTIBLE_STEAM_SALE, false)
        end)
        plan.wait(3)
        plan.note("Steam Sale as a temporary effect only", function(_, ctx) return "shop: " .. describe(ctx.shop) end)
        plan.act(function(player)
            player:GetEffects():RemoveCollectibleEffect(C.COLLECTIBLE_STEAM_SALE, -1)
        end)
        plan.wait(3)

        plan.section("shop_price / PRICE_FREE written after every update")
        plan.act(function(_, ctx)
            probe.free[GetPtrHash(ctx.shop)] = true
            probe.free[GetPtrHash(ctx.deal)] = true
        end)
        plan.wait(3)
        plan.note("free", function(_, ctx) return "shop: " .. describe(ctx.shop) .. " || deal: " .. describe(ctx.deal) end)
        plan.act(function(_, ctx)
            probe.free[GetPtrHash(ctx.shop)] = nil
            probe.free[GetPtrHash(ctx.deal)] = nil
        end)
        plan.wait(1)
        plan.note("one update after stopping", function(_, ctx)
            return "shop: " .. describe(ctx.shop) .. " || deal: " .. describe(ctx.deal)
        end)

        plan.section("shop_price / halving after every update (compounds unless recomputed)")
        plan.act(function(_, ctx) probe.half[GetPtrHash(ctx.shop)] = true end)
        plan.wait(10)
        plan.note("price trail", function(_, ctx)
            local trail = probe.trail[GetPtrHash(ctx.shop)] or {}
            return table.concat(trail, ",") .. " now " .. describe(ctx.shop)
        end)
        plan.act(function(_, ctx) probe.half[GetPtrHash(ctx.shop)] = nil end)
        plan.wait(2)

        plan.section("shop_price / MC_GET_SHOP_ITEM_PRICE returning PRICE_FREE")
        plan.act(function() probe.rgonFree = true; resetCalls() end)
        plan.wait(3)
        plan.note("both fixtures", function(_, ctx)
            return "shop: " .. describe(ctx.shop) .. " || deal: " .. describe(ctx.deal) .. " || " .. callSummary()
        end)
        plan.act(function() probe.rgonFree = false end)
        plan.wait(2)

        plan.section("shop_price / buying a free deal, then a paid deal (start room)")
        plan.act(function(_, ctx) probe.free[GetPtrHash(ctx.deal)] = true end)
        plan.wait(2)
        buy(plan, "free deal (start room)", function(ctx) return ctx.deal end)
        plan.act(function(player, ctx)
            ctx.deal2 = spawnItem(player, Vector(80, 0), -2, PickupPrice.PRICE_ONE_HEART)
        end)
        plan.wait(4)
        buy(plan, "paid deal (start room)", function(ctx) return ctx.deal2 end)
        plan.act(function(_, ctx) probe.free[GetPtrHash(ctx.shop)] = true end)
        plan.wait(2)
        buy(plan, "free shop item (start room)", function(ctx) return ctx.shop end)

        plan.section("shop_price / a real devil room")
        plan.act(function() Isaac.ExecuteCommand("goto s.devil") end)
        plan.waitUntil(function() return Game():GetRoom():GetType() == RoomType.ROOM_DEVIL end, 180, "devil room loaded")
        plan.wait(10)
        listRoom(plan, "devil room prices")
        plan.act(function(player, ctx)
            player:AddMaxHearts(12 - player:GetMaxHearts())
            player:AddHearts(24)
            ctx.devilFree = firstPriced(PickupVariant.PICKUP_COLLECTIBLE)
            if ctx.devilFree then probe.free[GetPtrHash(ctx.devilFree)] = true end
        end)
        plan.wait(2)
        buy(plan, "free deal (devil room)", function(ctx) return ctx.devilFree end)
        buy(plan, "paid deal (devil room)", function(ctx) return firstPriced(PickupVariant.PICKUP_COLLECTIBLE) end)

        plan.section("shop_price / a real shop")
        plan.act(function() Isaac.ExecuteCommand("goto s.shop") end)
        plan.waitUntil(function() return Game():GetRoom():GetType() == RoomType.ROOM_SHOP end, 180, "shop loaded")
        plan.wait(10)
        listRoom(plan, "shop prices")
        plan.act(function(player, ctx)
            player:AddCoins(99)
            resetCalls()
        end)
        plan.wait(3)
        plan.note("MC_GET_SHOP_ITEM_PRICE in the shop over 3 updates", function()
            return ModCallbacks.MC_GET_SHOP_ITEM_PRICE and callSummary() or "callback missing"
        end)
        plan.act(function(player) player:AddCollectible(C.COLLECTIBLE_STEAM_SALE, 0, false) end)
        plan.wait(3)
        listRoom(plan, "shop prices with Steam Sale")
        plan.act(function(player) player:RemoveCollectible(C.COLLECTIBLE_STEAM_SALE) end)
        plan.wait(3)
        plan.act(function(_, ctx)
            ctx.shopFree = firstPriced(PickupVariant.PICKUP_COLLECTIBLE)
            ctx.consumable = nil
            for _, e in ipairs(Isaac.GetRoomEntities()) do
                local p = e:ToPickup()
                if p and p.Price > 0 and p.Variant ~= PickupVariant.PICKUP_COLLECTIBLE then ctx.consumable = p break end
            end
            for _, p in ipairs({ ctx.shopFree, ctx.consumable }) do if p then probe.free[GetPtrHash(p)] = true end end
        end)
        plan.wait(2)
        listRoom(plan, "shop with two free")
        buy(plan, "free shop collectible", function(ctx) return ctx.shopFree end)
        buy(plan, "free shop consumable", function(ctx) return ctx.consumable end)
        buy(plan, "paid shop item", function() return firstPriced() end)

        -- What a restock does to the pickups: the same entities morphed, or new
        -- ones (pointer and seed before and after, and every init meanwhile).
        local function roster()
            local rows = {}
            for _, e in ipairs(Isaac.GetRoomEntities()) do
                local p = e:ToPickup()
                if p and p.Price ~= 0 then
                    rows[#rows + 1] = string.format("%d.%d ptr=%d seed=%d price=%d", p.Variant, p.SubType, GetPtrHash(p),
                        p.InitSeed, p.Price)
                end
            end
            return table.concat(rows, " | ")
        end
        plan.section("shop_price / Restock (the item): buying refills the slot")
        plan.act(function(player, ctx)
            player:AddCollectible(C.COLLECTIBLE_RESTOCK, 0, false)
            player:AddCoins(99)
            ctx.rosterBefore = roster()
            probe.inits = {}
        end)
        plan.wait(2)
        buy(plan, "paid shop item with Restock held", function() return firstPriced() end)
        plan.note("Restock item: pickups before / after / inits", function(_, ctx)
            return "before [" .. ctx.rosterBefore .. "] after [" .. roster() .. "] inits [" .. table.concat(probe.inits, "; ") .. "]"
        end)
        plan.act(function(player) player:RemoveCollectible(C.COLLECTIBLE_RESTOCK) end)

        plan.section("shop_price / the Restock machine")
        plan.act(function(player, ctx)
            player:AddCoins(99)
            local room = Game():GetRoom()
            ctx.machine = Isaac.Spawn(EntityType.ENTITY_SLOT, 10, 0, room:GetCenterPos() + Vector(0, 80), Vector.Zero, nil)
            ctx.rosterBefore = roster()
            ctx.coins0 = player:GetNumCoins()
        end)
        plan.wait(5)
        plan.act(function(_, ctx) probe.inits = {} end)
        plan.waitUntil(function(player, ctx)
            if ctx.machine and ctx.machine:Exists() then player.Position = ctx.machine.Position + Vector(0, 10) end
            return player:GetNumCoins() < ctx.coins0, string.format("coins %d", player:GetNumCoins())
        end, 120, "the restock machine takes coins")
        plan.wait(45)
        plan.note("Restock machine: pickups before / after / inits", function(player, ctx)
            return string.format("coins %d -> %d; before [%s] after [%s] inits [%s]", ctx.coins0, player:GetNumCoins(),
                ctx.rosterBefore, roster(), table.concat(probe.inits, "; "))
        end)
        plan.act(function() probe.on = false; probe.inits = nil end)
    end,
})
