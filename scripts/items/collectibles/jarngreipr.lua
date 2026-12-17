local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/systems/thor_set.md
-- 야른그레이프르 (Jarngreipr), Thor's iron gloves: Mom's Bracelet's neutral
-- answer, the skill of Thor's three treasures.
-- Fire rate +0.7. Parry: an enemy projectile that any attack of the holder's
-- touches (their tears, lasers, knives and clubs, bombs and explosions, and
-- Mjolnir's hammers wherever they are) is knocked back at whoever shot it and
-- hits the first enemy in its way for the holder's damage x2 (the myth: Thor
-- catches Geirrodr's red-hot iron in the gloves and throws it back). Who owns
-- an attack is DamageProvenance's lineage, one path for every kind; a knife
-- would break the projectile on touching it, so its touch is taken first
-- (MC_PRE_KNIFE_COLLISION), the rest are seen each update.
-- With Mjolnir: Mjolnir's fire rate x0.5 is gone (the bone club's doubled
-- fire delay, taken back with a x2 tears multiplier), and a parried
-- projectile calls Mjolnir's lightning on the enemy it hits.
-- With Megingjord: an enemy that touches the holder is grabbed and hurled
-- away instead of hurting them, once every 60 seconds; it and every enemy it
-- hits in flight take the holder's damage x5. A boss is not thrown: it takes
-- the x5 and a big push, and its touch is blocked all the same.
-- With both, the Thor set (scripts/items/sets/thor.lua): parried projectiles
-- and hurled enemies burst into lightning that chains on (Mjolnir's bolt).
local DamageProvenance = require("scripts.lib.damage_provenance")
local Sound = require("scripts.lib.sound_volume")

local M = {}
ConchBlessing.jarngreipr = M

local ID = Isaac.GetItemIdByName("Jarngreipr")
local MJOLNIR = Isaac.GetItemIdByName("Mjolnir")
local MEGINGJORD = Isaac.GetItemIdByName("Megingjord")
local PARRY_KEY, HURL_KEY = "jarngreipr_parry", "jarngreipr_hurl"

M.data = {
    tears = 0.7,              -- user decision (fire rate +0.7)
    mjolnirTears = 2,         -- with Mjolnir: undoes the bone club's x0.5
    parryDamage = 2,          -- of the holder's damage
    parrySpeed = 11,          -- at least this fast on its way back
    parryVolume = 0.45,
    parryTint = { 0.75, 0.9, 1.2, 1, 0.12, 0.22, 0.4 },
    explosionReach = 80,      -- an explosion of the holder's parries what is this near
    -- Megingjord + Jarngreipr (user: "근접해서 닿은 적을 매치는 저 멀리 쳐서
    -- 던져버리는걸로 안되나? 쿨타임 60초로").
    hurlCooldown = 60 * 30,
    hurlDamage = 5,           -- of the holder's damage, to it and what it hits
    hurlSpeed = 24,
    hurlTicks = 20,           -- at most this long in flight
    bossPush = 30,
    grabGrace = 30,           -- updates the holder cannot be hurt after a grab
    grabVolume = 0.8,
}

local function holds(player)
    return ID > 0 and player and player:GetCollectibleNum(ID) > 0
end

local function acting(player)
    return player and player:Exists() and not player:IsDead()
        and not (type(player.IsCoopGhost) == "function" and player:IsCoopGhost())
end

local function eligible(npc)
    return npc ~= nil and npc:Exists() and not npc:IsDead() and npc:IsVulnerableEnemy()
        and not npc:HasEntityFlags(EntityFlag.FLAG_FRIENDLY)
end

local function color(c)
    return Color(c[1], c[2], c[3], c[4], c[5], c[6], c[7])
end

-- ------------------------------------------------------------------ stats
-- StatsAPI's additions add up on every call, so one is set only when it
-- differs from the target.
local function syncTears(player)
    local um = ConchBlessing.stats and ConchBlessing.stats.unifiedMultipliers
    if not um or type(um.SetItemAddition) ~= "function" then return end
    local state = ConchBlessing.getUnifiedMultiplierState and ConchBlessing.getUnifiedMultiplierState(player, um)
    local held = holds(player)
    local changed = false
    local additions = state and state.itemAdditions and state.itemAdditions[ID]
    local added = additions and additions.Tears
    local want = held and M.data.tears * player:GetCollectibleNum(ID) or nil
    if want and not (added and math.abs((added.cumulative or 0) - want) < 1e-6) then
        if added then um:RemoveItemAddition(player, ID, "Tears") end
        um:SetItemAddition(player, ID, "Tears", want, "Jarngreipr")
        changed = true
    elseif not want and added then
        um:RemoveItemAddition(player, ID, "Tears")
        changed = true
    end
    local multipliers = state and state.itemMultipliers and state.itemMultipliers[ID]
    local multiplied = multipliers and multipliers.Tears
    local factor = held and MJOLNIR > 0 and player:GetCollectibleNum(MJOLNIR) > 0 and M.data.mjolnirTears or nil
    if factor and (not multiplied or multiplied.value ~= factor) then
        um:SetItemMultiplier(player, ID, "Tears", factor, "Jarngreipr + Mjolnir")
        changed = true
    elseif not factor and multiplied then
        um:RemoveItemMultiplier(player, ID, "Tears")
        changed = true
    end
    if not changed then return end
    if um.QueueCacheUpdate then um:QueueCacheUpdate(player, "Tears") end
    if um.SaveToSaveManager then um:SaveToSaveManager(player) end
end

function M.onPlayerUpdate(_, player)
    if ID <= 0 or not player then return end
    syncTears(player)
end

-- ------------------------------------------------------------------ the parry
local parried = {}    -- projectile hash -> { ptr, owner, last }
local soundFrame = -1
-- What the benches read: each parry (the attack's kind) and each return hit.
local log = { parries = {}, returns = {} }
local function note(list, row)
    list[#list + 1] = row
    if #list > 64 then table.remove(list, 1) end
end

local function holderOf(entity)
    local player = entity and DamageProvenance.getPlayerOwner(entity)
    if holds(player) and acting(player) then return player end
    return nil
end

-- Sent back at whoever shot it, off the holder's side now. `kind` names the
-- attack that touched it (tear, laser, bomb, knife, hammer, explosion).
local function parry(player, projectile, kind)
    if not projectile or not projectile:Exists() or projectile:IsDead() then return end
    local hash = GetPtrHash(projectile)
    if parried[hash] then return end
    note(log.parries, { frame = Game():GetFrameCount(), kind = kind or "?", owner = GetPtrHash(player) })
    local d = M.data
    local shooter = projectile.SpawnerEntity or projectile.Parent
    local dir
    if shooter and shooter:Exists() and not shooter:IsDead() and shooter.Type ~= EntityType.ENTITY_PLAYER then
        dir = shooter.Position - projectile.Position
    else
        dir = projectile.Velocity * -1
    end
    if dir:Length() < 0.01 then dir = Vector(1, 0) end
    projectile.Velocity = dir:Resized(math.max(projectile.Velocity:Length(), d.parrySpeed))
    if ProjectileFlags then
        if ProjectileFlags.CANT_HIT_PLAYER then projectile:AddProjectileFlags(ProjectileFlags.CANT_HIT_PLAYER) end
        -- whatever steered it toward the player steers it no more
        local steer = 0
        for _, name in ipairs({ "SMART", "SMART_PERFECT", "ORBIT_CW", "ORBIT_CCW", "BOOMERANG", "CURVE_LEFT",
            "CURVE_RIGHT", "TURN_HORIZONTAL", "WIGGLE", "MEGA_WIGGLE", "SINE_VELOCITY", "CONTINUUM", "MOVE_TO_PARENT",
            "BOUNCE", "BOUNCE_FLOOR", "GHOST", "DECELERATE", "ACCELERATE", "ANTI_GRAVITY" }) do
            steer = steer | (ProjectileFlags[name] or 0)
        end
        if steer ~= 0 then projectile:ClearProjectileFlags(steer) end
    end
    projectile.FallingSpeed, projectile.FallingAccel = 0, -0.1
    projectile.Color = color(d.parryTint)
    parried[hash] = { ptr = EntityPtr(projectile), owner = EntityPtr(player),
        last = Vector(projectile.Position.X, projectile.Position.Y) }
    local frame = Game():GetFrameCount()
    if soundFrame ~= frame then
        soundFrame = frame
        SFXManager():Play(SoundEffect.SOUND_BISHOP_HIT, Sound.volume(d.parryVolume), 0, false, 1.1)
    end
end
M.parry = parry

-- The distance from `point` to the segment `a`-`b`.
local function segmentDistance(point, a, b)
    local ab = b - a
    local length = ab:LengthSquared()
    if length < 0.0001 then return point:Distance(a) end
    local t = math.max(0, math.min(1, (point - a):Dot(ab) / length))
    return point:Distance(a + ab * t)
end

-- What a projectile touches of an attack: tears and bombs by their size,
-- lasers along their beam (a ring by its radius), knives by their size, and a
-- melee swing (a club's or Spirit Sword's hitbox) by the swing's reach in
-- front of its owner: the engine's swing hits far past the hitbox's own size
-- (Mjolnir measured 56 past its centre, nothing behind; `swingReach`).
local MOMS_KNIFE = KnifeVariant and KnifeVariant.MOMS_KNIFE or 0
local HITBOX = KnifeSubType and KnifeSubType.CLUB_HITBOX or 4
local SWING_REACH = 56
local function touches(projectile, attack, owner)
    local reach = projectile.Size
    if attack.Type == EntityType.ENTITY_LASER then
        local laser = attack:ToLaser()
        if not laser then return false end
        local width = math.max(laser.Size or 0, 8)
        if type(laser.IsCircleLaser) == "function" and laser:IsCircleLaser() then
            return math.abs(projectile.Position:Distance(laser.Position) - (laser.Radius or 0)) <= reach + width
        end
        local finish = type(laser.GetEndPoint) == "function" and laser:GetEndPoint() or nil
        if not finish then return false end
        return segmentDistance(projectile.Position, laser.Position, finish) <= reach + width
    end
    local scale = attack.SpriteScale and math.max(attack.SpriteScale.X, attack.SpriteScale.Y) or 1
    if attack.Type == EntityType.ENTITY_KNIFE and attack.SubType == HITBOX and owner then
        local parent = attack:ToKnife() and attack:ToKnife():GetHitboxParentKnife()
        local size = parent and parent:ToKnife() and parent:ToKnife().Scale or 1
        return ConchBlessing.mjolnir and ConchBlessing.mjolnir.inSpot({ position = attack.Position,
            radius = SWING_REACH * math.max(1, size), origin = owner.Position, dir = attack.Position - owner.Position },
            projectile.Position, reach) or false
    end
    return projectile.Position:Distance(attack.Position) <= reach + (attack.Size or 0) * math.max(1, scale)
end

-- A knife attacks while it flies or swings, and Mom's Knife always does; a
-- club or sword resting in the hand does not.
local function knifeAttacks(knife)
    return knife.SubType == HITBOX or knife.Variant == MOMS_KNIFE or knife:IsFlying()
end

-- The holder's attacks that can touch a projectile, gathered once an update.
local function attacksOf(holders)
    local list = {}
    local function take(entity, kind)
        local owner = holderOf(entity)
        if owner and holders[GetPtrHash(owner)] then list[#list + 1] = { entity = entity, owner = owner, kind = kind } end
    end
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_TEAR)) do take(e, "tear") end
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_LASER)) do take(e, "laser") end
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_BOMB)) do
        local bomb = e:ToBomb()
        if bomb and bomb.IsFetus then take(e, "bomb") end
    end
    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_KNIFE)) do
        local knife = e:ToKnife()
        if knife and knifeAttacks(knife) then take(e, "knife") end
    end
    return list
end

-- A parried projectile hits the first enemy in its way: the holder's damage
-- x2, Mjolnir's lightning with Mjolnir (chaining on with the Thor set).
local function flyParried()
    local d = M.data
    for hash, row in pairs(parried) do
        local projectile = row.ptr.Ref
        local owner = row.owner.Ref and row.owner.Ref:ToPlayer()
        if not (projectile and projectile:Exists() and not projectile:IsDead()) or not owner then
            parried[hash] = nil
        else
            local from, to = row.last, projectile.Position
            local mid = (from + to) * 0.5
            local hit
            for _, e in ipairs(Isaac.FindInRadius(mid, from:Distance(to) * 0.5 + projectile.Size + 80, EntityPartition.ENEMY)) do
                local npc = e:ToNPC()
                if eligible(npc) and segmentDistance(npc.Position, from, to) <= projectile.Size + npc.Size then
                    hit = npc
                    break
                end
            end
            if hit then
                parried[hash] = nil
                DamageProvenance.withTriggeredSource(owner, PARRY_KEY, nil, PARRY_KEY, function()
                    hit:TakeDamage(owner.Damage * d.parryDamage, 0, EntityRef(owner), 0)
                end)
                note(log.returns, { frame = Game():GetFrameCount(), target = GetPtrHash(hit), amount = owner.Damage * d.parryDamage })
                local mj = ConchBlessing.mjolnir
                if mj and mj.strike and MJOLNIR > 0 and owner:GetCollectibleNum(MJOLNIR) > 0 then
                    mj.strike(owner, hit, 1)
                end
                projectile:Die()
            else
                row.last = Vector(to.X, to.Y)
            end
        end
    end
end

function M.onUpdate()
    if ID <= 0 then return end
    local game = Game()
    local holders, any = {}, false
    for i = 0, game:GetNumPlayers() - 1 do
        local player = Isaac.GetPlayer(i)
        if holds(player) and acting(player) then holders[GetPtrHash(player)] = player; any = true end
    end
    if any then
        local projectiles = Isaac.FindByType(EntityType.ENTITY_PROJECTILE)
        if #projectiles > 0 then
            local attacks = attacksOf(holders)
            local mj = ConchBlessing.mjolnir
            local spots = {}
            if mj and mj.hammerSpots then
                for hash, player in pairs(holders) do spots[hash] = mj.hammerSpots(player) end
            end
            for _, e in ipairs(projectiles) do
                local projectile = e:ToProjectile()
                if projectile and not parried[GetPtrHash(projectile)] and not projectile:IsDead() then
                    local by, kind
                    for _, attack in ipairs(attacks) do
                        if touches(projectile, attack.entity, attack.owner) then by, kind = attack.owner, attack.kind break end
                    end
                    if not by then
                        for hash, list in pairs(spots) do
                            for _, spot in ipairs(list) do
                                if mj.inSpot(spot, projectile.Position, projectile.Size) then
                                    by, kind = holders[hash], "hammer"
                                    break
                                end
                            end
                            if by then break end
                        end
                    end
                    if by then parry(by, projectile, kind) end
                end
            end
        end
    end
    if next(parried) then flyParried() end
    M.updateHurls()
end

-- A knife of the holder's breaks a projectile it touches: the touch is the
-- parry instead.
function M.onPreKnifeCollision(_, knife, collider)
    if ID <= 0 or not collider or collider.Type ~= EntityType.ENTITY_PROJECTILE then return nil end
    local projectile = collider:ToProjectile()
    if not projectile then return nil end
    if parried[GetPtrHash(projectile)] then return true end
    local owner = holderOf(knife)
    if not owner then return nil end
    parry(owner, projectile, "knife")
    return true
end

-- A projectile running into an attack of the holder's (Spirit Sword's swing
-- breaks shots that touch it, from the projectile's side): the touch is the
-- parry instead.
local KINDS = { [EntityType.ENTITY_KNIFE] = "knife", [EntityType.ENTITY_TEAR] = "tear",
    [EntityType.ENTITY_BOMB] = "bomb", [EntityType.ENTITY_LASER] = "laser" }
function M.onPreProjectileCollision(_, projectile, collider)
    if ID <= 0 or not projectile or not collider then return nil end
    local kind = KINDS[collider.Type]
    if not kind then return nil end
    if parried[GetPtrHash(projectile)] then return true end
    local owner = holderOf(collider)
    if not owner then return nil end
    parry(owner, projectile, kind)
    return true
end

-- An explosion of the holder's (Dr. Fetus's bombs, Epic Fetus's rockets)
-- parries every projectile in its blast.
function M.onEffectInit(_, effect)
    if ID <= 0 or not effect or effect.Variant ~= EffectVariant.BOMB_EXPLOSION then return end
    local owner = holderOf(effect)
    if not owner then return end
    local reach = M.data.explosionReach * math.max(1, effect.SpriteScale.X)
    for _, e in ipairs(Isaac.FindInRadius(effect.Position, reach + 40, EntityPartition.BULLET)) do
        local projectile = e:ToProjectile()
        if projectile and projectile.Position:Distance(effect.Position) <= reach + projectile.Size then
            parry(owner, projectile, "explosion")
        end
    end
end

-- ------------------------------------------------------------------ the hurl
local hurls = {}      -- enemy hash -> { ptr, owner, dir, ticks, hit }
local cooldowns = {}  -- player hash -> the frame of the last grab

local function bothBelts(player)
    return holds(player) and MEGINGJORD > 0 and player:GetCollectibleNum(MEGINGJORD) > 0
end

local function thorLightning(player, npc)
    local thor, mj = ConchBlessing.thor, ConchBlessing.mjolnir
    if thor and thor.active(player) and mj and mj.strike then mj.strike(player, npc, 1) end
end

local function hurt(player, npc, key)
    DamageProvenance.withTriggeredSource(player, key, nil, key, function()
        npc:TakeDamage(player.Damage * M.data.hurlDamage, 0, EntityRef(player), 0)
    end)
end

local function land(row, npc, player)
    hurls[GetPtrHash(npc)] = nil
    if not (player and eligible(npc)) then return end
    hurt(player, npc, HURL_KEY)
    Game():ShakeScreen(6)
    SFXManager():Play(SoundEffect.SOUND_FORESTBOSS_STOMPS, Sound.volume(0.6), 0, false, 1)
    thorLightning(player, npc)
end

-- Grabbed: a boss takes the blow and a big push; anything else is thrown.
local function grab(player, npc)
    local d = M.data
    local dir = npc.Position - player.Position
    if dir:Length() < 0.01 then dir = Vector(1, 0) end
    dir = dir:Resized(1)
    SFXManager():Play(SoundEffect.SOUND_PUNCH, Sound.volume(d.grabVolume), 0, false, 0.8)
    if npc:IsBoss() then
        hurt(player, npc, HURL_KEY)
        npc:AddVelocity(dir * d.bossPush)
        thorLightning(player, npc)
        return
    end
    hurls[GetPtrHash(npc)] = { ptr = EntityPtr(npc), owner = EntityPtr(player), dir = dir, ticks = 0, hit = {} }
    npc.Velocity = dir * d.hurlSpeed
end

-- An enemy touching the holder (its own body, not a shot, a laser or a blast)
-- is grabbed instead of hurting them, once every `hurlCooldown`.
function M.onPlayerDamage(_, entity, _, flags, source)
    if ID <= 0 or not entity then return nil end
    local player = entity:ToPlayer()
    if not (player and bothBelts(player) and acting(player)) then return nil end
    local npc = source and source.Entity and source.Entity:ToNPC()
    if not (npc and npc:IsActiveEnemy(false) and not npc:HasEntityFlags(EntityFlag.FLAG_FRIENDLY)) then return nil end
    local blocked = (DamageFlag.DAMAGE_EXPLOSION or 0) | (DamageFlag.DAMAGE_LASER or 0) | (DamageFlag.DAMAGE_CRUSH or 0)
        | (DamageFlag.DAMAGE_FIRE or 0) | (DamageFlag.DAMAGE_ACID or 0) | (DamageFlag.DAMAGE_SPIKES or 0)
    if flags & blocked ~= 0 then return nil end
    local hash = GetPtrHash(player)
    local now = Game():GetFrameCount()
    if cooldowns[hash] and now - cooldowns[hash] < M.data.hurlCooldown then return nil end
    cooldowns[hash] = now
    grab(player, npc)
    player:SetMinDamageCooldown(M.data.grabGrace)
    return false
end

-- In flight: kept on course, hitting every enemy it meets; it lands on a
-- wall, on its last tick or as it dies.
function M.updateHurls()
    if next(hurls) == nil then return end
    local d = M.data
    for hash, row in pairs(hurls) do
        local npc = row.ptr.Ref and row.ptr.Ref:ToNPC()
        local player = row.owner.Ref and row.owner.Ref:ToPlayer()
        if not (npc and npc:Exists() and not npc:IsDead()) or not player then
            hurls[hash] = nil
        else
            row.ticks = row.ticks + 1
            npc.Velocity = row.dir * d.hurlSpeed
            for _, e in ipairs(Isaac.FindInRadius(npc.Position, npc.Size + 60, EntityPartition.ENEMY)) do
                local other = e:ToNPC()
                local key = other and GetPtrHash(other)
                if other and key ~= hash and not row.hit[key] and eligible(other)
                    and other.Position:Distance(npc.Position) <= other.Size + npc.Size then
                    row.hit[key] = true
                    hurt(player, other, HURL_KEY)
                    other:AddVelocity(row.dir * (d.hurlSpeed * 0.5))
                    thorLightning(player, other)
                end
            end
            if npc:CollidesWithGrid() or row.ticks >= d.hurlTicks then land(row, npc, player) end
        end
    end
end

function M.onNewRoom()
    parried, hurls = {}, {}
end

function M.onGameStarted()
    parried, hurls, cooldowns = {}, {}, {}
end

-- Parried projectiles fly on as they are; nothing else of ours is left on an entity.
function M.onModUnload()
    parried, hurls = {}, {}
end

-- The grab must cancel the hit before anything at the default priority reacts
-- to it (as 장승's shelter does, docs/systems/player_hits.md).
if type(ConchBlessing.AddCallback) == "function" and ModCallbacks then
    local EARLY = CallbackPriority and CallbackPriority.EARLY or -100
    if type(ConchBlessing.AddPriorityCallback) == "function" then
        ConchBlessing:AddPriorityCallback(ModCallbacks.MC_ENTITY_TAKE_DMG, EARLY, M.onPlayerDamage, EntityType.ENTITY_PLAYER)
    else
        ConchBlessing:AddCallback(ModCallbacks.MC_ENTITY_TAKE_DMG, M.onPlayerDamage, EntityType.ENTITY_PLAYER)
    end
end

-- Hooks for the offline tests and the `cb test` benches.
M._test = {
    log = log,
    parried = function() return parried end,
    hurls = function() return hurls end,
    cooldowns = function() return cooldowns end,
    touches = touches,
    syncTears = syncTears,
}

return M
