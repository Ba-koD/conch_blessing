local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
local S = require("scripts.dev.item_scenarios")
local H = require("scripts.dev.item_test_support")
local DamageOracle = require("scripts.dev.damage_oracle")
require("scripts.dev.dragon_water_probe")

-- Hush's native armor must actually reduce ordinary damage before its HP can
-- prove that a real Dragon bolt and its room shock both bypass that armor.
S.add("DRAGON", "boss_armor", { damage = true }, function(plan, id)
    local power = 500
    local function ready(player, ctx)
        local ok, why = H.targetReady(ctx.target)
        if not ok then return false, why end
        local distance = player.Position:Distance(ctx.target.Position)
        return Game():GetLevel():GetCurrentRoomIndex() == ctx.index and ctx.target:IsBoss()
            and distance > player.Size + ctx.target.Size and ctx.target.HitPoints > power * 2,
            string.format("Hush HP=%.3f distance=%.1f", ctx.target.HitPoints, distance)
    end
    plan.require("applied damage and armor flag available", function()
        return ModCallbacks.MC_POST_ENTITY_TAKE_DMG and DamageFlag.DAMAGE_IGNORE_ARMOR and true or nil,
            "requires post-damage and DAMAGE_IGNORE_ARMOR"
    end)
    plan.act(function(player, ctx)
        local room = Game():GetRoom()
        ctx.index = Game():GetLevel():GetCurrentRoomIndex()
        player.Position = room:GetCenterPos() + Vector(-180, 0)
        room:SetClear(false)
        for i = 0, DoorSlot.NUM_DOOR_SLOTS - 1 do
            local door = room:GetDoor(i)
            if door then door:Close(true) end
        end
        local at = room:GetCenterPos() + Vector(100, 0)
        ctx.target = Isaac.Spawn(EntityType.ENTITY_HUSH, 0, 0, at, Vector.Zero, nil):ToNPC()
        ctx.target:AddEntityFlags(EntityFlag.FLAG_FREEZE)
        ctx.target.CollisionDamage = 0
        ctx.target.EntityCollisionClass = EntityCollisionClass.ENTCOLL_PLAYEROBJECTS
        ctx.cleanupFns = ctx.cleanupFns or {}
        table.insert(ctx.cleanupFns, function() H.recordPlayerHits(false) end)
    end)
    -- As in Wrong Answer Note's armor control, allow the initial 120-update
    -- protection window to expire before measuring sustained boss armor.
    plan.wait(150)
    plan.require("Hush is vulnerable and separated from the player", ready)
    plan.act(function(player, ctx)
        ctx.controlHP = ctx.target.HitPoints
        H.recordPlayerHits(true)
        ctx.target:TakeDamage(power, 0, EntityRef(player), 0)
    end)
    plan.wait(6)
    plan.require("ordinary damage was reduced by Hush's armor", function(_, ctx)
        local hits = H.playerHits(ctx.target)
        local loss = ctx.controlHP - ctx.target.HitPoints
        return #hits == 1 and hits[1].flags & DamageFlag.DAMAGE_IGNORE_ARMOR == 0 and loss > 0 and loss < power,
            string.format("ordinary=%d HP loss=%.4f hits=%d", power, loss, #hits)
    end)
    plan.act(function(player, ctx)
        player:AddCollectible(id, 0, false)
        player.Damage, player.Luck = power, 10
        ctx.before = ctx.target.HitPoints
        H.recordPlayerHits(true)
    end)
    plan.require("same boss, guaranteed direct hit and matching attack power", function(player, ctx)
        local ok, why = ready(player, ctx)
        return ok and player.Damage == power and player.Luck >= 10,
            string.format("%s damage=%.3f luck=%.1f", why, player.Damage, player.Luck)
    end)
    plan.waitUntil(function(_, ctx) return #H.playerHits(ctx.target) > 0 end, 100, "first natural Dragon strike")
    plan.act(function(player) player:RemoveCollectible(id) end)
    plan.wait(6)
    plan.check("Hush loses full direct and room damage on the same update", function(_, ctx)
        local hits = H.playerHits(ctx.target)
        local same, detail = DamageOracle.hpSum(ctx.before, ctx.target.HitPoints, { power, power / 10 })
        local observed = {}
        for _, hit in ipairs(hits) do
            observed[#observed + 1] = string.format("%.3f@%d flags=%d", hit.amount, hit.frame, hit.flags)
        end
        return same and #hits == 2 and hits[1].frame == hits[2].frame
            and hits[1].amount == power and hits[2].amount == power / 10
            and hits[1].flags & hits[2].flags & DamageFlag.DAMAGE_IGNORE_ARMOR ~= 0,
            detail .. " applied=" .. table.concat(observed, ", ")
    end)
end)

for key,spec in pairs({FIRE_BREATH={data="__ConchFireBreath",luck=20,flag="FLAG_BURN",duration=120,countdown="GetBurnCountdown"},
    ICE_BREATH={data="__ConchIceBreath",luck=100,flag="FLAG_FREEZE",duration=60,countdown="GetFreezeCountdown"}}) do
    S.add(key,"status_conditions",{damage=true,conditions=true},function(plan,id)
        plan.require("real weapon observer available",function() return ModCallbacks.MC_POST_TRIGGER_WEAPON_FIRED and true or nil,"weapon events unavailable" end)
        plan.require("applied-hit observer available for status isolation",function()
            return ModCallbacks.MC_POST_ENTITY_TAKE_DMG and true or nil,"requires exact first-hit isolation"
        end)
        plan.act(function(player) player:AddCollectible(id,0,false) end)
        plan.wait(4)
        if key=="ICE_BREATH" then
            plan.act(function(player,ctx) ctx.target=H.target(player) end)
            plan.waitUntil(function(_,ctx) return H.targetReady(ctx.target) end,30,"native freeze control target ready")
            plan.note("native freeze control; diagnostic only, not item verification",function(player,ctx)
                local npc=ctx.target
                local function countdown()
                    return type(npc.GetFreezeCountdown)=="function" and npc:GetFreezeCountdown() or "unavailable"
                end
                local before=countdown()
                npc:AddFreeze(EntityRef(player),60)
                local once=countdown()
                if EntityFlag.FLAG_ICE then npc:AddEntityFlags(EntityFlag.FLAG_ICE) end
                local ice=countdown()
                npc:AddFreeze(EntityRef(player),60)
                local twice=countdown()
                npc:Remove();ctx.target=nil
                return string.format("before=%s AddFreeze(60)=%s after FLAG_ICE=%s repeated AddFreeze(60)=%s",
                    tostring(before),tostring(once),tostring(ice),tostring(twice))
            end)
        end
        for _,luck in ipairs({0,spec.luck,0}) do
            plan.section(key .. " / real status at luck=" .. luck)
            plan.act(function(player) S.collectible(player,CollectibleType.COLLECTIBLE_LUCKY_FOOT,luck) end)
            plan.wait(4)
            plan.act(function(player,ctx)
                ctx.target=H.target(player)
                ctx.target.Position=player.Position+Vector(0,100)
            end)
            plan.waitUntil(function(_,ctx) return H.targetReady(ctx.target) end,30,"status target finishes native initialization")
            plan.act(function(player,ctx)
                local previous=(player:GetData()[spec.data] or {}).attackCount or 0
                H.shoot(player,spec.data,ctx,math.max(1,math.floor(15-player.Luck)-previous))
            end)
            plan.waitUntil(function(_,ctx) return ctx.shots.count>0 end,300,"real breath emitted")
            plan.act(function(player,ctx)
                H.stopShooting()
                ctx.attack=ctx.shots.entities[1]; H.isolateAttack(ctx.attack)
                ctx.target:ClearEntityFlags(EntityFlag.FLAG_FREEZE | EntityFlag.FLAG_NO_TARGET)
                ctx.target.EntityCollisionClass=EntityCollisionClass.ENTCOLL_ALL
                ctx.target.Position=ctx.attack.Position+ctx.attack.Velocity
                ctx.hp=ctx.target.HitPoints
                H.captureDamage(ctx, true)
            end)
            plan.waitUntil(function(_,ctx)
                if ctx.target.HitPoints>=ctx.hp then return false end
                ctx.statusAtHit=ctx.target:HasEntityFlags(EntityFlag[spec.flag])
                local getter=ctx.target[spec.countdown]
                ctx.statusCountdownAtHit=type(getter)=="function" and getter(ctx.target) or nil
                ctx.hitTime=Game():GetFrameCount()
                ctx.hitNpcFrame=ctx.target.FrameCount
                ctx.hitEvidence=H.damageEvidence(ctx)
                H.stopDamageCapture(ctx)
                if ctx.attack:Exists() then ctx.attack:Remove() end
                ctx.attack=nil
                return true
            end,30,"real breath damages enemy")
            plan.check("zero/guaranteed luck produces the correct actual status",function(_,ctx)
                return #ctx.hitCapture.hits==1 and ctx.hitCapture.foreignHits==0 and ctx.statusAtHit==(luck>0),
                    "status=" .. tostring(ctx.statusAtHit) .. " expected=" .. tostring(luck>0)
                    .. "; "..ctx.hitEvidence
            end)
            if luck>0 then
                plan.check("accepted hit starts the engine status countdown",function(_,ctx)
                    local remaining=ctx.statusCountdownAtHit
                    if remaining==nil then return nil,"engine countdown inspection unavailable" end
                    return remaining>0 and remaining<=spec.duration,
                        "remaining="..remaining.." maximum="..spec.duration
                end)
                plan.waitUntil(function(_,ctx) return Game():GetFrameCount()>=ctx.hitTime+spec.duration-5 end,spec.duration,"status remains near its intended duration")
                plan.check("status has not expired early",function(_,ctx) return ctx.target:HasEntityFlags(EntityFlag[spec.flag]),"expected active status" end)
                plan.wait(10)
                plan.check("status expires after its intended duration",function(_,ctx)
                    local getter=ctx.target[spec.countdown]
                    local remaining=type(getter)=="function" and getter(ctx.target) or nil
                    return not ctx.target:HasEntityFlags(EntityFlag[spec.flag]) and (remaining==nil or remaining<=0),
                        "elapsed="..(Game():GetFrameCount()-ctx.hitTime).." NPC updates="..(ctx.target.FrameCount-ctx.hitNpcFrame)
                            .." initial countdown="..tostring(ctx.statusCountdownAtHit).." remaining="..tostring(remaining)
                            .." expected expired status"
                end)
            end
            plan.act(function(_,ctx) ctx.target:Remove(); ctx.target=nil end)
        end
    end)
end

return S
