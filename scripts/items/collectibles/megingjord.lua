local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/systems/thor_set.md
-- 메긴교르드 (Megingjord), Thor's belt of strength: The Belt's neutral answer.
-- Damage x1.5 ("his divine strength grows by half"). A chest that costs a key
-- or a bomb, touched by the holder, is broken open without spending one
-- (REPENTOGON's EntityPickup:TryOpenChest, before the engine's own opening
-- takes its key or bomb). With Mjolnir every closed chest a hammer of the
-- holder's hits (a swing, the spin, a hammer flying out or home) is broken
-- open the same way (Mjolnir's `hammerSpots`).
-- With Mjolnir and Jarngreipr it is part of the Thor set (scripts/items/sets/thor.lua).

local M = {}
ConchBlessing.megingjord = M

local ID = Isaac.GetItemIdByName("Megingjord")
local MJOLNIR = Isaac.GetItemIdByName("Mjolnir")

M.data = {
    damage = 1.5,             -- user decision ("1.5배", the myth's "by half")
    breakRocks = 5,           -- the chest's splinters as it is broken open
    breakShake = 3,
}

-- Chests whose opening costs a key (golden, eternal, mega) or a bomb (stone).
local COSTLY, CHESTS = {}, {}
for _, name in ipairs({ "PICKUP_LOCKEDCHEST", "PICKUP_ETERNALCHEST", "PICKUP_MEGACHEST", "PICKUP_BOMBCHEST" }) do
    local variant = PickupVariant and PickupVariant[name]
    if variant then COSTLY[variant] = true end
end
-- Every chest a hammer breaks open.
for _, name in ipairs({ "PICKUP_CHEST", "PICKUP_BOMBCHEST", "PICKUP_SPIKEDCHEST", "PICKUP_ETERNALCHEST",
    "PICKUP_MIMICCHEST", "PICKUP_OLDCHEST", "PICKUP_WOODENCHEST", "PICKUP_MEGACHEST", "PICKUP_HAUNTEDCHEST",
    "PICKUP_LOCKEDCHEST", "PICKUP_REDCHEST", "PICKUP_MOMSCHEST" }) do
    local variant = PickupVariant and PickupVariant[name]
    if variant then CHESTS[variant] = true end
end
local OPENED = ChestSubType and ChestSubType.CHEST_OPENED or 0
local ROCK_PARTICLE = EffectVariant and EffectVariant.ROCK_PARTICLE or 4

local function holds(player)
    return ID > 0 and player and player:GetCollectibleNum(ID) > 0
end

local function acting(player)
    return player and player:Exists() and not player:IsDead()
        and not (type(player.IsCoopGhost) == "function" and player:IsCoopGhost())
end

local function closed(pickup)
    return pickup and pickup.SubType ~= OPENED and type(pickup.TryOpenChest) == "function"
end

-- Breaks `pickup` open for `player`: the engine's own opening (its loot, its
-- sound), splinters and a small shake. True when it opened.
local function breakOpen(player, pickup)
    local ok, opened = pcall(pickup.TryOpenChest, pickup, player)
    if not ok or opened == false then return false end
    local d = M.data
    for i = 1, d.breakRocks do
        local angle = math.rad(i * 360 / d.breakRocks + math.random(-30, 30))
        local speed = 2 + math.random() * 3
        Isaac.Spawn(EntityType.ENTITY_EFFECT, ROCK_PARTICLE, 0, pickup.Position,
            Vector(math.cos(angle) * speed, math.sin(angle) * speed), player)
    end
    Game():ShakeScreen(d.breakShake)
    return true
end
M.breakOpen = breakOpen

-- ------------------------------------------------------------------ stats
local function syncDamage(player)
    local um = ConchBlessing.stats and ConchBlessing.stats.unifiedMultipliers
    if not um or type(um.SetItemMultiplier) ~= "function" then return end
    local state = ConchBlessing.getUnifiedMultiplierState and ConchBlessing.getUnifiedMultiplierState(player, um)
    local row = state and state.itemMultipliers and state.itemMultipliers[ID]
    local entry = row and row.Damage
    local target = holds(player) and M.data.damage or nil
    if target and (not entry or entry.value ~= target) then
        um:SetItemMultiplier(player, ID, "Damage", target, "Megingjord")
    elseif not target and entry then
        um:RemoveItemMultiplier(player, ID, "Damage")
    else
        return
    end
    if um.QueueCacheUpdate then um:QueueCacheUpdate(player, "Damage") end
    if um.SaveToSaveManager then um:SaveToSaveManager(player) end
end

-- ------------------------------------------------------------------ callbacks
function M.onPlayerUpdate(_, player)
    if ID <= 0 or not player then return end
    syncDamage(player)
end

-- A costly chest the holder touches: broken open before the engine's opening
-- spends a key or a bomb, and the touch is taken (nothing else happens).
function M.onPrePickupCollision(_, pickup, collider)
    if ID <= 0 or not pickup or not COSTLY[pickup.Variant] or not closed(pickup) then return nil end
    local player = collider and collider:ToPlayer()
    if not (holds(player) and acting(player)) then return nil end
    if breakOpen(player, pickup) then return false end
    return nil
end

-- With Mjolnir: every closed chest one of the holder's hammers touches.
function M.onUpdate()
    if ID <= 0 or MJOLNIR <= 0 then return end
    local mj = ConchBlessing.mjolnir
    if not (mj and mj.hammerSpots) then return end
    local game = Game()
    local chests
    for i = 0, game:GetNumPlayers() - 1 do
        local player = Isaac.GetPlayer(i)
        if holds(player) and acting(player) and player:GetCollectibleNum(MJOLNIR) > 0 then
            local spots = mj.hammerSpots(player)
            if #spots > 0 then
                if not chests then
                    chests = {}
                    for _, e in ipairs(Isaac.FindByType(EntityType.ENTITY_PICKUP)) do
                        local pickup = CHESTS[e.Variant] and e:ToPickup()
                        if closed(pickup) then chests[#chests + 1] = pickup end
                    end
                    if #chests == 0 then return end
                end
                for _, pickup in ipairs(chests) do
                    for _, spot in ipairs(spots) do
                        if pickup.SubType ~= OPENED and mj.inSpot(spot, pickup.Position, pickup.Size) then
                            breakOpen(player, pickup)
                            break
                        end
                    end
                end
            end
        end
    end
end

-- Hooks for the offline tests and the `cb test` benches.
M._test = {
    costly = COSTLY,
    chests = CHESTS,
    syncDamage = syncDamage,
}

return M
