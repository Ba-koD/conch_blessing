local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- 약탈 (Plunder): the lifecycle contract and its cases. The expected numbers
-- are the user's design (2026-12-02), written out here: a coin price the holder
-- can pay is paid as usual; one they cannot pay takes every coin and brings
-- Greed with health the coins short times their DPS times the item's quality;
-- a heart deal that would leave them less health than its price is not paid
-- and brings the Fallen, one for at most one heart and two above, each with 33
-- times their DPS in health (or, half the time, Satan alone), while one that leaves
-- enough is paid as usual; Greed's summon turns into two rings of coin shots;
-- winning hands the pickup over at
-- once and nothing else appears (no drop from the fight's enemies, no clear
-- reward), while a drop that is not theirs still appears. Every fixture is a
-- real pickup the engine prices, every touch a real walk onto it, and every
-- fight is won by killing the real enemies; the player is kept from damage
-- meanwhile so their coins and health show only what the deal cost.
local S = require("scripts.dev.item_scenarios")
local H = require("scripts.dev.item_test_support")
local Sound = require("scripts.lib.sound_volume")
local C = {}

local function P() return ConchBlessing.plunder end
local GREED, FALLEN, SATAN = EntityType.ENTITY_GREED or 50, EntityType.ENTITY_FALLEN or 81, EntityType.ENTITY_SATAN or 84
local LEECH = EntityType.ENTITY_LEECH or 55
local FALLEN_TIMES = 33 -- the DPS 33 times a Fallen, so a two-heart deal is 66 (2026-12-03)

-- Greed's health (user decision 2026-12-03): the coins short times the
-- player's DPS (tears a second, 30 / (MaxFireDelay + 1), times damage) times
-- the item's quality, at least 1.
local function quality(item)
    local config = Isaac.GetItemConfig():GetCollectible(item)
    return math.max(1, config and config.Quality or 0)
end

local function greedWant(ctx, short)
    return short * ctx.dps * quality(ctx.item)
end

local function greedLine(ctx, short)
    return ConchBlessing.Locale.text("ui.plunder.greed", P().formatHealth(greedWant(ctx, short)),
        P().formatHealth(ctx.dps), tostring(quality(ctx.item)), tostring(short))
end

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

-- A seed whose deal is guarded by Satan ("satan") or the Fallen ("fallen"),
-- or that is taken for free ("free"); every other seed rolls a fight, so no
-- case meets the hidden one-in-ten free plunder by chance.
local function seedFor(guard)
    local seed = 1
    while true do
        local free = P().freeRoll(seed) < P().data.freeChance
        local satan = P().satanRoll(seed) < P().data.satanChance
        if guard == "free" then
            if free then return seed end
        elseif not free and (guard == nil or satan == (guard == "satan")) then
            return seed
        end
        seed = seed + 1
    end
end

-- A shop pedestal or a devil deal the engine prices itself (fixed = a price
-- the engine keeps as written; guard = which guard its seed rolls).
local function spawnPedestal(item, shopItemId, fixed, guard)
    local room = Game():GetRoom()
    local position = room:GetCenterPos() + Vector(110, 0)
    local entity = Game():Spawn(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COLLECTIBLE, position, Vector.Zero, nil,
        item, seedFor(guard))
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

-- The engine sounds that were really played (REPENTOGON's MC_POST_SFX_PLAY
-- comes after every mod had its chance to cancel one).
local heard = {}
if type(ModCallbacks.MC_POST_SFX_PLAY) == "number" then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_SFX_PLAY, function(_, id)
        heard[id] = (heard[id] or 0) + 1
    end)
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
        ctx.dps = 30 / (player.MaxFireDelay + 1) * player.Damage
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

-- What keeps a fight from ending: its enemies as they are now.
local function fightState(kind)
    local fight, out = P()._test.fight(), {}
    for _, e in ipairs(Isaac.FindByType(kind)) do
        out[#out + 1] = string.format("%s%d.%d state %d health %.0f/%.0f%s%s", P().isFightEnemy(e) and "" or "other ",
            e.Type, e.Variant, e:ToNPC() and e:ToNPC().State or -1, e.HitPoints, e.MaxHitPoints,
            e:IsDead() and " dead" or "", e:IsInvincible() and " invincible" or "")
    end
    return string.format(", fight %s, %s", fight and (fight.won and "won" or "on") or "over",
        #out > 0 and table.concat(out, "; ") or "no enemy")
end

-- Kills every enemy of the fight and waits for the pickup to reach its owner
-- where it stood; nothing else may appear.
local function win(plan, label, kind)
    plan.act(function(player, ctx)
        ctx.pickups0 = pickupsBesideTarget(ctx)
        if kind == SATAN then return end
        for _, npc in ipairs(enemies(kind, true)) do npc:Kill() end
    end)
    if kind == SATAN then
        -- by damage, as in play: the engine makes him alive again the update after
        plan.waitUntil(function(player, ctx)
            local s = enemies(SATAN, true)[1]
            if not s or P().devils.dying(s) then return true end
            ctx.dead = EntityPtr(s)
            s.HitPoints = 1
            s:TakeDamage(100, 0, EntityRef(player), 0)
            return false, string.format("health %.2f", s.HitPoints)
        end, 60, label .. ": damage kills him")
        plan.wait(20)
        plan.check(label .. ": the engine plays his death and he does nothing else", function(_, ctx)
            local s = ctx.dead and ctx.dead.Ref
            local anim = s and s:GetSprite():GetAnimation() or "gone"
            return anim == "Death", anim
        end)
    end
    -- REPENTOGON's ForceCollide hands it over; without it the item is left free
    -- where it stands, and the player walks onto it.
    local walks = type(Isaac.GetPlayer(0).ForceCollide) ~= "function"
    if walks then
        plan.waitUntil(function(_, ctx)
            local p = ctx.target
            return p and p:Exists() and p.SubType == ctx.item and p.Price == PickupPrice.PRICE_FREE and P()._test.fight() == nil,
                (p and p:Exists() and string.format("price %d", p.Price) or "gone") .. fightState(kind)
        end, 240, label .. ": the item is left free where it stood")
        plan.wait(30)
        plan.act(function(player, ctx) player.Position = ctx.target.Position end)
    end
    plan.waitUntil(function(player, ctx)
        return player:GetCollectibleNum(ctx.item) > ctx.held0 and not (player.QueuedItem and player.QueuedItem.Item),
            string.format("held %d", player:GetCollectibleNum(ctx.item))
    end, 240, label .. (walks and ": touching the free item takes it" or ": the item reaches the player where it stood"))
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
-- the damage per coin short (10 short: 30 times), the doors shut and the item is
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
    plan.check("its description names Greed at 10 coins short x the DPS x the quality", function(player, ctx)
        local want = greedLine(ctx, 10)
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
    plan.check("it lands with its own collision; the item is dimmed and locked, with no chain", function(_, ctx)
        local g = enemies(GREED, true)[1]
        local look = P()._test.look()
        local sprite = P()._test.marks()
        local ok = g and g.EntityCollisionClass ~= 0 and g.Position:Distance(ctx.target.Position) > 60
            and ctx.target.Color.R < ctx.color0 and look.lock ~= nil and look.chains == nil and sprite and sprite:IsLoaded()
        return ok, string.format("Greed %.1f from the item, collision %s, item red %.2f (was %.2f), lock %s, marks %s",
            g and g.Position:Distance(ctx.target.Position) or -1, g and tostring(g.EntityCollisionClass) or "-",
            ctx.target.Color.R, ctx.color0, tostring(look.lock ~= nil), tostring(sprite and sprite:IsLoaded()))
    end)
    plan.check("every coin is paid, one Greed at 10 x the DPS x the quality, the item still there and the doors shut",
        function(player, ctx)
            local greeds = enemies(GREED, true)
            local want = greedWant(ctx, 10)
            local ok = player:GetNumCoins() == 0 and #greeds == 1 and healthOk(greeds[1], want) and ctx.target:Exists()
                and ctx.target.SubType == ctx.item and not Game():GetRoom():IsClear()
                and player:GetCollectibleNum(ctx.item) == ctx.held0
            return ok, string.format("coins %d, %d Greed, health %.1f (want %.1f = 10 x DPS %.2f x quality %d), clear %s",
                player:GetNumCoins(), #greeds, greeds[1] and greeds[1].MaxHitPoints or -1, want, ctx.dps, quality(ctx.item),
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
    plan.check("the lock is gone", function()
        local look = P()._test.look()
        return look.lock == nil and next(look.leaps) == nil and look.item == nil,
            string.format("lock %s", tostring(look.lock ~= nil))
    end)
end)

-- A 30-coin quality 4 item with none: Greed at 30 x the DPS x 4.
S.add("PLUNDER", "greed_scale", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        player:AddCoins(-player:GetNumCoins())
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_BRIMSTONE, -1, 30)
    end)
    touch(plan, "30-coin item with 0 coins")
    plan.check("Greed comes out at 30 x the DPS x the quality", function(player, ctx)
        local greeds = enemies(GREED, true)
        local want = greedWant(ctx, 30)
        return #greeds == 1 and healthOk(greeds[1], want), string.format("%d Greed, health %.1f (want %.1f)", #greeds,
            greeds[1] and greeds[1].MaxHitPoints or -1, want)
    end)
    win(plan, "the quality 4 Greed killed", GREED)
end)

-- A rotating pedestal (user report 2026-12-03: an item plundered from one was
-- never handed over; "터치 당시에 있던 아이템 기준으로 멈춘채로 보여주고 깨면
-- 획득하게해줘"): the touch freezes it on the choice then on show, it does not
-- turn during the fight, and the win hands that choice over and nothing else.
S.add("PLUNDER", "cycle", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        player:AddCoins(5 - player:GetNumCoins())
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -1, 15)
        if type(ctx.target.AddCollectibleCycle) ~= "function" then return end
        ctx.target:AddCollectibleCycle(CollectibleType.COLLECTIBLE_INNER_EYE)
        ctx.target:AddCollectibleCycle(CollectibleType.COLLECTIBLE_SPOON_BENDER)
        ctx.circle = { CollectibleType.COLLECTIBLE_SAD_ONION, CollectibleType.COLLECTIBLE_INNER_EYE,
            CollectibleType.COLLECTIBLE_SPOON_BENDER }
    end)
    plan.require("REPENTOGON's collectible cycle", function(_, ctx)
        if type(ctx.target.GetCollectibleCycle) ~= "function" then return nil, "no such call without it" end
        local ok, cycle = pcall(ctx.target.GetCollectibleCycle, ctx.target)
        return ok and type(cycle) == "table" and #cycle == 2, "cycle " .. tostring(ok and cycle and #cycle)
    end)
    plan.wait(40)
    plan.act(function(player, ctx)
        ctx.counts = {}
        for _, item in ipairs(ctx.circle) do ctx.counts[item] = player:GetCollectibleNum(item) end
    end)
    touch(plan, "a rotating 15-coin item with 5 coins")
    plan.act(function(player, ctx)
        ctx.shown = ctx.target:Exists() and ctx.target.SubType or 0
        ctx.item, ctx.held0 = ctx.shown, player:GetCollectibleNum(ctx.shown)
    end)
    plan.check("the touch froze it on the choice then on show", function(_, ctx)
        local ok, cycle = pcall(ctx.target.GetCollectibleCycle, ctx.target)
        return P()._test.fight() ~= nil and ctx.shown > 0 and ok and #cycle == 0,
            string.format("shown %d, queue %s", ctx.shown, tostring(ok and #cycle))
    end)
    plan.wait(75)
    plan.check("it does not turn during the fight", function(_, ctx)
        return ctx.target:Exists() and ctx.target.SubType == ctx.shown,
            string.format("shows %d, touched %d", ctx.target:Exists() and ctx.target.SubType or -1, ctx.shown)
    end)
    win(plan, "Greed killed", GREED)
    plan.check("the touched choice was handed over, and no other", function(player, ctx)
        local ok, got = true, {}
        for _, item in ipairs(ctx.circle) do
            local gained = player:GetCollectibleNum(item) - ctx.counts[item]
            ok = ok and gained == (item == ctx.shown and 1 or 0)
            got[#got + 1] = item .. "+" .. gained
        end
        return ok, table.concat(got, " ")
    end)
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

-- One deal in ten that would start a fight is simply taken (user requests
-- 2026-12-03), decided by its seed and shown nowhere: its description still
-- names Greed, and a touch takes it with every coin kept and no fight.
S.add("PLUNDER", "free", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        player:AddCoins(5 - player:GetNumCoins())
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -1, nil, "free")
    end)
    plan.check("its description still names Greed", function(player, ctx)
        local want = greedLine(ctx, 10)
        local got = P().eidLine(ctx.target, player)
        return got == want, tostring(got)
    end)
    touch(plan, "15-coin item with 5 coins, a free seed")
    plan.waitUntil(function(player, ctx)
        return player:GetCollectibleNum(ctx.item) > ctx.held0 and not (player.QueuedItem and player.QueuedItem.Item),
            string.format("held %d", player:GetCollectibleNum(ctx.item))
    end, 120, "the item is taken")
    plan.check("taken at once: every coin kept, no fight, no Greed", function(player, ctx)
        return player:GetNumCoins() == ctx.coins0 and P()._test.fight() == nil and #enemies(GREED) == 0,
            string.format("coins %d -> %d, fight %s, %d Greed", ctx.coins0, player:GetNumCoins(),
                tostring(P()._test.fight() ~= nil), #enemies(GREED))
    end)
end)

-- A one-heart deal with one heart container and nothing else would kill: not
-- paid, one Fallen at 33 times the DPS.
S.add("PLUNDER", "fallen_one", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 2, 2, 0)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -2, nil, "fallen")
    end)
    plan.check("a one-heart deal, and its description names one Fallen at 33 times", function(player, ctx)
        local want = ConchBlessing.Locale.text("ui.plunder.fallen", "1", P().formatHealth(ctx.dps * FALLEN_TIMES),
            P().formatHealth(ctx.dps), tostring(FALLEN_TIMES))
        return ctx.price == PickupPrice.PRICE_ONE_HEART and P().eidLine(ctx.target, player) == want,
            string.format("price %d line %s", ctx.price, tostring(P().eidLine(ctx.target, player)))
    end)
    touch(plan, "1-heart deal with 1 container")
    plan.check("one Fallen at 33 times the DPS, no health paid", function(player, ctx)
        local fallen = enemies(FALLEN, true)
        local want = ctx.dps * FALLEN_TIMES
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

-- The fight's Fallen never splits (user request 2026-12-03: his split crashed
-- the game): at under half health he stays one, nothing crashes and the fight
-- goes on until he is killed.
S.add("PLUNDER", "no_split", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 2, 2, 0)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -2, nil, "fallen")
    end)
    touch(plan, "1-heart deal with 1 container")
    plan.wait(30)
    plan.act(function(_, ctx)
        local f = enemies(FALLEN, true)[1]
        ctx.splits0 = P()._test.evidence.splits
        if f then f.HitPoints = f.MaxHitPoints * 0.3 end
    end)
    plan.wait(120)
    plan.check("under half health he stays one Fallen and the fight goes on", function(_, ctx)
        local n = #enemies(FALLEN)
        return n == 1 and P()._test.fight() ~= nil,
            string.format("%d Fallen, fight %s, split turned back %d times", n, tostring(P()._test.fight() ~= nil),
                P()._test.evidence.splits - ctx.splits0)
    end)
    win(plan, "the Fallen killed", FALLEN)
end)

-- A two-heart deal with two containers would kill: two Fallen.
S.add("PLUNDER", "fallen_two", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 4, 4, 0)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_BRIMSTONE, -2, nil, "fallen")
    end)
    touch(plan, "2-heart deal with 2 containers")
    plan.check("two Fallen, each at 33 times the DPS", function(_, ctx)
        local fallen = enemies(FALLEN, true)
        local want = ctx.dps * FALLEN_TIMES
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
    plan.check("a two-heart deal, and its description names two Fallen at 33 times", function(player, ctx)
        local want = ConchBlessing.Locale.text("ui.plunder.fallen", "2", P().formatHealth(ctx.dps * FALLEN_TIMES),
            P().formatHealth(ctx.dps), tostring(FALLEN_TIMES))
        return ctx.price == PickupPrice.PRICE_TWO_HEARTS and P().eidLine(ctx.target, player) == want,
            string.format("price %d line %s", ctx.price, tostring(P().eidLine(ctx.target, player)))
    end)
    touch(plan, "2-heart deal with 3 containers")
    plan.check("two Fallen, each at 33 times the DPS", function(_, ctx)
        local fallen = enemies(FALLEN, true)
        local want = ctx.dps * FALLEN_TIMES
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
-- 66 times the DPS for a two-heart deal, sending no Fallen, leeches or
-- legs, and handing the item over when he dies.
S.add("PLUNDER", "satan", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 4, 4, 0)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_BRIMSTONE, -2, nil, "satan")
        heard = {}
    end)
    plan.check("a deadly two-heart deal, and its description names Satan at 66 times", function(player, ctx)
        local times = 2 * FALLEN_TIMES
        local want = ConchBlessing.Locale.text("ui.plunder.satan", P().formatHealth(ctx.dps * times),
            P().formatHealth(ctx.dps), tostring(times))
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
    if type(ModCallbacks.MC_POST_SFX_PLAY) == "number" then
        plan.check("he appears with one blast and without the engine's summoning sound", function()
            return (heard[239] or 0) == 1 and (heard[265] or 0) == 0,
                string.format("blast %d, summoning sound %d", heard[239] or 0, heard[265] or 0)
        end)
    end
    plan.check("he does not jump back to the item and no invisible wall is left (2026-12-02, 2026-12-03)",
        function(_, ctx)
        local s = enemies(SATAN, true)[1]
        local item = ctx.target and ctx.target:Exists() and ctx.target.Position or ctx.pedestalAt
        local moved = s and ctx.landed and s.Position:Distance(ctx.landed) or -1
        local fromItem = s and item and s.Position:Distance(item) or -1
        local room = Game():GetRoom()
        local walls = {}
        for i = 0, room:GetGridSize() - 1 do
            if room:GetGridPath(i) >= 2000 and not room:GetGridEntity(i) then walls[#walls + 1] = tostring(i) end
        end
        return s ~= nil and ctx.landed ~= nil and moved < 10 and fromItem > 60 and #walls == 0,
            string.format("moved %.1f since landing, %.1f from the item, %d invisible walls %s", moved, fromItem,
                #walls, table.concat(walls, " "))
    end)
    plan.check("he stands up at 66 times the DPS, alone", function(_, ctx)
        local s = enemies(SATAN, true)[1]
        local want = ctx.dps * FALLEN_TIMES * 2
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

-- Plunder's Fallen and Satan fight with Brimstone (user design 2026-12-03):
-- each pattern forced in turn fires exactly its beams, each told first by a
-- line on the screen and a sound; nothing else is summoned and the Fallen never
-- splits. Their health is raised first, and the bench holds them to forced
-- patterns.
local function DV() return P().devils end
local function dev() return DV().evidence end
local function guardRun(ptr)
    local e = ptr and ptr.Ref
    return e and DV()._test.runs()[GetPtrHash(e)]
end
local function idleRun(run) return run ~= nil and run.pattern == nil and run.linkTo == nil and run.waitFor == nil end
local function beamsOf(name) return dev().byPattern[name] or 0 end
local function startedOf(name) return dev().started[name] or 0 end

-- Force `name` on the guard in ctx[key] and wait for it to end; check its beams.
local function forced(plan, key, name, want, label)
    plan.act(function(_, ctx)
        ctx.b0, ctx.s0, ctx.t0, ctx.snd0 = beamsOf(name), startedOf(name), dev().tells, dev().sounds
        DV()._test.force(ctx[key].Ref:ToNPC(), name)
    end)
    plan.waitUntil(function(_, ctx)
        local run = guardRun(ctx[key])
        return startedOf(name) > ctx.s0 and idleRun(run), string.format("%s running", name)
    end, 600, (label or name) .. " runs and ends")
    plan.check((label or name) .. ": " .. want .. " beams, told first, with sound", function(_, ctx)
        local fired = beamsOf(name) - ctx.b0
        local others = 0
        for _, e in ipairs(Isaac.GetRoomEntities()) do
            if e:IsActiveEnemy(false) and e.Type ~= FALLEN and e.Type ~= SATAN then others = others + 1 end
        end
        return fired == want and dev().tells > ctx.t0 and dev().sounds > ctx.snd0 and others == 0,
            string.format("%d beams (want %d), %d lines, %d sounds, %d other enemies", fired, want,
                dev().tells - ctx.t0, dev().sounds - ctx.snd0, others)
    end)
end

-- Scissors (the user's corrections of 2026-12-03): the engine's own beams are
-- read when they should be closed, so 1 has to stop one Isaac above 2 and 4
-- one below 3 in game, each turned the right way (a speed against the angle's
-- sign once sent half of them the wrong way, round and round); then they open
-- again.
local function scissorsClose(plan, label)
    plan.act(function(_, ctx)
        ctx.b0, ctx.s0, ctx.firedAt, ctx.closedAt = beamsOf("scissors"), startedOf("scissors"), nil, nil
        local audio = DV().data.satan.megaBlast
        ctx.blastStart = Isaac.GetSoundIdByName(audio.start)
        ctx.blastLoop = Isaac.GetSoundIdByName(audio.loop)
        ctx.blastEnd = Isaac.GetSoundIdByName(audio.finish)
        DV()._test.force(ctx.satan.Ref:ToNPC(), "scissors")
    end)
    plan.waitUntil(function(_, ctx)
        if beamsOf("scissors") >= ctx.b0 + 8 then ctx.firedAt = ctx.firedAt or Game():GetFrameCount() end
        return ctx.firedAt ~= nil and Game():GetFrameCount() > ctx.firedAt, "telling"
    end, 200, label .. " fires")
    plan.check(label .. ": both Mega Blast firing sounds start", function(_, ctx)
        if Sound.volume(1) == 0 then return nil, "Sound Effects is muted" end
        if ctx.blastStart <= 0 or ctx.blastLoop <= 0 or ctx.blastEnd <= 0 then
            return false, "Mega Blast sounds are unregistered. Restart the game to load sounds.xml"
        end
        local sfx = SFXManager()
        local start, loop = sfx:IsPlaying(ctx.blastStart), sfx:IsPlaying(ctx.blastLoop)
        return start and loop, string.format("start %s, loop %s", tostring(start), tostring(loop))
    end)
    plan.waitUntil(function(_, ctx)
        local run = guardRun(ctx.satan)
        local p = DV().data.satan.scissors
        local close = DV()._test.scissorsLegs(run and run.rage)[1].span
        return Game():GetFrameCount() - ctx.firedAt >= close + 3, "closing"
    end, 300, label .. " closes")
    plan.check(label .. ": Mega Blast's loop is still playing as the beams close", function(_, ctx)
        if Sound.volume(1) == 0 then return nil, "Sound Effects is muted" end
        if ctx.blastLoop <= 0 then return false, "loop is unregistered" end
        return SFXManager():IsPlaying(ctx.blastLoop), (Game():GetFrameCount() - ctx.firedAt) .. " updates after firing"
    end)
    plan.check(label .. ": he flew to the middle of the room (user requests 2026-12-03)", function(_, ctx)
        local d = ctx.satan.Ref.Position:Distance(Game():GetRoom():GetCenterPos())
        return d < 12, string.format("%.0f from the middle", d)
    end)
    plan.check(label .. ": in game 1 and 4 stop one Isaac short of 2 and 3", function(_, ctx)
        local p = DV().data.satan.scissors
        local seen, ok = {}, true
        for _, st in ipairs(DV()._test.beams()) do
            local laser = st.ptr and st.ptr.Ref
            laser = laser and laser:Exists() and laser:ToLaser()
            if laser and st.turns and st.turns[1] then
                local want = st.start + st.turns[1].delta
                local off = DV()._test.turn(laser.AngleDegrees, want)
                -- it must have closed to `gap` beyond a still beam
                local line = math.abs(DV()._test.turn(want, 0)) < 90 and 0 or 180
                local fromLine = math.abs(DV()._test.turn(line, want))
                ok = ok and math.abs(off) < 2 and math.abs(fromLine - p.still - p.gap) < 0.5
                seen[#seen + 1] = string.format("%.1f->%.1f", st.start % 360, laser.AngleDegrees % 360)
            end
        end
        return ok and #seen == 4, string.format("%d moving beams: %s", #seen, table.concat(seen, " "))
    end)
    plan.waitUntil(function(_, ctx)
        if not idleRun(guardRun(ctx.satan)) then return false, "scissors running" end
        for _, laser in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do
            if laser:Exists() and laser.SpawnerType == SATAN then return false, "scissors beams still present" end
        end
        return true
    end, 600, label .. " ends")
    plan.check(label .. ": the loop gives way to Mega Blast's ending sound", function(_, ctx)
        if Sound.volume(1) == 0 then return nil, "Sound Effects is muted" end
        if ctx.blastLoop <= 0 or ctx.blastEnd <= 0 then return false, "Mega Blast sounds are unregistered" end
        local sfx = SFXManager()
        local loop, ending = sfx:IsPlaying(ctx.blastLoop), sfx:IsPlaying(ctx.blastEnd)
        return not loop and ending, string.format("loop %s, end %s", tostring(loop), tostring(ending))
    end)
    plan.check(label .. ": 8 beams and, as they close, two straight up and down (user requests 2026-12-03)",
        function(_, ctx)
        local fired = beamsOf("scissors") - ctx.b0
        return fired == 10, fired .. " beams (want 10)"
    end)
end

S.add("PLUNDER", "fallen_patterns", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 2, 2, 0)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -2, nil, "fallen")
    end)
    touch(plan, "1-heart deal with 1 container")
    plan.wait(20)
    plan.act(function(_, ctx)
        local f = enemies(FALLEN, true)[1]
        ctx.fallen = f and EntityPtr(f)
        if f then
            f.MaxHitPoints, f.HitPoints = 10000, 10000
            DV()._test.hold(f:ToNPC(), true)
        end
    end)
    plan.require("the fight's Fallen is there", function(_, ctx)
        return (ctx.fallen and ctx.fallen.Ref) and true or nil, "no Fallen"
    end)
    plan.waitUntil(function(_, ctx) return idleRun(guardRun(ctx.fallen)), "busy" end, 300, "he is idle")
    forced(plan, "fallen", "fan", 3)
    forced(plan, "fallen", "cross", 4)
    forced(plan, "fallen", "charge", 4)
    forced(plan, "fallen", "dash", 1)
    plan.act(function(_, ctx) ctx.fallen.Ref.HitPoints = 4000 end)
    plan.waitUntil(function(_, ctx)
        local run = guardRun(ctx.fallen)
        return run ~= nil and run.rage == true, "no rage"
    end, 30, "he rages under half health")
    forced(plan, "fallen", "double_aim", 2)
    forced(plan, "fallen", "dive", 4)
    forced(plan, "fallen", "cross_combo", 12)
    plan.check("still one Fallen: he never split", function()
        local n = #enemies(FALLEN)
        return n == 1, n .. " Fallen"
    end)
    win(plan, "the Fallen killed", FALLEN)
    plan.check("his lines and beams went with him", function()
        return #DV()._test.tells() == 0 and #DV()._test.beams() == 0,
            string.format("%d lines, %d steered beams", #DV()._test.tells(), #DV()._test.beams())
    end)
end)

-- Two Fallen (user request 2026-12-03): a cross fired together, + by one and x
-- by the other; a fan fired by one and then the other, the second starting only
-- after the first is done; in a rage, the pincer from the two top corners.
S.add("PLUNDER", "fallen_duo", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 4, 4, 0)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_BRIMSTONE, -2, nil, "fallen")
    end)
    touch(plan, "2-heart deal with 2 containers")
    plan.wait(20)
    plan.act(function(_, ctx)
        local list = DV()._test.bound().fallens()
        ctx.lead, ctx.partner = list[1] and EntityPtr(list[1]), list[2] and EntityPtr(list[2])
        for _, f in ipairs(list) do
            f.MaxHitPoints, f.HitPoints = 10000, 10000
            DV()._test.hold(f, true)
        end
    end)
    plan.require("two Fallen", function(_, ctx)
        return (ctx.lead and ctx.partner and ctx.lead.Ref and ctx.partner.Ref) and true or nil, "not two"
    end)
    plan.waitUntil(function(_, ctx)
        return idleRun(guardRun(ctx.lead)) and idleRun(guardRun(ctx.partner)), "busy"
    end, 300, "both idle")
    plan.act(function(_, ctx)
        ctx.b0, ctx.s0 = beamsOf("cross"), startedOf("cross")
        DV()._test.force(ctx.lead.Ref:ToNPC(), "cross")
    end)
    plan.waitUntil(function(_, ctx)
        return startedOf("cross") >= ctx.s0 + 2 and idleRun(guardRun(ctx.lead)) and idleRun(guardRun(ctx.partner)),
            "crossing"
    end, 300, "the joint cross ends")
    plan.check("a joint cross: eight beams, + by one and x by the other", function(_, ctx)
        local fired = beamsOf("cross") - ctx.b0
        return fired == 8, fired .. " beams"
    end)
    plan.act(function(_, ctx)
        ctx.b0, ctx.s0 = beamsOf("fan"), startedOf("fan")
        ctx.leadDone, ctx.partnerStart = nil, nil
        DV()._test.force(ctx.lead.Ref:ToNPC(), "fan")
    end)
    plan.waitUntil(function(_, ctx)
        local lr, pr = guardRun(ctx.lead), guardRun(ctx.partner)
        local frame = Game():GetFrameCount()
        if not ctx.leadDone and startedOf("fan") > ctx.s0 and lr and lr.pattern == nil and lr.last == "fan" then
            ctx.leadDone = frame
        end
        if not ctx.partnerStart and pr and pr.pattern == "fan" then ctx.partnerStart = frame end
        return startedOf("fan") >= ctx.s0 + 2 and idleRun(lr) and idleRun(pr), "fanning"
    end, 600, "both fans end")
    plan.check("the second fan starts only after the first is done", function(_, ctx)
        local gap = (ctx.partnerStart or 0) - (ctx.leadDone or 0)
        return beamsOf("fan") - ctx.b0 == 6 and ctx.leadDone ~= nil and gap >= DV().data.fallen.partnerGap,
            string.format("%d beams, the second started %d updates after the first was done",
                beamsOf("fan") - ctx.b0, gap)
    end)
    plan.act(function(_, ctx)
        ctx.lead.Ref.HitPoints, ctx.partner.Ref.HitPoints = 4000, 4000
        ctx.b0, ctx.s0 = beamsOf("pincer"), startedOf("pincer")
    end)
    plan.wait(3)
    plan.act(function(_, ctx) DV()._test.force(ctx.lead.Ref:ToNPC(), "pincer") end)
    plan.waitUntil(function(_, ctx)
        return startedOf("pincer") >= ctx.s0 + 2 and idleRun(guardRun(ctx.lead)) and idleRun(guardRun(ctx.partner)),
            "pincer"
    end, 400, "the pincer ends")
    plan.check("a raging pincer: one beam from each top corner", function(_, ctx)
        return beamsOf("pincer") - ctx.b0 == 2, (beamsOf("pincer") - ctx.b0) .. " beams"
    end)
    plan.check("both pincer beams were aimed through the player (user request 2026-12-03)", function(_, ctx)
        local offs, ok = {}, true
        for _, ptr in ipairs({ ctx.lead, ctx.partner }) do
            local run = guardRun(ptr)
            local a = run and run.aimed
            if not a then
                ok = false
                offs[#offs + 1] = "none"
            else
                local d = Vector.FromAngle(a.angle)
                local q = a.at - a.from
                local off = math.abs(q.X * d.Y - q.Y * d.X)
                ok = ok and off < 20
                offs[#offs + 1] = string.format("%.1f", off)
            end
        end
        return ok, "the player stood " .. table.concat(offs, " and ") .. " off the two lines"
    end)
    plan.check("still two Fallen", function() return #enemies(FALLEN) == 2, #enemies(FALLEN) .. " Fallen" end)
    win(plan, "both Fallen killed", FALLEN)
end)

-- Satan (user design 2026-12-03): his statue and standing up stay the engine's,
-- then rain, scissors, slam and spin (the cage and the box were dropped). Between
-- patterns he stands at the top middle, in front of the door if present.
-- Measure the room independently of the boss's own destination. The door
-- slot exists even in a wall with no actual door.
local function expectedSatanPost(room)
    local x = room:GetCenterPos().X
    local nearest, distance
    if type(room.GetDoor) == "function" and type(room.GetDoorSlotPosition) == "function" then
        for _, slot in ipairs({ DoorSlot and DoorSlot.UP0 or 1, DoorSlot and DoorSlot.UP1 or 5 }) do
            local ok, door = pcall(room.GetDoor, room, slot)
            if ok and door then
                local pos = room:GetDoorSlotPosition(slot)
                local gap = math.abs(pos.X - x)
                if gap <= 80 and (not distance or gap < distance) then nearest, distance = pos, gap end
            end
        end
    end
    if nearest then return Vector(nearest.X, nearest.Y + 40), "door" end
    return Vector(x, room:GetTopLeftPos().Y + 60), "wall"
end

S.add("PLUNDER", "satan_patterns", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 4, 4, 0)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_BRIMSTONE, -2, nil, "satan")
    end)
    touch(plan, "2-heart deal with 2 containers, a Satan seed")
    plan.act(function(_, ctx)
        local s = enemies(SATAN, true)[1]
        ctx.satan = s and EntityPtr(s)
        if s then DV()._test.hold(s:ToNPC(), true) end
    end)
    plan.waitUntil(function(_, ctx)
        local run = guardRun(ctx.satan)
        return run ~= nil and run.awake == true, "statue"
    end, 300, "Satan stands up and is ours")
    plan.act(function(_, ctx)
        ctx.satan.Ref.MaxHitPoints, ctx.satan.Ref.HitPoints = 10000, 10000
    end)
    plan.wait(150)
    plan.check("between patterns he stands at the top middle of the room (user request 2026-12-03)", function(_, ctx)
        local expected, anchor = expectedSatanPost(Game():GetRoom())
        local actual = ctx.satan.Ref.Position
        local d = actual:Distance(expected)
        return d < 12, string.format("%s expected=%.1f,%.1f actual=%.1f,%.1f distance=%.1f",
            anchor, expected.X, expected.Y, actual.X, actual.Y, d)
    end)
    forced(plan, "satan", "rain", 8)
    scissorsClose(plan, "scissors")
    forced(plan, "satan", "slam", 6)
    forced(plan, "satan", "spin", 6)
    plan.act(function(_, ctx)
        ctx.started0, ctx.links0 = startedOf("slam_scissors"), dev().links
        DV()._test.force(ctx.satan.Ref:ToNPC(), "slam_scissors")
    end)
    plan.waitUntil(function(_, ctx)
        return startedOf("slam_scissors") > ctx.started0 and idleRun(guardRun(ctx.satan)), "combo"
    end, 900, "slam then scissors")
    plan.check("a combo: slam then scissors with one pause", function(_, ctx)
        return dev().links - ctx.links0 == 1, (dev().links - ctx.links0) .. " pauses"
    end)
    plan.act(function(_, ctx) ctx.satan.Ref.HitPoints = 4000 end)
    plan.waitUntil(function(_, ctx)
        local run = guardRun(ctx.satan)
        return run ~= nil and run.rage == true, "no rage"
    end, 30, "he rages under half health")
    plan.wait(4)
    plan.check("in a rage his body stays drawn: his walk, no Flap (2026-12-03)", function(_, ctx)
        local sprite = ctx.satan.Ref:GetSprite()
        local anim, overlay = sprite:GetAnimation(), sprite:GetOverlayAnimation()
        return anim == "Walk" and overlay ~= "Flap", anim .. " + " .. tostring(overlay)
    end)
    scissorsClose(plan, "raging scissors")
    forced(plan, "satan", "slam", 18, "raging slam")
    plan.check("raging walls come from all four sides in turn (user requests 2026-12-03)", function(_, ctx)
        local run = guardRun(ctx.satan)
        local seen = {}
        for i, w in ipairs(run and run.walls or {}) do seen[i] = w.side end
        local got = table.concat(seen, " ")
        return got == "top left bottom top right bottom top left bottom", got
    end)
    forced(plan, "satan", "spin", 6, "raging spin")
    plan.check("no Fallen, leech or legs came", function()
        return #enemies(FALLEN) == 0 and #enemies(LEECH) == 0, string.format("%d Fallen, %d leeches",
            #enemies(FALLEN), #enemies(LEECH))
    end)
    win(plan, "Satan killed", SATAN)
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

-- One heart container and a soul heart: paying a one-heart deal would leave
-- the soul heart, less than the heart's worth with a red heart as three soul
-- hearts (user decision 2026-12-03): not paid, one Fallen.
S.add("PLUNDER", "soul_short", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 2, 2, 2)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -2, nil, "fallen")
    end)
    plan.check("a one-heart deal, and its description names one Fallen", function(player, ctx)
        local want = ConchBlessing.Locale.text("ui.plunder.fallen", "1", P().formatHealth(ctx.dps * FALLEN_TIMES),
            P().formatHealth(ctx.dps), tostring(FALLEN_TIMES))
        return ctx.price == PickupPrice.PRICE_ONE_HEART and P().eidLine(ctx.target, player) == want,
            string.format("price %d line %s", ctx.price, tostring(P().eidLine(ctx.target, player)))
    end)
    touch(plan, "1-heart deal with 1 container and 1 soul heart")
    plan.check("one Fallen, no health paid", function(player, ctx)
        local n = #enemies(FALLEN, true)
        return n == 1 and player:GetMaxHearts() == ctx.max0 and player:GetSoulHearts() == ctx.soul0,
            string.format("%d Fallen, containers %d, soul %d", n, player:GetMaxHearts(), player:GetSoulHearts())
    end)
    win(plan, "the Fallen killed", FALLEN)
    plan.check("the deal cost no health", function(player, ctx)
        return player:GetMaxHearts() == ctx.max0 and player:GetHearts() == ctx.red0 and player:GetSoulHearts() == ctx.soul0,
            string.format("containers %d red %d soul %d", player:GetMaxHearts(), player:GetHearts(), player:GetSoulHearts())
    end)
end)

-- One heart container and three soul hearts: the soul hearts left are the
-- heart's worth, so the one-heart deal is paid as usual.
S.add("PLUNDER", "soul_enough", { conditions = true }, function(plan, id)
    setup(plan, id, function(player, ctx)
        setHealth(player, 2, 2, 6)
        ctx.target = spawnPedestal(CollectibleType.COLLECTIBLE_SAD_ONION, -2)
    end)
    plan.check("a one-heart deal, and its description has no plunder line", function(player, ctx)
        return ctx.price == PickupPrice.PRICE_ONE_HEART and P().eidLine(ctx.target, player) == nil,
            string.format("price %d line %s", ctx.price, tostring(P().eidLine(ctx.target, player)))
    end)
    touch(plan, "1-heart deal with 1 container and 3 soul hearts")
    plan.wait(30)
    plan.check("paid with the heart container, the soul hearts kept, no fight", function(player, ctx)
        return player:GetMaxHearts() == ctx.max0 - 2 and player:GetSoulHearts() == ctx.soul0
            and player:GetCollectibleNum(ctx.item) == ctx.held0 + 1 and #enemies(FALLEN) == 0 and #enemies(SATAN) == 0
            and P()._test.fight() == nil, string.format("containers %d -> %d, soul %d -> %d, held %d, %d Fallen",
                ctx.max0, player:GetMaxHearts(), ctx.soul0, player:GetSoulHearts(), player:GetCollectibleNum(ctx.item),
                #enemies(FALLEN))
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
    -- its drops are stopped for a while from here on, too short a while to pick
    -- the item up first where the player has to walk to it
    plan.act(function() for _, npc in ipairs(enemies(GREED, true)) do npc:Kill() end end)
    plan.waitUntil(function() return P()._test.fight() == nil, "fight on" end, 240, "the fight's Greed killed")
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
