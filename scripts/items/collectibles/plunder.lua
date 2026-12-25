local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/items/plunder.md (read before changing this file)
-- 약탈 (Plunder): Steam Sale's negative Magic Conch answer (user design
-- 2026-12-02: instead of stealing, the player fights for what they cannot or
-- will not pay for). Shops stay exactly as they are; nothing is shown as free.
-- While the player holds it:
--
--   coins   a price they can pay is paid as usual; one they cannot pay takes
--           every coin they have and brings Greed, with health the coins
--           short times their DPS (tears a second times damage) times the
--           item's quality, at least 1 (user decision 2026-12-03; it was their
--           damage a few times per coin short), so coins keep their worth and
--           saving them makes the fight shorter (user decisions 2026-12-02);
--   hearts  a deal that leaves them at least as much health as its price is
--           paid as usual; one that would leave less (the hearts of its price
--           are missing, paying kills, or what is left is less than the price:
--           user decision 2026-12-02, replacing "only when paying kills",
--           which almost never happened; both weighed with a red heart as
--           three soul hearts, user decision 2026-12-03) is not paid and brings the Fallen
--           instead, one for a
--           deal of at most one heart's worth and two for a dearer one (one
--           heart, one or two soul hearts: 1; two hearts, three soul hearts,
--           one heart with soul hearts: 2), each with health 33 times their
--           DPS, 66 for a two-heart deal in all (user decision 2026-12-02, after a version where a heart
--           price was never paid: the engine sells a deal even when paying
--           kills, so this is where a fight saves the player). Half of these
--           deals bring Satan instead (user request the same day), one Satan
--           with as much health as the Fallen he replaces, his body alone: the
--           engine's Satan begins as a statue that wakes about 130 updates
--           after it appears, sends The Fallen and two leeches, stands up 600
--           strong once they are gone and, when he dies, leaves two stomping
--           legs (measured 2026-12-02), so the statue's timer is set near its
--           end, everything he would spawn is stopped as it spawns, and his
--           health is set the moment he stands up. Which one guards a deal
--           comes from the deal's own seed, so its description can say.
--
-- The enemies' health follows the player's DPS (tears a second times damage)
-- so a fight takes about as long however strong the build is (Greed's own
-- health is 80 on the first floor and The Fallen's 105, growing every floor). The price is the one the engine shows, which
-- follows the player's health (measured 2026-12-02 with cb test deal_price: a
-- one-heart item shows one heart with any heart container and three soul
-- hearts with none, so for a player with no containers two Fallen guard it;
-- one container and a one-heart deal, and Isaac died paying it).
--
-- The doors shut while the fight lasts and the pickup cannot be taken; when
-- every enemy of the fight is dead the pickup is the player's at once (user
-- decision: no walking back for it): it becomes free and REPENTOGON's
-- ForceCollide touches it for the player where it stands, so the engine hands
-- it over the way it hands over any pickup (a deal still counts as a deal).
-- Moving a pedestal onto the player does not work (measured 2026-12-02: it
-- stayed where it was). Without REPENTOGON the pickup is left free where it
-- stands for the player to take.
--
-- A fight pays nothing beyond the pickup (user request 2026-12-02): nothing an
-- enemy of the fight spawns as a pickup ever appears (MC_PRE_ENTITY_SPAWN turns
-- it into an empty effect, removed as it starts: Greed otherwise drops a
-- handful of pennies and nickels, once a Steam Sale pedestal, all spawned with
-- the dead Greed as spawner, and its EntityFlag.FLAG_NO_REWARD does not stop
-- them, though it does stop the Fallen's); only a pickup whose spawner is one
-- of the fight's own marked enemies is touched. The room carries
-- RoomDescriptor.FLAG_NO_REWARD, the engine's flag for traps that lock the
-- player in, until it is clear again (otherwise the reopened room pays a clear
-- reward, measured: half a heart), then the flag is taken off if the room did
-- not have it before.
--
-- The fight is marked on the item (user request 2026-12-02: both previewed
-- ideas, docs/previews/plunder/reveal_preview.py, together): the enemies leap
-- out of the item in red smoke, the item flashes red and stays dimmed and a
-- lock drops onto it (the red chains to each enemy were dropped at the user's
-- request of 2026-12-03, "사슬 그냥 표시하지말고 자물쇠만"); when the fight is
-- won the lock shakes and breaks in two, the item gets its own colour back and
-- only then is it handed over. All of it is cosmetic: standalone sprites drawn
-- in MC_POST_RENDER, the vanilla poof, and the item's Color and
-- SpriteOffset borrowed by value and put back when the fight is won, the room
-- changes, the game exits or this mod unloads.
--
-- One fight at a time, kept for its room visit only: leaving the room (a
-- teleport) ends it, the coins stay paid and the pickup keeps its price. Only
-- the hand-over uses REPENTOGON (EID: recommended).
ConchBlessing.plunder = {}
local M = ConchBlessing.plunder

local Sound = require("scripts.lib.sound_volume")
local SeedHash = require("scripts.lib.seed_hash")
local GreedAI = require("scripts.items.collectibles.plunder_greed")
M.greed = GreedAI
local Devils = require("scripts.items.collectibles.plunder_devils")
M.devils = Devils

local ITEM_ID = Isaac.GetItemIdByName("Plunder")
local FREE = PickupPrice and PickupPrice.PRICE_FREE or -1000
local DATA_KEY = "__ConchBlessingPlunder"

M.data = {
    -- Greed's health is the coins short times the player's DPS (tears a second
    -- times damage) times the item's quality, at least 1 (user decision
    -- 2026-12-03, "내 DPS(연사 X 공격력) X 아이템 퀄리티(최소 1)", keeping the
    -- coins short; it was the player's damage three times per coin short)
    greedQualityMin = 1,
    -- each Fallen's health: the player's DPS this many times (Satan: this per
    -- Fallen he replaces), so a two-heart deal's guards have 66 times the DPS in
    -- all (user decisions 2026-12-03, "체력 거래는 내 데미지 66배로", the whole
    -- deal, then "dps 66배로": the DPS in place of the damage)
    fallenTimes = 33,
    -- what a red half heart (and a heart container's half of a price) is worth
    -- in soul half hearts when a heart deal is weighed: one heart is three soul
    -- hearts, as the engine prices a one-heart deal for a player with no heart
    -- container (user decision 2026-12-03), so soul hearts no longer stand in
    -- for heart containers one for one
    redWorth = 3,
    -- a deal that would start a fight is, one time in ten, simply taken for
    -- free instead (user requests 2026-12-03): decided by the deal's own seed,
    -- and never shown anywhere ("표시하지말고 모르게"): its description names the
    -- enemy as usual
    freeChance = 0.1,
    freeSalt = 0x5bd1e995,
    greed = { type = EntityType.ENTITY_GREED or 50, variant = 0 },
    fallen = { type = EntityType.ENTITY_FALLEN or 81, variant = 0 },
    satan = { type = EntityType.ENTITY_SATAN or 84, variant = 0 },
    satanChance = 0.5,   -- a heart deal taken by force brings Satan instead of the Fallen
    satanSalt = 0x2545f491,
    satanWake = 125,     -- the statue's StateFrame at spawn: it wakes at about 130
    statueScan = 240,    -- updates of a Satan fight in which his statue's cells are freed
    -- Greed's own shots come out as coins, and the summon the engine picks for
    -- him runs one of plunder_greed.lua's patterns instead (user requests
    -- 2026-12-02).
    spawnDistance = 120, -- an enemy comes out at least this far from the player
    fallenGap = 90,      -- the second Fallen stands this far from the first
    handOver = 60,       -- updates the won pickup keeps being touched for its owner
    guard = 90,          -- updates after a fight ends that its enemies' drops are still stopped
}

local P = PickupPrice or {}
-- How many Fallen guard each heart price: one for at most one heart's worth,
-- two above (a soul heart counts as half a heart).
M.HEART_PRICES = {
    [P.PRICE_ONE_HEART or -1] = 1,
    [P.PRICE_TWO_HEARTS or -2] = 2,
    [P.PRICE_THREE_SOULHEARTS or -3] = 2,
    [P.PRICE_ONE_HEART_AND_TWO_SOULHEARTS or -4] = 2,
    [P.PRICE_ONE_SOUL_HEART or -7] = 1,
    [P.PRICE_TWO_SOUL_HEARTS or -8] = 1,
    [P.PRICE_ONE_HEART_AND_ONE_SOUL_HEART or -9] = 2,
}

local function isActingPlayer(player)
    if not player then return false end
    if type(player.IsDead) == "function" and player:IsDead() then return false end
    if type(player.IsCoopGhost) == "function" and player:IsCoopGhost() then return false end
    return true
end

local function holds(player)
    return ITEM_ID > 0 and isActingPlayer(player) and player:GetCollectibleNum(ITEM_ID) > 0
end
M.holds = holds

-- ------------------------------------------------------------------ pure rules

-- Each heart price: the heart containers and soul half-hearts it takes.
M.HEART_COSTS = {
    [P.PRICE_ONE_HEART or -1] = { red = 1, soul = 0 },
    [P.PRICE_TWO_HEARTS or -2] = { red = 2, soul = 0 },
    [P.PRICE_THREE_SOULHEARTS or -3] = { red = 0, soul = 6 },
    [P.PRICE_ONE_HEART_AND_TWO_SOULHEARTS or -4] = { red = 1, soul = 4 },
    [P.PRICE_ONE_SOUL_HEART or -7] = { red = 0, soul = 2 },
    [P.PRICE_TWO_SOUL_HEARTS or -8] = { red = 0, soul = 4 },
    [P.PRICE_ONE_HEART_AND_ONE_SOUL_HEART or -9] = { red = 1, soul = 2 },
}

-- The health a player with this health would have left after paying a deal
-- of this price, worth counted in soul half hearts (a red half heart is
-- M.data.redWorth of them), or nil when the containers or soul hearts of the
-- price are missing. `health` is in half hearts: max = heart containers, red
-- (GetHearts: red in containers and in bone hearts), soul (black hearts
-- included), bone (bone hearts). The containers go with the red in them; a
-- bone heart is worth the red in it, or one hit (one soul half) when empty.
function M.leftAfter(price, health)
    local cost = M.HEART_COSTS[price]
    if not cost or not health then return nil end
    local containers, soul = health.max or 0, health.soul or 0
    if containers < cost.red * 2 or soul < cost.soul then return nil end
    local red = health.red or 0
    local inContainers = math.min(red, containers)
    local inBones = red - inContainers
    local emptyBones = math.max(0, (health.bone or 0) - math.ceil(inBones / 2))
    local redLeft = math.min(inContainers, containers - cost.red * 2) + inBones
    return redLeft * M.data.redWorth + (soul - cost.soul) + emptyBones
end

-- A deal's price in soul half hearts (a heart container is two red halves,
-- each M.data.redWorth of them).
function M.priceOf(price)
    local cost = M.HEART_COSTS[price]
    return cost and cost.red * 2 * M.data.redWorth + cost.soul or nil
end

-- Whether paying a deal of this price would kill a player with this health:
-- its hearts are missing, or nothing would be left.
function M.wouldKill(price, health)
    if not (M.HEART_COSTS[price] and health) then return false end
    local left = M.leftAfter(price, health)
    return left == nil or left <= 0
end

-- Whether Plunder takes this deal by force: paying would leave the player
-- less health than the price, both weighed with a heart as three soul hearts
-- (a deal that kills included).
function M.tooDear(price, health)
    if not (M.HEART_COSTS[price] and health) then return false end
    local left = M.leftAfter(price, health)
    return left == nil or left < M.priceOf(price)
end

-- A pickup's own roll in [0, 1) from its seed, salted: no gameplay RNG, and the
-- same deal always rolls alike.

-- Satan or the Fallen for a heart deal.
function M.satanRoll(seed) return SeedHash.roll(seed, M.data.satanSalt) end

-- Taken for free instead of a fight.
function M.freeRoll(seed) return SeedHash.roll(seed, M.data.freeSalt) end

-- What touching a pickup of this price with these coins and this health
-- starts, or nil when it is bought as usual (or has no price): { kind =
-- "greed", short, quality, times }, { kind = "fallen", count, times } or {
-- kind = "satan", count = 1, times }, `times` being each enemy's health in
-- multiples of the player's DPS (M.dpsOf); `seed` (the pickup's) picks Satan or the Fallen, `quality` is
-- the item's (a pickup that is no item counts as the least).
function M.planFor(price, coins, health, seed, quality)
    price = tonumber(price) or 0
    if price > 0 then
        local short = price - math.max(0, tonumber(coins) or 0)
        if short <= 0 then return nil end
        local q = math.max(M.data.greedQualityMin, math.floor(tonumber(quality) or 0))
        return { kind = "greed", short = short, quality = q, times = short * q }
    end
    local count = M.HEART_PRICES[price]
    if not (count and M.tooDear(price, health)) then return nil end
    if seed and M.satanRoll(seed) < M.data.satanChance then
        return { kind = "satan", count = 1, times = M.data.fallenTimes * count }
    end
    return { kind = "fallen", count = count, times = M.data.fallenTimes }
end

local function healthOf(player)
    local bone = type(player.GetBoneHearts) == "function" and player:GetBoneHearts() or 0
    return { max = player:GetMaxHearts(), red = player:GetHearts(), soul = player:GetSoulHearts(), bone = bone }
end

-- What this player touching this pickup would start, or nil.
function M.planForPickup(pickup, player)
    if not (pickup and player) then return nil end
    local price = pickup.Price
    if price == 0 or price == FREE then return nil end
    if pickup.Variant == PickupVariant.PICKUP_COLLECTIBLE and pickup.SubType == 0 then return nil end
    return M.planFor(price, player:GetNumCoins(), healthOf(player), pickup.InitSeed, M.qualityOf(pickup))
end

-- An item pickup's quality (nil for any other pickup).
function M.qualityOf(pickup)
    if not pickup or pickup.Variant ~= PickupVariant.PICKUP_COLLECTIBLE or pickup.SubType <= 0 then return nil end
    local ok, config = pcall(function() return Isaac.GetItemConfig():GetCollectible(pickup.SubType) end)
    return ok and config and tonumber(config.Quality) or nil
end

-- The player's DPS: tears a second (30 / (MaxFireDelay + 1)) times damage.
function M.dpsOf(player)
    local delay = (tonumber(player.MaxFireDelay) or 10) + 1
    if delay <= 0 then delay = 0.25 end
    return 30 / delay * math.max(0, tonumber(player.Damage) or 0)
end

-- An enemy's health for a plan's multiple of this player's DPS.
function M.healthFor(times, base)
    return math.max(1, (tonumber(times) or 0) * math.max(0, tonumber(base) or 0))
end

-- ------------------------------------------------------------------ the fight

-- The fight of this room visit: { target, hash, owner, ownerHash, kind,
-- enemies, won, handOver }. Gone on every new room, game start and exit.
local fight = nil
-- The room whose no-reward flag a fight put on: { index }, until it is clear.
local flagged = nil
-- Updates left in which the fight's enemies' drops are stopped, and the seeds
-- of the drops turned into empty effects that are still to be removed.
local guard = 0
local stopped = {}
local evidence = { shots = 0, free = 0, splits = 0 }
-- The last fight's enemies while any of them still exists (a dead Satan plays
-- his death for about 120 updates before his legs would come): the stop on
-- what they spawn lasts until they are all gone.
local lingering = nil

local NO_REWARD_ROOM = RoomDescriptor and RoomDescriptor.FLAG_NO_REWARD or (1 << 7)
local NO_REWARD_NPC = EntityFlag and EntityFlag.FLAG_NO_REWARD or (1 << 42)

local function live(ptr)
    local entity = ptr and ptr.Ref
    if entity and entity:Exists() then return entity end
    return nil
end

-- ------------------------------------------------------------------ the look

M.look = {
    leap = 8,          -- updates an enemy takes to leap out of the item
    arc = 30,          -- how high it leaps
    flash = 6,         -- updates the item flashes red and shakes
    dim = 0.55,        -- the item's brightness while it is guarded
    lockDrop = 5,      -- updates the lock takes to drop onto the item
    lockShake = 6,     -- updates the lock shakes once the fight is won
    lockBreak = 14,    -- updates its halves take to fall away
    lockAt = -8,       -- the lock's foot above the pickup's position
    volume = 0.8,
}
local SFX = SoundEffect or {}
local SOUNDS = {
    summon = SFX.SOUND_SUMMON_POOF or 286,
    lockDown = SFX.SOUND_KEY_DROP0 or 59,
    unlock = SFX.SOUND_UNLOCK00 or 156,
}

-- item: { ptr, hash, color, offset, start } the plundered pickup's borrowed look;
-- lock: { pos, start, breakAt }; leaps: npc hash -> { ptr, from, to, start,
-- collision, grid, offset }.
local look = { item = nil, lock = nil, leaps = {} }
local marks = nil

local function play(id)
    if id and SFXManager then SFXManager():Play(id, Sound.volume(M.look.volume), 0, false, 1) end
end

local function marksSprite()
    if marks == false then return nil end
    if not marks then
        local ok, sprite = pcall(Sprite)
        if not ok or not sprite then marks = false; return nil end
        sprite:Load("gfx/effects/conch_plunder_marks.anm2", true)
        if ConchBlessing.AprilFools then ConchBlessing.AprilFools.Watch(sprite, true) end
        marks = sprite
    end
    return marks
end

local function borrowItem(pickup, frame)
    local c, o = pickup.Color, pickup.SpriteOffset
    look.item = { ptr = EntityPtr(pickup), hash = GetPtrHash(pickup), start = frame,
        color = { c.R, c.G, c.B, c.A, c.RO, c.GO, c.BO }, offset = { o.X, o.Y } }
end

local function restoreItem()
    local item = look.item
    look.item = nil
    if not item then return end
    local pickup = live(item.ptr)
    if not pickup or GetPtrHash(pickup) ~= item.hash then return end
    local c = item.color
    pickup.Color = Color(c[1], c[2], c[3], c[4], c[5], c[6], c[7])
    pickup.SpriteOffset = Vector(item.offset[1], item.offset[2])
end

local function updateItem(frame)
    local item = look.item
    if not item then return end
    local pickup = live(item.ptr)
    if not pickup then look.item = nil; return end
    local c, t = item.color, frame - item.start
    if t < M.look.flash then
        local on = t % 2 == 0
        pickup.Color = Color(c[1], c[2] * 0.6, c[3] * 0.6, c[4], c[5] + (on and 0.6 or 0.25), c[6], c[7])
        pickup.SpriteOffset = Vector(item.offset[1] + (on and 2 or -2), item.offset[2])
    else
        local k = M.look.dim
        pickup.Color = Color(c[1] * k, c[2] * k * 0.85, c[3] * k * 0.85, c[4], c[5], c[6], c[7])
        pickup.SpriteOffset = Vector(item.offset[1], item.offset[2])
    end
end

-- An enemy leaps out of the item: it starts there, passes through nothing and
-- touches nobody until it lands.
local function startLeap(npc, from, to, frame)
    local o = npc.SpriteOffset
    look.leaps[GetPtrHash(npc)] = { ptr = EntityPtr(npc), from = from, to = to, start = frame,
        collision = npc.EntityCollisionClass, grid = npc.GridCollisionClass, offset = { o.X, o.Y } }
    npc.EntityCollisionClass = EntityCollisionClass and EntityCollisionClass.ENTCOLL_NONE or 0
    npc.GridCollisionClass = EntityGridCollisionClass and EntityGridCollisionClass.GRIDCOLL_NONE or 0
end

local function endLeap(hash, leap, npc)
    look.leaps[hash] = nil
    if not npc then return end
    npc.EntityCollisionClass = leap.collision
    npc.GridCollisionClass = leap.grid
    npc.SpriteOffset = Vector(leap.offset[1], leap.offset[2])
end

local function updateLeaps(frame)
    for hash, leap in pairs(look.leaps) do
        local npc = live(leap.ptr)
        local t = frame - leap.start
        if not npc or t >= M.look.leap then
            if npc then npc.Position = leap.to end
            endLeap(hash, leap, npc)
        else
            local k = t / M.look.leap
            npc.Position = leap.from + (leap.to - leap.from) * k
            npc.Velocity = Vector.Zero
            npc.SpriteOffset = Vector(leap.offset[1], leap.offset[2] - math.sin(math.pi * k) * M.look.arc)
        end
    end
end

local function updateLook(frame)
    updateLeaps(frame)
    updateItem(frame)
    local lock = look.lock
    if lock and not lock.landed and frame - lock.start >= M.look.lockDrop then
        lock.landed = true
        play(SOUNDS.lockDown)
    end
    if lock and lock.breakAt and not lock.broken and frame - lock.breakAt >= M.look.lockShake then
        lock.broken = true
        play(SOUNDS.unlock)
        restoreItem()
    end
end

-- Puts back everything the look borrowed.
local function dropLook()
    restoreItem()
    for hash, leap in pairs(look.leaps) do endLeap(hash, leap, live(leap.ptr)) end
    look = { item = nil, lock = nil, leaps = {} }
end

local function roomDesc(index)
    local level = Game():GetLevel()
    local ok, desc = pcall(level.GetRoomByIdx, level, index or level:GetCurrentRoomIndex())
    if ok then return desc end
    return nil
end

-- Takes the no-reward flag off the room again, if this mod put it on.
local function unflag()
    if not flagged then return end
    local desc = roomDesc(flagged.index)
    if desc then desc.Flags = desc.Flags & ~NO_REWARD_ROOM end
    flagged = nil
end

-- A rotating pedestal (user report 2026-12-03: an item plundered from one was
-- never handed over; "터치 당시에 있던 아이템 기준으로 멈춘채로 보여주고 깨면
-- 획득하게해줘"): the touch takes the queue off the pedestal (REPENTOGON's
-- RemoveCollectibleCycle) so it stays on the choice then on show, the fight is
-- for that item and the win hands it over. What another mod appends meanwhile
-- joins the held queue; a fight left unfinished (a new room, game exit,
-- unload) puts the queue back behind the choice before the room is saved.
local function cycleQueue(pickup)
    if not pickup or pickup.Variant ~= PickupVariant.PICKUP_COLLECTIBLE
        or type(pickup.GetCollectibleCycle) ~= "function" then
        return nil
    end
    local ok, cycle = pcall(pickup.GetCollectibleCycle, pickup)
    if not ok or type(cycle) ~= "table" then return nil end
    local queue = {}
    for i, item in ipairs(cycle) do queue[i] = item end
    return queue
end

-- Takes the queue off the pedestal; returns what it held, or nil.
local function holdCycle(pickup)
    local queue = cycleQueue(pickup)
    if not queue or #queue == 0 or type(pickup.RemoveCollectibleCycle) ~= "function" then return nil end
    local ok = pcall(pickup.RemoveCollectibleCycle, pickup)
    local after = cycleQueue(pickup)
    if ok and after and #after == 0 then return queue end
    ConchBlessing.printError("[Plunder] a rotating pedestal could not be held: " .. tostring(after and #after))
    return nil
end

-- Keeps the fight's pedestal still: anything appended goes into the held queue.
local function keepHeld()
    if not (fight and fight.cycle) then return end
    local more = holdCycle(live(fight.target))
    for _, item in ipairs(more or {}) do fight.cycle[#fight.cycle + 1] = item end
end

-- Puts the held queue back behind the choice of a fight left unfinished.
local function giveCycleBack()
    local held = fight and not fight.won and fight.cycle
    if not held then return end
    fight.cycle = nil
    local pickup = live(fight.target)
    pickup = pickup and pickup:ToPickup()
    if not pickup or pickup.SubType == 0 or type(pickup.AddCollectibleCycle) ~= "function" then return end
    for _, item in ipairs(held) do pcall(pickup.AddCollectibleCycle, pickup, item) end
end
M.giveCycleBack = giveCycleBack

function M.reset()
    giveCycleBack()
    dropLook()
    unflag()
    fight = nil
    guard, stopped, lingering = 0, {}, nil
    GreedAI.clear()
    Devils.clear()
end

local function shutDoors(room)
    room:SetClear(false)
    for slot = 0, (DoorSlot and DoorSlot.NUM_DOOR_SLOTS or 8) - 1 do
        local door = room:GetDoor(slot)
        if door then door:Close(true) end
    end
end

-- Where an enemy comes out: the room's middle, or across the middle from the
-- player when they stand near it, on free ground.
local function spawnSpot(room, player, index, count)
    local center = room:GetCenterPos()
    local spot = center
    local away = center - player.Position
    if away:Length() < M.data.spawnDistance then
        if away:Length() < 1 then away = Vector(0, -1) end
        spot = center + away:Resized(M.data.spawnDistance)
    end
    if count > 1 then
        local side = Vector(1, 0)
        if away:Length() > 1 then side = Vector(-away.Y, away.X):Resized(1) end
        spot = spot + side * (M.data.fallenGap * (index - (count + 1) / 2))
    end
    spot = room:GetClampedPosition(spot, 40)
    return Isaac.GetFreeNearPosition(spot, 40)
end

local function spawnEnemy(which, position, seed, health)
    local entity = Game():Spawn(which.type, which.variant, position, Vector.Zero, nil, 0, seed)
    local npc = entity and entity:ToNPC()
    if npc then
        npc:GetData()[DATA_KEY] = true
        npc:AddEntityFlags(NO_REWARD_NPC)
        npc.MaxHitPoints = health
        npc.HitPoints = health
    end
    return npc
end

-- The room pays no clear reward for the fight.
local function flagRoom()
    if flagged then return end
    local level = Game():GetLevel()
    local index = level:GetCurrentRoomIndex()
    local desc = roomDesc(index)
    if not desc or desc.Flags & NO_REWARD_ROOM ~= 0 then return end
    desc.Flags = desc.Flags | NO_REWARD_ROOM
    flagged = { index = index }
end

-- Satan's statue makes the cell under him solid (grid path 2000, measured
-- 2026-12-03: a lone statue blocked one cell, still blocked after he was
-- removed) and the engine never frees it: a Satan who leapt out of the item
-- left a row of invisible walls behind him (the user's "안보이는 석상"). The
-- cells blocked when the fight begins are noted, and every other cell that is
-- solid with no grid entity on it is freed again while he is a statue.
local function blockedCells(room)
    if type(room.GetGridSize) ~= "function" or type(room.GetGridPath) ~= "function" then return nil end
    local cells = {}
    for i = 0, room:GetGridSize() - 1 do
        if room:GetGridPath(i) >= 1000 then cells[i] = true end
    end
    return cells
end

local function freeStatueCells(room, before)
    if type(room.SetGridPath) ~= "function" then return end
    for i = 0, room:GetGridSize() - 1 do
        if not before[i] and room:GetGridPath(i) >= 2000 and room:GetGridEntity(i) == nil then
            room:SetGridPath(i, 0)
        end
    end
end

local function start(pickup, player, plan)
    local room = Game():GetRoom()
    local blocked = plan.kind == "satan" and blockedCells(room) or nil
    local frame = Game():GetFrameCount()
    local seed = math.max(1, pickup.InitSeed or 1)
    local health = M.healthFor(plan.times, M.dpsOf(player))
    local from = pickup.Position
    local enemies, spawned = {}, {}
    local which = M.data[plan.kind]
    local count = plan.kind == "fallen" and plan.count or 1
    if plan.kind == "greed" then player:AddCoins(-player:GetNumCoins()) end
    for i = 1, count do
        -- Satan leaps out of the item straight to his place, the top middle (user
        -- requests 2026-12-03: "소환되자마자 맨위 중앙으로", then flying, not a
        -- teleport)
        local spot = plan.kind == "satan" and Devils.home() or spawnSpot(room, player, i, count)
        local npc = spawnEnemy(which, from, seed + i - 1, health)
        if npc and plan.kind == "satan" then
            -- the statue wakes at once; his health is set when he stands up
            npc.StateFrame = M.data.satanWake
            npc:GetData()[DATA_KEY .. "Health"] = health
            -- and he stays where he lands (user request 2026-12-02)
            npc:GetData()[DATA_KEY .. "Spot"] = { spot.X, spot.Y }
        end
        if npc then
            enemies[#enemies + 1] = EntityPtr(npc)
            spawned[#spawned + 1] = { npc = npc, spot = spot }
        end
    end
    if #enemies == 0 then
        ConchBlessing.printError("[Plunder] no enemy could be spawned")
        return false
    end
    -- a rotating pedestal stays on the choice touched
    local cycle = holdCycle(pickup)
    dropLook()
    for _, s in ipairs(spawned) do startLeap(s.npc, from, s.spot, frame) end
    borrowItem(pickup, frame)
    look.lock = { pos = from, start = frame }
    local smoke = Isaac.Spawn(EntityType.ENTITY_EFFECT, EffectVariant and EffectVariant.POOF01 or 15, 0, from,
        Vector.Zero, nil)
    if smoke then smoke.Color = Color(1, 0.3, 0.3, 1, 0.4, 0, 0) end
    play(SOUNDS.summon)
    flagRoom()
    shutDoors(room)
    guard = M.data.guard
    fight = { blocked = blocked, statueUntil = frame + M.data.statueScan, begun = frame,
        target = EntityPtr(pickup), hash = GetPtrHash(pickup), owner = EntityPtr(player),
        ownerHash = GetPtrHash(player), kind = plan.kind, enemies = enemies, won = false, handOver = 0,
        cycle = cycle }
    ConchBlessing.printDebug("[Plunder] %s fight for %d.%d (price %d, health %.1f each)", plan.kind, pickup.Variant,
        pickup.SubType, pickup.Price, health)
    return true
end

local function enemiesLeft()
    for _, ptr in ipairs(fight.enemies) do
        local npc = live(ptr)
        if npc and not Devils.dying(npc) then return true end
    end
    return false
end

-- The pickup goes to its owner: free, and touched for them where it stands
-- (REPENTOGON's ForceCollide) until the engine has taken it; without that
-- call it stays free where it is.
local function handOver()
    local pickup = live(fight.target)
    pickup = pickup and pickup:ToPickup()
    local owner = live(fight.owner)
    owner = owner and owner:ToPlayer()
    local taken = not pickup or (pickup.Variant == PickupVariant.PICKUP_COLLECTIBLE and pickup.SubType == 0)
    if taken or not owner or fight.handOver >= M.data.handOver then
        fight = nil
        return
    end
    fight.handOver = fight.handOver + 1
    pickup.AutoUpdatePrice = false
    pickup.Price = FREE
    if type(owner.ForceCollide) == "function" then
        pcall(owner.ForceCollide, owner, pickup, false)
    else
        fight = nil
    end
end

-- Whether an entity is one of a fight's own enemies. Without REPENTOGON the
-- spawner MC_PRE_ENTITY_SPAWN hands over has no GetData: the same entity taken
-- from the room answers for it.
local function isFightEnemy(entity)
    if not entity then return false end
    if entity.GetData == nil then
        local hash = GetPtrHash(entity)
        for _, other in ipairs(Isaac.FindByType(entity.Type, entity.Variant)) do
            if GetPtrHash(other) == hash then entity = other break end
        end
    end
    local ok, data = pcall(entity.GetData, entity)
    return ok and type(data) == "table" and (data[DATA_KEY] == true or data[DATA_KEY .. "Minion"] == true)
end
M.isFightEnemy = isFightEnemy

-- Only the fight's own Greed gets the patterns; the bomb coins his coin rain
-- drops are the fight's too (their drops stopped, no reward).
GreedAI.bind({
    isOurs = function(npc)
        local data = npc:GetData()
        return data[DATA_KEY] == true and fight ~= nil
    end,
    mark = function(entity)
        entity:GetData()[DATA_KEY .. "Minion"] = true
        local npc = entity:ToNPC()
        if npc then npc:AddEntityFlags(NO_REWARD_NPC) end
    end,
})
-- The Fallen and Satan a fight brings fight with Brimstone (plunder_devils.lua):
-- the Fallen from the update after he lands, Satan once he stands up.
Devils.bind({
    isOurs = function(npc)
        return fight ~= nil and npc:GetData()[DATA_KEY] == true
    end,
    fallens = function()
        local list = {}
        if not fight then return list end
        for _, ptr in ipairs(fight.enemies) do
            local npc = live(ptr)
            if npc and npc.Type == M.data.fallen.type and not Devils.dying(npc) then list[#list + 1] = npc:ToNPC() or npc end
        end
        return list
    end,
})
if ModCallbacks and ModCallbacks.MC_PRE_NPC_UPDATE then
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_NPC_UPDATE, GreedAI.onPreNpcUpdate,
        EntityType.ENTITY_GREED or 50)
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_NPC_UPDATE, Devils.onPreNpcUpdate,
        EntityType.ENTITY_FALLEN or 81)
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_NPC_UPDATE, Devils.onPreNpcUpdate,
        EntityType.ENTITY_SATAN or 84)
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_NPC_UPDATE, function(_, npc) return M.noSplit(_, npc) end,
        EntityType.ENTITY_FALLEN or 81)
end
-- the engine's own laser sound for the guards' beams (REPENTOGON; without it
-- that sound stays)
-- A fight's appearance sounds once (user report 2026-12-03, "등장음도
-- 두번"): the engine's summoning sound (265) gives way to this mod's poof while
-- the enemies appear, and Satan's blast (239), which his statue and his
-- standing up each played, is heard once a fight. The Fallen and Greed appear
-- on the fight's first updates; Satan until he stands up (his statue woke, with
-- 265 at twice the volume, on the 7th update, measured 2026-12-25).
local function appearing()
    if fight.kind == "satan" then
        local satan = live(fight.enemies[1])
        return satan ~= nil and not Devils.standing(satan)
    end
    return Game():GetFrameCount() - (fight.begun or 0) <= 3
end

function M.onPreSfx(_, id)
    if not fight then return nil end
    if id == 265 and appearing() then return false end
    if id == 239 and fight.kind == "satan" then
        if fight.blasted then return false end
        fight.blasted = true
    end
    return nil
end

if ModCallbacks and ModCallbacks.MC_PRE_SFX_PLAY then
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_SFX_PLAY, function(_, id, ...)
        local muted = Devils.onPreSfx(_, id, ...)
        if muted ~= nil then return muted end
        return M.onPreSfx(_, id)
    end)
end
if ModCallbacks and ModCallbacks.MC_NPC_UPDATE then
    ConchBlessing:AddCallback(ModCallbacks.MC_NPC_UPDATE, function(_, npc) M.noSplit(_, npc) end,
        EntityType.ENTITY_FALLEN or 81)
end

-- The fight's Greed is never hurt by his own coin rain: one bomb coin's blast
-- took 40 off a Greed under it (measured 2026-12-03, source 293.2 with the
-- explosion flag), so his rain cut his own fight short (user request
-- 2026-12-03, "막아주고"). The player is still hurt by it; it is turned away
-- first of all, so nothing counts it as a hit on him.
local function isFightMinion(entity)
    if not entity then return false end
    local ok, data = pcall(entity.GetData, entity)
    return ok and type(data) == "table" and data[DATA_KEY .. "Minion"] == true
end

function M.onGreedDamage(_, entity, _, _, source)
    if not isFightEnemy(entity) then return nil end
    local hit = source and source.Entity
    if hit and (isFightMinion(hit) or isFightMinion(hit.SpawnerEntity)) then return false end
    return nil
end

if ModCallbacks and ModCallbacks.MC_ENTITY_TAKE_DMG then
    local early = CallbackPriority and CallbackPriority.EARLY or -100
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_ENTITY_TAKE_DMG, early, M.onGreedDamage,
        EntityType.ENTITY_GREED or 50)
end

-- ------------------------------------------------------------------ callbacks

function M.onPickupCollision(_, pickup, collider)
    if fight then
        if fight.hash ~= GetPtrHash(pickup) then return nil end
        local player = collider and collider:ToPlayer()
        if fight.won and player and GetPtrHash(player) == fight.ownerHash then return nil end
        return true -- the plundered pickup waits for the fight
    end
    local player = collider and collider:ToPlayer()
    if not holds(player) then return nil end
    local upgrade = ConchBlessing.upgrade
    if upgrade and type(upgrade.isAnimatingPickup) == "function" and upgrade.isAnimatingPickup(pickup) then return nil end
    local plan = M.planForPickup(pickup, player)
    if not plan then return nil end
    if M.freeRoll(pickup.InitSeed) < M.data.freeChance then
        -- the hidden one in ten: taken at once, nothing paid, no fight; the
        -- engine hands it over on this touch
        pickup.AutoUpdatePrice = false
        pickup.Price = FREE
        evidence.free = evidence.free + 1
        ConchBlessing.printDebug("[Plunder] taken for free")
        return nil
    end
    if start(pickup, player, plan) then return true end
    return nil
end

function M.onUpdate()
    local frame = Game():GetFrameCount()
    updateLook(frame)
    GreedAI.update(frame)
    Devils.update(frame)
    if lingering then
        local any = false
        for _, ptr in ipairs(lingering) do
            if live(ptr) then any = true; break end
        end
        if any then guard = math.max(guard, M.data.guard) else lingering = nil end
    end
    if guard > 0 and not fight then guard = guard - 1 end
    if flagged and not fight and Game():GetRoom():IsClear() then unflag() end
    if not fight then return end
    keepHeld()
    if fight.kind == "satan" then
        if fight.blocked and frame <= fight.statueUntil then freeStatueCells(Game():GetRoom(), fight.blocked) end
        -- He appears at 600, turns into the statue's 0 on his first update and
        -- gets 600 again when he stands up (measured 2026-12-02): his health is
        -- set once the statue has been seen. The engine also gives him, on that
        -- first update, a place he is held at for good (TargetPosition: 80
        -- below where he appeared, the item), so after leaping out he jumped
        -- back beside the item; he is held where he landed until he stands up,
        -- and then plunder_devils.lua walks him (his AI is skipped from then on).
        for _, ptr in ipairs(fight.enemies) do
            local npc = live(ptr)
            local data = npc and npc:GetData()
            local spot = data and data[DATA_KEY .. "Spot"]
            if spot then npc.TargetPosition = Vector(spot[1], spot[2]) end
            local want = data and data[DATA_KEY .. "Health"]
            if want then
                if npc.MaxHitPoints <= 0 then
                    data[DATA_KEY .. "Statue"] = true
                elseif data[DATA_KEY .. "Statue"] then
                    npc.MaxHitPoints = want
                    npc.HitPoints = want
                    data[DATA_KEY .. "Health"] = nil
                end
            end
        end
    end
    if not fight.won then
        if enemiesLeft() then return end
        fight.won = true
        fight.wonAt = frame
        guard = M.data.guard
        lingering = fight.enemies
        if look.lock then look.lock.breakAt = frame end
        GreedAI.clear()
        Devils.clear()
        ConchBlessing.printDebug("[Plunder] won")
    end
    -- the lock breaks before the item goes
    if look.lock and not look.lock.broken then return end
    handOver()
end

function M.onRender()
    Devils.onRender()
    local lock = look.lock
    if not lock then return end
    local sprite = marksSprite()
    if not sprite then return end
    local frame = Game():GetFrameCount()
    sprite.Rotation = 0
    local t = frame - lock.start
    local at = lock.pos + Vector(0, M.look.lockAt)
    if not lock.breakAt or frame - lock.breakAt < M.look.lockShake then
        local dy = t < M.look.lockDrop and -(M.look.lockDrop - t) * 7 or 0
        local dx = lock.breakAt and ((frame - lock.breakAt) % 2 == 0 and 1.5 or -1.5) or 0
        sprite.Color = Color(1, 1, 1, 1)
        sprite:SetFrame("Lock", 0)
        sprite:Render(Isaac.WorldToScreen(at + Vector(dx, dy)))
        return
    end
    local age = frame - lock.breakAt - M.look.lockShake
    if age >= M.look.lockBreak then
        look.lock = nil
        return
    end
    sprite.Color = Color(1, 1, 1, 1 - age / M.look.lockBreak)
    sprite:SetFrame("LockLeft", 0)
    sprite:Render(Isaac.WorldToScreen(at + Vector(-age * 1.2, age * age * 0.12)))
    sprite:SetFrame("LockRight", 0)
    sprite:Render(Isaac.WorldToScreen(at + Vector(age * 1.2, age * age * 0.14)))
end

-- A fight left for another room gives a rotating pedestal its queue back
-- before the engine saves the room (REPENTOGON; without it there is no queue
-- to hold either).
if ModCallbacks and ModCallbacks.MC_PRE_CHANGE_ROOM then
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_CHANGE_ROOM, function() giveCycleBack() end)
end

-- What the look borrowed goes back if this mod unloads mid-fight.
if ModCallbacks and ModCallbacks.MC_PRE_MOD_UNLOAD then
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_MOD_UNLOAD, function(_, mod)
        if mod ~= ConchBlessing and mod ~= ConchBlessing.originalMod then return end
        -- On quit the engine is freed before the mods: Game() is nil by then, and a sound call crashes.
        if Game() then Devils.stopBrimstoneSounds() end
        giveCycleBack()
        dropLook()
    end)
end

-- A pickup or a monster one of the fight's enemies spawns (Greed's coins,
-- Satan's Fallen, leeches and legs, the Fallen's split halves) never appears:
-- it is made as what it is and removed as it starts (MC_POST_PICKUP_INIT /
-- MC_POST_NPC_INIT, by its seed). It used to be swapped for an empty effect
-- (1000.0) in the spawn callback, which crashed the game when the Fallen split
-- (2026-12-03: "config for entity 1000.0 is missing", then a native crash: the
-- engine goes on using what it spawned as a monster). Their shots, lasers and
-- effects are left alone, and nothing is looked at outside a fight and the
-- updates after it.
local function stoppedKind(entityType)
    return entityType == EntityType.ENTITY_PICKUP or (entityType >= 10 and entityType < 1000)
end

-- Greed's own shots (three normal ones in his attack, state 8, measured
-- 2026-12-02) come out as coins (user request the same day).
local function coinShot(entityType, variant, subType, spawner, seed)
    if entityType ~= (EntityType.ENTITY_PROJECTILE or 9) or variant ~= 0 then return nil end
    if spawner.Type ~= M.data.greed.type then return nil end
    evidence.shots = evidence.shots + 1
    return { entityType, ProjectileVariant and ProjectileVariant.PROJECTILE_COIN or 7, subType, seed }
end

function M.onEntitySpawn(_, entityType, variant, subType, _, _, spawner, seed)
    if guard <= 0 or not isFightEnemy(spawner) then return nil end
    if not stoppedKind(entityType) then return coinShot(entityType, variant, subType, spawner, seed) end
    stopped[seed] = true
    return nil
end

local function removeStopped(entity)
    if not next(stopped) or not stopped[entity.InitSeed] then return end
    stopped[entity.InitSeed] = nil
    entity:Remove()
end

function M.onPickupInit(_, pickup) removeStopped(pickup) end
function M.onNpcInit(_, npc) removeStopped(npc) end

-- The Fallen a fight brings never splits (user request 2026-12-03: splitting
-- crashed, "분열 아예 없앴으면"): the moment the engine puts him in his split
-- state (13, measured 2026-12-03: Split, then two smaller Fallen), he is put
-- back to walking, before and after his AI runs.
local SPLIT = NpcState and NpcState.STATE_SUMMON or 13
local WALK = NpcState and NpcState.STATE_MOVE or 4
function M.noSplit(_, npc)
    if npc.State ~= SPLIT or not isFightEnemy(npc) then return nil end
    npc.State = WALK
    npc.StateFrame = 0
    npc:GetSprite():Play("Walk", true)
    evidence.splits = evidence.splits + 1
    return nil
end

-- ------------------------------------------------------------------ EID

-- The line a pickup's description gets when its reader holds Plunder and
-- touching it would start a fight.
-- An enemy's health as the description shows it: whole numbers plainly,
-- anything else to one decimal.
function M.formatHealth(value)
    local text = string.format("%.1f", tonumber(value) or 0)
    return (text:gsub("%.0$", ""))
end

-- The line a pickup's description gets: the enemy, its health for this
-- player's damage now (user request 2026-12-02) and that health as a multiple
-- of the damage.
function M.eidLine(pickup, player)
    if not holds(player) then return nil end
    local plan = M.planForPickup(pickup, player)
    if not plan then return nil end
    local Locale = ConchBlessing.Locale
    if not Locale then return nil end
    local health = M.formatHealth(M.healthFor(plan.times, M.dpsOf(player)))
    -- the DPS as a number alone (user request 2026-12-03, "내 DPS(수치)")
    local dps = M.formatHealth(M.dpsOf(player))
    if plan.kind == "greed" then
        return Locale.text("ui.plunder.greed", health, dps, tostring(plan.quality), tostring(plan.short))
    end
    if plan.kind == "satan" then return Locale.text("ui.plunder.satan", health, dps, tostring(plan.times)) end
    return Locale.text("ui.plunder.fallen", tostring(plan.count), health, dps, tostring(plan.times))
end

local function reader(entity)
    if type(EID.ClosestPlayerTo) == "function" then
        local ok, player = pcall(EID.ClosestPlayerTo, EID, entity)
        if ok and player then return player end
    end
    return Isaac.GetPlayer(0)
end

function M.describe(descObj)
    local pickup = descObj.Entity and descObj.Entity:ToPickup()
    if pickup then
        local ok, line = pcall(M.eidLine, pickup, reader(pickup))
        if ok and type(line) == "string" then descObj.Description = (descObj.Description or "") .. "#" .. line end
    end
    return descObj
end

local function anyHolder()
    for index = 0, Game():GetNumPlayers() - 1 do
        if holds(Isaac.GetPlayer(index)) then return true end
    end
    return false
end

if type(EID) == "table" and type(EID.addDescriptionModifier) == "function" and ITEM_ID > 0 then
    EID:addDescriptionModifier("ConchBlessing_PlunderFight", function(descObj)
        local entity = descObj.Entity
        local pickup = entity and entity.ToPickup and entity:ToPickup()
        return pickup ~= nil and pickup.Price ~= 0 and pickup.Price ~= FREE and anyHolder()
    end, M.describe)
end

M._test = {
    fight = function() return fight end,
    look = function() return look end,
    marks = function() return marksSprite() end,
    flagged = function() return flagged end,
    guard = function() return guard end,
    stopped = function() return stopped end,
    noSplit = M.noSplit,
    lingering = function() return lingering end,
    start = start,
    handOver = handOver,
    evidence = evidence,
}

return M
