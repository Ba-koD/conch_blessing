local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- 욥의 축복 (Job's Blessing): the lifecycle contract and its cases. Every
-- acquisition is a real one: the player walks onto real pickups and
-- pedestals, uses real actives, pills and the Smelter, and every check reads
-- the engine's own counters (coins, hearts, smelted trinkets, item counts).
--
-- Expected amounts come from the user's rules (2026-11-18), never from the
-- implementation: a new passive comes twice, every trinket absorption twice,
-- every pickup absorbed on touch twice, every heal twice, and with more copies
-- held as many times as the copies (user decision 2026-12-14; the cases hold
-- one copy, where it is still twice, unless they say otherwise); actives, cards,
-- runes, pills and a trinket that only reaches the hand stay single; copies
-- never double again; and nothing appears on the floor that would not
-- without the item (the user, 2026-11-19: pickups only add their numbers once
-- more, nothing is spawned). Other acquisition doublers are measured first
-- without the item (the control arm) and then with it: the item arm must be
-- exactly twice the control.
--
-- Run sharing (user request 2026-11-19: fewer restarts). Every case judges
-- the change of the counters it reads between its own before and after, and
-- `fresh` puts back everything a case reads or that changes what the next one
-- sees (floor pickups, coins, keys, bombs, health, held trinkets, the active,
-- Job's Blessing itself; each case takes away the doubler it added). So the
-- cases run back to back in three shared runs (core, items, doublers); each
-- one stays callable alone with its own fresh run. Cases marked manual are
-- measurements (DIAG lines) run by name only.
local TestBench = require("scripts.dev.test_bench")
local S = require("scripts.dev.item_scenarios")
local H = require("scripts.dev.item_test_support")
local C = {}

local GOLDEN = TrinketType.TRINKET_GOLDEN_FLAG
local KEY = "JOBS_BLESSING"

-- Engine enums are read when a step runs, never while this file loads or a
-- plan is built: the offline bench loads and builds every case without the
-- engine's tables. Cases name them as "Table.KEY" strings.
local function enum(path)
    if type(path) ~= "string" then return path end
    local name, key = path:match("^([%w_]+)%.([%w_]+)$")
    return _G[name][key]
end
local GROUPS = { conditions = true }
local function J() return ConchBlessing.jobsblessing end
local function evidence() return J()._test.evidence() end
local function jobId() return ConchBlessing.ItemData.JOBS_BLESSING.id end

local rooms = 0
ConchBlessing:AddCallback(ModCallbacks.MC_POST_NEW_ROOM, function() rooms = rooms + 1 end)

-- ------------------------------------------------------------------ fixtures
local function room() return Game():GetRoom() end
local function spot(dx, dy) return room():GetCenterPos() + Vector(dx or 0, dy or 0) end

local seedCounter = 0
local function spawn(variant, subtype, dx, dy, seed)
    seedCounter = seedCounter + 1
    local entity = Game():Spawn(EntityType.ENTITY_PICKUP, variant, spot(dx, dy), Vector.Zero, nil, subtype,
        seed or (424242 + seedCounter * 7919))
    return entity:ToPickup()
end

local function blackCount(player)
    local mask, n = player:GetBlackHearts(), 0
    while mask > 0 do
        n = n + (mask & 1)
        mask = mask >> 1
    end
    return n
end

local function smeltedOf(player, id)
    if type(player.GetSmeltedTrinkets) ~= "function" then return 0, 0 end
    local entry = player:GetSmeltedTrinkets()[id]
    if type(entry) ~= "table" then return 0, 0 end
    return entry.trinketAmount or 0, entry.goldenTrinketAmount or 0
end

local function wallet(player)
    return {
        coins = player:GetNumCoins(), keys = player:GetNumKeys(), bombs = player:GetNumBombs(),
        red = player:GetHearts(), max = player:GetMaxHearts(), soul = player:GetSoulHearts(),
        black = blackCount(player), eternal = player:GetEternalHearts(), golden = player:GetGoldenHearts(),
        bone = player:GetBoneHearts(), rotten = player:GetRottenHearts(), broken = player:GetBrokenHearts(),
        luck = player.Luck, items = player:GetCollectibleCount(),
        charge = player:GetActiveCharge(ActiveSlot.SLOT_PRIMARY) + player:GetBatteryCharge(ActiveSlot.SLOT_PRIMARY),
        giga = type(player.GetNumGigaBombs) == "function" and player:GetNumGigaBombs() or 0,
    }
end

local function delta(a, b)
    local d = {}
    for k, v in pairs(b) do
        if type(v) == "number" then d[k] = v - (a[k] or 0) end
    end
    return d
end

local function describeDelta(d)
    local parts = {}
    for _, k in ipairs({ "coins", "keys", "bombs", "giga", "red", "max", "soul", "black", "eternal", "golden", "bone",
        "rotten", "broken", "luck", "charge", "items" }) do
        if d[k] and math.abs(d[k]) > 1e-6 then parts[#parts + 1] = string.format("%s%+g", k, d[k]) end
    end
    return #parts > 0 and table.concat(parts, " ") or "no change"
end

-- A pickup still lying on the floor (one playing Collect is already taken).
local function onFloor(variant, subtype)
    local n = 0
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_PICKUP, variant or -1, subtype or -1)) do
        if e:Exists() and e:ToPickup():GetSprite():GetAnimation() ~= "Collect" then n = n + 1 end
    end
    return n
end

local function requireModule(plan)
    plan.require("Job's Blessing module, REPENTOGON callbacks and the item ID", function()
        return J() and J()._test and J().available and jobId() > 0 and true or nil,
            string.format("module=%s available=%s id=%s", tostring(J() ~= nil), tostring(J() and J().available),
                tostring(jobId()))
    end)
end

local function hold(plan, copies)
    plan.act(function(player) S.collectible(player, jobId(), copies or 1) end)
end

local function pinOn(player, entity)
    player.Position = entity.Position
    player.Velocity = Vector.Zero
end

local function settled(player)
    return J()._test.pending()[GetPtrHash(player)] == nil
end

-- Walk onto ctx[key] until the engine takes it, then until the item's copy
-- (a queued collectible) has arrived.
local function take(plan, label, key)
    plan.waitUntil(function(player, ctx)
        local p = ctx[key]
        if not p or not p:Exists() then return player:IsItemQueueEmpty() end
        pinOn(player, p)
        if p.Variant == PickupVariant.PICKUP_COLLECTIBLE then
            return p.SubType == 0 and player:IsItemQueueEmpty(), "taking the pedestal"
        end
        return p:GetSprite():GetAnimation() == "Collect", "walking onto " .. label
    end, 150, label .. " is taken")
    plan.waitUntil(function(player)
        player.Velocity = Vector.Zero
        return settled(player), "its doubling on the way"
    end, 30, label .. ": its doubling has settled")
    plan.wait(2)
end

local function snapshot(plan)
    plan.act(function(player, ctx)
        ctx.before = wallet(player)
        ctx.floorBefore = onFloor(-1)
    end)
end

-- Back to a known state between shared cases, without the item: three full
-- red hearts and nothing else, no coins, keys or bombs, empty hands, no active,
-- nothing on the floor.
local function fresh(plan)
    plan.act(function(player)
        S.collectible(player, jobId(), 0)
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_PICKUP)) do e:Remove() end
        for slot = 0, 1 do
            local t = player:GetTrinket(slot)
            if t > 0 then player:TryRemoveTrinket(t) end
        end
        for slot = 0, 1 do
            if player:GetCard(slot) > 0 then player:SetCard(slot, Card.CARD_NULL) end
            if player:GetPill(slot) > 0 then player:SetPill(slot, PillColor.PILL_NULL) end
        end
        for slot = ActiveSlot.SLOT_SECONDARY, ActiveSlot.SLOT_PRIMARY, -1 do
            local active = player:GetActiveItem(slot)
            if active > 0 then player:RemoveCollectible(active, true, slot) end
        end
        player:AddCoins(-player:GetNumCoins())
        player:AddKeys(-player:GetNumKeys())
        if type(player.GetNumGigaBombs) == "function" and type(player.AddGigaBombs) == "function" then
            player:AddGigaBombs(-player:GetNumGigaBombs())
        end
        player:AddBombs(-player:GetNumBombs())
        if player:HasGoldenKey() and type(player.RemoveGoldenKey) == "function" then player:RemoveGoldenKey() end
        if player:HasGoldenBomb() and type(player.RemoveGoldenBomb) == "function" then player:RemoveGoldenBomb() end
        player:AddBrokenHearts(-player:GetBrokenHearts())
        player:AddGoldenHearts(-player:GetGoldenHearts())
        player:AddEternalHearts(-player:GetEternalHearts())
        player:AddRottenHearts(-player:GetRottenHearts())
        player:AddBoneHearts(-player:GetBoneHearts())
        player:AddSoulHearts(-player:GetSoulHearts())
        player:AddMaxHearts(6 - player:GetMaxHearts())
        player:AddHearts(player:GetMaxHearts() - player:GetHearts())
        player.Position = spot(0, -60)
        player.Velocity = Vector.Zero
    end)
    plan.wait(2)
end

-- A case registered alone (with its own fresh run) and listed for a shared run.
local bundles = { core = {}, items = {}, doublers = {} }
local function case(bundle, name, build)
    S.add(KEY, name, GROUPS, build)
    table.insert(bundles[bundle], name)
end

-- ------------------------------------------------------------------ lifecycle
-- With n copies a real penny gives max(2, n) coins (n > 0) or 1 (n == 0). The copies
-- are set as items handed back (FirstTime false): acquiring the item doubles
-- it like any other item, so a first-time add would give two (its own case).
C.JOBS_BLESSING = { change = function(player, item, previous, wanted)
    if wanted > previous then
        for _ = previous + 1, wanted do player:AddCollectible(item.id, 0, false) end
    else
        for _ = wanted + 1, previous do player:RemoveCollectible(item.id) end
    end
end, stage = function(plan, _, n)
    snapshot(plan)
    plan.act(function(_, ctx) ctx.p = spawn(PickupVariant.PICKUP_COIN, CoinSubType.COIN_PENNY, 0, 90) end)
    take(plan, "a penny", "p")
    local want = n > 0 and math.max(2, n) or 1
    plan.check(string.format("a penny gives %d coin(s) with %d cop%s", want, n, n == 1 and "y" or "ies"),
        function(player, ctx)
            local d = player:GetNumCoins() - ctx.before.coins
            return d == want, "coins +" .. d
        end)
end }

-- ------------------------------------------------------------------ pickups
local function pickupCase(name, label, variant, subtype, expect, prepare, spawnsContents)
    case("core", name, function(plan)
        requireModule(plan)
        if prepare then plan.act(function(player, ctx) prepare(player, ctx) end) end
        hold(plan, 1)
        snapshot(plan)
        plan.act(function(_, ctx) ctx.p = spawn(enum(variant), enum(subtype), 0, 90) end)
        take(plan, label, "p")
        plan.check(label, function(player, ctx)
            local d = delta(ctx.before, wallet(player))
            local ok, why = expect(d, player, ctx)
            return ok, (why and why .. "; " or "") .. describeDelta(d)
        end)
        if not spawnsContents then
            plan.check(label .. ": nothing new appears on the floor", function(_, ctx)
                local floor = onFloor(-1)
                return floor == ctx.floorBefore, string.format("pickups on the floor %d -> %d", ctx.floorBefore, floor)
            end)
        end
    end)
end

local function exactly(field, amount, extra)
    return function(d, player, ctx)
        if d[field] ~= amount then return false, string.format("%s %+d, want %+d", field, d[field], amount) end
        if extra then return extra(d, player, ctx) end
        return true
    end
end

local function missing(n) return function(player) player:AddHearts(-n) end end

-- Without the item nothing doubles: the control arm of every pickup kind below.
case("core", "control", function(plan)
    requireModule(plan)
    plan.act(function(player, ctx)
        H.suppressRandomGoldenPedestals(ctx)
        player:AddHearts(-4)
    end)
    snapshot(plan)
    plan.act(function(_, ctx) ctx.p = spawn(PickupVariant.PICKUP_COIN, CoinSubType.COIN_NICKEL, 0, 90) end)
    take(plan, "a nickel", "p")
    plan.act(function(_, ctx) ctx.p = spawn(PickupVariant.PICKUP_HEART, HeartSubType.HEART_FULL, 0, 90) end)
    take(plan, "a red heart", "p")
    plan.act(function(_, ctx) ctx.p = spawn(PickupVariant.PICKUP_COLLECTIBLE, CollectibleType.COLLECTIBLE_SAD_ONION, 0, 90) end)
    take(plan, "a passive", "p")
    plan.act(function(player, ctx)
        ctx.smelted0 = smeltedOf(player, TrinketType.TRINKET_PETRIFIED_POOP)
        ctx.items0 = player:GetCollectibleNum(CollectibleType.COLLECTIBLE_SAD_ONION, true)
        player:AddTrinket(TrinketType.TRINKET_PETRIFIED_POOP, false)
        player:UseActiveItem(CollectibleType.COLLECTIBLE_SMELTER, UseFlag.USE_NOANIM)
        player:AddSoulHearts(2)
    end)
    plan.wait(6)
    plan.check("without the item: 5 coins, 1 heart healed, 1 item, 1 smelt, 1 soul heart", function(player, ctx)
        local d = delta(ctx.before, wallet(player))
        local n = smeltedOf(player, TrinketType.TRINKET_PETRIFIED_POOP) - ctx.smelted0
        return d.coins == 5 and d.red == 2 and d.items == 1 and n == 1 and d.soul == 2,
            string.format("%s smelted %+d", describeDelta(d), n)
    end)
end)

pickupCase("penny", "a penny gives 2 coins", "PickupVariant.PICKUP_COIN", "CoinSubType.COIN_PENNY", exactly("coins", 2))
pickupCase("nickel", "a nickel gives 10 coins", "PickupVariant.PICKUP_COIN", "CoinSubType.COIN_NICKEL", exactly("coins", 10))
pickupCase("dime", "a dime gives 20 coins", "PickupVariant.PICKUP_COIN", "CoinSubType.COIN_DIME", exactly("coins", 20))
pickupCase("double_penny", "a double penny gives 4 coins", "PickupVariant.PICKUP_COIN", "CoinSubType.COIN_DOUBLEPACK",
    exactly("coins", 4))
pickupCase("lucky_penny", "a lucky penny gives 2 coins and +2 luck", "PickupVariant.PICKUP_COIN",
    "CoinSubType.COIN_LUCKYPENNY", exactly("coins", 2, function(d) return math.abs(d.luck - 2) < 1e-6, "luck" end))
pickupCase("key", "a key gives 2 keys", "PickupVariant.PICKUP_KEY", "KeySubType.KEY_NORMAL", exactly("keys", 2))
pickupCase("key_ring", "a key ring gives 4 keys", "PickupVariant.PICKUP_KEY", "KeySubType.KEY_DOUBLEPACK", exactly("keys", 4))
pickupCase("golden_key", "a golden key is taken and no keys come with it", "PickupVariant.PICKUP_KEY",
    "KeySubType.KEY_GOLDEN", function(d, player)
        return player:HasGoldenKey() and d.keys == 0, "golden key " .. tostring(player:HasGoldenKey())
    end)
pickupCase("bomb", "a bomb gives 2 bombs", "PickupVariant.PICKUP_BOMB", "BombSubType.BOMB_NORMAL", exactly("bombs", 2))
pickupCase("double_bomb", "a double bomb gives 4 bombs", "PickupVariant.PICKUP_BOMB", "BombSubType.BOMB_DOUBLEPACK",
    exactly("bombs", 4))
pickupCase("golden_bomb", "a golden bomb is taken and no bombs come with it", "PickupVariant.PICKUP_BOMB",
    "BombSubType.BOMB_GOLDEN", function(d, player)
        return player:HasGoldenBomb() and d.bombs == 0, "golden bomb " .. tostring(player:HasGoldenBomb())
    end)
pickupCase("red_heart", "a red heart heals 2 hearts, not 4", "PickupVariant.PICKUP_HEART", "HeartSubType.HEART_FULL",
    exactly("red", 4), missing(4))
pickupCase("half_heart", "a half heart heals 1 heart", "PickupVariant.PICKUP_HEART", "HeartSubType.HEART_HALF",
    exactly("red", 2), missing(4))
pickupCase("double_heart", "a double heart heals 4 hearts", "PickupVariant.PICKUP_HEART", "HeartSubType.HEART_DOUBLEPACK",
    exactly("red", 8), function(player) player:AddMaxHearts(6); player:AddHearts(-player:GetHearts() + 2) end)
pickupCase("scared_heart", "a scared heart heals 2 hearts", "PickupVariant.PICKUP_HEART", "HeartSubType.HEART_SCARED",
    exactly("red", 4), missing(4))
pickupCase("soul_heart", "a soul heart gives 2 soul hearts", "PickupVariant.PICKUP_HEART", "HeartSubType.HEART_SOUL",
    exactly("soul", 4))
pickupCase("half_soul", "a half soul heart gives 1 soul heart", "PickupVariant.PICKUP_HEART", "HeartSubType.HEART_HALF_SOUL",
    exactly("soul", 2))
pickupCase("black_heart", "a black heart gives 2 black hearts", "PickupVariant.PICKUP_HEART", "HeartSubType.HEART_BLACK",
    exactly("soul", 4, function(d) return d.black == 2, "black hearts " .. d.black end))
pickupCase("eternal_heart", "two eternal halves make a heart container", "PickupVariant.PICKUP_HEART",
    "HeartSubType.HEART_ETERNAL", exactly("max", 2, function(_, player) return player:GetEternalHearts() == 0, "eternal left" end))
pickupCase("golden_heart", "a golden heart gives 2 golden hearts", "PickupVariant.PICKUP_HEART", "HeartSubType.HEART_GOLDEN",
    exactly("golden", 2))
pickupCase("bone_heart", "a bone heart gives 2 bone hearts", "PickupVariant.PICKUP_HEART", "HeartSubType.HEART_BONE",
    exactly("bone", 2))
pickupCase("rotten_heart", "a rotten heart gives 2 rotten hearts", "PickupVariant.PICKUP_HEART", "HeartSubType.HEART_ROTTEN",
    exactly("rotten", 2), missing(4))
pickupCase("blended_heart", "a blended heart with room for red heals 2 red hearts", "PickupVariant.PICKUP_HEART",
    "HeartSubType.HEART_BLENDED", function(d) return d.red == 4 and d.soul == 0, "red/soul" end, missing(4))
pickupCase("battery", "a micro battery charges 4", "PickupVariant.PICKUP_LIL_BATTERY", "BatterySubType.BATTERY_MICRO",
    exactly("charge", 4), function(player)
        player:AddCollectible(CollectibleType.COLLECTIBLE_MEGA_BLAST, 0, false)
        player:SetActiveCharge(0, ActiveSlot.SLOT_PRIMARY)
    end)
-- With The Battery a pickup that fills the item to the top could have
-- overcharged: its repeat goes into the battery (+2 then +2 more).
case("core", "battery_cap", function(plan)
    requireModule(plan)
    plan.act(function(player)
        player:AddCollectible(CollectibleType.COLLECTIBLE_BATTERY, 0, false)
        player:AddCollectible(CollectibleType.COLLECTIBLE_D6, 0, false)
        player:SetActiveCharge(4, ActiveSlot.SLOT_PRIMARY)
    end)
    hold(plan, 1)
    snapshot(plan)
    plan.act(function(_, ctx) ctx.p = spawn(PickupVariant.PICKUP_LIL_BATTERY, BatterySubType.BATTERY_MICRO, 0, 90) end)
    take(plan, "a micro battery at 4 of 6 charges", "p")
    plan.check("with The Battery a micro battery that fills the item adds 2 more into the battery", function(player, ctx)
        local d = delta(ctx.before, wallet(player))
        local battery = player:GetBatteryCharge(ActiveSlot.SLOT_PRIMARY)
        return d.charge == 4 and battery == 2, string.format("charge %+d, battery %d", d.charge, battery)
    end)
    plan.act(function(player) S.collectible(player, CollectibleType.COLLECTIBLE_BATTERY, 0) end)
end)

-- Bought for 5 coins: paid once, two keys.
case("core", "shop_key", function(plan)
    requireModule(plan)
    plan.act(function(player) player:AddCoins(10) end)
    hold(plan, 1)
    snapshot(plan)
    plan.act(function(_, ctx)
        ctx.p = spawn(PickupVariant.PICKUP_KEY, KeySubType.KEY_NORMAL, 0, 90)
        ctx.p.AutoUpdatePrice = false
        ctx.p.Price = 5
    end)
    take(plan, "a key for sale", "p")
    plan.check("a bought key costs 5 coins once and gives 2 keys", function(player, ctx)
        local d = delta(ctx.before, wallet(player))
        return d.coins == -5 and d.keys == 2, describeDelta(d)
    end)
end)

-- A giga bomb: whatever counters the engine raises for it alone (the control,
-- taken first without the item), the item raises each of them twice as much.
case("core", "giga_bomb", function(plan)
    requireModule(plan)
    plan.require("REPENTOGON's giga bomb counter", function(player)
        local ok = type(player.GetNumGigaBombs) == "function" and type(player.AddGigaBombs) == "function"
        return ok or nil, ok and "present" or "missing"
    end)
    for _, arm in ipairs({ "control", "item" }) do
        if arm == "item" then hold(plan, 1) end
        plan.act(function(player, ctx)
            ctx[arm] = wallet(player)
            ctx.p = spawn(PickupVariant.PICKUP_BOMB, BombSubType.BOMB_GIGA, 0, 90)
        end)
        take(plan, arm .. " giga bomb", "p")
        plan.act(function(player, ctx) ctx[arm] = delta(ctx[arm], wallet(player)) end)
    end
    plan.check("a giga bomb raises each counter twice as much as without the item", function(_, ctx)
        local c, i = ctx.control, ctx.item
        local ok = c.giga > 0 and i.giga == 2 * c.giga and i.bombs == 2 * c.bombs
        return ok, string.format("control giga %+d bombs %+d, item giga %+d bombs %+d", c.giga, c.bombs, i.giga, i.bombs)
    end)
end)

-- A sack's contents are new pickups on the floor: the sack is not repeated.
pickupCase("sack", "a sack opens once and no second sack appears", "PickupVariant.PICKUP_GRAB_BAG", "SackSubType.SACK_NORMAL",
    function()
        local left = onFloor(PickupVariant.PICKUP_GRAB_BAG)
        return left == 0, "sacks left " .. left
    end, nil, true)
pickupCase("card", "a card stays single", "PickupVariant.PICKUP_TAROTCARD", "Card.CARD_FOOL",
    function(_, player, ctx)
        local held = (player:GetCard(0) == Card.CARD_FOOL and 1 or 0) + (player:GetCard(1) == Card.CARD_FOOL and 1 or 0)
        local floor = onFloor(PickupVariant.PICKUP_TAROTCARD)
        return held == 1 and floor == 0, "held " .. held .. " on floor " .. floor
    end)
pickupCase("pill", "a pill stays single and becomes its horse pill", "PickupVariant.PICKUP_PILL", "PillColor.PILL_BLUE_BLUE",
    function(_, player, ctx)
        local floor = onFloor(PickupVariant.PICKUP_PILL)
        return player:GetPill(0) == PillColor.PILL_BLUE_BLUE | PillColor.PILL_GIANT_FLAG and floor == 0, "pill " .. player:GetPill(0) .. " on floor " .. floor
    end)

-- Bought for 3 coins: paid once, two hearts.
case("core", "shop_pickup", function(plan)
    requireModule(plan)
    plan.act(function(player) player:AddCoins(10); player:AddHearts(-4) end)
    hold(plan, 1)
    snapshot(plan)
    plan.act(function(_, ctx)
        ctx.p = spawn(PickupVariant.PICKUP_HEART, HeartSubType.HEART_FULL, 0, 90)
        ctx.p.AutoUpdatePrice = false
        ctx.p.Price = 3
    end)
    take(plan, "a heart for sale", "p")
    plan.check("a bought heart costs 3 coins once and heals 2 hearts", function(player, ctx)
        local d = delta(ctx.before, wallet(player))
        return d.coins == -3 and d.red == 4, describeDelta(d)
    end)
end)

-- Three pennies in a row: 6 coins, nothing left anywhere.
case("core", "three_pennies", function(plan)
    requireModule(plan)
    hold(plan, 1)
    snapshot(plan)
    for i = 1, 3 do
        plan.act(function(_, ctx) ctx.p = spawn(PickupVariant.PICKUP_COIN, CoinSubType.COIN_PENNY, 0, 90) end)
        take(plan, "penny " .. i, "p")
    end
    plan.check("three pennies give exactly 6 coins and leave nothing on the floor", function(player, ctx)
        local d = player:GetNumCoins() - ctx.before.coins
        return d == 6 and onFloor(-1) == ctx.floorBefore, string.format("coins +%d floor %d", d, onFloor(-1))
    end)
end)

-- Half a heart short of full: a red heart fills it, the rest is lost as a
-- double heart's is, and nothing is left behind.
case("core", "full_health", function(plan)
    requireModule(plan)
    plan.act(function(player) player:AddHearts(-1) end)
    hold(plan, 1)
    snapshot(plan)
    plan.act(function(_, ctx) ctx.p = spawn(PickupVariant.PICKUP_HEART, HeartSubType.HEART_FULL, 0, 90) end)
    take(plan, "a red heart at half a heart short", "p")
    plan.check("health is full and no heart is left on the floor", function(player, ctx)
        return player:GetHearts() == player:GetMaxHearts() and onFloor(-1) == ctx.floorBefore,
            string.format("red %d/%d floor %d", player:GetHearts(), player:GetMaxHearts(), onFloor(-1))
    end)
end)

-- ------------------------------------------------------------------ healing
local function healCase(name, label, act, field, amount, prepare)
    case("core", name, function(plan)
        requireModule(plan)
        if prepare then plan.act(function(player, ctx) prepare(player, ctx) end) end
        hold(plan, 1)
        snapshot(plan)
        plan.act(function(player) act(player) end)
        plan.wait(3)
        plan.check(label, function(player, ctx)
            local d = delta(ctx.before, wallet(player))
            return d[field] == amount, describeDelta(d)
        end)
    end)
end

healCase("yum_heart", "Yum Heart heals 2 hearts", function(player)
    player:UseActiveItem(CollectibleType.COLLECTIBLE_YUM_HEART, UseFlag.USE_NOANIM)
end, "red", 4, missing(4))
healCase("heal_direct", "a heal of 1 heart from an effect heals 2", function(player) player:AddHearts(2) end, "red", 4, missing(4))
healCase("soul_direct", "1 soul heart from an effect gives 2", function(player) player:AddSoulHearts(2) end, "soul", 4)
healCase("containers", "a heart container is not healing: +1 only", function(player) player:AddMaxHearts(2) end, "max", 2)
healCase("broken", "a broken heart is not healing: +1 only", function(player) player:AddBrokenHearts(1) end, "broken", 1)
healCase("damage", "losing hearts is not halved or doubled", function(player) player:AddHearts(-2) end, "red", -2)

-- ------------------------------------------------------------------ items
local function pedestalCase(name, label, itemName, expectCount, prepare, check, dressPedestal, finish)
    case("items", name, function(plan)
        local function item() return enum(itemName) end
        requireModule(plan)
        plan.act(function(player, ctx)
            H.suppressRandomGoldenPedestals(ctx)
            if prepare then prepare(player, ctx) end
        end)
        hold(plan, 1)
        snapshot(plan)
        plan.act(function(player, ctx)
            ctx.held0 = player:GetCollectibleNum(item(), true)
            ctx.p = spawn(PickupVariant.PICKUP_COLLECTIBLE, item(), 0, 90)
            if dressPedestal then dressPedestal(ctx.p) end
        end)
        take(plan, label, "p")
        plan.check(label, function(player, ctx)
            local gained = player:GetCollectibleNum(item(), true) - ctx.held0
            local ok, why = true, nil
            if check then ok, why = check(player, ctx) end
            return gained == expectCount and ok, string.format("gained %d (want %d)%s; %s", gained, expectCount,
                why and (", " .. why) or "", describeDelta(delta(ctx.before, wallet(player))))
        end)
        if finish then plan.act(function(player, ctx) finish(player, ctx) end) end
    end)
end

pedestalCase("passive", "a passive pedestal gives 2 copies", "CollectibleType.COLLECTIBLE_SAD_ONION", 2)
pedestalCase("familiar", "a familiar pedestal gives 2 copies and 2 more familiars", "CollectibleType.COLLECTIBLE_BROTHER_BOBBY",
    2, function(_, ctx) ctx.bobbies = #Isaac.FindByType(EntityType.ENTITY_FAMILIAR, FamiliarVariant.BROTHER_BOBBY) end,
    function(_, ctx)
        local n = #Isaac.FindByType(EntityType.ENTITY_FAMILIAR, FamiliarVariant.BROTHER_BOBBY) - ctx.bobbies
        return n == 2, "familiars +" .. n
    end)
-- With the Schoolbag's second slot free, a doubled active would show as a
-- second one held; nothing may land on the floor either.
pedestalCase("active", "an active pedestal stays single (Schoolbag's second slot stays empty)",
    "CollectibleType.COLLECTIBLE_BEAN", 1,
    function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_SCHOOLBAG, 0, false) end,
    function(player, ctx)
        local second = player:GetActiveItem(ActiveSlot.SLOT_SECONDARY)
        local floor = 0
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COLLECTIBLE)) do
            if e:Exists() and e.SubType ~= 0 then floor = floor + 1 end
        end
        return second == 0 and floor == 0, string.format("second slot %d, items on the floor %d", second, floor)
    end, nil,
    function(player) S.collectible(player, CollectibleType.COLLECTIBLE_SCHOOLBAG, 0) end)
pedestalCase("quest", "a quest item comes twice too", "CollectibleType.COLLECTIBLE_KEY_PIECE_1", 2)
pedestalCase("quarter", "A Quarter gives 2 copies and 50 coins", "CollectibleType.COLLECTIBLE_QUARTER", 2, nil,
    function(player, ctx) local d = player:GetNumCoins() - ctx.before.coins; return d == 50, "coins +" .. d end)
pedestalCase("shop_item", "a 15-coin item is paid once and comes twice", "CollectibleType.COLLECTIBLE_INNER_EYE", 2,
    function(player) player:AddCoins(20) end,
    function(player, ctx) local d = player:GetNumCoins() - ctx.before.coins; return d == -15, "coins " .. d end,
    function(p) p.AutoUpdatePrice = false; p.Price = 15 end)
pedestalCase("devil_deal", "a one-heart devil deal costs one heart container once and comes twice",
    "CollectibleType.COLLECTIBLE_CRICKETS_HEAD", 2, nil,
    function(player, ctx) local d = player:GetMaxHearts() - ctx.before.max; return d == -2, "max hearts " .. d end,
    function(p) p.ShopItemId = -2; p.Price = PickupPrice.PRICE_ONE_HEART; p.AutoUpdatePrice = true end)
-- Hearts an item gives as it is added come with the item: two Breakfasts heal
-- what two Breakfasts heal (like A Quarter's coins), not four times one.
pedestalCase("breakfast", "two Breakfasts: two containers' and two heals' worth, not four heals",
    "CollectibleType.COLLECTIBLE_BREAKFAST", 2,
    function(player, ctx)
        player:AddMaxHearts(12)
        player:AddHearts(2 - player:GetHearts())
        ctx.itemHearts0 = evidence().itemHearts
    end,
    function(player, ctx)
        local config = Isaac.GetItemConfig():GetCollectible(CollectibleType.COLLECTIBLE_BREAKFAST)
        local d = delta(ctx.before, wallet(player))
        local wantMax, wantRed = 2 * config.AddMaxHearts, 2 * config.AddHearts
        return d.max == wantMax and d.red == wantRed,
            string.format("max %+d red %+d (want %+d %+d), heals inside an item add %d", d.max, d.red, wantMax, wantRed,
                evidence().itemHearts - ctx.itemHearts0)
    end)

-- Job's Blessing itself is an item like any other: taken, it comes as many
-- times as the copies held before it, never fewer than twice (2, then 4).
case("items", "itself", function(plan)
    requireModule(plan)
    plan.act(function(player, ctx)
        H.suppressRandomGoldenPedestals(ctx)
        ctx.p = spawn(PickupVariant.PICKUP_COLLECTIBLE, jobId(), 0, 90)
    end)
    take(plan, "Job's Blessing", "p")
    plan.check("taking Job's Blessing gives two of it", function(player)
        local n = player:GetCollectibleNum(jobId(), true)
        return n == 2, "held " .. n
    end)
    plan.act(function(_, ctx) ctx.p = spawn(PickupVariant.PICKUP_COLLECTIBLE, jobId(), 0, 90) end)
    take(plan, "a second Job's Blessing", "p")
    plan.check("taking another while holding two gives two more: four held", function(player)
        local n = player:GetCollectibleNum(jobId(), true)
        return n == 4, "held " .. n
    end)
end)

-- Two items in one choice group: the other one goes, the taken one comes twice.
case("items", "choice", function(plan)
    requireModule(plan)
    plan.act(function(_, ctx) H.suppressRandomGoldenPedestals(ctx) end)
    hold(plan, 1)
    plan.act(function(player, ctx)
        ctx.a0 = player:GetCollectibleNum(CollectibleType.COLLECTIBLE_SPOON_BENDER, true)
        ctx.b0 = player:GetCollectibleNum(CollectibleType.COLLECTIBLE_CUPIDS_ARROW, true)
        ctx.p = spawn(PickupVariant.PICKUP_COLLECTIBLE, CollectibleType.COLLECTIBLE_SPOON_BENDER, -60, 90)
        ctx.q = spawn(PickupVariant.PICKUP_COLLECTIBLE, CollectibleType.COLLECTIBLE_CUPIDS_ARROW, 60, 90)
        ctx.p.OptionsPickupIndex, ctx.q.OptionsPickupIndex = 3, 3
    end)
    take(plan, "one choice", "p")
    plan.check("the chosen item comes twice and the other choice is gone", function(player, ctx)
        local a = player:GetCollectibleNum(CollectibleType.COLLECTIBLE_SPOON_BENDER, true) - ctx.a0
        local b = player:GetCollectibleNum(CollectibleType.COLLECTIBLE_CUPIDS_ARROW, true) - ctx.b0
        local other = ctx.q:Exists() and ctx.q.SubType ~= 0
        return a == 2 and b == 0 and not other, string.format("chosen +%d other +%d other pedestal %s", a, b, tostring(other))
    end)
end)

-- An item handed over by an effect is an acquisition too (FirstTime); one
-- handed back is not.
case("items", "granted", function(plan)
    requireModule(plan)
    hold(plan, 1)
    plan.act(function(player, ctx)
        ctx.a0 = player:GetCollectibleNum(CollectibleType.COLLECTIBLE_WIRE_COAT_HANGER, true)
        ctx.b0 = player:GetCollectibleNum(CollectibleType.COLLECTIBLE_STEVEN, true)
        player:AddCollectible(CollectibleType.COLLECTIBLE_WIRE_COAT_HANGER, 0, true)
        player:AddCollectible(CollectibleType.COLLECTIBLE_STEVEN, 0, false)
    end)
    plan.waitUntil(function(player) return settled(player), "copies" end, 20, "copies given")
    plan.check("a new item handed over comes twice; one handed back stays single", function(player, ctx)
        local a = player:GetCollectibleNum(CollectibleType.COLLECTIBLE_WIRE_COAT_HANGER, true) - ctx.a0
        local b = player:GetCollectibleNum(CollectibleType.COLLECTIBLE_STEVEN, true) - ctx.b0
        return a == 2 and b == 1, string.format("first-time +%d, handed back +%d", a, b)
    end)
end)

-- ------------------------------------------------------------------ trinkets
local FIXTURE_TRINKET = TrinketType.TRINKET_PETRIFIED_POOP

-- `act` absorbs (or not) the fixture trinket; the smelted counts must rise by
-- exactly the wanted amounts. `quiet` waits a full sweep to prove nothing came.
local function trinketCase(name, label, act, wantNormal, wantGolden, wantHeld, quiet)
    case("items", name, function(plan)
        requireModule(plan)
        hold(plan, 1)
        plan.wait(1)
        plan.act(function(player, ctx)
            ctx.n0, ctx.g0 = smeltedOf(player, FIXTURE_TRINKET)
            act(player, ctx)
        end)
        if quiet then
            plan.wait(J() and J().smeltSweep + 5 or 35)
        else
            plan.waitUntil(function(player, ctx)
                local n, g = smeltedOf(player, FIXTURE_TRINKET)
                return n - ctx.n0 >= wantNormal and g - ctx.g0 >= wantGolden, "smelted"
            end, 40, "the absorption is repeated")
            -- A whole sweep more, so a late extra repeat would show.
            plan.wait(J() and J().smeltSweep + 5 or 35)
        end
        plan.check(label, function(player, ctx)
            local n, g = smeltedOf(player, FIXTURE_TRINKET)
            local held = (player:GetTrinket(0) & ~GOLDEN == FIXTURE_TRINKET and 1 or 0)
                + (player:GetTrinket(1) & ~GOLDEN == FIXTURE_TRINKET and 1 or 0)
            return n - ctx.n0 == wantNormal and g - ctx.g0 == wantGolden and held == wantHeld,
                string.format("smelted %+d golden %+d held %d (want %+d/%+d/%d)", n - ctx.n0, g - ctx.g0, held,
                    wantNormal, wantGolden, wantHeld)
        end)
    end)
end

-- Taken into the hand: no absorption, nothing doubles.
case("items", "trinket_hand", function(plan)
    requireModule(plan)
    hold(plan, 1)
    plan.act(function(player, ctx)
        local n, g = smeltedOf(player, FIXTURE_TRINKET)
        ctx.n0 = n + g
        ctx.p = spawn(PickupVariant.PICKUP_TRINKET, FIXTURE_TRINKET, 0, 90)
    end)
    take(plan, "a trinket", "p")
    plan.wait(J() and J().smeltSweep + 5 or 35)
    plan.check("a trinket taken into the hand is not absorbed: 1 held, none smelted", function(player, ctx)
        local n, g = smeltedOf(player, FIXTURE_TRINKET)
        n = n + g - ctx.n0
        -- A trinket that appears may roll golden; it is the same trinket.
        local held = (player:GetTrinket(0) & ~GOLDEN == FIXTURE_TRINKET and 1 or 0)
            + (player:GetTrinket(1) & ~GOLDEN == FIXTURE_TRINKET and 1 or 0)
        return n == 0 and held == 1, string.format("smelted %+d held %d", n, held)
    end)
end)
trinketCase("smelter", "the Smelter absorbs a held trinket twice", function(player)
    player:AddTrinket(FIXTURE_TRINKET, false)
    player:UseActiveItem(CollectibleType.COLLECTIBLE_SMELTER, UseFlag.USE_NOANIM)
end, 2, 0, 0)
-- A trinket picked up from the floor and then smelted: the engine sends no
-- trinket event for this smelt (measured 2026-11-19), so the sweep doubles it.
case("items", "smelter_after_pickup", function(plan)
    requireModule(plan)
    hold(plan, 1)
    -- A trinket that appears may roll golden: both kinds count as its copies.
    local function copies(player)
        local n, g = smeltedOf(player, FIXTURE_TRINKET)
        return n + g
    end
    plan.act(function(player, ctx)
        ctx.n0 = copies(player)
        ctx.p = spawn(PickupVariant.PICKUP_TRINKET, FIXTURE_TRINKET, 0, 90)
    end)
    take(plan, "a trinket from the floor", "p")
    plan.act(function(player) player:UseActiveItem(CollectibleType.COLLECTIBLE_SMELTER, UseFlag.USE_NOANIM) end)
    plan.waitUntil(function(player, ctx) return copies(player) - ctx.n0 >= 2, "smelted" end,
        (J() and J().smeltSweep or 30) + 10, "the sweep repeats the absorption")
    plan.wait(J() and J().smeltSweep + 5 or 35)
    plan.check("a floor trinket smelted from the hand is absorbed twice", function(player, ctx)
        local n = copies(player) - ctx.n0
        return n == 2, string.format("smelted %+d", n)
    end)
end)
trinketCase("smelter_golden", "the Smelter absorbs a golden trinket twice as golden", function(player)
    player:AddTrinket(FIXTURE_TRINKET | GOLDEN, false)
    player:UseActiveItem(CollectibleType.COLLECTIBLE_SMELTER, UseFlag.USE_NOANIM)
end, 0, 2, 0)
trinketCase("gulp", "Gulp! absorbs a held trinket twice", function(player)
    player:AddTrinket(FIXTURE_TRINKET, false)
    player:UsePill(PillEffect.PILLEFFECT_GULP, PillColor.PILL_BLUE_BLUE, UseFlag.USE_NOANIM)
end, 2, 0, 0)
trinketCase("smelt_direct", "an absorption by another effect is doubled", function(player)
    player:AddSmeltedTrinket(FIXTURE_TRINKET, true)
end, 2, 0, 0)
-- Two absorptions (+2, each repeated: +2) and one removal (-1) in one update: +3.
trinketCase("smelt_and_remove", "two absorptions and a removal in one update: +2 +2 copies -1", function(player)
    player:AddSmeltedTrinket(FIXTURE_TRINKET, false)
    player:AddSmeltedTrinket(FIXTURE_TRINKET, false)
    player:TryRemoveSmeltedTrinket(FIXTURE_TRINKET)
end, 3, 0, 0)
trinketCase("moms_box", "Mom's Box is no absorption", function(player)
    player:AddCollectible(CollectibleType.COLLECTIBLE_MOMS_BOX, 0, false)
    player:AddTrinket(FIXTURE_TRINKET, false)
end, 0, 0, 1, true)

-- An innate trinket (the Hermit Crab's kind) is held, not absorbed.
local INNATE_GROUP = "ConchBlessingJobsBlessingBench"
case("items", "innate_trinket", function(plan)
    requireModule(plan)
    plan.require("REPENTOGON's innate trinkets", function(player)
        local ok = type(player.AddInnateTrinket) == "function" and type(player.RemoveInnateTrinket) == "function"
        return ok or nil, ok and "present" or "missing"
    end)
    hold(plan, 1)
    plan.wait(1)
    plan.act(function(player, ctx)
        local n, g = smeltedOf(player, FIXTURE_TRINKET)
        ctx.n0 = n + g
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function() player:RemoveInnateTrinket(FIXTURE_TRINKET, 1, INNATE_GROUP) end)
        player:AddInnateTrinket(FIXTURE_TRINKET, 1, INNATE_GROUP, -1, false)
    end)
    plan.wait(J() and J().smeltSweep + 5 or 35)
    plan.check("an innate trinket is not absorbed: none smelted, one innate copy", function(player, ctx)
        local n, g = smeltedOf(player, FIXTURE_TRINKET)
        local innate = player:GetInnateTrinketCount(FIXTURE_TRINKET, INNATE_GROUP)
        return n + g - ctx.n0 == 0 and innate == 1, string.format("smelted %+d innate %d", n + g - ctx.n0, innate)
    end)
end)

-- Taken one right after another, before any copy arrives (user request
-- 2026-12-14: "처리 순서"): two Job's Blessings end as two after each other
-- do (four), and a passive taken right after one counts the copies still on
-- the way (holding two: four of it); nothing more arrives afterwards.
case("items", "order", function(plan)
    requireModule(plan)
    plan.act(function(player, ctx)
        ctx.given0 = evidence().collectibles
        player:AddCollectible(jobId(), 0, true)
        player:AddCollectible(jobId(), 0, true)
    end)
    plan.waitUntil(function(player) return settled(player), "copies on the way" end, 30, "the copies have arrived")
    plan.wait(10)
    plan.check("two taken in one update: four held, two copies given", function(player, ctx)
        local n = player:GetCollectibleNum(jobId(), true)
        local given = evidence().collectibles - ctx.given0
        return n == 4 and given == 2, string.format("held %d, copies given %d", n, given)
    end)
    plan.act(function(player, ctx)
        S.collectible(player, jobId(), 2)
        ctx.onion0 = player:GetCollectibleNum(CollectibleType.COLLECTIBLE_SAD_ONION, true)
        player:AddCollectible(jobId(), 0, true)
        player:AddCollectible(CollectibleType.COLLECTIBLE_SAD_ONION, 0, true)
    end)
    plan.waitUntil(function(player) return settled(player), "copies on the way" end, 30, "the copies have arrived")
    plan.wait(10)
    plan.check("holding two, Job's Blessing then a passive in one update: four of each", function(player, ctx)
        local n = player:GetCollectibleNum(jobId(), true)
        local onion = player:GetCollectibleNum(CollectibleType.COLLECTIBLE_SAD_ONION, true) - ctx.onion0
        return n == 4 and onion == 4, string.format("held %d, passive +%d", n, onion)
    end)
end)

-- Copies stack (user decision 2026-12-14): with three held, everything comes
-- three times: a nickel's coins, half a heart, a passive and a smelt.
case("items", "stack", function(plan)
    requireModule(plan)
    plan.act(function(player, ctx)
        H.suppressRandomGoldenPedestals(ctx)
        player:AddMaxHearts(12 - player:GetMaxHearts())
        player:AddHearts(2 - player:GetHearts())
    end)
    hold(plan, 3)
    snapshot(plan)
    plan.act(function(_, ctx) ctx.p = spawn(PickupVariant.PICKUP_COIN, CoinSubType.COIN_NICKEL, 0, 90) end)
    take(plan, "a nickel", "p")
    plan.act(function(_, ctx) ctx.p = spawn(PickupVariant.PICKUP_HEART, HeartSubType.HEART_HALF, 0, 90) end)
    take(plan, "half a red heart", "p")
    plan.act(function(player, ctx)
        ctx.onion0 = player:GetCollectibleNum(CollectibleType.COLLECTIBLE_SAD_ONION, true)
        ctx.p = spawn(PickupVariant.PICKUP_COLLECTIBLE, CollectibleType.COLLECTIBLE_SAD_ONION, 0, 90)
    end)
    take(plan, "a passive pedestal", "p")
    plan.act(function(player, ctx)
        ctx.smelt0 = smeltedOf(player, FIXTURE_TRINKET)
        player:AddTrinket(FIXTURE_TRINKET, false)
        player:UseActiveItem(CollectibleType.COLLECTIBLE_SMELTER, UseFlag.USE_NOANIM)
    end)
    plan.waitUntil(function(player, ctx) return smeltedOf(player, FIXTURE_TRINKET) - ctx.smelt0 >= 3, "smelted" end,
        40, "the smelt comes three times")
    plan.wait(5)
    plan.check("with three copies: a nickel gives 15 coins, half a heart heals 1.5, a passive 3 copies, a smelt 3",
        function(player, ctx)
            local d = delta(ctx.before, wallet(player))
            local onion = player:GetCollectibleNum(CollectibleType.COLLECTIBLE_SAD_ONION, true) - ctx.onion0
            local smelt = smeltedOf(player, FIXTURE_TRINKET) - ctx.smelt0
            return d.coins == 15 and d.red == 3 and onion == 3 and smelt == 3,
                string.format("passive +%d smelted %+d; %s", onion, smelt, describeDelta(d))
        end)
end)

-- D4 rerolls every item; a reroll replaces (FirstTime false, measured), so it
-- brings no copy and the item total does not grow (D4 may lose an item). Job's
-- Blessing is held as an innate item here, which D4 does not reroll, so it is
-- still held while every new item arrives. It runs last in the shared run:
-- what D4 leaves behind is random. An item D4 rolls may itself hand over a
-- new item (measured 2026-12-15: Astro's Blood Of Hatred adds itself once
-- more as a first pickup), which is an acquisition like any other and comes
-- with its copy; so the first-time adds of passives seen during the reroll,
-- less the copies themselves, are what may grow the total and bring copies.
local D4_GROUP = "ConchBlessingJobsBlessingBench"
local d4Watch
if ModCallbacks.MC_POST_ADD_COLLECTIBLE then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_ADD_COLLECTIBLE, function(_, id, _, firstTime)
        if not d4Watch or not firstTime then return end
        local config = Isaac.GetItemConfig():GetCollectible(id)
        if config and config.Type ~= ItemType.ITEM_ACTIVE then d4Watch.first = d4Watch.first + 1 end
    end)
end
case("items", "d4", function(plan)
    requireModule(plan)
    plan.require("REPENTOGON's innate items", function(player)
        local ok = type(player.AddInnateCollectible) == "function" and type(player.RemoveInnateCollectible) == "function"
        return ok or nil, ok and "present" or "missing"
    end)
    plan.act(function(player, ctx)
        S.collectible(player, jobId(), 0)
        player:AddInnateCollectible(jobId(), 1, D4_GROUP)
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function() player:RemoveInnateCollectible(jobId(), 1, D4_GROUP) end)
        for _, id in ipairs({ CollectibleType.COLLECTIBLE_SAD_ONION, CollectibleType.COLLECTIBLE_SPOON_BENDER,
            CollectibleType.COLLECTIBLE_SKATOLE }) do player:AddCollectible(id, 0, false) end
    end)
    plan.wait(3)
    plan.require("the innate copy counts as held", function(player)
        return J()._test.holds(player) or nil, "held " .. player:GetCollectibleNum(jobId())
    end)
    plan.act(function(player, ctx)
        ctx.total = player:GetCollectibleCount()
        ctx.given = evidence().collectibles
        ctx.notFirst = evidence().notFirst
        d4Watch = { first = 0 }
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function() d4Watch = nil end)
        player:UseActiveItem(CollectibleType.COLLECTIBLE_D4, UseFlag.USE_NOANIM)
    end)
    plan.wait(6)
    plan.check("D4's new items are no acquisitions: seen while held, no copy, the total does not grow", function(player, ctx)
        local seen = evidence().notFirst - ctx.notFirst
        local copies = evidence().collectibles - ctx.given
        local handed = (d4Watch and d4Watch.first or 0) - copies -- new items something D4 rolled handed over
        d4Watch = nil
        return seen >= 3 and J()._test.holds(player) and copies == handed
            and player:GetCollectibleCount() <= ctx.total + handed + copies,
            string.format("rerolled adds seen %d, total %d -> %d, copies given %d, first pickups handed over by a rolled item %d",
                seen, ctx.total, player:GetCollectibleCount(), copies, handed)
    end)
end)

-- ------------------------------------------------------------------ other doublers: control arm, then the item arm
-- Each case measures the other effect alone, then gives Job's Blessing and
-- repeats it: the control arm must show the other effect working as it says
-- (`wantControl`), and the item arm must be exactly twice the control arm.
-- `finish` takes the doubler away again for the next shared case. A case
-- whose optional mod is not installed reports SKIP and lets the shared run
-- go on (every step of it is passed over).
local function skippable(plan)
    -- Every other step passes through as it is (a plan may supply its steps through a metatable).
    local guarded = setmetatable({}, { __index = plan })
    function guarded.act(fn) plan.act(function(p, c) if not c.skip then return fn(p, c) end end) end
    function guarded.waitUntil(fn, timeout, label)
        plan.waitUntil(function(p, c) if c.skip then return true end return fn(p, c) end, timeout, label)
    end
    function guarded.note(label, fn) plan.note(label, function(p, c) if c.skip then return "skipped" end return fn(p, c) end) end
    function guarded.check(label, fn) plan.check(label, function(p, c) if c.skip then return nil, c.skip end return fn(p, c) end) end
    return guarded
end

local function armCase(name, label, o)
    case("doublers", name, function(outer)
        requireModule(outer)
        local plan = skippable(outer)
        outer.act(function(_, ctx)
            ctx.skip = nil
            if o.available then
                local ok, why = o.available()
                if not ok then ctx.skip = why or "not installed" end
            end
        end)
        plan.act(function(player, ctx)
            H.suppressRandomGoldenPedestals(ctx)
            if o.setup then o.setup(player, ctx) end
        end)
        plan.wait(3)
        for _, arm in ipairs({ "control", "item" }) do
            if arm == "item" then
                -- Let every mod finish reacting to Job's Blessing itself first
                -- (Black Mirror spends a mirror on any new passive, this one too).
                plan.act(function(player) S.collectible(player, jobId(), 1) end)
                plan.wait(8)
            end
            if o.beforeArm then plan.act(function(player, ctx) o.beforeArm(player, ctx, arm) end); plan.wait(2) end
            plan.act(function(player, ctx) ctx.arm = arm; ctx[arm .. "Before"] = o.measure(player, ctx) end)
            o.run(plan, arm)
            plan.act(function(player, ctx) ctx[arm .. "After"] = o.measure(player, ctx) end)
            plan.note(label .. " (" .. arm .. ")", function(_, ctx)
                return string.format("%.2f -> %.2f", ctx[arm .. "Before"], ctx[arm .. "After"])
            end)
        end
        plan.check(label .. ": alone it gives " .. o.wantControl, function(_, ctx)
            local control = ctx.controlAfter - ctx.controlBefore
            return math.abs(control - o.wantControl) < 1e-6, string.format("control %+g", control)
        end)
        plan.check(label .. ": with the item exactly twice the control", function(_, ctx)
            local control = ctx.controlAfter - ctx.controlBefore
            local item = ctx.itemAfter - ctx.itemBefore
            return control > 0 and math.abs(item - 2 * control) < 1e-6,
                string.format("control %+g, with the item %+g (want %+g)", control, item, 2 * control)
        end)
        if o.finish then plan.act(function(player, ctx) o.finish(player, ctx) end) end
    end)
end

-- Golden Items: a golden pedestal gives one more copy.
local GOLDEN_ITEMS = { control = "CollectibleType.COLLECTIBLE_MOMS_LIPSTICK", item = "CollectibleType.COLLECTIBLE_MOMS_EYE" }
armCase("golden_items", "Golden Items golden pedestal", {
    wantControl = 2,
    run = function(plan, arm)
        plan.act(function(_, ctx)
            ctx.p = spawn(PickupVariant.PICKUP_COLLECTIBLE, enum(GOLDEN_ITEMS[arm]), 0, 90)
            GoldenItems.Pickup.GOLDEN_ITEM:TurnItemGold(ctx.p, false)
        end)
        take(plan, arm .. " golden pedestal", "p")
        plan.waitUntil(function(player, ctx)
            ctx.goldWait = (ctx.goldWait or 0) + 1
            return ctx.goldWait > 10 and settled(player), "Golden Items' copy"
        end, 40, "Golden Items' own copy and its copy")
        plan.act(function(_, ctx) ctx.goldWait = nil end)
    end,
    measure = function(player, ctx) return player:GetCollectibleNum(enum(GOLDEN_ITEMS[ctx.arm or "control"]), true) end,
    available = function()
        local provider = rawget(_G, "GoldenItems") and GoldenItems.Pickup and GoldenItems.Pickup.GOLDEN_ITEM
        return provider ~= nil and type(provider.TurnItemGold) == "function", "Golden Items is not loaded"
    end,
})

-- This mod's Two Faced Penny: a coin claims the next item and adds a copy at once.
local PENNY_ITEMS = { control = "CollectibleType.COLLECTIBLE_LUMP_OF_COAL", item = "CollectibleType.COLLECTIBLE_SMALL_ROCK" }
armCase("two_faced_penny", "Two Faced Penny's claim (one free coin per arm)", {
    wantControl = 2,
    run = function(plan, arm)
        plan.act(function(_, ctx) ctx.p = spawn(PickupVariant.PICKUP_COLLECTIBLE, enum(PENNY_ITEMS[arm]), 0, 90) end)
        take(plan, arm .. " item", "p")
    end,
    measure = function(player, ctx) return player:GetCollectibleNum(enum(PENNY_ITEMS[ctx.arm or "control"]), true) end,
    -- Each arm opens one free coin slot of its own.
    beforeArm = function(player) player:AddCollectible(ConchBlessing.ItemData.TWO_FACED_PENNY.id, 0, false) end,
    finish = function(player) S.collectible(player, ConchBlessing.ItemData.TWO_FACED_PENNY.id, 0) end,
})

-- This mod's Conch Debris: absorbed at a touch; every three become a Conch Ticket.
local function debrisWorth(player)
    local ticket = ConchBlessing.PocketData.CONCH_TICKET.id
    local tickets = 0
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_TAROTCARD, ticket)) do
        if e:ToPickup():GetSprite():GetAnimation() ~= "Collect" then tickets = tickets + 1 end
    end
    for slot = 0, 1 do if player:GetCard(slot) == ticket then tickets = tickets + 1 end end
    return tickets * 3 + ConchBlessing.conchdebris.smeltedCount(player)
end
armCase("conch_debris", "Conch Debris absorbed at a touch (tickets x3 + smelted)", {
    wantControl = 3,
    run = function(plan, arm)
        for i = 1, 3 do
            plan.act(function(_, ctx)
                ctx.p = spawn(PickupVariant.PICKUP_TRINKET, ConchBlessing.ItemData.CONCH_DEBRIS.id, 0, 90)
            end)
            plan.waitUntil(function(player, ctx)
                if not ctx.p:Exists() then return true end
                pinOn(player, ctx.p)
                return false, "touching debris"
            end, 120, arm .. " debris " .. i)
            plan.wait(3)
        end
        plan.waitUntil(function(player, ctx)
            ctx.debrisWait = (ctx.debrisWait or 0) + 1
            return ctx.debrisWait > 6 and ConchBlessing.conchdebris.smeltedCount(player) < 3, "tickets"
        end, 40, arm .. ": absorptions settle into tickets")
        plan.act(function(_, ctx) ctx.debrisWait = nil end)
    end,
    measure = debrisWorth,
    available = function()
        return ConchBlessing.conchdebris and ConchBlessing.conchdebris.available(), "Conch Debris needs REPENTOGON"
    end,
})

-- Astro's Black Mirror: absorbed, it makes the next passive come once more per
-- mirror. The control arm absorbs two mirrors (the passive comes 3 times); the
-- item arm one, which the item absorbs twice, and the 3 acquisitions double.
local function mirrorId()
    local astro = rawget(_G, "Astro")
    return astro and astro.Trinket and astro.Trinket.BLACK_MIRROR or -1
end
local MIRROR_ITEMS = { control = "CollectibleType.COLLECTIBLE_MOMS_WIG", item = "CollectibleType.COLLECTIBLE_MOMS_PERFUME" }
local function mirrors(player)
    local n, g = smeltedOf(player, mirrorId())
    return n + g
end
armCase("black_mirror", "Black Mirror (two absorbed mirrors)", {
    wantControl = 3,
    run = function(plan, arm)
        plan.act(function(player, ctx)
            ctx.mirrors0 = mirrors(player)
            player:AddTrinket(mirrorId(), false)
        end)
        plan.waitUntil(function(player, ctx)
            return mirrors(player) - ctx.mirrors0 >= (arm == "item" and 2 or 1), "mirror"
        end, 60, arm .. ": mirror absorbed")
        if arm == "control" then
            plan.act(function(player) player:AddTrinket(mirrorId(), false) end)
            plan.waitUntil(function(player, ctx) return mirrors(player) - ctx.mirrors0 >= 2, "mirror" end, 60,
                "second mirror absorbed")
        end
        plan.wait(J() and J().smeltSweep + 5 or 35)
        plan.check(arm .. ": two mirrors absorbed", function(player, ctx)
            local n = mirrors(player) - ctx.mirrors0
            return n == 2, string.format("mirrors %+d", n)
        end)
        plan.act(function(_, ctx) ctx.p = spawn(PickupVariant.PICKUP_COLLECTIBLE, enum(MIRROR_ITEMS[arm]), 0, 90) end)
        take(plan, arm .. " passive", "p")
        plan.waitUntil(function(player, ctx)
            ctx.mirrorWait = (ctx.mirrorWait or 0) + 1
            return ctx.mirrorWait > 10 and settled(player), "mirror copies"
        end, 40, arm .. ": mirror copies settle")
        plan.act(function(_, ctx) ctx.mirrorWait = nil end)
    end,
    measure = function(player, ctx) return player:GetCollectibleNum(enum(MIRROR_ITEMS[ctx.arm or "control"]), true) end,
    available = function() return mirrorId() > 0, "Astro's Black Mirror is not installed" end,
})

-- Astro's Blood Of Hatred adds itself once more on its first acquisition.
-- Astro counts that first acquisition once a run, so the control arm and the
-- item arm are separate fresh runs: alone it comes twice, with the item four
-- times (both acquisitions doubled).
local function bloodOfHatred(withItem)
    return function(plan)
        requireModule(plan)
        plan.require("Astro's Blood Of Hatred", function()
            return Isaac.GetItemIdByName("Blood Of Hatred") > 0 or nil, "not installed"
        end)
        plan.act(function(_, ctx) H.suppressRandomGoldenPedestals(ctx) end)
        if withItem then hold(plan, 1); plan.wait(8) end
        plan.act(function(_, ctx)
            ctx.p = spawn(PickupVariant.PICKUP_COLLECTIBLE, Isaac.GetItemIdByName("Blood Of Hatred"), 0, 90)
        end)
        take(plan, "Blood Of Hatred", "p")
        plan.waitUntil(function(player, ctx)
            ctx.bloodWait = (ctx.bloodWait or 0) + 1
            return ctx.bloodWait > 10 and settled(player), "its own copy"
        end, 40, "Blood Of Hatred's own copy and its doubling")
        plan.check("Blood Of Hatred comes " .. (withItem and "4 times (2 x 2)" or "twice"), function(player)
            local n = player:GetCollectibleNum(Isaac.GetItemIdByName("Blood Of Hatred"), true)
            return n == (withItem and 4 or 2), "held " .. n
        end)
    end
end
S.add(KEY, "blood_of_hatred_control", GROUPS, bloodOfHatred(false))
S.add(KEY, "blood_of_hatred", GROUPS, bloodOfHatred(true))

-- ------------------------------------------------------------------ the sword
-- The first real hit hangs the sword (self-damage does not, a second hit
-- changes nothing: Damocles' own rule); with the chance raised to 1 it falls:
-- the halo scene plays through every phase with the game stopped from "hush"
-- to "fade", then every Job's Blessing is gone, the R Key is used once and the
-- run starts over from floor 1 with everything else kept. Without a hit even
-- a chance of 1 never falls.
local rKeyUses
ConchBlessing:AddCallback(ModCallbacks.MC_USE_ITEM, function(_, _id, _rng, player)
    if rKeyUses then
        rKeyUses[#rKeyUses + 1] = { held = player:GetCollectibleNum(jobId(), true) }
    end
end, CollectibleType and CollectibleType.COLLECTIBLE_R_KEY)

-- What the scene did: its phases in order (seen by the render clock), the game
-- updates that ran in each, how often a frame really drew Isaac (two would be
-- two Isaacs) and one real hit tried while the game was slowing down.
local trace
local lookKeys -- the keys held for player 0
local function observe(name, fn) -- the offline bench loads this without these
    if ModCallbacks[name] then ConchBlessing:AddCallback(ModCallbacks[name], fn) end
end
local STOPPED = { "hush", "dark", "light", "halo", "rest", "rise", "fade" }
local updatesRun = 0 -- game updates that ran (the slowed ones too)
ConchBlessing:AddCallback(ModCallbacks.MC_POST_UPDATE, function() updatesRun = updatesRun + 1 end)
-- Where the shot is after the scene placed it for the next frame, and as each
-- update is offered (before the scene decides).
if type(ConchBlessing.AddPriorityCallback) == "function" then
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_POST_RENDER, 1000, function()
        if trace and trace.shot then trace.placed = trace.shot.Position.X end
    end)
    if ModCallbacks.MC_PRE_UPDATE then
        ConchBlessing:AddPriorityCallback(ModCallbacks.MC_PRE_UPDATE, -1000, function()
            if trace and trace.shot then trace.offered = trace.shot.Position.X end
        end)
    end
end
ConchBlessing:AddCallback(ModCallbacks.MC_POST_RENDER, function()
    if not trace then return end
    local name = J().scene.phase()
    if not name then return end
    if trace.order[#trace.order] ~= name then trace.order[#trace.order + 1] = name end
    trace.frames[name] = (trace.frames[name] or 0) + 1
    if trace.shot and name == "slow" then
        -- How far an enemy shot and Isaac (walking right) go in each frame.
        local here, his = trace.shot.Position, Isaac.GetPlayer(0).Position
        if trace.last then
            local st = J().scene._test and J().scene._test.state() or {}
            trace.moved[#trace.moved + 1] = { (here - trace.last):Length(), (his - trace.his):Length(),
                updatesRun - trace.ran, here.X, st.acc or 0, st.updates or 0, tostring(st.ran),
                trace.placed or 0, trace.offered or 0 }
        end
        trace.last, trace.his, trace.ran = here, his, updatesRun
    end
end)
observe("MC_POST_PLAYER_RENDER", function(_, player)
    local name = trace and J().scene.phase()
    if not name or GetPtrHash(player) ~= GetPtrHash(Isaac.GetPlayer(0)) then return end
    if Game():GetRoom():GetRenderMode() == RenderMode.RENDER_WATER_REFLECT then return end
    trace.draws[name] = (trace.draws[name] or 0) + 1
end)
-- One draw a frame while Isaac is seen, none once he is gone.
local DRAWN = { "dark", "light", "halo", "rest", "rise" }
local function drawnOnce()
    local rows, ok = {}, (trace.draws.fade or 0) <= 1
    for _, name in ipairs(DRAWN) do
        local frames, draws = trace.frames[name] or 0, trace.draws[name] or 0
        if frames == 0 or math.abs(draws - frames) > 1 then ok = false end
        rows[#rows + 1] = string.format("%s %d/%d", name, draws, frames)
    end
    return ok, "draws/frames: " .. table.concat(rows, ", ") .. ", fade " .. (trace.draws.fade or 0)
end
-- After the scene has settled everyone's place in this update (LATE).
local function afterUpdate()
    if not trace then return end
    local name = J().scene.phase()
    if not name then return end
    trace.updates[name] = (trace.updates[name] or 0) + 1
    if name == "slow" and trace.hurt == nil then
        local player = Isaac.GetPlayer(0)
        trace.hearts = player:GetHearts() + player:GetSoulHearts()
        trace.cooldown = player:GetDamageCooldown()
        trace.hurt = player:TakeDamage(1, 0, EntityRef(player), 0)
        trace.left = player:GetHearts() + player:GetSoulHearts()
    end
end
if type(ConchBlessing.AddPriorityCallback) == "function" then
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_POST_UPDATE, 200, afterUpdate)
end

S.add(KEY, "sword", GROUPS, function(plan)
    local function saved(player) return H.save(player)[J()._test.saveKey] or {} end
    requireModule(plan)
    plan.require("the halo scene can run", function()
        return type(J().scene) == "table" and type(ModCallbacks.MC_PRE_UPDATE) == "number" or nil, "MC_PRE_UPDATE"
    end)
    plan.act(function() Isaac.ExecuteCommand("stage 3") end)
    plan.waitUntil(function() return Game():GetLevel():GetStage() == 3 end, 120, "floor 3")
    plan.wait(20)
    plan.act(function(player, ctx)
        S.collectible(player, CollectibleType.COLLECTIBLE_SAD_ONION, 1)
        S.collectible(player, jobId(), 2)
        player:AddCoins(7 - player:GetNumCoins())
        local chance = J().data.swordChance
        ctx.cleanupFns = ctx.cleanupFns or {}
        ctx.cleanupFns[#ctx.cleanupFns + 1] = function()
            J().data.swordChance = chance
            J().scene.stop()
            rKeyUses, trace, lookKeys = nil, nil, nil
        end
        rKeyUses = {}
        J().data.swordChance = 1
    end)
    plan.wait(30)
    plan.check("no hit: the sword never falls, even at a chance of 1", function(player)
        return not saved(player).struck and #rKeyUses == 0 and player:GetCollectibleNum(jobId(), true) == 2,
            string.format("struck=%s R Key uses=%d", tostring(saved(player).struck), #rKeyUses)
    end)
    plan.act(function(player)
        J().data.swordChance = 0
        player:TakeDamage(1, DamageFlag.DAMAGE_RED_HEARTS, EntityRef(player), 30)
    end)
    plan.wait(2)
    plan.check("self-damage does not hang the sword", function(player)
        return not saved(player).struck, "struck=" .. tostring(saved(player).struck)
    end)
    H.hit(plan)
    plan.check("a real hit hangs the sword and shows its icon", function(player)
        local shown = table.concat(require("scripts.lib.player_hits")._test.shown(player) or {}, ",")
        return saved(player).struck == true and shown:find(KEY, 1, true) ~= nil,
            "struck=" .. tostring(saved(player).struck) .. " icons=" .. shown
    end)
    H.hit(plan)
    plan.check("a second hit changes nothing", function(player)
        local save = saved(player)
        return save.struck == true and save.hits == nil and not save.falling,
            string.format("struck=%s hits=%s falling=%s", tostring(save.struck), tostring(save.hits), tostring(save.falling))
    end)
    plan.waitUntil(function(player) return player:GetDamageCooldown() == 0 end, 180, "damage cooldown expires")
    plan.section("the halo scene", "the game slows down and stops; all but Isaac goes dark; light comes down, "
        .. "a halo comes down and stops over his head; both rise out of sight; then the R Key")
    plan.act(function(player, ctx)
        ctx.swordBefore = { coins = player:GetNumCoins(),
            onion = player:GetCollectibleNum(CollectibleType.COLLECTIBLE_SAD_ONION, true) }
        ctx.expectRestart = true
        trace = { order = {}, frames = {}, updates = {}, draws = {}, moved = {} }
        player.Position = room():GetCenterPos() + Vector(-200, 80)
        -- Slow enough to stay clear of the right wall for all five seconds of slowing.
        local shot = Isaac.Spawn(EntityType.ENTITY_PROJECTILE, 0, 0, room():GetCenterPos() + Vector(-220, -80), Vector(5, 0), nil)
        shot:ToProjectile().FallingSpeed, shot:ToProjectile().FallingAccel = 0, -0.1
        trace.shot = shot
        lookKeys = { [ButtonAction.ACTION_RIGHT] = true }
        J().data.swordChance = 1
    end)
    plan.waitUntil(function() return #rKeyUses > 0, "waiting for the sword" end, 240, "the R Key is used")
    plan.waitUntil(function(player)
        return Game():GetLevel():GetStage() == 1 and player:Exists(), "stage " .. Game():GetLevel():GetStage()
    end, 400, "the run starts over on floor 1")
    plan.wait(30)
    plan.note("what the engine reports", function(player, ctx)
        local rows = {}
        for _, name in ipairs(trace.order) do
            rows[#rows + 1] = string.format("%s %d frames/%d updates", name, trace.frames[name], trace.updates[name] or 0)
        end
        return string.format("game starts seen=%d luck saved=%s scene: %s", ctx.restarts or 0, tostring(saved(player).luck),
            table.concat(rows, ", "))
    end)
    plan.check("the scene ran through every phase in order", function()
        local wanted = table.concat(J().scene.PHASES, " ")
        local seen = table.concat(trace.order, " ")
        return seen == wanted or seen == wanted .. " done", "seen: " .. seen
    end)
    plan.note("the shot frame by frame while it slows (step, updates that ran, x, acc, updates, ran, placed, offered)", function()
        local rows, worst, at = {}, 0, 1
        for i, row in ipairs(trace.moved) do
            if i > 1 and math.abs(row[1] - trace.moved[i - 1][1]) > worst then
                worst, at = math.abs(row[1] - trace.moved[i - 1][1]), i
            end
        end
        for i, row in ipairs(trace.moved) do
            if i <= 30 or math.abs(i - at) <= 8 then
                rows[#rows + 1] = string.format("%d:%.1f/%d/%.1f/%.2f/%d/%s/placed%.1f/offered%.1f", i, row[1],
                    row[3] or -1, row[4] or 0, row[5] or 0, row[6] or 0, row[7] or "?", row[8] or 0, row[9] or 0)
            end
        end
        return string.format("worst jolt %.2f at frame %d; %s", worst, at, table.concat(rows, " "))
    end)
    plan.check("the world and Isaac slowed down together, then all stood still", function()
        local stopped = 0
        for _, name in ipairs(STOPPED) do stopped = stopped + (trace.updates[name] or 0) end
        -- The shot glides: no step differs from the one before by more than a
        -- little. Isaac, whoever is at the keys, slows down with it.
        local n, first, last, his, jolt, steps = #trace.moved, 0, 0, 0, 0, {}
        for i, row in ipairs(trace.moved) do
            if i <= 10 then first = first + row[1] end
            if i > n - 10 then last = last + row[1] end
            if i > n - 10 then his = math.max(his, row[2]) end
            if i > 1 then jolt = math.max(jolt, math.abs(row[1] - trace.moved[i - 1][1])) end
            if i % 24 == 1 then steps[#steps + 1] = string.format("%.1f", row[1]) end
        end
        local rest = n > 0 and trace.moved[n][2] or -1
        return n >= 200 and stopped == 0 and first > 20 and last < 1 and jolt < 1 and his < 0.5 and trace.moved[24][2] > 1,
            string.format("%d frames; the shot's steps %s, biggest jolt %.2f; Isaac's longest step in the last ten %.2f, his last %.2f; "
                .. "updates while stopped=%d", n, table.concat(steps, " "), jolt, his, rest, stopped)
    end)
    plan.check("nothing hurts Isaac while the game slows down", function()
        return trace.cooldown == 0 and trace.hurt == false and trace.left == trace.hearts,
            string.format("cooldown=%s accepted=%s health %s -> %s", tostring(trace.cooldown), tostring(trace.hurt),
                tostring(trace.hearts), tostring(trace.left))
    end)
    plan.check("there is only ever one Isaac", drawnOnce)
    plan.check("the scene is over", function()
        return J().scene.running() == false, "phase=" .. tostring(J().scene.phase())
    end)
    plan.check("the R Key was used once, with no Job's Blessing left", function(player)
        local left = player:GetCollectibleNum(jobId(), true)
        local use = rKeyUses[1]
        return #rKeyUses == 1 and use.held == 0 and left == 0,
            string.format("uses=%d held at the use=%s held now=%d", #rKeyUses, tostring(use.held), left)
    end)
    plan.check("Isaac is alive and everything else is kept", function(player, ctx)
        local onion = player:GetCollectibleNum(CollectibleType.COLLECTIBLE_SAD_ONION, true)
        return not player:IsDead() and onion == ctx.swordBefore.onion and player:GetNumCoins() == ctx.swordBefore.coins,
            string.format("dead=%s Sad Onion=%d coins=%d", tostring(player:IsDead()), onion, player:GetNumCoins())
    end)
    plan.check("the sword no longer hangs", function(player)
        local save = saved(player)
        return not save.struck and not save.falling,
            string.format("struck=%s falling=%s", tostring(save.struck), tostring(save.falling))
    end)
end)

-- ------------------------------------------------------------------ the scene's looks (manual)
-- The scene alone, again and again without the R Key, over costumes, flight,
-- charged and continuous weapons, sizes, a transformation and characters, each
-- started while Isaac walks and shoots; the last one opens and closes the pause
-- menu in the middle. Counted: one Isaac a frame, the game standing still.
local LOOKS = {
    { "costumes, right and shooting left", { "SAD_ONION", "INNER_EYE", "CRICKETS_HEAD", "BLOOD_OF_THE_MARTYR", "HALO" },
        move = "RIGHT", shoot = "SHOOTLEFT", real = true },
    { "flying up and shooting up", { "LORD_OF_THE_PIT", "FATE", "HOLY_GRAIL", "SACRED_HEART" }, move = "UP", shoot = "SHOOTUP" },
    { "charging Brimstone", { "BRIMSTONE", "MARK", "PENTAGRAM" }, move = "LEFT", shoot = "SHOOTDOWN" },
    { "Mom's Knife", { "MOMS_KNIFE", "MOMS_HEELS", "MOMS_LIPSTICK", "MOMS_WIG" }, move = "DOWN", shoot = "SHOOTRIGHT" },
    { "Technology and Soy Milk", { "TECHNOLOGY", "SOY_MILK", "POLYPHEMUS" }, move = "LEFT", shoot = "SHOOTLEFT" },
    { "big", { "MAGIC_MUSHROOM", "LEO", "SMB_SUPER_FAN" }, move = "UP", shoot = "SHOOTRIGHT" },
    { "small", { "PLUTO", "MINI_MUSH" }, move = "DOWN", shoot = "SHOOTDOWN" },
    { "Guppy", { "DEAD_CAT", "GUPPYS_TAIL", "GUPPYS_HAIRBALL", "GUPPYS_COLLAR" }, move = "RIGHT", shoot = "SHOOTUP" },
    { "Hemispatial Neglect", { "HEMISPATIAL_NEGLECT" }, own = true, move = "LEFT", shoot = "SHOOTDOWN" },
    { "Azazel", {}, character = "PLAYER_AZAZEL", move = "RIGHT", shoot = "SHOOTRIGHT" },
    { "The Forgotten", {}, character = "PLAYER_THEFORGOTTEN", move = "LEFT", shoot = "SHOOTLEFT" },
    { "the pause menu in the middle", { "HALO" }, character = "PLAYER_ISAAC", move = "RIGHT", shoot = "SHOOTLEFT", pause = true },
}
local SHORT = { slow = 90, hush = 10, dark = 36, light = 36, halo = 50, rest = 24, rise = 90, fade = 15 }
local esc -- the pause test's state

observe("MC_INPUT_ACTION", function(_, entity, hook, action)
    if esc and esc.state == "open" and action == ButtonAction.ACTION_PAUSE
        and hook == InputHook.IS_ACTION_TRIGGERED then
        esc.asked = (esc.asked or 0) + 1
        return true
    end
    if not lookKeys or not entity or not entity:ToPlayer() or not lookKeys[action] then return nil end
    if hook == InputHook.GET_ACTION_VALUE then return 1 end
    return hook == InputHook.IS_ACTION_PRESSED or nil
end)
ConchBlessing:AddCallback(ModCallbacks.MC_POST_RENDER, function()
    if not esc then return end
    local name, progress = J().scene.phase()
    if esc.state == "wait" and name == "halo" and progress > 0.3 then
        esc.state, esc.at = "press", progress
    elseif esc.state == "open" and PauseMenu.GetState() ~= PauseMenuStates.CLOSED then
        esc.state, esc.frames, esc.at = "opened", 0, progress
    elseif esc.state == "opened" then
        esc.frames = esc.frames + 1
        if esc.frames == 60 then esc.state, esc.held = "close", progress == esc.at
            PauseMenu.SetState(PauseMenuStates.CLOSED)
        end
    elseif esc.state == "close" and PauseMenu.GetState() == PauseMenuStates.CLOSED then
        esc.state = "closed"
    end
end)

S.add(KEY, "looks", GROUPS, function(plan)
    requireModule(plan)
    plan.act(function(_, ctx)
        local scene = J().scene
        local data, done, pressed = {}, scene.done, scene.pausePressed
        for name, frames in pairs(scene.data) do data[name] = frames end
        ctx.sceneData = data
        ctx.cleanupFns = ctx.cleanupFns or {}
        ctx.cleanupFns[#ctx.cleanupFns + 1] = function()
            for name, frames in pairs(data) do scene.data[name] = frames end
            scene.done, scene.pausePressed = done, pressed
            scene.stop()
            lookKeys, esc, trace = nil, nil, nil
        end
        scene.done = function() return false end -- no R Key here
        scene.pausePressed = function()
            if esc and esc.state == "press" then esc.state = "open" end
            return esc ~= nil and esc.state == "open" or pressed()
        end
    end)
    for _, look in ipairs(LOOKS) do
        plan.section(look[1], "one Isaac, dressed as he was, rising with the halo over his head")
        plan.act(function(player, ctx)
            for id, n in pairs(ctx.lookItems or {}) do
                for _ = 1, n do player:RemoveCollectible(id) end
            end
            ctx.lookItems = {}
            if look.character and player:GetPlayerType() ~= PlayerType[look.character] then
                player:ChangePlayerType(PlayerType[look.character])
            end
            for _, name in ipairs(look[2]) do
                local id = look.own and ConchBlessing.ItemData[name].id or CollectibleType["COLLECTIBLE_" .. name]
                if id then
                    player:AddCollectible(id, 0, true)
                    ctx.lookItems[id] = (ctx.lookItems[id] or 0) + 1
                end
            end
            if player:GetCollectibleNum(jobId()) == 0 then player:AddCollectible(jobId(), 0, false) end
            player:AddMaxHearts(math.max(0, 6 - player:GetMaxHearts()))
            -- Off the doors' lines: he walks on while the world slows down.
            player.Position = room():GetCenterPos() + Vector(80, 80)
            player.Velocity = Vector.Zero
            lookKeys = { [ButtonAction["ACTION_" .. look.shoot]] = true }
        end)
        plan.wait(55)
        plan.act(function() lookKeys[ButtonAction["ACTION_" .. look.move]] = true end)
        plan.wait(10)
        plan.act(function(player, ctx)
            for name in pairs(SHORT) do J().scene.data[name] = look.real and ctx.sceneData[name] or SHORT[name] end
            trace = { order = {}, frames = {}, updates = {}, draws = {}, hurt = false }
            esc = look.pause and { state = "wait" } or nil
            ctx.lookStarted = J().scene.start(player)
            ctx.lookSpeed = player.Velocity:Length()
        end)
        plan.waitUntil(function() return J().scene.phase() == "done", tostring(J().scene.phase()) end, 400, "the scene ends")
        plan.act(function() lookKeys = nil; J().scene.stop() end)
        plan.check(look[1] .. ": one Isaac", function(_, ctx)
            local ok, detail = drawnOnce()
            return ctx.lookStarted and ok, string.format("speed at the start %.1f, %s", ctx.lookSpeed, detail)
        end)
        plan.check(look[1] .. (look.pause and ": the pause menu opens, holds the scene and closes" or ": the game stands still"), function()
            local moved = 0
            for _, name in ipairs(STOPPED) do moved = moved + (trace.updates[name] or 0) end
            if not look.pause then return moved == 0, string.format("updates slow=%d stopped=%d", trace.updates.slow or 0, moved) end
            return esc.state == "closed" and esc.held == true, string.format("state=%s held=%s key reads=%s updates=%d",
                esc.state, tostring(esc.held), tostring(esc.asked), moved)
        end)
        plan.act(function() esc, trace = nil, nil end)
        plan.wait(10)
    end
end)
S.rows[#S.rows].manual = true

-- The camera while time slows (a measurement, run by name only; user report
-- 2026-12-14 "시점이 매끄럽지않고 끊겨보이는데"): in a room wider than the
-- screen Isaac walks right, the scene slows the world down, and every render
-- frame logs how far the screen scrolled and how far Isaac moved on the
-- screen. No R Key here: the scene stops once it has slowed down.
local camTrace
local function scrollX() return Game():GetRoom():GetRenderScrollOffset()[camTrace and camTrace.axis or "X"] end
ConchBlessing:AddCallback(ModCallbacks.MC_POST_RENDER, function()
    if not camTrace or J().scene.phase() ~= "slow" then return end
    local player = Isaac.GetPlayer(0)
    local axis = camTrace.axis
    local fixed = Isaac.WorldToScreen(camTrace.fixed)
    local his = Isaac.WorldToScreen(player.Position)
    if camTrace.lastFixed then
        camTrace.rows[#camTrace.rows + 1] = { fixed[axis] - camTrace.lastFixed[axis], his[axis] - camTrace.lastHis[axis],
            camTrace.updates, player.Position[axis], camTrace.afterUpdate or 0, camTrace.preRender or 0, scrollX() }
    end
    camTrace.lastFixed, camTrace.lastHis, camTrace.updates, camTrace.afterUpdate = fixed, his, 0, nil
end)
if type(ConchBlessing.AddPriorityCallback) == "function" then
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_POST_UPDATE, 1000, function()
        if not camTrace then return end
        camTrace.updates = (camTrace.updates or 0) + 1
        camTrace.afterUpdate = scrollX()
    end)
    if ModCallbacks.MC_PRE_RENDER then
        ConchBlessing:AddPriorityCallback(ModCallbacks.MC_PRE_RENDER, -1000, function()
            if camTrace then camTrace.preRender = scrollX() end
        end)
    end
end

local function stepsNote(rows, col, label)
    local worst, at, out = 0, 1, {}
    for i = 2, #rows do
        local d = math.abs(rows[i][col] - rows[i - 1][col])
        if d > worst then worst, at = d, i end
    end
    for i, row in ipairs(rows) do
        if i <= 24 or math.abs(i - at) <= 6 or i % 20 == 0 then
            out[#out + 1] = string.format("%d:%.2f/%d", i, row[col], row[3] or 0)
        end
    end
    return string.format("%s: %d frames, worst jolt %.2f at %d; %s", label, #rows, worst, at, table.concat(out, " ")), worst
end

S.add(KEY, "slow_camera", GROUPS, function(plan)
    requireModule(plan)
    -- A room larger than the screen: walking right in a wide one, down in a tall one.
    local PREFER = { [6] = 1, [8] = 2, [4] = 3, [10] = 4, [11] = 4, [9] = 5, [12] = 5, [7] = 6, [5] = 7 }
    local TALL = { [4] = true, [5] = true }
    local function findRoom(ctx)
        local rooms, best, rank = Game():GetLevel():GetRooms(), nil, 99
        for i = 0, rooms.Size - 1 do
            local desc = rooms:Get(i)
            local data = desc and desc.Data
            local r = data and data.Type == RoomType.ROOM_DEFAULT and PREFER[data.Shape]
            if r and r < rank then best, rank, ctx.shape = desc.SafeGridIndex, r, data.Shape end
        end
        ctx.wideRoom, ctx.tall = best, TALL[ctx.shape] == true
        return best ~= nil
    end
    for _ = 1, 4 do
        plan.act(function(_, ctx)
            if ctx.wideRoom or findRoom(ctx) then return end
            Isaac.ExecuteCommand("reseed")
        end)
        plan.wait(20)
    end
    plan.act(function(_, ctx) if ctx.wideRoom then Game():ChangeRoom(ctx.wideRoom) end end)
    plan.require("a room wider than the screen on this floor", function(_, ctx)
        return ctx.wideRoom and true or nil, string.format("room %s shape %s", tostring(ctx.wideRoom), tostring(ctx.shape))
    end)
    plan.waitUntil(function() return Game():GetRoom():GetRoomShape() ~= RoomShape.ROOMSHAPE_1x1 end, 60, "in the wide room")
    plan.act(function(_, ctx)
        local scene = J().scene
        local done, mode = scene.done, scene.cameraMode
        ctx.cleanupFns = ctx.cleanupFns or {}
        ctx.cleanupFns[#ctx.cleanupFns + 1] = function()
            scene.done, scene.cameraMode = done, mode
            scene.stop()
            lookKeys, camTrace = nil, nil
        end
        scene.done = function() return false end -- no R Key here
        for _, e in ipairs(Isaac.GetRoomEntities()) do
            if e:ToNPC() or e.Type == EntityType.ENTITY_PROJECTILE then e:Remove() end
        end
        ctx.camRuns = {}
    end)
    for _, mode in ipairs({ "none", "snap" }) do
        plan.act(function(player, ctx)
            J().scene.cameraMode = mode
            if player:GetCollectibleNum(jobId()) == 0 then player:AddCollectible(jobId(), 0, false) end
            local r = room()
            if ctx.tall then -- beside the doors' line
                player.Position = Vector(r:GetCenterPos().X + 60, r:GetTopLeftPos().Y + 40)
                lookKeys = { [ButtonAction.ACTION_DOWN] = true }
            else
                player.Position = Vector(r:GetTopLeftPos().X + 40, r:GetCenterPos().Y + 60)
                lookKeys = { [ButtonAction.ACTION_RIGHT] = true }
            end
            player.Velocity = Vector.Zero
        end)
        plan.wait(40) -- walking, the screen scrolling with him
        plan.act(function(player, ctx)
            camTrace = { rows = {}, fixed = room():GetCenterPos(), axis = ctx.tall and "Y" or "X" }
            ctx.camRuns[mode] = camTrace
            ctx.started = J().scene.start(player)
        end)
        plan.waitUntil(function() return J().scene.phase() ~= "slow", tostring(J().scene.phase()) end, 400, "the slowing ends")
        plan.act(function(player, ctx)
            lookKeys = nil
            J().scene.stop()
            camTrace.endRoom = Game():GetRoom():GetRoomShape()
        end)
        plan.wait(20)
        plan.note(mode .. ": the screen scrolling frame by frame (step, updates that ran)", function(_, ctx)
            local run = ctx.camRuns[mode]
            return (stepsNote(run.rows, 1, "scroll")) .. string.format(" (shape %s, end shape %s%s)", tostring(ctx.shape),
                tostring(run.endRoom), ctx.started and "" or ", the scene did not start")
        end)
        plan.note(mode .. ": Isaac on the screen frame by frame (step, updates that ran)", function(_, ctx)
            return (stepsNote(ctx.camRuns[mode].rows, 2, "Isaac on screen"))
        end)
    end
end)
S.rows[#S.rows].manual = true

-- What SnapToPosition takes (a measurement, run by name only): in the same
-- wide room, Isaac standing, the camera is put where the screen's middle
-- already is, then 20 to the right of it, then back, and each frame logs
-- the screen's middle in the room before and after.
local probe
-- The room position at the screen's middle, from two WorldToScreen points.
local function screenMiddle()
    local o, ux, uy = Isaac.WorldToScreen(Vector(0, 0)), Isaac.WorldToScreen(Vector(100, 0)), Isaac.WorldToScreen(Vector(0, 100))
    local ax, ay = (ux.X - o.X) / 100, (uy.Y - o.Y) / 100
    return Vector((Isaac.GetScreenWidth() / 2 - o.X) / ax, (Isaac.GetScreenHeight() / 2 - o.Y) / ay), ax
end
if ModCallbacks.MC_PRE_RENDER and type(ConchBlessing.AddPriorityCallback) == "function" then
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_PRE_RENDER, 1000, function()
        if not probe or probe.n >= 30 then return end
        local cam = Game():GetRoom():GetCamera()
        local mid, scale = screenMiddle()
        probe.n = probe.n + 1
        local dx = (probe.n > 10 and probe.n <= 20) and 40 or 0
        probe.base = probe.base or mid
        probe.scale = scale
        probe.rows[probe.n] = { mid.X, mid.Y, Game():GetRoom():GetRenderScrollOffset().X, dx }
        if probe.n > 3 then cam:SnapToPosition(Vector(probe.base.X + dx, probe.base.Y)) end
    end)
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_POST_RENDER, 1000, function()
        if not probe or not probe.rows[probe.n] or probe.rows[probe.n][5] then return end
        local mid = screenMiddle()
        local row = probe.rows[probe.n]
        row[5], row[6], row[7] = mid.X, mid.Y, Game():GetRoom():GetRenderScrollOffset().X
    end)
end

S.add(KEY, "camera_probe", GROUPS, function(plan)
    requireModule(plan)
    local PREFER = { [6] = 1, [8] = 2, [7] = 3, [9] = 4, [10] = 4, [11] = 4, [12] = 4 }
    for _ = 1, 10 do
        plan.act(function(_, ctx)
            if ctx.wideRoom then return end
            local rooms = Game():GetLevel():GetRooms()
            for i = 0, rooms.Size - 1 do
                local desc = rooms:Get(i)
                if desc.Data and desc.Data.Type == RoomType.ROOM_DEFAULT and PREFER[desc.Data.Shape] then
                    ctx.wideRoom, ctx.shape = desc.SafeGridIndex, desc.Data.Shape
                    return
                end
            end
            Isaac.ExecuteCommand("reseed")
        end)
        plan.wait(20)
    end
    plan.act(function(_, ctx) if ctx.wideRoom then Game():ChangeRoom(ctx.wideRoom) end end)
    plan.require("a room wider than the screen", function(_, ctx) return ctx.wideRoom and true or nil, tostring(ctx.shape) end)
    plan.wait(20)
    plan.act(function(player, ctx)
        for _, e in ipairs(Isaac.GetRoomEntities()) do if e:ToNPC() then e:Remove() end end
        player.Position = room():GetCenterPos()
        ctx.cleanupFns = ctx.cleanupFns or {}
        ctx.cleanupFns[#ctx.cleanupFns + 1] = function() probe = nil end
    end)
    plan.wait(60)
    plan.act(function() probe = { n = 0, rows = {} } end)
    plan.waitUntil(function() return probe.n >= 30 and probe.rows[30][5] ~= nil end, 120, "30 frames")
    plan.note("the screen's middle before / after each snap (x, y, scroll x; asked dx)", function(player)
        local out = {}
        for i, r in ipairs(probe.rows) do
            out[#out + 1] = string.format("%d:dx%d %.1f,%.1f s%.1f -> %.1f,%.1f s%.1f", i, r[4], r[1], r[2], r[3],
                r[5] or 0, r[6] or 0, r[7] or 0)
        end
        return string.format("Isaac %.1f,%.1f room centre %.1f,%.1f screen %dx%d scale %.3f; ", player.Position.X,
            player.Position.Y, room():GetCenterPos().X, room():GetCenterPos().Y, Isaac.GetScreenWidth(),
            Isaac.GetScreenHeight(), probe.scale or 0) .. table.concat(out, " ")
    end)
end)
S.rows[#S.rows].manual = true

-- Every kind of thing while it slows down (a measurement, run by name only;
-- the room is 1x1, so the camera stands still):
-- Isaac stands shooting right with Brother Bobby and Guardian Angel, a
-- Gaper, an Attack Fly, a Hopper and a Pooter (its shots) come at him, a coin
-- slides and a bomb rolls. Each render frame, before the scene places things
-- for the next one, each kind's drawn parts are read: its place on the
-- screen, PositionOffset, a tear's or shot's Height and SpriteOffset. A part
-- that changes only in the updates that run stands still between them and
-- then jumps (it holds); a smooth part changes a little every frame.
local entTrace
local ENT_KINDS = {
    { "tear", function(e) return e.Type == EntityType.ENTITY_TEAR end },
    { "shot", function(e) return e.Type == EntityType.ENTITY_PROJECTILE end },
    { "bobby", function(e) return e.Type == EntityType.ENTITY_FAMILIAR and e.Variant == FamiliarVariant.BROTHER_BOBBY end },
    { "orbital", function(e) return e.Type == EntityType.ENTITY_FAMILIAR and e.Variant == FamiliarVariant.GUARDIAN_ANGEL end },
    { "gaper", function(e) return e.Type == EntityType.ENTITY_GAPER end },
    { "fly", function(e) return e.Type == EntityType.ENTITY_ATTACKFLY end },
    { "hopper", function(e) return e.Type == EntityType.ENTITY_HOPPER end },
    { "pooter", function(e) return e.Type == EntityType.ENTITY_POOTER end },
    { "coin", function(e) return e.Type == EntityType.ENTITY_PICKUP and e.Variant == PickupVariant.PICKUP_COIN end },
    { "bomb", function(e) return e.Type == EntityType.ENTITY_BOMB end },
}
local ENT_PARTS = { "place", "offset", "height", "sprite" }
-- A tear's PositionOffset as the engine left it, before the scene glides it.
if type(ConchBlessing.AddPriorityCallback) == "function" then
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_POST_UPDATE, -1000, function()
        local t = entTrace and entTrace.on and entTrace.kinds.tear
        local e = t and t.ptr and t.ptr.Ref
        if e then t.raw = e.PositionOffset.Y end
    end)
    -- and as the scene left it for the next frame, and just before that frame is drawn
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_POST_RENDER, 1000, function()
        local t = entTrace and entTrace.on and entTrace.kinds.tear
        local e = t and t.ptr and t.ptr.Ref
        if e then t.late = e.PositionOffset.Y end
    end)
    if ModCallbacks.MC_PRE_RENDER then
        ConchBlessing:AddPriorityCallback(ModCallbacks.MC_PRE_RENDER, 1000, function()
            local t = entTrace and entTrace.on and entTrace.kinds.tear
            local e = t and t.ptr and t.ptr.Ref
            if e then t.pre = e.PositionOffset.Y end
        end)
    end
end
-- Only the slowing is read: in normal play the engine moves things between
-- updates itself, so the normal run's numbers are no measure of smoothness.

local function entParts(e)
    -- The place in room units: WorldToScreen rounds to half pixels.
    local s, po, so = e.Position, e.PositionOffset, e.SpriteOffset
    local moving = e:ToTear() or e:ToProjectile()
    return { { s.X, s.Y }, { po.X, po.Y }, { 0, moving and moving.Height or 0 }, { so.X, so.Y } }
end

ConchBlessing:AddCallback(ModCallbacks.MC_POST_RENDER, function()
    if not entTrace or not entTrace.on then return end
    if entTrace.slow and J().scene.phase() ~= "slow" then return end
    local updates = updatesRun - (entTrace.lastUpdates or updatesRun)
    entTrace.lastUpdates = updatesRun
    local entities
    for _, kind in ipairs(ENT_KINDS) do
        local name, match = kind[1], kind[2]
        local t = entTrace.kinds[name]
        if not t then
            t = { frames = 0, stats = {} }
            for _, part in ipairs(ENT_PARTS) do t.stats[part] = { worst = 0, holds = 0, moving = 0 } end
            entTrace.kinds[name] = t
        end
        local e = t.ptr and t.ptr.Ref
        if not e or not e:Exists() or e:IsDead() then
            e, t.last, t.step = nil, nil, nil
            entities = entities or Isaac.GetRoomEntities()
            local young
            for _, c in ipairs(entities) do
                if match(c) and c:Exists() and not c:IsDead() and (not young or c.FrameCount < young.FrameCount) then young = c end
            end
            if young then e, t.ptr = young, EntityPtr(young) end
        end
        if e then
            local parts = entParts(e)
            if t.last then
                local steps = {}
                for i, part in ipairs(ENT_PARTS) do
                    local dx, dy = parts[i][1] - t.last[i][1], parts[i][2] - t.last[i][2]
                    local len = math.sqrt(dx * dx + dy * dy)
                    steps[i] = { dx, dy, len }
                    local st = t.stats[part]
                    if t.step then
                        local before = t.step[i]
                        local jolt = math.sqrt((dx - before[1]) ^ 2 + (dy - before[2]) ^ 2)
                        if jolt > st.worst then st.worst, st.at, st.updates = jolt, t.frames, updates end
                        -- standing between two moves
                        if len < 0.01 and before[3] > 0.3 then st.holds = st.holds + 1 end
                    end
                    if len > 0.01 then st.moving = st.moving + 1 end
                end
                t.step = steps
                t.frames = t.frames + 1
                t.seq = t.seq or {}
                if #t.seq < 70 then
                    t.seq[#t.seq + 1] = string.format("%.2f/%.2f/%.2f/%d%s", steps[1][3], parts[2][2], parts[3][2], updates,
                        t.raw and string.format("/raw%.2f/late%.2f/pre%.2f", t.raw, t.late or 0, t.pre or 0) or "")
                end
            end
            t.last = parts
        end
    end
end)

S.add(KEY, "slow_entities", GROUPS, function(plan)
    requireModule(plan)
    plan.act(function(player, ctx)
        local scene = J().scene
        local done, mode = scene.done, scene.cameraMode
        ctx.cleanupFns = ctx.cleanupFns or {}
        ctx.cleanupFns[#ctx.cleanupFns + 1] = function()
            scene.done, scene.cameraMode = done, mode
            scene.stop()
            lookKeys, entTrace = nil, nil
        end
        scene.done = function() return false end -- no R Key here
        player:AddCollectible(CollectibleType.COLLECTIBLE_BROTHER_BOBBY, 0, false)
        player:AddCollectible(CollectibleType.COLLECTIBLE_GUARDIAN_ANGEL, 0, false)
        if player:GetCollectibleNum(jobId()) == 0 then player:AddCollectible(jobId(), 0, false) end
        player.Position = spot(-160, 0)
        player:SetMinDamageCooldown(900)
        ctx.runs = {}
    end)
    plan.wait(20)
    for _, slow in ipairs({ false, true }) do
        local label = slow and "slow" or "normal"
        plan.act(function(player, ctx)
            for _, e in ipairs(Isaac.GetRoomEntities()) do
                if e:ToNPC() or e.Type == EntityType.ENTITY_PROJECTILE or e.Type == EntityType.ENTITY_BOMB
                    or e.Type == EntityType.ENTITY_PICKUP then e:Remove() end
            end
            player.Position = spot(-160, 0)
            player:SetMinDamageCooldown(900)
            local function npc(kind, dx, dy)
                local n = Isaac.Spawn(kind, 0, 0, spot(dx, dy), Vector.Zero, nil):ToNPC()
                n.MaxHitPoints, n.HitPoints = 100000, 100000
            end
            npc(EntityType.ENTITY_GAPER, 160, -60)
            npc(EntityType.ENTITY_ATTACKFLY, 160, 60)
            npc(EntityType.ENTITY_HOPPER, 100, 0)
            npc(EntityType.ENTITY_POOTER, 40, -90)
            lookKeys = { [ButtonAction.ACTION_SHOOTRIGHT] = true }
        end)
        plan.wait(30)
        plan.act(function(player, ctx)
            Isaac.Spawn(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COIN, CoinSubType.COIN_PENNY, spot(-100, 80),
                Vector(9, -2), nil)
            Isaac.Spawn(EntityType.ENTITY_BOMB, BombVariant.BOMB_NORMAL, 0, spot(-100, -80), Vector(8, 2), player)
            entTrace = { on = true, slow = slow, kinds = {} }
            ctx.runs[label] = entTrace
            if slow then ctx.started = J().scene.start(player) end
        end)
        if slow then
            plan.waitUntil(function() return J().scene.phase() ~= "slow", tostring(J().scene.phase()) end, 400, "the slowing ends")
        else
            plan.wait(90)
        end
        plan.act(function()
            entTrace.on = false
            lookKeys = nil
            J().scene.stop()
        end)
        plan.wait(10)
        plan.note(label .. ": each kind, frames read, then per part the worst jolt (frame, updates that ran there), frames it moved, frames it held", function(_, ctx)
            local run, out = ctx.runs[label], {}
            for _, kind in ipairs(ENT_KINDS) do
                local t = run.kinds[kind[1]]
                if t and t.frames > 0 then
                    local parts = {}
                    for _, part in ipairs(ENT_PARTS) do
                        local st = t.stats[part]
                        if st.moving > 0 then
                            parts[#parts + 1] = string.format("%s %.2f(@%s/%s) moved %d held %d", part, st.worst,
                                tostring(st.at), tostring(st.updates), st.moving, st.holds)
                        end
                    end
                    out[#out + 1] = string.format("[%s %d: %s]", kind[1], t.frames, table.concat(parts, ", "))
                else
                    out[#out + 1] = string.format("[%s: none]", kind[1])
                end
            end
            return table.concat(out, " ") .. (slow and not ctx.started and " (the scene did not start)" or "")
        end)
        for _, name in ipairs({ "tear", "gaper", "orbital", "fly", "coin" }) do
            plan.note(label .. ": " .. name .. " frame by frame (screen step, PositionOffset.Y, Height, updates that ran)", function(_, ctx)
                local t = ctx.runs[label].kinds[name]
                return t and t.seq and table.concat(t.seq, " ") or "none"
            end)
        end
    end
end)
S.rows[#S.rows].manual = true

-- ------------------------------------------------------------------ shared runs
S.sequenceBundle(KEY, "core", GROUPS, bundles.core, function(plan) fresh(plan) end)
S.sequenceBundle(KEY, "items", GROUPS, bundles.items, function(plan) fresh(plan) end)
S.sequenceBundle(KEY, "doublers", GROUPS, bundles.doublers, function(plan) fresh(plan) end)

-- ------------------------------------------------------------------ co-op: only the holder doubles
TestBench.register({
    command = "cb test jobs_blessing coop", tag = "ItemTest:JOBS_BLESSING", restartCommand = "restart 19",
    finalRestartCommand = "restart 0", duration = "a fresh Jacob & Esau run", cleanup = H.cleanup,
    build = function(plan)
        plan.section("JOBS_BLESSING / coop")
        requireModule(plan)
        plan.require("Jacob and Esau", function()
            local a, b = Isaac.GetPlayer(0), Isaac.GetPlayer(1)
            return Game():GetNumPlayers() == 2 and a and b and a:GetPlayerType() == PlayerType.PLAYER_JACOB
                and b:GetPlayerType() == PlayerType.PLAYER_ESAU or nil, "players " .. Game():GetNumPlayers()
        end)
        plan.act(function(player, ctx)
            H.suppressRandomGoldenPedestals(ctx)
            player:AddCollectible(jobId(), 0, false)
            ctx.esau = Isaac.GetPlayer(1)
            ctx.esau.Position = spot(-150, 0)
            player.Position = spot(150, 0)
        end)
        plan.wait(2)
        for _, who in ipairs({ "esau", "jacob" }) do
            local dx = who == "esau" and -150 or 150
            plan.act(function(player, ctx)
                ctx.coins0 = player:GetNumCoins()
                ctx.p = spawn(PickupVariant.PICKUP_COIN, CoinSubType.COIN_NICKEL, dx, 80)
            end)
            plan.waitUntil(function(player, ctx)
                local body = who == "esau" and ctx.esau or player
                if not ctx.p:Exists() then return true end
                pinOn(body, ctx.p)
                return ctx.p:GetSprite():GetAnimation() == "Collect", who .. " walks onto a nickel"
            end, 150, who .. " takes a nickel")
            plan.wait(3)
            plan.check(who .. "'s nickel gives " .. (who == "esau" and 5 or 10) .. " coins", function(player, ctx)
                local d = player:GetNumCoins() - ctx.coins0
                return d == (who == "esau" and 5 or 10), "coins +" .. d
            end)
            -- Healing is the holder's alone too.
            plan.act(function(player, ctx)
                local body = who == "esau" and ctx.esau or player
                if body:GetMaxHearts() < 6 then body:AddMaxHearts(6 - body:GetMaxHearts()) end
                body:AddHearts(2 - body:GetHearts())
                ctx.red0 = body:GetHearts()
                ctx.p = spawn(PickupVariant.PICKUP_HEART, HeartSubType.HEART_FULL, dx, 80)
            end)
            plan.waitUntil(function(player, ctx)
                local body = who == "esau" and ctx.esau or player
                if not ctx.p:Exists() then return true end
                pinOn(body, ctx.p)
                return ctx.p:GetSprite():GetAnimation() == "Collect", who .. " walks onto a red heart"
            end, 150, who .. " takes a red heart")
            plan.wait(3)
            plan.check(who .. "'s red heart heals " .. (who == "esau" and 1 or 2) .. " heart(s)", function(player, ctx)
                local body = who == "esau" and ctx.esau or player
                local d = body:GetHearts() - ctx.red0
                return d == (who == "esau" and 2 or 4), string.format("red %+d", d)
            end)
            local function item()
                return who == "esau" and CollectibleType.COLLECTIBLE_SPOON_BENDER or CollectibleType.COLLECTIBLE_INNER_EYE
            end
            plan.act(function(player, ctx) ctx.p = spawn(PickupVariant.PICKUP_COLLECTIBLE, item(), dx, 80) end)
            plan.waitUntil(function(player, ctx)
                local body = who == "esau" and ctx.esau or player
                if not ctx.p:Exists() or ctx.p.SubType == 0 then return body:IsItemQueueEmpty() end
                pinOn(body, ctx.p)
                return false, who .. " walks onto a pedestal"
            end, 150, who .. " takes an item")
            plan.waitUntil(function(player, ctx)
                local body = who == "esau" and ctx.esau or player
                return J()._test.pending()[GetPtrHash(body)] == nil, "copy"
            end, 20, who .. ": copy settled")
            plan.wait(2)
            plan.check(who .. "'s item comes " .. (who == "esau" and "once" or "twice"), function(player, ctx)
                local body = who == "esau" and ctx.esau or player
                local n = body:GetCollectibleNum(item(), true)
                return n == (who == "esau" and 1 or 2), "held " .. n
            end)
        end
    end,
})
S.link(KEY, "cb test jobs_blessing coop", GROUPS, { "coop" })

-- ------------------------------------------------------------------ Multiplier Get (measurement)
-- Multiplier Get keeps its switch in its own saved settings, reachable only
-- through Mod Config Menu; this measurement turns it on (collectibles x2)
-- through that menu entry, records what happens with and without Job's
-- Blessing, and restores its saved settings. Run by name only.
local function multiplierSetting(name)
    if not (ModConfigMenu and ModConfigMenu.MenuData) then return nil end
    for _, category in ipairs(ModConfigMenu.MenuData) do
        if category.Name == "Multiplier Get" then
            for _, sub in ipairs(category.Subcategories or {}) do
                for _, option in ipairs(sub.Options or {}) do
                    local ok, text = pcall(function() return option.Display and option.Display() or "" end)
                    if ok and type(text) == "string" and text:find(name, 1, true) then return option end
                end
            end
        end
    end
end

S.add(KEY, "multiplier_get", {}, function(plan)
    requireModule(plan)
    plan.require("Multiplier Get's menu entries", function()
        return multiplierSetting("Mod Enabled") and multiplierSetting("Collectible") and true or nil, "not found"
    end)
    plan.act(function(_, ctx)
        local enabled, multiplier = multiplierSetting("Mod Enabled"), multiplierSetting("Collectible")
        ctx.mgEnabled, ctx.mgMultiplier = enabled.CurrentSetting(), multiplier.CurrentSetting()
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function()
            multiplierSetting("Collectible").OnChange(ctx.mgMultiplier)
            multiplierSetting("Mod Enabled").OnChange(ctx.mgEnabled)
        end)
        H.suppressRandomGoldenPedestals(ctx)
        multiplier.OnChange(2)
        enabled.OnChange(true)
    end)
    plan.wait(2)
    for _, arm in ipairs({ "control", "item" }) do
        local function item()
            return arm == "control" and CollectibleType.COLLECTIBLE_SPOON_BENDER or CollectibleType.COLLECTIBLE_INNER_EYE
        end
        if arm == "item" then hold(plan, 1) end
        plan.act(function(_, ctx) ctx.p = spawn(PickupVariant.PICKUP_COLLECTIBLE, item(), 0, 90) end)
        plan.waitUntil(function(player, ctx)
            if not ctx.p:Exists() or ctx.p.SubType == 0 then return player:IsItemQueueEmpty() end
            pinOn(player, ctx.p)
            return false, "taking the pedestal"
        end, 150, arm .. " item is taken")
        for t = 1, 8 do
            plan.wait(15)
            plan.note(arm .. " copies after " .. (t * 15) .. " updates", function(player, ctx)
                ctx[arm .. t] = player:GetCollectibleNum(item(), true)
                return tostring(ctx[arm .. t])
            end)
        end
    end
    -- Multiplier Get doubles the pickup (2); Job's Blessing doubles both of
    -- those acquisitions (+2); Multiplier Get doubles those copies too (+2);
    -- its answer to a copy is not doubled again, so it stops at 6.
    plan.check("with Multiplier Get x2 the control holds 2 and the item arm stops at 6", function(_, ctx)
        return ctx.control8 == 2 and ctx.item1 == 6 and ctx.item8 == 6,
            string.format("control %s, item %s ... %s", tostring(ctx.control8), tostring(ctx.item1), tostring(ctx.item8))
    end)
end)
S.rows[#S.rows].manual = true

-- ------------------------------------------------------------------ engine measurements (manual)
-- What the engine reports for each kind of acquisition, without the item:
-- the collision animation, the add events' FirstTime flags, heart types,
-- smelted counts at the trinket events, and how soon a pickup that appears
-- under a player who stands still is taken. DIAG only; run by name.
local watch = nil
local function note(line) if watch then watch[#watch + 1] = line end end
local luckProbe = nil
if ModCallbacks.MC_PRE_PICKUP_COLLISION and ModCallbacks.MC_POST_PICKUP_COLLISION then
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_PICKUP_COLLISION, function(_, pickup, collider)
        local player = collider and collider:ToPlayer()
        if luckProbe and player and pickup.Variant == PickupVariant.PICKUP_COIN and luckProbe.pre == nil then
            luckProbe.pre = player.Luck
        end
    end)
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_PICKUP_COLLISION, function(_, pickup, collider)
        local player = collider and collider:ToPlayer()
        if luckProbe and player and pickup.Variant == PickupVariant.PICKUP_COIN and luckProbe.post == nil then
            luckProbe.post = player.Luck
        end
    end)
end
if ModCallbacks.MC_POST_ADD_COLLECTIBLE then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_ADD_COLLECTIBLE, function(_, id, _, firstTime)
        note(string.format("add collectible %d first=%s", id, tostring(firstTime)))
    end)
end
if ModCallbacks.MC_POST_TRIGGER_TRINKET_ADDED then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_TRIGGER_TRINKET_ADDED, function(_, player, id, firstTime, innate)
        if watch then
            local n, g = smeltedOf(player, id & ~GOLDEN)
            note(string.format("trinket added %d first=%s innate=%s smelted-now %d/%d", id, tostring(firstTime),
                tostring(innate), n, g))
        end
    end)
end
if ModCallbacks.MC_POST_TRIGGER_TRINKET_REMOVED then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_TRIGGER_TRINKET_REMOVED, function(_, player, id)
        if watch then
            local n, g = smeltedOf(player, id & ~GOLDEN)
            note(string.format("trinket removed %d smelted-now %d/%d", id, n, g))
        end
    end)
end
if ModCallbacks.MC_PRE_PLAYER_ADD_HEARTS then
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_PLAYER_ADD_HEARTS, function(_, _, amount, kind)
        note(string.format("hearts %+d type %d", amount, kind))
    end)
end
if ModCallbacks.MC_POST_PICKUP_COLLISION then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_PICKUP_COLLISION, function(_, pickup, collider)
        if watch and collider and collider:ToPlayer() and pickup.Variant ~= PickupVariant.PICKUP_COLLECTIBLE then
            note(string.format("collision %d.%d anim=%s dead=%s exists=%s price=%d keys=%d", pickup.Variant,
                pickup.SubType, pickup:GetSprite():GetAnimation(), tostring(pickup:IsDead()), tostring(pickup:Exists()),
                pickup.Price, collider:ToPlayer():GetNumKeys()))
        end
    end)
end

local function diag(plan, label, act, wait)
    plan.act(function(player, ctx)
        watch = {}
        act(player, ctx)
    end)
    plan.wait(wait or 6)
    plan.note("DIAG " .. label, function(player)
        local list = watch or {}
        watch = nil
        local n, g = smeltedOf(player, FIXTURE_TRINKET)
        return (#list > 0 and table.concat(list, "; ") or "nothing")
            .. string.format(" | smelted %d/%d held %d,%d", n, g, player:GetTrinket(0), player:GetTrinket(1))
    end)
end

S.add(KEY, "engine", {}, function(plan)
    plan.act(function(player, ctx)
        H.suppressRandomGoldenPedestals(ctx)
        player:AddHearts(-4)
        player:AddCollectible(CollectibleType.COLLECTIBLE_SCHOOLBAG, 0, false)
    end)
    for _, row in ipairs({
        { "penny", "PickupVariant.PICKUP_COIN", 1 }, { "red heart", "PickupVariant.PICKUP_HEART", 1 },
        { "key", "PickupVariant.PICKUP_KEY", 1 }, { "bomb", "PickupVariant.PICKUP_BOMB", 1 },
        { "sack", "PickupVariant.PICKUP_GRAB_BAG", 1 }, { "card", "PickupVariant.PICKUP_TAROTCARD", "Card.CARD_FOOL" },
        { "trinket", "PickupVariant.PICKUP_TRINKET", "TrinketType.TRINKET_PETRIFIED_POOP" },
        { "passive", "PickupVariant.PICKUP_COLLECTIBLE", "CollectibleType.COLLECTIBLE_SAD_ONION" },
        { "active", "PickupVariant.PICKUP_COLLECTIBLE", "CollectibleType.COLLECTIBLE_BEAN" },
    }) do
        plan.act(function(_, ctx) ctx.p = spawn(enum(row[2]), enum(row[3]), 0, 90); watch = {} end)
        plan.waitUntil(function(player, ctx)
            local p = ctx.p
            if not p:Exists() then return player:IsItemQueueEmpty() end
            pinOn(player, p)
            if p.Variant == PickupVariant.PICKUP_COLLECTIBLE then return p.SubType == 0 and player:IsItemQueueEmpty() end
            return p:GetSprite():GetAnimation() == "Collect" or p:GetSprite():GetAnimation() == "PlayerPickupSparkle"
        end, 150, row[1] .. " is taken")
        plan.wait(6)
        plan.note("DIAG " .. row[1] .. " taken", function()
            local list = watch or {}
            watch = nil
            return #list > 0 and table.concat(list, "; ") or "nothing"
        end)
    end
    diag(plan, "Smelter on the held trinket", function(player)
        player:UseActiveItem(CollectibleType.COLLECTIBLE_SMELTER, UseFlag.USE_NOANIM)
    end)
    diag(plan, "Gulp! on a held trinket", function(player)
        player:AddTrinket(FIXTURE_TRINKET, false)
        player:UsePill(PillEffect.PILLEFFECT_GULP, PillColor.PILL_BLUE_BLUE, UseFlag.USE_NOANIM)
    end)
    diag(plan, "AddSmeltedTrinket(first=true)", function(player) player:AddSmeltedTrinket(FIXTURE_TRINKET, true) end)
    diag(plan, "TryRemoveSmeltedTrinket", function(player) player:TryRemoveSmeltedTrinket(FIXTURE_TRINKET) end)
    diag(plan, "AddCollectible(first=true)", function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_STEVEN, 0, true) end)
    diag(plan, "AddCollectible(first=false)", function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_STEVEN, 0, false) end)
    diag(plan, "D4", function(player) player:UseActiveItem(CollectibleType.COLLECTIBLE_D4, UseFlag.USE_NOANIM) end, 10)
    diag(plan, "D100", function(player) player:UseActiveItem(CollectibleType.COLLECTIBLE_D100, UseFlag.USE_NOANIM) end, 10)
    diag(plan, "Yum Heart", function(player)
        player:AddHearts(-2)
        player:UseActiveItem(CollectibleType.COLLECTIBLE_YUM_HEART, UseFlag.USE_NOANIM)
    end)
    diag(plan, "Breakfast added", function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_BREAKFAST, 0, true) end)
    -- When does a lucky penny's luck rise: during its collision or later?
    plan.act(function(player, ctx)
        ctx.p = spawn(PickupVariant.PICKUP_COIN, CoinSubType.COIN_LUCKYPENNY, 0, 90)
        luckProbe = { pre = nil, post = nil }
    end)
    plan.waitUntil(function(player, ctx)
        if not ctx.p:Exists() or ctx.p:GetSprite():GetAnimation() == "Collect" then return true end
        pinOn(player, ctx.p)
        return false
    end, 150, "the lucky penny is taken")
    plan.act(function(player, ctx) ctx.luckNext = player.Luck end)
    plan.wait(2)
    plan.note("DIAG lucky penny luck: before collision, after collision, next update, two updates later", function(player, ctx)
        local probe = luckProbe or {}
        luckProbe = nil
        return string.format("%s, %s, %.2f, %.2f", tostring(probe.pre), tostring(probe.post), ctx.luckNext, player.Luck)
    end)
end)
S.rows[#S.rows].manual = true

-- What a bought pickup looks like in its collision (without the item): the
-- animation, whether it is dead or gone, and when its number rises. DIAG only.
S.add(KEY, "shop_engine", {}, function(plan)
    plan.act(function(player, ctx)
        player:AddCoins(20)
        ctx.keys0 = player:GetNumKeys()
        ctx.p = spawn(PickupVariant.PICKUP_KEY, KeySubType.KEY_NORMAL, 0, 90)
        ctx.p.AutoUpdatePrice = false
        ctx.p.Price = 5
        watch = {}
    end)
    plan.waitUntil(function(player, ctx)
        if not ctx.p:Exists() or ctx.p:IsDead() then return true end
        pinOn(player, ctx.p)
        return false, "walking onto a key for sale"
    end, 150, "the key is bought")
    plan.wait(6)
    plan.note("DIAG bought key", function(player, ctx)
        local list = watch or {}
        watch = nil
        return (#list > 0 and table.concat(list, "; ") or "nothing")
            .. string.format(" | keys %+d, pickup exists %s", player:GetNumKeys() - ctx.keys0, tostring(ctx.p:Exists()))
    end)
end)
S.rows[#S.rows].manual = true

return C
