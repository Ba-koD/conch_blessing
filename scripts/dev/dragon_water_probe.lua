local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- On-demand room traversal. Each wet sample comes from the equipped item.
-- For the comparison frames only, temporarily hide water during drawing, so
-- the room, camera, rain, cloud cover and lighting are the same.
local S = require("scripts.dev.item_scenarios")
local H = require("scripts.dev.item_test_support")

local function log(fmt, ...)
    local msg = "[DragonWater] " .. string.format(fmt, ...)
    Isaac.DebugString(msg)
    Isaac.ConsoleOutput(msg .. "\n")
end

local function install(ctx)
    local mod = ConchBlessing.originalMod
    local hooks = {}
    local function hook(id, fn)
        mod:AddCallback(id, fn)
        hooks[id] = fn
    end
    local function restore()
        if ctx.restore then
            if ctx.restoreRoom == ctx.rooms then Game():GetRoom():SetWaterAmount(ctx.restore) end
            ctx.restore = nil
        end
    end
    ctx.cleanupFns = ctx.cleanupFns or {}
    table.insert(ctx.cleanupFns, function()
        restore()
        for id, fn in pairs(hooks) do mod:RemoveCallback(id, fn) end
    end)
    local pixel = Sprite()
    pixel:Load("gfx/effects/conch_upgrade_pixel.anm2", true)
    pixel:SetFrame("Idle", 0)
    local one, zero = Color(1,0,1,1), Color(0,1,0,1)
    hook(ModCallbacks.MC_PRE_RENDER, function()
        if ctx.sample and ctx.dry and ctx.rooms == ctx.sampleRoom and not ctx.restore then
            local room = Game():GetRoom()
            ctx.restoreRoom = ctx.rooms
            ctx.restore = room:GetWaterAmount()
            room:SetWaterAmount(0)
        end
    end)
    -- The backdrop water hook stays silent even on flooded floors. The
    -- reflection pass renders the player only when water is actually drawn.
    hook(ModCallbacks.MC_POST_PLAYER_RENDER, function()
        if ctx.sample then
            local mode = Game():GetRoom():GetRenderMode()
            if mode == RenderMode.RENDER_WATER_REFLECT then ctx.sample.mirror = ctx.sample.mirror + 1 end
            if mode == RenderMode.RENDER_WATER_ABOVE then ctx.sample.water = ctx.sample.water + 1 end
        end
    end)
    hook(ModCallbacks.MC_POST_RENDER, function()
        restore()
        if not ctx.sample then return end
        ctx.sample.frames = ctx.sample.frames + 1
        -- Sync word, room number and comparison bit for the game-window video.
        local code = 0xA50000 | (ctx.serial << 1) | (ctx.dry and 1 or 0)
        pixel.Scale = Vector(7, 6)
        for i = 0, 23 do
            pixel.Color = code & (1 << (23-i)) ~= 0 and one or zero
            pixel:Render(Vector(12 + i * 7, 9))
        end
    end)
end

local function sample()
    return { frames = 0, water = 0, mirror = 0 }
end

-- Game:ChangeRoom does not initialize the chase sequence. The mineshaft
-- lobby and chase must be entered by minecart in their own scenario.
local function canVisit(level, dim, data)
    if dim == 0 then
        if level:GetStage() == LevelStage.STAGE2_2 and level:GetStageType() >= StageType.STAGETYPE_REPENTANCE then
            return data.Subtype ~= (RoomSubType and RoomSubType.MINESHAFT_LOBBY or 11)
        end
        return true
    end
    return dim == 1 and level:GetStage() == LevelStage.STAGE1_2
        and (level:GetStageType() == StageType.STAGETYPE_REPENTANCE
            or level:GetStageType() == StageType.STAGETYPE_REPENTANCE_B)
end

local suffixType = { [""]=0, a=1, b=2, c=4, d=5 }
local function collect(ctx)
    local level = Game():GetLevel()
    local rooms = level:GetRooms()
    ctx.list, ctx.at, ctx.bad, ctx.skipped = {}, 0, 0, 0
    local stage, suffix = ctx.floor:match("^(%d+)(%a?)$")
    assert(level:GetStage() == tonumber(stage) and level:GetStageType() == suffixType[suffix],
        "wrong stage for " .. ctx.floor .. ": " .. level:GetStage() .. "." .. level:GetStageType())
    assert(level:GetCurses() == 0, "unexpected floor curse " .. level:GetCurses())
    for i = 0, rooms.Size - 1 do
        local desc = rooms:Get(i)
        if desc.Data and desc.SafeGridIndex >= 0 then
            local dim
            for d = 0, 2 do
                local other = level:GetRoomByIdx(desc.SafeGridIndex, d)
                if other and other.Data and other.ListIndex == desc.ListIndex then dim = d; break end
            end
            if ctx.certificate and dim ~= 2 then
                -- The ordinary floor was already covered by the chapter sweep.
                if not dim then ctx.bad = ctx.bad + 1 end
            elseif not ctx.certificate and dim and not canVisit(level, dim, desc.Data) then
                log("DEFERRED stage=%s index=%d dim=%d variant=%d", ctx.floor, desc.ListIndex, dim, desc.Data.Variant)
                ctx.skipped = ctx.skipped + 1
            elseif dim then
                ctx.list[#ctx.list+1] = { grid = desc.SafeGridIndex, dim = dim, index = desc.ListIndex }
            else
                log("UNRESOLVED stage=%s index=%d", ctx.floor, desc.ListIndex)
                ctx.bad = ctx.bad + 1
            end
        else
            ctx.skipped = ctx.skipped + 1
            log("OFFGRID stage=%s index=%d grid=%d", ctx.floor, desc.ListIndex, desc.SafeGridIndex)
        end
    end
    log("FLOOR stage=%s actual=%d.%d descriptors=%d visit=%d curses=%d seed=%s", ctx.floor,
        level:GetStage(), level:GetStageType(), rooms.Size, #ctx.list, level:GetCurses(), Game():GetSeeds():GetStartSeedString())
end

local function advance(player, ctx)
    local game, level, room = Game(), Game():GetLevel(), Game():GetRoom()
    player:SetMinDamageCooldown(90)
    player.Velocity = Vector.Zero
    if not ctx.row then
        ctx.at = ctx.at + 1
        local row = ctx.list[ctx.at]
        if not row then return true end
        ctx.row, ctx.wait = row, 0
        if level:GetCurrentRoomDesc().ListIndex ~= row.index then game:ChangeRoom(row.grid, row.dim) end
        return false
    end
    local row = ctx.row
    ctx.wait = ctx.wait + 1
    local valid = level:GetCurrentRoomDesc().ListIndex == row.index and level:GetDimension() == row.dim
        and (not ctx.sample or ctx.sampleRoom == ctx.rooms)
    if not valid or ctx.wait > 60 then
        if ctx.wait < 15 then return false end
        log("MISSING stage=%s index=%d dim=%d grid=%d actual=%d.%d", ctx.floor, row.index,
            row.dim, row.grid, level:GetDimension(), level:GetCurrentRoomDesc().ListIndex)
        ctx.row, ctx.sample, ctx.bad = nil, nil, ctx.bad + 1
        return false
    end
    if not ctx.sample then
        if ctx.wait < 2 then return false end
        assert(level:GetCurses() == 0 and game:GetNumPlayers() == 1 and player:GetCollectibleNum(ctx.id) == 1,
            "unexpected curse, co-op or item count while sampling " .. ctx.floor)
        ctx.sampleRoom = ctx.rooms
        ctx.serial, ctx.dry, ctx.sample = ctx.serial + 1, false, sample()
    elseif ctx.sample.frames >= 4 then
        if not ctx.dry then
            ctx.wet, ctx.sample, ctx.dry = ctx.sample, sample(), true
            return false
        end
        local wet, dry = ctx.wet, ctx.sample
        local n, has = room:GetWaterAmount(), room:HasWater()
        -- The vanilla crawlspace fixture must stay dry with Dragon held.
        local crawlspace = room:GetType() == RoomType.ROOM_DUNGEON
        local ok = n >= 1 and has and wet.mirror > 0
        if crawlspace then
            ok = n == 0 and not has and wet.mirror == 0 and wet.water == 0
        elseif wet.water == 0 then
            log("CHECK_VIDEO id=%d stage=%s above=0", ctx.serial, ctx.floor)
        end
        ok = ok and dry.mirror == 0 and dry.water == 0
        local pos = Isaac.WorldToScreen(player.Position)
        log("ROOM id=%d stage=%s index=%d dim=%d grid=%d type=%d shape=%d bg=%d level=%.2f has=%s wet=%d,%d,%d dry=%d,%d,%d ok=%s x=%.1f y=%.1f",
            ctx.serial, ctx.floor, row.index, row.dim, row.grid, room:GetType(), room:GetRoomShape(),
            room:GetBackdropType(), n, tostring(has), wet.frames, wet.water, wet.mirror,
            dry.frames, dry.water, dry.mirror, tostring(ok), pos.X, pos.Y)
        if not ok then ctx.bad = ctx.bad + 1 end
        ctx.sample, ctx.dry, ctx.row = nil, false, nil
    end
    return false
end

local function register(name, stages, difficulty)
    S.add("DRAGON", "water_" .. name, {probe=true}, function(plan, id)
        plan.require("water, rendering and dimension observers available", function()
            local room = Game():GetRoom()
            return type(room.GetWaterAmount) == "function" and type(room.SetWaterAmount) == "function"
                and type(room.HasWater) == "function" and type(Game():GetLevel().GetDimension) == "function"
                and RenderMode and RenderMode.RENDER_WATER_REFLECT and ModCallbacks.MC_PRE_RENDER
                and ModCallbacks.MC_POST_PLAYER_RENDER and true or nil, "REPENTOGON water probe"
        end)
        if difficulty then
            plan.require("switching test difficulty available", function()
                return type(Isaac.StartNewGame) == "function" and true or nil, "REPENTOGON"
            end)
            plan.act(function(_, ctx)
                ctx.restoreDifficulty = Game().Difficulty
                ctx.expectRestart = true
                Isaac.StartNewGame(PlayerType.PLAYER_ISAAC, Challenge.CHALLENGE_NULL, difficulty, 123456789, true)
            end)
            plan.waitUntil(function(_, ctx)
                return (ctx.restarts or 0) > 0 and Game().Difficulty == difficulty and Game():IsGreedMode()
            end, 180, "Greed test run")
            plan.act(function(_, ctx) ctx.expectRestart = nil end)
            plan.wait(4)
        end
        plan.act(function(player, ctx)
            ctx.serial = 0
            ctx.id = id
            install(ctx)
            player:AddCollectible(id, 0, false)
        end)
        if type(stages[1]) == "table" then
            plan.act(function(_,ctx)
                ctx.entered = ctx.rooms
                Isaac.ExecuteCommand("stage 1")
            end)
            plan.waitUntil(function(_,ctx)
                return ctx.rooms > ctx.entered and Game():GetLevel():GetStageType() == 0
            end,180,"Basement room table")
            plan.wait(4)
        end
        for _, entry in ipairs(stages) do
            local special = type(entry) == "table"
            local code = special and entry.label or entry
            plan.section("Dragon water / " .. code)
            plan.act(function(_, ctx)
                ctx.entered, ctx.floor, ctx.waitEntry = ctx.rooms, code, 0
                Isaac.ExecuteCommand(special and entry.command or "stage " .. code)
            end)
            plan.waitUntil(function(_, ctx)
                ctx.waitEntry = ctx.waitEntry + 1
                return ctx.rooms > ctx.entered or special and ctx.waitEntry > 20
            end, 180, "enter " .. code)
            plan.wait(4)
            if name == "certificate" then
                plan.act(function(player,ctx)
                    ctx.certificate=true
                    player:UseActiveItem(CollectibleType.COLLECTIBLE_DEATH_CERTIFICATE, UseFlag.USE_NOANIM, -1)
                end)
                plan.waitUntil(function()
                    return Game():GetLevel():GetDimension() == 2
                end,300,"Death Certificate entrance")
                plan.wait(8)
            end
            plan.act(function(_, ctx)
                if not special then collect(ctx); return end
                local level, room = Game():GetLevel(), Game():GetRoom()
                local desc = level:GetCurrentRoomDesc()
                ctx.at, ctx.skipped, ctx.list, ctx.bad = 0, 0, {}, 0
                if ctx.rooms <= ctx.entered or room:GetType() ~= entry.kind
                    or entry.shape and room:GetRoomShape() ~= entry.shape then
                    log("MISSING stage=%s command=%s actual=%d shape=%d", code, entry.command, room:GetType(), room:GetRoomShape())
                    ctx.bad = 1
                    return
                end
                ctx.list[1] = { index=desc.ListIndex, dim=level:GetDimension(), grid=level:GetCurrentRoomIndex() }
            end)
            plan.waitUntil(advance, 2400, "wet and dry room renders")
            plan.check("expected water and reflection " .. code, function(_, ctx)
                return #ctx.list > 0 and ctx.bad == 0,
                    string.format("visited=%d deferred=%d exceptions=%d", #ctx.list, ctx.skipped, ctx.bad)
            end)
            if not special then
                plan.check("all descriptors visited " .. code, function(_, ctx)
                    if ctx.skipped > 0 then return nil, "requires separate entry: " .. ctx.skipped end
                    return #ctx.list > 0 and ctx.bad == 0, "all " .. #ctx.list
                end)
            end
        end
        plan.act(function(player) player:RemoveCollectible(id) end)
    end)
    S.rows[#S.rows].manual = true
end

register("pilot", {"1"})
register("certificate", {"1"})
register("mines", {"4c","4d"})
for chapter = 1, 4 do
    local stages = {}
    for i = chapter * 2 - 1, chapter * 2 do
        for _, suffix in ipairs({"", "a", "b", "c", "d"}) do
            if chapter ~= 4 or suffix ~= "d" then stages[#stages+1] = i .. suffix end
        end
    end
    register("ch" .. chapter, stages)
end
register("end", {"9","10","10a","11","11a","12","13"})
register("greed", {"1","2","3","4","5","6","7"}, Difficulty and Difficulty.DIFFICULTY_GREED)
register("greedier", {"1","2","3","4","5","6","7"}, Difficulty and Difficulty.DIFFICULTY_GREEDIER)

-- Specific vanilla layouts are coverage fixtures only. Deathmatch, unused
-- teleporters and the Greed exit have their own setup outside a normal run.
local special = {}
for shape, variant in ipairs({0,569,578,345,700,375,712,405,736,737,738,739}) do
    special[#special+1] = {label="shape"..shape, command="goto d."..variant, kind=1, shape=shape}
end
local roomNames = {"default","shop","error","treasure","boss","miniboss","secret","supersecret","arcade",
    "curse","challenge","library","sacrifice","devil","angel","itemdungeon","bossrush","isaacs","barren",
    "chest","dice","blackmarket","greedexit","planetarium","teleporter","teleporterexit","secretexit","blue","ultrasecret"}
local variants = { [5]=1010, [6]=2000, [16]=1000, [18]=1000, [27]=1 }
for kind = 2,29 do
    if kind ~= 23 and kind ~= 25 and kind ~= 26 then
        special[#special+1] = {label="type"..kind, command="goto s."..roomNames[kind].."."..(variants[kind] or 0), kind=kind}
    end
end
register("special", special)

-- Trigger the production strike directly to isolate one instance from the
-- hammer impact, attack speed and chance to roll a bolt.
S.add("DRAGON", "water_strike", {probe=true}, function(plan, id)
    local function hold(player, ctx)
        local center = Game():GetRoom():GetCenterPos()
        player.Position, player.Velocity = center + Vector(0,80), Vector.Zero
        for i,npc in ipairs(ctx.targets) do
            npc.Position, npc.Velocity = center + Vector((i-2)*140,-45), Vector.Zero
        end
    end
    plan.require("native water and applied hits", function()
        return type(Game():GetRoom().SetWaterAmount) == "function"
            and ModCallbacks.MC_POST_ENTITY_TAKE_DMG and true or nil, "REPENTOGON"
    end)
    plan.act(function(player,ctx)
        ctx.cleanupFns = {function() H.recordPlayerHits(false) end}
        player:AddCollectible(ConchBlessing.ItemData.MJOLNIR.id,0,false)
    end)
    for _,row in ipairs({
        {label="dry",stage="1"}, {label="rain",wet=true}, {label="restored"},
        {label="downpour",stage="1c",wet=true}, {label="empty impact",wet=true,miss=true},
    }) do
        plan.section("Mjolnir / " .. row.label)
        if row.stage then
            plan.act(function(_,ctx)
                ctx.entered=ctx.rooms
                Isaac.ExecuteCommand("stage "..row.stage)
            end)
            plan.waitUntil(function(_,ctx) return ctx.rooms>ctx.entered end,180,"reference room")
        elseif row.label == "rain" then
            plan.act(function(player) player:AddCollectible(id,0,false) end)
        elseif row.label == "restored" then
            plan.act(function(player) player:RemoveCollectible(id) end)
        end
        plan.wait(7)
        plan.require("reference room matches",function(player)
            local room = Game():GetRoom()
            return room:HasWater() == (row.wet == true) and Game():GetLevel():GetCurses() == 0
                and player:GetCollectibleNum(id) == (row.label=="rain" and 1 or 0),
                string.format("water=%.2f HasWater=%s",room:GetWaterAmount(),tostring(room:HasWater()))
        end)
        plan.act(function(player,ctx)
            ctx.targets={H.target(player),H.target(player),H.target(player)}
            hold(player,ctx)
        end)
        plan.waitUntil(function(player,ctx)
            hold(player,ctx)
            for _,npc in ipairs(ctx.targets) do if not H.targetReady(npc) then return false end end
            return true
        end,15,"three separate targets")
        plan.act(function(player,ctx)
            player.Damage=10
            H.recordPlayerHits(true)
            ctx.hp={}
            for i,npc in ipairs(ctx.targets) do ctx.hp[i]=npc.HitPoints end
            local m=ConchBlessing.mjolnir
            local before=m._test.boltCount()
            if row.miss then m.strike(player,nil,1,nil,nil,player.Position)
            else m.strike(player,ctx.targets[2],1) end
            ctx.drawn=m._test.boltCount()-before
            ctx.frames=0
        end)
        plan.waitUntil(function(player,ctx)
            hold(player,ctx)
            ctx.frames=ctx.frames+1
            return ctx.frames>=19
        end,22,"damage settles")
        plan.check("one visible bolt, exact HP loss and simultaneous damage",function(_,ctx)
            local ok, stamp, loss = ctx.drawn==1, nil, {}
            for i,npc in ipairs(ctx.targets) do
                local hits = H.playerHits(npc)
                local direct = i==2 and not row.miss
                local want = (direct and 30 or 0)+(row.wet and 3 or 0)
                loss[i]=ctx.hp[i]-npc.HitPoints
                ok = ok and H.near(loss[i],want) and #hits==(direct and 1 or 0)+(row.wet and 1 or 0)
                for n,hit in ipairs(hits) do
                    stamp=stamp or hit.frame
                    ok=ok and hit.frame==stamp and hit.amount==(direct and n==1 and 30 or 3)
                        and hit.flags & DamageFlag.DAMAGE_IGNORE_ARMOR ~= 0
                end
            end
            return ok,string.format("bolts=%d frame=%s HP=%.2f/%.2f/%.2f",ctx.drawn,tostring(stamp),loss[1],loss[2],loss[3])
        end)
        plan.act(function(_,ctx)
            H.recordPlayerHits(false)
            for _,npc in ipairs(ctx.targets) do npc:Remove() end
        end)
    end
end)
S.rows[#S.rows].manual=true

-- Leave the pedestal visible for the game-window recording. The language
-- bench checks the resolved text independently in every locale.
S.add("DRAGON", "eidlook", {probe=true}, function(plan, id)
    plan.require("EID available",function() return EID and true or nil, "EID" end)
    plan.act(function(player,ctx)
        local center=Game():GetRoom():GetCenterPos()
        player.Position,player.Velocity=center+Vector(0,45),Vector.Zero
        ctx.pickup=Isaac.Spawn(EntityType.ENTITY_PICKUP,PickupVariant.PICKUP_COLLECTIBLE,id,center,Vector.Zero,nil)
    end)
    plan.wait(90)
    plan.check("Dragon pedestal remains visible",function(_,ctx)
        return ctx.pickup:Exists() and ctx.pickup.SubType==id, "Dragon"
    end)
end)
S.rows[#S.rows].manual=true
return {}
