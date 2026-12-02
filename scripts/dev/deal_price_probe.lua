local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- cb test deal_price: a measurement, not a check of this mod. It records what
-- the engine does with a pickup the player cannot pay for, to design 약탈
-- (Plunder, Steam Sale's negative Magic Conch answer): whether touching a shop
-- item with too few coins buys nothing and still reaches MC_PRE_PICKUP_COLLISION,
-- which price a devil deal shows for each kind of health (AutoUpdatePrice), and
-- whether a deal the player cannot cover is refused, taken for what is left, or
-- kills them.
local TestBench = require("scripts.dev.test_bench")
local H = require("scripts.dev.item_test_support")

local C = CollectibleType
local probe = { on = false, collisions = {} }

ConchBlessing:AddCallback(ModCallbacks.MC_PRE_PICKUP_COLLISION, function(_, pickup, collider)
    if not probe.on or not collider:ToPlayer() then return end
    local key = GetPtrHash(pickup)
    probe.collisions[key] = (probe.collisions[key] or 0) + 1
end)

local function try(fn, ...)
    local ok, value = pcall(fn, ...)
    if ok then return value end
    return "n/a"
end

local function health(player)
    return string.format("red %d/%d soul %d black %d bone %d coins %d dead %s", player:GetHearts(), player:GetMaxHearts(),
        player:GetSoulHearts(), try(player.GetBlackHearts, player), try(player.GetBoneHearts, player), player:GetNumCoins(),
        tostring(player:IsDead()))
end

local function describe(pickup)
    if not (pickup and pickup:Exists()) then return "gone" end
    return string.format("%d.%d price=%d auto=%s shopId=%d collisions=%d", pickup.Variant, pickup.SubType, pickup.Price,
        tostring(pickup.AutoUpdatePrice), pickup.ShopItemId, probe.collisions[GetPtrHash(pickup)] or 0)
end

-- Health in half hearts: containers, red, soul (soul first so nobody dies on the way).
local function setHealth(player, max, red, soul)
    player:AddSoulHearts(math.max(0, soul - player:GetSoulHearts()))
    player:AddMaxHearts(max - player:GetMaxHearts())
    player:AddHearts(red - player:GetHearts())
    player:AddSoulHearts(soul - player:GetSoulHearts())
end

local function spawnDeal(offset, shopItemId, price, item)
    local room = Game():GetRoom()
    local pickup = Isaac.Spawn(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COLLECTIBLE, item or C.COLLECTIBLE_SAD_ONION,
        room:GetCenterPos() + offset, Vector.Zero, nil):ToPickup()
    pickup.ShopItemId = shopItemId
    pickup.Price = price
    pickup.AutoUpdatePrice = true
    return pickup
end

-- Walks the player onto the pickup for 45 updates (or until it is taken).
local function touch(plan, label)
    plan.act(function(player, ctx)
        ctx.before = health(player)
        ctx.items0 = player:GetCollectibleCount()
        ctx.shown = describe(ctx.target)
    end)
    -- Held on the pickup for 45 updates; a refusal is a result here, not a failure.
    for _ = 1, 45 do
        plan.act(function(player, ctx)
            local p = ctx.target
            if p and p:Exists() and p.SubType ~= 0 and not player:IsDead() then player.Position = p.Position end
        end)
        plan.wait(1)
    end
    plan.wait(30)
    plan.note(label, function(player, ctx)
        return string.format("shown [%s] before [%s] after [%s] pickup now [%s] items %d -> %d queued=%s", ctx.shown,
            ctx.before, health(player), describe(ctx.target), ctx.items0, player:GetCollectibleCount(),
            tostring(player.QueuedItem and player.QueuedItem.Item ~= nil))
    end)
    plan.act(function(player, ctx)
        if ctx.target and ctx.target:Exists() then ctx.target:Remove() end
        player.Position = Game():GetRoom():GetCenterPos() + Vector(0, 120)
    end)
    plan.wait(5)
end

-- One health state: set it, put a deal down for an item of the given devil
-- price and read the price the engine settles on (AutoUpdatePrice recomputes
-- it from the item's own devil price and the player's health). Only safe
-- states are touched: the engine sells a deal that kills (measured
-- 2026-12-02: one container and a one-heart deal, and Isaac died).
local function dealCase(plan, label, max, red, soul, item, take)
    plan.act(function(player, ctx)
        setHealth(player, max, red, soul)
        ctx.target = spawnDeal(Vector(80, 0), -2, PickupPrice.PRICE_ONE_HEART, item)
    end)
    plan.wait(6)
    if take then
        touch(plan, label)
    else
        plan.note(label, function(player, ctx)
            return string.format("shown [%s] health [%s]", describe(ctx.target), health(player))
        end)
        plan.act(function(_, ctx) if ctx.target and ctx.target:Exists() then ctx.target:Remove() end end)
        plan.wait(2)
    end
end

TestBench.register({
    command = "cb test deal_price", tag = "DealPrice", restartCommand = "restart 0",
    duration = "about a minute (a measurement)", cleanup = function(ctx)
        probe.on, probe.collisions = false, {}
        return H.cleanup(ctx)
    end,
    build = function(plan)
        plan.section("deal_price / a shop item the player cannot pay for")
        plan.act(function(player, ctx)
            probe.on, probe.collisions = true, {}
            player:AddCoins(5 - player:GetNumCoins())
            ctx.target = spawnDeal(Vector(80, 0), -1, 15)
        end)
        plan.wait(6)
        touch(plan, "15-coin item with 5 coins")
        plan.act(function(player, ctx)
            player:AddCoins(-player:GetNumCoins())
            ctx.target = Isaac.Spawn(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_HEART, HeartSubType.HEART_FULL,
                Game():GetRoom():GetCenterPos() + Vector(80, 0), Vector.Zero, nil):ToPickup()
            ctx.target.ShopItemId = -1
            ctx.target.Price = 3
            ctx.target.AutoUpdatePrice = true
            setHealth(player, 6, 2, 0)
        end)
        plan.wait(6)
        touch(plan, "3-coin heart with 0 coins")

        plan.section("deal_price / devil deals for each kind of health")
        dealCase(plan, "1-heart item, containers 3 red 6 soul 0", 6, 6, 0, C.COLLECTIBLE_SAD_ONION)
        dealCase(plan, "1-heart item, containers 2 red 4 soul 0", 4, 4, 0, C.COLLECTIBLE_SAD_ONION)
        dealCase(plan, "1-heart item, containers 1 red 2 soul 0", 2, 2, 0, C.COLLECTIBLE_SAD_ONION)
        dealCase(plan, "1-heart item, containers 1 red 2 soul 2", 2, 2, 2, C.COLLECTIBLE_SAD_ONION)
        dealCase(plan, "1-heart item, containers 1 red 2 soul 4", 2, 2, 4, C.COLLECTIBLE_SAD_ONION)
        dealCase(plan, "1-heart item, containers 1 red 2 soul 6", 2, 2, 6, C.COLLECTIBLE_SAD_ONION)
        dealCase(plan, "1-heart item, containers 0 red 0 soul 8", 0, 0, 8, C.COLLECTIBLE_SAD_ONION)
        dealCase(plan, "1-heart item, containers 0 red 0 soul 6", 0, 0, 6, C.COLLECTIBLE_SAD_ONION)
        dealCase(plan, "1-heart item, containers 0 red 0 soul 4", 0, 0, 4, C.COLLECTIBLE_SAD_ONION)
        dealCase(plan, "1-heart item, containers 0 red 0 soul 2", 0, 0, 2, C.COLLECTIBLE_SAD_ONION)
        dealCase(plan, "2-heart item, containers 3 red 6 soul 0", 6, 6, 0, C.COLLECTIBLE_BRIMSTONE)
        dealCase(plan, "2-heart item, containers 2 red 4 soul 0", 4, 4, 0, C.COLLECTIBLE_BRIMSTONE)
        dealCase(plan, "2-heart item, containers 1 red 2 soul 0", 2, 2, 0, C.COLLECTIBLE_BRIMSTONE)
        dealCase(plan, "2-heart item, containers 1 red 2 soul 2", 2, 2, 2, C.COLLECTIBLE_BRIMSTONE)
        dealCase(plan, "2-heart item, containers 1 red 2 soul 4", 2, 2, 4, C.COLLECTIBLE_BRIMSTONE)
        dealCase(plan, "2-heart item, containers 1 red 2 soul 6", 2, 2, 6, C.COLLECTIBLE_BRIMSTONE)
        dealCase(plan, "2-heart item, containers 0 red 0 soul 8", 0, 0, 8, C.COLLECTIBLE_BRIMSTONE)
        dealCase(plan, "2-heart item, containers 0 red 0 soul 6", 0, 0, 6, C.COLLECTIBLE_BRIMSTONE)
        dealCase(plan, "2-heart item, containers 0 red 0 soul 4", 0, 0, 4, C.COLLECTIBLE_BRIMSTONE)
        dealCase(plan, "2-heart item, containers 0 red 0 soul 2", 0, 0, 2, C.COLLECTIBLE_BRIMSTONE)
        dealCase(plan, "2-heart item taken with 3 containers", 6, 6, 0, C.COLLECTIBLE_BRIMSTONE, true)
        dealCase(plan, "2-heart item taken with 4 soul hearts only", 0, 0, 8, C.COLLECTIBLE_BRIMSTONE, true)
        dealCase(plan, "2-heart item taken with 1 container and 3 soul hearts", 2, 2, 6, C.COLLECTIBLE_BRIMSTONE, true)
        plan.act(function() probe.on = false end)
    end,
})
