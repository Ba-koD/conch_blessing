local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Mjolnir (묠니르, docs/items/mjolnir.md): the lifecycle contract and its cases.
-- Each case drives the real club with fire input and reads what the enemies
-- took through REPENTOGON's post-damage callback (the final amounts):
--   swing      a swing deals the holder's damage, and does not push the holder back
--   lightning  at luck 20 every swing hit calls a bolt of 3x damage; at -10 none
--   throw      a full throw plants the hammer; the enemy on its path is struck at
--              the plant, the field freezes and burns an enemy beside it, an
--              attack press calls it back, and the catch's ring hurts and pushes
--   wave       with 파동 the planted hammer sends a Technology ring every second
--              that strikes an enemy outside the field for half the holder's
--              damage and freezes it for 0.5 s
--   epic       Epic Fetus: lobbed along the rocket's arc, planted where it explodes
--   orbs       Ludovico's tear is an electric orb
--   brimwave   Wave and Brimstone: the charge throws the hammer, its rings are
--              Brimstone's, and the swing's wave is Brimstone's
--   chargethrow with every item that charges the bone (Brimstone, Lung, Cursed
--              Eye, Chocolate Milk, C Section) a tap swings and a charge throws
--              a drawn hammer that plants and comes back
--   copies     five copies: the hammer is twice the size and deals twice the
--              damage, reaching an enemy one copy misses
--   multishot  The Inner Eye swings three hammers and plants all three, each with
--              its own field
--   weapons    Brimstone and Wave give way to the club
--   forgotten  the Forgotten's bone becomes the hammer (`cb test mjolnir forgotten`)
local S = require("scripts.dev.item_scenarios")
local LaserAudit = require("scripts.dev.mjolnir_laser_audit")
local H = require("scripts.dev.item_test_support")
local TestBench = require("scripts.dev.test_bench")
local HeldKeys = require("scripts.dev.held_keys")
local LevelRooms = require("scripts.lib.level_rooms")
local C = {}

local RIGHT = ButtonAction and ButtonAction.ACTION_SHOOTRIGHT
local LEFT = ButtonAction and ButtonAction.ACTION_SHOOTLEFT
local HAMMER = "conch_mjolnir_club"
local CLUB, HITBOX = 1, 4

-- One bench at a time owns this: the held action for one player, and the hits
-- recorded on the tracked enemies.
local rig = { hold = nil, player = nil, tracked = {}, hits = {} }

-- Every Mjolnir case ends on this check: a full hold let go in the hand threw
-- the hammer, unless the case opened the hold to measure the engine's own
-- charge (`setHoldOpen`) or Epic Fetus's rocket or a lob carries it (user:
-- "차지모드에서도 망치안나가고 그대로인경우가 많이 보이는데 다 pass로
-- 처리하는거야?"). Mjolnir lists each such release (`_test.kept`).
local EXPLAINED = { holdOpen = true, rocket = true, lob = true }
S.around.MJOLNIR = function(plan, id, build)
    plan.act(function(_, ctx) ctx.keptFrom = #ConchBlessing.mjolnir._test.kept() end)
    build(plan, id)
    plan.guard("every full hold let go threw the hammer, or a rocket, a lob or an opened hold carried it", function(_, ctx)
        local list, counts, odd = ConchBlessing.mjolnir._test.kept(), {}, {}
        for i = (ctx.keptFrom or 0) + 1, #list do
            local row = list[i]
            counts[#counts + 1] = row.why
            if not EXPLAINED[row.why] then odd[#odd + 1] = string.format("frame %d hold %d", row.frame, row.hold) end
        end
        local detail = #counts == 0 and "no full hold stayed in the hand" or "stayed: " .. table.concat(counts, ",")
        if #odd > 0 then detail = detail .. "; unexplained at " .. table.concat(odd, ", ") end
        return #odd == 0, detail
    end)
end

ConchBlessing:AddCallback(ModCallbacks.MC_INPUT_ACTION, function(_, entity, hook, action)
    if not entity or GetPtrHash(entity) ~= rig.player then return end
    if not ((rig.hold and action == rig.hold) or (rig.hold2 and action == rig.hold2) or (rig.move and action == rig.move)) then
        return
    end
    if hook == InputHook.GET_ACTION_VALUE then return 1 end
    return true
end)

-- Mjolnir reads the fire keys themselves (two opposite keys cancel out in the
-- shooting input), which MC_INPUT_ACTION does not reach: Lua's own
-- Input.IsActionPressed reads the rigged keys as held (dev only, put back on
-- unload; scripts/dev/held_keys.lua).
HeldKeys.install(function(action)
    return rig.player ~= nil and ((rig.hold ~= nil and action == rig.hold) or (rig.hold2 ~= nil and action == rig.hold2))
end)

if ModCallbacks.MC_POST_ENTITY_TAKE_DMG then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_ENTITY_TAKE_DMG, function(_, entity, amount, flags, source, _, extra)
        local name = entity and rig.tracked[GetPtrHash(entity)]
        if not name then return end
        local s, x = source and source.Entity, extra and extra.Entity
        rig.hits[#rig.hits + 1] = { target = name, amount = amount, frame = Game():GetFrameCount(),
            ignoresArmor = DamageFlag.DAMAGE_IGNORE_ARMOR and flags & DamageFlag.DAMAGE_IGNORE_ARMOR ~= 0,
            volt = x and x.Type == EntityType.ENTITY_LASER and x:GetData().cbMjolnirArc and x:GetData().cbMjolnirArc.voltDamage,
            arc = x and x.Type == EntityType.ENTITY_LASER and x:GetData().cbMjolnirArc ~= nil,
            source = s and (s.Type .. "." .. s.Variant .. "." .. s.SubType) or "none",
            extra = x and (x.Type .. "." .. x.Variant .. "." .. x.SubType) or "none" }
    end)
end

-- Suppress only the test maggot's own walking after native initialization.
-- Physics, the pull impulse, enemy collisions and damage remain live.
if ModCallbacks.MC_PRE_NPC_UPDATE then
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_NPC_UPDATE, function(_, npc)
        if rig.drift and rig.drift.Ref and GetPtrHash(rig.drift.Ref) == GetPtrHash(npc) then return true end
    end, EntityType.ENTITY_MAGGOT)
end

local function reset()
    rig.drift = nil
    rig.hold, rig.hold2, rig.move, rig.player, rig.tracked, rig.hits = nil, nil, nil, nil, {}, {}
end
if ModCallbacks.MC_PRE_MOD_UNLOAD then
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_MOD_UNLOAD, function(_, mod)
        if mod ~= ConchBlessing and not (ConchBlessing.originalMod and mod == ConchBlessing.originalMod) then return end
        reset()
        HeldKeys.uninstall()
    end)
end

local function arm(plan)
    plan.act(function(player, ctx)
        reset()
        rig.player = GetPtrHash(player)
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, reset)
        for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
    end)
end

local function place(player)
    local room = Game():GetRoom()
    local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
    player.Position = Vector(tl.X + 80, (tl.Y + br.Y) / 2)
    player.Velocity = Vector.Zero
end

local function give(player, id, n)
    while player:GetCollectibleNum(id) < n do player:AddCollectible(id, 0, false) end
end

local function enemy(player, ctx, name, offset)
    local npc = H.target(player, true)
    npc.Position = player.Position + offset
    ctx.enemies = ctx.enemies or {}
    ctx.enemies[name] = { ptr = EntityPtr(npc), offset = offset }
    rig.tracked[GetPtrHash(npc)] = name
    return npc
end

local function npcOf(ctx, name)
    local row = ctx.enemies and ctx.enemies[name]
    local npc = row and row.ptr.Ref
    return npc and npc:Exists() and npc:ToNPC() or nil
end

-- Pin the named enemies where they belong, next to the player.
local function hold(player, ctx, names)
    for _, name in ipairs(names) do
        local npc = npcOf(ctx, name)
        if npc then
            npc.Position = player.Position + ctx.enemies[name].offset
            npc.Velocity = Vector.Zero
        end
    end
end

local function ready(plan, names)
    plan.waitUntil(function(player, ctx)
        hold(player, ctx, names)
        for _, name in ipairs(names) do
            local ok = H.targetReady(npcOf(ctx, name))
            if not ok then return false end
        end
        return true
    end, 60, "the enemies are ready")
end

-- A bolt's damage: the holder's x `boltDamage` (3, user: "번개 데미지는 일괄적으로 3배로 올려").
local function bolt(player) return ConchBlessing.mjolnir.data.boltDamage * player.Damage end
-- A weak hit's (the field's and the chain's current): the holder's x `weakShare` (0.5,
-- user: "내 데미지의 50%로 1초마다", "연쇄번개도 0.5초로 공유하고").
local function weak(player) return ConchBlessing.mjolnir.data.weakShare * player.Damage end
-- Called every update: how far the enemy `name` moved while a weak hit had it
-- paralysed (0.5 s of each second; it may step in the rest), into
-- ctx.heldMoved, and how many updates it was paralysed, ctx.heldFor.
local function watchHeld(player, ctx, name)
    local npc = ctx.enemies and ctx.enemies[name] and ctx.enemies[name].ptr.Ref
    local st = ConchBlessing.mjolnir._test.state(player)
    local row = npc and st and st.paralysed and st.paralysed[GetPtrHash(npc)]
    if row and row.till > Game():GetFrameCount() then
        ctx.heldAt = ctx.heldAt or Vector(npc.Position.X, npc.Position.Y)
        ctx.heldMoved = math.max(ctx.heldMoved or 0, npc.Position:Distance(ctx.heldAt))
        ctx.heldFor = (ctx.heldFor or 0) + 1
    else
        ctx.heldAt = nil
        -- A maggot can leave the ring in the 15 updates between holds.
        -- Keep the fixture in range only while it is free to move. Never
        -- reposition or slow a paralysed enemy while observing its motion.
        if npc and npc:Exists() then
            npc.Position, npc.Velocity = ctx[name .. "Start"], Vector.Zero
        end
    end
end

local function hitsOn(name, from)
    local list = {}
    for _, hit in ipairs(rig.hits) do
        if hit.target == name and hit.frame >= (from or 0) then list[#list + 1] = hit end
    end
    return list
end

local function describe(list)
    local parts = {}
    for _, hit in ipairs(list) do
        parts[#parts + 1] = string.format("%.2f from %s extra %s ignoreArmor=%s", hit.amount, hit.source, hit.extra, tostring(hit.ignoresArmor))
    end
    return "[" .. table.concat(parts, "; ") .. "]"
end

-- How many hits on `name` came to `amount` (within 1%).
local function count(list, amount)
    local n = 0
    for _, hit in ipairs(list) do
        if math.abs(hit.amount - amount) <= 0.01 * amount + 0.001 then n = n + 1 end
    end
    return n
end

-- The holder's bone: the club, or with Mom's Knife the scythe (8.2, `cb test
-- mjolnir knifeclub`), and their hitboxes.
local function clubs(player)
    local main, hitboxes = {}, {}
    local hash = GetPtrHash(player)
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
        local knife = (e.Variant == CLUB or e.Variant == 2) and e:ToKnife()
        if not knife then goto next end
        local owner = knife.SubType == HITBOX and knife:GetHitboxParentKnife() or knife
        if owner and owner:GetData().cbMjolnirHammer then goto next end
        -- A fetus owns its club even though the player spawned it.
        if owner and ConchBlessing.mjolnir.fetus.of(owner.Parent) then goto next end
        owner = owner and ((owner.Parent and owner.Parent:ToPlayer()) or (owner.SpawnerEntity and owner.SpawnerEntity:ToPlayer()))
        if owner and GetPtrHash(owner) == hash then
            if knife.SubType == HITBOX then hitboxes[#hitboxes + 1] = knife else main[#main + 1] = knife end
        end
        ::next::
    end
    return main, hitboxes
end

local function sheetOf(knife)
    local sprite = knife:GetSprite()
    local layer = type(sprite.GetLayer) == "function" and sprite:GetLayer(0)
    return layer and layer:GetSpritesheetPath() or "?"
end

local function state(player) return ConchBlessing.mjolnir._test.state(player) end
-- The hammers of the throws out, every one the engine's club (see mjolnir.lua
-- "the throw"), in `wanted` state if given; the planted ones; the first spot.
local function hammersOf(st, wanted)
    local out = {}
    for _, h in ipairs(st and st.hammers or {}) do
        if wanted == nil or h.state == wanted then out[#out + 1] = h end
    end
    return out
end
local function spotsOf(st) return hammersOf(st, "planted") end
local function plantedSpot(st) local h = spotsOf(st)[1]; return h and h.spot end
local function fieldOf(player) return ConchBlessing.mjolnir._test.fieldRadius(player.TearRange) end

-- Mom's Knives the engine fires (with Brimstone, off a club out of the hand).
local knivesMade = 0
if ModCallbacks.MC_POST_KNIFE_INIT then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_KNIFE_INIT, function(_, knife)
        if knife.SubType == (KnifeSubType and KnifeSubType.PROJECTILE or 1) then knivesMade = knivesMade + 1 end
    end)
end

-- Press fire for `press` updates, then watch `watch` more, pinning the named
-- enemies; ctx.far is the farthest the player got from where the press began.
local function swing(plan, label, names, press, watch)
    plan.act(function(player, ctx)
        place(player)
        hold(player, ctx, names)
        ctx.t, ctx.start, ctx.far, ctx.from, ctx.swungAt = 0, Vector(player.Position.X, player.Position.Y), 0, Game():GetFrameCount(), nil
        rig.hold = RIGHT
    end)
    -- Held at least `press` updates and until the swing shows: a press inside
    -- the bone's fire delay (up to 21 updates) waits for it.
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        local _, hitboxes = clubs(player)
        if #hitboxes > 0 and not ctx.swungAt then ctx.swungAt = ctx.t end
        if ctx.t > press and (ctx.swungAt or ctx.t > 26) then rig.hold = nil end
        hold(player, ctx, names)
        ctx.far = math.max(ctx.far, player.Position:Distance(ctx.start))
        return ctx.t >= math.max(press, ctx.swungAt or 26) + watch
    end, press + watch + 30, label)
end

local function requireApi(plan)
    plan.require("REPENTOGON weapon and damage callbacks present", function(player)
        local ok = CacheFlag.CACHE_WEAPON and WeaponType and WeaponType.WEAPON_BONE
            and type(player.EnableWeaponType) == "function" and ModCallbacks.MC_POST_ENTITY_TAKE_DMG
        return ok and true or nil, "CACHE_WEAPON, WEAPON_BONE, EnableWeaponType and MC_POST_ENTITY_TAKE_DMG required"
    end)
end

local function setup(plan, id, n)
    requireApi(plan)
    arm(plan)
    plan.act(function(player)
        give(player, id, n or 1)
        place(player)
    end)
    plan.wait(10)
end

-- ------------------------------------------------------------------ lifecycle
-- n copies: the attack is the club, drawn as the hammer, at 1 + 0.25(n-1) of
-- its size; with none, tears again and no hammer left.
C.MJOLNIR = { stage = function(plan, _, n)
    plan.wait(6)
    if n > 0 then
        plan.check("the attack is the club, not tears", function(player)
            if not WeaponType or not WeaponType.WEAPON_BONE then return nil, "WeaponType unavailable" end
            return player:HasWeaponType(WeaponType.WEAPON_BONE) and not player:HasWeaponType(WeaponType.WEAPON_TEARS),
                string.format("bone=%s tears=%s", tostring(player:HasWeaponType(WeaponType.WEAPON_BONE)),
                    tostring(player:HasWeaponType(WeaponType.WEAPON_TEARS)))
        end)
        plan.check(string.format("one club, drawn as the hammer, at %.2fx", 1 + 0.25 * (n - 1)), function(player)
            local main = clubs(player)
            local club = main[1]
            if not club then return false, "no club" end
            local want = 1 + 0.25 * (n - 1)
            return #main == 1 and sheetOf(club):lower():find(HAMMER, 1, true) ~= nil and math.abs(club.Scale - want) < 0.001,
                string.format("clubs=%d sheet=%s Scale=%.3f", #main, sheetOf(club), club.Scale)
        end)
    else
        plan.check("without Mjolnir the attack is tears and no hammer is left", function(player)
            local main = clubs(player)
            local dressed = 0
            for _, club in ipairs(main) do
                if sheetOf(club):lower():find(HAMMER, 1, true) then dressed = dressed + 1 end
            end
            return player:HasWeaponType(WeaponType.WEAPON_TEARS) and dressed == 0 and state(player) == nil,
                string.format("tears=%s clubs=%d hammers=%d state=%s", tostring(player:HasWeaponType(WeaponType.WEAPON_TEARS)),
                    #main, dressed, tostring(state(player)))
        end)
    end
end }

-- ------------------------------------------------------------------ cases
S.add("MJOLNIR", "swing", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx) enemy(player, ctx, "near", Vector(36, 0)) end)
    ready(plan, { "near" })
    for i = 1, 2 do
        plan.act(function(player) player.Luck = -10 end)
        swing(plan, "swing " .. i, { "near" }, 2, 25)
        plan.check("swing " .. i .. ": one hit for the holder's damage, no lightning", function(player, ctx)
            local list = hitsOn("near", ctx.from)
            return #list == 1 and count(list, player.Damage) == 1 and list[1].extra == "8.1.4",
                string.format("Damage %.2f, hits %s", player.Damage, describe(list))
        end)
        plan.check("swing " .. i .. ": the holder is not pushed back", function(_, ctx)
            return ctx.far <= 3, string.format("moved %.1f (the vanilla club pushes 33)", ctx.far)
        end)
    end
end)

S.add("MJOLNIR", "lightning", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx) enemy(player, ctx, "near", Vector(36, 0)) end)
    ready(plan, { "near" })
    plan.act(function(player) player.Luck = 20 end)
    swing(plan, "a swing at luck 20", { "near" }, 2, 10)
    plan.check("luck 20: the swing hit and a bolt of 3x damage from the holder", function(player, ctx)
        local list = hitsOn("near", ctx.from)
        local struck
        for _, hit in ipairs(list) do if hit.extra == "none" and hit.source:sub(1, 2) == "1." then struck = hit end end
        return #list == 2 and count(list, player.Damage) == 1 and struck ~= nil and struck.ignoresArmor
            and math.abs(struck.amount - bolt(player)) <= 0.02 * player.Damage,
            string.format("Damage %.2f, hits %s", player.Damage, describe(list))
    end)
    plan.act(function(player) player.Luck = -10 end)
    swing(plan, "a swing at luck -10", { "near" }, 2, 10)
    plan.check("luck -10: no bolt", function(player, ctx)
        local list = hitsOn("near", ctx.from)
        return #list == 1 and count(list, player.Damage) == 1, string.format("hits %s", describe(list))
    end)
end)

-- The lightning rolls (`rollLightning`) all answer `answer` from here on, and
-- every weak hit is noted: who took it and how long it paralysed them.
local function rollsAnswer(plan, answer)
    plan.act(function(_, ctx)
        local mj = ConchBlessing.mjolnir
        if not ctx.realRoll then
            ctx.realRoll, ctx.realWeak = mj.rollLightning, mj.finishWeakHit
            ctx.cleanupFns = ctx.cleanupFns or {}
            table.insert(ctx.cleanupFns, function() mj.rollLightning, mj.finishWeakHit = ctx.realRoll, ctx.realWeak end)
            mj.finishWeakHit = function(player, npc, scale)
                ctx.realWeak(player, npc, scale)
                local st = state(player)
                local row = npc and st and st.paralysed and st.paralysed[GetPtrHash(npc)]
                local name = npc and rig.tracked[GetPtrHash(npc)]
                if name then
                    ctx.frozen[name] = row and row.till - Game():GetFrameCount() or -1
                    ctx.at[#ctx.at + 1] = string.format("%s@%.0f,%.0f", name, npc.Position.X - player.Position.X,
                        npc.Position.Y - player.Position.Y)
                end
            end
        end
        ctx.rolled, ctx.frozen, ctx.at = 0, {}, {}
        mj.rollLightning = function(owner)
            ctx.rolled = ctx.rolled + 1
            if answer == nil then return ctx.realRoll(owner) end
            return answer
        end
    end)
end

-- Mjolnir's direct hits have the holder as source and no extra entity.
-- A native arc can also list the holder as its source.
local function ownHits(list, amount)
    local n = 0
    for _, hit in ipairs(list) do
        if hit.source:sub(1, 2) == "1." and hit.extra == "none"
            and math.abs(hit.amount - amount) <= 0.01 * amount + 0.001 then n = n + 1 end
    end
    return n
end

local CHAIN = { "a", "b", "c", "far" }
-- a in the swing's way, b and c each 0.6 of the chain's reach on, `far` 1.3
-- of it past c, all in a row. The 1x1 room is too short for the full reach
-- (the wall pushed a `far` below c back into reach), so the bench shrinks the
-- reach to 100 units at the base range; it still grows with range.
local function chainEnemies(plan)
    plan.act(function(player, ctx)
        local chain = ConchBlessing.mjolnir.chain
        local real = chain.data.reach
        chain.data.reach = 100
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function() chain.data.reach = real end)
        local reach = chain.reach(player)
        ctx.reach = reach
        enemy(player, ctx, "a", Vector(36, 0))
        enemy(player, ctx, "b", Vector(36 + reach * 0.6, 0))
        enemy(player, ctx, "c", Vector(36 + reach * 1.2, 0))
        enemy(player, ctx, "far", Vector(36 + reach * 2.5, 0))
    end)
    ready(plan, CHAIN)
end
-- Each chain enemy's weak hits and bolts of `boltAmount` since the swing.
local function chainTally(player, ctx, boltAmount)
    local w, b = {}, {}
    for _, name in ipairs(CHAIN) do
        local list = hitsOn(name, ctx.from)
        w[name], b[name] = 0, ownHits(list, boltAmount)
        for _, hit in ipairs(list) do
            if hit.extra == "7.10.0" and hit.ignoresArmor and H.near(hit.amount, weak(player)) then
                w[name] = w[name] + 1
            end
        end
    end
    return w, b, string.format("reach %.0f rolls %d weak a%d b%d c%d far%d, bolts a%d b%d c%d far%d, paralysed b%s c%s, hops %s",
        ctx.reach, ctx.rolled, w.a, w.b, w.c, w.far, b.a, b.b, b.c, b.far, tostring(ctx.frozen.b), tostring(ctx.frozen.c),
        table.concat(ctx.at, " "))
end

-- With Jacob's Ladder a swing's hit passes the weak lightning on to the
-- nearest enemy in reach, and that one on, each enemy once; every hop is a
-- weak hit (half the damage, 0.5 s paralysis) that rolls the strong bolt
-- (user: "야곱의 사다리 + 묠니르는 연쇄번개 가능한거고", "약한 항상 + 강한 확률").
-- Without it a swing chains nowhere.
S.add("MJOLNIR", "ladder", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_JACOBS_LADDER, 0, false) end)
    plan.wait(10)
    chainEnemies(plan)
    rollsAnswer(plan, false)
    swing(plan, "a swing at a, b and c beyond it, every roll failing", CHAIN, 2, 30)
    plan.check("rolls failing: b and c each take one weak hit, paralysed 0.5 s; no bolt anywhere; far nothing", function(player, ctx)
        local w, b, text = chainTally(player, ctx, bolt(player))
        local freeze = 15 -- half a second at 30 updates/s
        return w.a == 0 and w.b == 1 and w.c == 1 and w.far == 0 and b.a + b.b + b.c + b.far == 0
            and ctx.frozen.b == freeze and ctx.frozen.c == freeze and ctx.rolled == 3, text
    end)
    rollsAnswer(plan, true)
    swing(plan, "a swing with every roll coming up", CHAIN, 2, 30)
    plan.check("rolls coming up: a struck by the swing's bolt, b and c each a weak hit and a bolt; far nothing", function(player, ctx)
        local w, b, text = chainTally(player, ctx, bolt(player))
        return w.a == 0 and w.b == 1 and w.c == 1 and w.far == 0 and b.a == 1 and b.b == 1 and b.c == 1 and b.far == 0, text
    end)
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_JACOBS_LADDER) end)
    plan.wait(10)
    rollsAnswer(plan, true)
    swing(plan, "a swing without Jacob's Ladder", CHAIN, 2, 30)
    plan.check("without Jacob's Ladder the swing's bolt goes on nowhere", function(player, ctx)
        local w, b, text = chainTally(player, ctx, bolt(player))
        return b.a == 1 and w.b + w.c + w.far + b.b + b.c + b.far == 0, text
    end)
end)

-- Compare the vanilla tear to real hammer swings on identical dry targets.
-- The laser is the extra damage source in both cases. HP detects an automatic
-- arc on top of a controlled one even if both report the player as owner.
S.add("MJOLNIR", "ladder_native", { probe = true }, function(plan, id)
    requireApi(plan)
    arm(plan)
    plan.require("dry room for isolated electric damage", function()
        return not Game():GetRoom():HasWater() or nil, "dry room required"
    end)
    plan.act(function(player)
        player:AddCollectible(CollectibleType.COLLECTIBLE_JACOBS_LADDER, 0, false)
        place(player)
    end)
    plan.wait(10)
    for _, sample in ipairs({
        { "tear", 2, 80 }, { "tear", 7, 60 }, { "tear", 3, 150 },
        { "swing", 2, 80 }, { "swing", 7, 60 }, { "swing", 3, 150 },
        -- Range also grows the swing itself. Check a single initial hit
        -- before giving the range item, then separate the targets further.
        { "bolts", 7, 60 }, { "swing", 2, 230 }, { "range up", 2, 230 },
        { "water", 3, 150 },
    }) do
        local kind, n, gap = sample[1], sample[2], sample[3]
        local label = string.format("%s x%d gap%d", kind, n, gap)
        local vanilla, wet = kind == "tear", kind == "water"
        local bolts = kind == "bolts" or wet
        local names = {}
        for i = 1, n do names[i] = string.char(96 + i) end
        if wet then
            plan.require("water API for wet chain", function()
                local room = Game():GetRoom()
                return type(room.SetWaterAmount) == "function" and type(room.GetWaterAmount) == "function" or nil
            end)
        end
        plan.act(function(player, ctx)
            if not vanilla then give(player, id, 1) end
            if kind == "range up" then player:AddCollectible(CollectibleType.COLLECTIBLE_MOMS_LIPSTICK, 0, false) end
            if wet then
                local room = Game():GetRoom()
                local was, serial = room:GetWaterAmount(), ctx.rooms
                table.insert(ctx.cleanupFns, function()
                    if ctx.rooms == serial then Game():GetRoom():SetWaterAmount(was) end
                end)
                room:SetWaterAmount(1)
            end
            place(player)
            for _, old in pairs(ctx.enemies or {}) do if old.ptr.Ref then old.ptr.Ref:Remove() end end
            ctx.enemies, rig.tracked, rig.hits = {}, {}, {}
            for i, name in ipairs(names) do enemy(player, ctx, name, Vector(36 + (i - 1) * gap, 0)) end
        end)
        plan.wait(10)
        ready(plan, names)
        rollsAnswer(plan, nil) -- observe the real rolls at deterministic luck values
        plan.act(function(player, ctx)
            player.Luck = bolts and 20 or -10
            ctx.hp, ctx.from = {}, Game():GetFrameCount()
            for _, name in ipairs(names) do ctx.hp[name] = npcOf(ctx, name).HitPoints end
            if vanilla then player:FireTear(player.Position, Vector(10, 0), false, true, false, player, 1) end
        end)
        if vanilla then
            plan.waitUntil(function(player, ctx)
                hold(player, ctx, names)
                return Game():GetFrameCount() - ctx.from >= 44
            end, 48, label)
        else
            swing(plan, label, names, 2, 48)
        end
        plan.check(label, function(player, ctx)
            local reached = n
            if vanilla then reached = gap > 120 and 1 or math.min(5, n)
            elseif kind == "swing" and gap == 230 then reached = 1 end
            local ok, out = ctx.rolled == (vanilla and 0 or reached) and Game():GetRoom():HasWater() == wet, {}
            local first
            for i, name in ipairs(names) do
                local list = hitsOn(name, ctx.from)
                local npc = npcOf(ctx, name)
                local lost = ctx.hp[name] - npc.HitPoints
                local expected = i <= reached and player.Damage * ((i == 1 and 1 or 0.5) + (bolts and 3 or 0)) or 0
                if wet then expected = expected + n * player.Damage * 0.3 end
                local arcs, shocks, trace = 0, 0, {}
                for _, hit in ipairs(list) do
                    first = first or hit.frame
                    local electric = hit.extra == "7.10.0"
                    if electric then
                        arcs = arcs + 1
                        ok = ok and hit.frame - first == i - 1
                        if not vanilla then
                            ok = ok and hit.ignoresArmor and ctx.frozen[name] == 15
                                and H.near(hit.amount, player.Damage * 0.5)
                        end
                    elseif hit.ignoresArmor and H.near(hit.amount, player.Damage * 0.3) then
                        shocks = shocks + 1
                    end
                    trace[#trace + 1] = string.format("%s@%d=%.2f%s", hit.extra, hit.frame - first,
                        hit.amount, hit.ignoresArmor and "*" or "")
                end
                ok = ok and math.abs(lost - expected) < 0.03 and arcs == (i > 1 and i <= reached and 1 or 0)
                    and shocks == (wet and n or 0) and ownHits(list, player.Damage * 3) == (bolts and 1 or 0)
                    and #list == (i <= reached and (bolts and 2 or 1) or 0) + shocks
                out[i] = string.format("%s %.2f[%s]", name, lost, table.concat(trace, ","))
            end
            return ok, string.format("damage=%.2f range=%.0f rolls=%d %s", player.Damage, player.TearRange, ctx.rolled, table.concat(out, " "))
        end)
    end
end)
S.rows[#S.rows].manual = true


-- Keep Jacob's automatic arcs on flying clubs. Incubus's own swing uses
-- the controlled chain at its familiar share, even far from the player.
S.add("MJOLNIR", "ladder_sources", { probe = true }, function(plan, id)
    setup(plan, id)
    local pair = { "start", "next" }
    plan.act(function(player, ctx)
        player:AddCollectible(CollectibleType.COLLECTIBLE_JACOBS_LADDER, 0, false)
        player:AddCollectible(CollectibleType.COLLECTIBLE_INCUBUS, 0, false)
        enemy(player, ctx, "start", Vector(176, 0))
        enemy(player, ctx, "next", Vector(256, 0))
    end)
    plan.wait(20)
    ready(plan, pair)
    plan.act(function(player, ctx)
        player.Luck = -10
        ctx.t, ctx.from = 0, Game():GetFrameCount()
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        place(player)
        hold(player, ctx, pair)
        for _, f in ipairs(Isaac.FindByType(EntityType.ENTITY_FAMILIAR, FamiliarVariant.INCUBUS)) do
            f.Position, f.Velocity = player.Position + Vector(140, 0), Vector.Zero
        end
        rig.hold = ctx.t >= 4 and ctx.t < 6 and RIGHT or nil
        return ctx.t >= 30
    end, 32, "Incubus alone swings at the pair")
    plan.check("Incubus chains at half its own swing damage", function(player, ctx)
        local a, b = hitsOn("start", ctx.from), hitsOn("next", ctx.from)
        return #a == 1 and #b == 1 and b[1].arc and b[1].ignoresArmor and H.near(b[1].amount, a[1].amount * 0.5),
            describe(a) .. " -> " .. describe(b)
    end)
    plan.act(function(player, ctx)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_INCUBUS)
        ctx.t, rig.hold = 0, RIGHT
    end)
    local function automatic(label, from)
        plan.check(label .. " keeps the native electric arc", function(_, ctx)
            local hits = hitsOn("next", ctx[from])
            local native, controlled = 0, 0
            for _, hit in ipairs(hits) do
                if hit.arc then controlled = controlled + 1
                elseif hit.extra == "7.10.0" then native = native + 1 end
            end
            return native > 0 and controlled == 0, describe(hits)
        end)
    end
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        if ctx.t == 20 then
            ctx.spinFrom = Game():GetFrameCount()
            ctx.enemies.start.offset, ctx.enemies.next.offset = Vector(0, 32), Vector(0, 112)
        end
        hold(player, ctx, pair)
        return ctx.t >= 65
    end, 67, "spin through the first enemy")
    automatic("spin", "spinFrom")
    plan.act(function(_, ctx)
        ctx.enemies.start.offset, ctx.enemies.next.offset = Vector(120, 0), Vector(120, 80)
        ctx.launch = Game():GetFrameCount()
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        hold(player, ctx, pair)
        if ctx.t == 90 then rig.hold = nil end
        return ctx.t > 90 and state(player).phase == "planted"
    end, 90, "throw through the first enemy")
    automatic("throw", "launch")
end)
S.rows[#S.rows].manual = true

-- In a large room the camera scrolls; the strap is drawn at the held club's
-- ring all the same (user: "큰방에서 좀 깨지는경우가 많음"). Each draw of the
-- club is checked right after Mjolnir's: where it put the ring (its scroll-free
-- `cbStrapAt` plus the callback's offset) against the ring found from
-- WorldToScreen, which holds the scroll by itself.
local strapSeen
if ModCallbacks.MC_POST_KNIFE_RENDER then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_KNIFE_RENDER, function(_, knife, offset)
        if not strapSeen or not offset or knife.SubType == 4 then return end
        local data = knife:GetData()
        if not data.cbStrapAt then return end
        local ring = ConchBlessing.mjolnir._test.clubRing(knife, Isaac.WorldToScreen(knife.Position + knife.PositionOffset))
        if not ring then return end
        strapSeen.n = strapSeen.n + 1
        strapSeen.worst = math.max(strapSeen.worst, (data.cbStrapAt + offset):Distance(ring))
        strapSeen.scroll = math.max(strapSeen.scroll, offset:Length())
    end)
end
S.add("MJOLNIR", "bigroom", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(_, ctx)
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function() strapSeen = nil end)
        Isaac.ExecuteCommand("goto s.bossrush")
    end)
    plan.wait(30)
    plan.act(function(player)
        local br = Game():GetRoom():GetBottomRightPos()
        player.Position, player.Velocity = Vector(br.X - 120, br.Y - 100), Vector.Zero
    end)
    plan.wait(40)
    plan.act(function() strapSeen = { n = 0, worst = 0, scroll = 0 } end)
    plan.waitUntil(function(player)
        player.Velocity = Vector.Zero
        return strapSeen.n >= 20
    end, 90, "the held hammer drawn 20 times")
    plan.check("in the scrolled 2x2 room the strap is drawn at the club's ring, the scroll counted once", function()
        local s = strapSeen
        return s.scroll > 50 and s.worst <= 1, string.format("%d draws, scroll %.0f px, worst %.2f px off", s.n, s.scroll, s.worst)
    end)
end)

-- A recording-friendly pass through every attachment path, with no targets
-- or lightning obscuring the grip. The production render tests verify the
-- transformed pixel anchors offline; here the real game draws their motion.
S.add("MJOLNIR", "straplook", { probe = true }, function(plan, id)
    setup(plan, id)
    local C = CollectibleType
    local actions = ButtonAction or {}
    local rows = {
        { "base", 1, {} },
        { "large hammer and range", 5, { C.COLLECTIBLE_MOMS_LIPSTICK, C.COLLECTIBLE_MOMS_LIPSTICK, C.COLLECTIBLE_MOMS_LIPSTICK } },
        { "multishot and familiar", 1, { C.COLLECTIBLE_INNER_EYE, C.COLLECTIBLE_INCUBUS } },
        { "Mom's Knife", 1, { C.COLLECTIBLE_MOMS_KNIFE } },
        { "Epic Fetus", 1, { C.COLLECTIBLE_EPIC_FETUS } },
        { "Stormbreaker", 1, { ConchBlessing.ItemData.MEGINGJORD.id, ConchBlessing.ItemData.JARNGREIPR.id } },
    }
    for _, row in ipairs(rows) do
        plan.act(function(player, ctx)
            player.Position = Game():GetRoom():GetCenterPos()
            player.Velocity = Vector.Zero
            give(player, id, row[2])
            for _, item in ipairs(row[3]) do player:AddCollectible(item, 0, false) end
            ctx.phases, ctx.spun = {}, false
        end)
        plan.wait(20)
        plan.note(row[1], function(player)
            return string.format("range %.0f, copies %d, Thor %s", player.TearRange, player:GetCollectibleNum(id),
                tostring(ConchBlessing.thor.active(player)))
        end)
        for _, action in ipairs({ RIGHT, LEFT, actions.ACTION_SHOOTUP, actions.ACTION_SHOOTDOWN }) do
            plan.act(function() rig.hold = action end)
            plan.wait(2)
            plan.act(function() rig.hold = nil end)
            plan.wait(13)
        end
        plan.act(function() rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.spun = ctx.spun or state(player).spinAt ~= nil
            ctx.t = (ctx.t or 0) + 1
            return ctx.t >= 70
        end, 71, row[1] .. " charging and rotating")
        plan.act(function(_, ctx) rig.hold, ctx.t = nil, 0 end)
        plan.waitUntil(function(player, ctx)
            local st = state(player)
            if st then ctx.phases[st.phase] = true end
            return st and st.phase == "planted"
        end, 120, row[1] .. " planted")
        plan.wait(20)
        plan.act(function() rig.hold = RIGHT end)
        plan.wait(2)
        plan.act(function() rig.hold = nil end)
        plan.waitUntil(function(player, ctx)
            local st = state(player)
            if st then ctx.phases[st.phase] = true end
            return st and st.phase == "hand" and player:CanShoot()
        end, 120, row[1] .. " caught")
        plan.note(row[1] .. " render path", function(_, ctx)
            return string.format("spin=%s, out=%s, lob=%s, planted=%s, back=%s, hand=%s", tostring(ctx.spun),
                tostring(ctx.phases.out), tostring(ctx.phases.lob), tostring(ctx.phases.planted),
                tostring(ctx.phases.back), tostring(ctx.phases.hand))
        end)
        plan.act(function(player, ctx)
            for _, item in ipairs(row[3]) do player:RemoveCollectible(item) end
            while player:GetCollectibleNum(id) > 1 do player:RemoveCollectible(id) end
            ctx.t = 0
        end)
        plan.wait(15)
    end
end)
S.rows[#S.rows].manual = true

-- The recall brings the loose pickups it passes home (user: "꽂힌거 다시 돌아오게
-- 시킬 때, 아이템을 가져오게 가능한가?", "픽업만 다 끌고오게"): a penny beside the
-- planted hammer and a key on its way ride on it and are the holder's by touch;
-- an item on its pedestal beside it, a priced coin on the way and a bomb out of
-- its reach stay where they were.
S.add("MJOLNIR", "fetch", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(_, ctx)
        ctx.t = 0
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 90 then rig.hold = nil end
        local st = state(player)
        return ctx.t > 90 and st ~= nil and st.phase == "planted"
    end, 170, "charged, thrown and planted")
    plan.act(function(player, ctx)
        local spot = plantedSpot(state(player))
        local mid = (player.Position + spot) * 0.5
        local function drop(name, variant, sub, at)
            local e = Isaac.Spawn(EntityType.ENTITY_PICKUP, variant, sub, at, Vector.Zero, nil):ToPickup()
            ctx.pickups = ctx.pickups or {}
            ctx.pickups[name] = { ptr = EntityPtr(e) }
            return e
        end
        drop("penny", PickupVariant.PICKUP_COIN, CoinSubType.COIN_PENNY, spot + Vector(0, 14))
        drop("key", PickupVariant.PICKUP_KEY, KeySubType.KEY_NORMAL, mid + Vector(0, 10))
        drop("item", PickupVariant.PICKUP_COLLECTIBLE, CollectibleType.COLLECTIBLE_SAD_ONION, spot + Vector(0, -20))
        local priced = drop("priced", PickupVariant.PICKUP_COIN, CoinSubType.COIN_PENNY, mid + Vector(0, -10))
        priced.AutoUpdatePrice = false
        priced.Price = 15
        drop("far", PickupVariant.PICKUP_BOMB, BombSubType.BOMB_NORMAL, spot + Vector(0, 80))
    end)
    plan.wait(25) -- the pickups land and settle
    plan.act(function(player, ctx)
        for _, row in pairs(ctx.pickups) do
            local e = row.ptr.Ref
            row.start = e and Vector(e.Position.X, e.Position.Y)
        end
        ctx.coins, ctx.keys, ctx.bombs = player:GetNumCoins(), player:GetNumKeys(), player:GetNumBombs()
        ctx.t, ctx.rode = 0, 0
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        if ctx.t > 2 then rig.hold = nil end
        player.Velocity = Vector.Zero
        local st = state(player)
        local h = st and hammersOf(st, "back")[1]
        local penny = ctx.pickups.penny.ptr.Ref
        if h and penny and penny:Exists() and penny.Position:Distance(h.at) < 1 then ctx.rode = ctx.rode + 1 end
        return ctx.t > 2 and st ~= nil and st.phase == "hand"
    end, 60, "called back and caught")
    plan.wait(8)
    plan.check("the penny beside the hammer and the key on its way ride home on it and are taken by touch", function(player, ctx)
        local coins, keys = player:GetNumCoins() - ctx.coins, player:GetNumKeys() - ctx.keys
        -- taken: gone, or dead playing its "Collect" animation before it goes
        local function gone(name) local e = ctx.pickups[name].ptr.Ref; return not (e and e:Exists()) or e:IsDead() end
        local function seen(name)
            local e = ctx.pickups[name].ptr.Ref
            e = e and e:ToPickup()
            if not e then return "none" end
            return string.format("exists=%s touched=%s dead=%s anim=%s at %.0f,%.0f", tostring(e:Exists()), tostring(e.Touched),
                tostring(e:IsDead()), e:GetSprite():GetAnimation(), e.Position.X, e.Position.Y)
        end
        return ctx.rode >= 3 and coins == 1 and keys == 1 and gone("penny") and gone("key"),
            string.format("penny on the hammer %d updates, coins +%d, keys +%d, penny %s, key %s", ctx.rode, coins, keys,
                seen("penny"), seen("key"))
    end)
    plan.check("the item on its pedestal, the priced coin and the bomb out of reach stay where they were", function(player, ctx)
        local parts, ok = {}, true
        for _, name in ipairs({ "item", "priced", "far" }) do
            local row = ctx.pickups[name]
            local e = row.ptr.Ref
            local moved = e and e:Exists() and row.start and e.Position:Distance(row.start) or -1
            ok = ok and moved >= 0 and moved < 2
            parts[#parts + 1] = string.format("%s moved %.1f", name, moved)
        end
        ok = ok and player:GetNumBombs() == ctx.bombs
        return ok, table.concat(parts, ", ") .. string.format(", bombs +%d", player:GetNumBombs() - ctx.bombs)
    end)
    plan.check("nothing is left marked as carried", function()
        local n = 0
        for _ in pairs(ConchBlessing.mjolnir._test.carriedBy()) do n = n + 1 end
        return n == 0, n .. " marked"
    end)
end)

S.add("MJOLNIR", "throw", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx)
        player.Luck = -10
        enemy(player, ctx, "path", Vector(120, 0))
        enemy(player, ctx, "side", Vector(0, -100))
    end)
    ready(plan, { "path", "side" })
    plan.act(function(_, ctx)
        ctx.t, ctx.from = 0, Game():GetFrameCount()
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        hold(player, ctx, { "path", "side" })
        if ctx.t == 90 then rig.hold = nil end
        local st = state(player)
        return ctx.t > 90 and st ~= nil and st.phase == "planted"
    end, 170, "charged, thrown and planted")
    plan.wait(2)
    plan.check("the enemy on the path: hit once for the holder's damage, then struck for 3x at the plant", function(player)
        local list = hitsOn("path")
        return #list == 2 and count(list, player.Damage) == 1 and count(list, bolt(player)) == 1,
            string.format("Damage %.2f, hits %s", player.Damage, describe(list))
    end)
    plan.act(function(player, ctx)
        local st = state(player)
        ctx.spot = plantedSpot(st)
        ctx.club = clubs(player)[1]
        local npc = enemy(player, ctx, "field", Vector(0, 0))
        npc.Position = plantedSpot(st) + Vector(0, 50)
        ctx.fieldStart = Vector(npc.Position.X, npc.Position.Y)
    end)
    plan.waitUntil(function(player, ctx)
        player.Velocity = Vector.Zero
        hold(player, ctx, { "path", "side" })
        return H.targetReady(npcOf(ctx, "field"))
    end, 30, "the field enemy is ready")
    plan.act(function(_, ctx) ctx.t, ctx.fieldFrom, ctx.heldMoved, ctx.heldFor = 0, Game():GetFrameCount(), 0, 0 end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        hold(player, ctx, { "path", "side" })
        watchHeld(player, ctx, "field")
        return ctx.t >= 30
    end, 31, "a second planted")
    plan.check("the hammer stays planted on its spot, no club of the engine's left out", function(player, ctx)
        local st = state(player)
        local h = spotsOf(st)[1]
        local out = 0
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
            if e:GetData().cbMjolnirHammer then out = out + 1 end
        end
        return st and st.phase == "planted" and h ~= nil and h.knife == nil and h.spot:Distance(ctx.spot) < 0.01 and out == 0,
            string.format("phase=%s, clubs of ours out %d", tostring(st and st.phase), out)
    end)
    plan.check("the field's weak lightning hits the enemy beside it once a second for half, held still while paralysed, no bolt at luck -10", function(player, ctx)
        local npc = npcOf(ctx, "field")
        if not npc then return false, "enemy gone" end
        local list = hitsOn("field", ctx.fieldFrom)
        return ctx.heldMoved <= 2 and ctx.heldFor == 15 and #list == 1 and count(list, weak(player)) == 1,
            string.format("moved %.1f in %d paralysed updates, %d hits in 30 updates (weak %.2f) %s", ctx.heldMoved,
                ctx.heldFor, #list, weak(player), describe(list))
    end)
    plan.check("the weak hit paralysed the field enemy for 0.5 s", function(player, ctx)
        local npc = npcOf(ctx, "field")
        local row = npc and state(player).paralysed and state(player).paralysed[GetPtrHash(npc)]
        local list = hitsOn("field", ctx.fieldFrom)
        local duration = row and list[1] and row.till - list[1].frame or -1
        ctx.lastWeak = list[1] and list[1].frame
        return duration == 15, string.format("paralysis %d updates from the weak hit", duration)
    end)
    -- Every weak hit rolls the strong bolt (user: "영역에서 약한 번개는 항상 때리고
    -- 때릴때마다 확률"): at luck 50 (220%) each brings one.
    plan.act(function(player, ctx) player.Luck = 50; ctx.t, ctx.fieldFrom = 0, Game():GetFrameCount() end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        hold(player, ctx, { "path", "side" })
        watchHeld(player, ctx, "field")
        return ctx.t >= 30
    end, 31, "a second planted at luck 50")
    plan.check("luck 50: the field's weak hit brings a 3x bolt with it", function(player, ctx)
        local list = hitsOn("field", ctx.fieldFrom)
        local interval = list[1] and ctx.lastWeak and list[1].frame - ctx.lastWeak or -1
        return interval == 30 and #list == 2 and list[1].ignoresArmor and list[2].ignoresArmor
            and count(list, weak(player)) == 1 and count(list, bolt(player)) == 1,
            string.format("interval=%d updates, %d hits (weak %.2f bolt %.2f) %s", interval, #list, weak(player), bolt(player), describe(list))
    end)
    plan.act(function(player) player.Luck = -10 end)
    plan.act(function(_, ctx)
        ctx.t, ctx.recallFrom = 0, Game():GetFrameCount()
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        if ctx.t > 2 then rig.hold = nil end
        local st = state(player)
        -- Caught this update: the ring has just pushed; pin nothing more.
        if ctx.t > 2 and st ~= nil and st.phase == "hand" then return true end
        player.Velocity = Vector.Zero
        hold(player, ctx, { "path", "side" })
        return false
    end, 60, "called back and caught")
    plan.act(function(player, ctx)
        local npc = npcOf(ctx, "side")
        ctx.sideStart = npc and player.Position:Distance(npc.Position)
        ctx.caughtIn = Game():GetFrameCount() - ctx.recallFrom
    end)
    plan.wait(6)
    plan.check("on the way back the path enemy is hit, then struck and caught in the ring", function(player, ctx)
        local list = hitsOn("path", ctx.recallFrom)
        return #list == 3 and count(list, player.Damage) == 2 and count(list, bolt(player)) == 1,
            string.format("caught %d updates after the press, hits %s", ctx.caughtIn, describe(list))
    end)
    plan.check("the ring hurts an enemy beside the holder for the holder's damage and pushes it away", function(player, ctx)
        local npc = npcOf(ctx, "side")
        local list = hitsOn("side", ctx.recallFrom)
        local now = npc and player.Position:Distance(npc.Position) or 0
        return #list == 1 and count(list, player.Damage) == 1 and now > (ctx.sideStart or 0) + 5,
            string.format("hits %s, distance %.1f -> %.1f", describe(list), ctx.sideStart or -1, now)
    end)
    plan.check("the field enemy is not hurt after the recall", function(_, ctx)
        local list = hitsOn("field", ctx.recallFrom + 1)
        return #list == 0, describe(list)
    end)
end)

-- Measure changes on one real planted hammer, independently of throw damage.
local function fieldSetup(plan, id)
    setup(plan, id)
    plan.require("dry room with no field modifiers", function(player)
        return not Game():GetRoom():HasWater() and not player:HasCollectible(CollectibleType.COLLECTIBLE_9_VOLT)
            and not player:HasCollectible(CollectibleType.COLLECTIBLE_LUMP_OF_COAL)
            and not player:HasCollectible(CollectibleType.COLLECTIBLE_STRANGE_ATTRACTOR), "isolated damage window"
    end)
    plan.act(function(player, ctx) ctx.origin = Vector(player.Position.X, player.Position.Y) end)
    plan.act(function(_, ctx) ctx.t, rig.hold = 0, RIGHT end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 90 then rig.hold = nil end
        local st = state(player)
        return ctx.t > 90 and st and st.phase == "planted"
    end, 170, "hammer planted")
    plan.act(function(player, ctx)
        enemy(player, ctx, "field", Vector(0, -100))
    end)
    ready(plan, { "field" })
end

-- Native Continuum consumes 100 extra units beyond each wall. At full
-- charge from 80 units in, 158 units should remain inside the other edge.
S.add("MJOLNIR", "continuum", { core = true }, function(plan, id)
    setup(plan, id)
    local names = { "exit", "middle" }
    plan.act(function(player, ctx)
        give(player, CollectibleType.COLLECTIBLE_CONTINUUM, 1)
        place(player)
        player.Luck = -10
        local room = Game():GetRoom()
        ctx.left, ctx.right = room:GetTopLeftPos().X, room:GetBottomRightPos().X
        enemy(player, ctx, "exit", Vector(ctx.right - 60 - player.Position.X, 0))
        enemy(player, ctx, "middle", Vector(130, 0))
    end)
    ready(plan, names)
    plan.require("an unobstructed throw across the left wall", function(player, ctx)
        local distance = player.Position.X - ctx.left
        return math.abs(distance - 80) < 2 and ctx.right - ctx.left >= 510
            and npcOf(ctx, "exit").Position.X > npcOf(ctx, "middle").Position.X + 200, "start offset " .. distance
    end)
    plan.act(function(player, ctx)
        ctx.hp, ctx.control = npcOf(ctx, "exit").HitPoints, npcOf(ctx, "middle").HitPoints
        ctx.t, ctx.from, rig.hold = 0, Game():GetFrameCount(), LEFT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        hold(player, ctx, names)
        player.Velocity = Vector.Zero
        if ctx.t == 84 then rig.hold = nil end
        local st = state(player)
        local h = hammersOf(st, "out")[1]
        local k = h and h.knife and h.knife.Ref
        if k and k:Exists() then
            local x = k.Position.X
            if ctx.last and ctx.last < ctx.left + 30 and x > ctx.right - 30 then ctx.crossed = true end
            if x < ctx.left - 1 or x > ctx.right + 1 then ctx.outside = true end
            ctx.last = x
        end
        return plantedSpot(st) ~= nil
    end, 145, "wrap and plant")
    plan.check("the club spends only its remaining range on the other side", function(player, ctx)
        local spot = plantedSpot(state(player))
        local travel = player.Position.X - ctx.left + ctx.right - spot.X
        return ctx.crossed == true and not ctx.outside and math.abs(travel - 238) < 6,
            ("landing %.1f travel %.1f crossed=%s outside=%s"):format(spot.X, travel, tostring(ctx.crossed), tostring(ctx.outside))
    end)
    plan.check("the actual club marks and strikes the exit enemy without hitting the middle", function(player, ctx)
        local hits = hitsOn("exit", ctx.from)
        local at, middle = npcOf(ctx, "exit"), npcOf(ctx, "middle")
        return at ~= nil and middle ~= nil and at.HitPoints < ctx.hp and middle.HitPoints == ctx.control
            and count(hits, player.Damage) == 1 and count(hits, bolt(player)) == 1 and #hitsOn("middle", ctx.from) == 0,
            "exit " .. describe(hits) .. " middle " .. describe(hitsOn("middle", ctx.from))
    end)
    plan.act(function() rig.hold = RIGHT end)
    plan.wait(2)
    plan.act(function() rig.hold = nil end)
    plan.waitUntil(function(player) return state(player).phase == "hand" end, 50, "ordinary recall")
    plan.check("the recall travels straight home", function()
        return #hitsOn("middle") > 0, describe(hitsOn("middle"))
    end)
end, { "continuum" })

S.add("MJOLNIR", "lost_contact", { core = true }, function(plan, id)
    fieldSetup(plan, id)
    local item = CollectibleType.COLLECTIBLE_LOST_CONTACT
    local function alive(ptr)
        local e = ptr and ptr.Ref
        return e ~= nil and e:Exists() and not e:IsDead()
    end
    local function shots(player, ctx)
        local at, radius = plantedSpot(state(player)), fieldOf(player)
        local function shot(dx, dy, friendly)
            local e = Isaac.Spawn(EntityType.ENTITY_PROJECTILE, 0, 0, at + Vector(dx, dy),
                Vector.Zero, npcOf(ctx, "field")):ToProjectile()
            -- Projectile gravity adds 0.1 to FallingAccel every update.
            e.FallingSpeed, e.FallingAccel, e.Height = 0, -0.1, -20
            if friendly then e:AddProjectileFlags(ProjectileFlags.CANT_HIT_PLAYER) end
            return EntityPtr(e)
        end
        ctx.shots = { shot(0, 20), shot(0, -35), shot(0, radius + 35), shot(-25, 0, true) }
        ctx.gravity = shot(-20, radius + 35)
        ctx.gravity.Ref:ToProjectile().FallingAccel = 0
    end
    local function mask(ctx)
        local out = {}
        for i, ptr in ipairs(ctx.shots) do out[i] = alive(ptr) and "1" or "0" end
        return table.concat(out)
    end
    plan.act(function(player, ctx)
        player.Luck = -10
        local npc = npcOf(ctx, "field")
        ctx.pos = plantedSpot(state(player)) + Vector(25, 0)
        ctx.enemies.field.offset = ctx.pos - player.Position
        ctx.hp = npc.HitPoints
        shots(player, ctx)
        ctx.from = Game():GetFrameCount()
    end)
    plan.waitUntil(function(player, ctx)
        hold(player, ctx, { "field" })
        return #hitsOn("field", ctx.from) > 0
    end, 12, "unshielded hit")
    plan.require("two hostile shots, an outside shot and a reflected shot survive without Lost Contact", function(_, ctx)
        ctx.first = hitsOn("field", ctx.from)[1].frame
        return mask(ctx) == "1111" and npcOf(ctx, "field").HitPoints < ctx.hp, mask(ctx)
    end)
    plan.act(function(player) give(player, item, 1) end)
    plan.waitUntil(function(player, ctx)
        hold(player, ctx, { "field" })
        player.Luck = -10
        return Game():GetFrameCount() >= ctx.first + 26
    end, 35, "between hits")
    plan.note("shot lifetime control", function(_, ctx)
        local shot = ctx.shots[1].Ref
        return ("normal gravity alive=%s suspended height=%s"):format(tostring(alive(ctx.gravity)),
            tostring(shot and shot:ToProjectile().Height))
    end)
    plan.require("control shots remain in the air between hits", function(_, ctx)
        return alive(ctx.shots[3]) and alive(ctx.shots[4]), mask(ctx)
    end)
    plan.check("no continuous projectile erasure", function(_, ctx) return mask(ctx) == "1111", mask(ctx) end)
    plan.wait(7)
    plan.check("all and only hostile shots inside the damaging field disappear", function(_, ctx)
        local hits = hitsOn("field", ctx.from)
        return mask(ctx) == "0011" and #hits == 2 and hits[2].frame - ctx.first == 30,
            mask(ctx) .. " " .. describe(hits)
    end)
    plan.act(function(player, ctx)
        player:RemoveCollectible(item)
        shots(player, ctx)
    end)
    plan.waitUntil(function(player, ctx)
        hold(player, ctx, { "field" })
        return Game():GetFrameCount() >= ctx.first + 63
    end, 40, "field hit after item loss")
    plan.check("removing Lost Contact keeps the field but ends its shield", function(_, ctx)
        local hits = hitsOn("field", ctx.from)
        return mask(ctx) == "1111" and #hits == 3, mask(ctx) .. " " .. describe(hits)
    end)
end, { "lost_contact" })

S.add("MJOLNIR", "coal", { core = true }, function(plan, id)
    fieldSetup(plan, id)
    local battery, coal = CollectibleType.COLLECTIBLE_9_VOLT, CollectibleType.COLLECTIBLE_LUMP_OF_COAL
    plan.act(function(player, ctx)
        local npc = npcOf(ctx, "field")
        ctx.distance = ctx.origin:Distance(plantedSpot(state(player)))
        ctx.hp, ctx.from, ctx.freezes = npc.HitPoints, Game():GetFrameCount(), {}
        ctx.spot = plantedSpot(state(player)) + Vector(0, 24)
        player.Luck = 20
        npc.Position, npc.Velocity = ctx.spot, Vector.Zero
    end)
    plan.waitUntil(function(player, ctx)
        local npc = npcOf(ctx, "field")
        if not npc then return false, "field target missing" end
        npc.Position, npc.Velocity = ctx.spot, Vector.Zero
        local first = rig.hits[1]
        if not first then return false, "no field hit" end
        local age = Game():GetFrameCount() - first.frame
        if age == 5 then
            player:AddCollectible(battery, 0, false)
            ctx.battery = player:HasCollectible(battery)
        elseif age == 35 then
            player:AddCollectible(coal, 0, false)
            player.Position = player.Position + Vector(50, 0)
            ctx.gained = player:HasCollectible(coal)
        elseif age == 95 then
            player:RemoveCollectible(coal)
            player:RemoveCollectible(battery)
            ctx.lost = not player:HasCollectible(coal) and not player:HasCollectible(battery)
        end
        player.Luck = 20
        if age % 15 == 7 then
            ctx.freezes[#ctx.freezes + 1] = npc:HasEntityFlags(EntityFlag.FLAG_FREEZE) and "1" or "0"
        end
        return age >= 127
    end, 150, "observe the same field without, with and after Coal")
    plan.check("Coal adds 0.6 per tile only to the current, 9 Volt leaves one hit per second", function(player, ctx)
        local hits = hitsOn("field", ctx.from)
        local bonus = ctx.distance * 0.6 / 40
        local ok = ctx.battery and ctx.gained and ctx.lost and #hits == 10 and bonus > 0
        local ticks = {}
        for i, hit in ipairs(hits) do
            local time = hit.frame - hits[1].frame
            local added = (time == 60 or time == 90) and bonus or 0
            local expected = i % 2 == 1 and player.Damage * 0.5 + added or player.Damage * 3
            ok = ok and time == (i - 1) // 2 * 30 and hit.ignoresArmor and H.near(hit.amount, expected)
            ticks[i] = string.format("%d@%.2f", time, hit.amount)
        end
        local loss = ctx.hp - npcOf(ctx, "field").HitPoints
        local wanted = player.Damage * 3.5 * 5 + bonus * 2
        return ok and H.near(loss, wanted), string.format("distance %.2f, HP lost %.2f expected %.2f, hits %s",
            ctx.distance, loss, wanted, table.concat(ticks, " "))
    end)
    plan.check("paralysis remains half a second per second", function(_, ctx)
        local samples = table.concat(ctx.freezes)
        return samples == "101010101", "freeze flag every half second from update 7: " .. samples
    end)
end, { "lump_of_coal" })

S.add("MJOLNIR", "attractor", { core = true }, function(plan, id)
    fieldSetup(plan, id)
    local magnet = CollectibleType.COLLECTIBLE_STRANGE_ATTRACTOR
    plan.act(function(player, ctx)
        local npc = npcOf(ctx, "field")
        ctx.center = plantedSpot(state(player))
        ctx.edge = player.TearRange * 0.15 / 0.65 + npc.Size
        ctx.outside = ctx.center + Vector(ctx.edge + 20, 0)
        ctx.hp, ctx.age = npc.HitPoints, 0
        rig.drift = EntityPtr(npc)
        player.Luck = -10
        npc.Position, npc.Velocity = ctx.outside, Vector.Zero
    end)
    plan.waitUntil(function(player, ctx)
        local npc = npcOf(ctx, "field")
        if not npc then return false, "missing target" end
        ctx.age = ctx.age + 1
        if ctx.age == 5 then
            ctx.control = ctx.center:Distance(npc.Position)
            player:AddCollectible(magnet, 0, false)
            npc.Position, npc.Velocity = ctx.outside, Vector.Zero
        end
        player.Luck = -10
        return #rig.hits > 0
    end, 40, "an enemy outside the damage radius is drawn inside")
    plan.wait(2)
    plan.check("pulled into the field before taking the first hit", function(player, ctx)
        local npc = npcOf(ctx, "field")
        local hits = hitsOn("field")
        local now, loss = ctx.center:Distance(npc.Position), ctx.hp - npc.HitPoints
        return ctx.control and math.abs(ctx.control - ctx.edge - 20) < 0.1 and ctx.age > 5 and now <= ctx.edge + 0.1
            and #hits == 1 and H.near(loss, player.Damage / 2),
            string.format("edge %.1f distance %.1f -> %.1f, age %d, HP lost %.2f",
                ctx.edge, ctx.control or -1, now, ctx.age, loss)
    end)
    plan.act(function(player) player:RemoveCollectible(magnet) end)
    plan.wait(17)
    plan.act(function(_, ctx)
        local npc = npcOf(ctx, "field")
        npc.Position, npc.Velocity = ctx.outside, Vector.Zero
        ctx.since = Game():GetFrameCount()
    end)
    plan.wait(8)
    plan.check("after removal the outside enemy stays out", function(player, ctx)
        local npc = npcOf(ctx, "field")
        local now = ctx.center:Distance(npc.Position)
        return not player:HasCollectible(magnet) and math.abs(now - ctx.edge - 20) < 0.1 and #hitsOn("field", ctx.since) == 0,
            string.format("edge %.1f, distance %.1f", ctx.edge, now)
    end)
end, { "strange_attractor" })

-- With 파동 (user: "박힌 망치에 wave 지속적으로 발사되게해주고 초당 내 데미지 절반으로
-- 마비해줘. 마비 시간은 0.5초로 하고 기본 wave 발사되는것들은 tech 먹은 파동 기준으로해줘",
-- "마비 interval처럼 1초마다"). The enemy stands outside the field, so only the
-- rings reach it.
S.add("MJOLNIR", "wave", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx)
        player.Luck = -10
        local own = ConchBlessing.ItemData.WAVE
        ctx.waveItem = own and own.id
        if ctx.waveItem and ctx.waveItem > 0 then give(player, ctx.waveItem, 1) end
        place(player)
    end)
    plan.wait(8)
    plan.check("Wave is held", function(player, ctx)
        local probe = ConchBlessing.wave and ConchBlessing.wave._test
        return ctx.waveItem ~= nil and player:GetCollectibleNum(ctx.waveItem) > 0 and probe ~= nil
            and type(probe.evidence) == "function", "wave item " .. tostring(ctx.waveItem)
    end)
    plan.act(function(_, ctx) ctx.t = 0; rig.hold = RIGHT end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 90 then rig.hold = nil end
        local st = state(player)
        return ctx.t > 90 and st ~= nil and st.phase == "planted"
    end, 170, "charged, thrown and planted")
    plan.act(function(player, ctx)
        local st = state(player)
        ctx.spot = plantedSpot(st)
        ctx.offset = Vector(0, -(fieldOf(player) + 60))
        local npc = enemy(player, ctx, "far", Vector(0, 0))
        npc.Position = plantedSpot(st) + ctx.offset
    end)
    plan.waitUntil(function(player, ctx)
        player.Velocity = Vector.Zero
        local npc = npcOf(ctx, "far")
        if npc then npc.Position, npc.Velocity = ctx.spot + ctx.offset, Vector.Zero end
        return H.targetReady(npc)
    end, 30, "the enemy outside the field is ready")
    plan.act(function(_, ctx)
        local probe = ConchBlessing.wave._test
        ctx.t, ctx.from, ctx.fired, ctx.rings, ctx.frozen = 0, Game():GetFrameCount(), probe.evidence().fired, {}, {}
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        local fired = ConchBlessing.wave._test.evidence().fired
        if fired > ctx.fired and ctx.t <= 100 then ctx.rings[#ctx.rings + 1] = Game():GetFrameCount() end
        ctx.fired = fired
        local npc = npcOf(ctx, "far")
        if npc then
            npc.Position, npc.Velocity = ctx.spot + ctx.offset, Vector.Zero
            if ctx.t <= 100 then ctx.frozen[#ctx.frozen + 1] = npc:HasEntityFlags(EntityFlag.FLAG_FREEZE) and 1 or 0 end
        end
        -- A ring reaches the enemy about 13 updates after it goes off: the last
        -- ring of the 100 updates is given 20 to arrive.
        local last = ctx.rings[#ctx.rings]
        return ctx.t >= 100 and (not last or Game():GetFrameCount() >= last + 20)
    end, 125, "100 updates planted")
    plan.check("the planted hammer sends one ring wave every 30 updates", function(player, ctx)
        local st = state(player)
        local gaps, ok = {}, #ctx.rings >= 3
        for i = 2, #ctx.rings do
            gaps[#gaps + 1] = ctx.rings[i] - ctx.rings[i - 1]
            if gaps[#gaps] ~= 30 then ok = false end
        end
        return ok and st ~= nil and st.phase == "planted",
            string.format("%d rings, gaps %s, phase %s", #ctx.rings, table.concat(gaps, ","), tostring(st and st.phase))
    end)
    plan.check("each ring strikes the enemy outside the field once for half the holder's damage, Technology's (no falloff)",
        function(player, ctx)
        local npc = npcOf(ctx, "far")
        -- Only the hits of rings that went off in the window: one fired just
        -- before it lands inside it.
        local list = {}
        local first, last = ctx.rings[1] or math.huge, (ctx.rings[#ctx.rings] or -math.huge) + 20
        for _, hit in ipairs(hitsOn("far", ctx.from)) do
            if hit.frame > first and hit.frame <= last then list[#list + 1] = hit end
        end
        local half = 0.5 * player.Damage
        local hash, shares = npc and GetPtrHash(npc), {}
        for _, r in ipairs(ConchBlessing.wave._test.evidence().last) do
            if r.target == hash and r.frame > first and r.frame <= last then shares[#shares + 1] = string.format("%.2f", r.share) end
        end
        local flat = #shares > 0
        for _, s in ipairs(shares) do if s ~= "1.00" then flat = false end end
        local frames, ringFrames = {}, {}
        for _, hit in ipairs(list) do frames[#frames + 1] = hit.frame - ctx.from end
        for _, f in ipairs(ctx.rings) do ringFrames[#ringFrames + 1] = f - ctx.from end
        return #list == #ctx.rings and count(list, half) == #list and flat,
            string.format("Damage %.2f, %d rings (at %s), hits %s (at %s), shares %s, %.0f from the hammer", player.Damage, #ctx.rings,
                table.concat(ringFrames, ","), describe(list), table.concat(frames, ","), table.concat(shares, ","), ctx.offset:Length())
    end)
    plan.check("each ring freezes the enemy for about 0.5 s, and it moves again before the next", function(_, ctx)
        local runs, run = {}, 0
        for i = 1, #ctx.frozen do
            if ctx.frozen[i] == 1 then run = run + 1
            elseif run > 0 then runs[#runs + 1] = run; run = 0 end
        end
        if run > 0 then runs[#runs + 1] = run .. "+" end
        local ok = #runs >= 2
        for i = 1, #runs do
            local n = tonumber(runs[i])
            if n and (n < 13 or n > 17) then ok = false end
        end
        return ok, "frozen runs (updates) " .. table.concat(runs, ",")
    end)
    -- User: "파동으로 번개 trigger 되게해주라. 확률적으로": at luck 50 every wave
    -- strike rolls lightning (20% + 4% a point), struck for 3x the next update.
    plan.act(function(player, ctx) player.Luck = 50; ctx.t, ctx.from = 0, Game():GetFrameCount() end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        local npc = npcOf(ctx, "far")
        if npc then npc.Position, npc.Velocity = ctx.spot + ctx.offset, Vector.Zero end
        return ctx.t >= 50
    end, 51, "50 updates planted at luck 50")
    plan.check("luck 50: each ring's strike brings a bolt of 3x the holder's damage", function(player, ctx)
        local list = hitsOn("far", ctx.from)
        local rings, bolts = count(list, 0.5 * player.Damage), 0
        for _, hit in ipairs(list) do
            if hit.source:sub(1, 2) == "1." and hit.extra == "none"
                and math.abs(hit.amount - bolt(player)) <= 0.02 * player.Damage then bolts = bolts + 1 end
        end
        return rings >= 1 and bolts == rings, string.format("Damage %.2f, hits %s", player.Damage, describe(list))
    end)
    plan.act(function(player, ctx)
        player.Luck = 0
        if ctx.waveItem and ctx.waveItem > 0 then player:RemoveCollectible(ctx.waveItem) end
    end)
end, { "wave" })

-- With Wave and Brimstone the ball goes, nothing takes its place, and Mjolnir's
-- waves are Brimstone's (user: "웨이브 + 묠니르 + 혈사 하면 웨이브에서 나오는게
-- 혈사웨이브로 되게 못하나? 기존 혈사구체 나가는거 없애고?", "애초에 왜 던짐? 포가튼
-- 공격방식 그대로 사용하는대신 이미지만 바꾸기로한거아님? 그러면 다른게없어야지").
local ballsMade, fired = 0, {}
if ModCallbacks.MC_POST_EFFECT_INIT then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_EFFECT_INIT, function() ballsMade = ballsMade + 1 end, 113)
end
if ModCallbacks.MC_POST_TRIGGER_WEAPON_FIRED then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_TRIGGER_WEAPON_FIRED, function(_, _, amount, owner, weapon)
        fired[#fired + 1] = string.format("type %s amount %s charge %s", tostring(weapon and weapon:GetWeaponType()), tostring(amount),
            tostring(weapon and weapon:GetCharge()))
    end)
end
-- When the engine fires Mom's Knives off a thrown club with Brimstone, by
-- update: the club's velocity and distance after the engine's update, and
-- each knife's frame. Probe only (`cb test mjolnir turnknife`).
local turnLog
if ModCallbacks.MC_POST_KNIFE_UPDATE then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_KNIFE_UPDATE, function(_, knife)
        if turnLog and knife:GetData().cbMjolnirHammer and #turnLog < 60 then
            turnLog[#turnLog + 1] = string.format("%d:v%.2f d%.1f%s", Game():GetFrameCount(), knife:GetKnifeVelocity(),
                knife:GetKnifeDistance(), knife:IsFlying() and "" or " idle")
        end
    end)
end
if ModCallbacks.MC_POST_KNIFE_INIT then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_KNIFE_INIT, function(_, knife)
        if turnLog and knife.SubType == (KnifeSubType and KnifeSubType.PROJECTILE or 1) and #turnLog < 60 then
            turnLog[#turnLog + 1] = string.format("%d:KNIFE", Game():GetFrameCount())
        end
    end)
end
S.add("MJOLNIR", "turnknife", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player)
        player:AddCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE, 0, false)
        place(player)
    end)
    plan.wait(8)
    plan.act(function(_, ctx) ctx.t = 0; turnLog = {}; rig.hold = RIGHT end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 90 then rig.hold = nil end
        return ctx.t >= 140
    end, 141, "charged and let go")
    plan.note("club by update", function() local s = table.concat(turnLog or {}, " "); turnLog = nil; return s:sub(1, 1500) end)
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE) end)
end)

S.add("MJOLNIR", "brimwave", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx)
        player.Luck = -10
        local own = ConchBlessing.ItemData.WAVE
        ctx.waveItem = own and own.id
        if ctx.waveItem and ctx.waveItem > 0 then give(player, ctx.waveItem, 1) end
        player:AddCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE, 0, false)
        place(player)
    end)
    plan.wait(8)
    plan.check("Wave and Brimstone are held", function(player, ctx)
        return ctx.waveItem ~= nil and player:GetCollectibleNum(ctx.waveItem) > 0
            and player:HasCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE), "wave item " .. tostring(ctx.waveItem)
    end)
    -- User: "차징하면 무조건 망치가 박히고 거기서 wave가 나오게".
    plan.act(function(_, ctx)
        ctx.t, ctx.alive, ctx.flew, ctx.phases, ctx.made, ctx.ringStyles, ctx.seen = 0, 0, 0, {}, ballsMade, {}, {}
        ctx.knives0, ctx.knifeAt = knivesMade, {}
        for _, w in ipairs(ConchBlessing.wave.waves()) do ctx.seen[w] = true end
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 90 then rig.hold = nil end
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, 113)) do
            if e:Exists() then ctx.alive = ctx.alive + 1 end
        end
        local main = clubs(player)
        if main[1] and main[1]:IsFlying() then ctx.flew = ctx.flew + 1 end
        local st = state(player)
        local phase = st and st.phase or "?"
        if ctx.phases[#ctx.phases] ~= phase then ctx.phases[#ctx.phases + 1] = phase end
        -- Mom's Knives the engine fires (see `knivesMade`), by the phase they came in
        local made = knivesMade - ctx.knives0
        if made > 0 then
            ctx.knifeAt[phase] = (ctx.knifeAt[phase] or 0) + made
            ctx.knives0 = knivesMade
        end
        for _, w in ipairs(ConchBlessing.wave.waves()) do
            if not ctx.seen[w] then
                ctx.seen[w] = true
                if phase == "planted" then ctx.ringStyles[#ctx.ringStyles + 1] = tostring(w.style) end
            end
        end
        if phase == "planted" and not ctx.pressAt then ctx.pressAt = ctx.t + 70 end
        if ctx.pressAt and ctx.t == ctx.pressAt then rig.hold = RIGHT elseif ctx.pressAt and ctx.t == ctx.pressAt + 3 then rig.hold = nil end
        return (ctx.pressAt and ctx.t > ctx.pressAt + 5 and phase == "hand") or ctx.t >= 260
    end, 261, "charged, let go, called back")
    plan.check("the charge throws the hammer: it plants and comes back, no Brimstone ball, no Mom's Knife, the bone in hand", function(_, ctx)
        local path = table.concat(ctx.phases, ">")
        local knives, parts = 0, {}
        for phase, n in pairs(ctx.knifeAt) do knives = knives + n; parts[#parts + 1] = phase .. " " .. n end
        return ballsMade == ctx.made and ctx.alive == 0 and ctx.flew == 0 and knives == 0 and path == "hand>out>planted>back>hand",
            string.format("balls made %d, alive in updates %d, bone flying %d updates, knives fired %d (%s), phases %s",
                ballsMade - ctx.made, ctx.alive, ctx.flew, knives, table.concat(parts, ", "), path)
    end)
    plan.check("the planted hammer's rings are Brimstone's waves", function(_, ctx)
        local all = #ctx.ringStyles >= 2
        for _, style in ipairs(ctx.ringStyles) do if style ~= "sonic+brimstone" then all = false end end
        return all, "rings while planted: " .. table.concat(ctx.ringStyles, ",")
    end)
    plan.act(function(player, ctx)
        place(player)
        local npc = enemy(player, ctx, "front", Vector(0, 0))
        ctx.front = player.Position + Vector(150, 0)
        npc.Position = ctx.front
    end)
    plan.waitUntil(function(player, ctx)
        player.Velocity = Vector.Zero
        local npc = npcOf(ctx, "front")
        if npc then npc.Position, npc.Velocity = ctx.front, Vector.Zero end
        return H.targetReady(npc)
    end, 30, "the enemy in front is ready")
    plan.act(function(_, ctx) ctx.t, ctx.from, ctx.styles, ctx.hitboxes = 0, Game():GetFrameCount(), {}, 0; fired = {}; rig.hold = RIGHT end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 3 then rig.hold = nil end
        ctx.hitboxes = ctx.hitboxes + #Isaac.FindByType(EntityType.ENTITY_KNIFE, -1, 4)
        local npc = npcOf(ctx, "front")
        if npc then npc.Position, npc.Velocity = ctx.front, Vector.Zero end
        for _, w in ipairs(ConchBlessing.wave.waves()) do
            local owner = w.owner and w.owner.Ref
            if owner and GetPtrHash(owner) == GetPtrHash(player) and w.style then ctx.styles[w.style] = true end
        end
        return ctx.t >= 40
    end, 41, "a swing")
    plan.check("the swing's wave is Brimstone's, without Technology's", function(_, ctx)
        local list = {}
        for style in pairs(ctx.styles) do list[#list + 1] = style end
        table.sort(list)
        return #list == 1 and list[1] == "sonic+brimstone", string.format("styles %s; weapon fired %s, hitbox updates %d",
            table.concat(list, ","), table.concat(fired, ","), ctx.hitboxes)
    end)
    plan.check("Brimstone's wave strikes the enemy in front again and again", function(_, ctx)
        local list = hitsOn("front", ctx.from)
        return #list >= 2, string.format("%d hits: %s", #list, describe(list))
    end)
    plan.act(function(player, ctx)
        if ctx.waveItem and ctx.waveItem > 0 then player:RemoveCollectible(ctx.waveItem) end
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE)
    end)
end)

-- The Brimstone ball the charged hammer makes, Ludovico's tear and Monstro's
-- Lung's tears are electric orbs (user: "혈사구체 ... 전기구체로 보이게 색깔이랑
-- 지직거리는 이펙트", "루도비코 ... 전기구체로 보이게", "눈물만 전기로 꾸밈").
local function orbState(entity)
    local orbs = ConchBlessing.mjolnir._test.orbs()
    local data = entity:GetData()
    local sprite = entity:GetSprite()
    local file = type(sprite.GetFilename) == "function" and sprite:GetFilename() or "?"
    local layer = type(sprite.GetLayer) == "function" and sprite:GetLayer(0)
    local sheet = layer and layer:GetSpritesheetPath() or "?"
    local listed = orbs[GetPtrHash(entity)] ~= nil
    local dressed
    local green
    if entity.Type == EntityType.ENTITY_EFFECT then
        -- the white animation keeps the vanilla sheet, so its first frame's tint
        -- tells it apart (a missing anm2, "Could not open" until a full restart,
        -- leaves the vanilla red one)
        local ok, g = pcall(function()
            return sprite:GetCurrentAnimationData():GetLayer(0):GetFrame(0):GetColor().G
        end)
        green = ok and g or nil
        local c = entity.Color
        local colorize = type(c.GetColorize) == "function" and c:GetColorize() or nil
        dressed = data.cbMjolnirOrb == "ball" and file:lower():find("conch_mjolnir_ball_white", 1, true) ~= nil
            and (green or 0) > 0.5 and colorize ~= nil and (colorize.A or colorize[4] or 0) > 0.5
    elseif data.cbMjolnirOrb == "sheet" then
        dressed = sheet:lower():find("conch_mjolnir_orb_tears", 1, true) ~= nil
    else
        local c = entity.Color
        local colorize = type(c.GetColorize) == "function" and c:GetColorize() or nil
        dressed = colorize ~= nil and (colorize.B or colorize[3] or 0) > 4
    end
    local function colorText(c)
        if not c then return "nil" end
        local z = type(c.GetColorize) == "function" and c:GetColorize() or nil
        local t = type(c.GetTint) == "function" and c:GetTint() or nil
        local o = type(c.GetOffset) == "function" and c:GetOffset() or nil
        return string.format("tint %s offset %s colorize %s",
            t and string.format("%.2f,%.2f,%.2f,%.2f", t.R or t[1] or 0, t.G or t[2] or 0, t.B or t[3] or 0, t.A or t[4] or 0) or string.format("%.2f,%.2f,%.2f", c.R or -1, c.G or -1, c.B or -1),
            o and string.format("%.2f,%.2f,%.2f", o.R or o[1] or 0, o.G or o[2] or 0, o.B or o[3] or 0) or string.format("%.2f,%.2f,%.2f", c.RO or -1, c.GO or -1, c.BO or -1),
            z and string.format("%.2f,%.2f,%.2f,%.2f", z.R or z[1] or 0, z.G or z[2] or 0, z.B or z[3] or 0, z.A or z[4] or 0) or "nil")
    end
    return listed and dressed, string.format("variant %d %s, %s (%s), anim %s, frame green %s; entity %s",
        entity.Variant, tostring(data.cbMjolnirOrb), file:match("[^/]+$") or file, sheet:match("[^/]+$") or sheet,
        sprite:GetAnimation(), tostring(green), colorText(entity.Color))
end
S.add("MJOLNIR", "orbs", { core = true }, function(plan, id)
    setup(plan, id)
    -- A charge with Brimstone or Monstro's Lung throws the hammer now (see
    -- `chargethrow`), so no ball or burst is made to dress.
    plan.act(function(player)
        player:AddCollectible(CollectibleType.COLLECTIBLE_LUDOVICO_TECHNIQUE, 0, false)
    end)
    plan.wait(20)
    plan.check("Ludovico keeps its ordinary tear until Thor", function(player, ctx)
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do
            local tear = e:ToTear()
            if tear and tear:HasTearFlags(TearFlags.TEAR_LUDOVICO) and tear.SpawnerEntity
                and GetPtrHash(tear.SpawnerEntity) == GetPtrHash(player) then
                ctx.ball = EntityPtr(tear)
                return not tear:GetData().cbMjolnirOrb, tostring(tear:GetData().cbMjolnirOrb)
            end
        end
        return false, "no Ludovico tear"
    end)
    plan.act(function(player, ctx)
        give(player, ConchBlessing.ItemData.MEGINGJORD.id, 1)
        give(player, ConchBlessing.ItemData.JARNGREIPR.id, 1)
        place(player)
        enemy(player,ctx,"volt",Vector(280,0))
    end)
    ready(plan, {"volt"})
    plan.wait(12)
    plan.check("the same tear gains the orb with Thor", function(_,ctx)
        local t = ctx.ball and ctx.ball.Ref
        if not t then return false, "lost tear" end
        return orbState(t:ToTear())
    end)
    plan.act(function(player,ctx)
        ctx.start = Game():GetFrameCount()
        ctx.spot = player.Position + Vector(220,0)
        local t = Isaac.Spawn(EntityType.ENTITY_TEAR,TearVariant.BLUE,0,ctx.spot,Vector.Zero,player):ToTear()
        t.Height, t.FallingSpeed, t.FallingAcceleration = -25, 0, 0
        t.CollisionDamage = player.Damage
        ctx.shot = EntityPtr(t)
    end)
    plan.waitUntil(function(player,ctx)
        hold(player,ctx,{"volt"})
        return Game():GetFrameCount() >= ctx.start + 21
    end,25,"stationary tear without contact")
    plan.check("tear discharges at 75% every six updates without calling bolts", function(player,ctx)
        local hits = hitsOn("volt",ctx.start)
        local ok = #hits >= 3 and #hits <= 4
        for i,h in ipairs(hits) do
            ok = ok and h.arc and h.ignoresArmor and math.abs(h.amount-player.Damage*.75)<.01
                and (i == 1 or h.frame-hits[i-1].frame == 6)
        end
        return ok, ("damage %.2f "):format(player.Damage)..describe(hits)
    end)
    plan.act(function(player) player:RemoveCollectible(ConchBlessing.ItemData.JARNGREIPR.id) end)
    plan.wait(12)
    plan.check("breaking the set restores the original tear and stops discharges",function(_,ctx)
        local t = ctx.ball and ctx.ball.Ref
        return t~=nil and not t:GetData().cbMjolnirOrb and not t:GetData().cbMjolnirZap
            and #hitsOn("volt",Game():GetFrameCount()-7)==0,describe(hitsOn("volt"))
    end)
end, { "ludovico_technique" })

-- Epic Fetus: the charged hammer is lobbed along the rocket's arc, the rocket
-- hidden, hits nothing on the way and stays planted where the rocket explodes
-- (user: "곡사포로 망치던지게?", "폭발 후 그 자리에 박힘").
S.add("MJOLNIR", "epic", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_EPIC_FETUS, 0, false); player.Luck = -10 end)
    plan.wait(10)
    plan.act(function(player, ctx)
        place(player)
        enemy(player, ctx, "path", Vector(200, 0))
    end)
    ready(plan, { "path" })
    plan.act(function(player, ctx)
        ctx.t, ctx.phases, ctx.shown, ctx.clubShown, ctx.from = 0, {}, 0, 0, Game():GetFrameCount()
        ctx.lobStart, ctx.gone, ctx.boom = nil, nil, nil
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        hold(player, ctx, { "path" })
        if ctx.t == 40 then rig.hold = nil end
        local st = state(player)
        local phase = st and st.phase or "?"
        if ctx.phases[#ctx.phases] ~= phase then ctx.phases[#ctx.phases + 1] = phase end
        if phase == "lob" then
            ctx.lobStart = ctx.lobStart or ctx.t
            local rocket = st.lob and st.lob.Ref
            if rocket and rocket:Exists() and rocket.Visible then ctx.shown = ctx.shown + 1 end
            local k = clubs(player)[1]
            if k and k.Visible then ctx.clubShown = ctx.clubShown + 1 end
            ctx.lobFrom = ctx.lobFrom or Game():GetFrameCount()
        end
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.BOMB_EXPLOSION)) do
            ctx.boom = ctx.boom or Vector(e.Position.X, e.Position.Y)
        end
        if phase == "planted" and not ctx.plantedAt then
            ctx.plantedAt, ctx.spot, ctx.plantFrame = ctx.t, Vector(plantedSpot(st).X, plantedSpot(st).Y), Game():GetFrameCount()
            local crater = spotsOf(st)[1] and spotsOf(st)[1].crater and spotsOf(st)[1].crater.Ref
            ctx.crater = crater and crater:Exists() and EntityPtr(crater) or nil
        end
        if ctx.crater then
            local crater = ctx.crater.Ref
            ctx.craterLast = crater and crater:Exists() and ctx.t or ctx.craterLast
        end
        return ctx.plantedAt ~= nil and ctx.t >= ctx.plantedAt + 5 or ctx.t >= 120
    end, 121, "charged, let go, lobbed and landed")
    plan.check("let go, the hammer is lobbed (the rocket and the club out of sight all the way)", function(_, ctx)
        return ctx.lobStart ~= nil and ctx.lobStart >= 40 and ctx.lobStart <= 44 and ctx.shown == 0 and ctx.clubShown == 0,
            string.format("phases %s, lob from t%s, rocket shown %d, club shown %d", table.concat(ctx.phases, ">"),
                tostring(ctx.lobStart), ctx.shown, ctx.clubShown)
    end)
    plan.check("it hits nothing on the way", function(_, ctx)
        local club = 0
        for _, hit in ipairs(hitsOn("path", ctx.lobFrom or ctx.from)) do
            if hit.source:sub(1, 2) == "8." and hit.frame < (ctx.plantFrame or math.huge) then club = club + 1 end
        end
        return club == 0, string.format("club hits on the path %d %s", club, describe(hitsOn("path", ctx.from)))
    end)
    plan.check("planted where the rocket exploded, over a crater", function(_, ctx)
        if not ctx.spot or not ctx.boom then return false, "spot " .. tostring(ctx.spot) .. " boom " .. tostring(ctx.boom) end
        return ctx.spot:Distance(ctx.boom) <= 4 and ctx.crater ~= nil, string.format("spot %.0f,%.0f boom %.0f,%.0f (t%d), crater %s, last seen t%s",
            ctx.spot.X, ctx.spot.Y, ctx.boom.X, ctx.boom.Y, ctx.plantedAt, tostring(ctx.crater ~= nil), tostring(ctx.craterLast))
    end)
    plan.act(function(player, ctx)
        local npc = enemy(player, ctx, "landed", Vector(0, 0))
        npc.Position = ctx.spot + Vector(0, -20)
        ctx.landedStart = Vector(npc.Position.X, npc.Position.Y)
    end)
    plan.waitUntil(function(player)
        player.Velocity = Vector.Zero
        return true
    end, 2, "settle")
    plan.waitUntil(function(player, ctx) return H.targetReady(npcOf(ctx, "landed")) end, 30, "the enemy by the hammer is ready")
    plan.act(function(_, ctx) ctx.t, ctx.from, ctx.heldMoved, ctx.heldFor = 0, Game():GetFrameCount(), 0, 0 end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        watchHeld(player, ctx, "landed")
        return ctx.t >= 30
    end, 31, "a second planted")
    plan.check("the landed hammer's field holds its enemy and its weak lightning hits it once a second", function(player, ctx)
        local npc = npcOf(ctx, "landed")
        if not npc then return false, "enemy gone" end
        local list = hitsOn("landed", ctx.from)
        return ctx.heldMoved <= 2 and ctx.heldFor == 15 and #list == 1 and count(list, weak(player)) == 1,
            string.format("moved %.1f in %d paralysed updates, %d hits in 30 updates (weak %.2f) %s", ctx.heldMoved,
                ctx.heldFor, #list, weak(player), describe(list))
    end)
    plan.act(function(_, ctx) ctx.t = 0; rig.hold = RIGHT end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        if ctx.t > 2 then rig.hold = nil end
        player.Velocity = Vector.Zero
        local st = state(player)
        return ctx.t > 2 and st ~= nil and st.phase == "hand"
    end, 80, "called back and caught")
    plan.check("called back like a thrown hammer: caught, no crater left, the attack back", function(player)
        local craters = 0
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.BOMB_CRATER)) do
            if e:Exists() then craters = craters + 1 end
        end
        local k = clubs(player)[1]
        return craters == 0 and k ~= nil and not k:IsFlying() and k.Visible and player:CanShoot(),
            string.format("craters %d, club %s, can shoot %s", craters,
            k and string.format("flying %s visible %s", tostring(k:IsFlying()), tostring(k.Visible)) or "none", tostring(player:CanShoot()))
    end)
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_EPIC_FETUS) end)
end, { "epic_fetus" })

S.add("MJOLNIR", "copies", { core = true }, function(plan, id)
    setup(plan, id, 1)
    plan.act(function(player, ctx) enemy(player, ctx, "far", Vector(80, 0)) end)
    ready(plan, { "far" })
    plan.act(function(player) player.Luck = -10 end)
    swing(plan, "one copy, an enemy 80 away", { "far" }, 2, 12)
    plan.check("one copy: the swing does not reach 80", function(_, ctx)
        local list = hitsOn("far", ctx.from)
        return #list == 0, describe(list)
    end)
    plan.act(function(player) give(player, id, 5) end)
    plan.wait(6)
    plan.act(function(player) player.Luck = -10 end)
    swing(plan, "five copies, an enemy 80 away", { "far" }, 2, 12)
    plan.check("five copies: the hammer is twice the size and its swing reaches 80 for twice the damage", function(player, ctx)
        local list = hitsOn("far", ctx.from)
        local club = clubs(player)[1]
        return club ~= nil and math.abs(club.Scale - 2) < 0.001 and #list == 1 and count(list, 2 * player.Damage) == 1,
            string.format("Scale=%.3f Damage %.2f hits %s", club and club.Scale or -1, player.Damage, describe(list))
    end)
end)

-- Multishot adds hammers (user: "멀티샷 복구해도될듯? 묠니르 중첩은 그대로해주고"),
-- and every hammer thrown plants with its own field (user: "전부 박히고 각자
-- 장판인데 wave가 파동하는것도 전부 동일하게").
S.add("MJOLNIR", "multishot", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player)
        player:AddCollectible(CollectibleType.COLLECTIBLE_INNER_EYE, 0, false)
        player.Luck = -10
    end)
    plan.wait(10)
    plan.act(function(player, ctx)
        place(player)
        ctx.t, ctx.most = 0, 0
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        if ctx.t > 2 then rig.hold = nil end
        ctx.most = math.max(ctx.most, #clubs(player))
        return ctx.t >= 12
    end, 13, "a swing with The Inner Eye")
    plan.check("The Inner Eye swings three hammers", function(_, ctx)
        return ctx.most == 3, string.format("clubs %d", ctx.most)
    end)
    plan.wait(20)
    plan.act(function(_, ctx) ctx.t = 0; rig.hold = RIGHT end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 90 then rig.hold = nil end
        local st = state(player)
        return ctx.t > 90 and st ~= nil and st.phase == "planted"
    end, 170, "charged, thrown and planted")
    plan.wait(10)
    plan.check("all three hammers plant, the clubs out of sight (none left spinning)", function(player)
        local st = state(player)
        local spots = spotsOf(st)
        local shown, apart = 0, true
        for _, k in ipairs(clubs(player)) do if k.Visible then shown = shown + 1 end end
        for i = 2, #spots do if spots[i].spot:Distance(spots[1].spot) < 20 then apart = false end end
        local where = {}
        for _, s in ipairs(spots) do where[#where + 1] = string.format("%.0f,%.0f", s.spot.X, s.spot.Y) end
        return #spots == 3 and shown == 0 and apart,
            string.format("%d spots %s, %d clubs shown", #spots, table.concat(where, " "), shown)
    end)
    plan.act(function(player, ctx)
        local st = state(player)
        ctx.spot = spotsOf(st)[2].spot
        local npc = enemy(player, ctx, "extra", Vector(0, 0))
        npc.Position = ctx.spot + Vector(0, -20)
        ctx.extraStart = Vector(npc.Position.X, npc.Position.Y)
    end)
    plan.waitUntil(function(player, ctx)
        player.Velocity = Vector.Zero
        return H.targetReady(npcOf(ctx, "extra"))
    end, 30, "the enemy by an extra hammer is ready")
    plan.act(function(_, ctx) ctx.t, ctx.from, ctx.heldMoved, ctx.heldFor = 0, Game():GetFrameCount(), 0, 0 end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        watchHeld(player, ctx, "extra")
        return ctx.t >= 30
    end, 31, "a second planted")
    -- Each field strikes on its own, so an enemy inside two (the fields reach
    -- as far as the ring is drawn, wider than the spread) is struck by both.
    plan.check("an extra hammer's field holds its enemy and its weak lightning hits it once a second, once per field it is in", function(player, ctx)
        local npc = npcOf(ctx, "extra")
        if not npc then return false, "enemy gone" end
        local st = state(player)
        local fields = 0
        for _, planted in ipairs(spotsOf(st)) do
            if npc.Position:Distance(planted.spot) <= fieldOf(player) + npc.Size then fields = fields + 1 end
        end
        local list = hitsOn("extra", ctx.from)
        return ctx.heldMoved <= 2 and ctx.heldFor == 15 and fields >= 1 and #list == fields
            and count(list, weak(player)) == fields,
            string.format("moved %.1f in %d paralysed updates, in %d fields, %d hits in 30 updates (weak %.2f) %s", ctx.heldMoved,
                ctx.heldFor, fields, #list, weak(player), describe(list))
    end)
    plan.act(function(_, ctx) ctx.t = 0; rig.hold = RIGHT end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        if ctx.t > 2 then rig.hold = nil end
        player.Velocity = Vector.Zero
        local st = state(player)
        return ctx.t > 2 and st ~= nil and st.phase == "hand"
    end, 60, "called back and caught")
    plan.check("called back: every hammer home, no crater left", function(player)
        local craters = 0
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.BOMB_CRATER)) do
            if e:Exists() then craters = craters + 1 end
        end
        local flying = 0
        for _, k in ipairs(clubs(player)) do if k:IsFlying() then flying = flying + 1 end end
        return craters == 0 and flying == 0, string.format("craters %d, flying %d", craters, flying)
    end)
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_INNER_EYE) end)
end)

S.add("MJOLNIR", "weapons", { core = true }, function(plan, id)
    requireApi(plan)
    arm(plan)
    plan.act(function(player)
        player:AddCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE, 0, false)
        local wave = ConchBlessing.ItemData.WAVE and ConchBlessing.ItemData.WAVE.id
        if wave and wave > 0 then player:AddCollectible(wave, 0, false) end
        give(player, id, 1)
    end)
    plan.wait(10)
    plan.check("with Brimstone and Wave held, the attack is still the club", function(player)
        local bone = player:HasWeaponType(WeaponType.WEAPON_BONE)
        local brim = player:HasWeaponType(WeaponType.WEAPON_BRIMSTONE)
        local tears = player:HasWeaponType(WeaponType.WEAPON_TEARS)
        return bone and not brim and not tears, string.format("bone=%s brimstone=%s tears=%s", tostring(bone),
            tostring(brim), tostring(tears))
    end)
end)

-- A measurement, not a check (`cb test mjolnir probe`, run only when
-- named): for each weapon or tear item held with Mjolnir, one swing into an
-- enemy and one full throw called back; DIAG lines list what appeared (type.
-- variant.subtype x count, lasers with their colour) and the sounds played.
local PROBE_ITEMS = { "TECHNOLOGY", "TECH_X", "TECHNOLOGY_2", "TECHNOLOGY_ZERO", "BRIMSTONE", "MOMS_KNIFE",
    "DR_FETUS", "EPIC_FETUS", "LUDOVICO_TECHNIQUE", "MONSTROS_LUNG", "SPIRIT_SWORD", "C_SECTION", "IPECAC",
    "HAEMOLACRIA", "CHOCOLATE_MILK", "JACOBS_LADDER", "HOLY_LIGHT", "TINY_PLANET" }
local probe = { seen = nil, spawned = nil, sounds = nil }
if ModCallbacks.MC_PRE_SFX_PLAY then
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_SFX_PLAY, function(_, id, volume, _, _, pitch)
        if probe.sounds then probe.sounds[#probe.sounds + 1] = string.format("%d@%.2f/%.2f", id, volume, pitch) end
    end)
end
local function scan()
    if not probe.seen then return end
    for _, e in ipairs(Isaac.GetRoomEntities()) do
        local hash = GetPtrHash(e)
        if not probe.seen[hash] then
            probe.seen[hash] = true
            local key = e.Type .. "." .. e.Variant .. "." .. e.SubType
            if e.Type == EntityType.ENTITY_LASER then
                local c = e:GetColor()
                key = string.format("%s(color %.2f %.2f %.2f +%.2f %.2f %.2f)", key, c.R, c.G, c.B, c.RO, c.GO, c.BO)
            end
            probe.spawned[key] = (probe.spawned[key] or 0) + 1
        end
    end
end
local function summary()
    local keys = {}
    for key, n in pairs(probe.spawned or {}) do keys[#keys + 1] = key .. "x" .. n end
    table.sort(keys)
    return "spawned [" .. table.concat(keys, " ") .. "] sounds [" .. table.concat(probe.sounds or {}, " ") .. "]"
end
S.add("MJOLNIR", "probe", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx) enemy(player, ctx, "near", Vector(36, 0)) end)
    ready(plan, { "near" })
    local function begin()
        probe.seen, probe.spawned, probe.sounds = {}, {}, {}
        for _, e in ipairs(Isaac.GetRoomEntities()) do probe.seen[GetPtrHash(e)] = true end
    end
    for index = 0, #PROBE_ITEMS do
        local name = PROBE_ITEMS[index] or "NOTHING"
        plan.act(function(player, ctx)
            if ctx.held then player:RemoveCollectible(ctx.held) end
            ctx.held = nil
            local item = index > 0 and CollectibleType["COLLECTIBLE_" .. name]
            if item and item > 0 then player:AddCollectible(item, 0, false); ctx.held = item end
            player.Luck = -10
            place(player)
        end)
        plan.wait(8)
        plan.act(function(player, ctx) begin(); ctx.t = 0; place(player); rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            scan()
            if ctx.t > 2 then rig.hold = nil end
            player.Velocity = Vector.Zero
            hold(player, ctx, { "near" })
            return ctx.t >= 30
        end, 32, name .. " swing")
        plan.note(name .. ": a swing", function() scan(); return summary() end)
        plan.act(function(player, ctx) begin(); ctx.t = 0; rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            scan()
            player.Velocity = Vector.Zero
            hold(player, ctx, { "near" })
            if ctx.t == 70 then rig.hold = nil end
            if ctx.t == 110 or ctx.t == 111 then rig.hold = RIGHT elseif ctx.t > 111 then rig.hold = nil end
            return ctx.t >= 150
        end, 151, name .. " throw and recall")
        plan.note(name .. ": a throw, planted and called back", function() scan(); return summary() end)
        plan.act(function() probe.seen = nil end)
    end
    plan.act(function(player, ctx)
        if ctx.held then player:RemoveCollectible(ctx.held) end
        ctx.held = nil
    end)
end)
S.rows[#S.rows].manual = true

-- A measurement (`cb test mjolnir events`, run only when named): with nothing,
-- Mom's Knife (the bone becomes the scythe) and Technology, one swing and one
-- throw each; DIAG lines list the weapon-fired events (club animation:frame,
-- flying, charge), the sounds with the club's animation when they played, and
-- the hits on the enemy with their sources.
local events = nil
local function bones(player)
    local hash = GetPtrHash(player)
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
        local knife = e:ToKnife()
        if knife and knife.SubType ~= HITBOX and (knife.Variant == 1 or knife.Variant == 2) then
            local owner = (knife.Parent and knife.Parent:ToPlayer()) or (knife.SpawnerEntity and knife.SpawnerEntity:ToPlayer())
            if owner and GetPtrHash(owner) == hash then return knife end
        end
    end
end
local function clubState(player)
    local knife = player and bones(player)
    if not knife then return "noclub" end
    local sprite = knife:GetSprite()
    return string.format("v%d %s:%d%s", knife.Variant, sprite:GetAnimation(), sprite:GetFrame(), knife:IsFlying() and " fly" or "")
end
if ModCallbacks.MC_POST_TRIGGER_WEAPON_FIRED then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_TRIGGER_WEAPON_FIRED, function(_, direction, amount, owner, weapon)
        if not events then return end
        local player = owner and owner:ToPlayer()
        local charge = weapon and type(weapon.GetCharge) == "function" and weapon:GetCharge() or -1
        events[#events + 1] = string.format("W(%s dir %.0f,%.0f n%d charge %s)", clubState(player),
            direction and direction.X or 0, direction and direction.Y or 0, amount or -1, tostring(charge))
    end)
end
if ModCallbacks.MC_POST_SFX_PLAY then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_SFX_PLAY, function(_, id, volume, _, _, pitch)
        if events and (id == 252 or id == 77 or id == 134 or id == 52 or id == 136) then
            events[#events + 1] = string.format("S%d@%.2f/%.2f(%s)", id, volume or -1, pitch or -1, clubState(Isaac.GetPlayer(0)))
        end
    end)
end
local function kindOf(e)
    return e and string.format("%d.%d.%d", e.Type, e.Variant, e.SubType) or "none"
end
if ModCallbacks.MC_POST_LASER_UPDATE then ConchBlessing:AddCallback(ModCallbacks.MC_POST_LASER_UPDATE, function(_, laser)
    if not events or laser.FrameCount > 2 then return end
    local c = laser.Color
    local cz = type(c.GetColorize) == "function" and c:GetColorize()
    events[#events + 1] = string.format("L(%s f%d spawner %s parent %s tint %s rgb %.2f,%.2f,%.2f colorize %s)", kindOf(laser),
        laser.FrameCount, kindOf(laser.SpawnerEntity), kindOf(laser.Parent), tostring(laser:GetData().cbMjolnirTint),
        c.R, c.G, c.B, cz and string.format("%.2f,%.2f,%.2f,%.2f", cz.R, cz.G, cz.B, cz.A) or "none")
end) end
S.add("MJOLNIR", "events", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx) enemy(player, ctx, "near", Vector(36, 0)) end)
    ready(plan, { "near" })
    for _, name in ipairs({ "NOTHING", "MOMS_KNIFE", "TECHNOLOGY", "WAVE" }) do
        plan.act(function(player, ctx)
            if ctx.held then player:RemoveCollectible(ctx.held) end
            ctx.held = nil
            local own = ConchBlessing.ItemData[name]
            local item = (own and own.id) or CollectibleType["COLLECTIBLE_" .. name]
            if item and item > 0 then player:AddCollectible(item, 0, false); ctx.held = item end
            player.Luck = -10
            place(player)
        end)
        plan.wait(8)
        plan.act(function(player, ctx) events = {}; ctx.t = 0; ctx.from = Game():GetFrameCount(); place(player); rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            if ctx.t > 2 then rig.hold = nil end
            player.Velocity = Vector.Zero
            hold(player, ctx, { "near" })
            return ctx.t >= 30
        end, 32, name .. " swing")
        plan.note(name .. ": a swing", function(player, ctx)
            local wave = ConchBlessing.wave
            local probe = wave and wave._test
            local waves = probe and type(probe.evidence) == "function" and probe.evidence().fired or "?"
            return table.concat(events, " ") .. " hits " .. describe(hitsOn("near", ctx.from)) .. string.format(" Damage %.2f", player.Damage)
                .. " waves fired " .. tostring(waves)
        end)
        plan.act(function(player, ctx)
            events = {}; ctx.t = 0; ctx.from = Game():GetFrameCount(); rig.hold = RIGHT
            local probe = ConchBlessing.wave and ConchBlessing.wave._test
            ctx.wavesBefore = probe and type(probe.evidence) == "function" and probe.evidence().fired or nil
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            hold(player, ctx, { "near" })
            if ctx.t == 70 then rig.hold = nil end
            if ctx.t == 110 or ctx.t == 111 then rig.hold = RIGHT elseif ctx.t > 111 then rig.hold = nil end
            return ctx.t >= 150
        end, 151, name .. " throw and recall")
        plan.note(name .. ": a throw, planted and called back", function(_, ctx)
            -- With Wave: the swing as the hold begins sends a fan and the
            -- landing a ring (user: "망치 박히면 wave 원형으로 쏘게해줘"), so 2.
            local probe = ConchBlessing.wave and ConchBlessing.wave._test
            local now = probe and type(probe.evidence) == "function" and probe.evidence().fired or nil
            local sent = (now and ctx.wavesBefore) and tostring(now - ctx.wavesBefore) or "?"
            return table.concat(events, " ") .. " hits " .. describe(hitsOn("near", ctx.from)) .. " waves fired " .. sent
        end)
        plan.act(function() events = nil end)
    end
    plan.act(function(player, ctx)
        if ctx.held then player:RemoveCollectible(ctx.held) end
        ctx.held = nil
    end)
end)
S.rows[#S.rows].manual = true

-- A measurement (`cb test mjolnir rate`, run only when named): fire held for
-- 90 updates at the plain fire rate and with Soy Milk; DIAG lines list each
-- swing as start update, the last animation frame it reached before the next
-- began, the farthest forward the club stood from the player and the sprite's
-- playback speed, with the player's MaxFireDelay.
-- What each item that changes the Forgotten's bone does to the hammer: the
-- entities a swing and a throw make, and the weapons left on. Probe only (the
-- list follows the Forgotten's wiki page; `cb test mjolnir synergies`).
local SYNERGY_ITEMS = { "NOTHING", "BRIMSTONE", "TECHNOLOGY", "TECH_X", "TECHNOLOGY_2", "TECHNOLOGY_ZERO",
    "DR_FETUS", "EPIC_FETUS", "IPECAC", "LUDOVICO_TECHNIQUE", "MONSTROS_LUNG", "JACOBS_LADDER", "HAEMOLACRIA",
    "CHOCOLATE_MILK", "CURSED_EYE", "C_SECTION", "SPIRIT_SWORD", "TRACTOR_BEAM", "NEPTUNUS", "MOMS_KNIFE" }
local function newEntities(ctx, frame)
    for _, e in ipairs(Isaac.GetRoomEntities()) do
        local hash = GetPtrHash(e)
        if not ctx.seen[hash] then
            ctx.seen[hash] = true
            if e.Type ~= EntityType.ENTITY_PLAYER and not (e.Type == EntityType.ENTITY_EFFECT
                and (e.Variant == EffectVariant.BLOOD_PARTICLE or e.Variant == EffectVariant.BLOOD_SPLAT)) then
                local s = e.SpawnerEntity
                local key = e.Type .. "." .. e.Variant .. "." .. e.SubType .. (s and ("<" .. s.Type .. "." .. s.Variant) or "")
                ctx.made[key] = (ctx.made[key] or 0) + 1
            end
        end
    end
end
local function madeList(ctx)
    local keys = {}
    for key, n in pairs(ctx.made) do keys[#keys + 1] = key .. "x" .. n end
    table.sort(keys)
    return #keys > 0 and table.concat(keys, " ") or "nothing"
end
local function weaponsOn(player)
    local on = {}
    for name, value in pairs(WeaponType) do
        if type(value) == "number" and player:HasWeaponType(value) then on[#on + 1] = name:gsub("WEAPON_", "") end
    end
    table.sort(on)
    return table.concat(on, ",")
end
S.add("MJOLNIR", "synergies", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx) enemy(player, ctx, "near", Vector(36, 0)) end)
    ready(plan, { "near" })
    for _, name in ipairs(SYNERGY_ITEMS) do
        plan.act(function(player, ctx)
            if ctx.held then player:RemoveCollectible(ctx.held) end
            ctx.held = nil
            local item = CollectibleType["COLLECTIBLE_" .. name]
            if item and item > 0 then player:AddCollectible(item, 0, false); ctx.held = item end
            ctx.missing = name ~= "NOTHING" and not ctx.held
            player.Luck = -10
            place(player)
        end)
        plan.wait(8)
        plan.act(function(player, ctx)
            ctx.seen, ctx.made, ctx.t, ctx.from = {}, {}, 0, Game():GetFrameCount()
            newEntities(ctx); ctx.made = {}
            place(player); rig.hold = RIGHT
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            if ctx.t > 2 then rig.hold = nil end
            player.Velocity = Vector.Zero
            hold(player, ctx, { "near" })
            newEntities(ctx)
            return ctx.t >= 30
        end, 32, name .. " swing")
        plan.note(name .. ": a swing", function(player, ctx)
            if ctx.missing then return "no such item" end
            return "weapons " .. weaponsOn(player) .. " made " .. madeList(ctx) .. " hits " .. describe(hitsOn("near", ctx.from))
        end)
        plan.act(function(_, ctx) ctx.made, ctx.t, ctx.from = {}, 0, Game():GetFrameCount(); rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            hold(player, ctx, { "near" })
            newEntities(ctx)
            if ctx.t == 70 then rig.hold = nil end
            if ctx.t == 110 or ctx.t == 111 then rig.hold = RIGHT elseif ctx.t > 111 then rig.hold = nil end
            return ctx.t >= 150
        end, 151, name .. " throw and recall")
        plan.note(name .. ": a charged throw, planted and called back", function(_, ctx)
            if ctx.missing then return "no such item" end
            return "made " .. madeList(ctx) .. " hits " .. describe(hitsOn("near", ctx.from))
        end)
        plan.act(function(player)
            for _, e in ipairs(Isaac.GetRoomEntities()) do
                if e.Type == EntityType.ENTITY_BOMB or e.Type == EntityType.ENTITY_LASER
                    or (e.Type == EntityType.ENTITY_TEAR and e.SpawnerEntity and GetPtrHash(e.SpawnerEntity) == GetPtrHash(player)) then
                    e:Remove()
                end
            end
        end)
    end
    plan.act(function(player, ctx)
        if ctx.held then player:RemoveCollectible(ctx.held) end
        ctx.held = nil
    end)
end)
S.rows[#S.rows].manual = true

-- What the weapon modifiers do to the hammer's charged attack, and whether
-- clearing them every update gives the throw back; and what multishot does
-- to the throw. Probe only (`cb test mjolnir modifiers`).
local MODIFIER_ITEMS = { "NOTHING", "BRIMSTONE", "CHOCOLATE_MILK", "CURSED_EYE", "MONSTROS_LUNG",
    "LUDOVICO_TECHNIQUE", "C_SECTION", "EPIC_FETUS", "INNER_EYE", "MUTANT_SPIDER" }
local STRIP = 0
for _, name in ipairs({ "CHOCOLATE_MILK", "CURSED_EYE", "BRIMSTONE", "MONSTROS_LUNG", "LUDOVICO_TECHNIQUE", "C_SECTION" }) do
    local bit = WeaponModifier and WeaponModifier[name]
    if type(bit) == "number" then STRIP = STRIP | bit end
end
-- rig.strip names where the modifiers are cleared: "peffect", "pre" (before
-- the player's update), "post" (after it), "eval" (the weapon evaluation) or
-- "all"; rig.reads records what each point saw on the last update.
local function stripAt(point, player)
    if not rig.strip or GetPtrHash(player) ~= rig.player or type(player.GetWeapon) ~= "function" then return end
    local weapon = player:GetWeapon(1)
    if not weapon or type(weapon.GetModifiers) ~= "function" then return end
    local mods = weapon:GetModifiers()
    rig.reads = rig.reads or {}
    rig.reads[point] = mods
    if (rig.strip == point or rig.strip == "all") and mods & STRIP ~= 0 then weapon:SetModifiers(mods & ~STRIP) end
end
for point, name in pairs({ peffect = "MC_POST_PEFFECT_UPDATE", pre = "MC_PRE_PLAYER_UPDATE", post = "MC_POST_PLAYER_UPDATE" }) do
    if ModCallbacks[name] then ConchBlessing:AddCallback(ModCallbacks[name], function(_, player) stripAt(point, player) end) end
end
if ModCallbacks.MC_EVALUATE_CACHE and CacheFlag and CacheFlag.CACHE_WEAPON then
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_EVALUATE_CACHE, (CallbackPriority and CallbackPriority.LATE or 100) + 50,
        function(_, player, flag) if flag == CacheFlag.CACHE_WEAPON then stripAt("eval", player) end end)
end
local function modifiersOf(player)
    local weapon = type(player.GetWeapon) == "function" and player:GetWeapon(1) or nil
    return weapon and type(weapon.GetModifiers) == "function" and weapon:GetModifiers() or -1
end
S.add("MJOLNIR", "modifiers", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx)
        enemy(player, ctx, "near", Vector(36, 0))
        table.insert(ctx.cleanupFns, function() rig.strip = nil end)
    end)
    ready(plan, { "near" })
    for _, name in ipairs(MODIFIER_ITEMS) do
        plan.act(function(player, ctx)
            if ctx.held then player:RemoveCollectible(ctx.held) end
            ctx.held = nil
            local item = CollectibleType["COLLECTIBLE_" .. name]
            if item and item > 0 then player:AddCollectible(item, 0, false); ctx.held = item end
            player.Luck = -10
            place(player)
        end)
        plan.wait(8)
        for _, strip in ipairs({ false, true }) do
            plan.act(function(player, ctx)
                rig.strip = strip or nil
                ctx.before = modifiersOf(player)
                ctx.seen, ctx.made, ctx.t, ctx.from = {}, {}, 0, Game():GetFrameCount()
                newEntities(ctx); ctx.made = {}
                ctx.phases, ctx.mostClubs, ctx.mostFlying, ctx.swingClubs = {}, 0, 0, 0
                place(player); rig.hold = RIGHT
            end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                player.Velocity = Vector.Zero
                hold(player, ctx, { "near" })
                newEntities(ctx)
                local main = clubs(player)
                local flying = 0
                for _, k in ipairs(main) do if k:IsFlying() then flying = flying + 1 end end
                ctx.mostClubs, ctx.mostFlying = math.max(ctx.mostClubs, #main), math.max(ctx.mostFlying, flying)
                local st = state(player)
                local phase = st and st.phase or "?"
                if ctx.phases[#ctx.phases] ~= phase then ctx.phases[#ctx.phases + 1] = phase end
                if ctx.t == 70 then rig.hold = nil end
                if ctx.t == 110 or ctx.t == 111 then rig.hold = RIGHT elseif ctx.t > 111 then rig.hold = nil end
                return ctx.t >= 150
            end, 151, name .. (strip and " stripped" or "") .. " throw")
            plan.note(name .. (strip and ", modifiers cleared" or "") .. ": a charged throw", function(player, ctx)
                return string.format("modifiers %d -> %d, clubs %d flying %d, phases %s, made %s, hits %s",
                    ctx.before, modifiersOf(player), ctx.mostClubs, ctx.mostFlying, table.concat(ctx.phases, ">"),
                    madeList(ctx), describe(hitsOn("near", ctx.from)))
            end)
            plan.act(function(player)
                rig.strip = nil
                for _, e in ipairs(Isaac.GetRoomEntities()) do
                    if e.Type == EntityType.ENTITY_BOMB or e.Type == EntityType.ENTITY_LASER
                        or (e.Type == EntityType.ENTITY_TEAR and e.SpawnerEntity and GetPtrHash(e.SpawnerEntity) == GetPtrHash(player)) then
                        e:Remove()
                    end
                end
            end)
            plan.wait(20)
        end
    end
    plan.act(function(player, ctx)
        if ctx.held then player:RemoveCollectible(ctx.held) end
        ctx.held = nil
    end)
end)
S.rows[#S.rows].manual = true

S.add("MJOLNIR", "modhooks", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx)
        enemy(player, ctx, "near", Vector(36, 0))
        table.insert(ctx.cleanupFns, function() rig.strip, rig.reads = nil, nil end)
        player:AddCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE, 0, false)
        player.Luck = -10
    end)
    ready(plan, { "near" })
    for _, point in ipairs({ "eval", "pre", "post", "all" }) do
        plan.act(function(player, ctx)
            rig.strip, rig.reads = point, {}
            player:AddCacheFlags(CacheFlag.CACHE_WEAPON)
            player:EvaluateItems()
            ctx.seen, ctx.made, ctx.t, ctx.from, ctx.phases = {}, {}, 0, Game():GetFrameCount(), {}
            newEntities(ctx); ctx.made = {}
            place(player)
        end)
        plan.wait(4)
        plan.act(function(_, ctx) rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            hold(player, ctx, { "near" })
            newEntities(ctx)
            local st = state(player)
            local phase = st and st.phase or "?"
            if ctx.phases[#ctx.phases] ~= phase then ctx.phases[#ctx.phases + 1] = phase end
            if ctx.t == 70 then rig.hold = nil end
            if ctx.t == 110 or ctx.t == 111 then rig.hold = RIGHT elseif ctx.t > 111 then rig.hold = nil end
            return ctx.t >= 150
        end, 151, point .. " throw")
        plan.note("Brimstone, modifiers cleared at " .. point .. ": a charged throw", function(player, ctx)
            local r = rig.reads or {}
            return string.format("reads eval %s pre %s peffect %s post %s now %d, phases %s, made %s",
                tostring(r.eval), tostring(r.pre), tostring(r.peffect), tostring(r.post), modifiersOf(player),
                table.concat(ctx.phases, ">"), madeList(ctx))
        end)
        plan.act(function()
            rig.strip = nil
            for _, e in ipairs(Isaac.GetRoomEntities()) do
                if e.Type == EntityType.ENTITY_LASER or (e.Type == EntityType.ENTITY_EFFECT and e.Variant == 113) then e:Remove() end
            end
        end)
        plan.wait(20)
    end
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE) end)
end)
S.rows[#S.rows].manual = true

-- Every club of the holder's with multishot: who its parent and spawner are,
-- whether it flies, its distance, speed, rotation, animation and sheet, at
-- moments of a swing and a throw. Probe only (`cb test mjolnir multiclubs`).
local function clubRows(player)
    local rows = {}
    local hash = GetPtrHash(player)
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
        local k = e:ToKnife()
        if k and (k.Variant == 1 or k.Variant == 2) and k.SubType ~= HITBOX then
            local p, s = k.Parent, k.SpawnerEntity
            local mine = (s and GetPtrHash(s) == hash) or (p and GetPtrHash(p) == hash)
            if not mine and p and p.Type == EntityType.ENTITY_KNIFE then
                local pp = p.Parent
                mine = pp and GetPtrHash(pp) == hash
            end
            if mine then
                local spr = k:GetSprite()
                rows[#rows + 1] = string.format("{%d p=%s s=%s fly=%s d=%.0f v=%.1f rot=%.0f at=%.0f,%.0f %s:%d vis=%s sheet=%s}",
                    GetPtrHash(k) % 1000, p and (p.Type .. "." .. p.Variant .. "#" .. GetPtrHash(p) % 1000) or "-",
                    s and (s.Type .. "") or "-", tostring(k:IsFlying()), k:GetKnifeDistance(), k:GetKnifeVelocity(),
                    k.Rotation, k.Position.X, k.Position.Y, spr:GetAnimation(), spr:GetFrame(), tostring(k.Visible),
                    sheetOf(k):match("[^/]+$") or "?")
            end
        end
    end
    return table.concat(rows, " ")
end
S.add("MJOLNIR", "multiclubs", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_INNER_EYE, 0, false); player.Luck = -10 end)
    plan.wait(10)
    plan.act(function(player, ctx) place(player); ctx.t, ctx.snaps = 0, {}; rig.hold = RIGHT end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 3 then ctx.snaps[#ctx.snaps + 1] = "charging t3 " .. clubRows(player) end
        if ctx.t == 70 then rig.hold = nil end
        local st = state(player)
        local phase = st and st.phase or "?"
        if phase ~= ctx.last then
            ctx.snaps[#ctx.snaps + 1] = "t" .. ctx.t .. " " .. phase .. " " .. clubRows(player)
            ctx.last, ctx.since = phase, ctx.t
        elseif phase == "planted" and (ctx.t - ctx.since == 5 or ctx.t - ctx.since == 25) then
            ctx.snaps[#ctx.snaps + 1] = "t" .. ctx.t .. " planted+" .. (ctx.t - ctx.since) .. " " .. clubRows(player)
        end
        if ctx.t == 140 or ctx.t == 141 then rig.hold = RIGHT elseif ctx.t > 141 then rig.hold = nil end
        if ctx.t == 146 then ctx.snaps[#ctx.snaps + 1] = "t146 " .. clubRows(player) end
        return ctx.t >= 180
    end, 181, "a throw with The Inner Eye")
    for i = 1, 9 do
        plan.note("snapshot " .. i, function(_, ctx) return ctx.snaps[i] or "-" end)
    end
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_INNER_EYE) end)
end)
S.rows[#S.rows].manual = true

-- Epic Fetus with the hammer: what the charged release makes (crosshair,
-- rockets, explosion: when and where), the club meanwhile, and whether the
-- club can still be sent out with EntityKnife:Shoot while the rocket falls.
local EPIC_KINDS = { [30] = "target", [31] = "rocket", [118] = "small rocket", [1] = "explosion" }
local function epicWatch(player, ctx)
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT)) do
        local kind = EPIC_KINDS[e.Variant]
        if kind then
            local h = GetPtrHash(e)
            local row = ctx.fx[h]
            local off = e.PositionOffset or Vector.Zero
            if not row then
                row = { kind = kind, first = ctx.t, from = string.format("%.0f,%.0f off %.0f,%.0f", e.Position.X, e.Position.Y, off.X, off.Y),
                    spawner = e.SpawnerEntity and (e.SpawnerEntity.Type .. "." .. e.SpawnerEntity.Variant) or "none",
                    dist = e.Position:Distance(player.Position), sub = e.SubType, vis = tostring(e.Visible) }
                ctx.fx[h] = row
                ctx.order[#ctx.order + 1] = row
            end
            row.last = ctx.t
            row.to = string.format("%.0f,%.0f off %.0f,%.0f", e.Position.X, e.Position.Y, off.X, off.Y)
            if kind == "rocket" or kind == "small rocket" then
                local fx = e:ToEffect()
                row.heights = row.heights or {}
                if (ctx.t - row.first) % 4 == 0 then
                    row.heights[#row.heights + 1] = string.format("%d:%.0f/%.0f", ctx.t - row.first, off.Y, fx and fx.Timeout or -1)
                end
            end
        end
    end
end
local function epicRows(ctx)
    local out = {}
    for _, r in ipairs(ctx.order) do
        out[#out + 1] = string.format("%s t%d-%d %s -> %s (dist %.0f, sub %d, spawner %s, vis %s)%s", r.kind, r.first, r.last or r.first,
            r.from, r.to or "", r.dist, r.sub, r.spawner, r.vis, r.heights and (" h " .. table.concat(r.heights, " ")) or "")
    end
    return out
end
local function chargeOf(player)
    local ok, w = pcall(function() return player:GetWeapon(1) end)
    if not ok or not w then return -1 end
    local ok2, c = pcall(function() return w:GetCharge() end)
    return ok2 and c or -1
end
S.add("MJOLNIR", "epicfx", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_EPIC_FETUS, 0, false); player.Luck = -10 end)
    plan.wait(10)
    for _, mode in ipairs({ "plain", "shoot" }) do
        plan.act(function(player, ctx)
            place(player); ctx.t, ctx.fx, ctx.order, ctx.snaps = 0, {}, {}, {}
            ctx.shot, ctx.mode = nil, mode
            rig.hold = RIGHT
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            if ctx.t == 40 then rig.hold = nil end
            epicWatch(player, ctx)
            local k = clubs(player)[1]
            local st = state(player)
            if ctx.t == 39 or ctx.t == 41 or ctx.t % 10 == 0 then
                ctx.snaps[#ctx.snaps + 1] = string.format("t%d charge %s phase %s club %s", ctx.t, tostring(chargeOf(player)),
                    st and st.phase or "?", k and string.format("fly %s d %.0f vis %s", tostring(k:IsFlying()), k:GetKnifeDistance(), tostring(k.Visible)) or "none")
            end
            if mode == "shoot" and not ctx.shot and k then
                for _, r in ipairs(ctx.order) do
                    if r.kind == "rocket" or r.kind == "small rocket" then
                        local target
                        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, 30)) do target = e end
                        local dist = target and target.Position:Distance(player.Position) or 150
                        k:Shoot(1, dist)
                        ctx.shot = string.format("t%d Shoot(1, %.0f) target %s -> fly %s", ctx.t, dist,
                            target and string.format("%.0f,%.0f", target.Position.X, target.Position.Y) or "none", tostring(k:IsFlying()))
                        break
                    end
                end
            end
            if st and st.phase == "planted" and not ctx.plantedAt then
                ctx.plantedAt = string.format("t%d planted at %.0f,%.0f", ctx.t, plantedSpot(st).X, plantedSpot(st).Y)
            end
            if ctx.t == 110 or ctx.t == 111 then rig.hold = RIGHT elseif ctx.t > 111 then rig.hold = nil end
            return ctx.t >= 150
        end, 151, mode .. ": charged, released and watched")
        plan.note(mode .. ": shoot / plant", function(_, ctx) return tostring(ctx.shot) .. " | " .. tostring(ctx.plantedAt) end)
        for i = 1, 8 do plan.note(mode .. " effect " .. i, function(_, ctx) return epicRows(ctx)[i] or "-" end) end
        for i = 1, 18 do plan.note(mode .. " club " .. i, function(_, ctx) return ctx.snaps[i] or "-" end) end
        plan.act(function(_, ctx) ctx.plantedAt = nil end)
        plan.wait(30)
    end
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_EPIC_FETUS) end)
end)
S.rows[#S.rows].manual = true

-- How long the planted hammer's crater lasts after a plain throw.
-- Probe: the Forgotten himself with Brimstone (user: "포가튼 기본에서 혈사먹어봐
-- 칼안나간다니깐?"), then with Wave and Mjolnir too: the ball and no throw, no
-- Mom's Knife projectiles (a flying club with Brimstone fires them).
-- What an item's own attack leaves behind when Mjolnir should have taken it
-- over: tears the holder shot (a wave's carrier is the wave, not a shot) and
-- Brimstone balls (user: "몬스트로 눈물나갔는데 왜 패스야 그리고 혈사구체나갔는데 왜
-- 패스야"). Called every update of a step; counts each once.
local function strays(player, ctx)
    ctx.strayTears, ctx.strayBalls = ctx.strayTears or {}, ctx.strayBalls or {}
    local hash = GetPtrHash(player)
    local carrier = ConchBlessing.wave and ConchBlessing.wave.CARRIER
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do
        local from = e.SpawnerEntity
        local mine = (from and GetPtrHash(from) == hash) or (not from and e.SpawnerType == EntityType.ENTITY_PLAYER)
        local key = GetPtrHash(e)
        -- a hidden tear that hits nothing is 파동's own (its carrier once parked)
        local inert = not e.Visible and e.EntityCollisionClass == 0
        if mine and not inert and not (carrier and e:GetData()[carrier]) and not ctx.strayTears[key] then
            ctx.strayTears[key] = string.format("%d.%d%s%s@%d", e.Variant, e.SubType, e.Visible and "" or " hidden",
                e.EntityCollisionClass == 0 and " nocoll" or "", e.FrameCount)
        end
    end
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.BRIMSTONE_BALL)) do
        ctx.strayBalls[GetPtrHash(e)] = true
    end
    -- Dr. Fetus's bomb (user: "Dr. Fetus는 일단 무효화해줄수있나?"): any bomb of the
    -- holder's or its familiars' that lives past its first updates (none is
    -- placed in a bench), fetus or not, so a miss of the module's test shows
    ctx.strayBombs = ctx.strayBombs or {}
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_BOMB)) do
        local from = e.SpawnerEntity
        local familiar = from and from:ToFamiliar()
        local owner = familiar and familiar.Player or from
        if owner and GetPtrHash(owner) == hash and e.FrameCount > 2 then
            local bomb = e:ToBomb()
            ctx.strayBombs[GetPtrHash(e)] = string.format("%d%s", e.Variant, bomb and bomb.IsFetus and " fetus" or "")
        end
    end
end
local function strayList(ctx)
    local by = {}
    for _, what in pairs(ctx.strayTears or {}) do
        local kind = tostring(what):gsub("@%d+$", "")
        by[kind] = (by[kind] or 0) + 1
    end
    local out = {}
    for kind, n in pairs(by) do out[#out + 1] = kind .. " x" .. n end
    table.sort(out)
    return table.concat(out, ", ")
end
local function strayCount(ctx)
    local tears, balls, bombs = 0, 0, 0
    for _ in pairs(ctx.strayTears or {}) do tears = tears + 1 end
    for _ in pairs(ctx.strayBalls or {}) do balls = balls + 1 end
    for _ in pairs(ctx.strayBombs or {}) do bombs = bombs + 1 end
    return tears, balls, bombs
end

S.add("MJOLNIR", "forgottenbrim", { probe = true }, function(plan, id)
    requireApi(plan)
    arm(plan)
    plan.act(function(player)
        player:ChangePlayerType(PlayerType.PLAYER_THEFORGOTTEN)
        place(player)
    end)
    plan.wait(10)
    local function throwAndWatch(label)
        plan.act(function(player, ctx) place(player); ctx.t, ctx.made0, ctx.balls, ctx.flew = 0, knivesMade, 0, 0; rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            if ctx.t == 90 then rig.hold = nil end
            if ctx.t > 90 then
                for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, 113)) do
                    if e:Exists() then ctx.balls = ctx.balls + 1 end
                end
                for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE, 1, 0)) do
                    local k = e:ToKnife()
                    if k and k:IsFlying() then ctx.flew = ctx.flew + 1 end
                end
            end
            return ctx.t >= 160
        end, 161, label)
        plan.note(label, function(player, ctx)
            local w = player:GetWeapon(1)
            local st = ConchBlessing.mjolnir._test.state(player)
            return string.format("player type %d, weapon %s mods %s; after letting go: knife projectiles %d, ball alive in %d updates, club flying in %d updates, phase %s",
                player:GetPlayerType(), tostring(w and w:GetWeaponType()), tostring(w and w:GetModifiers()),
                knivesMade - ctx.made0, ctx.balls, ctx.flew, tostring(st and st.phase))
        end)
    end
    plan.act(function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE, 0, false) end)
    plan.wait(8)
    throwAndWatch("the Forgotten with Brimstone")
    plan.act(function(player)
        give(player, id, 1)
        local own = ConchBlessing.ItemData.WAVE
        if own and own.id and own.id > 0 then give(player, own.id, 1) end
    end)
    plan.wait(10)
    throwAndWatch("the Forgotten with Brimstone, Wave and Mjolnir")
    plan.act(function(player)
        player:RemoveCollectible(id)
        local own = ConchBlessing.ItemData.WAVE
        if own and own.id and own.id > 0 then player:RemoveCollectible(own.id) end
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE)
        player:ChangePlayerType(PlayerType.PLAYER_ISAAC)
    end)
end)
-- Epic Fetus with Brimstone (the user's run: Mjolnir, Ludovico, Epic Fetus,
-- Brimstone; user: "칼나온다 확인좀"): a club out of the hand with Brimstone made
-- the engine fire Mom's Knives (50 in one lob and plant), so the hammer is only
-- drawn and the bone stays in the hand.
local function lobAndCallBack(plan, label, planted)
    plan.act(function(player, ctx)
        place(player)
        ctx.t, ctx.made0, ctx.flew, ctx.phases, ctx.shown, ctx.spotsMax = 0, knivesMade, 0, {}, 0, 0
        ctx.lockedSeen, ctx.rocketsShown, ctx.called = false, 0, nil
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 40 then rig.hold = nil end
        local st = state(player)
        local phase = st and st.phase or "?"
        if ctx.phases[#ctx.phases] ~= phase then ctx.phases[#ctx.phases + 1] = phase end
        local k = clubs(player)[1]
        if k and k:IsFlying() then ctx.flew = ctx.flew + 1 end
        if phase ~= "hand" and k and k.Visible then ctx.shown = ctx.shown + 1 end
        if phase ~= "hand" and not player:CanShoot() then ctx.lockedSeen = true end
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.SMALL_ROCKET)) do
            if e.Visible then ctx.rocketsShown = ctx.rocketsShown + 1 end
        end
        ctx.spotsMax = math.max(ctx.spotsMax, #spotsOf(st))
        if phase == "planted" and not ctx.called then ctx.called = ctx.t + 20 end
        if ctx.called and ctx.t == ctx.called then rig.hold = RIGHT elseif ctx.called and ctx.t == ctx.called + 2 then rig.hold = nil end
        return ctx.called ~= nil and ctx.t > ctx.called + 2 and phase == "hand" or ctx.t >= 200
    end, 201, label)
    plan.check(label .. ": no knife, the bone never out of the hand, every rocket hidden", function(_, ctx)
        return knivesMade - ctx.made0 == 0 and ctx.flew == 0 and ctx.shown == 0 and ctx.rocketsShown == 0,
            string.format("knives %d, club flying %d updates, bone shown away %d, rockets shown %d, phases %s",
                knivesMade - ctx.made0, ctx.flew, ctx.shown, ctx.rocketsShown, table.concat(ctx.phases, ">"))
    end)
    plan.check(string.format("%s: lobbed, %d planted, called back and caught, the attack back", label, planted), function(player, ctx)
        local phases = table.concat(ctx.phases, ">")
        local k = clubs(player)[1]
        return phases == "hand>lob>planted>back>hand" and ctx.lockedSeen and player:CanShoot() and k ~= nil and k.Visible
            and ctx.spotsMax == planted,
            string.format("phases %s, attack locked while away %s, back %s, hammers planted %d, bone visible %s", phases,
                tostring(ctx.lockedSeen), tostring(player:CanShoot()), ctx.spotsMax, tostring(k and k.Visible))
    end)
end
-- With Wave and Epic Fetus each lobbed hammer sends a ring wave as it lands
-- and every second planted, as a thrown one does (user: "웨이브 + 에픽 +
-- 묠니르에서 묠니르 떨어진곳에 웨이브 파동안생겼떤거아님?").
S.add("MJOLNIR", "epicwave", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx)
        local own = ConchBlessing.ItemData.WAVE
        ctx.waveItem = own and own.id
        if ctx.waveItem and ctx.waveItem > 0 then give(player, ctx.waveItem, 1) end
        player:AddCollectible(CollectibleType.COLLECTIBLE_EPIC_FETUS, 0, false)
        place(player)
    end)
    plan.wait(8)
    plan.act(function(_, ctx)
        ctx.t, ctx.fired, ctx.rings, ctx.landedAt, ctx.drawn = 0, ConchBlessing.wave._test.evidence().fired, {}, nil, 0
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 40 then rig.hold = nil end
        local ev = ConchBlessing.wave._test.evidence()
        if ev.fired > ctx.fired then ctx.rings[#ctx.rings + 1] = ctx.t end
        ctx.fired = ev.fired
        local st = state(player)
        if st and st.phase == "planted" and not ctx.landedAt then
            ctx.landedAt, ctx.drawn0 = ctx.t, ev.drawn
            -- an enemy a ring's way off the hammer, out of its field
            local npc = enemy(player, ctx, "ringed", Vector(0, 0))
            ctx.ringAt = plantedSpot(st) + Vector(0, -(fieldOf(player) + 50))
            npc.Position, ctx.hitsFrom = ctx.ringAt, Game():GetFrameCount()
        end
        local npc = npcOf(ctx, "ringed")
        if npc and ctx.ringAt then npc.Position, npc.Velocity = ctx.ringAt, Vector.Zero end
        if ctx.landedAt then ctx.drawn = ev.drawn - ctx.drawn0 end
        return ctx.landedAt ~= nil and ctx.t >= ctx.landedAt + 70 or ctx.t >= 260
    end, 261, "lobbed and planted 70 updates")
    plan.check("a ring wave as the lobbed hammer lands and every second planted", function(_, ctx)
        local atLanding, after = 0, 0
        for _, t in ipairs(ctx.rings) do
            if ctx.landedAt and t >= ctx.landedAt - 3 and t <= ctx.landedAt + 1 then atLanding = atLanding + 1 end
            if ctx.landedAt and t > ctx.landedAt + 1 then after = after + 1 end
        end
        local hits = ctx.hitsFrom and #hitsOn("ringed", ctx.hitsFrom) or 0
        return atLanding >= 1 and after >= 2 and ctx.drawn > 0 and hits >= 1,
            string.format("landed at %s, waves at %s (at landing %d, after %d), wave draws %d, ring hits on an enemy outside the field %d",
            tostring(ctx.landedAt), table.concat(ctx.rings, ","), atLanding, after, ctx.drawn, hits)
    end)
    plan.act(function(_, ctx) ctx.t = 0; rig.hold = RIGHT end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        if ctx.t == 3 then rig.hold = nil end
        local st = state(player)
        return ctx.t > 3 and st ~= nil and st.phase == "hand"
    end, 200, "called back")
    plan.act(function(player, ctx)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_EPIC_FETUS)
        if ctx.waveItem and ctx.waveItem > 0 then player:RemoveCollectible(ctx.waveItem) end
    end)
end, { "wave", "epic_fetus" })

-- A fire rate no item set reaches in a bench (MaxFireDelay under 0 is over
-- 30 tears): the case's player gets it at the end of the cache.
local fastDelay, fastHash = nil, nil
if ModCallbacks.MC_EVALUATE_CACHE and ConchBlessing.AddPriorityCallback then
    local late = (CallbackPriority and CallbackPriority.LATE) or 100
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_EVALUATE_CACHE, late, function(_, player, flag)
        if fastDelay and flag == CacheFlag.CACHE_FIREDELAY and GetPtrHash(player) == fastHash then
            player.MaxFireDelay = fastDelay
        end
    end)
end
local function setFireDelay(player, delay)
    fastDelay, fastHash = delay, delay and GetPtrHash(player) or nil
    player:AddCacheFlags(CacheFlag.CACHE_FIREDELAY)
    player:EvaluateItems()
end

-- Above 30 tears a press spins the hammer and throws one each turn as its
-- head comes round to the aim, the farthest throw away, each planting with
-- its field and gone 3 seconds after it lands; the bone never swings or
-- throws (user: "연사가 10을 넘어가면, 누르자마자 망치돌리고 망치를 자동으로
-- 던지는데 해당 망치는 기존 차징발사랑 동일하게 던지고 3초후에 사라지게해줘", then
-- "연사 10으로한거 30으로 올려주고 한바퀴 돌때마다 던지도록해주라"). At 25 tears a
-- hold charges as ever.
S.add("MJOLNIR", "auto", { core = true }, function(plan, id)
    setup(plan, id)
    local C = CollectibleType
    plan.act(function(player, ctx)
        setFireDelay(player, 0.2)
        place(player)
        ctx.t, ctx.out = 0, false
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        local st = state(player)
        if st and (st.autoOn or st.hammers) then ctx.out = true end
        return ctx.t >= 30
    end, 31, "held 30 at 25 tears")
    plan.check("at 25 tears a hold charges as ever, nothing thrown on its own", function(player, ctx)
        return not ctx.out and player.MaxFireDelay < 0.3, string.format("MaxFireDelay %.2f, auto %s", player.MaxFireDelay, tostring(ctx.out))
    end)
    plan.act(function(_, ctx) ctx.t = 0; rig.hold = nil end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        local st = state(player)
        rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
        return ctx.t > 20 and (st == nil or st.phase == "hand")
    end, 300, "back in hand")
    plan.act(function(player, ctx)
        setFireDelay(player, -0.25)
        place(player)
        enemy(player, ctx, "far", Vector(150, 0))
    end)
    ready(plan, { "far" })
    plan.check("above 30 tears", function(player)
        return player.MaxFireDelay < 0, string.format("MaxFireDelay %.2f, %.1f tears", player.MaxFireDelay, 30 / (player.MaxFireDelay + 1))
    end)
    plan.act(function(player, ctx)
        ctx.t, ctx.thrown, ctx.firstAt, ctx.spun, ctx.hitboxes, ctx.flew, ctx.landed, ctx.seen = 0, 0, nil, 0, 0, 0, {}, {}
        ctx.from = Game():GetFrameCount()
        -- a turn: 12 updates at the spin's old speed, faster with the fire rate (`spinrate`)
        ctx.turn = 12 / ConchBlessing.mjolnir.spinRate(player)
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        hold(player, ctx, { "far" })
        if ctx.t == 45 then rig.hold = nil end
        local st = state(player)
        for _, pet in ipairs(hammersOf(st)) do
            if pet.auto and not ctx.seen[pet] then
                ctx.seen[pet], ctx.thrown = ctx.t, ctx.thrown + 1
                ctx.firstAt = ctx.firstAt or ctx.t
                ctx.times = ctx.times or {}
                ctx.times[#ctx.times + 1] = ctx.t
                ctx.reach = pet.reach
            end
            if pet.auto and pet.state == "planted" and not ctx.landed[pet] then ctx.landed[pet] = ctx.t end
        end
        if st and st.spinAt then ctx.spun = ctx.spun + 1 end
        local main, hitboxes = clubs(player)
        -- the engine swings the press's first update, before Mjolnir reads it
        -- (measured 4 hitbox updates, the bone hidden at once)
        if ctx.t > 5 and ctx.t <= 45 then
            ctx.hitboxes = ctx.hitboxes + #hitboxes
            if main[1] and main[1]:IsFlying() then ctx.flew = ctx.flew + 1 end
        end
        if ctx.t == 46 then ctx.released = player:CanShoot() and st ~= nil and st.spinAt == nil end
        if ctx.t == 60 then ctx.alive = #hammersOf(st) end
        return ctx.t >= 45 + 150 or (ctx.t > 50 and st ~= nil and st.hammers == nil)
    end, 200, "held 45 updates, then until every hammer is gone")
    plan.check("one each turn of the spin, the first half a turn in, the bone not swung after the press or thrown", function(_, ctx)
        local gaps, even = {}, true
        for i = 2, #(ctx.times or {}) do
            gaps[#gaps + 1] = ctx.times[i] - ctx.times[i - 1]
            if math.abs(gaps[#gaps] - ctx.turn) > 1 then even = false end
        end
        local half = ctx.turn / 2
        local turns = ctx.firstAt and math.floor((45 - ctx.firstAt) / ctx.turn) or -1
        return ctx.firstAt ~= nil and ctx.firstAt >= half and ctx.firstAt <= half + 3
            and ctx.thrown >= turns and ctx.thrown <= turns + 1 and even
            and ctx.spun >= 40 and ctx.hitboxes == 0 and ctx.flew == 0 and ctx.released == true,
            string.format("a turn %.1f updates; first at %s, thrown %d, gaps %s, spinning %d updates, hitbox updates %d, bone flying %d, attack back %s",
                ctx.turn, tostring(ctx.firstAt), ctx.thrown, table.concat(gaps, ","), ctx.spun, ctx.hitboxes, ctx.flew, tostring(ctx.released))
    end)
    plan.check("each goes the farthest throw, plants and is gone 3 s after it lands, hitting the enemy", function(player, ctx)
        local lives, ok = {}, true
        for pet, at in pairs(ctx.landed) do
            local life = (pet.knife == nil and pet.tick) or -1
            lives[#lives + 1] = life
            if life ~= 90 then ok = false end
        end
        local landedCount = #lives
        return ok and landedCount == ctx.thrown and math.abs((ctx.reach or 0) - 3.78 * 63) < 1 and ctx.alive > 0
            and #hitsOn("far", ctx.from) > 0 and state(player).hammers == nil,
            string.format("landed %d of %d, planted for %s, reach %.1f, alive at 60 %s, hits on the enemy %d", landedCount, ctx.thrown,
                table.concat(lives, ","):sub(1, 60), ctx.reach or -1, tostring(ctx.alive), #hitsOn("far", ctx.from))
    end)
    plan.act(function(player) setFireDelay(player, nil) end)
end)

S.add("MJOLNIR", "epicbrim", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player)
        player:AddCollectible(CollectibleType.COLLECTIBLE_EPIC_FETUS, 0, false)
        player:AddCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE, 0, false)
    end)
    plan.wait(8)
    lobAndCallBack(plan, "Epic Fetus and Brimstone", 1)
    plan.act(function(player)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE)
        player:AddCollectible(CollectibleType.COLLECTIBLE_INNER_EYE, 0, false)
    end)
    plan.wait(8)
    lobAndCallBack(plan, "Epic Fetus and The Inner Eye", 3)
    plan.act(function(player)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_INNER_EYE)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_EPIC_FETUS)
    end)
end)
-- Probe: keeping the bone in hand while Epic Fetus's hammer is away. With
-- SetCanShoot(false): does it hold, is the shooting input still read, does a
-- tap or a charge still swing or make a rocket; does a hidden club in hand stay
-- hidden; how many small rockets Epic Fetus makes with The Inner Eye.
S.add("MJOLNIR", "keepbone", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx)
        player:AddCollectible(CollectibleType.COLLECTIBLE_EPIC_FETUS, 0, false)
        ctx.rows = {}
        enemy(player, ctx, "near", Vector(40, 0))
    end)
    ready(plan, { "near" })
    plan.act(function(player, ctx)
        local k = clubs(player)[1]
        ctx.rows[#ctx.rows + 1] = string.format("club size %.1f scale %.2f", k and k.Size or -1, k and k.Scale or -1)
        ctx.could = player:CanShoot()
        player:SetCanShoot(false)
        if k then k.Visible = false end
        ctx.t, ctx.input, ctx.flew, ctx.hb, ctx.rockets, ctx.vis, ctx.from = 0, 0, 0, 0, 0, 0, Game():GetFrameCount()
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        hold(player, ctx, { "near" })
        if ctx.t == 50 then rig.hold = nil end
        local aim = player:GetShootingInput()
        if aim and aim:Length() > 0.1 then ctx.input = ctx.input + 1 end
        local main, hitboxes = clubs(player)
        if main[1] and main[1]:IsFlying() then ctx.flew = ctx.flew + 1 end
        if main[1] and main[1].Visible then ctx.vis = ctx.vis + 1 end
        ctx.hb = ctx.hb + #hitboxes
        ctx.rockets = ctx.rockets + #Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.SMALL_ROCKET or 118)
        return ctx.t >= 80
    end, 81, "held 50 with SetCanShoot(false)")
    plan.act(function(player, ctx)
        ctx.rows[#ctx.rows + 1] = string.format("SetCanShoot(false): CanShoot now %s, input read %d/50 updates, club flying %d, hitboxes %d, rocket-updates %d, club visible %d updates, hits on near %d",
            tostring(player:CanShoot()), ctx.input, ctx.flew, ctx.hb, ctx.rockets, ctx.vis, #hitsOn("near", ctx.from))
        player:SetCanShoot(ctx.could)
        local k = clubs(player)[1]
        if k then k.Visible = true end
        player:AddCollectible(CollectibleType.COLLECTIBLE_INNER_EYE, 0, false)
    end)
    plan.wait(8)
    plan.act(function(player, ctx)
        place(player)
        ctx.t, ctx.seen, ctx.booms = 0, {}, {}
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 40 then rig.hold = nil end
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.SMALL_ROCKET or 118)) do
            ctx.seen[GetPtrHash(e)] = ctx.seen[GetPtrHash(e)] or string.format("t%d %.0f,%.0f", ctx.t, e.Position.X, e.Position.Y)
        end
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.BOMB_EXPLOSION)) do
            ctx.booms[GetPtrHash(e)] = ctx.booms[GetPtrHash(e)] or string.format("t%d %.0f,%.0f", ctx.t, e.Position.X, e.Position.Y)
        end
        return ctx.t >= 110
    end, 111, "Epic Fetus with The Inner Eye")
    plan.note("keep the bone", function(_, ctx)
        local r, b = {}, {}
        for _, v in pairs(ctx.seen) do r[#r + 1] = v end
        for _, v in pairs(ctx.booms) do b[#b + 1] = v end
        return table.concat(ctx.rows, "; ") .. "; Inner Eye small rockets " .. #r .. " (" .. table.concat(r, ", ") .. "), explosions " .. #b .. " (" .. table.concat(b, ", ") .. ")"
    end)
    plan.act(function(player)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_INNER_EYE)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_EPIC_FETUS)
    end)
end)

S.add("MJOLNIR", "crater", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx) place(player); ctx.t = 0; rig.hold = RIGHT end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 70 then rig.hold = nil end
        local st = state(player)
        if st and st.phase == "planted" and not ctx.crater then
            local c = spotsOf(st)[1] and spotsOf(st)[1].crater and spotsOf(st)[1].crater.Ref
            ctx.crater, ctx.at = c and EntityPtr(c), ctx.t
        end
        local c = ctx.crater and ctx.crater.Ref
        if c and c:Exists() then ctx.last = ctx.t; ctx.vis = tostring(c.Visible) end
        return ctx.t >= 150
    end, 151, "thrown and planted")
    plan.note("crater", function(_, ctx) return string.format("planted t%s, crater %s, last seen t%s, visible %s",
        tostring(ctx.at), tostring(ctx.crater ~= nil), tostring(ctx.last), tostring(ctx.vis)) end)
end)
S.rows[#S.rows].manual = true

S.add("MJOLNIR", "rate", { probe = true }, function(plan, id)
    setup(plan, id)
    for _, name in ipairs({ "NOTHING", "SOY_MILK" }) do
        plan.act(function(player, ctx)
            if ctx.held then player:RemoveCollectible(ctx.held) end
            ctx.held = nil
            local item = name ~= "NOTHING" and CollectibleType["COLLECTIBLE_" .. name]
            if item and item > 0 then player:AddCollectible(item, 0, false); ctx.held = item end
            place(player)
        end)
        plan.wait(10)
        plan.act(function(player, ctx) ctx.t, ctx.swings, ctx.last = 0, {}, nil; place(player); rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            local club = bones(player)
            if club then
                local sprite = club:GetSprite()
                local animation, frame = sprite:GetAnimation(), sprite:GetFrame()
                local forward = (club.Position - player.Position).X
                local swinging = animation:sub(1, 5) == "Swing"
                local current = ctx.swings[#ctx.swings]
                if swinging and (not current or current.animation ~= animation or frame < current.frame) then
                    current = { start = ctx.t, animation = animation, frame = frame, top = frame, forward = forward,
                        speed = sprite.PlaybackSpeed }
                    ctx.swings[#ctx.swings + 1] = current
                elseif swinging and current then
                    current.frame, current.top = frame, math.max(current.top, frame)
                    current.forward = math.max(current.forward, forward)
                end
            end
            if ctx.t >= 90 then rig.hold = nil end
            return ctx.t >= 92
        end, 95, name .. " held fire")
        plan.note(name .. ": swings while fire is held", function(player, ctx)
            local parts = {}
            for _, sw in ipairs(ctx.swings) do
                parts[#parts + 1] = string.format("%d:%s top%d fwd%.0f x%.2f", sw.start, sw.animation, sw.top, sw.forward, sw.speed)
            end
            return string.format("MaxFireDelay %.2f, %d swings [%s]", player.MaxFireDelay, #ctx.swings, table.concat(parts, " "))
        end)
    end
    plan.act(function(player, ctx)
        if ctx.held then player:RemoveCollectible(ctx.held) end
        ctx.held = nil
    end)
end)
S.rows[#S.rows].manual = true

-- A measurement (`cb test mjolnir knives`, run only when named): every knife
-- in the room during a swing, with the club and with Mom's Knife: kind,
-- visible, owner, animation file, both layers' sheets, animation and frame.
local function knifeList()
    local parts = {}
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
        local sprite = e:GetSprite()
        local l0 = type(sprite.GetLayer) == "function" and sprite:GetLayer(0)
        local l1 = type(sprite.GetLayer) == "function" and sprite:GetLayer(1)
        local file = type(sprite.GetFilename) == "function" and sprite:GetFilename() or "?"
        local function shown(l) return l and type(l.IsVisible) == "function" and tostring(l:IsVisible()) or "?" end
        parts[#parts + 1] = string.format("layers %s/%s ", shown(l0), shown(l1))
            .. string.format("%d.%d.%d vis%s parent %s %s [%s | %s] %s:%d", e.Type, e.Variant, e.SubType,
            tostring(e.Visible), e.Parent and string.format("%d.%d.%d", e.Parent.Type, e.Parent.Variant, e.Parent.SubType) or "none",
            file:match("[^/]+$") or file, l0 and (l0:GetSpritesheetPath():match("[^/]+$") or "") or "-",
            l1 and (l1:GetSpritesheetPath():match("[^/]+$") or "") or "-", sprite:GetAnimation(), sprite:GetFrame())
    end
    return table.concat(parts, " ; ")
end
S.add("MJOLNIR", "knives", { probe = true }, function(plan, id)
    setup(plan, id)
    for _, name in ipairs({ "NOTHING", "MOMS_KNIFE" }) do
        plan.act(function(player, ctx)
            if ctx.held then player:RemoveCollectible(ctx.held) end
            ctx.held = nil
            local item = name ~= "NOTHING" and CollectibleType["COLLECTIBLE_" .. name]
            if item and item > 0 then player:AddCollectible(item, 0, false); ctx.held = item end
            place(player)
        end)
        plan.wait(10)
        plan.note(name .. ": idle", function() return knifeList() end)
        plan.act(function(player, ctx) ctx.t, ctx.seen = 0, {}; place(player); rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            if ctx.t > 2 then rig.hold = nil end
            player.Velocity = Vector.Zero
            if ctx.t == 2 or ctx.t == 4 or ctx.t == 7 then ctx.seen[#ctx.seen + 1] = "t" .. ctx.t .. ": " .. knifeList() end
            return ctx.t >= 20
        end, 22, name .. " swing")
        plan.note(name .. ": swinging", function(_, ctx) return table.concat(ctx.seen, " || ") end)
    end
    plan.act(function(player, ctx)
        if ctx.held then player:RemoveCollectible(ctx.held) end
        ctx.held = nil
    end)
end)
S.rows[#S.rows].manual = true

-- The Forgotten from a fresh run of his own: his bone becomes the hammer and
-- swings for his damage.
local FORGOTTEN = "cb test mjolnir forgotten"
local function forgotten(plan)
    plan.section("MJOLNIR / forgotten")
    plan.waitUntil(function(player)
        return player:Exists() and ConchBlessing.SaveManager.GetRunSave(player) ~= nil
    end, 60, "player and run save ready")
    plan.require("the Forgotten", function(player)
        return player:GetPlayerType() == PlayerType.PLAYER_THEFORGOTTEN or nil, "type " .. player:GetPlayerType()
    end)
    local id = ConchBlessing.ItemData.MJOLNIR.id
    setup(plan, id)
    plan.check("his bone is drawn as the hammer", function(player)
        local club = clubs(player)[1]
        return club ~= nil and sheetOf(club):lower():find(HAMMER, 1, true) ~= nil, club and sheetOf(club) or "no club"
    end)
    plan.act(function(player, ctx) enemy(player, ctx, "near", Vector(36, 0)) end)
    ready(plan, { "near" })
    plan.act(function(player) player.Luck = -10 end)
    swing(plan, "a swing", { "near" }, 2, 25)
    plan.check("the swing deals his damage and does not push him back", function(player, ctx)
        local list = hitsOn("near", ctx.from)
        return #list == 1 and count(list, player.Damage) == 1 and ctx.far <= 3,
            string.format("Damage %.2f, hits %s, moved %.1f", player.Damage, describe(list), ctx.far)
    end)
end
S.rows[#S.rows + 1] = { key = "MJOLNIR", name = "forgotten", command = FORGOTTEN, groups = { core = true },
    build = forgotten, manual = true }
-- Probe: what a release after each hold makes with the items that change the
-- charged bone (user: "망치는 무조건 휘두르기, 차징은 던지기"): the weapon's
-- charge, the trigger, a thrown club, swings, tears, balls.
local tearsMade = 0
if ModCallbacks.MC_POST_TEAR_INIT then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_TEAR_INIT, function(_, tear)
        if tear.SpawnerEntity and tear.SpawnerEntity.Type == EntityType.ENTITY_PLAYER then tearsMade = tearsMade + 1 end
    end)
end
S.add("MJOLNIR", "release", { probe = true }, function(plan, id)
    setup(plan, id)
    for _, name in ipairs({ "NOTHING", "BRIMSTONE", "MONSTROS_LUNG", "CURSED_EYE", "CHOCOLATE_MILK" }) do
        plan.act(function(player, ctx)
            if ctx.held then player:RemoveCollectible(ctx.held) end
            ctx.held = name ~= "NOTHING" and CollectibleType["COLLECTIBLE_" .. name] or nil
            if ctx.held then player:AddCollectible(ctx.held, 0, false) end
            ctx.rows = {}
        end)
        plan.wait(8)
        for _, holdFor in ipairs({ 6, 12, 20, 30, 45, 70 }) do
            plan.act(function(player, ctx)
                place(player)
                ctx.t, ctx.fired0, ctx.tears0, ctx.balls0, ctx.flew, ctx.swings, ctx.hb = 0, #fired, tearsMade, ballsMade, 0, 0, false
                ctx.charge, ctx.max = -1, -1
                rig.hold = RIGHT
            end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                player.Velocity = Vector.Zero
                local w = player:GetWeapon(1)
                if ctx.t == holdFor then
                    ctx.charge, ctx.max = w and w:GetCharge() or -1, w and w:GetMaxCharge() or -1
                    rig.hold = nil
                end
                local main, hitboxes = clubs(player)
                if main[1] and main[1]:IsFlying() then ctx.flew = ctx.flew + 1 end
                local hb = #hitboxes > 0
                if hb and not ctx.hb and ctx.t >= holdFor then ctx.swings = ctx.swings + 1 end
                ctx.hb = hb
                return ctx.t >= holdFor + 50
            end, holdFor + 51, name .. " held " .. holdFor)
            plan.act(function(player, ctx)
                local trig = {}
                for i = ctx.fired0 + 1, #fired do trig[#trig + 1] = fired[i] end
                ctx.rows[#ctx.rows + 1] = string.format("[%d: charge %.0f/%.0f, fired {%s}, flew %d, swings after %d, tears %d, balls %d]",
                    holdFor, ctx.charge, ctx.max, table.concat(trig, "; "), ctx.flew, ctx.swings, tearsMade - ctx.tears0, ballsMade - ctx.balls0)
                local st = state(player)
                if st and st.phase ~= "hand" then rig.hold = RIGHT; ctx.t = 0 end
            end)
            plan.waitUntil(function(player, ctx)
                ctx.t = (ctx.t or 0) + 1
                if ctx.t == 3 then rig.hold = nil end
                local st = state(player)
                for _, e in ipairs(Isaac.GetRoomEntities()) do
                    if e.Type == EntityType.ENTITY_TEAR or (e.Type == EntityType.ENTITY_EFFECT and e.Variant == EffectVariant.BRIMSTONE_BALL) then e:Remove() end
                end
                return ctx.t > 20 and st ~= nil and st.phase == "hand"
            end, 140, "back in hand")
        end
        plan.note(name, function(_, ctx) return table.concat(ctx.rows, " ") end)
    end
    plan.act(function(player, ctx) if ctx.held then player:RemoveCollectible(ctx.held) end end)
end)

-- Every Forgotten synergy and the combinations a run meets, each through a
-- swing and a full charged throw or lob, planted and called back (user: "그럼
-- 우리 시너지 관련해서 빡세게 테스트 ㄱㄱ"): nothing the hammer must never do
-- happens. "own:KEY" is one of this mod's items.
local MATRIX = {
    { "NOTHING" }, { "BRIMSTONE" }, { "TECHNOLOGY" }, { "TECH_X" }, { "TECHNOLOGY_2" }, { "TECHNOLOGY_ZERO" },
    { "MOMS_KNIFE" }, { "EPIC_FETUS" }, { "DR_FETUS" }, { "IPECAC" }, { "LUDOVICO_TECHNIQUE" }, { "MONSTROS_LUNG" },
    { "CHOCOLATE_MILK" }, { "CURSED_EYE" }, { "JACOBS_LADDER" }, { "HAEMOLACRIA" },
    { "SPIRIT_SWORD" }, { "TRACTOR_BEAM" }, { "NEPTUNUS" }, { "INNER_EYE" }, { "MUTANT_SPIDER" },
    { "own:WAVE" }, { "own:LANDMINE" },
    { "BRIMSTONE", "own:WAVE" }, { "BRIMSTONE", "EPIC_FETUS" }, { "BRIMSTONE", "TECHNOLOGY" },
    { "BRIMSTONE", "MOMS_KNIFE" }, { "BRIMSTONE", "LUDOVICO_TECHNIQUE" }, { "BRIMSTONE", "INNER_EYE" },
    { "BRIMSTONE", "TECH_X" }, { "BRIMSTONE", "MONSTROS_LUNG" }, { "BRIMSTONE", "CHOCOLATE_MILK" },
    { "EPIC_FETUS", "own:WAVE" }, { "EPIC_FETUS", "INNER_EYE" }, { "EPIC_FETUS", "MOMS_KNIFE" },
    { "EPIC_FETUS", "DR_FETUS" }, { "own:WAVE", "INNER_EYE" }, { "own:WAVE", "TECHNOLOGY" },
    { "own:WAVE", "MOMS_KNIFE" }, { "own:WAVE", "LUDOVICO_TECHNIQUE" },
    { "EPIC_FETUS", "LUDOVICO_TECHNIQUE", "BRIMSTONE" }, { "own:WAVE", "BRIMSTONE", "INNER_EYE" },
    { "MONSTROS_LUNG", "own:WAVE" }, { "CURSED_EYE", "own:WAVE" }, { "EPIC_FETUS", "MONSTROS_LUNG" },
    { "MONSTROS_LUNG", "INNER_EYE" },
}
local function matrixItem(name)
    local own = name:match("^own:(.+)$")
    if own then
        local row = ConchBlessing.ItemData[own]
        return row and row.id and row.id > 0 and row.id or nil
    end
    local id = CollectibleType["COLLECTIBLE_" .. name]
    return id and id > 0 and id or nil
end
local function clearShots(player)
    local hash = GetPtrHash(player)
    for _, e in ipairs(Isaac.GetRoomEntities()) do
        local spawner = e.SpawnerEntity
        local mine = spawner and GetPtrHash(spawner) == hash
        if e.Type == EntityType.ENTITY_BOMB or e.Type == EntityType.ENTITY_LASER
            or (mine and (e.Type == EntityType.ENTITY_TEAR or e.Type == EntityType.ENTITY_EFFECT)) then
            e:Remove()
        end
    end
end
local function matrixPlan(plan, id, combos)
    setup(plan, id)
    for i, combo in ipairs(combos) do
        local label = table.concat(combo, "+")
        local name = "dummy" .. i
        plan.act(function(player, ctx)
            for _, held in ipairs(ctx.matrixHeld or {}) do player:RemoveCollectible(held) end
            ctx.matrixHeld, ctx.missing = {}, {}
            local last = ctx.lastDummy and npcOf(ctx, ctx.lastDummy)
            if last then last:Remove() end
            clearShots(player)
            for _, item in ipairs(combo) do
                if item ~= "NOTHING" then
                    local itemId = matrixItem(item)
                    if itemId then
                        player:AddCollectible(itemId, 0, false)
                        ctx.matrixHeld[#ctx.matrixHeld + 1] = itemId
                    else
                        ctx.missing[#ctx.missing + 1] = item
                    end
                end
            end
            player.Luck = -10
            place(player)
        end)
        plan.wait(8)
        plan.act(function(player, ctx)
            place(player)
            -- The swing stays 8 px out and grows with range (`swingGrow`), reaching
            -- 8 + 64 x its growth out, so a dummy 8 + 0.15 px per TearRange over 260
            -- out (where the engine alone would push the swing) is inside it.
            enemy(player, ctx, name, Vector(math.max(36, 8 + 0.15 * (player.TearRange - 260)), 0))
            ctx.lastDummy = name
        end)
        ready(plan, { name })
        plan.act(function(player, ctx)
            ctx.t, ctx.from, ctx.made0, ctx.could, ctx.swung = 0, Game():GetFrameCount(), knivesMade, player:CanShoot(), false
            ctx.rocketsShown, ctx.phases, ctx.plantedAt, ctx.pressed = 0, {}, nil, false
            ctx.strayTears, ctx.strayBalls, ctx.strayBombs = {}, {}, {}
            rig.hold = RIGHT
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            -- held until the swing shows (a press inside the fire delay, up to 21 updates for the bone, waits)
            local _, hitboxes = clubs(player)
            if #hitboxes > 0 then ctx.swung = true end
            -- an item that charges the bone swings on the release: let go well
            -- before the throw's hold (12) so the press stays a tap
            local st = state(player)
            if ctx.swung or ctx.t > 24 or (st and st.chargeMode and ctx.t >= 6) then rig.hold = nil end
            strays(player, ctx)
            player.Velocity = Vector.Zero
            hold(player, ctx, { name })
            return ctx.t >= 30
        end, 31, label .. ": a swing")
        plan.act(function(player, ctx)
            ctx.swingHits = #hitsOn(name, ctx.from)
            ctx.tapStrays = { strayCount(ctx) }
            local dummy = npcOf(ctx, name)
            if dummy then dummy.Position = player.Position + Vector(0, 120) end
            ctx.enemies[name].offset = Vector(0, 120) -- out of the throw's way, still in the room
            ctx.t = 0
            rig.hold = RIGHT
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            hold(player, ctx, { name })
            if ctx.t == 70 then rig.hold = nil end
            strays(player, ctx)
            local st = state(player)
            local phase = st and st.phase or "?"
            if ctx.phases[#ctx.phases] ~= phase then ctx.phases[#ctx.phases + 1] = phase end
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.SMALL_ROCKET)) do
                if e.Visible then ctx.rocketsShown = ctx.rocketsShown + 1 end
            end
            if phase == "planted" and not ctx.plantedAt then ctx.plantedAt = ctx.t end
            if ctx.plantedAt and ctx.t == ctx.plantedAt + 20 then rig.hold = RIGHT; ctx.pressed = true end
            if ctx.plantedAt and ctx.t == ctx.plantedAt + 22 then rig.hold = nil end
            return ctx.t >= 120 and phase == "hand" and (not ctx.plantedAt or ctx.pressed)
        end, 320, label .. ": a charged throw, planted and called back")
        -- With Mom's Knife held the engine's own knives are its synergies (Epic
        -- Fetus's landing throws a ring of them), not the club's.
        local withKnife, withTear = false, false
        for _, item in ipairs(combo) do
            if item == "MOMS_KNIFE" then withKnife = true end
            if item == "LUDOVICO_TECHNIQUE" then withTear = true end -- its one tear stays, an electric orb
            -- a swing's blood burst, one of the synergies on top of the swing (docs/items/mjolnir.md)
            if item == "HAEMOLACRIA" then withTear = true end
        end
        plan.check(label .. ": a tap swings and hits, a charge throws and plants, the hammer back in hand, no stray knife, rocket, tear, Brimstone ball or bomb",
            function(player, ctx)
            if #ctx.missing > 0 then return true, "no such item " .. table.concat(ctx.missing, ",") end
            local st = state(player)
            local k = clubs(player)[1]
            local knives = knivesMade - ctx.made0
            local weapons = weaponsOn(player)
            local home = st ~= nil and st.phase == "hand" and k ~= nil and k.Visible and not k:IsFlying()
            local planted = table.concat(ctx.phases, ">"):find("planted", 1, true) ~= nil
            local tears, balls, bombs = strayCount(ctx)
            local ok = (knives == 0 or withKnife) and ctx.rocketsShown == 0 and home and player:CanShoot() == ctx.could
                and weapons == "BONE" and ctx.swingHits >= 1 and planted and (tears == 0 or withTear) and balls == 0
                and bombs == 0
            local tap = ctx.tapStrays or { 0, 0 }
            return ok, string.format("phases %s, knives %d, rockets shown %d, tears %d (tap %d) [%s], balls %d (tap %d), bombs %d, home %s, can shoot %s, weapons %s, swing hits %d",
                table.concat(ctx.phases, ">"), knives, ctx.rocketsShown, tears, tap[1], strayList(ctx), balls, tap[2],
                bombs, tostring(home), tostring(player:CanShoot()), weapons, ctx.swingHits)
        end)
    end
    plan.act(function(player, ctx)
        for _, held in ipairs(ctx.matrixHeld or {}) do player:RemoveCollectible(held) end
        ctx.matrixHeld = {}
        clearShots(player)
    end)
end
-- The synergy lines for the items whose charged attack becomes the throw and
-- for what rides on the swing and throw: each is a row here.
-- Brimstone, Cursed Eye and Chocolate Milk are EID overrides (their charged
-- attack gone, the charge the throw): their rows here show it.
S.add("MJOLNIR", "matrix", {}, function(plan, id) matrixPlan(plan, id, MATRIX) end, { "technology", "tech_x",
    "technology_2", "ipecac", "jacobs_ladder", "haemolacria", "moms_knife" })
-- Switching the charge to another direction (user: "차징중에 다른키로
-- 차징(왼쪽누르고있다가 왼쪽 누른상태로 오른쪽키 누르고 왼쪽키 때기)이 전환이
-- 안되는거같은데"): hold left 20 updates, then left and right 6, then right
-- alone 20, then let go; each update the shooting input, phase, hold, aim,
-- spin and the club's flight, and where the hammer planted.
S.add("MJOLNIR", "switch", { core = true }, function(plan, id)
    setup(plan, id)
    for _, combo in ipairs({ {}, { "BRIMSTONE" } }) do
        local label = #combo == 0 and "plain" or table.concat(combo, "+")
        plan.act(function(player, ctx)
            for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end
            ctx.helds = {}
            for _, name in ipairs(combo) do
                local itemId = CollectibleType["COLLECTIBLE_" .. name]
                player:AddCollectible(itemId, 0, false)
                ctx.helds[#ctx.helds + 1] = itemId
            end
            place(player)
        end)
        plan.wait(20)
        plan.act(function(player, ctx)
            ctx.t, ctx.rows, ctx.start, ctx.last, ctx.leftAt = 0, {}, Vector(player.Position.X, player.Position.Y), nil, nil
            rig.hold, rig.hold2 = LEFT, nil
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            if ctx.t == 21 then rig.hold2 = RIGHT end
            if ctx.t == 27 then rig.hold, rig.hold2 = RIGHT, nil end
            if ctx.t == 47 then rig.hold = nil end
            local st = state(player)
            local k = clubs(player)[1]
            local aim = player:GetShootingInput()
            local body = string.format("in%.0f,%.0f %s aim%s%s%s%s", aim.X, aim.Y, tostring(st and st.phase),
                st and st.aim and string.format("%.0f,%.0f", st.aim.X, st.aim.Y) or "-",
                st and st.spinAt and " spin" or "", k and k:IsFlying() and " fly" or "",
                st and st.locked and " lock" or "")
            if st and st.phase ~= "hand" and not ctx.leftAt then ctx.leftAt = ctx.t end
            if body ~= ctx.last then
                ctx.rows[#ctx.rows + 1] = string.format("%d h%s %s", ctx.t, tostring(st and st.hold), body)
                ctx.last = body
            end
            return ctx.t >= 80
        end, 81, label .. ": left, both, right")
        plan.check(label .. ": held through both keys, the charge goes on and is thrown the way of the last pressed",
            function(player, ctx)
            local st = state(player)
            local spot = plantedSpot(st)
            local dx, dy = spot and spot.X - ctx.start.X or 0, spot and spot.Y - ctx.start.Y or 0
            return spot ~= nil and dx > 40 and math.abs(dy) < 30 and (ctx.leftAt or 0) >= 47,
                string.format("left the hand at %s, planted %.0f,%.0f from the start; %s", tostring(ctx.leftAt), dx, dy,
                    table.concat(ctx.rows, " | "))
        end)
        plan.act(function(_, ctx) ctx.t = 0 end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            local st = state(player)
            rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
            return st ~= nil and st.phase == "hand" and ctx.t > 10
        end, 200, label .. ": back in hand")
    end
    plan.act(function(player, ctx) for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end end)
end)

local Profiler = require("scripts.dev.callback_profiler")
-- Render frame times, measured between MC_POST_RENDER calls while `rig.timing`.
local renderTimes = { last = nil, list = nil }
ConchBlessing:AddCallback(ModCallbacks.MC_POST_RENDER, function()
    if not renderTimes.list then renderTimes.last = nil return end
    local now = Isaac.GetTime()
    if renderTimes.last then renderTimes.list[#renderTimes.list + 1] = now - renderTimes.last end
    renderTimes.last = now
end)
local function frameStats(list)
    local total, worst = 0, 0
    for _, ms in ipairs(list or {}) do total, worst = total + ms, math.max(worst, ms) end
    local n = math.max(1, #(list or {}))
    return string.format("%.1f ms avg, %d worst over %d frames", total / n, worst, #(list or {}))
end

-- Probe: lag with many planted hammers (user: "렉 개선할 방법 없나? 렉이 좀 심하게
-- 걸리는데?"): the render frame time with nothing planted, then with one, 14
-- (Monstro's Lung) and 28 (Lung and Incubus) hammers planted round 6 enemies.
S.add("MJOLNIR", "lag", { probe = true }, function(plan, id)
    setup(plan, id)
    for _, combo in ipairs({ {}, { "MONSTROS_LUNG" }, { "MONSTROS_LUNG", "INCUBUS" } }) do
        local label = #combo == 0 and "one hammer" or table.concat(combo, "+")
        plan.act(function(player, ctx)
            for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end
            ctx.helds = {}
            for _, name in ipairs(combo) do
                local itemId = CollectibleType["COLLECTIBLE_" .. name]
                player:AddCollectible(itemId, 0, false)
                ctx.helds[#ctx.helds + 1] = itemId
            end
            place(player)
        end)
        plan.wait(20)
        plan.act(function(player, ctx)
            for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
            ctx.names = {}
            for i = 1, 6 do
                local name = "lag" .. i
                enemy(player, ctx, name, Vector(60 + 15 * i, (i % 3 - 1) * 30))
                ctx.names[#ctx.names + 1] = name
            end
            renderTimes.list = {}
        end)
        plan.wait(60)
        plan.act(function(player, ctx)
            ctx.idle = frameStats(renderTimes.list)
            renderTimes.list = nil
            ctx.t = 0
            rig.hold = RIGHT
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            hold(player, ctx, ctx.names)
            if ctx.t == 40 then rig.hold = nil end
            -- full detail first (as before the cut), then the cut
            local data = ConchBlessing.mjolnir.data
            if ctx.t == 70 then ctx.full = data.detailFull; data.detailFull = 1e9; renderTimes.list = {} end
            if ctx.t == 130 then
                ctx.fullStats = frameStats(renderTimes.list); data.detailFull = ctx.full; renderTimes.list = {}
                if Profiler.available() then Profiler.start() end
            end
            return ctx.t >= 190
        end, 191, label .. ": planted for two seconds")
        plan.note(label, function(player, ctx)
            local st = state(player)
            local stats = frameStats(renderTimes.list)
            renderTimes.list = nil
            local parts = {}
            if Profiler.available() then
                Profiler.stop()
                local top = Profiler.report(6)
                for _, row in ipairs(top) do parts[#parts + 1] = string.format("%s %.2fms/%d", row.label, row.ms / 60, row.calls) end
            end
            return string.format("idle %s | planted %d+%d pets: full detail %s, cut %s | per update: %s", ctx.idle,
                #spotsOf(st), #hammersOf(st), tostring(ctx.fullStats), stats,
                table.concat(parts, " | "))
        end)
        plan.act(function(_, ctx) ctx.t = 0 end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            local st = state(player)
            rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
            return st ~= nil and st.phase == "hand" and not st.hammers and ctx.t > 10
        end, 300, label .. ": back in hand")
    end
    plan.act(function(player, ctx) for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end end)
end)

-- Probe: what Epic Fetus's rocket deals, thrown by the bone with Mjolnir and
-- without it, to an enemy where it lands: every hit with its flags, and the
-- bone rocket's CollisionDamage (a spawned small rocket only sits there).
local rocketHits = nil
if ModCallbacks.MC_ENTITY_TAKE_DMG then
    ConchBlessing:AddCallback(ModCallbacks.MC_ENTITY_TAKE_DMG, function(_, entity, amount, flags, source)
        if not rocketHits or not entity:IsActiveEnemy(false) then return end
        rocketHits[#rocketHits + 1] = string.format("%.1f flags %d from %s.%s", amount, flags,
            tostring(source and source.Type), tostring(source and source.Variant))
    end)
end
S.add("MJOLNIR", "rocket", { probe = true }, function(plan, id)
    setup(plan, id)
    for _, row in ipairs({ {}, { more = true }, { bare = true } }) do
        local bare = row.bare
        local label = bare and "Epic Fetus alone" or "Epic Fetus with Mjolnir" .. (row.more and " and Cricket's Head" or "")
        plan.act(function(player, ctx)
            if row.more then player:AddCollectible(CollectibleType.COLLECTIBLE_CRICKETS_HEAD, 0, false) end
            if bare and player:HasCollectible(CollectibleType.COLLECTIBLE_CRICKETS_HEAD) then
                player:RemoveCollectible(CollectibleType.COLLECTIBLE_CRICKETS_HEAD)
            end
            if bare and player:HasCollectible(id) then player:RemoveCollectible(id) end
            if not player:HasCollectible(CollectibleType.COLLECTIBLE_EPIC_FETUS) then
                player:AddCollectible(CollectibleType.COLLECTIBLE_EPIC_FETUS, 0, false)
            end
            place(player)
        end)
        plan.wait(20)
        plan.act(function(player, ctx)
            for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
            local npc = enemy(player, ctx, "spot", Vector(440, 0))
            npc.HitPoints, npc.MaxHitPoints = 1000, 1000
            ctx.t, ctx.dmg = 0, nil
            rocketHits = {}
            rig.hold = RIGHT
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            local npc = npcOf(ctx, "spot")
            if npc then npc.Position, npc.Velocity = player.Position + Vector(440, 0), Vector.Zero end
            if ctx.t == 40 then rig.hold = nil end
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.SMALL_ROCKET)) do
                if e.FrameCount > 2 then ctx.dmg = string.format("%.1f", e.CollisionDamage) end
            end
            return ctx.t >= 100
        end, 101, label)
        plan.note(label, function(player, ctx)
            local hits = table.concat(rocketHits, ", ")
            rocketHits = nil
            return string.format("damage %.2f; rocket CollisionDamage %s; hits: %s", player.Damage, tostring(ctx.dmg), hits)
        end)
        plan.act(function(_, ctx) ctx.t = 0 end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            local st = state(player)
            rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
            return bare or (st ~= nil and st.phase == "hand" and ctx.t > 10)
        end, 200, label .. ": back in hand")
    end
    plan.act(function(player)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_EPIC_FETUS)
        if not player:HasCollectible(id) then player:AddCollectible(id, 0, false) end
    end)
end)

-- Measure the actual clubs' attack flags when the weapon swings, including
-- the engine's separate swing hitboxes.
S.add("MJOLNIR", "terrainflags", { probe = true }, function(plan, id)
    setup(plan, id)
    for _, key in ipairs({ "TERRA", "SULFURIC_ACID", "IPECAC" }) do
        plan.act(function(player, ctx)
            if ctx.item then player:RemoveCollectible(ctx.item) end
            ctx.item = CollectibleType["COLLECTIBLE_" .. key]
            player:AddCollectible(ctx.item, 0, false)
            ctx.flags, ctx.t = {}, 0
        end)
        plan.wait(5)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            rig.hold = ctx.t % 30 < 5 and RIGHT or nil
            for _, entity in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
                local k = entity:ToKnife()
                local row = tostring(k.SubType) .. ":" .. tostring(k.TearFlags)
                ctx.flags[row] = (ctx.flags[row] or 0) + 1
            end
            return ctx.t >= 180
        end, 181, key)
        plan.act(function() rig.hold = nil end)
        plan.note(key, function(_, ctx)
            local rows = {}
            for k, n in pairs(ctx.flags) do rows[#rows + 1] = k .. "=" .. n end
            table.sort(rows)
            return table.concat(rows, " | ")
        end)
    end
    plan.act(function(player, ctx) if ctx.item then player:RemoveCollectible(ctx.item) end end)
end)
S.rows[#S.rows].manual = true

-- A real attack must reach the obstacle. An item being held is not proof of
-- its rolled acid effect, and an untouched control rock must remain intact.
S.add("MJOLNIR", "terrain", { core = true }, function(plan, id)
    setup(plan, id)
    local function intact(index)
        local rock = Game():GetRoom():GetGridEntity(index)
        return rock ~= nil and rock:GetType() == GridEntityType.GRID_ROCK and rock.State < 2
    end
    local function fixture(player, ctx, offset)
        local room = Game():GetRoom()
        if ctx.rock then room:RemoveGridEntity(ctx.rock, 0, false) end
        place(player)
        ctx.rock = room:GetGridIndex(player.Position + offset)
        room:RemoveGridEntity(ctx.rock, 0, false)
        ctx.t = 0
    end
    local function requireRock(label)
        -- Removal is committed on a later update; spawning into the same
        -- grid cell in that update can silently leave no fixture.
        plan.wait(3)
        plan.act(function(_, ctx)
            Isaac.GridSpawn(GridEntityType.GRID_ROCK, 0, Game():GetRoom():GetGridPosition(ctx.rock), true)
        end)
        plan.wait(3)
        plan.require(label .. ": the fixture is an intact rock", function(_, ctx)
            return intact(ctx.rock), "rock index " .. tostring(ctx.rock)
        end)
    end
    for _, key in ipairs({ "base", "TERRA", "SULFURIC_ACID", "IPECAC", "removed" }) do
        plan.act(function(player, ctx)
            if ctx.item then player:RemoveCollectible(ctx.item); ctx.item = nil end
            if key ~= "base" and key ~= "removed" then
                ctx.item = CollectibleType["COLLECTIBLE_" .. key]
                player:AddCollectible(ctx.item, 0, false)
            end
            fixture(player, ctx, Vector(50, 0))
        end)
        requireRock(key)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            rig.hold = ctx.t % 30 < 5 and RIGHT or nil
            return not intact(ctx.rock) or ctx.t >= (key == "SULFURIC_ACID" and 900 or 120)
        end, 901, key .. " swings into the rock")
        plan.act(function() rig.hold = nil end)
        plan.check(key .. ": only terrain-capable attacks break the rock", function(_, ctx)
            local broken = not intact(ctx.rock)
            return broken == (key ~= "base" and key ~= "removed"), string.format("broken=%s after %d updates", tostring(broken), ctx.t)
        end)
        plan.wait(22)
    end

    plan.act(function(player, ctx)
        ctx.item = CollectibleType.COLLECTIBLE_TERRA
        player:AddCollectible(ctx.item, 0, false)
        fixture(player, ctx, Vector(155, 0))
    end)
    requireRock("throw")
    plan.act(function() rig.hold = RIGHT end)
    plan.wait(75)
    plan.act(function() rig.hold = nil end)
    plan.waitUntil(function(player)
        local st = state(player)
        return st and st.phase == "planted"
    end, 90, "hammer planted")
    plan.check("the flying hammer breaks the distant rock", function(_, ctx)
        return not intact(ctx.rock), "rock index " .. tostring(ctx.rock)
    end)
    plan.act(function(player, ctx)
        fixture(player, ctx, Vector(115, 0))
    end)
    requireRock("recall")
    plan.act(function() rig.hold = RIGHT end)
    plan.wait(3)
    plan.act(function() rig.hold = nil end)
    plan.waitUntil(function(player)
        local st = state(player)
        return st and st.phase == "hand"
    end, 100, "hammer caught")
    plan.check("the returning hammer breaks a rock laid after its throw", function(_, ctx)
        return not intact(ctx.rock), "rock index " .. tostring(ctx.rock)
    end)

    plan.act(function(player, ctx)
        fixture(player, ctx, Vector(-50, 0))
        ctx.spun = false
    end)
    requireRock("spin")
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        rig.hold = RIGHT
        local st = state(player)
        ctx.spun = ctx.spun or (st and st.spinAt ~= nil)
        return ctx.t >= 45
    end, 46, "charge and spin over the rock behind the player")
    plan.check("the spinning hammer breaks the rear rock", function(_, ctx)
        return ctx.spun and not intact(ctx.rock), "spin=" .. tostring(ctx.spun) .. " rock=" .. tostring(intact(ctx.rock))
    end)
    plan.act(function() rig.hold = nil end)
    plan.waitUntil(function(player) local st = state(player); return st and st.phase == "planted" end, 100, "spin release plants")
    plan.act(function() rig.hold = RIGHT end)
    plan.wait(3)
    plan.act(function() rig.hold = nil end)
    plan.waitUntil(function(player) local st = state(player); return st and st.phase == "hand" end, 100, "spin release caught")

    plan.act(function(player, ctx)
        Game():GetRoom():RemoveGridEntity(ctx.rock, 0, false)
        player:RemoveCollectible(ctx.item); ctx.item = nil
    end)
    plan.require("a real normal room beside a secret room exists", function(_, ctx)
        local level = Game():GetLevel()
        local rooms = level:GetRooms()
        for i = 0, rooms.Size - 1 do
            local desc = rooms:Get(i)
            if desc and desc.Data and desc.Data.Type == RoomType.ROOM_SECRET and desc.GridIndex >= 0 then
                for _, index in ipairs(LevelRooms.neighborsOf(level, desc.SafeGridIndex)) do
                    local other = LevelRooms.roomAt(level, index)
                    if other and other.Data.Type == RoomType.ROOM_DEFAULT then
                        ctx.adjacent = other.SafeGridIndex
                        return true, "room " .. ctx.adjacent
                    end
                end
            end
        end
        return nil, "no normal room adjoining a secret room"
    end)
    plan.act(function(player, ctx)
        Game():StartRoomTransition(ctx.adjacent, Direction.NO_DIRECTION, RoomTransitionAnim.FADE, player, 0)
    end)
    plan.waitUntil(function(_, ctx)
        return Game():GetLevel():GetCurrentRoomDesc().SafeGridIndex == ctx.adjacent and RoomTransition.GetTransitionMode() == 0
    end, 240, "arrive at the adjacent room")
    plan.act(function(player, ctx)
        local room = Game():GetRoom()
        for _, entity in ipairs(Isaac.GetRoomEntities()) do
            if entity:IsEnemy() or entity:IsActiveEnemy(true) then entity:Remove() end
        end
        for slot = 0, 7 do
            local door = room:GetDoor(slot)
            if door and door.TargetRoomType == RoomType.ROOM_SECRET and not door:IsOpen() then
                ctx.door = slot
                local toward = door.Position - room:GetCenterPos()
                local x = math.abs(toward.X) > math.abs(toward.Y)
                ctx.direction = x and (toward.X < 0 and LEFT or RIGHT) or (toward.Y < 0 and ButtonAction.ACTION_SHOOTUP or ButtonAction.ACTION_SHOOTDOWN)
                local axis = x and Vector(toward.X < 0 and -1 or 1, 0) or Vector(0, toward.Y < 0 and -1 or 1)
                ctx.doorSpot = door.Position - axis * 60
                player.Position, player.Velocity = ctx.doorSpot, Vector.Zero
                break
            end
        end
    end)
    plan.require("the native secret entrance is concealed", function(_, ctx)
        return ctx.door ~= nil or nil, "slot " .. tostring(ctx.door)
    end)
    for _, enabled in ipairs({ false, true }) do
        plan.act(function(player, ctx)
            if enabled then player:AddCollectible(CollectibleType.COLLECTIBLE_TERRA, 0, false) end
            ctx.t = 0
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Position, player.Velocity = ctx.doorSpot, Vector.Zero
            rig.hold = ctx.t % 30 < 5 and ctx.direction or nil
            local door = Game():GetRoom():GetDoor(ctx.door)
            return (door and door:IsOpen()) or ctx.t >= 150
        end, 151, "strike the native secret wall")
        plan.act(function() rig.hold = nil end)
        plan.check(enabled and "Terra opens the actual secret entrance" or "base hammer leaves the actual secret entrance closed", function(_, ctx)
            local door = Game():GetRoom():GetDoor(ctx.door)
            return door ~= nil and door:IsOpen() == enabled, "slot " .. ctx.door .. " open=" .. tostring(door and door:IsOpen())
        end)
        plan.wait(22)
    end
end, { "terra", "sulfuric_acid" })

-- Fires, TNT and poop (user: "망치가 눈물, 불 끌수있게해주고 tnt?도 상호작용할수있게해줘"):
-- for each attack, a fireplace and a poop (and, away from the holder, TNT) on
-- its way; their state before and after. Swing and plain throw are the
-- engine's club, the drawn throw (Brimstone) and the spin ours.
S.add("MJOLNIR", "world", { probe = true }, function(plan, id)
    setup(plan, id)
    local function V(t) return Vector(t[1], t[2]) end
    local function gridAt(player, offset)
        local room = Game():GetRoom()
        local index = room:GetGridIndex(player.Position + offset)
        return index, room:GetGridPosition(index)
    end
    local function look(ctx)
        local room = Game():GetRoom()
        local fire = ctx.fire and ctx.fire.Ref
        local function grid(index)
            local g = index and room:GetGridEntity(index)
            return g and string.format("%d/%d", g:GetType(), g.State) or "none"
        end
        return string.format("fire %s, TNT %s, poop %s", fire and fire:Exists() and string.format("%.1f", fire.HitPoints) or "gone",
            grid(ctx.tnt), grid(ctx.poop))
    end
    for _, row in ipairs({
        { label = "swing", hold = 6, fire = { 36, 0 }, poop = { 40, 40 } },
        { label = "plain throw", hold = 50, fire = { 70, 0 }, poop = { 150, 0 }, tnt = { 110, 0 } },
        { label = "drawn throw (Brimstone)", item = "BRIMSTONE", hold = 50, fire = { 70, 0 }, poop = { 150, 0 },
            tnt = { 110, 0 } },
        { label = "spin", hold = 40, release = true, fire = { 0, 56 }, poop = { 0, -56 } },
    }) do
        plan.act(function(player, ctx)
            if ctx.held then player:RemoveCollectible(ctx.held); ctx.held = nil end
            if row.item then
                ctx.held = CollectibleType["COLLECTIBLE_" .. row.item]
                player:AddCollectible(ctx.held, 0, false)
            end
            place(player)
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_FIREPLACE)) do e:Remove() end
            local room = Game():GetRoom()
            for _, name in ipairs({ "tnt", "poop" }) do
                if ctx[name] then room:RemoveGridEntity(ctx[name], 0, false) end
                ctx[name] = nil
            end
        end)
        plan.wait(4)
        plan.act(function(player, ctx)
            local fire = Isaac.Spawn(EntityType.ENTITY_FIREPLACE, 0, 0, player.Position + V(row.fire), Vector.Zero, nil)
            ctx.fire = EntityPtr(fire)
            local index, pos = gridAt(player, V(row.poop))
            ctx.poop = Isaac.GridSpawn(GridEntityType.GRID_POOP, 0, pos, true) and index or nil
            if row.tnt then
                index, pos = gridAt(player, V(row.tnt))
                ctx.tnt = Isaac.GridSpawn(GridEntityType.GRID_TNT, 0, pos, true) and index or nil
            end
        end)
        plan.wait(10)
        plan.act(function(player, ctx) ctx.before = look(ctx); ctx.t = 0; rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            if ctx.t == row.hold then rig.hold = nil end
            return ctx.t >= row.hold + 40
        end, row.hold + 41, row.label)
        plan.note(row.label, function(_, ctx) return "before " .. ctx.before .. " | after " .. look(ctx) end)
        plan.act(function(_, ctx) ctx.t = 0 end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            local st = state(player)
            rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
            return st ~= nil and st.phase == "hand" and ctx.t > 10
        end, 200, row.label .. ": back in hand")
    end
    plan.act(function(player, ctx) if ctx.held then player:RemoveCollectible(ctx.held) end end)
end)

-- Soy Milk with a charge item (user: "soy milk 먹고 몬폐먹고 하면 눈물이 바로나가네"):
-- the item's charge fills within a tap, so it fired on letting go before the
-- throw locked; now taps of 4, 8 and 11 updates and a hold of 40 fire none of
-- its tears or balls, and the hold throws (Monstro's Lung: its burst).
S.add("MJOLNIR", "soy", { core = true }, function(plan, id)
    setup(plan, id)
    for _, set in ipairs({ { "SOY_MILK", "MONSTROS_LUNG" }, { "SOY_MILK", "BRIMSTONE" }, { "ALMOND_MILK", "MONSTROS_LUNG" } }) do
        local label = table.concat(set, "+")
        plan.act(function(player, ctx)
            for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end
            ctx.helds = {}
            for _, name in ipairs(set) do
                local itemId = CollectibleType["COLLECTIBLE_" .. name]
                player:AddCollectible(itemId, 0, false)
                ctx.helds[#ctx.helds + 1] = itemId
            end
            place(player)
            clearShots(player)
        end)
        plan.wait(15)
        for _, press in ipairs({ 4, 8, 11, 40 }) do
            plan.act(function(_, ctx) ctx.t, ctx.strayTears, ctx.strayBalls, ctx.planted = 0, {}, {}, 0; rig.hold = RIGHT end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                player.Velocity = Vector.Zero
                if ctx.t == press then rig.hold = nil end
                strays(player, ctx)
                local st = state(player)
                ctx.planted = math.max(ctx.planted, #spotsOf(st))
                return ctx.t >= press + 45
            end, press + 46, label .. ": held " .. press)
            plan.check(string.format("%s: held %d, no tears or balls%s", label, press, press == 40 and ", the throw plants" or ""),
                function(_, ctx)
                    local tears, balls = strayCount(ctx)
                    local thrown = press < 40 or ctx.planted > 0
                    return tears == 0 and balls == 0 and thrown,
                        string.format("tears %d [%s], balls %d, planted %d", tears, strayList(ctx), balls, ctx.planted)
                end)
            plan.act(function(_, ctx) ctx.t = 0 end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                local st = state(player)
                rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
                return st ~= nil and st.phase == "hand" and player:CanShoot() and ctx.t > 10
            end, 240, label .. ": back in hand")
        end
    end
    plan.act(function(player, ctx) for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end end)
end)

-- 평타 넉백 (user: "기본넉백 넣어줘 평타에"): a tap's swing at an enemy beside the
-- holder pushes it away.
S.add("MJOLNIR", "knock", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx)
        local npc = enemy(player, ctx, "near", Vector(34, 0))
        npc.HitPoints, npc.MaxHitPoints = 500, 500
    end)
    plan.wait(4)
    plan.act(function(player, ctx)
        local npc = npcOf(ctx, "near")
        if npc then npc.Position, npc.Velocity = player.Position + Vector(34, 0), Vector.Zero end
        ctx.t, ctx.far = 0, 0
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 4 then rig.hold = nil end
        local npc = npcOf(ctx, "near")
        if npc then ctx.far = math.max(ctx.far, npc.Position.X - player.Position.X - 34) end
        return ctx.t >= 20
    end, 21, "a tap")
    plan.check("the swing pushed the enemy away", function(_, ctx)
        return ctx.far >= 10, string.format("moved %.1f px away", ctx.far)
    end)
end)

-- Probe: our charge bar beside the engine's (user: "차지바가 계속 사라지는 문제도있네"):
-- the plain bone's charge shows the engine's bar, with ours drawn too at
-- `chargeBarOffset`; then Brimstone's charge, ours alone. Recorded with gdigrab
-- to line the two up (docs/rules/testing.md).
S.add("MJOLNIR", "chargebar", { probe = true }, function(plan, id)
    setup(plan, id)
    for _, set in ipairs({ "NOTHING", "BRIMSTONE" }) do
        plan.act(function(player, ctx)
            if ctx.held then player:RemoveCollectible(ctx.held) end
            ctx.held = set ~= "NOTHING" and CollectibleType["COLLECTIBLE_" .. set] or nil
            if ctx.held then player:AddCollectible(ctx.held, 0, false) end
            place(player)
            ConchBlessing.mjolnir._test.setBarAlways(set == "NOTHING")
        end)
        plan.wait(30)
        plan.act(function(_, ctx) ctx.t = 0; rig.hold = ButtonAction.ACTION_SHOOTDOWN end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            if ctx.t == 90 then rig.hold = nil end
            return ctx.t >= 100
        end, 101, set .. ": held 90")
        plan.note(set, function(player)
            local at = Isaac.WorldToScreen(player.Position)
            return string.format("player on screen %.0f,%.0f", at.X, at.Y)
        end)
        plan.act(function(_, ctx) ctx.t = 0 end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            local st = state(player)
            rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
            return st ~= nil and st.phase == "hand" and ctx.t > 10
        end, 200, set .. ": back in hand")
    end
    plan.act(function(player, ctx)
        ConchBlessing.mjolnir._test.setBarAlways(false)
        if ctx.held then player:RemoveCollectible(ctx.held) end
    end)
end)

-- Dr. Fetus does nothing with Mjolnir (user: "Dr. Fetus는 일단 무효화해줄수있나?"):
-- the engine still makes its bomb as the charge starts (seen here as it
-- appears, after the module's own callback has run), and none lives on.
local bombsAppeared = {}
local function seeBomb(_, bomb)
    local from = bomb and bomb.SpawnerEntity
    if from and from:ToPlayer() then bombsAppeared[GetPtrHash(bomb)] = true end
end
if ModCallbacks.MC_POST_BOMB_INIT then ConchBlessing:AddCallback(ModCallbacks.MC_POST_BOMB_INIT, seeBomb) end
if ModCallbacks.MC_POST_BOMB_UPDATE then ConchBlessing:AddCallback(ModCallbacks.MC_POST_BOMB_UPDATE, seeBomb) end
S.add("MJOLNIR", "drfetus", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player)
        player:AddCollectible(CollectibleType.COLLECTIBLE_DR_FETUS, 0, false)
        place(player)
        clearShots(player)
    end)
    plan.wait(20)
    plan.act(function(_, ctx)
        for key in pairs(bombsAppeared) do bombsAppeared[key] = nil end
        ctx.t, ctx.strayBombs = 0, {}
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 50 then rig.hold = nil end
        strays(player, ctx)
        local st = state(player)
        if st and st.phase == "planted" and not ctx.plantedAt then ctx.plantedAt = ctx.t end
        rig.hold = (ctx.t < 50 or (ctx.plantedAt and ctx.t - ctx.plantedAt >= 20 and ctx.t - ctx.plantedAt < 22)) and RIGHT or nil
        return ctx.t >= 120 and st ~= nil and st.phase == "hand"
    end, 260, "Dr. Fetus: charged 50, thrown, called back")
    plan.check("Dr. Fetus: its bomb appears with the charge and is taken away, none lives on", function(_, ctx)
        local appeared = 0
        for _ in pairs(bombsAppeared) do appeared = appeared + 1 end
        local _, _, lived = strayCount(ctx)
        return appeared >= 1 and lived == 0, string.format("bombs appeared %d, lived on %d", appeared, lived)
    end)
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_DR_FETUS); clearShots(player) end)
end)

-- Probe: what the throw's charge and distance follow (user: "지금 차징 속도랑
-- 던지는 거리 뭐에비례해? 너무묵직한데"): for the plain bone and a drawn throw
-- (Brimstone), at base fire rate and with Sad Onion x4, the engine's weapon
-- charge at holds of 12..90 and how far a hold of 40 and of 90 plants.
S.add("MJOLNIR", "chargerate", { probe = true }, function(plan, id)
    setup(plan, id)
    local MARKS = { 6, 12, 24, 40, 60, 75, 90 }
    for _, row in ipairs({ { "base" }, { "Sad Onion x4", onion = 4 }, { "Brimstone", brim = true },
        { "Brimstone + Sad Onion x4", brim = true, onion = 4 } }) do
        for _, held in ipairs({ 40, 90 }) do
            local label = row[1] .. ", held " .. held
            plan.act(function(player, ctx)
                while player:GetCollectibleNum(CollectibleType.COLLECTIBLE_SAD_ONION) > (row.onion or 0) do
                    player:RemoveCollectible(CollectibleType.COLLECTIBLE_SAD_ONION)
                end
                while player:GetCollectibleNum(CollectibleType.COLLECTIBLE_SAD_ONION) < (row.onion or 0) do
                    player:AddCollectible(CollectibleType.COLLECTIBLE_SAD_ONION, 0, false)
                end
                local hasBrim = player:HasCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE)
                if row.brim and not hasBrim then player:AddCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE, 0, false) end
                if not row.brim and hasBrim then player:RemoveCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE) end
                place(player)
            end)
            plan.wait(25)
            plan.act(function(player, ctx)
                ctx.t, ctx.charges, ctx.from, ctx.spot, ctx.maxAt, ctx.maxCharge = 0, {}, Vector(player.Position.X, player.Position.Y), nil, nil, 0
                rig.hold = RIGHT
            end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                player.Velocity = Vector.Zero
                local w = type(player.GetWeapon) == "function" and player:GetWeapon(1)
                local c = w and w:GetCharge() or -1
                if c > ctx.maxCharge then ctx.maxCharge, ctx.maxAt = c, ctx.t end
                for _, m in ipairs(MARKS) do if ctx.t == m and m <= held then ctx.charges[#ctx.charges + 1] = m .. ":" .. c end end
                if ctx.t == held then rig.hold = nil end
                local st = state(player)
                if st and st.phase == "planted" and not ctx.spot then
                    local spot = plantedSpot(st)
                    if spot then ctx.spot = Vector(spot.X, spot.Y) end
                end
                return ctx.spot ~= nil or ctx.t > held + 80
            end, held + 81, label)
            plan.note(label, function(player, ctx)
                return string.format("MaxFireDelay %.2f, charge %s, highest %d at %s, planted %.0f px away", player.MaxFireDelay,
                    table.concat(ctx.charges, " "), ctx.maxCharge, tostring(ctx.maxAt),
                    ctx.spot and ctx.spot:Distance(ctx.from) or -1)
            end)
            plan.act(function(_, ctx) ctx.t = 0 end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                local st = state(player)
                rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
                return st ~= nil and st.phase == "hand" and ctx.t > 10
            end, 200, label .. ": back in hand")
        end
    end
    plan.act(function(player)
        while player:GetCollectibleNum(CollectibleType.COLLECTIBLE_SAD_ONION) > 0 do player:RemoveCollectible(CollectibleType.COLLECTIBLE_SAD_ONION) end
        if player:HasCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE) then player:RemoveCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE) end
    end)
end)

-- Probe: swings a second with a fast fire rate (user: "지금 소이밀크 먹으면 연사가
-- 7.5인데 너무느려 버근가?"): base, Sad Onion x4 and Soy Milk, the key held 90
-- updates, then tapped 2 on 2 off and 1 on 1 off for 90; swings counted as the
-- hitbox appears, and whether the hold was taken for an item's charge.
S.add("MJOLNIR", "swingrate", { probe = true }, function(plan, id)
    setup(plan, id)
    local function setItems(player, onion, soy)
        local SO, SOY = CollectibleType.COLLECTIBLE_SAD_ONION, CollectibleType.COLLECTIBLE_SOY_MILK
        while player:GetCollectibleNum(SO) > onion do player:RemoveCollectible(SO) end
        while player:GetCollectibleNum(SO) < onion do player:AddCollectible(SO, 0, false) end
        if soy and not player:HasCollectible(SOY) then player:AddCollectible(SOY, 0, false) end
        if not soy and player:HasCollectible(SOY) then player:RemoveCollectible(SOY) end
    end
    for _, row in ipairs({ { "base", 0, false }, { "Sad Onion x4", 4, false }, { "Soy Milk", 0, true } }) do
        for _, pattern in ipairs({ { "held", 90, 0 }, { "tap 2/2", 2, 2 }, { "tap 1/1", 1, 1 } }) do
            local label = row[1] .. ", " .. pattern[1]
            plan.act(function(player) setItems(player, row[2], row[3]); place(player) end)
            plan.wait(25)
            plan.act(function(_, ctx) ctx.t, ctx.swings, ctx.had, ctx.charge, ctx.throws, ctx.wasOut = 0, 0, false, false, 0, false end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                player.Velocity = Vector.Zero
                local on, off = pattern[2], pattern[3]
                rig.hold = (off == 0 or (ctx.t - 1) % (on + off) < on) and RIGHT or nil
                local k = clubs(player)[1]
                local spr = k and k:GetSprite()
                local frame = spr and spr:GetAnimation():sub(1, 3) == "Swi" and spr:GetFrame() or nil
                if frame and (ctx.had == false or frame < ctx.had) then ctx.swings = ctx.swings + 1 end
                ctx.had = frame or false
                local st = state(player)
                if st and st.chargeMode then ctx.charge = true end
                local out = st ~= nil and st.phase ~= "hand"
                if out and not ctx.wasOut then ctx.throws = ctx.throws + 1 end
                ctx.wasOut = out
                return ctx.t >= 90
            end, 91, label)
            plan.note(label, function(player, ctx)
                return string.format("MaxFireDelay %.2f, swings %d in 90 updates, item charge %s, throws %d", player.MaxFireDelay,
                    ctx.swings, tostring(ctx.charge), ctx.throws)
            end)
            plan.act(function(_, ctx) ctx.t = 0; rig.hold = nil end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                local st = state(player)
                rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
                return st ~= nil and st.phase == "hand" and ctx.t > 20
            end, 240, label .. ": back in hand")
        end
    end
    plan.act(function(player) setItems(player, 0, false) end)
end)

-- Probe: Soy Milk's hold update by update (see `swingrate`): the engine's
-- charge, the swing's hitbox, the phase and whether it was taken for an
-- item's charge, for a tap of 2 and a hold of 20, with and without Soy Milk.
S.add("MJOLNIR", "soytrace", { probe = true }, function(plan, id)
    setup(plan, id)
    for _, soy in ipairs({ false, true }) do
        for _, held in ipairs({ 2, 20 }) do
            local label = (soy and "Soy Milk" or "base") .. ", held " .. held
            plan.act(function(player)
                local SOY = CollectibleType.COLLECTIBLE_SOY_MILK
                if soy and not player:HasCollectible(SOY) then player:AddCollectible(SOY, 0, false) end
                if not soy and player:HasCollectible(SOY) then player:RemoveCollectible(SOY) end
                place(player)
            end)
            plan.wait(30)
            plan.act(function(_, ctx) ctx.t, ctx.rows = 0, {} end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                player.Velocity = Vector.Zero
                rig.hold = ctx.t <= held and RIGHT or nil
                local w = player:GetWeapon(1)
                local _, hitboxes = clubs(player)
                local main = clubs(player)[1]
                local st = state(player)
                ctx.rows[#ctx.rows + 1] = string.format("%d:%s%.0f%s%s%s", ctx.t, ctx.t <= held and "P" or "-", w and w:GetCharge() or -1,
                    #hitboxes > 0 and "H" or "", main and main:IsFlying() and "F" or "", st and st.chargeMode and "C" or "")
                return ctx.t >= held + 14
            end, held + 15, label)
            plan.note(label, function(player, ctx)
                return string.format("MaxFireDelay %.1f | %s", player.MaxFireDelay, table.concat(ctx.rows, " "))
            end)
            plan.act(function(_, ctx) ctx.t = 0; rig.hold = nil end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                local st = state(player)
                rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
                return st ~= nil and st.phase == "hand" and ctx.t > 20
            end, 240, label .. ": back in hand")
        end
    end
    plan.act(function(player)
        if player:HasCollectible(CollectibleType.COLLECTIBLE_SOY_MILK) then player:RemoveCollectible(CollectibleType.COLLECTIBLE_SOY_MILK) end
    end)
end)

-- Probe: the engine's own bone with Mjolnir's hold untouched (`setRawHold`),
-- update by update, for a tap of 2 and a hold of 16, to tell an item's charge
-- from the bone's: the charge, the swing's hitbox, the club's animation frame
-- (a swing starting again) and whether it was thrown.
S.add("MJOLNIR", "chargetrace", { probe = true }, function(plan, id)
    setup(plan, id)
    local C = CollectibleType
    local rows = {
        { "base", {} }, { "Sad Onion x4", { C.COLLECTIBLE_SAD_ONION, C.COLLECTIBLE_SAD_ONION, C.COLLECTIBLE_SAD_ONION, C.COLLECTIBLE_SAD_ONION } },
        { "Soy Milk", { C.COLLECTIBLE_SOY_MILK } }, { "Soy Milk + Sad Onion x4", { C.COLLECTIBLE_SOY_MILK, C.COLLECTIBLE_SAD_ONION,
            C.COLLECTIBLE_SAD_ONION, C.COLLECTIBLE_SAD_ONION, C.COLLECTIBLE_SAD_ONION } },
        { "Brimstone", { C.COLLECTIBLE_BRIMSTONE } }, { "Brimstone + Soy Milk", { C.COLLECTIBLE_BRIMSTONE, C.COLLECTIBLE_SOY_MILK } },
        { "Monstro's Lung", { C.COLLECTIBLE_MONSTROS_LUNG } }, { "Chocolate Milk", { C.COLLECTIBLE_CHOCOLATE_MILK } },
        { "Cursed Eye", { C.COLLECTIBLE_CURSED_EYE } }, { "Chocolate Milk + Soy Milk", { C.COLLECTIBLE_CHOCOLATE_MILK, C.COLLECTIBLE_SOY_MILK } },
    }
    for _, row in ipairs(rows) do
        plan.act(function(player)
            ConchBlessing.mjolnir._test.setRawHold(true)
            for _, item in ipairs(row[2]) do player:AddCollectible(item, 0, false) end
            place(player)
        end)
        plan.wait(30)
        for _, held in ipairs({ 2, 16 }) do
            local label = row[1] .. ", held " .. held
            plan.act(function(_, ctx) ctx.t, ctx.rows = 0, {} end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                player.Velocity = Vector.Zero
                rig.hold = ctx.t <= held and RIGHT or nil
                local w = player:GetWeapon(1)
                local main, hitboxes = clubs(player)
                local k = main[1]
                local spr = k and k:GetSprite()
                ctx.rows[#ctx.rows + 1] = string.format("%d:%s%.0f%s%s/%s%d", ctx.t, ctx.t <= held and "P" or "-", w and w:GetCharge() or -1,
                    #hitboxes > 0 and "H" or "", k and k:IsFlying() and "F" or "", spr and spr:GetAnimation():sub(1, 3) or "?",
                    spr and spr:GetFrame() or -1)
                return ctx.t >= held + 14
            end, held + 15, label)
            plan.note(label, function(player, ctx)
                local w = player:GetWeapon(1)
                return string.format("MaxFireDelay %.1f, type %s, mods %s | %s", player.MaxFireDelay, tostring(w and w:GetWeaponType()),
                    tostring(w and type(w.GetModifiers) == "function" and w:GetModifiers()), table.concat(ctx.rows, " "))
            end)
            plan.act(function(_, ctx) ctx.t = 0; rig.hold = nil end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                local st = state(player)
                local k = clubs(player)[1]
                rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
                return ctx.t > 30 and (st == nil or st.phase == "hand") and not (k and k:IsFlying())
            end, 300, label .. ": back in hand")
        end
        plan.act(function(player)
            for _, item in ipairs(row[2]) do if player:HasCollectible(item) then player:RemoveCollectible(item) end end
        end)
    end
    plan.act(function() ConchBlessing.mjolnir._test.setRawHold(false) end)
end)

-- Probe: C Section's hold update by update, the engine's bone untouched and
-- then with Mjolnir's hold: the charge, the swing, whether it was taken for an
-- item's charge, and the lock (see `chargetrace`).
S.add("MJOLNIR", "cstrace", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_C_SECTION, 0, false); place(player) end)
    plan.wait(30)
    for _, raw in ipairs({ true, false }) do
        for _, held in ipairs({ 3, 20 }) do
            local label = (raw and "raw" or "Mjolnir") .. ", held " .. held
            plan.act(function(_, ctx) ConchBlessing.mjolnir._test.setRawHold(raw); ctx.t, ctx.rows = 0, {} end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                player.Velocity = Vector.Zero
                rig.hold = ctx.t <= held and RIGHT or nil
                local w = player:GetWeapon(1)
                local _, hitboxes = clubs(player)
                local st = state(player)
                ctx.rows[#ctx.rows + 1] = string.format("%d:%s%.0f%s%s%s r%s s%s", ctx.t, ctx.t <= held and "P" or "-", w and w:GetCharge() or -1,
                    #hitboxes > 0 and "H" or "", st and st.chargeMode and "C" or "", st and st.locked and "L" or "",
                    tostring(st and st.rises), tostring(st and st.swings))
                return ctx.t >= held + 12
            end, held + 13, label)
            plan.note(label, function(player, ctx)
                local w = player:GetWeapon(1)
                return string.format("mods %s | %s", tostring(w and w:GetModifiers()), table.concat(ctx.rows, " "))
            end)
            plan.act(function(_, ctx) ctx.t = 0; rig.hold = nil end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                local st = state(player)
                rig.hold = st ~= nil and (st.phase == "planted") and ctx.t % 6 < 2 and RIGHT or nil
                return ctx.t > 30 and (st == nil or st.phase == "hand")
            end, 300, label .. ": back in hand")
        end
    end
    plan.act(function(player)
        ConchBlessing.mjolnir._test.setRawHold(false)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_C_SECTION)
    end)
end)

-- Probe: a hold carried through a room change (user: "방넘어갈때 차징 초기화됨"):
-- the engine's own bone untouched, then Mjolnir's, plain and with Brimstone;
-- update by update the engine's charge, the hold, an item's charge, the spin
-- and the lock, 20 updates held, the room changed, 30 more, then let go.
S.add("MJOLNIR", "roomhold", { core = true }, function(plan, id)
    setup(plan, id)
    plan.require("a neighbouring room", function(_, ctx)
        local room, level = Game():GetRoom(), Game():GetLevel()
        ctx.home = level:GetCurrentRoomIndex()
        for slot = 0, 7 do
            local door = room:GetDoor(slot)
            if door and door.TargetRoomIndex and door.TargetRoomIndex >= 0 then ctx.away = door.TargetRoomIndex; return true, "room " .. ctx.away end
        end
        return false, "no door"
    end)
    for _, row in ipairs({ { "raw bone", true, false }, { "bone", false, false }, { "Brimstone", false, true } }) do
        local label = row[1]
        plan.act(function(player, ctx)
            ConchBlessing.mjolnir._test.setRawHold(row[2])
            if row[3] then player:AddCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE, 0, false) end
            place(player)
            ctx.t, ctx.rows, ctx.room = 0, {}, (Game():GetLevel():GetCurrentRoomIndex() == ctx.home) and ctx.away or ctx.home
        end)
        plan.wait(20)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            rig.hold = ctx.t <= 50 and RIGHT or nil
            if ctx.t == 20 then Game():ChangeRoom(ctx.room) end
            local w = player:GetWeapon(1)
            local st = state(player)
            if ctx.t % 2 == 0 or (ctx.t >= 18 and ctx.t <= 26) then
                ctx.rows[#ctx.rows + 1] = string.format("%d:%s%.0f h%s%s%s%s%s", ctx.t, ctx.t <= 50 and "P" or "-", w and w:GetCharge() or -1,
                    tostring(st and st.hold), st and st.chargeMode and "C" or "", st and st.spinAt and "S" or "", st and st.locked and "L" or "",
                    player:CanShoot() and "" or "x")
            end
            if ctx.t == 52 then ctx.phase = st and st.phase end
            if ctx.t == 19 then ctx.before = st and st.hold end
            if ctx.t == 21 then ctx.after = st and st.hold end
            if not row[2] and st and st.chargeMode and not row[3] then ctx.taken = true end
            if row[3] and ctx.t >= 14 and ctx.t <= 50 and player:CanShoot() then ctx.opened = true end
            return ctx.t >= 56
        end, 80, label)
        if not row[2] then
            plan.check(label .. ": the hold goes on through the door and throws when let go", function(_, ctx)
                return ctx.before ~= nil and ctx.after == ctx.before + 2 and not ctx.taken and not ctx.opened and ctx.phase == "out",
                    string.format("hold %s before, %s after, taken for an item's %s, attack open while locked %s, phase after %s",
                        tostring(ctx.before), tostring(ctx.after), tostring(ctx.taken == true), tostring(ctx.opened == true), tostring(ctx.phase))
            end)
        end
        plan.note(label, function(player, ctx)
            local st = state(player)
            local h = hammersOf(st)[1]
            return string.format("room %d, phase after %s, reach %s | %s", Game():GetLevel():GetCurrentRoomIndex(), tostring(ctx.phase),
                tostring(h and h.reach), table.concat(ctx.rows, " "))
        end)
        plan.act(function(_, ctx) ctx.t = 0; rig.hold = nil end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            local st = state(player)
            rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
            return ctx.t > 30 and (st == nil or st.phase == "hand")
        end, 300, label .. ": back in hand")
        plan.act(function(player)
            ConchBlessing.mjolnir._test.setRawHold(false)
            if row[3] then player:RemoveCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE) end
        end)
    end
end)

-- Probe: what an engine club made by FireKnife does with Shoot(charge, range):
-- the farthest it gets and the update it gets there, for ranges and charges;
-- whether its rotation follows the aim while it flies (aimed up meanwhile);
-- its CollisionDamage from the holder and from Incubus; its sheet (dressed?);
-- and with Flat Stone its PositionOffset every update.
S.add("MJOLNIR", "clubshoot", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.wait(10)
    local function shot(label, charge, range, opts)
        opts = opts or {}
        plan.act(function(player, ctx)
            place(player)
            ctx.t, ctx.far, ctx.farAt, ctx.rows, ctx.dmg, ctx.rot = 0, 0, 0, {}, nil, {}
            local parent = player
            if opts.incubus then parent = Isaac.FindByType(EntityType.ENTITY_FAMILIAR, FamiliarVariant.INCUBUS)[1] or player end
            local k = player:FireKnife(parent, 0, true, 0, 1)
            ctx.made, ctx.from = k and EntityPtr(k), Vector(parent.Position.X, parent.Position.Y)
            if k then k.Rotation = opts.angle or 0 end
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            rig.hold = opts.aimUp and ctx.t >= 4 and ButtonAction.ACTION_SHOOTUP or nil
            local k = ctx.made and ctx.made.Ref and ctx.made.Ref:ToKnife()
            if not k then return true end
            if ctx.t == 2 then k:Shoot(charge, range) end
            local away = k.Position - ctx.from
            if k:IsFlying() and away:Length() > ctx.far then ctx.far, ctx.farAt, ctx.farDir = away:Length(), ctx.t, away:GetAngleDegrees() end
            if k:IsFlying() and (k.CollisionDamage or 0) > 0 then ctx.dmg = k.CollisionDamage end
            if ctx.t % 4 == 0 then ctx.rot[#ctx.rot + 1] = string.format("%.0f", k.Rotation) end
            if opts.hops then ctx.rows[#ctx.rows + 1] = string.format("%d:%.1f", ctx.t, k.PositionOffset.Y) end
            ctx.sheet = sheetOf(k)
            return ctx.t > 6 and not k:IsFlying() or ctx.t >= 60
        end, 61, label)
        plan.note(label, function(player, ctx)
            return string.format("farthest %.1f at update %d (from shot at 2), angle %.0f, dmg %s (holder %.2f), rot %s, sheet %s %s",
                ctx.far, ctx.farAt, ctx.farDir or 0, tostring(ctx.dmg), player.Damage, table.concat(ctx.rot, ","),
                tostring(ctx.sheet), table.concat(ctx.rows, " "))
        end)
        plan.act(function(_, ctx)
            rig.hold = nil
            local k = ctx.made and ctx.made.Ref
            if k and k:Exists() then k:Remove() end
        end)
        plan.wait(5)
    end
    for _, range in ipairs({ 50, 100, 150, 238, 300 }) do shot("range " .. range, 1, range) end
    for _, charge in ipairs({ 0.25, 0.5, 2, 4 }) do shot("charge " .. charge .. " range 150", charge, 150) end
    shot("angle 90, aimed up in flight", 1, 150, { angle = 90, aimUp = true })
    plan.act(function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_FLAT_STONE, 0, false) end)
    shot("Flat Stone range 238", 1, 238, { hops = true })
    shot("Flat Stone range 100", 1, 100, { hops = true })
    plan.act(function(player)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_FLAT_STONE)
        player:AddCollectible(CollectibleType.COLLECTIBLE_INCUBUS, 0, false)
    end)
    plan.wait(15)
    shot("Incubus range 150", 1, 150, { incubus = true })
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_INCUBUS) end)
end)

-- Probe: can every throw be a real engine club (user: "코드 재사용하면 이럴일
-- 없잖아. 일관되게 망치 던지고 망치가 남아있으면")? With Technology: a club made
-- by FireKnife (variant 1) with the holder as parent, shot on its own with
-- Shoot(1, 150) at a 30 degree offset; then one made with the holder's club as
-- parent (as multishot's extras are), riding a plain throw held 40. Every 3
-- updates each club's parent, offset from the holder, flying, distance,
-- rotation, visibility, and the lasers.
S.add("MJOLNIR", "clubspawn", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_TECHNOLOGY, 0, false); place(player) end)
    plan.wait(20)
    local function watch(label, make, throw)
        plan.act(function(player, ctx)
            place(player)
            ctx.t, ctx.rows, ctx.made, ctx.err = 0, {}, nil, nil
            local ok, made = pcall(make, player)
            if ok and made then ctx.made = EntityPtr(made) else ctx.err = tostring(made) end
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            local k = ctx.made and ctx.made.Ref and ctx.made.Ref:ToKnife()
            throw(player, ctx, k)
            if ctx.t % 3 == 0 then
                local parts = {}
                for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
                    local kn = e:ToKnife()
                    if kn.SubType ~= HITBOX then
                        local at = kn.Position - player.Position
                        parts[#parts + 1] = string.format("[%s v%d s%d par%s at%.0f,%.0f fly%s dist%.0f rot%.0f vis%s]",
                            (k and GetPtrHash(kn) == GetPtrHash(k)) and "NEW" or "k", kn.Variant, kn.SubType,
                            kn.Parent and (kn.Parent.Type .. "." .. kn.Parent.Variant) or "-", at.X, at.Y,
                            tostring(kn:IsFlying()), kn:GetKnifeDistance(), kn.Rotation, tostring(kn.Visible))
                    end
                end
                for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do
                    local l = e:ToLaser()
                    local okE, endp = pcall(function() return l:GetEndPoint() end)
                    local e2 = okE and endp and (endp - player.Position)
                    parts[#parts + 1] = string.format("<L v%d s%d par%s end%s>", l.Variant, l.SubType,
                        l.Parent and (l.Parent.Type .. "." .. l.Parent.Variant) or "-",
                        e2 and string.format("%.0f,%.0f", e2.X, e2.Y) or "?")
                end
                ctx.rows[#ctx.rows + 1] = ctx.t .. " " .. table.concat(parts, "")
            end
            return ctx.t >= 75
        end, 80, label)
        plan.note(label, function(_, ctx)
            return (ctx.err and ("ERR " .. ctx.err .. " | ") or "") .. table.concat(ctx.rows, " | ")
        end)
        plan.act(function(_, ctx)
            rig.hold = nil
            local k = ctx.made and ctx.made.Ref
            if k and k:Exists() then k:Remove() end
        end)
        plan.wait(20)
    end
    -- shot at 3, held where it stops (as `pin` holds the holder's club), let
    -- go home at 50, removed if still there at 70
    local function shootAndPin(player, ctx, k)
        if not k then return end
        if ctx.t == 3 then k:Shoot(1, 150) end
        if ctx.t > 4 and ctx.t < 50 and not ctx.spot and k:GetKnifeVelocity() <= 0 then
            ctx.spot = Vector(k.Position.X, k.Position.Y)
        end
        if ctx.spot and ctx.t < 50 then
            local to = ctx.spot - (k.Parent or player).Position
            k:SetKnifeDistance(to:Length()); k.Rotation = to:GetAngleDegrees(); k:SetKnifeVelocity(0)
        end
        if ctx.t == 50 then ctx.spot = nil; k:SetKnifeVelocity(-20) end
        if ctx.t == 70 and k:Exists() and not k:IsFlying() then k:Remove() end
        if ctx.t % 3 == 0 then
            ctx.rows[#ctx.rows + 1] = string.format("  ^off%.1f,%.1f h%.1f vel%.1f", k.PositionOffset.X, k.PositionOffset.Y,
                k.Height or -1, k:GetKnifeVelocity())
        end
    end
    watch("own: FireKnife(holder), Shoot(1,150)", function(player)
        return player:FireKnife(player, 30, true, 0, 1)
    end, shootAndPin)
    plan.act(function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_TECH_X, 0, false) end)
    watch("own + Tech X", function(player)
        return player:FireKnife(player, 30, true, 0, 1)
    end, shootAndPin)
    plan.act(function(player)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_TECH_X)
        player:AddCollectible(CollectibleType.COLLECTIBLE_FLAT_STONE, 0, false)
    end)
    watch("own + Flat Stone", function(player)
        return player:FireKnife(player, 30, true, 0, 1)
    end, shootAndPin)
    plan.act(function(player)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_FLAT_STONE)
        player:AddCollectible(CollectibleType.COLLECTIBLE_INCUBUS, 0, false)
    end)
    plan.wait(20)
    watch("own: FireKnife(Incubus)", function(player)
        local inc = Isaac.FindByType(EntityType.ENTITY_FAMILIAR, FamiliarVariant.INCUBUS)[1]
        return inc and player:FireKnife(inc, 30, true, 0, 1)
    end, shootAndPin)
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_INCUBUS) end)
    watch("child: FireKnife(holder's club), thrown with it", function(player)
        local main = clubs(player)[1]
        return main and player:FireKnife(main, 30, true, 0, 1)
    end, function(player, ctx, k)
        rig.hold = ctx.t <= 40 and RIGHT or nil
    end)
end)

-- Measure the actual parented circle throughout the hold, flight, plant
-- and recall. Release time is counted from the input, not the weapon's data.
S.add("MJOLNIR", "techcharge", {}, function(plan, id)
    setup(plan, id)
    local c = CollectibleType
    plan.act(function(p) p:AddCollectible(c.COLLECTIBLE_TECH_X, 0, false) end)
    plan.wait(10)
    for _, fraction in ipairs({0, 0.5, 1}) do
        local label = "Tech X charge " .. fraction
        plan.act(function(p, ctx)
            place(p)
            ctx.t, ctx.count, ctx.maxError, ctx.rows = 0, {}, 0, {}
            ctx.delay = math.max(1, p.MaxFireDelay * 3)
            ctx.holdFor = 12 + math.floor(fraction * ctx.delay + 0.5) + (fraction == 1 and 5 or 0)
            ctx.expected = 40 + 40 * math.min(1, (ctx.holdFor - 12) / ctx.delay)
            ctx.launch, ctx.recalled = nil, nil
            LaserAudit.start(p, ctx, true, false)
            ctx.laserAudit.charge = true
        end)
        plan.waitUntil(function(p,ctx)
            ctx.t = ctx.t + 1
            p.Velocity = Vector.Zero
            local st = state(p)
            local phase = st and (st.spinLinks and "spin" or st.phase)
            if phase == "planted" and not ctx.recalled then ctx.recalled = ctx.t + 6 end
            rig.hold = (ctx.t <= ctx.holdFor or ctx.t == ctx.recalled) and RIGHT or nil
            if phase == "out" then ctx.launch = true end
            if phase and phase ~= "hand" then
                for _,e in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do
                    local l = e:ToLaser()
                    if l and l:Exists() and l:IsCircleLaser() and l.Timeout > 0 and (l:GetData().cbMjolnirKept
                            or l.Parent and l.Parent.Type == EntityType.ENTITY_KNIFE and l.Parent:Exists()) then
                        local expected = phase == "spin" and 40+40*math.min(1,math.max(0,ctx.t-13)/ctx.delay) or ctx.expected
                        local err = math.abs(l.Radius - expected)
                        ctx.maxError = math.max(ctx.maxError, err)
                        ctx.count[phase] = (ctx.count[phase] or 0) + 1
                        ctx.rows[#ctx.rows+1] = ("%d:%s %.1f/%.1f"):format(ctx.t,phase,l.Radius,expected)
                    end
                end
            end
            return ctx.launch and phase == "hand"
        end, 240, label)
        plan.note(label, function(_,ctx) return table.concat(ctx.rows," "):sub(1,1500) end)
        plan.check(label .. " follows the charge then locks", function(_,ctx)
            local n = ctx.count
            return (n.spin and n.out and n.planted and n.back) ~= nil and ctx.maxError <= 0.1,
                ("hold=%d target=%.2f worst=%.2f spin=%d out=%d planted=%d back=%d"):format(
                    ctx.holdFor,ctx.expected,ctx.maxError,n.spin or 0,n.out or 0,n.planted or 0,n.back or 0)
        end)
        plan.check(label .. " keeps a visible circle at the charged radius", LaserAudit.check)
        plan.wait(12)
    end
end)

-- The lasers the engine gives the thrown bone, on every drawn hammer too (user:
-- "테크 시너지로 테크가 연결될 때, 몬스트로폐는 안되던데 망치는 공통코드아님?"): with
-- Technology, then Tech X, a plain throw held 40, flying, planted and called
-- back, then Monstro's Lung's drawn throw; every 4 updates each laser's
-- variant, subtype, parent, timeout, length, angle, damage and where it starts
-- and ends. Each hammer flying out has the engine's beam ending at it or ring
-- on it, and keeps it planted (user: "테크 X시너지로 망치 박혔을때도 그대로 테크
-- 레이저가 감긴다던가 테크가 나와 망치사이에 연결된다던가 해야하는데";
-- `mjolnir_lasers.lua`); none is left once they are home.
local function techLinks(plan, id, bloodOnly)
    setup(plan, id)
    local C = CollectibleType
    local cases = { { "Technology", { C.COLLECTIBLE_TECHNOLOGY }, "beam" }, { "Tech X", { C.COLLECTIBLE_TECH_X }, "ring" },
        { "Technology + Brimstone", { C.COLLECTIBLE_TECHNOLOGY, C.COLLECTIBLE_BRIMSTONE }, "beam" },
        { "Tech X + Brimstone", { C.COLLECTIBLE_TECH_X, C.COLLECTIBLE_BRIMSTONE }, "ring" },
        { "Technology + Brimstone + Monstro's Lung", { C.COLLECTIBLE_TECHNOLOGY, C.COLLECTIBLE_BRIMSTONE, C.COLLECTIBLE_MONSTROS_LUNG }, "beam" },
        { "Technology + Brimstone + Incubus", { C.COLLECTIBLE_TECHNOLOGY, C.COLLECTIBLE_BRIMSTONE, C.COLLECTIBLE_INCUBUS }, "beam" },
        { "Technology + Monstro's Lung", { C.COLLECTIBLE_TECHNOLOGY, C.COLLECTIBLE_MONSTROS_LUNG }, "beam" },
        { "Tech X + Monstro's Lung", { C.COLLECTIBLE_TECH_X, C.COLLECTIBLE_MONSTROS_LUNG }, "ring" },
        { "Tech X + Thor", { C.COLLECTIBLE_TECH_X, ConchBlessing.ItemData.MEGINGJORD.id, ConchBlessing.ItemData.JARNGREIPR.id }, "ring", true },
        { "Tech X + Thor + Brimstone", { C.COLLECTIBLE_TECH_X, C.COLLECTIBLE_BRIMSTONE,
            ConchBlessing.ItemData.MEGINGJORD.id, ConchBlessing.ItemData.JARNGREIPR.id }, "ring", true } }
    local function hasBrimstone(row)
        for _, item in ipairs(row[2]) do
            if item == C.COLLECTIBLE_BRIMSTONE then return true end
        end
        return false
    end
    if bloodOnly then
        local selected = {}
        for _, row in ipairs(cases) do
            if row[3] == "ring" and hasBrimstone(row) then selected[#selected+1] = row end
        end
        cases = selected
    end
    for _, row in ipairs(cases) do
        local label, drawnKind = row[1], row[3]
        local hasBrim = hasBrimstone(row)
        local brimLink = drawnKind == "beam" and hasBrim
        local audit = drawnKind == "ring" or (brimLink and #row[2] == 2)
        if audit then
            local expect = brimLink and "one blue tether" or hasBrim and "@blood-ring one thick blue blood ring per hammer"
                or "one steady thin blue ring per hammer"
            plan.section(label, expect .. " from spin to catch, no gaps or red flashes, centred on landing")
        end
        local function combined(laser)
            return laser and laser:Exists() and (laser.Variant == LaserVariant.BRIM_TECH
                or laser.Variant == LaserVariant.THICKER_BRIM_TECH or laser.Variant == LaserVariant.GIANT_BRIM_TECH)
        end
        plan.act(function(player, ctx)
            for _, item in ipairs(row[2]) do player:AddCollectible(item, 0, false) end
            place(player)
            ctx.t, ctx.rows = 0, {}
            ctx.spots, ctx.lasers, ctx.matched = nil, nil, nil
            ctx.plantedSpots, ctx.plantedLasers, ctx.plantedMatched = nil, nil, nil
            ctx.spinBrim, ctx.outBrim, ctx.plantedBrim, ctx.returnBrim, ctx.outNative = false, 0, 0, false, 0
            if audit then LaserAudit.start(player, ctx, drawnKind == "ring", row[4] == true, combined, drawnKind == "ring" and hasBrim) end
        end)
        plan.wait(20)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = row[4] and ctx.t > 70 and ctx.t < 81 and Vector(0, 3) or Vector.Zero
            rig.hold = (ctx.t <= 40 or (ctx.t >= 90 and ctx.t <= 91)) and RIGHT or nil
            local st = state(player)
            if brimLink and st and st.spinLinks then
                local count, replaced = 0, 0
                for _, link in pairs(st.spinLinks) do
                    count = count + 1
                    local ptr = link.keptLasers and link.keptLasers.beam1
                    if combined(ptr and ptr.Ref) then replaced = replaced + 1 end
                end
                if count > 0 and count == replaced then ctx.spinBrim = true end
            end
            if drawnKind and ctx.t >= 44 and not ctx.spots and st and st.phase == "out" then
                -- flying out: every hammer's club has the engine's laser, ending at it (beam) or on it (ring)
                local out, lasers, matched = {}, {}, 0
                for _, h in ipairs(hammersOf(st, "out")) do
                    local k = h.knife and h.knife.Ref
                    if k then out[#out + 1] = Vector(k.Position.X, k.Position.Y) end
                    local ptr = h.keptLasers and h.keptLasers.beam1
                    if combined(ptr and ptr.Ref) then ctx.outBrim = ctx.outBrim + 1 end
                end
                for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do
                    local l = e:ToLaser()
                    local okE, endp = pcall(function() return l:GetEndPoint() end)
                    if l:Exists() then
                        lasers[#lasers + 1] = drawnKind == "ring" and l.Position or (okE and endp) or l.Position
                        if brimLink and l.Variant == LaserVariant.THIN_RED and l.Timeout == -1 and not l:IsCircleLaser() then
                            ctx.outNative = ctx.outNative + 1
                        end
                    end
                end
                for _, at in ipairs(out) do
                    for _, laser in ipairs(lasers) do
                        if laser:Distance(at) <= 24 then matched = matched + 1; break end
                    end
                end
                ctx.spots, ctx.lasers, ctx.matched = #out, #lasers, matched
            end
            if ctx.t == 70 and drawnKind and st then
                -- planted: every hammer has the same kind again, ours, on it or ending at it
                local spots, ends, kept = {}, {}, 0
                for _, h in ipairs(hammersOf(st, "planted")) do
                    spots[#spots + 1] = h.spot
                    local beam = h.keptLasers and h.keptLasers.beam1
                    if combined(beam and beam.Ref) then ctx.plantedBrim = ctx.plantedBrim + 1 end
                end
                for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do
                    local l = e:ToLaser()
                    if l:GetData().cbMjolnirKept then
                        kept = kept + 1
                        local okE, endp = pcall(function() return l:GetEndPoint() end)
                        ends[#ends + 1] = drawnKind == "ring" and l.Position or (okE and endp) or l.Position
                    end
                end
                local matched = 0
                for _, at in ipairs(spots) do
                    for _, tip in ipairs(ends) do
                        if tip:Distance(at) <= 24 then matched = matched + 1; break end
                    end
                end
                ctx.plantedSpots, ctx.plantedLasers, ctx.plantedMatched = #spots, kept, matched
            end
            if brimLink and st and st.phase == "back" then
                for _, h in ipairs(hammersOf(st, "back")) do
                    local ptr = h.keptLasers and h.keptLasers.beam1
                    if combined(ptr and ptr.Ref) then ctx.returnBrim = true end
                end
            end
            if ctx.t >= 38 and ctx.t % 4 == 0 and ctx.t <= 110 then
                local k = clubs(player)[1]
                local parts = {}
                for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do
                    local l = e:ToLaser()
                    local parent = l.Parent and (l.Parent.Type .. "." .. l.Parent.Variant) or "-"
                    local from = l.Position - player.Position
                    local okE, endp = pcall(function() return l:GetEndPoint() end)
                    local e2 = okE and endp and (endp - player.Position) or nil
                    local okR, radius = pcall(function() return l.Radius end)
                    local po, so = l.PositionOffset or Vector.Zero, l.SpriteOffset or Vector.Zero
                    parts[#parts + 1] = string.format("[v%d s%d p%s to%d len%.0f ang%.0f dmg%.1f at%.0f,%.0f end%s circ%s r%s posoff%.1f,%.1f sproff%.1f,%.1f]", l.Variant, l.SubType,
                        parent, l.Timeout, tonumber(l.MaxDistance) or -1, l.AngleDegrees or 0, l.CollisionDamage, from.X, from.Y,
                        e2 and string.format("%.0f,%.0f", e2.X, e2.Y) or "?", tostring(l:IsCircleLaser()), tostring(okR and radius), po.X, po.Y, so.X, so.Y)
                end
                local cl = k and (k.Position - player.Position)
                ctx.rows[#ctx.rows + 1] = string.format("%d %s club@%s %s", ctx.t, st and st.phase or "?",
                    cl and string.format("%.0f,%.0f", cl.X, cl.Y) or "-", table.concat(parts, ""))
            end
            return ctx.t >= 110 and (st == nil or st.phase == "hand") or ctx.t >= 200
        end, 201, label)
        -- cut short: a line of many kilobytes swallowed the log's next lines
        plan.note(label, function(_, ctx) return table.concat(ctx.rows, " | "):sub(1, 1500) end)
        if drawnKind then
            plan.check(label .. ": a " .. drawnKind .. " on every hammer flying out, one on each planted, none left once home", function(_, ctx)
                local left = #Isaac.FindByType(EntityType.ENTITY_LASER)
                return (ctx.spots or 0) >= 1 and ctx.matched == ctx.spots and ctx.lasers >= ctx.spots
                    and (ctx.plantedSpots or 0) >= 1 and ctx.plantedMatched == ctx.plantedSpots
                    -- one each: the engine joins one beam or ring to a club (24 beams on 14 once)
                    and ctx.plantedLasers == ctx.plantedSpots and left == 0,
                    string.format("flying out %s, lasers %s, matched %s; planted %s, kept lasers %s, matched %s; left at home %d",
                        tostring(ctx.spots), tostring(ctx.lasers), tostring(ctx.matched), tostring(ctx.plantedSpots),
                        tostring(ctx.plantedLasers), tostring(ctx.plantedMatched), left)
            end)
        end
        if brimLink then
            plan.check(label .. ": one combined Brimstone beam per tether throughout the attack", function(_, ctx)
                return ctx.spinBrim and ctx.outBrim == ctx.spots and ctx.plantedBrim == ctx.plantedSpots and ctx.returnBrim and ctx.outNative == 0,
                    string.format("spin=%s out=%d/%s native=%d planted=%d/%s return=%s", tostring(ctx.spinBrim), ctx.outBrim,
                        tostring(ctx.spots), ctx.outNative, ctx.plantedBrim, tostring(ctx.plantedSpots), tostring(ctx.returnBrim))
            end)
        end
        if audit then
            plan.section(label .. " results")
            plan.check(label .. (brimLink and ": one blue tether across every transition"
                or hasBrim and ": one blood ring from spin through recall, aligned on landing"
                or ": every drawn hammer head, ring and field align"), LaserAudit.check)
        end
        plan.act(function(player) for _, item in ipairs(row[2]) do player:RemoveCollectible(item) end end)
        plan.wait(10)
    end
end
S.add("MJOLNIR", "techlink", {}, function(plan, id) techLinks(plan, id, false) end)
S.add("MJOLNIR", "techblood", {}, function(plan, id) techLinks(plan, id, true) end)
S.rows[#S.rows].manual = true -- the same cases already run in techlink

-- What each item's tear effects do to the hammer's hits in every stretch of a
-- throw (user: "그외에 또 구현안된거있으면 확인점"): the spin, the engine's club
-- flying out, planted, the drawn flight home and back in hand. An enemy on the
-- throw's line 60 out and one beside, luck 30; each update, every status flag
-- an enemy gains and every entity new in the room (Type.Variant) is put down
-- under the stretch it came in. The first row has no item, the rest are read
-- against it. A measurement, not a test.
local FX_FLAGS = { "FLAG_POISON", "FLAG_BURN", "FLAG_SLOW", "FLAG_CHARM", "FLAG_FEAR", "FLAG_FREEZE", "FLAG_MIDAS_FREEZE",
    "FLAG_CONFUSION", "FLAG_SHRINK", "FLAG_BLEED_OUT", "FLAG_ICE", "FLAG_MAGNETIZED", "FLAG_BAITED", "FLAG_WEAKNESS",
    "FLAG_BRIMSTONE_MARKED" }
local FX_ITEMS = { "NOTHING", "SCORPIO", "FIRE_MIND", "SPIDER_BITE", "MOMS_CONTACTS", "MOMS_PERFUME", "MOMS_EYESHADOW",
    "IRON_BAR", "IPECAC", "JACOBS_LADDER", "HAEMOLACRIA", "HOLY_LIGHT", "TECHNOLOGY_2", "PARASITOID",
    "HEAD_OF_THE_KEEPER", "GODHEAD", "EUTHANASIA", "DEAD_ONION", "BRIMSTONE" }
S.add("MJOLNIR", "drawnfx", {}, function(plan, id)
    setup(plan, id)
    for _, name in ipairs(FX_ITEMS) do
        local item = CollectibleType["COLLECTIBLE_" .. name]
        plan.act(function(player, ctx)
            if item and item > 0 then player:AddCollectible(item, 0, false) end
            player.Luck = 30
            for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
            place(player)
            enemy(player, ctx, "line", Vector(60, 0))
            enemy(player, ctx, "beside", Vector(0, 32))
            ctx.t, ctx.stage, ctx.fx, ctx.seen, ctx.flags = 0, "hold", {}, {}, {}
        end)
        ready(plan, { "line", "beside" })
        plan.act(function(_, ctx)
            for _, e in ipairs(Isaac.GetRoomEntities()) do ctx.seen[GetPtrHash(e)] = true end
            rig.hold = RIGHT
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            hold(player, ctx, { "line", "beside" })
            local st = state(player)
            local phase = st and (st.spinAt and "spin" or st.phase) or "?"
            if phase == "hand" then phase = ctx.stage == "hold" and "press" or "caught" end
            if ctx.stage == "hold" and ctx.t >= 70 then ctx.stage, rig.hold = "out", nil end
            if ctx.stage == "out" and st and st.phase == "planted" then ctx.stage, ctx.plantedAt = "planted", ctx.t end
            if ctx.stage == "planted" and ctx.t - ctx.plantedAt >= 20 then ctx.stage, rig.hold, ctx.pressAt = "recall", RIGHT, ctx.t end
            if ctx.stage == "recall" and ctx.t - ctx.pressAt >= 2 then rig.hold = nil end
            if ctx.stage == "recall" and st and st.phase == "hand" then ctx.stage, ctx.homeAt = "home", ctx.t end
            local row = ctx.fx[phase] or { flags = {}, spawns = {} }
            ctx.fx[phase] = row
            for _, who in ipairs({ "line", "beside" }) do
                local npc = npcOf(ctx, who)
                ctx.flags[who] = ctx.flags[who] or {}
                for _, flag in ipairs(FX_FLAGS) do
                    local bit = EntityFlag[flag]
                    local on = npc and bit and npc:HasEntityFlags(bit) or false
                    if on and not ctx.flags[who][flag] then
                        local key = who .. ":" .. flag:sub(6):lower()
                        row.flags[key] = (row.flags[key] or 0) + 1
                    end
                    ctx.flags[who][flag] = on
                end
            end
            for _, e in ipairs(Isaac.GetRoomEntities()) do
                local hash = GetPtrHash(e)
                if not ctx.seen[hash] then
                    ctx.seen[hash] = true
                    local key = e.Type .. "." .. e.Variant
                    row.spawns[key] = (row.spawns[key] or 0) + 1
                end
            end
            return ctx.stage == "home" and ctx.t - ctx.homeAt >= 10 or ctx.t >= 400
        end, 401, name .. ": a throw from hold to hand")
        plan.note(name, function(_, ctx)
            local parts = {}
            for _, phase in ipairs({ "press", "spin", "out", "planted", "back", "caught" }) do
                local row = ctx.fx[phase]
                if row then
                    local bits = {}
                    for key, n in pairs(row.flags) do bits[#bits + 1] = key .. "x" .. n end
                    table.sort(bits)
                    local spawned = {}
                    for key, n in pairs(row.spawns) do spawned[#spawned + 1] = key .. "x" .. n end
                    table.sort(spawned)
                    parts[#parts + 1] = string.format("%s{%s|%s}", phase, table.concat(bits, " "), table.concat(spawned, " "))
                end
            end
            return string.format("stage %s: %s", ctx.stage, table.concat(parts, " "))
        end)
        plan.act(function(player)
            if item and item > 0 then player:RemoveCollectible(item) end
            rig.hold = nil
        end)
        plan.wait(15)
    end
end)
S.rows[#S.rows].manual = true

-- Probe: can the charge's spin be the engine's own club (user: "지금 엔진
-- 클럽으로 회전하고")? A club made by FireKnife and shot, then each update held
-- `SPIN_R` out at an angle turning 30 degrees an update (a turn in 12, the
-- spin at 1x), with an enemy north and one east on its circle, Luck 30, for
-- 72 updates (6 turns), with each item; "clear" takes the enemies off the
-- club's hit list every update, "hidden" holds it with Visible false (it hit
-- nothing), "push" with that knife velocity instead of 0 (with Brimstone a
-- club at 0.01 turns and fires Mom's Knives, at 3 or 6 none), "dressed" marks
-- it a spin's club (`cbMjolnirSpin`), "live" holds the attack for Mjolnir's
-- own spin and lists every club. Per row: the update of each hit on each
-- enemy (counted from the shot), the flags they gained, what was spawned, the
-- Mom's Knives made, how many updates the club was flying and where it was.
local SPIN_R = 50
S.add("MJOLNIR", "spinclub", { probe = true }, function(plan, id)
    setup(plan, id)
    local names = { "north", "east" }
    for _, row in ipairs({ { "BRIMSTONE", push = 0.01 }, { "BRIMSTONE", push = 3 }, { "BRIMSTONE", push = 6 },
        { "BRIMSTONE", live = true }, { "NOTHING", hidden = true }, { "NOTHING", push = 3 }, { "NOTHING", dressed = true },
        { "NOTHING", live = true },
        { "NOTHING" }, { "NOTHING", clear = true }, { "SCORPIO" }, { "JACOBS_LADDER" }, { "IPECAC" },
        { "TECHNOLOGY" }, { "MOMS_CONTACTS" } }) do
        local name = row[1] .. (row.clear and " clear" or "") .. (row.hidden and " hidden" or "")
            .. (row.push and " push" or "") .. (row.dressed and " dressed" or "") .. (row.live and " live" or "")
        local item = CollectibleType["COLLECTIBLE_" .. row[1]]
        plan.act(function(player, ctx)
            if item and item > 0 then player:AddCollectible(item, 0, false) end
            player.Luck = 30
            for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
            place(player)
            player.Position = Game():GetRoom():GetCenterPos()
            enemy(player, ctx, "north", Vector(0, -SPIN_R))
            enemy(player, ctx, "east", Vector(SPIN_R, 0))
        end)
        ready(plan, names)
        plan.act(function(player, ctx)
            ctx.t, ctx.from, ctx.flying, ctx.where, ctx.err = 0, Game():GetFrameCount(), 0, {}, nil
            ctx.knives0 = knivesMade
            ctx.fx, ctx.flags, ctx.seen = { flags = {}, spawns = {} }, {}, {}
            for _, e in ipairs(Isaac.GetRoomEntities()) do ctx.seen[GetPtrHash(e)] = true end
            if row.live then rig.hold = RIGHT return end
            local ok, made = pcall(player.FireKnife, player, player, 0, true, 0, 1)
            local k = ok and made and made:ToKnife() or nil
            if not k then ctx.err = tostring(made) return end
            ctx.seen[GetPtrHash(k)] = true
            if row.dressed then
                k:GetData().cbMjolnirSpin = { key = "probe", share = 1 }
            else
                k:GetData().cbMjolnirHammer = { share = 1, probe = true } -- not taken for the holder's own club
            end
            if row.hidden then k.Visible = false end
            k.Rotation = 0
            k:Shoot(1, 1)
            ctx.k = EntityPtr(k)
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            hold(player, ctx, names)
            local k = ctx.k and ctx.k.Ref and ctx.k.Ref:ToKnife()
            if row.live and ctx.t % 6 == 0 then
                local parts = {}
                for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
                    local kn = e:ToKnife()
                    local at = kn.Position - player.Position
                    parts[#parts + 1] = string.format("[v%d s%d spin%s fly%s vis%s dist%.0f rot%.0f at%.0f,%.0f vel%.1f dmg%.1f col%s]",
                        kn.Variant, kn.SubType, tostring(kn:GetData().cbMjolnirSpin ~= nil), tostring(kn:IsFlying()),
                        tostring(kn.Visible), kn:GetKnifeDistance(), kn.Rotation, at.X, at.Y, kn:GetKnifeVelocity(),
                        kn.CollisionDamage, tostring(kn.EntityCollisionClass))
                end
                ctx.where[#ctx.where + 1] = ctx.t .. " " .. table.concat(parts, "")
            end
            if k then
                k:SetKnifeDistance(SPIN_R)
                k.Rotation = (ctx.t * 30) % 360
                k:SetKnifeVelocity(row.push or 0)
                if row.hidden then k.Visible = false end
                if row.clear and type(k.RemoveFromHitList) == "function" then
                    for _, who in ipairs(names) do
                        local npc = npcOf(ctx, who)
                        if npc then k:RemoveFromHitList(npc) end
                    end
                end
                if k:IsFlying() then ctx.flying = ctx.flying + 1 end
                if ctx.t == 3 or ctx.t == 6 or ctx.t == 40 then
                    local at = k.Position - player.Position
                    ctx.where[#ctx.where + 1] = string.format("t%d at %.0f,%.0f rot %.0f dist %.0f dmg %.2f", ctx.t, at.X, at.Y,
                        k.Rotation, k:GetKnifeDistance(), k.CollisionDamage)
                end
            end
            for _, who in ipairs(names) do
                local npc = npcOf(ctx, who)
                ctx.flags[who] = ctx.flags[who] or {}
                for _, flag in ipairs(FX_FLAGS) do
                    local bit = EntityFlag[flag]
                    local on = npc and bit and npc:HasEntityFlags(bit) or false
                    if on and not ctx.flags[who][flag] then
                        local key = who .. ":" .. flag:sub(6):lower()
                        ctx.fx.flags[key] = (ctx.fx.flags[key] or 0) + 1
                    end
                    ctx.flags[who][flag] = on
                end
            end
            for _, e in ipairs(Isaac.GetRoomEntities()) do
                local hash = GetPtrHash(e)
                if not ctx.seen[hash] then
                    ctx.seen[hash] = true
                    local key = e.Type .. "." .. e.Variant .. "." .. e.SubType
                    ctx.fx.spawns[key] = (ctx.fx.spawns[key] or 0) + 1
                end
            end
            return ctx.t >= 72
        end, 80, name .. ": the club held turning for 6 turns")
        plan.note(name, function(_, ctx)
            local parts = {}
            for _, who in ipairs(names) do
                local at = {}
                for _, hit in ipairs(hitsOn(who, ctx.from)) do at[#at + 1] = string.format("%d:%.1f", hit.frame - ctx.from, hit.amount) end
                local first = hitsOn(who, ctx.from)[1]
                parts[#parts + 1] = string.format("%s hits [%s]%s", who, table.concat(at, " "),
                    first and (" from " .. tostring(first.source) .. " extra " .. tostring(first.extra)) or "")
            end
            local bits, spawned = {}, {}
            for key, n in pairs(ctx.fx.flags) do bits[#bits + 1] = key .. "x" .. n end
            for key, n in pairs(ctx.fx.spawns) do spawned[#spawned + 1] = key .. "x" .. n end
            table.sort(bits); table.sort(spawned)
            return string.format("%s%s | flags {%s} | spawns {%s} | Mom's Knives %d | flying %d of %d | %s", ctx.err and ("ERR " .. ctx.err .. " | ") or "",
                table.concat(parts, " | "), table.concat(bits, " "), table.concat(spawned, " "), knivesMade - ctx.knives0, ctx.flying, ctx.t,
                table.concat(ctx.where, "; "))
        end)
        plan.act(function(player, ctx)
            local k = ctx.k and ctx.k.Ref
            if k and k:Exists() then k:Remove() end
            ctx.k = nil
            rig.hold = nil
            if item and item > 0 then player:RemoveCollectible(item) end
        end)
        plan.wait(row.live and 120 or 15)
    end
end)
S.rows[#S.rows].manual = true

-- Probe: what other items fire with the charge: Dr. Fetus's bomb (user: "닥터
-- 묠니르하면 폭탄이 하나 무조건 떨어지던데 이건뭐임"), and how many rockets Epic
-- Fetus fires with Monstro's Lung, with Mjolnir and without it (user: "에픽 +
-- 폐면 미사일이 더미로 떨어지는걸로아닌데").
S.add("MJOLNIR", "spawns", { probe = true }, function(plan, id)
    setup(plan, id)
    for _, row in ipairs({ { combo = { "EPIC_FETUS", "MONSTROS_LUNG" }, bare = true },
        { combo = { "EPIC_FETUS", "MONSTROS_LUNG" }, bare = true }, { combo = { "EPIC_FETUS", "MONSTROS_LUNG" }, bare = true },
        { combo = { "EPIC_FETUS", "INNER_EYE" }, bare = true }, { combo = { "EPIC_FETUS", "INNER_EYE" } },
        { combo = { "EPIC_FETUS" }, bare = true } }) do
        local label = table.concat(row.combo, "+") .. (row.bare and " without Mjolnir" or "")
        plan.act(function(player, ctx)
            for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end
            ctx.helds = {}
            if row.bare and player:HasCollectible(id) then player:RemoveCollectible(id) end
            if not row.bare and not player:HasCollectible(id) then player:AddCollectible(id, 0, false) end
            for _, name in ipairs(row.combo) do
                local itemId = CollectibleType["COLLECTIBLE_" .. name]
                player:AddCollectible(itemId, 0, false)
                ctx.helds[#ctx.helds + 1] = itemId
            end
            place(player)
        end)
        plan.wait(20)
        plan.act(function(_, ctx) ctx.t, ctx.rows, ctx.seen, ctx.counts = 0, {}, {}, {}; rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            if ctx.t == 70 then rig.hold = nil end
            local st = state(player)
            local function look(e, kind)
                local key = kind .. GetPtrHash(e)
                if ctx.seen[key] then return end
                ctx.seen[key] = true
                ctx.counts[kind] = (ctx.counts[kind] or 0) + 1
                if kind ~= "tear" and kind ~= "bomb" then
                    local away = e.Position - player.Position
                    ctx.rows[#ctx.rows + 1] = string.format("t%d %s %d.%d at %+.0f,%+.0f phase %s", ctx.t, kind, e.Variant,
                        e.SubType, away.X, away.Y, tostring(st and st.phase))
                end
            end
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_BOMB)) do look(e, "bomb") end
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.SMALL_ROCKET)) do look(e, "rocket") end
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.ROCKET)) do look(e, "bigrocket") end
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.BOMB_EXPLOSION)) do look(e, "explosion") end
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do look(e, "tear") end
            return ctx.t >= 160
        end, 161, label)
        plan.note(label, function(_, ctx)
            local counts = {}
            for kind, n in pairs(ctx.counts) do counts[#counts + 1] = kind .. " " .. n end
            table.sort(counts)
            return table.concat(counts, ", ") .. " || " .. table.concat(ctx.rows, " | ")
        end)
        plan.act(function(_, ctx) ctx.t = 0 end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            local st = state(player)
            rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
            return row.bare or (st ~= nil and st.phase == "hand" and ctx.t > 10)
        end, 200, label .. ": back in hand")
    end
    plan.act(function(player, ctx)
        for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end
        if not player:HasCollectible(id) then player:AddCollectible(id, 0, false) end
    end)
end)

-- Probe: what an Epic Fetus throw leaves, update by update: the tears and
-- Brimstone balls with their age, place, spawner and the holder's phase, and
-- the explosions (Lung's tears and the ball came from the holder as the rocket
-- went up, not from the landing).
S.add("MJOLNIR", "burst", { probe = true }, function(plan, id)
    setup(plan, id)
    for _, combo in ipairs({ { "EPIC_FETUS", "MONSTROS_LUNG" }, { "EPIC_FETUS", "BRIMSTONE" } }) do
        local label = table.concat(combo, "+")
        plan.act(function(player, ctx)
            for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end
            ctx.helds = {}
            for _, name in ipairs(combo) do
                local itemId = CollectibleType["COLLECTIBLE_" .. name]
                player:AddCollectible(itemId, 0, false)
                ctx.helds[#ctx.helds + 1] = itemId
            end
            place(player)
        end)
        plan.wait(15)
        plan.act(function(_, ctx) ctx.t, ctx.rows, ctx.seen = 0, {}, {}; rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            if ctx.t == 70 then rig.hold = nil end
            local frame = Game():GetFrameCount()
            local st = state(player)
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.BOMB_EXPLOSION)) do
                local key = "x" .. GetPtrHash(e)
                if not ctx.seen[key] then
                    ctx.seen[key] = true
                    ctx.rows[#ctx.rows + 1] = string.format("f%d explosion at %.0f,%.0f phase %s", frame,
                        e.Position.X, e.Position.Y, tostring(st and st.phase))
                end
            end
            local function look(e, kind)
                local key = kind .. GetPtrHash(e)
                if ctx.seen[key] then return end
                ctx.seen[key] = true
                ctx.rows[#ctx.rows + 1] = string.format("f%d %s age %d at %.0f,%.0f, spawner %s, phase %s",
                    frame, kind, e.FrameCount, e.Position.X, e.Position.Y,
                    e.SpawnerEntity and (e.SpawnerEntity.Type .. "." .. e.SpawnerEntity.Variant) or "nil", tostring(st and st.phase))
            end
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do if #ctx.rows < 40 then look(e, "tear") end end
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.BRIMSTONE_BALL)) do look(e, "ball") end
            return ctx.t >= 150
        end, 151, label)
        plan.note(label, function(_, ctx) return table.concat(ctx.rows, " | ") end)
        plan.act(function(_, ctx) ctx.t = 0 end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            local st = state(player)
            rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
            return st ~= nil and st.phase == "hand" and ctx.t > 10
        end, 200, label .. ": back in hand")
    end
    plan.act(function(player, ctx) for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end end)
end)

-- Probe: the matrix's rows that once left the item's own attack behind.
S.add("MJOLNIR", "strays", { probe = true }, function(plan, id)
    matrixPlan(plan, id, { { "own:WAVE" }, { "HAEMOLACRIA" }, { "EPIC_FETUS", "MONSTROS_LUNG" }, { "BRIMSTONE", "EPIC_FETUS" } })
end)

-- Probe: how a hold reads before the bone would throw, per item (charge each
-- update, triggers, a swing at the press, Epic's rocket), the normal throw's
-- reach by hold, and what SetCanShoot(false) mid-hold leaves.
S.add("MJOLNIR", "chargemode", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(_, ctx)
        ConchBlessing.mjolnir._test.setHoldOpen(true) -- the engine's own charge, not Mjolnir's throw lock
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function() ConchBlessing.mjolnir._test.setHoldOpen(false) end)
    end)
    local sets = { "NOTHING", "EPIC_FETUS", "EPIC_FETUS+BRIMSTONE", "EPIC_FETUS+MONSTROS_LUNG", "EPIC_FETUS+CURSED_EYE",
        "EPIC_FETUS+CHOCOLATE_MILK", "EPIC_FETUS+C_SECTION", "BRIMSTONE" }
    for _, name in ipairs(sets) do
        plan.act(function(player, ctx)
            for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end
            ctx.helds = {}
            if name ~= "NOTHING" then
                for item in name:gmatch("[^+]+") do
                    local itemId = matrixItem(item)
                    player:AddCollectible(itemId, 0, false)
                    ctx.helds[#ctx.helds + 1] = itemId
                end
            end
        end)
        plan.wait(12)
        for _, after in ipairs({ 40, 3 }) do
            plan.act(function(player, ctx)
                place(player)
                ctx.t, ctx.fired0, ctx.c, ctx.trig, ctx.hb, ctx.rk = 0, #fired, {}, {}, {}, {}
                rig.hold = RIGHT
            end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                player.Velocity = Vector.Zero
                local w = player:GetWeapon(1)
                ctx.c[#ctx.c + 1] = string.format("%.0f", w and w:GetCharge() or -1)
                if #fired > ctx.fired0 then ctx.trig[#ctx.trig + 1] = ctx.t; ctx.fired0 = #fired end
                local _, hitboxes = clubs(player)
                if #hitboxes > 0 then ctx.hb[#ctx.hb + 1] = ctx.t end
                if #Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.SMALL_ROCKET) > 0 then ctx.rk[#ctx.rk + 1] = ctx.t end
                if #Isaac.FindByType(EntityType.ENTITY_EFFECT, EffectVariant.TARGET) > 0 then ctx.tg = (ctx.tg or "") .. ctx.t .. "," end
                return ctx.t >= 70
            end, 71, name .. " hold")
            plan.note(name .. " (rest " .. after .. ")", function(player, ctx)
                local w = player:GetWeapon(1)
                local out = string.format("mods %s trig %s rocket %s target %s", tostring(w and w:GetModifiers()),
                    table.concat(ctx.trig, ","), table.concat(ctx.rk, ","), tostring(ctx.tg))
                ctx.tg = nil
                return out
            end)
            plan.act(function(player, ctx) rig.hold = nil; ctx.t = 0 end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                local st = state(player)
                if st and st.phase == "planted" and ctx.t % 10 == 0 then rig.hold = RIGHT elseif ctx.t % 10 == 2 then rig.hold = nil end
                clearShots(player)
                return ctx.t > after and st ~= nil and st.phase == "hand" and not rig.hold
            end, 260, "back in hand")
            -- tap and come back quickly for the cooldown row
            if after == 40 then
                plan.act(function(player, ctx) rig.hold = RIGHT; ctx.t = 0 end)
                plan.wait(2)
                plan.act(function() rig.hold = nil end)
                plan.wait(3)
            end
        end
    end
    plan.act(function(player, ctx) for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end; ctx.helds = {} end)
    plan.wait(10)
    do return end
    -- the plain throw's reach and flight time by hold
    plan.act(function(_, ctx) ctx.reach = {} end)
    for _, holdFor in ipairs({ 12, 16, 20, 30, 45, 63, 90 }) do
        plan.act(function(player, ctx) place(player); ctx.t, ctx.plantAt = 0, nil; rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            if ctx.t == holdFor then
                local w = player:GetWeapon(1)
                ctx.chargeAt = w and w:GetCharge() or -1
                rig.hold = nil
            end
            local st = state(player)
            if ctx.t > holdFor and st and st.phase == "planted" then
                ctx.reach[#ctx.reach + 1] = string.format("[%d: charge %.0f, %.0f px in %d]", holdFor, ctx.chargeAt,
                    plantedSpot(st):Distance(player.Position), ctx.t - holdFor)
                return true
            end
            return ctx.t > holdFor + 80
        end, holdFor + 81, "planted")
        plan.act(function(_, ctx) ctx.t = 0 end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            rig.hold = (ctx.t <= 3) and RIGHT or nil
            local st = state(player)
            return ctx.t > 5 and st ~= nil and st.phase == "hand"
        end, 120, "back")
    end
    plan.note("reach", function(_, ctx) return table.concat(ctx.reach, " ") end)
    -- SetCanShoot(false) after 10 updates of a Brimstone hold
    plan.act(function(player, ctx)
        player:AddCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE, 0, false)
        ctx.held = CollectibleType.COLLECTIBLE_BRIMSTONE
    end)
    plan.wait(12)
    plan.act(function(player, ctx)
        place(player); ctx.t, ctx.fired0, ctx.rows, ctx.balls0, ctx.sw = 0, #fired, {}, ballsMade, 0
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 10 then player:SetCanShoot(false) end
        if ctx.t == 20 then rig.hold = nil end
        local main, hitboxes = clubs(player)
        local club = main[1]
        local w = player:GetWeapon(1)
        if ctx.t % 3 == 0 or ctx.t == 21 then
            ctx.rows[#ctx.rows + 1] = string.format("%d:c%.0f v%s a%s hb%d", ctx.t, w and w:GetCharge() or -1,
                tostring(club and club.Visible), club and club:GetSprite():GetAnimation() or "-", #hitboxes)
        end
        return ctx.t >= 40
    end, 41, "locked hold")
    plan.note("locked", function(player, ctx)
        player:SetCanShoot(true)
        return string.format("%s | triggers %d balls %d", table.concat(ctx.rows, " "), #fired - ctx.fired0, ballsMade - ctx.balls0)
    end)
    plan.act(function(player, ctx) player:RemoveCollectible(ctx.held) end)
end)

-- Every item that charges the bone instead of letting it throw (user: "공통
-- 규칙이야. 망치는 무조건 휘두르기, 차징은 던지기", "몬폐눈물 아예 망치던지는걸로"):
-- a tap swings; a charge throws a drawn hammer that hits what it passes, plants,
-- and comes back on a press, with nothing of the item's own charge fired.
S.add("MJOLNIR", "chargethrow", { core = true }, function(plan, id)
    setup(plan, id)
    for _, set in ipairs({ { "BRIMSTONE" }, { "MONSTROS_LUNG" }, { "CURSED_EYE" }, { "CHOCOLATE_MILK" },
        { "BRIMSTONE", "INNER_EYE" } }) do
        local label = table.concat(set, "+")
        -- one hammer a shot: Inner Eye's 3, Monstro's Lung's shotgun (`lungShots`)
        local function wanted()
            return set[2] == "INNER_EYE" and 3 or set[1] == "MONSTROS_LUNG" and ConchBlessing.mjolnir.data.lungShots or 1
        end
        plan.act(function(player, ctx)
            for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end
            ctx.helds = {}
            for _, name in ipairs(set) do
                local item = matrixItem(name)
                if item then player:AddCollectible(item, 0, false); ctx.helds[#ctx.helds + 1] = item end
            end
            place(player)
            clearShots(player)
            for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
        end)
        plan.wait(10)
        plan.act(function(player, ctx) enemy(player, ctx, label, Vector(70, 0)) end)
        ready(plan, { label })
        plan.act(function(player, ctx)
            ctx.t, ctx.phases, ctx.balls0, ctx.tears0, ctx.flew, ctx.from, ctx.spotsMax = 0, {}, ballsMade, tearsMade, 0,
                Game():GetFrameCount(), 0
            ctx.pressAt, ctx.lockedAtRelease = nil, nil
            rig.hold = RIGHT
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            hold(player, ctx, { label })
            if ctx.t == 50 then ctx.lockedAtRelease = not player:CanShoot(); rig.hold = nil end
            local st = state(player)
            local phase = st and st.phase or "?"
            if ctx.phases[#ctx.phases] ~= phase then ctx.phases[#ctx.phases + 1] = phase end
            ctx.spotsMax = math.max(ctx.spotsMax, #spotsOf(st))
            local main = clubs(player)
            if main[1] and main[1]:IsFlying() then ctx.flew = ctx.flew + 1 end
            if phase == "planted" and not ctx.pressAt then ctx.pressAt = ctx.t + 20 end
            if ctx.pressAt and ctx.t == ctx.pressAt then rig.hold = RIGHT elseif ctx.pressAt and ctx.t == ctx.pressAt + 3 then rig.hold = nil end
            return (ctx.pressAt and ctx.t > ctx.pressAt + 5 and phase == "hand") or ctx.t > 220
        end, 221, label .. ": held, let go, called back")
        plan.check(label .. ": the charge throws the hammer, which plants and comes back", function(player, ctx)
            local path = table.concat(ctx.phases, ">")
            local passed = count(hitsOn(label, ctx.from), player.Damage)
            return path == "hand>out>planted>back>hand" and ctx.lockedAtRelease and ballsMade == ctx.balls0
                and tearsMade == ctx.tears0 and ctx.flew == 0 and passed >= 1 and player:CanShoot() and ctx.spotsMax == wanted(),
                string.format("phases %s, locked at release %s, balls %d, tears %d, club flying %d, hits of the holder's damage %d, can shoot %s, planted %d (want %d)",
                    path, tostring(ctx.lockedAtRelease), ballsMade - ctx.balls0, tearsMade - ctx.tears0, ctx.flew, passed,
                    tostring(player:CanShoot()), ctx.spotsMax, wanted())
        end)
        plan.act(function(player, ctx) place(player); ctx.t, ctx.hb, ctx.tapPhases = 0, 0, {}; rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            if ctx.t == 4 then rig.hold = nil end
            local _, hitboxes = clubs(player)
            ctx.hb = ctx.hb + #hitboxes
            local st = state(player)
            local phase = st and st.phase or "?"
            if ctx.tapPhases[#ctx.tapPhases] ~= phase then ctx.tapPhases[#ctx.tapPhases + 1] = phase end
            return ctx.t >= 24
        end, 25, label .. ": a tap")
        plan.check(label .. ": a tap swings and throws nothing", function(player, ctx)
            local path = table.concat(ctx.tapPhases, ">")
            return ctx.hb > 0 and path == "hand" and player:CanShoot(),
                string.format("hitbox updates %d, phases %s, can shoot %s", ctx.hb, path, tostring(player:CanShoot()))
        end)
    end
    plan.act(function(player, ctx) for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end end)
end)

-- Probe: the knives the holder has with Mom's Knife (alone, with Epic Fetus),
-- idle, swinging, charging and after a release.
S.add("MJOLNIR", "knifeclub", { probe = true }, function(plan, id)
    setup(plan, id)
    local function rows(player)
        local out = {}
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
            local k = e:ToKnife()
            local sp = k.SpawnerEntity
            local par = k.Parent
            out[#out + 1] = string.format("%d.%d v%s f%s sc%.2f par%s sp%s anim %s", k.Variant, k.SubType, tostring(k.Visible),
                tostring(k:IsFlying()), k.Scale, par and (par.Type .. "." .. par.Variant) or "-", sp and (sp.Type .. "." .. sp.Variant) or "-",
                k:GetSprite():GetAnimation())
        end
        local st = state(player)
        return string.format("phase %s club %s | %s", st and st.phase or "-", tostring(st and st.club and st.club.Ref ~= nil),
            table.concat(out, "; "))
    end
    for _, set in ipairs({ { "MOMS_KNIFE" }, { "EPIC_FETUS", "MOMS_KNIFE" } }) do
        local label = table.concat(set, "+")
        plan.act(function(player, ctx)
            for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end
            ctx.helds = {}
            for _, name in ipairs(set) do local item = matrixItem(name); player:AddCollectible(item, 0, false); ctx.helds[#ctx.helds + 1] = item end
            place(player); ctx.made0 = knivesMade
        end)
        plan.wait(12)
        plan.note(label .. " idle", function(player) return rows(player) end)
        plan.act(function(player, ctx) ctx.t, ctx.log = 0, {}; rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            if ctx.t == 60 then rig.hold = nil end
            if ctx.t == 4 or ctx.t == 30 or ctx.t == 62 or ctx.t == 75 or ctx.t == 100 then ctx.log[#ctx.log + 1] = ctx.t .. ": " .. rows(player) end
            return ctx.t >= 100
        end, 101, label .. " hold and release")
        plan.note(label .. " timeline", function(_, ctx) return table.concat(ctx.log, " || ") .. " | knives made " .. (knivesMade - ctx.made0) end)
        plan.act(function(player, ctx) ctx.t = 0 end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            rig.hold = (ctx.t % 20 < 3) and RIGHT or nil
            local st = state(player)
            return ctx.t > 30 and st and st.phase == "hand"
        end, 200, "back")
    end
    plan.act(function(player, ctx) for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end end)
end)

-- Probe: a tap at a dummy 36 px away with 지뢰 and Jacob's Ladder (the matrix
-- saw no swing hit with them): hitboxes, the dummy's place and every hit.
local anyHits = {}
if ModCallbacks.MC_POST_ENTITY_TAKE_DMG then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_ENTITY_TAKE_DMG, function(_, entity, amount, _, source)
        local s = source and source.Entity
        anyHits[#anyHits + 1] = string.format("%d.%d took %.2f from %s", entity.Type, entity.Variant, amount,
            s and (s.Type .. "." .. s.Variant .. "." .. s.SubType) or "-")
    end)
end
S.add("MJOLNIR", "tapcheck", { probe = true }, function(plan, id)
    setup(plan, id)
    for _, name in ipairs({ "NOTHING", "own:LANDMINE", "JACOBS_LADDER" }) do
        plan.act(function(player, ctx)
            if ctx.held then player:RemoveCollectible(ctx.held) end
            ctx.held = name ~= "NOTHING" and matrixItem(name) or nil
            if ctx.held then player:AddCollectible(ctx.held, 0, false) end
            player.Luck = -10
            place(player)
            for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
        end)
        plan.wait(8)
        plan.act(function(player, ctx) place(player); enemy(player, ctx, name, Vector(36, 0)) end)
        ready(plan, { name })
        plan.act(function(player, ctx) ctx.t, ctx.rows = 0, {}; anyHits = {}; rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            local _, hitboxes = clubs(player)
            if #hitboxes > 0 or ctx.t > 6 then rig.hold = nil end
            player.Velocity = Vector.Zero
            hold(player, ctx, { name })
            local npc = npcOf(ctx, name)
            if ctx.t <= 6 then
                local main = clubs(player)
                local k = main[1]
                local h = hitboxes[1]
                ctx.rows[#ctx.rows + 1] = string.format("%d:hb%d %s r%.0f d%.0f hbpos %s sz %s kd %s", ctx.t, #hitboxes, k and k:GetSprite():GetAnimation() or "-",
                    k and k.Rotation or -1, npc and npc.Position:Distance(player.Position) or -1,
                    h and string.format("%.0f,%.0f", h.Position.X - player.Position.X, h.Position.Y - player.Position.Y) or "-",
                    h and string.format("%.1f", h.Size) or "-", k and string.format("%.0f", k:GetKnifeDistance()) or "-")
            end
            return ctx.t >= 30
        end, 31, name .. " tap")
        plan.note(name, function(player, ctx)
            local npc = npcOf(ctx, name)
            return string.format("%s | hits %s | npc hp %s tear range %.0f size %.1f", table.concat(ctx.rows, " "), table.concat(anyHits, "; "),
                tostring(npc and npc.HitPoints), player.TearRange, player.Size)
        end)
    end
    plan.act(function(player, ctx) if ctx.held then player:RemoveCollectible(ctx.held) end end)
end)

-- Probe: where the swing's hitbox sits for a range (TearRange forced in the
-- range cache), the club's own place, and whether a dummy 36 px away is hit.
local forcedRange = nil
if ModCallbacks.MC_EVALUATE_CACHE then
    ConchBlessing:AddCallback(ModCallbacks.MC_EVALUATE_CACHE, function(_, player, flag)
        if forcedRange and flag == CacheFlag.CACHE_RANGE then player.TearRange = forcedRange end
    end)
end
-- Compare what the swing draws (club and trail are separate knives) with
-- actual damage frames. Keep a target on the attack axis, no lightning.
S.add("MJOLNIR", "swingtrace", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(_, ctx)
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function() forcedRange, rig.drift = nil, nil end)
    end)
    for _, spec in ipairs({
        { "ACTION_SHOOTRIGHT", 1, 0 }, { "ACTION_SHOOTDOWN", 0, 1 },
        { "ACTION_SHOOTLEFT", -1, 0 }, { "ACTION_SHOOTUP", 0, -1 },
    }) do
        for _, range in ipairs({ 260, 700 }) do
            local distance = range == 260 and 64 or 120
            local title = string.format("axis %d,%d range %d target %d", spec[2], spec[3], range, distance)
            plan.act(function(player, ctx)
                forcedRange = range
                player:AddCacheFlags(CacheFlag.CACHE_RANGE)
                player:EvaluateItems()
                player.Position, player.Velocity = Game():GetRoom():GetCenterPos(), Vector.Zero
                rig.hits, rig.tracked, ctx.enemies = {}, {}, {}
                enemy(player, ctx, "trace", Vector(spec[2], spec[3]) * distance)
            end)
            ready(plan, { "trace" })
            plan.act(function(player, ctx)
                local npc = npcOf(ctx, "trace")
                rig.drift, ctx.hp, ctx.traceSize = EntityPtr(npc), npc.HitPoints, npc.Size
                ctx.trace, ctx.first, ctx.t = {}, nil, 0
                player.Luck, rig.hold = -10, ButtonAction[spec[1]]
            end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                player.Velocity, player.Luck = Vector.Zero, -10
                hold(player, ctx, { "trace" })
                local main, boxes = clubs(player)
                local club, box = main[1], boxes[1]
                local frame = Game():GetFrameCount()
                if box and club then
                    rig.hold = nil
                    ctx.first = ctx.first or frame
                    local cs, bs = club:GetSprite(), box:GetSprite()
                    ctx.trace[#ctx.trace+1] = string.format("%d:%s.%d/%d scale%.2f/%.2f dist%.1f/%.1f",
                        frame-ctx.first, cs:GetAnimation(), cs:GetFrame(), bs:GetFrame(),
                        club.SpriteScale.X, box.SpriteScale.X, club.Position:Distance(player.Position),
                        box.Position:Distance(player.Position))
                end
                return ctx.first and frame - ctx.first >= 14 or ctx.t > 55
            end, 60, title)
            plan.check(title, function(player, ctx)
                rig.drift, rig.hold = nil, nil
                local npc = npcOf(ctx, "trace")
                local hp = npc and ctx.hp - npc.HitPoints or -1
                local hits = hitsOn("trace")
                local at = hits[1] and ctx.first and hits[1].frame - ctx.first or -99
                if npc then npc:Remove() end
                return ctx.first ~= nil and #hits == 1 and H.near(hp, player.Damage),
                    string.format("hit@%d lost %.2f size %.1f | %s", at, hp, ctx.traceSize or 0, table.concat(ctx.trace, " "))
            end)
        end
    end
    plan.act(function(player)
        forcedRange = nil
        player:AddCacheFlags(CacheFlag.CACHE_RANGE)
        player:EvaluateItems()
    end)
end)
S.add("MJOLNIR", "swingrange", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(_, ctx) ctx.cleanupFns = ctx.cleanupFns or {}; table.insert(ctx.cleanupFns, function() forcedRange = nil end) end)
    for _, range in ipairs({ 260, 400, 520, 700, 1000, 1400, 1860 }) do
        plan.act(function(player, ctx)
            forcedRange = range
            player:AddCacheFlags(CacheFlag.CACHE_RANGE)
            player:EvaluateItems()
            place(player)
            for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
        end)
        plan.wait(6)
        plan.act(function(player, ctx) place(player); enemy(player, ctx, "r" .. range, Vector(36, 0)) end)
        ready(plan, { "r" .. range })
        plan.act(function(player, ctx) ctx.t, ctx.far, ctx.from = 0, 0, Game():GetFrameCount(); rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            local main, hitboxes = clubs(player)
            if #hitboxes > 0 or ctx.t > 6 then rig.hold = nil end
            player.Velocity = Vector.Zero
            hold(player, ctx, { "r" .. range })
            for _, h in ipairs(hitboxes) do ctx.far = math.max(ctx.far, h.Position:Distance(player.Position)) end
            if main[1] then ctx.club = main[1].Position:Distance(player.Position) end
            return ctx.t >= 24
        end, 25, "tap at " .. range)
        plan.note("range " .. range, function(player, ctx)
            return string.format("TearRange %.0f: hitbox out to %.0f px, club at %.0f, hits on the dummy %d", player.TearRange, ctx.far,
                ctx.club or -1, #hitsOn("r" .. range, ctx.from))
        end)
    end
    plan.act(function(player)
        forcedRange = nil
        player:AddCacheFlags(CacheFlag.CACHE_RANGE)
        player:EvaluateItems()
    end)
end)

-- Probe for the eye (record the game window while it runs): the strap. The
-- plain bone, then Brimstone's drawn throw: swinging round for 40 updates,
-- let go, planted for a second, called back. Nothing is checked.
S.add("MJOLNIR", "strap", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.check("the strap's sheet loads (a full restart after it was added)", function()
        local s = Sprite()
        s:Load("gfx/effects/conch_mjolnir_strap.anm2", true)
        local loaded = s:IsLoaded()
        s:SetFrame("Hang", 0)
        local layer = type(s.GetLayer) == "function" and s:GetLayer(0)
        local sheet = layer and type(layer.GetSpritesheetPath) == "function" and layer:GetSpritesheetPath() or "?"
        return loaded and s:GetAnimation() == "Hang", string.format("loaded %s, animation %s, sheet %s", tostring(loaded),
            tostring(s:GetAnimation()), tostring(sheet))
    end)
    for _, set in ipairs({ "NOTHING", "BRIMSTONE" }) do
        plan.act(function(player, ctx)
            if ctx.held then player:RemoveCollectible(ctx.held) end
            ctx.held = set ~= "NOTHING" and CollectibleType["COLLECTIBLE_" .. set] or nil
            if ctx.held then player:AddCollectible(ctx.held, 0, false) end
            place(player)
            clearShots(player)
        end)
        plan.wait(10)
        plan.act(function(_, ctx) ctx.t = 0; rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            if ctx.t == 52 then rig.hold = nil end
            if ctx.t == 110 then rig.hold = ButtonAction.ACTION_SHOOTLEFT end
            if ctx.t == 112 then rig.hold = nil end
            local st = state(player)
            return ctx.t > 112 and st ~= nil and st.phase == "hand"
        end, 200, set .. ": swung round, thrown, planted, called back")
    end
    plan.act(function(player, ctx) if ctx.held then player:RemoveCollectible(ctx.held) end end)
end)

-- Incubus and Twisted Pair swing their own club, its Parent the familiar (user:
-- "인큐 + 페어도 적용되게 못하나?"): it wears the hammer, club and whoosh, hits
-- for its share of the holder's 1x (vanilla gave it 3x: Incubus 7.88, a Twisted
-- Pair baby 3.94 at Damage 3.5) and rolls its own lightning at that share.
-- An Incubus's club through one tapped swing, per update: flying, animation
-- and frame, knife distance, shown, collision. Probe only (`cb test mjolnir petswing`).
S.add("MJOLNIR", "petswing", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_INCUBUS, 0, false); place(player) end)
    plan.wait(20)
    plan.act(function(player, ctx)
        for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
        enemy(player, ctx, "front", Vector(60, 0))
        ctx.t, ctx.log, ctx.from = 0, {}, Game():GetFrameCount()
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        hold(player, ctx, { "front" })
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_FAMILIAR)) do
            local f = e:ToFamiliar()
            if f and f.Player and GetPtrHash(f.Player) == GetPtrHash(player) then
                f.Position, f.Velocity = player.Position + Vector(0, 24), Vector.Zero
            end
        end
        if ctx.t == 3 then rig.hold = nil end
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
            local k = e:ToKnife()
            local parent = k and (k.SubType == 4 and k:GetHitboxParentKnife() or k)
            local fam = parent and parent.Parent and parent.Parent.Type == EntityType.ENTITY_FAMILIAR and parent.Parent
            if fam and #ctx.log < 40 then
                local s = k:GetSprite()
                local rel = k.Position - player.Position
                ctx.log[#ctx.log + 1] = string.format("%d%s %s%d at %.0f,%.0f fam %.0f,%.0f col%d ss%.2f", ctx.t, k.SubType == 4 and "H" or "C",
                    s:GetAnimation(), s:GetFrame(), rel.X, rel.Y, (fam.Position - player.Position).X, (fam.Position - player.Position).Y,
                    k.EntityCollisionClass, k.SpriteScale.X)
            end
        end
        return ctx.t >= 20
    end, 21, "one tapped swing")
    plan.note("Incubus club", function(player, ctx)
        return table.concat(ctx.log, " | "):sub(1, 1200) .. " || hits " .. describe(hitsOn("front", ctx.from))
    end)
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_INCUBUS) end)
end)

S.add("MJOLNIR", "familiars", { core = true }, function(plan, id)
    setup(plan, id)
    local function bare(k)
        local ok, path = pcall(function() return k:GetSprite():GetLayer(0):GetSpritesheetPath() end)
        return ok and path and not path:lower():find("conch_mjolnir_club", 1, true)
    end
    local function familiarOf(k)
        if k.SubType == 4 and type(k.GetHitboxParentKnife) == "function" then
            local parent = k:GetHitboxParentKnife()
            k = parent and parent:ToKnife() or k
        end
        return k.Parent and k.Parent.Type == EntityType.ENTITY_FAMILIAR and k.Parent or nil
    end
    for _, item in ipairs({ { "INCUBUS", 0.75 }, { "TWISTED_PAIR", 0.375 } }) do
        local name, share = item[1], item[2]
        plan.act(function(player, ctx)
            if ctx.held then player:RemoveCollectible(ctx.held) end
            ctx.held = CollectibleType["COLLECTIBLE_" .. name]
            player:AddCollectible(ctx.held, 0, false)
            player.Luck = 50
            place(player)
        end)
        plan.wait(20)
        plan.act(function(player, ctx)
            for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
            enemy(player, ctx, "front", Vector(40, 0))
            ctx.t, ctx.from, ctx.bare, ctx.worn, ctx.met = 0, Game():GetFrameCount(), 0, 0, {}
            rig.hold = RIGHT
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            hold(player, ctx, { "front" })
            -- Incubus trails behind the holder, past its swing's reach (0.8 of
            -- the holder's) of the enemy in front: each familiar is held beside
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_FAMILIAR)) do
                local f = e:ToFamiliar()
                if f and f.Player and GetPtrHash(f.Player) == GetPtrHash(player) then
                    f.Position, f.Velocity = player.Position + Vector(0, 16), Vector.Zero
                end
            end
            if ctx.t == 3 then rig.hold = nil end
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
                local k = e:ToKnife()
                -- a knife made this update has not been drawn yet: it is dressed
                -- before its first render, so only a later update can catch it bare
                local key = k and GetPtrHash(k)
                if k and familiarOf(k) and ctx.met[key] then
                    if bare(k) then ctx.bare = ctx.bare + 1 else ctx.worn = ctx.worn + 1 end
                end
                if key then ctx.met[key] = true end
            end
            return ctx.t >= 30
        end, 31, name .. ": one swing")
        plan.check(name .. ": its club and whoosh wear the hammer", function(_, ctx)
            return ctx.worn > 0 and ctx.bare == 0, string.format("hammer %d, bare bone %d", ctx.worn, ctx.bare)
        end)
        plan.check(name .. ": its swing at its share of 1x, its bolt at its share of 3x", function(player, ctx)
            local list = hitsOn("front", ctx.from)
            local swung, struck = 0, 0
            for _, hit in ipairs(list) do
                if hit.source:sub(1, 2) == "3." and hit.extra == "8.1.4"
                    and math.abs(hit.amount - share * player.Damage) <= 0.02 * player.Damage then swung = swung + 1 end
                if hit.source:sub(1, 2) == "1." and hit.extra == "none"
                    and math.abs(hit.amount - share * bolt(player)) <= 0.02 * player.Damage then struck = struck + 1 end
            end
            return swung >= 1 and struck >= 1, string.format("Damage %.2f, hits %s", player.Damage, describe(list))
        end)
        plan.check(name .. ": the holder's own hammer is still one, in the hand", function(player)
            local st = state(player)
            return st ~= nil and st.phase == "hand", "phase " .. tostring(st and st.phase)
        end)
    end
    plan.act(function(player, ctx) if ctx.held then player:RemoveCollectible(ctx.held) end; player.Luck = 0 end)
end)

-- Probe: where the held club's pommel is on screen, to hang the strap there
-- (user: "들고있을때 hook이 안보이거든"). Logs the club's rotations, animation and
-- scale while Isaac walks four ways and swings twice, and marks two guesses at
-- the pommel ring (the Idle cell has it 2.6 px past the pivot, head the other
-- way): red turned by the knife's Rotation, cyan by Rotation + 180. Record the
-- window to see which sits on the ring.
local pommelMarks
if ModCallbacks.MC_POST_KNIFE_RENDER then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_KNIFE_RENDER, function(_, knife)
        if not pommelMarks or knife.SubType == 4 or not knife.Parent or not knife.Parent:ToPlayer() then return end
        local mark = pommelMarks.sprite
        if not mark then
            mark = Sprite()
            mark:Load("gfx/effects/conch_upgrade_pixel.anm2", true)
            mark:Play("Idle", true)
            pommelMarks.sprite = mark
        end
        local at = Isaac.WorldToScreen(knife.Position + knife.PositionOffset)
        local reach = 2.6 * knife.SpriteScale.X
        mark.Scale = Vector(2, 2)
        mark.Color = Color(1, 0, 0, 1)
        mark:Render(at + Vector.FromAngle(knife.Rotation) * reach * 4)
        mark.Color = Color(0, 1, 1, 1)
        mark:Render(at + Vector.FromAngle(knife.Rotation + 180) * reach * 4)
        mark.Color = Color(1, 1, 0, 1)
        mark:Render(at)
    end)
end
S.add("MJOLNIR", "pommel", { probe = true }, function(plan, id)
    setup(plan, id)
    local B = ButtonAction or {}
    local moves = { { "right", B.ACTION_RIGHT }, { "left", B.ACTION_LEFT }, { "up", B.ACTION_UP }, { "down", B.ACTION_DOWN } }
    plan.act(function(player, ctx) pommelMarks = {}; ctx.log = {} end)
    local function sample(player, ctx, label)
        local k = clubs(player)[1]
        if not k then return end
        local spr = k:GetSprite()
        ctx.log[#ctx.log + 1] = string.format("%s: rot %.0f spr %.0f %s/%d flip %s,%s scale %.2f sprScale %.2f,%.2f off %.1f,%.1f at %.1f,%.1f",
            label, k.Rotation, spr.Rotation, spr:GetAnimation(), spr:GetFrame(), tostring(spr.FlipX), tostring(spr.FlipY),
            k.Scale or -1, k.SpriteScale.X, k.SpriteScale.Y, k.PositionOffset.X, k.PositionOffset.Y,
            (k.Position - player.Position).X, (k.Position - player.Position).Y)
    end
    for _, m in ipairs(moves) do
        plan.act(function(player, ctx) place(player); rig.move = m[2]; ctx.t = 0 end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            if ctx.t == 20 then rig.move = nil end
            if ctx.t == 40 then sample(player, ctx, "walked " .. m[1]) end
            return ctx.t >= 45
        end, 46, "walk " .. m[1])
    end
    for _, aim in ipairs({ { "right", RIGHT }, { "down", B.ACTION_SHOOTDOWN } }) do
        plan.act(function(_, ctx) rig.hold = aim[2]; ctx.t = 0 end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            if ctx.t == 2 then rig.hold = nil end
            sample(player, ctx, "swing " .. aim[1] .. " t" .. ctx.t)
            return ctx.t >= 16
        end, 17, "swing " .. aim[1])
        plan.wait(20)
    end
    plan.note("pommel", function(_, ctx) return table.concat(ctx.log, " | ") end)
    plan.act(function() pommelMarks = nil end)
end)

-- Probe: short holds with the items that charge the bone (user: "몬스트로 눈물나갔는데
-- 왜 패스야 그리고 혈사구체나갔는데 왜 패스야"): for holds of 3, 6 and 9 updates (all
-- under the throw's 12), the swings, stray tears and Brimstone balls.
S.add("MJOLNIR", "shorthold", { probe = true }, function(plan, id)
    setup(plan, id)
    for _, item in ipairs({ "BRIMSTONE", "MONSTROS_LUNG", "CHOCOLATE_MILK", "CURSED_EYE", "C_SECTION" }) do
        plan.act(function(player, ctx)
            if ctx.held then player:RemoveCollectible(ctx.held) end
            ctx.held = CollectibleType["COLLECTIBLE_" .. item]
            player:AddCollectible(ctx.held, 0, false)
            place(player)
            ctx.rows = {}
        end)
        plan.wait(15)
        for _, n in ipairs({ 3, 6, 9 }) do
            plan.act(function(player, ctx)
                clearShots(player)
                ctx.t, ctx.strayTears, ctx.strayBalls, ctx.swings, ctx.wasSwinging = 0, {}, {}, 0, false
                rig.hold = RIGHT
            end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                player.Velocity = Vector.Zero
                if ctx.t > n then rig.hold = nil end
                local _, hitboxes = clubs(player)
                local swinging = #hitboxes > 0
                if swinging and not ctx.wasSwinging then ctx.swings = ctx.swings + 1 end
                ctx.wasSwinging = swinging
                strays(player, ctx)
                return ctx.t >= n + 40
            end, n + 41, item .. ": hold " .. n)
            plan.act(function(player, ctx)
                local tears, balls = strayCount(ctx)
                local st = state(player)
                ctx.rows[#ctx.rows + 1] = string.format("hold %d: swings %d, tears %d, balls %d, phase %s", n, ctx.swings,
                    tears, balls, tostring(st and st.phase))
            end)
        end
        plan.note(item, function(_, ctx) return table.concat(ctx.rows, " | ") end)
    end
    plan.act(function(player, ctx) if ctx.held then player:RemoveCollectible(ctx.held) end end)
end)

-- Extra hammers (user: "멀티샷일때 돌리는 망치 늘어나게", "인큐페어같은애들도 똑같이
-- 돌릴때 여러개로 돌리고 고정도", "펫이 던진건 안박히는중인거같은데", "몬스트로 폐가
-- 원래 눈물을 샷건처럼 쏘잖아 그 눈물들이 전부 망치가 되어서 던지는거라고"): with
-- each item, the hammers swung round (one per shot, round the holder and each
-- familiar, their clubs hidden), the hammers planted by the throw (one per
-- shot, Monstro's Lung's whole burst) and the familiars' planted too, and all
-- back in hand after the recall.
S.add("MJOLNIR", "shots", { core = true }, function(plan, id)
    setup(plan, id)
    local function clubsShown(player)
        local shown = 0
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
            local k = e:ToKnife()
            -- a spin's club is seen through (alpha 0): the hammer is drawn there
            if k and k.SubType ~= 4 and (k.Variant == 1 or k.Variant == 2) and k.Visible and k.Color.A > 0 then shown = shown + 1 end
        end
        return shown
    end
    local function lungShots() return ConchBlessing.mjolnir.data.lungShots end
    for _, row in ipairs({
        { combo = { "INNER_EYE" }, shots = 3 }, { combo = { "MUTANT_SPIDER" }, shots = 4 },
        { combo = { "20_20" }, shots = 2 }, { combo = { "THE_WIZ" }, shots = 2 },
        { combo = { "MONSTROS_LUNG" }, shots = 1, lung = true },
        { combo = { "INCUBUS" }, shots = 1, pets = 1 }, { combo = { "TWISTED_PAIR" }, shots = 1, pets = 2 },
        { combo = { "INCUBUS", "INNER_EYE" }, shots = 3, pets = 1 },
        { combo = { "INCUBUS", "BRIMSTONE" }, shots = 1, pets = 1 },
        { combo = { "INCUBUS", "MONSTROS_LUNG" }, shots = 1, pets = 1, lung = true },
        -- Epic Fetus lobs: with Monstro's Lung its 3 or 4 rockets a shot
        { combo = { "EPIC_FETUS", "MONSTROS_LUNG" }, shots = 1, lob = { 3, 4 } },
        { combo = { "EPIC_FETUS", "INNER_EYE" }, shots = 3, lob = { 3, 3 } },
    }) do
        local item = table.concat(row.combo, "+")
        local pets = row.pets or 0
        local function thrown() return row.lung and lungShots() or row.shots end
        plan.act(function(player, ctx)
            for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end
            ctx.helds = {}
            for _, name in ipairs(row.combo) do
                local itemId = CollectibleType["COLLECTIBLE_" .. name]
                if itemId then player:AddCollectible(itemId, 0, false); ctx.helds[#ctx.helds + 1] = itemId end
            end
            place(player)
        end)
        plan.wait(20)
        plan.act(function(player, ctx)
            for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
            ctx.t, ctx.spun, ctx.planted = 0, nil, nil
            rig.hold = RIGHT
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            local st = state(player)
            if ctx.t == 30 then
                local mine, theirs = 0, 0
                for _, h in ipairs(st and st.spinHammers or {}) do
                    local e = h.who.Ref
                    if e and e.Type == EntityType.ENTITY_PLAYER then mine = mine + 1 else theirs = theirs + 1 end
                end
                ctx.spun = { mine, theirs, clubsShown(player) }
            end
            if ctx.t == 40 then rig.hold = nil end
            if ctx.t == (row.lob and 130 or 100) then
                local mine, theirs = 0, 0
                for _, h in ipairs(spotsOf(st)) do
                    local home = h.home and h.home.Ref
                    if home and GetPtrHash(home) == GetPtrHash(player) then mine = mine + 1 else theirs = theirs + 1 end
                end
                ctx.planted = { tostring(st and st.phase), mine, theirs }
            end
            return ctx.t >= (row.lob and 130 or 100)
        end, 131, item .. ": a 40-update hold")
        if not row.lob then
            plan.check(string.format("%s: %d hammers swung round the holder and %d round the familiars, clubs hidden", item,
                row.shots, row.shots * pets), function(_, ctx)
                local spun = ctx.spun or { 0, 0, -1 }
                return spun[1] == row.shots and spun[2] == row.shots * pets and spun[3] == 0,
                    string.format("%d round the holder, %d round familiars, %d clubs shown", spun[1], spun[2], spun[3])
            end)
        end
        plan.check(string.format("%s: the throw plants one hammer a shot (%s), the familiars' as many each", item,
            row.lob and string.format("lobbed: %d to %d", row.lob[1], row.lob[2])
            or row.lung and "Monstro's Lung: its burst" or tostring(row.shots)), function(_, ctx)
            local planted = ctx.planted or { "?", 0, 0 }
            if row.lob then
                return planted[1] == "planted" and planted[2] >= row.lob[1] and planted[2] <= row.lob[2],
                    string.format("phase %s, %d planted", planted[1], planted[2])
            end
            return planted[1] == "planted" and planted[2] == thrown() and planted[3] == thrown() * pets,
                string.format("phase %s, %d planted, %d of the familiars'", planted[1], planted[2], planted[3])
        end)
        plan.act(function(_, ctx) ctx.t = 0 end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            local st = state(player)
            rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
            return st ~= nil and st.phase == "hand" and not st.hammers and ctx.t > 10
        end, 300, item .. ": called back")
        plan.check(item .. ": every hammer back, the holder's and the familiars' clubs in hand", function(player)
            local st = state(player)
            local shown = clubsShown(player)
            return st ~= nil and st.phase == "hand" and not st.hammers and shown >= 1 + pets,
                string.format("phase %s, pets out %s, %d clubs shown", tostring(st and st.phase), tostring(st and st.hammers ~= nil), shown)
        end)
    end
    plan.act(function(player, ctx) for _, held in ipairs(ctx.helds or {}) do player:RemoveCollectible(held) end end)
end, { "inner_eye", "mutant_spider", "20_20", "the_wiz", "monstros_lung", "incubus", "twisted_pair" })

-- Probe: world units to screen pixels (the field ring is drawn in screen
-- pixels; user: "망치 박힌거 영역 들어와있는데 공격안되는 경우도있는데").
S.add("MJOLNIR", "screen", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.note("100 world units on screen", function(player)
        local a, b = Isaac.WorldToScreen(player.Position), Isaac.WorldToScreen(player.Position + Vector(100, 0))
        local c = Isaac.WorldToScreen(player.Position + Vector(0, 100))
        local api = type(Isaac.WorldToScreenDistance) == "function" and Isaac.WorldToScreenDistance(Vector(100, 0)) or nil
        return string.format("x %.2f, y %.2f, WorldToScreenDistance %s", (b - a).X, (c - a).Y, api and string.format("%.2f", api.X) or "none")
    end)
end)

-- Probe: how far a swing really reaches (user: "실제 공격범위만큼 돌리는걸로해줘"),
-- in front and to the side, per range: the farthest distance an enemy is hit
-- from, and the hitboxes' geometry (centre distance, Size, SizeMulti, Scale).
-- What the engine moves when range pushes the swing's hitbox out: per update
-- of a swing to the right, the club's and the hitbox's knife distance, their
-- distance from the player, Size, Scale, RotationOffset and PositionOffset.
-- Probe only (`cb test mjolnir swingbox`).
S.add("MJOLNIR", "swingbox", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(_, ctx) ctx.cleanupFns = ctx.cleanupFns or {}; table.insert(ctx.cleanupFns, function() forcedRange = nil end) end)
    for _, range in ipairs({ 260, 700 }) do
        plan.act(function(player, ctx)
            forcedRange = range
            player:AddCacheFlags(CacheFlag.CACHE_RANGE)
            player:EvaluateItems()
        end)
        plan.wait(30)
        plan.act(function(player, ctx) place(player); ctx.t, ctx.log = 0, {}; rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            if ctx.t > 3 then rig.hold = nil end
            local main, hitboxes = clubs(player)
            local function row(tag, k)
                local function n(f) local ok, v = pcall(f); return ok and v or -1 end
                ctx.log[#ctx.log + 1] = string.format("%d%s d%.1f far%.1f ang%.0f sz%.1f sc%.2f ro%.0f po%.1f,%.1f", ctx.t, tag,
                    n(function() return k:GetKnifeDistance() end), k.Position:Distance(player.Position),
                    (k.Position - player.Position):GetAngleDegrees(), k.Size, k.Scale or -1, k.RotationOffset or -1,
                    k.PositionOffset.X, k.PositionOffset.Y)
            end
            if #hitboxes > 0 and #ctx.log < 40 then
                for _, k in ipairs(main) do row("C", k) end
                for _, k in ipairs(hitboxes) do row("H", k) end
            end
            return ctx.t >= 14
        end, 15, "swing at range " .. range)
        plan.note("range " .. range, function(player, ctx)
            return ("TearRange %.0f: "):format(player.TearRange) .. table.concat(ctx.log, " | "):sub(1, 1400)
        end)
    end
    plan.act(function(player)
        forcedRange = nil
        player:AddCacheFlags(CacheFlag.CACHE_RANGE)
        player:EvaluateItems()
    end)
end)

-- Range grows the swing where it is instead of pushing it out (see
-- `swingGrow`; user: "때리는 위치가아니라 그냥 때리는 범위가 전체적으로 커지는건데"):
-- which enemies in front, to the side and behind a swing to the right hits at
-- TearRange 260 and 700, and how far out the hitbox goes (`cb test mjolnir swingarea`).
S.add("MJOLNIR", "swingarea", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(_, ctx)
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function() forcedRange = nil end)
    end)
    local spots = {}
    for _, distance in ipairs({ 16, 40, 72, 96, 120, 136, 160 }) do spots[#spots + 1] = { "front", distance, 0, distance } end
    for _, distance in ipairs({ 24, 48 }) do spots[#spots + 1] = { "side", 0, distance, distance } end
    for _, distance in ipairs({ 24, 40 }) do spots[#spots + 1] = { "back", -distance, 0, distance } end
    local function set(list) local s = {}; for _, v in ipairs(list) do s[v] = true end; return s end
    for _, range in ipairs({ 260, 700 }) do
        plan.act(function(player, ctx)
            forcedRange = range
            player:AddCacheFlags(CacheFlag.CACHE_RANGE)
            player:EvaluateItems()
            ctx.far, ctx.hit, ctx.missed = 0, { front = {}, side = {}, back = {} }, 0
        end)
        plan.wait(4)
        for _, spot in ipairs(spots) do
            local side, dx, dy, distance = spot[1], spot[2], spot[3], spot[4]
            plan.act(function(player, ctx)
                place(player)
                for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
                enemy(player, ctx, "d", Vector(dx, dy))
                ctx.t, ctx.from, ctx.swungAt = 0, Game():GetFrameCount(), nil
            end)
            plan.wait(2)
            plan.act(function(_, ctx) ctx.t = 0; rig.hold = RIGHT end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                player.Velocity = Vector.Zero
                hold(player, ctx, { "d" })
                local _, hitboxes = clubs(player)
                if #hitboxes > 0 and not ctx.swungAt then ctx.swungAt = ctx.t end
                if ctx.swungAt or ctx.t > 40 then rig.hold = nil end
                for _, h in ipairs(hitboxes) do ctx.far = math.max(ctx.far, h.Position:Distance(player.Position)) end
                return (ctx.swungAt and ctx.t >= ctx.swungAt + 14) or ctx.t > 60
            end, 61, side .. " " .. distance)
            plan.act(function(_, ctx)
                if not ctx.swungAt then ctx.missed = ctx.missed + 1
                elseif #hitsOn("d", ctx.from) > 0 then ctx.hit[side][#ctx.hit[side] + 1] = distance end
            end)
        end
        local function report(player, ctx)
            return string.format("TearRange %.0f: hitbox out to %.1f, no swing %d; hit front [%s], side [%s], back [%s]",
                player.TearRange, ctx.far, ctx.missed, table.concat(ctx.hit.front, ","), table.concat(ctx.hit.side, ","),
                table.concat(ctx.hit.back, ","))
        end
        if range == 260 then
            plan.check("at 260 the engine's own swing: in front to 72, not 96, nothing behind", function(player, ctx)
                local front, back = set(ctx.hit.front), set(ctx.hit.back)
                return ctx.missed == 0 and front[16] and front[40] and front[72] and not front[96] and not next(back),
                    report(player, ctx)
            end)
        else
            plan.check("at 700 the hitbox stays by the holder and the swing grows: in front from 16 to 136 (the engine's 8 + 0.15 x 440 + 64), not 160, not behind", function(player, ctx)
                local front, back = set(ctx.hit.front), set(ctx.hit.back)
                return ctx.missed == 0 and ctx.far <= 12 and front[16] and front[40] and front[72] and front[96] and front[120]
                    and front[136] and not front[160] and not next(back), report(player, ctx)
            end)
        end
    end
    plan.act(function(player)
        forcedRange = nil
        player:AddCacheFlags(CacheFlag.CACHE_RANGE)
        player:EvaluateItems()
    end)
end)

S.add("MJOLNIR", "reach", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(_, ctx) ctx.cleanupFns = ctx.cleanupFns or {}; table.insert(ctx.cleanupFns, function() forcedRange = nil end) end)
    for _, range in ipairs({ 260, 400, 700 }) do
        plan.act(function(player, ctx)
            forcedRange = range
            player:AddCacheFlags(CacheFlag.CACHE_RANGE)
            player:EvaluateItems()
            ctx.geometry, ctx.reach = nil, { front = {}, side = {} }
        end)
        plan.wait(4)
        for _, side in ipairs({ "front", "side" }) do
            for distance = 24, 120, 8 do
                plan.act(function(player, ctx)
                    place(player)
                    for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
                    local offset = side == "front" and Vector(distance, 0) or Vector(0, distance)
                    local npc = enemy(player, ctx, "d", offset)
                    ctx.size = npc.Size
                    ctx.t, ctx.from = 0, Game():GetFrameCount()
                end)
                plan.wait(2)
                plan.act(function(_, ctx) ctx.t = 0; rig.hold = RIGHT end)
                plan.waitUntil(function(player, ctx)
                    ctx.t = ctx.t + 1
                    player.Velocity = Vector.Zero
                    hold(player, ctx, { "d" })
                    local _, hitboxes = clubs(player)
                    if #hitboxes > 0 or ctx.t > 4 then rig.hold = nil end
                    for _, h in ipairs(hitboxes) do
                        local far = h.Position:Distance(player.Position)
                        local g = ctx.geometry
                        if not g or far > g.far then
                            ctx.geometry = { far = far, size = h.Size, multi = h.SizeMulti, scale = h.Scale,
                                angle = (h.Position - player.Position):GetAngleDegrees() }
                        end
                    end
                    return ctx.t >= 16
                end, 17, side .. " " .. distance)
                plan.act(function(_, ctx)
                    if #hitsOn("d", ctx.from) > 0 then ctx.reach[side][#ctx.reach[side] + 1] = distance end
                end)
            end
        end
        plan.note("range " .. range, function(player, ctx)
            local g = ctx.geometry or { far = -1, size = -1, multi = Vector(0, 0), scale = -1, angle = 0 }
            return string.format("TearRange %.0f, enemy size %.1f: hit in front at [%s], to the side at [%s]; hitbox out to %.1f (angle %.0f), Size %.1f, SizeMulti %.2f,%.2f, Scale %.2f",
                player.TearRange, ctx.size or -1, table.concat(ctx.reach.front, ","), table.concat(ctx.reach.side, ","),
                g.far, g.angle, g.size, g.multi.X, g.multi.Y, g.scale)
        end)
    end
    plan.act(function(player)
        forcedRange = nil
        player:AddCacheFlags(CacheFlag.CACHE_RANGE)
        player:EvaluateItems()
    end)
end)

-- How much of the screen Mjolnir's EID covers (user: "실제 적용해서 화면 얼마나
-- 가리나 확인좀"): its pedestal beside the holder alone, then with Brimstone and
-- 파동 held (EID's override line and the synergy line added), then 지뢰's
-- pedestal with Mjolnir held ("묠니르에 의해 무효화"). Run under a game-window
-- recording; each view stays 5 seconds and logs "[EIDLOOK] <view>" as it starts.
-- Probe: scripted attack inputs around a throw and its recall (user: "날아가는
-- 중에 캔슬하고 다시 던지는키 누르면 차징이 안되고 던진다", "가끔 멀티샷 없는데도 두개씩
-- 나가는버그"). Each script drives the press per update; the log shows every
-- throw with the update it came and how long the press that made it had been
-- held, and the most hammers out at once.
local INPUT_SCRIPTS = {
    -- a throw, a tap to call it back, then an 8-update press once it is home
    { "recall tap, short press", function(c)
        if c.stage == 0 then if c.t <= 60 then return true end c.stage = 1 end
        if c.stage == 1 then if c.phase ~= "hand" then c.stage, c.mark = 2, c.t end return false end
        if c.stage == 2 then
            if c.t - c.mark < 4 then return false end
            if c.t - c.mark < 6 then return true end
            if c.phase == "hand" then c.stage, c.mark = 3, c.t end
            return false
        end
        if c.stage == 3 then return c.t - c.mark >= 3 and c.t - c.mark < 11 end
    end },
    -- the press that calls it back held on through the catch and 15 updates more
    { "recall held through the catch", function(c)
        if c.stage == 0 then if c.t <= 60 then return true end c.stage = 1 end
        if c.stage == 1 then if c.phase ~= "hand" then c.stage, c.mark = 2, c.t end return false end
        if c.stage == 2 then
            if c.t - c.mark < 4 then return false end
            if c.phase == "hand" then c.stage, c.mark = 3, c.t end
            return true
        end
        if c.stage == 3 then return c.t - c.mark < 15 end
    end },
    -- a tap calls it back, a new press begins on its way home and is held 10 past the catch
    { "press on the way home", function(c)
        if c.stage == 0 then if c.t <= 60 then return true end c.stage = 1 end
        if c.stage == 1 then if c.phase ~= "hand" then c.stage, c.mark = 2, c.t end return false end
        if c.stage == 2 then
            local s = c.t - c.mark
            if s < 4 then return false end
            if s < 6 then return true end
            if s < 8 then return false end
            if c.phase == "hand" then c.stage, c.mark = 3, c.t end
            return true
        end
        if c.stage == 3 then return c.t - c.mark < 10 end
    end },
    -- taps every 3 updates for 2 seconds after the throw
    { "tapping", function(c)
        if c.stage == 0 then if c.t <= 60 then return true end c.stage, c.mark = 1, c.t end
        local s = c.t - c.mark
        return s >= 4 and s < 64 and (s // 3) % 2 == 0
    end },
    -- a swing, then a press inside the bone's fire delay held long
    { "swing then a quick long press", function(c)
        if c.t <= 3 then return true end
        if c.t <= 5 then return false end
        return c.t <= 50
    end },
}
-- the recall press in another direction (user: "같은방향이아니라 다른방향눌러서그런가
-- 캔슬하고?"): up to call it back, then right again
local UP = ButtonAction and ButtonAction.ACTION_SHOOTUP
INPUT_SCRIPTS[#INPUT_SCRIPTS + 1] = { "recall up, short press right", function(c)
    if c.stage == 0 then if c.t <= 60 then return true end c.stage = 1 end
    if c.stage == 1 then if c.phase ~= "hand" then c.stage, c.mark = 2, c.t end return false end
    if c.stage == 2 then
        if c.t - c.mark < 4 then return false end
        if c.t - c.mark < 6 then return UP end
        if c.phase == "hand" then c.stage, c.mark = 3, c.t end
        return false
    end
    if c.stage == 3 then return c.t - c.mark >= 3 and c.t - c.mark < 11 end
end }
INPUT_SCRIPTS[#INPUT_SCRIPTS + 1] = { "recall up held through the catch", function(c)
    if c.stage == 0 then if c.t <= 60 then return true end c.stage = 1 end
    if c.stage == 1 then if c.phase ~= "hand" then c.stage, c.mark = 2, c.t end return false end
    if c.stage == 2 then
        if c.t - c.mark < 4 then return false end
        if c.phase == "hand" then c.stage, c.mark = 3, c.t end
        return UP
    end
    if c.stage == 3 then return c.t - c.mark < 15 and UP end
end }
-- turning the aim while it flies out: up, then right, then up again
INPUT_SCRIPTS[#INPUT_SCRIPTS + 1] = { "turning the aim mid-flight", function(c)
    if c.stage == 0 then if c.t <= 60 then return true end c.stage = 1 end
    if c.stage == 1 then if c.phase ~= "hand" then c.stage, c.mark = 2, c.t end return false end
    local s = c.t - c.mark
    if s < 2 then return UP end
    if s < 6 then return true end
    if s < 40 then return UP end
    return false
end }
-- thrown right, called back, then right or left pressed on its way home, held
-- 20 updates or tapped (user: "돌아오는중에 오른쪽누르거나 땐상태에서 왼쪽키 누르는")
for _, way in ipairs({ { "right", true }, { "left", LEFT } }) do
    for _, long in ipairs({ 20, 3 }) do
        INPUT_SCRIPTS[#INPUT_SCRIPTS + 1] = { "recall, " .. way[1] .. " on the way home for " .. long, function(c)
            if c.stage == 0 then if c.t <= 60 then return true end c.stage = 1 end
            if c.stage == 1 then if c.phase ~= "hand" then c.stage, c.mark = 2, c.t end return false end
            local s = c.t - c.mark
            if s < 4 then return false end
            if s < 6 then return true end
            if s < 7 then return false end
            if s < 7 + long then return way[2] end
            return false
        end }
    end
end
-- a swing (a 3-update tap), a gap, then a 40-update hold, for every gap 1 to 21
for gap = 1, 21, 2 do
    INPUT_SCRIPTS[#INPUT_SCRIPTS + 1] = { "tap, gap " .. gap .. ", hold 40", function(c)
        if c.t <= 3 then return true end
        if c.t <= 3 + gap then return false end
        return c.t <= 3 + gap + 40
    end }
end

local DOWN_MOVE = ButtonAction and ButtonAction.ACTION_DOWN
local UP_MOVE = ButtonAction and ButtonAction.ACTION_UP
S.add("MJOLNIR", "inputs", { probe = true }, function(plan, id)
    setup(plan, id)
    -- still, every script; walking up and down (user: "움직이면서 해보고"), the
    -- throw and recall scripts
    for _, run in ipairs({ { "NOTHING", false }, { "NOTHING", true }, { "BRIMSTONE", false } }) do
        local set, moving = run[1], run[2]
        plan.act(function(player, ctx)
            if ctx.held then player:RemoveCollectible(ctx.held) end
            ctx.held = set ~= "NOTHING" and CollectibleType["COLLECTIBLE_" .. set] or nil
            if ctx.held then player:AddCollectible(ctx.held, 0, false) end
        end)
        plan.wait(8)
        for _, script in ipairs(INPUT_SCRIPTS) do
          if not ((moving or set ~= "NOTHING") and script[1]:find("^tap, gap")) then
            local label = set .. (moving and " walking" or "") .. ": " .. script[1]
            plan.act(function(player, ctx)
                place(player)
                clearShots(player)
                ctx.c = { t = 0, stage = 0, phase = "hand" }
                ctx.events, ctx.most, ctx.pressed, ctx.lastPhase, ctx.flying = {}, 0, 0, "hand", false
            end)
            plan.waitUntil(function(player, ctx)
                local c = ctx.c
                c.t = c.t + 1
                if moving then
                    rig.move = (c.t // 20) % 2 == 0 and DOWN_MOVE or UP_MOVE
                else
                    player.Velocity = Vector.Zero
                end
                local st = state(player)
                c.phase = st and st.phase or "?"
                local r = script[2](c)
                rig.hold = (r == true and RIGHT) or (type(r) == "number" and r) or nil
                local press = rig.hold ~= nil
                ctx.pressed = press and ctx.pressed + 1 or 0
                local main = clubs(player)
                local flying = main[1] ~= nil and main[1]:IsFlying()
                local out = flying and 1 or 0
                for _, h in ipairs(hammersOf(st)) do if not h.auto then out = out + 1 end end
                ctx.most = math.max(ctx.most, out)
                local w = player:GetWeapon(1)
                if flying and not ctx.flying then
                    ctx.events[#ctx.events + 1] = string.format("t%d club thrown (press %d, charge %.0f)", c.t, ctx.pressed,
                        w and w:GetCharge() or -1)
                end
                if c.phase ~= ctx.lastPhase then
                    ctx.events[#ctx.events + 1] = string.format("t%d %s>%s%s (press %d, charge %.0f, can shoot %s)", c.t,
                        ctx.lastPhase, c.phase, "", ctx.pressed, w and w:GetCharge() or -1,
                        tostring(player:CanShoot()))
                end
                ctx.flying, ctx.lastPhase = flying, c.phase
                return c.t >= 160
            end, 161, label)
            plan.note(label, function(_, ctx)
                return string.format("most out at once %d: %s", ctx.most, table.concat(ctx.events, "; "))
            end)
            plan.act(function(_, ctx) rig.hold, rig.move, ctx.t = nil, nil, 0 end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                local st = state(player)
                -- a planted hammer waits for a press to come home
                rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
                return st ~= nil and st.phase == "hand" and player:CanShoot() and ctx.t > 10
            end, 180, "back in hand")
            plan.wait(25)
          end
        end
    end
    plan.act(function(player, ctx) if ctx.held then player:RemoveCollectible(ctx.held) end end)
end)

-- A throw, then the press that calls it back held on past the catch: it
-- charges from the catch as a fresh press, nothing thrown before letting go,
-- and throws when let go 50 later (user: "날아가는 중에 캔슬하고 다시 던지는키 누르면
-- 차징이 안되고 던진다", then "캔슬시킨 키 꾹누르면 차징안되는것도 좀 부자연스러워서
-- 근본적인 원인을 해결해줘"); the next press charges as usual. Plain bone,
-- Brimstone, and Epic Fetus, whose rocket went up at the catch with the press
-- still held (user: "에픽 망치 회수하고 꾹누르면 바로 돌아와서 발사되는 문제").
local M_THROW_HOLD = 12 -- mjolnir.data.throwHold, the charge's lock and spin
S.add("MJOLNIR", "spent", { core = true }, function(plan, id)
    setup(plan, id)
    -- thrown: a club or hammer out, or Epic Fetus's lob up
    local function thrown(player, st)
        local club = clubs(player)[1]
        return club ~= nil and club:IsFlying() or st ~= nil and (st.phase == "out" or st.phase == "lob")
    end
    for _, set in ipairs({ "NOTHING", "BRIMSTONE", "EPIC_FETUS" }) do
        local lobbed = set == "EPIC_FETUS"
        plan.act(function(player, ctx)
            if ctx.held then player:RemoveCollectible(ctx.held) end
            ctx.held = set ~= "NOTHING" and CollectibleType["COLLECTIBLE_" .. set] or nil
            if ctx.held then player:AddCollectible(ctx.held, 0, false) end
            place(player)
            clearShots(player)
        end)
        plan.wait(8)
        plan.act(function(_, ctx)
            ctx.t, ctx.stage, ctx.throws, ctx.flying, ctx.caughtAt = 0, 0, 0, false, nil
            ctx.secondAt, ctx.spunAt, ctx.releasedAt = nil, nil, nil
            rig.hold = RIGHT
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            local st = state(player)
            local phase = st and st.phase or "?"
            local flying = thrown(player, st)
            if flying and not ctx.flying then
                ctx.throws = ctx.throws + 1
                if ctx.throws == 2 then ctx.secondAt = ctx.t end
            end
            ctx.flying = flying
            if ctx.stage == 4 and st and st.spinAt and not ctx.spunAt then ctx.spunAt = ctx.t end
            if ctx.stage == 0 then
                if ctx.t >= 50 then rig.hold, ctx.stage = nil, 1 end
            elseif ctx.stage == 1 then
                -- a lob is called back only once it has landed
                if phase == (lobbed and "planted" or "out") then ctx.stage, ctx.mark = 2, ctx.t end
            elseif ctx.stage == 2 then
                if ctx.t - ctx.mark >= 4 then rig.hold, ctx.stage = RIGHT, 3 end
            elseif ctx.stage == 3 then
                if phase == "hand" then ctx.stage, ctx.mark, ctx.caughtAt = 4, ctx.t, ctx.t end
            elseif ctx.stage == 4 then
                if ctx.t - ctx.mark >= 50 then rig.hold, ctx.stage, ctx.mark, ctx.releasedAt = nil, 5, ctx.t, ctx.t end
            elseif ctx.stage == 5 then
                if ctx.t - ctx.mark >= 10 then return true end
            end
            return false
        end, 280, set .. ": thrown, called back with a press held 50 past the catch, let go")
        plan.check(set .. ": the held press charges from the catch and throws only when let go", function(player, ctx)
            local st = state(player)
            local spun = ctx.spunAt and ctx.caughtAt and ctx.spunAt - ctx.caughtAt
            -- Epic Fetus holds its rocket ready instead of the spin
            return ctx.throws == 2 and ctx.secondAt ~= nil and ctx.secondAt >= ctx.releasedAt
                and (lobbed or spun ~= nil and spun >= M_THROW_HOLD) and st ~= nil,
                string.format("throws %d, second at %s (caught at %s, let go at %s), spun %s after the catch", ctx.throws,
                    tostring(ctx.secondAt), tostring(ctx.caughtAt), tostring(ctx.releasedAt), tostring(spun))
        end)
        plan.act(function(_, ctx) ctx.t = 0 end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            local st = state(player)
            rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
            return st ~= nil and st.phase == "hand" and player:CanShoot() and ctx.t > 10
        end, 180, set .. ": back in hand after the second throw")
        plan.act(function(_, ctx) ctx.t, ctx.throws, ctx.flying = 0, 0, false; rig.hold = RIGHT end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            if ctx.t == 50 then rig.hold = nil end
            local flying = thrown(player, state(player))
            if flying and not ctx.flying then ctx.throws = ctx.throws + 1 end
            ctx.flying = flying
            return ctx.t > 50 and ctx.throws > 0 or ctx.t > 90
        end, 91, set .. ": a fresh press held 50")
        plan.check(set .. ": a fresh press charges and throws again", function(_, ctx)
            return ctx.throws == 1, string.format("throws %d", ctx.throws)
        end)
        plan.act(function(_, ctx) ctx.t = 0 end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            local st = state(player)
            rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
            return st ~= nil and st.phase == "hand" and player:CanShoot() and ctx.t > 10
        end, 180, set .. ": back in hand")
    end
    plan.act(function(player, ctx) if ctx.held then player:RemoveCollectible(ctx.held) end end)
end)

-- Charging swings the hammer round (user: "차징중에는 망치를 빙빙 돌리는거 가능한가?
-- 이거는 번개안되는 내데미지 피해로", then "돌리는것도 번개 터지게 해주고, 실제
-- 공격범위만큼 돌리는걸로해줘"): an enemy beside the holder and one 60 out (a
-- swing reaches 64) take the holder's damage as the head passes, each hit
-- calling a bolt at luck 30; one 100 out is never touched. At 3.3 tears, where
-- the spin turns at its old speed (see `spinrate`).
S.add("MJOLNIR", "spin", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx)
        setFireDelay(player, 8)
        player.Luck = 30
        enemy(player, ctx, "beside", Vector(0, 32))
        enemy(player, ctx, "out", Vector(-60, 0))
        enemy(player, ctx, "far", Vector(0, -100))
    end)
    ready(plan, { "beside", "out", "far" })
    plan.act(function(_, ctx) ctx.t, ctx.from, ctx.hidden = 0, Game():GetFrameCount(), 0; rig.hold = RIGHT end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        hold(player, ctx, { "beside", "out", "far" })
        local main = clubs(player)
        if ctx.t > 14 and main[1] and not main[1].Visible then ctx.hidden = ctx.hidden + 1 end
        if ctx.t == 14 then ctx.spinFrom = Game():GetFrameCount() end
        return ctx.t >= 50
    end, 51, "held 50 updates")
    plan.check("swinging round as far as a swing reaches: the holder's damage, a bolt with each", function(player, ctx)
        local near, out, far = hitsOn("beside", ctx.spinFrom), hitsOn("out", ctx.spinFrom), hitsOn("far", ctx.spinFrom)
        local spins, bolts = count(near, player.Damage), count(near, bolt(player))
        return spins >= 2 and bolts == spins and count(out, player.Damage) >= 1 and #far == 0 and ctx.hidden >= 30,
            string.format("Damage %.2f, beside %s, 60 out %s, 100 out %s, bone hidden %d updates", player.Damage,
                describe(near), describe(out), describe(far), ctx.hidden)
    end)
    plan.act(function(_, ctx) rig.hold, ctx.t = nil, 0 end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        local st = state(player)
        rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
        return st ~= nil and st.phase == "hand" and player:CanShoot() and ctx.t > 10
    end, 180, "back in hand")
    plan.act(function(player) setFireDelay(player, nil) end)
end)

-- The spin turns with the fire rate (user: "돌리는 속도 스탯 비례해서 빠르게
-- 해도되나?", "연사 비례하고 연사가 높아야 지금수준으로 되게 해줘", "좀 더 빠르게
-- 할 수는 있는데 적당히 조절하라는거였어", "기본연사때 너무 느린데 저점 보완에
-- 고점 고정하는법없나"), an enemy beside hit once a turn (user: "같이 빨라짐"):
-- the updates between its hits are a turn, 12 / the rate (12 at 3.3 tears, the
-- old speed; 8 at 15, the fastest; 18.8 at Mjolnir's own 1.36).
S.add("MJOLNIR", "spinrate", { core = true }, function(plan, id)
    setup(plan, id)
    local M = ConchBlessing.mjolnir
    plan.act(function(player, ctx)
        player.Luck = -10
        ctx.rows, ctx.bad = {}, 0
        enemy(player, ctx, "beside", Vector(0, 32))
    end)
    ready(plan, { "beside" })
    for _, delay in ipairs({ false, 8, 1 }) do
        local label = delay and string.format("MaxFireDelay %d", delay) or "own rate"
        plan.act(function(player, ctx)
            setFireDelay(player, delay or nil)
            ctx.t, ctx.from, ctx.rate = 0, nil, nil
            rig.hold = RIGHT
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            hold(player, ctx, { "beside" })
            local st = state(player)
            if st and st.spinAt and not ctx.from then ctx.from, ctx.rate = Game():GetFrameCount(), st.spinRate end
            -- three turns once spinning
            return ctx.rate ~= nil and Game():GetFrameCount() - ctx.from >= 3 * 12 / ctx.rate + 4
        end, 200, label .. ": spun three turns")
        plan.act(function(player, ctx)
            local frames = {}
            for _, hit in ipairs(hitsOn("beside", ctx.from)) do
                if math.abs(hit.amount - player.Damage) <= 0.01 * player.Damage + 0.001 then frames[#frames + 1] = hit.frame end
            end
            local gaps = {}
            for i = 2, #frames do gaps[#gaps + 1] = frames[i] - frames[i - 1] end
            local want = 12 / ctx.rate
            local ok = #gaps >= 2
            for _, g in ipairs(gaps) do if math.abs(g - want) > 1.5 then ok = false end end
            if not ok then ctx.bad = ctx.bad + 1 end
            ctx.rows[#ctx.rows + 1] = string.format("%s: %.1f tears, rate %.2f, turn %.1f, hits every [%s]", label,
                30 / (player.MaxFireDelay + 1), ctx.rate, want, table.concat(gaps, " "))
            rig.hold, ctx.t = nil, 0
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            local st = state(player)
            rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
            return st ~= nil and st.phase == "hand" and player:CanShoot() and ctx.t > 10
        end, 300, label .. ": back in hand")
    end
    plan.check("the spin turns with the fire rate, an enemy beside hit once a turn", function(player, ctx)
        local d = M.data
        return ctx.bad == 0 and #ctx.rows == 3, table.concat(ctx.rows, " | ")
            .. string.format(" (%.2fx from %.1f tears, by the square root below, at least %.2fx)", d.spinMax, d.spinTopTears, d.spinMin)
    end)
    plan.act(function(player) setFireDelay(player, nil) end)
end)

-- Flat Stone (user: "Flat Stone은 퉁퉁 튕기잖아. 튕길때마다 번개치고 마지막에 멈추는거"):
-- a full throw skips, lightning strikes an enemy beside a touchdown, and it plants.
S.add("MJOLNIR", "flatstone", { core = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_FLAT_STONE, 0, false); player.Luck = -10 end)
    plan.wait(8)
    -- The engine hops the thrown club (`cb test mjolnir clubshoot`); enemies
    -- wait beside the throw's line every 40 px, so wherever a hop comes down
    -- one is within the strike's reach.
    local lanes = {}
    for i = 1, 6 do lanes[i] = "lane" .. i end
    plan.act(function(player, ctx)
        for i, name in ipairs(lanes) do enemy(player, ctx, name, Vector(20 + 40 * i, 28)) end
    end)
    ready(plan, lanes)
    plan.act(function(_, ctx)
        ctx.t, ctx.phases, ctx.flew, ctx.high, ctx.touches, ctx.plantFrame = 0, {}, 0, 0, 0, nil
        ctx.lastH, ctx.falling, ctx.from = nil, false, Game():GetFrameCount()
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        hold(player, ctx, lanes)
        if ctx.t == 70 then rig.hold = nil end
        local st = state(player)
        local phase = st and st.phase or "?"
        if ctx.phases[#ctx.phases] ~= phase then ctx.phases[#ctx.phases + 1] = phase end
        local main = clubs(player)
        if main[1] and main[1]:IsFlying() then ctx.flew = ctx.flew + 1 end
        local h = hammersOf(st)[1]
        local k = h and h.state == "out" and h.knife and h.knife.Ref
        if k then
            local height = (h.rest or 0) - k.PositionOffset.Y
            ctx.high = math.max(ctx.high, height)
            if ctx.lastH and ctx.falling and height > ctx.lastH + 0.5 and ctx.lastH < 6 then ctx.touches = ctx.touches + 1 end
            ctx.falling = ctx.lastH ~= nil and height < ctx.lastH - 0.5
            ctx.lastH = height
        end
        if phase == "planted" and not ctx.plantFrame then ctx.plantFrame = Game():GetFrameCount() end
        return ctx.t > 70 and phase == "planted" or ctx.t > 150
    end, 151, "charged, thrown, hopped and planted")
    plan.check("the engine's club hopped, each touchdown struck an enemy beside it (3x), and it planted", function(player, ctx)
        local bolts = 0
        for _, name in ipairs(lanes) do
            for _, hit in ipairs(hitsOn(name, ctx.from)) do
                if hit.frame < (ctx.plantFrame or math.huge) and math.abs(hit.amount - bolt(player)) <= 0.02 * bolt(player) then
                    bolts = bolts + 1
                end
            end
        end
        local path = table.concat(ctx.phases, ">")
        local h = spotsOf(state(player))[1]
        return path == "hand>out>planted" and ctx.flew == 0 and ctx.touches >= 1 and ctx.high > 10 and bolts >= ctx.touches,
            string.format("phases %s, bone flying %d, touchdowns %d, highest %.1f, bolts before the plant %d, planted %.0f px out",
                path, ctx.flew, ctx.touches, ctx.high, bolts, h and h.spot:Distance(player.Position) or -1)
    end)
    plan.act(function(_, ctx) ctx.t = 0 end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        local st = state(player)
        rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
        return st ~= nil and st.phase == "hand" and player:CanShoot() and ctx.t > 10
    end, 180, "back in hand")
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_FLAT_STONE) end)
end, { "flat_stone" })

-- Probe: enemies of many kinds in a planted hammer's field, set inside and
-- walking in (user: "망치 박힌거 영역 들어와있는데 공격안되는 경우도있는데"): what
-- each took in 60 updates.
local FIELD_KINDS = { { "gaper", 10, 0 }, { "fatty", 208, 0 }, { "pooter", 14, 0 }, { "fly", 13, 0 },
    { "hopper", 29, 0 }, { "spider", 85, 0 }, { "clotty", 15, 0 }, { "horf", 12, 0 }, { "leaper", 34, 0 },
    { "knight", 41, 0 }, { "monstro", 20, 0 }, { "host", 27, 0 }, { "charger", 23, 0 }, { "maw", 26, 0 } }
S.add("MJOLNIR", "field", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(_, ctx) ctx.t = 0; rig.hold = RIGHT end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        if ctx.t == 90 then rig.hold = nil end
        local st = state(player)
        return ctx.t > 90 and st ~= nil and st.phase == "planted"
    end, 170, "planted")
    for _, kind in ipairs(FIELD_KINDS) do
        for _, way in ipairs({ "inside", "walking in" }) do
            plan.act(function(player, ctx)
                for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end
                local st = state(player)
                ctx.spot, ctx.radius = plantedSpot(st), fieldOf(player)
                local at = way == "inside" and plantedSpot(st) + Vector(0, fieldOf(player) * 0.5) or plantedSpot(st) + Vector(0, fieldOf(player) + 70)
                local npc = Isaac.Spawn(kind[2], kind[3], 0, at, Vector.Zero, nil):ToNPC()
                npc:ClearEntityFlags(EntityFlag.FLAG_APPEAR)
                rig.tracked = { [GetPtrHash(npc)] = kind[1] }
                ctx.npc, ctx.t, ctx.from, ctx.inside, ctx.frozen = EntityPtr(npc), 0, Game():GetFrameCount(), 0, 0
            end)
            plan.waitUntil(function(player, ctx)
                ctx.t = ctx.t + 1
                player.Velocity = Vector.Zero
                local npc = ctx.npc.Ref and ctx.npc.Ref:ToNPC()
                if npc and npc:Exists() then
                    if way == "walking in" and ctx.t < 40 then npc.Velocity = (ctx.spot - npc.Position):Resized(3) end
                    if npc.Position:Distance(ctx.spot) <= ctx.radius + npc.Size then ctx.inside = ctx.inside + 1 end
                    if npc:HasEntityFlags(EntityFlag.FLAG_FREEZE) then ctx.frozen = ctx.frozen + 1 end
                end
                return ctx.t >= 60
            end, 61, kind[1] .. " " .. way)
            plan.note(kind[1] .. " " .. way, function(player, ctx)
                local npc = ctx.npc.Ref
                local list = hitsOn(kind[1], ctx.from)
                return string.format("updates inside %d, frozen %d, hits %d %s, vulnerable %s, hp %.1f",
                    ctx.inside, ctx.frozen, #list, describe(list), tostring(npc and npc:Exists() and npc:IsVulnerableEnemy()),
                    npc and npc.HitPoints or -1)
            end)
        end
    end
    plan.act(function() for _, e in ipairs(Isaac.GetRoomEntities()) do if e:IsActiveEnemy(false) then e:Remove() end end end)
end)

S.add("MJOLNIR", "spiral", { core = true }, function(plan, id)
    setup(plan,id)
    plan.act(function(player,ctx)
        give(player,ConchBlessing.ItemData.WAVE.id,1)
        player.Luck = -10
        place(player)
        rig.hold = RIGHT
    end)
    plan.waitUntil(function(player)
        return state(player).spirals ~= nil
    end,60,"spin starts a continuous wave")
    plan.wait(32)
    plan.act(function(player,ctx)
        enemy(player,ctx,"crest",Vector(180,-60))
        ctx.start = Game():GetFrameCount()
    end)
    ready(plan,{"crest"})
    plan.waitUntil(function(player,ctx)
        hold(player,ctx,{"crest"})
        return Game():GetFrameCount() >= ctx.start+54
    end,65,"several turns")
    plan.check("a distant target takes half damage once per passing crest",function(player,ctx)
        local hits=hitsOn("crest")
        local row=state(player).spirals and state(player).spirals[1]
        local ok=row and #row.points>6 and #hits>=2
        local times={}
        for i,h in ipairs(hits) do
            times[i]=h.frame-ctx.start
            ok=ok and math.abs(h.amount-player.Damage*.5)<.01 and (i==1 or h.frame-hits[i-1].frame>3)
        end
        return ok, table.concat(times,",").." "..describe(hits)
    end)
    plan.act(function() rig.hold=nil end)
    plan.wait(3)
    plan.check("the trail coasts after release",function(player)
        local st=state(player)
        return st.spirals~=nil and not st.spinAt, st.phase
    end)
    plan.wait(35)
    plan.check("the trail expires",function(player) return not state(player).spirals end)
end, {"wave"})

S.add("MJOLNIR", "fetus", { core = true }, function(plan,id)
    setup(plan,id)
    plan.act(function(player,ctx)
        give(player,CollectibleType.COLLECTIBLE_C_SECTION,1)
        place(player)
        player.Luck=-10
        enemy(player,ctx,"child",Vector(295,0))
    end)
    ready(plan,{"child"})
    plan.act(function(player,ctx)
        rig.hold=RIGHT
        ctx.age,ctx.report=0,{}
    end)
    plan.waitUntil(function(player,ctx)
        hold(player,ctx,{"child"})
        local st=state(player)
        if st.hammers or st.spinAt or clubs(player)[1] then ctx.playerAttacked=true end
        for _,child in pairs(ConchBlessing.mjolnir.fetus.active) do
            ctx.child=child.home
            rig.hold=nil
            return true
        end
        return false
    end,100,"real shooting input emits a C Section fetus")
    plan.check("only C Section handles the attack",function(player,ctx)
        return ctx.child~=nil and not ctx.playerAttacked and player:HasWeaponType(WeaponType.WEAPON_FETUS),
            weaponsOn(player).." direct attack="..tostring(ctx.playerAttacked)
    end)
    plan.waitUntil(function(player,ctx)
        ctx.age=ctx.age+1
        local t=ctx.child and ctx.child.Ref
        local child=ConchBlessing.mjolnir.fetus.of(t)
        if not child then return true end
        local k=child.club and child.club.Ref
        if k and k:Exists() and sheetOf(k:ToKnife()):lower():find(HAMMER,1,true) then ctx.dressed=true end
        if ctx.phase~=child.phase then
            ctx.report[#ctx.report+1]=child.phase.."@"..ctx.age
            ctx.phase=child.phase
        end
        local h=child.hammers and child.hammers[1]
        if h and h.state=="out" and h.home.Ref and GetPtrHash(h.home.Ref)==GetPtrHash(t) then ctx.out=true end
        if h and h.state=="back" then ctx.back=true end
        if ctx.back and child.phase=="hand" then ctx.caught=true end
        hold(player,ctx,{"child"})
        if ctx.age>=20 then
            local npc=npcOf(ctx,"child")
            if npc then npc.Position=t.Position+Vector(48,0) end
        end
        if ctx.age%12==0 then ctx.report[#ctx.report+1]=("near=%s d=%.0f"):format(tostring(child.near),t.Position:Distance(player.Position)) end
        return ctx.age>=86
    end,95,"follow a real fetus")
    plan.check("the fetus throws and recalls its own dressed hammer",function(player,ctx)
        return ctx.dressed and ctx.out and ctx.back and ctx.caught and state(player).phase=="hand",
            ("age=%d dressed=%s "):format(ctx.age,tostring(ctx.dressed))..table.concat(ctx.report,",")
    end)
    plan.check("the fetus swings for full damage before touching",function(player)
        local hits=hitsOn("child")
        for _,h in ipairs(hits) do
            if h.source=="2.50.0" and h.extra=="8.1.4" and math.abs(h.amount-player.Damage)<.01 then return true,describe(hits) end
        end
        return false,describe(hits)
    end)
    plan.act(function(_,ctx)
        local t=ctx.child and ctx.child.Ref
        if t and t:Exists() then t:Remove() end
    end)
    plan.wait(3)
    plan.check("the fetus leaves no weapon behind",function()
        return not next(ConchBlessing.mjolnir.fetus.active)
    end)
    plan.act(function(player)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_C_SECTION)
    end)
    plan.wait(6)
    plan.check("removing C Section hands the hammer back",function(player)
        return clubs(player)[1]~=nil and player:CanShoot() and player:HasWeaponType(WeaponType.WEAPON_BONE),weaponsOn(player)
    end)
end, {"c_section"})

S.add("MJOLNIR", "fetus_wave", { core=true }, function(plan,id)
    setup(plan,id)
    plan.act(function(player,ctx)
        give(player,ConchBlessing.ItemData.WAVE.id,1)
        give(player,ConchBlessing.ItemData.MEGINGJORD.id,1)
        give(player,ConchBlessing.ItemData.JARNGREIPR.id,1)
        give(player,CollectibleType.COLLECTIBLE_C_SECTION,1)
        give(player,CollectibleType.COLLECTIBLE_INNER_EYE,1)
        place(player)
        enemy(player,ctx,"section",Vector(350,0))
    end)
    ready(plan,{"section"})
    plan.wait(10)
    plan.act(function(player,ctx)
        rig.hold=RIGHT
        ctx.first=ConchBlessing.wave._test.evidence().fired or 0
        ctx.tick,ctx.count,ctx.volley,ctx.triples=0,0,0,0
    end)
    plan.waitUntil(function(player,ctx)
        hold(player,ctx,{"section"})
        ctx.tick=ctx.tick+1
        local count,triples=0,0
        for _,child in pairs(ConchBlessing.mjolnir.fetus.active) do
            local t=child.home.Ref
            if t and t:Exists() and t.Visible and not t:GetData()[ConchBlessing.wave.CARRIER] then
                count=count+1
                ctx.born=ctx.born or ctx.tick
                local n = #(child.hammers or {})
                if n==3 then triples=triples+1 end
                ctx.volley=math.max(ctx.volley,n)
                rig.hold=nil
                if t:GetData().cbMjolnirOrb and t:GetData().cbMjolnirZap then ctx.zap=true end
            end
        end
        ctx.count=math.max(count,ctx.count)
        ctx.triples=math.max(triples,ctx.triples)
        if state(player).hammers or state(player).spinAt or clubs(player)[1] then ctx.direct=true end
        return ctx.born and ctx.tick>=ctx.born+57
    end,220,"native fetus volley with Wave and Thor")
    plan.check("three real fetuses, each throwing a triple hammer, no player attack",function(player,ctx)
        return not ctx.direct and ctx.count==3 and ctx.volley==3 and ctx.triples==3,
            ("children=%d hammers=%d triples=%d direct=%s weapon=%s"):format(ctx.count,ctx.volley,ctx.triples,tostring(ctx.direct),weaponsOn(player))
    end)
    plan.check("the fetuses themselves discharge and the hammers send waves",function(player,ctx)
        if not rawget(_G,"ISP") then return nil,"the Thor set needs ISP" end
        local n=(ConchBlessing.wave._test.evidence().fired or 0)-ctx.first
        local arcs=0
        for _,h in ipairs(hitsOn("section")) do
            if h.volt and math.abs(h.amount-player.Damage*.75)<.01 then arcs=arcs+1 end
        end
        return ctx.zap==true and arcs>0 and n>0, ("zap=%s arcs=%d waves=%d"):format(tostring(ctx.zap),arcs,n)
    end)
end, {"c_section","wave"})

-- Native control for tear electricity and C Section projectiles.
S.add("MJOLNIR", "volt_native", { probe = true }, function(plan, id)
    requireApi(plan)
    arm(plan)
    local names = { "near", "other", "beyond" }
    plan.act(function(player, ctx)
        player.Position = Game():GetRoom():GetCenterPos()
        enemy(player, ctx, "near", Vector(55, 0))
        enemy(player, ctx, "other", Vector(0, 68))
        enemy(player, ctx, "beyond", Vector(125, 0))
    end)
    ready(plan,names)
    plan.act(function(player,ctx)
        ctx.tick, ctx.from = 0, Game():GetFrameCount()
        player:AddCollectible(CollectibleType.COLLECTIBLE_120_VOLT, 0, false)
    end)
    plan.waitUntil(function(player,ctx)
        hold(player,ctx,names)
        ctx.tick = ctx.tick + 1
        return ctx.tick == 40
    end,45,"vanilla 120 Volt")
    plan.note("native discharge", function(player,ctx)
        local rows = {}
        for _, h in ipairs(rig.hits) do
            rows[#rows+1] = ("%s@%d %.2f/%s"):format(h.target,h.frame-ctx.from,h.amount,h.extra)
        end
        return ("damage %.2f "):format(player.Damage)..table.concat(rows,",")
    end)
    plan.act(function(player,ctx)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_120_VOLT)
        player:AddCollectible(id,0,false)
        player:AddCollectible(CollectibleType.COLLECTIBLE_C_SECTION,0,false)
        place(player)
        for _,name in ipairs(names) do npcOf(ctx,name):Remove() end
        enemy(player,ctx,"dummy",Vector(190,0))
    end)
    plan.wait(10)
    for _, kind in ipairs({"fire", "spawn"}) do
        plan.act(function(player,ctx)
            local tear
            if kind == "fire" then
                tear = player:FireTear(player.Position,Vector(10,0),false,true,false)
            else
                tear = Isaac.Spawn(EntityType.ENTITY_TEAR,TearVariant.FETUS,0,player.Position,Vector(10,0),player):ToTear()
            end
            ctx.base = ("variant %d hasFetus %s hasBone %s"):format(tear.Variant,
                tostring(tear:HasTearFlags(TearFlags.TEAR_FETUS)),tostring(tear:HasTearFlags(TearFlags.TEAR_FETUS_BONE)))
            if tear.Variant ~= TearVariant.FETUS then tear:ChangeVariant(TearVariant.FETUS) end
            for _,flag in ipairs({TearFlags.TEAR_FETUS,TearFlags.TEAR_FETUS_BONE,TearFlags.TEAR_HOMING,
                TearFlags.TEAR_PIERCING,TearFlags.TEAR_SPECTRAL}) do tear:AddTearFlags(flag) end
            ctx.child = EntityPtr(tear)
            ctx.age,ctx.log,ctx.seen=0,{},{}
        end)
        plan.waitUntil(function(player,ctx)
            ctx.age=ctx.age+1
            hold(player,ctx,{"dummy"})
            local t=ctx.child.Ref
            if not t or not t:Exists() then return true end
            if ctx.age==1 or ctx.age%15==0 then
                ctx.log[#ctx.log+1]=("%d:d%.0f h%.1f v%d"):format(ctx.age,t.Position:Distance(player.Position),t:ToTear().Height,t.Variant)
            end
            for _,e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
                if e.Parent and GetPtrHash(e.Parent)==GetPtrHash(t) and not ctx.seen[e.InitSeed] then
                    ctx.seen[e.InitSeed]=true
                    ctx.log[#ctx.log+1]=("knife%d.%d@%d"):format(e.Variant,e.SubType,ctx.age)
                end
            end
            return ctx.age>=68
        end,70,"fetus "..kind)
        plan.note(kind, function(_,ctx)
            local t=ctx.child.Ref
            if t and t:Exists() then t:Remove() end
            return ctx.base.." end="..ctx.age.." "..table.concat(ctx.log," ")
        end)
    end
end)
S.rows[#S.rows].manual = true

-- Named measurement only: let the native charged bone fire one C Section
-- fetus. Identify its own weapons by parent or spawner before body contact.
S.add("MJOLNIR", "fetus_fire", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player, ctx)
        player:AddCollectible(CollectibleType.COLLECTIBLE_C_SECTION, 0, false)
        table.insert(ctx.cleanupFns, function() ConchBlessing.mjolnir._test.setRawHold(false) end)
        ConchBlessing.mjolnir._test.setRawHold(true)
    end)
    for _, tech in ipairs({ false, true }) do
        local label = tech and "bone + Technology" or "bone"
        plan.act(function(player, ctx)
            clearShots(player)
            if tech then player:AddCollectible(CollectibleType.COLLECTIBLE_TECHNOLOGY, 0, false) end
            place(player)
            enemy(player, ctx, "dummy", Vector(185, 0))
        end)
        ready(plan, { "dummy" })
        plan.act(function(player, ctx)
            local npc = npcOf(ctx, "dummy")
            rig.drift, player.Luck, rig.hold = EntityPtr(npc), -10, RIGHT
            ctx.before, ctx.time, ctx.born, ctx.touch = npc.HitPoints, 0, nil, nil
            ctx.log, ctx.seen, ctx.swings, ctx.frontal, ctx.lasers, ctx.fetuses = {}, {}, 0, 0, 0, 0
            ctx.early, ctx.otherTears = 0, 0
        end)
        plan.waitUntil(function(player, ctx)
            ctx.time = ctx.time + 1
            player.Velocity = Vector.Zero
            hold(player, ctx, { "dummy" })
            local npc = npcOf(ctx, "dummy")
            local function fetal(e)
                return e and e.Type == EntityType.ENTITY_TEAR and e.Variant == TearVariant.FETUS
            end
            local function kind(e) return e and e.Type .. "." .. e.Variant .. "." .. e.SubType or "-" end
            local function note(line)
                if #ctx.log < 24 then ctx.log[#ctx.log+1] = ctx.time .. " " .. line end
            end
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR, TearVariant.FETUS)) do
                if e:Exists() then
                    rig.hold = nil
                    ctx.born = ctx.born or ctx.time
                    local d = npc.Position:Distance(e.Position)
                    if d <= e.Size + npc.Size then ctx.touch = ctx.touch or ctx.time end
                    if not ctx.seen[e.InitSeed] then
                        ctx.fetuses = ctx.fetuses + 1
                        ctx.seen[e.InitSeed] = true
                        local t = e:ToTear()
                        note(("fetus bone=%s tech=%s"):format(tostring(t:HasTearFlags(TearFlags.TEAR_FETUS_BONE)),
                            tostring(t:HasTearFlags(TearFlags.TEAR_FETUS_TECH))))
                    end
                end
            end
            for _, e in ipairs(Isaac.GetRoomEntities()) do
                if (e.Type == EntityType.ENTITY_KNIFE or e.Type == EntityType.ENTITY_LASER or e.Type == EntityType.ENTITY_TEAR)
                    and not fetal(e) and e:Exists() and not ctx.seen[e.InitSeed] then
                    ctx.seen[e.InitSeed] = true
                    local parent, source = e.Parent, e.SpawnerEntity
                    local owner = fetal(parent) and parent or (fetal(source) and source)
                    if owner or e.Type ~= EntityType.ENTITY_KNIFE then
                        local gap = owner and owner.Position:Distance(npc.Position) - owner.Size - npc.Size or -1
                        note(("%s p%s s%s gap%.1f"):format(kind(e), kind(parent), kind(source), gap))
                        if owner and e.Type == EntityType.ENTITY_KNIFE and e.SubType == HITBOX then
                            ctx.swings = ctx.swings + 1
                            if not ctx.touch and gap > 0 then ctx.early = ctx.early + 1 end
                        end
                        if e.Type == EntityType.ENTITY_TEAR and not ctx.touch then ctx.otherTears = ctx.otherTears + 1 end
                        if owner and not ctx.touch and gap > 0 then
                            if e.Type == EntityType.ENTITY_TEAR then ctx.frontal = ctx.frontal + 1 end
                            if e.Type == EntityType.ENTITY_LASER then ctx.lasers = ctx.lasers + 1 end
                        end
                    end
                end
            end
            if ctx.time >= 105 then rig.hold = nil end
            return ctx.time >= 155 or (ctx.born and ctx.time >= ctx.born + 70)
        end, 160, label)
        plan.check(label .. " fired a native fetus", function(_, ctx)
            local npc = npcOf(ctx, "dummy")
            local info = ("fetuses=%d swings=%d before contact=%d non-fetus tears=%d fetus-owned tears=%d fetus-owned lasers=%d touch=%s hpLost=%.2f | %s"):format(
                ctx.fetuses, ctx.swings, ctx.early, ctx.otherTears, ctx.frontal, ctx.lasers, tostring(ctx.touch),
                ctx.before - npc.HitPoints, table.concat(ctx.log, " / "))
            rig.drift, rig.hold = nil, nil
            npc:Remove()
            return ctx.fetuses > 0 and ctx.swings > 0, info
        end)
    end
    plan.act(function() ConchBlessing.mjolnir._test.setRawHold(false) end)
end)
S.rows[#S.rows].manual = true

-- Probe: C Section's charge with the hammer (user: "섹션은 차징이 이상하다"): per
-- hold, the charge and lock over time, the phases, and the fetuses it made.
S.add("MJOLNIR", "csection", { probe = true }, function(plan, id)
    setup(plan, id)
    plan.act(function(player) player:AddCollectible(CollectibleType.COLLECTIBLE_C_SECTION, 0, false) end)
    plan.wait(10)
    for _, holdFor in ipairs({ 5, 10, 14, 20, 35, 60 }) do
        plan.act(function(player, ctx)
            place(player)
            clearShots(player)
            ctx.t, ctx.rows, ctx.phases, ctx.fetuses, ctx.swings, ctx.hb, ctx.lastPhase = 0, {}, {}, 0, 0, false, nil
            rig.hold = RIGHT
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            if ctx.t == holdFor then rig.hold = nil end
            local w = player:GetWeapon(1)
            local st = state(player)
            local phase = st and st.phase or "?"
            if ctx.lastPhase ~= phase then ctx.lastPhase, ctx.phases[#ctx.phases + 1] = phase, phase .. "@" .. ctx.t end
            local _, hitboxes = clubs(player)
            if #hitboxes > 0 and not ctx.hb then ctx.swings = ctx.swings + 1 end
            ctx.hb = #hitboxes > 0
            if ctx.t <= holdFor + 2 and (ctx.t % 3 == 0 or ctx.t == holdFor) then
                ctx.rows[#ctx.rows + 1] = string.format("%d:%s%s%s", ctx.t, w and math.floor(w:GetCharge()) or -1,
                    player:CanShoot() and "" or "L", st and st.spinAt and "S" or "")
            end
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_FAMILIAR)) do
                if not e:GetData().cbSeen then e:GetData().cbSeen = true; ctx.fetuses = ctx.fetuses + 1 end
            end
            for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do
                if not e:GetData().cbSeen then e:GetData().cbSeen = true; ctx.fetuses = ctx.fetuses + 100 end
            end
            return ctx.t >= holdFor + 40
        end, holdFor + 41, "C Section held " .. holdFor)
        plan.note("C Section held " .. holdFor, function(_, ctx)
            return string.format("phases %s, swings %d, new familiars %d tears %d, charge [%s]", table.concat(ctx.phases, ">"),
                ctx.swings, ctx.fetuses % 100, ctx.fetuses // 100, table.concat(ctx.rows, " "))
        end)
        plan.act(function(_, ctx) ctx.t = 0 end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            local st = state(player)
            rig.hold = st ~= nil and st.phase == "planted" and ctx.t % 6 < 2 and RIGHT or nil
            return st ~= nil and st.phase == "hand" and player:CanShoot() and ctx.t > 10
        end, 180, "back in hand")
    end
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_C_SECTION) end)
end)

S.add("MJOLNIR", "eidlook", { probe = true }, function(plan, id)
    requireApi(plan)
    arm(plan)
    local function pedestal(player, ctx, itemId)
        if ctx.pedestal and ctx.pedestal:Exists() then ctx.pedestal:Remove() end
        local spot = Game():GetRoom():GetCenterPos()
        player.Position, player.Velocity = spot + Vector(0, 45), Vector.Zero
        ctx.pedestal = Isaac.Spawn(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_COLLECTIBLE, itemId, spot,
            Vector.Zero, nil)
    end
    local function view(label, act)
        plan.act(function(player, ctx)
            act(player, ctx)
            ctx.t = 0
            print("[EIDLOOK] " .. label)
            Isaac.DebugString("[EIDLOOK] " .. label)
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            player.Velocity = Vector.Zero
            return ctx.t >= 150
        end, 151, label)
    end
    local wave, landmine = matrixItem("own:WAVE"), matrixItem("own:LANDMINE")
    view("Mjolnir pedestal alone", function(player, ctx) pedestal(player, ctx, id) end)
    view("Mjolnir pedestal, Brimstone and Wave held", function(player)
        player:AddCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE, 0, false)
        if wave then player:AddCollectible(wave, 0, false) end
    end)
    view("Landmine pedestal, Mjolnir held", function(player, ctx)
        player:RemoveCollectible(CollectibleType.COLLECTIBLE_BRIMSTONE)
        if wave then player:RemoveCollectible(wave) end
        player:AddCollectible(id, 0, false)
        if landmine then pedestal(player, ctx, landmine) end
    end)
    plan.check("the pedestals stood untaken", function(player, ctx)
        return ctx.pedestal ~= nil and ctx.pedestal:Exists() and landmine ~= nil
            and player:GetCollectibleNum(landmine) == 0, "landmine " .. tostring(landmine)
    end)
end)

TestBench.register({ command = FORGOTTEN, tag = "ItemTest:MJOLNIR", duration = "a fresh run as the Forgotten",
    restartCommand = "restart 16", finalRestartCommand = "restart 0",
    resetReason = "the Forgotten needs his own fresh run", cleanup = H.cleanup, build = forgotten })

-- The Thor set's benches (item_test_thor.lua) drive the same rig and helpers.
ConchBlessing.mjolnirBench = { rig = rig, arm = arm, place = place, give = give, enemy = enemy, npcOf = npcOf,
    hold = hold, ready = ready, swing = swing, setup = setup, requireApi = requireApi, clubs = clubs,
    sheetOf = sheetOf, hitsOn = hitsOn, describe = describe, count = count, state = state, RIGHT = RIGHT, LEFT = LEFT,
    CHAIN = CHAIN, chainEnemies = chainEnemies, chainTally = chainTally, rollsAnswer = rollsAnswer, weak = weak }

return C
