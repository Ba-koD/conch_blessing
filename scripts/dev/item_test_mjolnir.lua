local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Mjolnir (묠니르, docs/items/mjolnir.md): the lifecycle contract and its cases.
-- Each case drives the real club with fire input and reads what the enemies
-- took through REPENTOGON's post-damage callback (the final amounts):
--   swing      a swing deals the holder's damage, and does not push the holder back
--   lightning  at luck 20 every swing hit calls a bolt of 2x damage; at -10 none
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
local H = require("scripts.dev.item_test_support")
local TestBench = require("scripts.dev.test_bench")
local C = {}

local RIGHT = ButtonAction and ButtonAction.ACTION_SHOOTRIGHT
local HAMMER = "conch_mjolnir_club"
local CLUB, HITBOX = 1, 4

-- One bench at a time owns this: the held action for one player, and the hits
-- recorded on the tracked enemies.
local rig = { hold = nil, player = nil, tracked = {}, hits = {} }

ConchBlessing:AddCallback(ModCallbacks.MC_INPUT_ACTION, function(_, entity, hook, action)
    if not rig.hold or action ~= rig.hold or not entity or GetPtrHash(entity) ~= rig.player then return end
    if hook == InputHook.GET_ACTION_VALUE then return 1 end
    return true
end)

if ModCallbacks.MC_POST_ENTITY_TAKE_DMG then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_ENTITY_TAKE_DMG, function(_, entity, amount, _, source, _, extra)
        local name = entity and rig.tracked[GetPtrHash(entity)]
        if not name then return end
        local s, x = source and source.Entity, extra and extra.Entity
        rig.hits[#rig.hits + 1] = { target = name, amount = amount, frame = Game():GetFrameCount(),
            source = s and (s.Type .. "." .. s.Variant .. "." .. s.SubType) or "none",
            extra = x and (x.Type .. "." .. x.Variant .. "." .. x.SubType) or "none" }
    end)
end

local function reset()
    rig.hold, rig.player, rig.tracked, rig.hits = nil, nil, {}, {}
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
        parts[#parts + 1] = string.format("%.2f from %s extra %s", hit.amount, hit.source, hit.extra)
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
    plan.check("luck 20: the swing hit and a bolt of 2x damage from the holder", function(player, ctx)
        local list = hitsOn("near", ctx.from)
        local bolt
        for _, hit in ipairs(list) do if hit.extra == "none" and hit.source:sub(1, 2) == "1." then bolt = hit end end
        return #list == 2 and count(list, player.Damage) == 1 and bolt ~= nil
            and math.abs(bolt.amount - 2 * player.Damage) <= 0.02 * player.Damage,
            string.format("Damage %.2f, hits %s", player.Damage, describe(list))
    end)
    plan.act(function(player) player.Luck = -10 end)
    swing(plan, "a swing at luck -10", { "near" }, 2, 10)
    plan.check("luck -10: no bolt", function(player, ctx)
        local list = hitsOn("near", ctx.from)
        return #list == 1 and count(list, player.Damage) == 1, string.format("hits %s", describe(list))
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
    plan.check("the enemy on the path: hit once for the holder's damage, then struck for 2x at the plant", function(player)
        local list = hitsOn("path")
        return #list == 2 and count(list, player.Damage) == 1 and count(list, 2 * player.Damage) == 1,
            string.format("Damage %.2f, hits %s", player.Damage, describe(list))
    end)
    plan.act(function(player, ctx)
        local st = state(player)
        ctx.spot = st.spot
        ctx.club = clubs(player)[1]
        ctx.clubDistance = ctx.club and ctx.club:GetKnifeDistance()
        local npc = enemy(player, ctx, "field", Vector(0, 0))
        npc.Position = st.spot + Vector(0, 50)
        ctx.fieldStart = Vector(npc.Position.X, npc.Position.Y)
    end)
    plan.waitUntil(function(player, ctx)
        player.Velocity = Vector.Zero
        hold(player, ctx, { "path", "side" })
        return H.targetReady(npcOf(ctx, "field"))
    end, 30, "the field enemy is ready")
    plan.act(function(_, ctx) ctx.t, ctx.fieldFrom = 0, Game():GetFrameCount() end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        hold(player, ctx, { "path", "side" })
        return ctx.t >= 30
    end, 31, "a second planted")
    plan.check("the hammer stays planted", function(player, ctx)
        local club = clubs(player)[1]
        local st = state(player)
        return st and st.phase == "planted" and club and club:IsFlying() and club.Position:Distance(ctx.spot) <= 10,
            string.format("phase=%s flying=%s off the spot %.1f", tostring(st and st.phase),
                tostring(club and club:IsFlying()), club and club.Position:Distance(ctx.spot) or -1)
    end)
    plan.check("the field holds the enemy beside it and burns it 5 times a second for 10% damage", function(player, ctx)
        local npc = npcOf(ctx, "field")
        if not npc then return false, "field enemy gone" end
        local list = hitsOn("field", ctx.fieldFrom)
        local tenth = 0.1 * player.Damage
        return npc.Position:Distance(ctx.fieldStart) <= 2 and #list >= 4 and #list <= 6 and count(list, tenth) == #list,
            string.format("moved %.1f, %d hits of %.3f in 30 updates %s", npc.Position:Distance(ctx.fieldStart), #list,
                tenth, describe(list))
    end)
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
        return #list == 3 and count(list, player.Damage) == 2 and count(list, 2 * player.Damage) == 1,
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
        ctx.spot = st.spot
        ctx.offset = Vector(0, -(st.radius + 60))
        local npc = enemy(player, ctx, "far", Vector(0, 0))
        npc.Position = st.spot + ctx.offset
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
    plan.act(function(player, ctx)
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
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
            local k = e:ToKnife()
            if k and k:IsFlying() then ctx.flew = ctx.flew + 1 end
        end
        local st = state(player)
        local phase = st and st.phase or "?"
        if ctx.phases[#ctx.phases] ~= phase then ctx.phases[#ctx.phases + 1] = phase end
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
    plan.check("the charge throws the hammer: it plants and comes back, no Brimstone ball, no club out", function(_, ctx)
        local path = table.concat(ctx.phases, ">")
        return ballsMade == ctx.made and ctx.alive == 0 and ctx.flew == 0 and path == "hand>out>planted>back>hand",
            string.format("balls made %d, alive in updates %d, a knife flying in %d updates, phases %s",
                ballsMade - ctx.made, ctx.alive, ctx.flew, path)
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
    plan.check("Ludovico: the holder's tear is an electric orb", function(player)
        for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do
            local tear = e:ToTear()
            if tear and tear:HasTearFlags(TearFlags.TEAR_LUDOVICO) and tear.SpawnerEntity
                and GetPtrHash(tear.SpawnerEntity) == GetPtrHash(player) then return orbState(tear) end
        end
        return false, "no Ludovico tear"
    end)
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_LUDOVICO_TECHNIQUE) end)
    plan.wait(40)
    plan.act(function(player) player:RemoveCollectible(CollectibleType.COLLECTIBLE_MONSTROS_LUNG) end)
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
            ctx.plantedAt, ctx.spot, ctx.plantFrame = ctx.t, Vector(st.spot.X, st.spot.Y), Game():GetFrameCount()
            local crater = st.spots and st.spots[1] and st.spots[1].crater and st.spots[1].crater.Ref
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
    plan.act(function(_, ctx) ctx.t, ctx.from = 0, Game():GetFrameCount() end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        return ctx.t >= 30
    end, 31, "a second planted")
    plan.check("the landed hammer's field holds its enemy and burns it 5 times a second", function(player, ctx)
        local npc = npcOf(ctx, "landed")
        if not npc then return false, "enemy gone" end
        local list = hitsOn("landed", ctx.from)
        local tenth = 0.1 * player.Damage
        return npc.Position:Distance(ctx.landedStart) <= 2 and #list >= 4 and #list <= 6 and count(list, tenth) == #list,
            string.format("moved %.1f, %d hits of %.3f %s", npc.Position:Distance(ctx.landedStart), #list, tenth, describe(list))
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
        local spots = st and st.spots or {}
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
        ctx.spot = st.spots[2].spot
        local npc = enemy(player, ctx, "extra", Vector(0, 0))
        npc.Position = ctx.spot + Vector(0, -20)
        ctx.extraStart = Vector(npc.Position.X, npc.Position.Y)
    end)
    plan.waitUntil(function(player, ctx)
        player.Velocity = Vector.Zero
        return H.targetReady(npcOf(ctx, "extra"))
    end, 30, "the enemy by an extra hammer is ready")
    plan.act(function(_, ctx) ctx.t, ctx.from = 0, Game():GetFrameCount() end)
    plan.waitUntil(function(player, ctx)
        ctx.t = ctx.t + 1
        player.Velocity = Vector.Zero
        return ctx.t >= 30
    end, 31, "a second planted")
    plan.check("an extra hammer's field holds its enemy and burns it 5 times a second for 10% damage", function(player, ctx)
        local npc = npcOf(ctx, "extra")
        if not npc then return false, "enemy gone" end
        local list = hitsOn("extra", ctx.from)
        local tenth = 0.1 * player.Damage
        return npc.Position:Distance(ctx.extraStart) <= 2 and #list >= 4 and #list <= 6 and count(list, tenth) == #list,
            string.format("moved %.1f, %d hits of %.3f %s", npc.Position:Distance(ctx.extraStart), #list, tenth, describe(list))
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
                ctx.plantedAt = string.format("t%d planted at %.0f,%.0f", ctx.t, st.spot.X, st.spot.Y)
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
local knivesMade = 0
if ModCallbacks.MC_POST_KNIFE_INIT then
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_KNIFE_INIT, function(_, knife)
        if knife.SubType == (KnifeSubType and KnifeSubType.PROJECTILE or 1) then knivesMade = knivesMade + 1 end
    end)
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
        ctx.spotsMax = math.max(ctx.spotsMax, st and st.spots and #st.spots or 0)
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
            local c = st.spots and st.spots[1] and st.spots[1].crater and st.spots[1].crater.Ref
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
    { "CHOCOLATE_MILK" }, { "CURSED_EYE" }, { "JACOBS_LADDER" }, { "HAEMOLACRIA" }, { "C_SECTION" },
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
    { "MONSTROS_LUNG", "INNER_EYE" }, { "C_SECTION", "own:WAVE" },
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
S.add("MJOLNIR", "matrix", {}, function(plan, id)
    setup(plan, id)
    for i, combo in ipairs(MATRIX) do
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
            -- The swing's hitbox sits 8 px out plus 0.15 px per TearRange over 260
            -- (`cb test mjolnir swingrange`; 지뢰's +40 tiles put it 248 px out).
            enemy(player, ctx, name, Vector(math.max(36, 8 + 0.15 * (player.TearRange - 260)), 0))
            ctx.lastDummy = name
        end)
        ready(plan, { name })
        plan.act(function(player, ctx)
            ctx.t, ctx.from, ctx.made0, ctx.could, ctx.swung = 0, Game():GetFrameCount(), knivesMade, player:CanShoot(), false
            ctx.rocketsShown, ctx.phases, ctx.plantedAt, ctx.pressed = 0, {}, nil, false
            rig.hold = RIGHT
        end)
        plan.waitUntil(function(player, ctx)
            ctx.t = ctx.t + 1
            -- held until the swing shows (a press inside the fire delay, up to 21 updates for the bone, waits)
            local _, hitboxes = clubs(player)
            if #hitboxes > 0 then ctx.swung = true end
            if ctx.swung or ctx.t > 24 then rig.hold = nil end
            player.Velocity = Vector.Zero
            hold(player, ctx, { name })
            return ctx.t >= 30
        end, 31, label .. ": a swing")
        plan.act(function(player, ctx)
            ctx.swingHits = #hitsOn(name, ctx.from)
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
        local withKnife = false
        for _, item in ipairs(combo) do if item == "MOMS_KNIFE" then withKnife = true end end
        plan.check(label .. ": a tap swings and hits, a charge throws and plants, the hammer back in hand, no stray knife or rocket",
            function(player, ctx)
            if #ctx.missing > 0 then return true, "no such item " .. table.concat(ctx.missing, ",") end
            local st = state(player)
            local k = clubs(player)[1]
            local knives = knivesMade - ctx.made0
            local weapons = weaponsOn(player)
            local home = st ~= nil and st.phase == "hand" and k ~= nil and k.Visible and not k:IsFlying()
            local planted = table.concat(ctx.phases, ">"):find("planted", 1, true) ~= nil
            local ok = (knives == 0 or withKnife) and ctx.rocketsShown == 0 and home and player:CanShoot() == ctx.could
                and weapons == "BONE" and ctx.swingHits >= 1 and planted
            return ok, string.format("phases %s, knives %d, rockets shown %d, home %s, can shoot %s, weapons %s, swing hits %d",
                table.concat(ctx.phases, ">"), knives, ctx.rocketsShown, tostring(home), tostring(player:CanShoot()),
                weapons, ctx.swingHits)
        end)
    end
    plan.act(function(player, ctx)
        for _, held in ipairs(ctx.matrixHeld or {}) do player:RemoveCollectible(held) end
        ctx.matrixHeld = {}
        clearShots(player)
    end)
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
                    st.spot:Distance(player.Position), ctx.t - holdFor)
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
        { "C_SECTION" }, { "BRIMSTONE", "INNER_EYE" } }) do
        local label = table.concat(set, "+")
        local want = set[2] == "INNER_EYE" and 3 or 1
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
            if st and st.spots then ctx.spotsMax = math.max(ctx.spotsMax, #st.spots) end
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
                and tearsMade == ctx.tears0 and ctx.flew == 0 and passed >= 1 and player:CanShoot() and ctx.spotsMax == want,
                string.format("phases %s, locked at release %s, balls %d, tears %d, club flying %d, hits of the holder's damage %d, can shoot %s, planted %d (want %d)",
                    path, tostring(ctx.lockedAtRelease), ballsMade - ctx.balls0, tearsMade - ctx.tears0, ctx.flew, passed,
                    tostring(player:CanShoot()), ctx.spotsMax, want)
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

-- How much of the screen Mjolnir's EID covers (user: "실제 적용해서 화면 얼마나
-- 가리나 확인좀"): its pedestal beside the holder alone, then with Brimstone and
-- 파동 held (EID's override line and the synergy line added), then 지뢰's
-- pedestal with Mjolnir held ("묠니르에 의해 무효화"). Run under a game-window
-- recording; each view stays 5 seconds and logs "[EIDLOOK] <view>" as it starts.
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

return C
