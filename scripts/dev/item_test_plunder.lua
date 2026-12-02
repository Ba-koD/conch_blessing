local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- 약탈 (Plunder): the lifecycle contract and its cases. The expected numbers
-- are the user's design (2026-12-02), written out here: a coin price the holder
-- can pay is paid as usual; one they cannot pay takes every coin and brings
-- Greed with health five times their damage per coin short; a heart deal that
-- would leave them less health than its price is not paid and brings the
-- Fallen, one for at most one heart and two above, each with fifty times their
-- damage in health (or, half the time, Satan alone), while one that leaves
-- enough is paid as usual; Greed's summon turns into two rings of coin shots;
-- winning hands the pickup over at
-- once and nothing else appears (no drop from the fight's enemies, no clear
-- reward), while a drop that is not theirs still appears. Every fixture is a
-- real pickup the engine prices, every touch a real walk onto it, and every
-- fight is won by killing the real enemies; the player is kept from damage
-- meanwhile so their coins and health show only what the deal cost.
local S = require("scripts.dev.item_scenarios")
local H = require("scripts.dev.item_test_support")
local C = {}

local function P() return ConchBlessing.plunder end
local GREED, FALLEN, SATAN = EntityType.ENTITY_GREED or 50, EntityType.ENTITY_FALLEN or 81, EntityType.ENTITY_SATAN or 84
local LEECH = EntityType.ENTITY_LEECH or 55
local GREED_PER_COIN, FALLEN_TIMES = 5, 50

local function give(player, id, copies)
    while player:GetCollectibleNum(id) < copies do player:AddCollectible(id, 0, false) end
    while player:GetCollectibleNum(id) > copies do player:RemoveCollectible(id) end
end

local function requireModule(plan)
    plan.require("Plunder module ready", function()
        return P() and P()._test and true or nil, "module missing"
    end)
end

local function park() return Game():GetRoom():GetCenterPos() + Vector(110, 100) end

-- A seed whose deal is guarded by Satan ("satan") or the Fallen ("fallen").
local function seedFor(guard)
    local seed = 1
    while (P().satanRoll(seed) < P().data.satanChance) ~= (guard == "satan") do seed = seed + 1 end
    return seed
end

-- A shop pedestal or a devil deal the engine prices itself (fixed = a price
-- the engine keeps as written; guard = which guard its seed rolls).
local function spawnPedestal(item, shopItemId, fixed, guard)
    local room = Game():GetRoom()
    local position = room:GetCenterPos() + Vector(110, 0)
    local entity
    if guard then
        entity = Game():Spawn(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COLLECTIBLE, position, Vector.Zero, nil, item,
            seedFor(guard))
    else
        entity = Isaac.Spawn(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COLLECTIBLE, item, position, Vector.Zero, nil)
    end
    local pickup = entity:ToPickup()
    pickup.ShopItemId = shopItemId
    if fixed then
        pickup.AutoUpdatePrice = false
        pickup.Price = fixed
    else
        pickup.AutoUpdatePrice = true
        pickup.Price = shopItemId == -2 and PickupPrice.PRICE_ONE_HEART or 1
    end
    return pickup
end

-- Half hearts: containers, red, soul (soul first so nobody dies on the way).
local function setHealth(player, max, red, soul)
    player:AddSoulHearts(math.max(0, soul - player:GetSoulHearts()))
    player:AddMaxHearts(max - player:GetMaxHearts())
    player:AddHearts(red - player:GetHearts())
    player:AddSoulHearts(soul - player:GetSoulHearts())
end

local function enemies(kind, fightOnly)
    local out = {}
    for _, e in ipairs(Isaac.GetRoomEntities()) do
        local npc = e:ToNPC()
        if npc and npc.Type == kind and not npc:IsDead() and (fightOnly == nil or P().isFightEnemy(npc) == fightOnly) then
            out[#out + 1] = npc
        end
    end
    return out
end

-- The player takes no damage while a case runs (SetMinDamageCooldown alone
-- did not stop The Fallen's touch or Satan's attacks): the bench's own shield,
-- lowered at cleanup, so the player's health shows only what a deal cost.
local shield, shieldHooked = false, false

local function raiseShield()
    if not shieldHooked then
        shieldHooked = true
        ConchBlessing:AddCallback(ModCallbacks.MC_ENTITY_TAKE_DMG, function()
            if shield then return false end
        end, EntityType.ENTITY_PLAYER)
    end
    shield = true
end

local function setup(plan, id, fn)
    requireModule(plan)
    plan.act(function(player, ctx)
        give(player, id, 1)
        raiseShield()
        ctx.cleanupFns = ctx.cleanupFns or {}
        ctx.cleanupFns[#ctx.cleanupFns + 1] = function() shield = false end
        player:SetMinDamageCooldown(1200)
        player.Position = park()
        fn(player, ctx)
        ctx.origin = ctx.target and ctx.target.Position
        ctx.item = ctx.target and ctx.target.SubType
    end)
    plan.wait(6)
    plan.act(function(player, ctx)
        ctx.price = ctx.target.Price
        ctx.damage = player.Damage
        ctx.coins0, ctx.max0, ctx.red0, ctx.soul0 = player:GetNumCoins(), player:GetMaxHearts(), player:GetHearts(),
            player:GetSoulHearts()
        ctx.held0 = player:GetCollectibleNum(ctx.item)
    end)
end

-- Walks onto the target until a fight starts (or it is bought), then steps off.
local function touch(plan, label)
    plan.waitUntil(function(player, ctx)
        local p = ctx.target
        if P()._test.fight() then return true, "fight" end
        if not (p and p:Exists()) or p.SubType == 0 then return true, "taken" end
        player.Position = p.Position
        return false
    end, 90, label .. ": touched")
    plan.act(function(player) player.Position = park() end)
    plan.wait(8)
end

local function pickupsBesideTarget(ctx)
    local n = 0
    for _, e in ipairs(Isaac.GetRoomEntities()) do
        if e.Type == EntityType.ENTITY_PICKUP and GetPtrHash(e) ~= GetPtrHash(ctx.target) then n = n + 1 end
    end
    return n
end

local function healthOk(npc, want)
    return npc and math.abs(npc.MaxHitPoints - want) < 0.05 and math.abs(npc.HitPoints - want) < 0.05
end

-- Kills every enemy of the fight and waits for the pickup to reach its owner
-- where it stood; nothing else may appear.
local function win(plan, label, kind)
    plan.act(function(player, ctx)
        ctx.pickups0 = pickupsBesideTarget(ctx)
        for _, npc in ipairs(enemies(kind, true)) do npc:Kill() end
    end)
    plan.waitUntil(function(player, ctx)
        return player:GetCollectibleNum(ctx.item) > ctx.held0 and not (player.QueuedItem and player.QueuedItem.Item),
            string.format("held %d", player:GetCollectibleNum(ctx.item))
    end, 240, label .. ": the item reaches the player where it stood")
    -- a dying Satan keeps the doors shut through his death (about 120 updates)
    plan.waitUntil(function() return Game():GetRoom():IsClear() end, 240, label .. ": the doors open again")
    plan.wait(30)
    plan.check(label .. ": the pedestal was not moved and the fight is over", function(_, ctx)
        local p = ctx.target
        local gone = not (p and p:Exists()) or p.SubType == 0
        local still = not (p and p:Exists()) or p.Position:Distance(ctx.origin) < 2
        return gone and still and P()._test.fight() == nil, p and p:Exists() and ("pedestal " .. p.SubType) or "gone"
    end)
    plan.check(label .. ": no drop and no clear reward", function(_, ctx)
        local after = pickupsBesideTarget(ctx)
        return after == ctx.pickups0, string.format("%d other pickups before the kill, %d after", ctx.pickups0, after)
    end)
    plan.check(label .. ": the room's no-reward flag is off again", function()
        local level = Game():GetLevel()
        local desc = level:GetRoomByIdx(level:GetCurrentRoomIndex())
        local on = desc.Flags & RoomDescriptor.FLAG_NO_REWARD ~= 0
        return not on and P()._test.flagged() == nil, "flag " .. tostring(on)
    end)
end

-- Holding it changes no stat; its fights are the cases below.
C.PLUNDER = { stage = function(plan, id, n)
    requireModule(plan)
    plan.check(n > 0 and "held: no stat changes" or "without it every stat is back", function(player, ctx)
        return H.sameStats(player, ctx.base)
    end)
end }

-- A 15-coin item with 5 coins: the 5 are paid and Greed comes out at five times
-- the damage per coin short (10 short: 50 times), the doors shut and the item is
-- locked; a coin the player drops meanwhile stays; killing Greed hands the
-- item over and nothing else appears.
S.add("PLUNDER", "greed", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        player:AddCoins(5 - player:GetNumCoins())
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -1)
    end)
    plan.check("the shop item costs 15 coins and the player has 5", function(player, ctx)
        return ctx.price == 15 and player:GetNumCoins() == 5, string.format("price %d coins %d", ctx.price,
            player:GetNumCoins())
    end)
    plan.check("its description names Greed at 50 times the damage", function(player, ctx)
        local want = ConchBlessing.Locale.text("ui.plunder.greed", P().formatHealth(ctx.damage * 50), "50")
        local got = P().eidLine(ctx.target, player)
        return got == want, tostring(got)
    end)
    plan.act(function(_, ctx) ctx.color0 = ctx.target.Color.R end)
    plan.waitUntil(function(player, ctx)
        if P()._test.fight() then return true, "fight" end
        player.Position = ctx.target.Position
        return false
    end, 90, "15-coin item with 5 coins: touched")
    plan.check("the Greed comes out of the item, untouchable while it leaps", function(_, ctx)
        local greeds = enemies(GREED, true)
        local g = greeds[1]
        return g and g.Position:Distance(ctx.target.Position) < 30 and g.EntityCollisionClass == 0,
            g and string.format("%.1f from the item, collision %d", g.Position:Distance(ctx.target.Position),
                g.EntityCollisionClass) or "no Greed"
    end)
    plan.act(function(player) player.Position = park() end)
    plan.wait(12)
    plan.check("it lands with its own collision; the item is dimmed, locked and chained to it", function(_, ctx)
        local g = enemies(GREED, true)[1]
        local look = P()._test.look()
        local chains = 0
        for _ in pairs(look.chains) do chains = chains + 1 end
        local sprite = P()._test.marks()
        local ok = g and g.EntityCollisionClass ~= 0 and g.Position:Distance(ctx.target.Position) > 60
            and ctx.target.Color.R < ctx.color0 and look.lock ~= nil and chains == 1 and sprite and sprite:IsLoaded()
        return ok, string.format("Greed %.1f from the item, collision %s, item red %.2f (was %.2f), lock %s, chains %d, marks %s",
            g and g.Position:Distance(ctx.target.Position) or -1, g and tostring(g.EntityCollisionClass) or "-",
            ctx.target.Color.R, ctx.color0, tostring(look.lock ~= nil), chains, tostring(sprite and sprite:IsLoaded()))
    end)
    plan.check("every coin is paid, one Greed at 50 times the damage, the item still there and the doors shut",
        function(player, ctx)
            local greeds = enemies(GREED, true)
            local want = ctx.damage * 10 * GREED_PER_COIN
            local ok = player:GetNumCoins() == 0 and #greeds == 1 and healthOk(greeds[1], want) and ctx.target:Exists()
                and ctx.target.SubType == ctx.item and not Game():GetRoom():IsClear()
                and player:GetCollectibleNum(ctx.item) == ctx.held0
            return ok, string.format("coins %d, %d Greed, health %.1f (want %.1f = damage %.2f x 50), clear %s",
                player:GetNumCoins(), #greeds, greeds[1] and greeds[1].MaxHitPoints or -1, want, ctx.damage,
                tostring(Game():GetRoom():IsClear()))
        end)
    plan.act(function(player, ctx) player.Position = ctx.target.Position end)
    plan.wait(10)
    plan.check("touching it during the fight takes nothing", function(player, ctx)
        return ctx.target:Exists() and ctx.target.SubType == ctx.item and player:GetCollectibleNum(ctx.item) == ctx.held0,
            "held " .. player:GetCollectibleNum(ctx.item)
    end)
    plan.act(function(player, ctx)
        player.Position = park()
        ctx.ownCoin = Isaac.Spawn(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COIN, CoinSubType.COIN_PENNY,
            Game():GetRoom():GetCenterPos() + Vector(-150, 120), Vector.Zero, player)
    end)
    plan.wait(4)
    plan.check("a coin the player drops during the fight appears", function(_, ctx)
        return ctx.ownCoin and ctx.ownCoin:Exists(), "coin " .. tostring(ctx.ownCoin and ctx.ownCoin:Exists())
    end)
    win(plan, "Greed killed", GREED)
    plan.check("the lock and the chain are gone", function()
        local look = P()._test.look()
        return look.lock == nil and next(look.chains) == nil and next(look.leaps) == nil and look.item == nil,
            string.format("lock %s", tostring(look.lock ~= nil))
    end)
end)

-- A 30-coin item with none: Greed at 150 times the damage.
S.add("PLUNDER", "greed_scale", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        player:AddCoins(-player:GetNumCoins())
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -1, 30)
    end)
    touch(plan, "30-coin item with 0 coins")
    plan.check("Greed comes out at 150 times the damage", function(_, ctx)
        local greeds = enemies(GREED, true)
        local want = ctx.damage * 30 * GREED_PER_COIN
        return #greeds == 1 and healthOk(greeds[1], want), string.format("%d Greed, health %.1f (want %.1f)", #greeds,
            greeds[1] and greeds[1].MaxHitPoints or -1, want)
    end)
    win(plan, "Greed x150 killed", GREED)
end)

-- With enough coins the item is simply bought.
S.add("PLUNDER", "affordable", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        player:AddCoins(40 - player:GetNumCoins())
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -1)
    end)
    plan.check("its description has no plunder line", function(player, ctx)
        return P().eidLine(ctx.target, player) == nil, tostring(P().eidLine(ctx.target, player))
    end)
    touch(plan, "15-coin item with 40 coins")
    plan.wait(30)
    plan.check("bought for its price, no fight", function(player, ctx)
        return player:GetNumCoins() == 40 - ctx.price and player:GetCollectibleNum(ctx.item) == ctx.held0 + 1
            and #enemies(GREED) == 0 and P()._test.fight() == nil, string.format("coins %d held %d Greed %d",
                player:GetNumCoins(), player:GetCollectibleNum(ctx.item), #enemies(GREED))
    end)
end)

-- Plunder's Greed (user requests 2026-12-02): only the fight's Greed. His own
-- three-shot attack fires coins; each pattern is forced in turn and fires
-- exactly its coins (ring 20, spiral 60, boomerang 12; rush a trail whose every
-- coin splits in two; rain six marks and six of Ultra Greedier's bomb coins)
-- with nothing summoned; each combo runs its two parts with one pause between;
-- after a pattern he rests, and a summon the engine picks meanwhile is turned
-- back into walking; under half health he rages: a pattern starts unasked and
-- a ring fires 42 coins. His health is raised first so his own bomb coins
-- cannot push him into a rage early, and the bench holds him (only forced
-- patterns) until the rest and rage checks.
S.add("PLUNDER", "greed_patterns", { conditions = true }, function(plan, id)
    local function GA() return P().greed end
    local function ev() return GA().evidence end
    local function runOf(ctx)
        return ctx.greed and ctx.greed.Ref and GA()._test.runs()[GetPtrHash(ctx.greed.Ref)]
    end
    local function idle(run) return run ~= nil and run.pattern == nil and run.linkTo == nil end
    local function patternsRun()
        local total = 0
        for _, name in ipairs(GA().data.patterns) do total = total + ev()[name] end
        return total
    end
    setup(plan, id, function(player, ctx)
        player:AddCoins(5 - player:GetNumCoins())
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -1)
    end)
    touch(plan, "15-coin item with 5 coins")
    plan.act(function(_, ctx)
        local g = enemies(GREED, true)[1]
        ctx.greed = g and EntityPtr(g)
        if g then
            g.MaxHitPoints, g.HitPoints = 10000, 10000
            GA()._test.hold(g:ToNPC(), true)
        end
        ctx.shots0 = P()._test.evidence.shots
    end)
    plan.require("the fight's Greed is there", function(_, ctx)
        return (ctx.greed and ctx.greed.Ref) and true or nil, "no Greed"
    end)
    plan.waitUntil(function(_, ctx)
        local n = P()._test.evidence.shots - ctx.shots0
        return n > 0, string.format("%d shots", n)
    end, 900, "Greed shoots")
    plan.wait(2)
    plan.check("his own shots come out as coins", function()
        local coins, plain = 0, 0
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_PROJECTILE)) do
            if e.SpawnerType == GREED then
                if e.Variant == ProjectileVariant.PROJECTILE_COIN then coins = coins + 1 else plain = plain + 1 end
            end
        end
        return coins > 0 and plain == 0, string.format("%d coin shots, %d plain shots of his", coins, plain)
    end)
    for _, case in ipairs({
        { name = "ring", coins = 20 }, { name = "spiral", coins = 60 }, { name = "boomerang", coins = 12 },
        { name = "rush" }, { name = "rain" },
    }) do
        plan.act(function(_, ctx)
            ctx.count0 = ev()[case.name]
            ctx.coins0, ctx.bombs0, ctx.marks0 = ev().byPattern[case.name], ev().bombs, ev().marks
            ctx.sounds0 = ev().sounds
            GA()._test.force(ctx.greed.Ref:ToNPC(), case.name)
        end)
        plan.waitUntil(function(_, ctx)
            local run = runOf(ctx)
            return ev()[case.name] > ctx.count0 and idle(run),
                string.format("%s %d, now %s", case.name, ev()[case.name] - ctx.count0,
                    run and tostring(run.pattern) or "-")
        end, 400, case.name .. " runs and ends")
        if case.name == "rush" or case.name == "rain" then plan.wait(120) end
        plan.check(case.name .. ": its coins and sounds come out and nothing is summoned", function(_, ctx)
            local fired = ev().byPattern[case.name] - ctx.coins0
            local others = 0
            for _, e in ipairs(Isaac.GetRoomEntities()) do
                if e:IsActiveEnemy(false) and e.Type ~= GREED and e.Type ~= EntityType.ENTITY_ULTRA_COIN then
                    others = others + 1
                end
            end
            local ok = others == 0 and ev().sounds > ctx.sounds0
            if case.coins then ok = ok and fired == case.coins end
            if case.name == "rush" then ok = ok and fired > 0 and fired % 3 == 0 end
            if case.name == "rain" then
                ok = ok and ev().marks - ctx.marks0 == 6 and ev().bombs - ctx.bombs0 == 6
            end
            local want = case.coins and tostring(case.coins)
                or (case.name == "rush" and "a trail, every coin split in two" or "0")
            return ok, string.format("%d coins (want %s), %d marks, %d bomb coins, %d sounds, %d other enemies",
                fired, want, ev().marks - ctx.marks0, ev().bombs - ctx.bombs0, ev().sounds - ctx.sounds0, others)
        end)
    end
    for _, combo in ipairs({ "ring_boomerang", "rush_spiral", "rain_ring" }) do
        plan.act(function(_, ctx)
            local parts = GA().data.combos[combo]
            ctx.combo0, ctx.links0 = ev()[combo], ev().links
            ctx.a0, ctx.b0 = ev()[parts[1]], ev()[parts[2]]
            GA()._test.force(ctx.greed.Ref:ToNPC(), combo)
        end)
        plan.waitUntil(function(_, ctx)
            return ev()[combo] > ctx.combo0 and idle(runOf(ctx)), string.format("%s running", combo)
        end, 600, combo .. " runs and ends")
        plan.check(combo .. ": both parts in order with one pause between", function(_, ctx)
            local parts = GA().data.combos[combo]
            local a, b = ev()[parts[1]] - ctx.a0, ev()[parts[2]] - ctx.b0
            local links = ev().links - ctx.links0
            return a == 1 and b == 1 and links == 1 and runOf(ctx).last == combo,
                string.format("%s %d, %s %d, pauses %d", parts[1], a, parts[2], b, links)
        end)
        plan.wait(90)
    end
    -- he rests after a pattern: a summon the engine picks meanwhile is walking
    plan.act(function(_, ctx)
        GA()._test.hold(ctx.greed.Ref:ToNPC(), false)
        ctx.count0 = ev().ring
        GA()._test.force(ctx.greed.Ref:ToNPC(), "ring")
    end)
    plan.waitUntil(function(_, ctx) return ev().ring > ctx.count0 and idle(runOf(ctx)), "ring" end, 200, "a ring")
    plan.act(function(_, ctx)
        local npc = ctx.greed.Ref:ToNPC()
        ctx.rested0, ctx.total0 = ev().rested, patternsRun()
        npc.State = NpcState.STATE_SUMMON
    end)
    plan.wait(2)
    plan.check("a summon during his rest is turned back into walking", function(_, ctx)
        local npc = ctx.greed.Ref:ToNPC()
        return ev().rested > ctx.rested0 and patternsRun() == ctx.total0 and npc.State ~= NpcState.STATE_SUMMON,
            string.format("rested %d, patterns %d, state %d", ev().rested - ctx.rested0, patternsRun() - ctx.total0,
                npc.State)
    end)
    plan.act(function(_, ctx)
        ctx.rage0 = ev().rage
        ctx.greed.Ref.HitPoints = 4000
    end)
    plan.waitUntil(function(_, ctx)
        local run = runOf(ctx)
        return run ~= nil and run.rage == true and ev().rage > ctx.rage0, "no rage yet"
    end, 30, "he rages under half health")
    plan.act(function(_, ctx) ctx.total0 = patternsRun() end)
    plan.waitUntil(function(_, ctx)
        return patternsRun() > ctx.total0, string.format("%d patterns", patternsRun() - ctx.total0)
    end, 400, "in a rage a pattern starts by itself")
    plan.waitUntil(function(_, ctx)
        return idle(runOf(ctx)), "busy"
    end, 600, "that pattern ends")
    plan.act(function(_, ctx)
        GA()._test.hold(ctx.greed.Ref:ToNPC(), true)
        ctx.coins0, ctx.count0 = ev().byPattern.ring, ev().ring
        GA()._test.force(ctx.greed.Ref:ToNPC(), "ring")
    end)
    plan.waitUntil(function(_, ctx)
        return ev().ring > ctx.count0 and idle(runOf(ctx)), "ring running"
    end, 200, "a raging ring")
    plan.check("a raging ring fires three rings of fourteen", function(_, ctx)
        local fired = ev().byPattern.ring - ctx.coins0
        return fired == 42, string.format("%d coins (want 42)", fired)
    end)
    win(plan, "Greed killed", GREED)
    plan.check("his coins, marks and bomb coins went with him", function()
        local coins = #Isaac.FindByType(EntityType.ENTITY_PROJECTILE, ProjectileVariant.PROJECTILE_COIN)
        local bombs = #Isaac.FindByType(EntityType.ENTITY_ULTRA_COIN)
        return coins == 0 and bombs == 0, string.format("%d coin shots, %d bomb coins left", coins, bombs)
    end)
end)

-- A one-heart deal with one heart container and nothing else would kill: not
-- paid, one Fallen at 50 times the damage.
S.add("PLUNDER", "fallen_one", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 2, 2, 0)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -2, nil, "fallen")
    end)
    plan.check("a one-heart deal, and its description names one Fallen at 50 times", function(player, ctx)
        local want = ConchBlessing.Locale.text("ui.plunder.fallen", "1", P().formatHealth(ctx.damage * 50), "50")
        return ctx.price == PickupPrice.PRICE_ONE_HEART and P().eidLine(ctx.target, player) == want,
            string.format("price %d line %s", ctx.price, tostring(P().eidLine(ctx.target, player)))
    end)
    touch(plan, "1-heart deal with 1 container")
    plan.check("one Fallen at 50 times the damage, no health paid", function(player, ctx)
        local fallen = enemies(FALLEN, true)
        local want = ctx.damage * FALLEN_TIMES
        return #fallen == 1 and healthOk(fallen[1], want) and player:GetMaxHearts() == ctx.max0
            and player:GetSoulHearts() == ctx.soul0, string.format("%d Fallen, health %.1f (want %.1f), containers %d",
                #fallen, fallen[1] and fallen[1].MaxHitPoints or -1, want, player:GetMaxHearts())
    end)
    win(plan, "the Fallen killed", FALLEN)
    plan.check("the deal cost no health", function(player, ctx)
        return player:GetMaxHearts() == ctx.max0 and player:GetHearts() == ctx.red0 and player:GetSoulHearts() == ctx.soul0,
            string.format("containers %d red %d soul %d", player:GetMaxHearts(), player:GetHearts(), player:GetSoulHearts())
    end)
end)

-- A two-heart deal with two containers would kill: two Fallen.
S.add("PLUNDER", "fallen_two", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 4, 4, 0)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_BRIMSTONE, -2, nil, "fallen")
    end)
    touch(plan, "2-heart deal with 2 containers")
    plan.check("two Fallen, each at 50 times the damage", function(_, ctx)
        local fallen = enemies(FALLEN, true)
        local want = ctx.damage * FALLEN_TIMES
        return #fallen == 2 and healthOk(fallen[1], want) and healthOk(fallen[2], want),
            string.format("%d Fallen (want health %.1f)", #fallen, want)
    end)
    win(plan, "both Fallen killed", FALLEN)
    plan.check("the deal cost no health", function(player, ctx)
        return player:GetMaxHearts() == ctx.max0 and player:GetHearts() == ctx.red0,
            string.format("containers %d red %d", player:GetMaxHearts(), player:GetHearts())
    end)
end)

-- With no heart container a one-heart item costs three soul hearts, all a
-- player with three soul hearts has: two Fallen.
S.add("PLUNDER", "fallen_soul", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 0, 0, 6)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -2, nil, "fallen")
    end)
    plan.check("the deal shows three soul hearts", function(_, ctx)
        return ctx.price == PickupPrice.PRICE_THREE_SOULHEARTS, "price " .. ctx.price
    end)
    touch(plan, "3-soul-heart deal with 3 soul hearts")
    plan.check("two Fallen", function()
        local n = #enemies(FALLEN, true)
        return n == 2, n .. " Fallen"
    end)
    win(plan, "both Fallen killed", FALLEN)
    plan.check("the deal cost no soul heart", function(player, ctx)
        return player:GetSoulHearts() == ctx.soul0, string.format("soul %d -> %d", ctx.soul0, player:GetSoulHearts())
    end)
end)

-- Three hearts and a two-heart deal would leave one heart, less than the
-- price (user decision 2026-12-02): not paid, two Fallen.
S.add("PLUNDER", "fallen_short", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 6, 6, 0)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_BRIMSTONE, -2, nil, "fallen")
    end)
    plan.check("a two-heart deal, and its description names two Fallen at 50 times", function(player, ctx)
        local want = ConchBlessing.Locale.text("ui.plunder.fallen", "2", P().formatHealth(ctx.damage * 50), "50")
        return ctx.price == PickupPrice.PRICE_TWO_HEARTS and P().eidLine(ctx.target, player) == want,
            string.format("price %d line %s", ctx.price, tostring(P().eidLine(ctx.target, player)))
    end)
    touch(plan, "2-heart deal with 3 containers")
    plan.check("two Fallen, each at 50 times the damage", function(_, ctx)
        local fallen = enemies(FALLEN, true)
        local want = ctx.damage * FALLEN_TIMES
        return #fallen == 2 and healthOk(fallen[1], want) and healthOk(fallen[2], want),
            string.format("%d Fallen (want health %.1f)", #fallen, want)
    end)
    win(plan, "both Fallen killed", FALLEN)
    plan.check("the deal cost no health", function(player, ctx)
        return player:GetMaxHearts() == ctx.max0 and player:GetHearts() == ctx.red0,
            string.format("containers %d red %d", player:GetMaxHearts(), player:GetHearts())
    end)
end)

-- Four hearts pay a two-heart deal: two are left, as much as the price.
S.add("PLUNDER", "deal_even", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 8, 8, 0)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_BRIMSTONE, -2)
    end)
    plan.check("a two-heart deal, and its description has no plunder line", function(player, ctx)
        return ctx.price == PickupPrice.PRICE_TWO_HEARTS and P().eidLine(ctx.target, player) == nil,
            string.format("price %d line %s", ctx.price, tostring(P().eidLine(ctx.target, player)))
    end)
    touch(plan, "2-heart deal with 4 containers")
    plan.wait(30)
    plan.check("paid with two heart containers, no fight", function(player, ctx)
        return player:GetMaxHearts() == ctx.max0 - 4 and player:GetCollectibleNum(ctx.item) == ctx.held0 + 1
            and #enemies(FALLEN) == 0 and #enemies(SATAN) == 0 and P()._test.fight() == nil,
            string.format("containers %d -> %d, held %d, %d Fallen", ctx.max0, player:GetMaxHearts(),
                player:GetCollectibleNum(ctx.item), #enemies(FALLEN))
    end)
end)

-- Half the deals taken by force bring Satan: his body alone, standing up at once with
-- a hundred times the damage for a two-heart deal, sending no Fallen, leeches or
-- legs, and handing the item over when he dies.
S.add("PLUNDER", "satan", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 4, 4, 0)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_BRIMSTONE, -2, nil, "satan")
    end)
    plan.check("a deadly two-heart deal, and its description names Satan at 100 times", function(player, ctx)
        local want = ConchBlessing.Locale.text("ui.plunder.satan", P().formatHealth(ctx.damage * 100), "100")
        return ctx.price == PickupPrice.PRICE_TWO_HEARTS and P().eidLine(ctx.target, player) == want,
            string.format("price %d line %s", ctx.price, tostring(P().eidLine(ctx.target, player)))
    end)
    touch(plan, "2-heart deal with 2 containers")
    plan.check("one Satan and no Fallen", function()
        return #enemies(SATAN, true) == 1 and #enemies(FALLEN) == 0, string.format("%d Satan, %d Fallen",
            #enemies(SATAN, true), #enemies(FALLEN))
    end)
    plan.wait(12)
    plan.act(function(_, ctx)
        local s = enemies(SATAN, true)[1]
        ctx.landed = s and Vector(s.Position.X, s.Position.Y)
    end)
    plan.waitUntil(function()
        local s = enemies(SATAN, true)[1]
        return s and s:GetSprite():GetAnimation() ~= "SmallIdle" and s.MaxHitPoints > 0,
            s and string.format("%s, health %.1f", s:GetSprite():GetAnimation(), s.MaxHitPoints) or "no Satan"
    end, 150, "Satan stands up")
    plan.wait(2)
    plan.check("he stays where he landed, away from the item (user request 2026-12-02)", function(_, ctx)
        local s = enemies(SATAN, true)[1]
        local item = ctx.target and ctx.target:Exists() and ctx.target.Position or ctx.pedestalAt
        local moved = s and ctx.landed and s.Position:Distance(ctx.landed) or -1
        local fromItem = s and item and s.Position:Distance(item) or -1
        return s ~= nil and ctx.landed ~= nil and moved < 2 and fromItem > 60,
            string.format("moved %.1f since landing, %.1f from the item", moved, fromItem)
    end)
    plan.check("he stands up at 100 times the damage, alone", function(_, ctx)
        local s = enemies(SATAN, true)[1]
        local want = ctx.damage * FALLEN_TIMES * 2
        return s and healthOk(s, want) and #enemies(FALLEN) == 0 and #enemies(LEECH) == 0,
            string.format("health %.1f (want %.1f), %d Fallen, %d leeches", s and s.MaxHitPoints or -1, want,
                #enemies(FALLEN), #enemies(LEECH))
    end)
    win(plan, "Satan killed", SATAN)
    plan.wait(150)
    plan.check("no legs, Fallen or leeches come after him", function()
        local legs = 0
        for _, e in ipairs(Isaac.GetRoomEntities()) do
            if e.Type == SATAN and e.Variant == 10 then legs = legs + 1 end
        end
        return legs == 0 and #enemies(FALLEN) == 0 and #enemies(LEECH) == 0,
            string.format("%d legs, %d Fallen, %d leeches", legs, #enemies(FALLEN), #enemies(LEECH))
    end)
    plan.check("the deal cost no health", function(player, ctx)
        return player:GetMaxHearts() == ctx.max0 and player:GetHearts() == ctx.red0,
            string.format("containers %d red %d", player:GetMaxHearts(), player:GetHearts())
    end)
end)

-- A heart deal the player can pay and live is paid as usual.
S.add("PLUNDER", "deal_affordable", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 6, 6, 0)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -2)
    end)
    plan.check("its description has no plunder line", function(player, ctx)
        return P().eidLine(ctx.target, player) == nil, tostring(P().eidLine(ctx.target, player))
    end)
    touch(plan, "1-heart deal with 3 containers")
    plan.wait(30)
    plan.check("paid with a heart container, no fight", function(player, ctx)
        return player:GetMaxHearts() == ctx.max0 - 2 and player:GetCollectibleNum(ctx.item) == ctx.held0 + 1
            and #enemies(FALLEN) == 0 and P()._test.fight() == nil, string.format("containers %d -> %d, held %d, %d Fallen",
                ctx.max0, player:GetMaxHearts(), player:GetCollectibleNum(ctx.item), #enemies(FALLEN))
    end)
end)

-- Only the fight's own enemies drop nothing: a Greed that is not from a fight,
-- killed right after one while the fight's drops are still being stopped,
-- drops as usual. (The engine drops nothing for a Greed killed while another
-- enemy keeps the room uncleared, measured 2026-12-02, so it dies in the
-- cleared room after the fight.)
S.add("PLUNDER", "other_drops", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        player:AddCoins(-player:GetNumCoins())
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -1)
    end)
    touch(plan, "15-coin item with 0 coins")
    win(plan, "the fight's Greed killed", GREED)
    plan.act(function(_, ctx)
        ctx.pickupsBefore = pickupsBesideTarget(ctx)
        ctx.stranger = Game():Spawn(GREED, 0, Game():GetRoom():GetCenterPos() + Vector(0, -110), Vector.Zero, nil, 0, 7)
            :ToNPC()
    end)
    plan.wait(10)
    plan.act(function(_, ctx)
        ctx.guardAtKill = P()._test.guard()
        ctx.stranger:Kill()
    end)
    plan.wait(40)
    plan.check("a Greed that is not from the fight still drops while the fight's drops are stopped", function(_, ctx)
        local after = pickupsBesideTarget(ctx)
        return after > ctx.pickupsBefore and ctx.guardAtKill > 0, string.format(
            "%d other pickups before its death, %d after; drops stopped for %d more updates when it died",
            ctx.pickupsBefore, after, ctx.guardAtKill)
    end)
end)

-- Without it, an item the player cannot pay for is simply not bought.
S.add("PLUNDER", "not_held", { conditions = true }, function(plan, id)
    requireModule(plan)
    plan.act(function(player, ctx)
        player:AddCoins(5 - player:GetNumCoins())
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -1)
        ctx.item = ctx.target.SubType
        ctx.held0 = player:GetCollectibleNum(ctx.item)
    end)
    plan.wait(6)
    plan.act(function(player, ctx) player.Position = ctx.target.Position end)
    plan.wait(30)
    plan.check("no fight and nothing bought", function(player, ctx)
        return #enemies(GREED) == 0 and player:GetNumCoins() == 5 and player:GetCollectibleNum(ctx.item) == ctx.held0,
            string.format("%d Greed, coins %d", #enemies(GREED), player:GetNumCoins())
    end)
end)

return C
