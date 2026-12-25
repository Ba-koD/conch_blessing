local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- 약탈 (Plunder)'s Fallen and Satan: Brimstone patterns for the guards of a
-- heart deal taken by force (user design 2026-12-03: "폴른이랑 사탄은 혈사 위주
-- 패턴으로", then the list the user approved the same day). Only the Fallen
-- and Satan a Plunder fight brings are touched; every other one is the
-- engine's.
--
-- Measured 2026-12-03: the Fallen walks (state 4), fans normal shots (8,
-- Attack1), charges (9, ChargeStart then Charge), fires a cross of four thick
-- Brimstone beams (10, Attack2; the engine seldom picks it) and splits in two at
-- half health (13, Split); Satan stands up from his statue (3, Change), walks
-- in place (4), shoots (8, Attack01; 11, Attack03) and fires one thick
-- Brimstone beam (9 with Attack02, on its frame 21). While MC_PRE_NPC_UPDATE
-- returns true an NPC's own AI is skipped; its animation still steps and its
-- Velocity still moves it. So the Fallen is run here from the first update
-- after he lands (he never splits: user request the same day, the split
-- crashed the game), and Satan from the moment he stands up.
--
-- Every pattern is told before it hurts: a thin line drawn on the screen (no
-- entity, it hurts nobody) shows each beam's way, it flashes and the charge-up
-- sounds a moment before the beam fires; after a pattern the guard rests.
--
-- The Fallen (one or two):
--   fan          three beams fanned at the player: the lines follow him, then
--                stop and flash, then fire
--   cross        four beams in a cross (+); two Fallen fire + and x together
--   charge       a charge at the player, then a cross where he stops
--   dash         the line of a dash follows the player and flashes; he dashes
--                along it and the way he went bursts a moment later
--   rage only    double aim (aim, fire, aim again, fire), dive (he rises out
--                of sight, a mark follows the player, he lands on it and fires
--                a cross), cross combo (+, x, + on a beat), pincer (two Fallen
--                at the two top corners aim at the player, the lines following
--                him until they flash, and fire an X crossing where he stood)
-- In a rage every cross (+ or x, the charge's, the dive's and the cross
-- combo's) turns with the player while it is told, one arm on him.
-- With two Fallen nobody is caught twice at once: a pattern they share is
-- either fired together where a way out is left (cross: + and x; pincer) or
-- by one and then the other, the second starting after the first has fired.
--
-- Satan:
--   rain         marked columns, then beams from the top wall down them, odd
--                columns then even ones
--   scissors     along each arm a still beam above and below the arms' line
--                (the lane to hide in), and beyond them a beam above and one
--                below that close towards the still ones, stopping one Isaac
--                short, open out past straight up and down, and come back
--   slam         horizontal beams with a gap each sweep down the room one
--                after another; in a rage they come down from the top and up
--                from the bottom in turn, with walls down the room crossing
--                from the left and the right in between
--   (the closing box was dropped at the user's request of 2026-12-03:
--                "사각형 또 없애 판정 ㅈ같아")
--   spin         six beams aimed at the player twitch quickly one way and
--                the other, a few times, never more than `swing` from where
--                they were aimed, so the middle between two lines stays safe
--   rage         the slam's walls also come from the left and the right (the
--                cage, a grid of beams, was dropped at the user's request of
--                2026-12-03: "격자 피격범위 ... 걍 격자 없애")
--   combos       slam then scissors
-- Between patterns he closes in on the player; during one he stands still. In
-- a rage he glows red, every pattern is faster and the rest shorter.
-- (The beams that turned round, the Fallen's sweep and Satan's gate, were
-- removed at the user's request of 2026-12-03.)

local Sound = require("scripts.lib.sound_volume")

local D = {}

local FALLEN = EntityType and EntityType.ENTITY_FALLEN or 81
local SATAN = EntityType and EntityType.ENTITY_SATAN or 84
local WALK = NpcState and NpcState.STATE_MOVE or 4
local THICK = LaserVariant and LaserVariant.THICK_RED or 1
local NO_COLLISION = EntityCollisionClass and EntityCollisionClass.ENTCOLL_NONE or 0
local ALL_COLLISION = EntityCollisionClass and EntityCollisionClass.ENTCOLL_ALL or 4
local TARGET = EffectVariant and EffectVariant.TARGET or 30
local SE = SoundEffect or {}

D.data = {
    fallen = {
        patterns = { "fan", "cross", "charge", "dash" },
        rageOnly = { "double_aim", "dive", "cross_combo" },
        duoRageOnly = { "pincer" },
        joint = { cross = true, pincer = true },   -- two Fallen fire these together
        rest = 75, rageRest = 60,
        hover = 150, speed = 3,                     -- he keeps about this far from the player
        start = 12,                                 -- updates after he appears before he acts
        -- in a rage every cross turns with the player while it is told, at most
        -- this many degrees an update (user request 2026-12-03, below)
        aimTurn = 6,
        fan = { aim = 36, lock = 12, spread = 25, beams = 3, turn = 4, beam = 14,
            rage = { aim = 24, lock = 9, beams = 5, spread = 22 } },
        cross = { tell = 30, lock = 10, beam = 14, rage = { tell = 22, lock = 8 } },
        -- a raging cross is aimed at the player, so it flashes long enough to
        -- step 26 off its arm at 4 px an update (8 or more; it was 6)
        charge = { windup = 14, speed = 13, longest = 28, tell = 12, lock = 6, beam = 14,
            rage = { speed = 15, tell = 9, lock = 9 } },
        dash = { aim = 30, turn = 4, lock = 12, speed = 14, longest = 30, trail = 14, beam = 16, dashes = 1,
            rage = { aim = 22, lock = 9, speed = 16, dashes = 2 } },
        double_aim = { aim = 24, lock = 8, again = 18, beam = 12 },
        -- his cross turns with the player while he falls and stops `aimLock`
        -- updates before he lands
        dive = { rise = 16, follow = 36, lock = 18, beam = 14, height = 200, aimLock = 10 },
        cross_combo = { first = 16, next = 12, lock = 9, beam = 10 },
        -- the two lines follow the player (at most `turn` degrees an update)
        -- until they flash, so the X crosses where he stood (user request
        -- 2026-12-03: "내 위치로 혈사 ... X 고정위치가 아니라")
        pincer = { move = 20, tell = 30, lock = 10, beam = 20, turn = 3 },
        partnerGap = 12,                            -- the second Fallen starts this long after the first is done
    },
    satan = {
        patterns = { "rain", "scissors", "slam", "spin" },
        rageOnly = {},
        combos = { slam_scissors = { "slam", "scissors" } },
        comboOrder = { "slam_scissors" },
        -- none: the next pattern starts the update after one ends, once he has
        -- landed (user request 2026-12-03, "패턴 딜레이 0으로 ... 사탄만"; 80 and
        -- 60, then 50 and 35, then 10 and 6 after "딜레이 그냥 없애는 수준으로")
        rest = 0, rageRest = 0, link = 12,
        -- he stands at the top middle of the room, `top` below its top edge: he
        -- teleports there as he is summoned and after a pattern, and only for the
        -- scissors, his eight beams, he teleports to the middle of the room and
        -- waits `arrive` updates before telling them (user requests 2026-12-03:
        -- "사탄위치 중앙 위쪽에 고정", "8갈래 혈사 패턴에만 맵 정중앙으로", then
        -- "소환되자마자 맨위 중앙으로 텔포하고 8갈래할 때는 중앙으로 텔포")
        -- with a real door in the top wall near the middle he stands `door` in
        -- front of it ("실제 문이 있다면 문 바로 앞까지", the same day)
        home = { top = 60, door = 40 },
        -- he flies there, quickly and in an arc, passing through nothing (user
        -- request 2026-12-03: "텔포하는건 별로다 빠르게 날아가는걸로"); at 18 px an
        -- update and at least 6 updates his way down to the middle still read
        -- as a teleport ("텔포하지말고 이동으로 ... 좀 빠르게할뿐이지", the same day)
        fly = { speed = 6, arc = 30, least = 14, most = 30 },
        megaBlast = {
            start = "Conch Plunder Mega Blast Start",
            loop = "Conch Plunder Mega Blast Loop",
            finish = "Conch Plunder Mega Blast End",
            -- the sustain plays at full volume from the first beam on, under the
            -- start: faded in from a fifth it was lost under the start and the
            -- room (user report 2026-12-03, "아예 안 들림")
            volume = 0.8,
            loopIntro = 1, loopHold = 9, loopFade = 46,
        },
        arm = { x = 55, y = -15 },                  -- his hands, from his position
        -- calm it is told longer and the waves come further apart; in a rage it
        -- goes at the pace it first had (user request 2026-12-03: "지금 기본
        -- 상태에서 딜레이를 폭주로 하고 기본상태는 좀 더 느리게")
        rain = { columns = 8, tell = 40, lock = 12, again = 32, againLock = 10, beam = 14,
            rage = { tell = 30, lock = 10, again = 20, againLock = 8, waves = 3 }, waves = 2 },
        -- along each arm, numbered from the top, beams 2 and 3 stay `still`
        -- degrees above and below the arms' line (the lane to hide in), and 1
        -- and 4 start at `open`, close towards 2 and 3 until `gap` degrees
        -- short (one Isaac of room), open out to `wide`, past straight up and
        -- straight down, and come back to `open` (the user's corrections of
        -- 2026-12-03: "1번 레이저가 2번까지 가고 4번 레이저가 3번까지 가고 다시
        -- 벌리라고", "1,2번 사이랑 3,4번 사이 공간 사람 한명 들어가게는 남겨 2,3번
        -- 사이 공간도 좀 더 좁혀도될듯", "위가 너무 휑해서 ... 위까지 어느정도
        -- 올라가게", "150도 너무과한듯", "시작 각도는 최대각도가아니라 우리 원래
        -- 각도 ... 좁혔다가 늘었다가", "100도까지로": 60 -> 28 -> 100 -> 60 for both). A thick
        -- beam hurts 16 to each side and Isaac is 10 across each way (measured
        -- that day), so 150 from his arm 1 and 2 leave 36 free and 200 from it
        -- the lane leaves 73 (user requests the same day: "중앙 간격 더 넓히고 ...
        -- 좁히는거 덜 좁히게", 8 and 20 before, then the lane "15도로"). They turn `rate` degrees an update,
        -- all at the same speed, and do it all twice in a rage
        -- after the scissors a + cross from where he stands keeps the room above
        -- and below him in check (user request 2026-12-03, "손가락 혈사 끝나면 십자
        -- 혈사 해서 위아래 때리던거 견제"): `crossTell` told, `crossLock` flashing
        scissors = { arrive = 4, crossTell = 20, crossLock = 8, crossBeam = 14, tell = 30, lock = 10, still = 15, open = 60,
            -- quicker so standing in the lane leaves less time to hit him (user
            -- report 2026-12-03, "8갈래 혈사 딜타임이 너무 많이"): 1 and 1.3 degrees
            -- an update with holds of 10 and 8 before
            wide = 100, gap = 26, rate = 1.6,
            hold = 4,
            -- once in a rage too, but quicker (user request 2026-12-03, "분노때도
            -- 한번만 하고 그대신 빠르기를 빠르게"; it went twice at 2)
            cycles = 1, rage = { rate = 2.4, hold = 3, cycles = 1 } },
        -- several walls come down one after another, each with its own gap (user
        -- request 2026-12-03, "여러개 내려오게 ... 안전공간 비워두고"); the next is
        -- told while the last moves, and its gap is never more than `shift`
        -- from the last one's, so it can be reached in time. In a rage they
        -- come down from the top and up from the bottom in turn (user request
        -- the same day, "위에거 피하고 아래거 피하고 위에거 피하고 아래거 피하고"), six
        -- walls, top and bottom three times each, `again` + `lock` = 30 updates
        -- apart (user request the same day: "총 3번씩 6번 ... 좀 더 텀 짧게"): in the
        -- middle of the room that leaves 30 updates between one wall and the
        -- next to move at most 100
        -- In a rage `vertical` walls, from the left and the right in turn, also
        -- cross the room, each fired halfway between two of the others (user
        -- request 2026-12-03: "세로벽은 ... 가로벽이랑 혼합해서 ... 분노에서만"). A wall
        -- across asks only where the player is left to right and one down only
        -- how high, so with both passing at once the cell where both gaps meet is
        -- safe; the first vertical gap is within `vfirst` of the player's height
        -- and every next one within `vshift` of the last
        -- Every gap was checked against Isaac walking 4 px an update, the
        -- user's measure with a player's reaction time (2026-12-03; he walks
        -- 8.7 at full speed, measured that day): from any place a pattern may
        -- find him he can reach each gap in time (tests/ and the offline check
        -- in the plunder bench notes). So the first wall's gap is within
        -- `first` of the player, every next one across within `shift` of the
        -- last, and the walls down the room are slower (`vspeed`) with wider
        -- gaps; a random first gap or a shift of 150 left him no way out
        slam = { tell = 30, lock = 10, again = 18, gap = 100, speed = 4, walls = 3, shift = 80, first = 100,
            rage = { gap = 90, speed = 5, walls = 6, again = 20, shift = 70, alternate = true,
                vertical = 3, vgap = 110, vfirst = 60, vshift = 50, vspeed = 4 } },
        -- quicker than it was and irregular, one way and the other several
        -- times (user request 2026-12-03: "6갈래 더 빠르게 ... 좀 더 불규칙하게 ...
        -- 여러번 왔다갔다해도돼 방향"; it turned 0.6 and 0.7 degrees an update, 90
        -- one way and back), in wide turns a player can react to ("사람이
        -- 반응할정도로", "너무 좁은각도를 움직이는거같은데": twitches of at most 15
        -- at 2.5-3.5 an update were too narrow and too quick): after `pause`,
        -- each of `moves` turns goes `least` or more, at `rate` degrees an
        -- update, to a new angle at most `swing` from where they were aimed, and
        -- they stop `holdMin`-`holdMax` updates before the next, which turns
        -- back. Only in a rage, with chance `fake`, the next goes on the same
        -- way after the stop instead, `fakeLeast` or more while `swing` leaves
        -- room, a little slower for it (user requests 2026-12-03: "멈춘 다음에
        -- 그방향 그대로 진행할수도있어 ... 속도는 아주살짝 늦추면될듯", "같은방향
        -- 페이크는 분노에만넣자"; the rage rate was 1.6, and calm ones turned on
        -- the same way 30% of the time). Going round with them, a player
        -- within 190 of him keeps up walking 4 px an update (150 in a rage)
        spin = { beams = 6, aim = 36, turn = 3, lock = 12, pause = 14, swing = 50, least = 25, rate = 1.2, moves = 4,
            holdMin = 10, holdMax = 16, fake = 0,
            rage = { aim = 26, lock = 12, pause = 12, rate = 1.5, moves = 6, holdMin = 8, holdMax = 12,
                fake = 0.4, fakeLeast = 12 } },
    },
    rageAt = 0.5,
    tellColor = { 1, 0.1, 0.1 },
    tellWidth = 2, lockWidth = 4,
    sounds = {
        charge = { SE.SOUND_DOGMA_BRIMSTONE_CHARGE or 547, 0.6 },  -- a Fallen's beam is about to fire
        fire = { 304, 0.5 },                                        -- the Fallen's fire rush
        satanCharge = { SE.SOUND_SATAN_CHARGE_UP or 240, 0.7 },
        slam = { SE.SOUND_SATAN_STOMP or 246, 0.8 },
        rise = { SE.SOUND_SATAN_RISE_UP or 243, 0.6 },
        rage = { SE.SOUND_SATAN_GROW or 241, 0.9 },
        link = { SE.SOUND_SATAN_SPIT or 245, 0.6 },
    },
}

D.evidence = { beams = 0, tells = 0, sounds = 0, rage = 0, links = 0, byPattern = {}, started = {} }

local bound = { isOurs = function() return false end, fallens = function() return {} end }
local runs = {}     -- GetPtrHash(npc) -> his state
local tells = {}    -- lines drawn on the screen: { from, angle, born, lock, untilFrame, owner }
local beams = {}    -- beams a pattern still steers: { ptr, born, angleAt, posAt, untilAge }
local marks = {}    -- target marks: EntityPtr
local owned = {}    -- GetPtrHash(guard) -> the beams and marks he made: EntityPtr
local blastIds, blastVolume, blastLoopVolume, blastStartedAt
local soundFrame = {}
-- A thick beam the engine spawns plays its own laser sound at full volume on
-- the next update (measured 2026-12-03: one from Satan played 211, his hand
-- laser, at 1.0), once per beam, so eight beams at once were loud whatever the
-- pattern's own sound was. Older REPENTOGON builds use this filter on the
-- spawn update and the next when a laser cannot set its own init sound.
local LASER_SOUNDS = { [5] = true, [6] = true, [7] = true, [211] = true }
local muteUntil, letThrough = -1, false
local current       -- the pattern whose beams are being fired, for the counts above
local pixel         -- the 1-pixel sprite the lines are drawn with

function D.bind(opts) bound = opts end

-- ------------------------------------------------------------------ helpers
local function cfg(kind) return kind == SATAN and D.data.satan or D.data.fallen end

local function param(kind, name, key, rage)
    local p = cfg(kind)[name]
    if rage and p.rage and p.rage[key] ~= nil then return p.rage[key] end
    return p[key]
end

local function play(key)
    local s = D.data.sounds[key]
    if not s then return end
    local frame = Game():GetFrameCount()
    if soundFrame[key] == frame then return end
    soundFrame[key] = frame
    D.evidence.sounds = D.evidence.sounds + 1
    letThrough = true
    SFXManager():Play(s[1], Sound.volume(s[2]), 0, false, 1)
    letThrough = false
end

-- REPENTOGON's MC_PRE_SFX_PLAY: a laser sound right after a beam of ours
-- fired is the engine's own and is cancelled.
function D.onPreSfx(_, id)
    if letThrough or not LASER_SOUNDS[id] then return nil end
    if Game():GetFrameCount() <= muteUntil then
        D.evidence.muted = (D.evidence.muted or 0) + 1
        return false
    end
    return nil
end

-- Whether a guard is dying: once dead, he stays the engine's until he is gone.
-- The update after Satan's death the engine makes him alive again, with 0.00001
-- health, and plays his death for about 124 updates (measured 2026-12-25, any
-- Satan, on 1.9.7.20 and, when damage killed him, on 1.9.7.12); taken for a
-- living guard, he went back to his patterns and the fight could not end.
local DYING = "ConchPlunderDying"
function D.dying(npc)
    if npc:IsDead() then npc:GetData()[DYING] = true end
    return npc:GetData()[DYING] == true
end

local function live(ptr)
    local e = ptr and ptr.Ref
    if e and e:Exists() and not D.dying(e) then return e end
    return nil
end

local function targetOf(npc)
    local t = type(npc.GetPlayerTarget) == "function" and npc:GetPlayerTarget() or nil
    return t or Isaac.GetPlayer(0)
end

local function angleTo(from, to)
    local d = to - from
    if d:Length() < 1 then return 90 end
    return d:GetAngleDegrees()
end

-- The shortest turn from a to b, in degrees.
local function turn(a, b)
    return ((b - a + 180) % 360) - 180
end

local function frameOf(npc, anim, frame)
    npc:GetSprite():SetFrame(anim, frame)
end

-- How far a line from `from` at `angle` runs before it leaves the room.
local function reach(from, angle)
    local room = Game():GetRoom()
    local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
    local d = Vector.FromAngle(angle)
    local best = 2000
    if d.X > 0.001 then best = math.min(best, (br.X - from.X) / d.X) end
    if d.X < -0.001 then best = math.min(best, (tl.X - from.X) / d.X) end
    if d.Y > 0.001 then best = math.min(best, (br.Y - from.Y) / d.Y) end
    if d.Y < -0.001 then best = math.min(best, (tl.Y - from.Y) / d.Y) end
    return math.max(0, best)
end

-- A told beam: a line on the screen until it fires.
local function tell(owner, from, angle, length)
    local t = { owner = owner, from = Vector(from.X, from.Y), angle = angle, length = length,
        born = Game():GetFrameCount() }
    tells[#tells + 1] = t
    D.evidence.tells = D.evidence.tells + 1
    return t
end

-- Note what a guard made, so it can go with him.
local function own(npc, entity)
    local key = GetPtrHash(npc)
    local list = owned[key]
    if not list then
        list = { satan = npc.Type == SATAN }
        owned[key] = list
    end
    -- forget the ones already gone, so the list stays short
    for i = #list, 1, -1 do
        local e = list[i].Ref
        if not (e and e:Exists()) then table.remove(list, i) end
    end
    list[#list + 1] = EntityPtr(entity)
end

local function dropTells(owner)
    local keep = {}
    for _, t in ipairs(tells) do
        if t.owner ~= owner then keep[#keep + 1] = t end
    end
    tells = keep
end

-- A guard who dies takes his whole pattern with him (user request 2026-12-03:
-- "패턴 중에 죽으면 기존 패턴 다 사라지게", a wall's lines were left): every line
-- he drew, a wall's or a box's included (drawn as "hash:..."), every beam and
-- mark of his still there, and he is seen again if he died out of sight.
local function dropGuard(hash, npc)
    local prefix = tostring(hash) .. ":"
    local keep = {}
    for _, t in ipairs(tells) do
        local o = t.owner
        if not (o == hash or (type(o) == "string" and o:sub(1, #prefix) == prefix)) then keep[#keep + 1] = t end
    end
    tells = keep
    for _, ptr in ipairs(owned[hash] or {}) do
        local e = ptr.Ref
        if e and e:Exists() then e:Remove() end
    end
    owned[hash] = nil
    if npc and npc:Exists() then npc.Visible = true end
end

local function lockTells(owner)
    for _, t in ipairs(tells) do
        if t.owner == owner then t.lock = true end
    end
end

-- A beam turns with the engine's own rotation (EntityLaser:SetActiveRotation:
-- measured 2026-12-03, its end follows its angle exactly, while an angle set
-- by hand every update leaves the end 3 degrees behind and a broken piece of
-- beam behind it, the user's screenshot of the gate); `delta` degrees at
-- `speed` degrees an update. The engine turns the way the speed's sign says
-- and stops only on reaching `delta`: told -30 at +1 a beam turned +119.5 in
-- four seconds and went on (measured 2026-12-03), which turned half the
-- scissors' beams the wrong way. So the speed takes the delta's sign. Without
-- it the angle is set by hand.
local function rotate(laser, delta, speed)
    if delta == 0 then return true end
    if type(laser.SetActiveRotation) ~= "function" then return false end
    local signed = delta < 0 and -math.abs(speed) or math.abs(speed)
    local ok = pcall(laser.SetActiveRotation, laser, 0, delta, signed, false)
    return ok
end

-- The angle a beam's `turns` give it `age` updates after it fired (the hand
-- fallback, and what the tests read).
local function turnedAngle(start, turns, age)
    local a = start
    for _, turnStep in ipairs(turns) do
        local span = math.abs(turnStep.delta) / math.max(0.001, math.abs(turnStep.speed))
        local k = math.max(0, math.min(1, (age - turnStep.at) / span))
        a = a + turnStep.delta * k
    end
    return a
end

-- A thick Brimstone beam of `npc`'s from `from` at `angle`; `steer` (optional)
-- moves or turns it: { turns = { { at = age, delta, speed }, ... } (the engine
-- turns it), posAt = fn(age) -> Vector (it is moved every update) }.
local function beam(npc, from, angle, timeout, steer, maxDistance)
    if not (EntityLaser and type(EntityLaser.ShootAngle) == "function") then return nil end
    local ok, laser = pcall(EntityLaser.ShootAngle, THICK, from, angle, timeout, Vector(0, 0), npc)
    if not ok or not laser then return nil end
    pcall(function() laser.DisableFollowParent = true end)
    laser.Position = Vector(from.X, from.Y)
    if maxDistance then
        if type(laser.SetMaxDistance) == "function" then laser:SetMaxDistance(maxDistance)
        else laser.MaxDistance = maxDistance end
    end
    D.evidence.beams = D.evidence.beams + 1
    if type(laser.SetInitSound) == "function" then
        laser:SetInitSound(SE.SOUND_NULL or 0)
    else
        muteUntil = Game():GetFrameCount() + 1
    end
    own(npc, laser)
    if npc.Type == SATAN then
        local run = runs[GetPtrHash(npc)]
        if run then run.firedBrimstone = true end
    end
    if current then D.evidence.byPattern[current] = (D.evidence.byPattern[current] or 0) + 1 end
    if steer then
        steer.ptr, steer.born, steer.start = EntityPtr(laser), Game():GetFrameCount(), angle
        if steer.turns then
            steer.native = type(laser.SetActiveRotation) == "function"
            for _, turnStep in ipairs(steer.turns) do
                if turnStep.at == 0 and steer.native then rotate(laser, turnStep.delta, turnStep.speed) end
            end
        end
        beams[#beams + 1] = steer
    end
    return laser
end

-- Satan's place between patterns: the top middle of the room.
local function satanHome()
    local room = Game():GetRoom()
    local tl = room:GetTopLeftPos()
    local h = D.data.satan.home
    local at = Vector(room:GetCenterPos().X, tl.Y + h.top)
    -- a real door in the top wall near the middle: right in front of it
    if type(room.GetDoor) == "function" and type(room.GetDoorSlotPosition) == "function" then
        local best
        for _, slot in ipairs({ DoorSlot and DoorSlot.UP0 or 1, DoorSlot and DoorSlot.UP1 or 5 }) do
            local ok, door = pcall(room.GetDoor, room, slot)
            if ok and door then
                local pos = room:GetDoorSlotPosition(slot)
                if math.abs(pos.X - at.X) <= 80 and (not best or math.abs(pos.X - at.X) < math.abs(best.X - at.X)) then
                    best = pos
                end
            end
        end
        if best then at = Vector(best.X, best.Y + h.door) end
    end
    return at
end
D.home = satanHome

-- He flies: quickly, in an arc, passing through nothing; `run.flight` until he lands.
local function startFlight(npc, run, to)
    local f = D.data.satan.fly
    local from = Vector(npc.Position.X, npc.Position.Y)
    local time = math.max(f.least, math.min(f.most, math.ceil((to - from):Length() / f.speed)))
    -- a flight begun during another keeps what the first one borrowed: taken
    -- again mid-air, his collision was saved as none and given back as none, so
    -- nothing could hit him for the rest of the fight (user report 2026-12-03,
    -- "무적되던데"), and his sprite kept the arc's height
    local old = run.flight
    local offset = old and old.offset or Vector(npc.SpriteOffset.X, npc.SpriteOffset.Y)
    local collision = old and old.collision or npc.EntityCollisionClass
    run.flight = { from = from, to = Vector(to.X, to.Y), start = Game():GetFrameCount(), time = time,
        offset = offset, collision = collision }
    npc.EntityCollisionClass = EntityCollisionClass and EntityCollisionClass.ENTCOLL_NONE or 0
end

-- One update of his flight; true once he has landed (or was not flying).
local function stepFlight(npc, run)
    local f = run.flight
    if not f then return true end
    local k = (Game():GetFrameCount() - f.start) / f.time
    npc.Velocity = Vector(0, 0)
    if k >= 1 then
        npc.Position = f.to
        npc.SpriteOffset = f.offset
        npc.EntityCollisionClass = f.collision
        run.flight = nil
        return true
    end
    local e = k * k * (3 - 2 * k)
    npc.Position = f.from + (f.to - f.from) * e
    npc.SpriteOffset = Vector(f.offset.X, f.offset.Y - math.sin(math.pi * k) * D.data.satan.fly.arc)
    return false
end

local function crossAngles(base)
    return { base, base + 90, base + 180, base + 270 }
end

-- ------------------------------------------------------------------ Fallen patterns
-- Each runs once an update while it lasts and returns true when it is over.
-- t is 1 on its first update; `run` holds the pattern's own state.
local FALLEN_PATTERNS = {}

local function hold(npc) npc.Velocity = Vector(0, 0) end

function FALLEN_PATTERNS.fan(npc, run, t)
    local rage, kind = run.rage, FALLEN
    local aimT, lockT = param(kind, "fan", "aim", rage), param(kind, "fan", "lock", rage)
    local n, spread = param(kind, "fan", "beams", rage), param(kind, "fan", "spread", rage)
    hold(npc)
    local hash = GetPtrHash(npc)
    if t == 1 then
        run.aim = angleTo(npc.Position, targetOf(npc).Position)
        run.lines = {}
        for i = 1, n do run.lines[i] = tell(hash, npc.Position, run.aim, nil) end
    end
    if t < aimT then
        -- the lines follow the player
        local want = angleTo(npc.Position, targetOf(npc).Position)
        local step = turn(run.aim, want)
        local most = param(kind, "fan", "turn", rage)
        run.aim = run.aim + math.max(-most, math.min(most, step))
        frameOf(npc, "Walk", t % 30)
    elseif t == aimT then
        lockTells(hash)
        play("charge")
        npc:SetColor(Color(1, 1, 1, 1, 0.6, 0, 0), lockT, 3, true, false)
    end
    for i, line in ipairs(run.lines) do
        line.from = Vector(npc.Position.X, npc.Position.Y)
        line.angle = run.aim + (i - (n + 1) / 2) * spread
    end
    if t >= aimT then frameOf(npc, "Attack2", math.min(52, (t - aimT))) end
    if t == aimT + lockT then
        dropTells(hash)
        for i = 1, n do
            beam(npc, npc.Position, run.aim + (i - (n + 1) / 2) * spread, param(kind, "fan", "beam", rage))
        end
        play("fire")
        run.fired = true
    end
    return t >= aimT + lockT + 20
end

-- Which cross a Fallen fires (user request 2026-12-03): alone he picks + or x
-- at random each time; of two, calm, the leader fires only + and the other
-- only x; in a rage both pick at random, and so does one left alone. In a
-- joint cross the two always pair + with x (`run.role`).
local function diagonalFor(npc, run)
    if run.role == "x" then return true end
    if run.role == "plus" then return false end
    local list = bound.fallens()
    if #list >= 2 and not run.rage then return GetPtrHash(list[1]) ~= GetPtrHash(npc) end
    return run.rng:RandomInt(2) == 1
end

-- The two roles of a joint cross: the leader +, the other x; in a rage either
-- way round.
local function jointRoles(lr)
    if lr.rage and lr.rng:RandomInt(2) == 1 then return "x", "plus" end
    return "plus", "x"
end

-- In a rage every cross turns with the player while it is told (user request
-- 2026-12-03: "분노에서는 십자 x하는거 다 플레이어 유도로해주라"): one arm keeps on
-- him, at most `aimTurn` degrees an update, until the lines stop and flash,
-- whether it is a + or an x. In a joint cross only one of the two is on him
-- (no two patterns on the player at once): the one fired as x turns with him
-- too but keeps him in the middle of a gap.
local function crossAim(npc, run, center)
    local a = angleTo(center, targetOf(npc).Position)
    if run.role == "x" and run.pattern == "cross" then a = a + 45 end
    return a
end

-- Turn a cross's angle toward `want` by its nearest arm, at most `most`.
local function turnCross(base, want, most)
    local d = turn(base, want)
    d = ((d + 45) % 90) - 45
    return base + math.max(-most, math.min(most, d))
end

-- A cross (+, or x when `diagonal`; aimed at the player in a rage) told for
-- tellT, flashing for lockT.
local function crossStep(npc, run, t, tellT, lockT, timeout, diagonal)
    local hash = GetPtrHash(npc)
    local aimed = run.patternRage == true
    if t == 1 then
        run.crossBase = aimed and crossAim(npc, run, npc.Position) or (diagonal and 45 or 0)
        run.crossLines = {}
        for _, a in ipairs(crossAngles(run.crossBase)) do
            run.crossLines[#run.crossLines + 1] = tell(hash, npc.Position, a, nil)
        end
    elseif aimed and t < tellT then
        run.crossBase = turnCross(run.crossBase, crossAim(npc, run, npc.Position), D.data.fallen.aimTurn)
        for k, line in ipairs(run.crossLines or {}) do line.angle = run.crossBase + (k - 1) * 90 end
    end
    local base = run.crossBase
    if t == tellT then
        lockTells(hash)
        play("charge")
        npc:SetColor(Color(1, 1, 1, 1, 0.6, 0, 0), lockT, 3, true, false)
    end
    frameOf(npc, "Attack2", math.min(52, t))
    if t == tellT + lockT then
        dropTells(hash)
        for _, a in ipairs(crossAngles(base)) do beam(npc, npc.Position, a, timeout) end
        play("fire")
        run.fired = true
        return true
    end
    return false
end

function FALLEN_PATTERNS.cross(npc, run, t)
    local rage, kind = run.rage, FALLEN
    hold(npc)
    local tellT, lockT = param(kind, "cross", "tell", rage), param(kind, "cross", "lock", rage)
    if t == 1 then run.diag = diagonalFor(npc, run) end
    if t <= tellT + lockT then
        crossStep(npc, run, t, tellT, lockT, param(kind, "cross", "beam", rage), run.diag)
        return false
    end
    return t >= tellT + lockT + 20
end

function FALLEN_PATTERNS.charge(npc, run, t)
    local rage, kind = run.rage, FALLEN
    local windup = param(kind, "charge", "windup", rage)
    local hash = GetPtrHash(npc)
    run.c = run.c or { phase = "windup", start = 1 }
    local c = run.c
    local since = t - c.start
    if c.phase == "windup" then
        hold(npc)
        if since < windup - 4 then
            c.dir = angleTo(npc.Position, targetOf(npc).Position)
        end
        if since == 0 then c.line = tell(hash, npc.Position, c.dir, nil); play("charge") end
        c.line.from, c.line.angle = Vector(npc.Position.X, npc.Position.Y), c.dir
        if since == windup - 4 then lockTells(hash) end
        frameOf(npc, "ChargeStart", math.min(13, since))
        if since >= windup then
            dropTells(hash)
            c.phase, c.start = "charge", t
        end
        return false
    elseif c.phase == "charge" then
        npc.Velocity = Vector.FromAngle(c.dir) * param(kind, "charge", "speed", rage)
        frameOf(npc, "Charge", since % 7)
        local stopped = since >= param(kind, "charge", "longest", rage)
            or (since > 2 and type(npc.CollidesWithGrid) == "function" and npc:CollidesWithGrid())
        if stopped then
            hold(npc)
            c.phase, c.start = "cross", t
        end
        return false
    end
    hold(npc)
    local tellT, lockT = param(kind, "charge", "tell", rage), param(kind, "charge", "lock", rage)
    -- the cross starts at since 1 (the update the charge stopped already
    -- returned): counted from there its lines are drawn on its first update,
    -- which they never were while it was counted from 2 (the user's report of
    -- 2026-12-03, a cross fired untold), and its shape is chosen then
    if c.diag == nil then c.diag = diagonalFor(npc, run) end
    if since <= tellT + lockT then
        crossStep(npc, run, since, tellT, lockT, param(kind, "charge", "beam", rage), c.diag)
        return false
    end
    return since >= tellT + lockT + 16
end

-- Dash (돌진 잔상, the user's pick of 2026-12-03): the line of his dash follows
-- the player, stops and flashes; he dashes along it to the wall (or for
-- `longest` updates) and the way he went bursts into a beam `trail` updates
-- after he stops. The line stays on the screen the whole time, so stepping off
-- it is the way out. In a rage he does it twice.
function FALLEN_PATTERNS.dash(npc, run, t)
    local rage, kind = run.rage, FALLEN
    local function p(key) return param(kind, "dash", key, rage) end
    local hash = GetPtrHash(npc)
    run.c = run.c or { phase = "aim", start = 1, left = p("dashes") }
    local c = run.c
    local since = t - c.start
    if c.phase == "aim" then
        hold(npc)
        local want = angleTo(npc.Position, targetOf(npc).Position)
        if since == 0 then
            c.dir = want
            c.line = tell(hash, npc.Position, c.dir, nil)
            play("charge")
        elseif since < p("aim") then
            c.dir = c.dir + math.max(-p("turn"), math.min(p("turn"), turn(c.dir, want)))
        elseif since == p("aim") then
            lockTells(hash)
            npc:SetColor(Color(1, 1, 1, 1, 0.6, 0, 0), p("lock"), 3, true, false)
        end
        c.line.from, c.line.angle = Vector(npc.Position.X, npc.Position.Y), c.dir
        frameOf(npc, "ChargeStart", math.min(13, since))
        if since >= p("aim") + p("lock") then
            c.from = Vector(npc.Position.X, npc.Position.Y)
            c.length = math.max(0, math.min(reach(c.from, c.dir) - 20, p("speed") * p("longest")))
            c.line.length = c.length
            c.phase, c.start = "dash", t
        end
        return false
    elseif c.phase == "dash" then
        local done = (npc.Position - c.from):Length()
        local blocked = since > 2 and type(npc.CollidesWithGrid) == "function" and npc:CollidesWithGrid()
        if blocked or done + p("speed") >= c.length or since >= p("longest") then
            if blocked then c.length = done else npc.Position = c.from + Vector.FromAngle(c.dir) * c.length end
            c.line.length = c.length
            hold(npc)
            c.phase, c.start = "trail", t
            return false
        end
        npc.Velocity = Vector.FromAngle(c.dir) * p("speed")
        frameOf(npc, "Charge", since % 7)
        return false
    end
    -- the way he went bursts
    hold(npc)
    frameOf(npc, "Attack2", math.min(52, since))
    if since == p("trail") then
        dropTells(hash)
        if c.length > 1 then beam(npc, c.from, c.dir, p("beam"), nil, c.length) end
        play("fire")
        run.fired = true
    end
    if since >= p("trail") + p("beam") then
        c.left = c.left - 1
        if c.left <= 0 then return true end
        c.phase, c.start = "aim", t + 1
    end
    return false
end

function FALLEN_PATTERNS.double_aim(npc, run, t)
    local p = D.data.fallen.double_aim
    hold(npc)
    local hash = GetPtrHash(npc)
    local firstFire = p.aim + p.lock
    local secondStart = firstFire + 1
    local secondFire = secondStart + p.again + p.lock
    local function aimStep(start, aimLen)
        local s = t - start
        if s == 0 then run.aim = angleTo(npc.Position, targetOf(npc).Position); run.line = tell(hash, npc.Position, run.aim, nil) end
        if s < aimLen then
            local want = angleTo(npc.Position, targetOf(npc).Position)
            run.aim = run.aim + math.max(-6, math.min(6, turn(run.aim, want)))
        elseif s == aimLen then
            lockTells(hash)
            play("charge")
        end
        if run.line then run.line.from, run.line.angle = Vector(npc.Position.X, npc.Position.Y), run.aim end
        if s == aimLen + p.lock then
            dropTells(hash)
            beam(npc, npc.Position, run.aim, p.beam)
            play("fire")
            run.fired = true
        end
    end
    if t <= firstFire then aimStep(1, p.aim - 1)
    elseif t >= secondStart and t <= secondFire then aimStep(secondStart, p.again) end
    frameOf(npc, "Attack2", math.min(52, t % 53))
    return t >= secondFire + 16
end

-- Dive: he rises out of sight; a mark follows the player with his cross's
-- lines on it, stops and flashes, and he falls onto it, faster and faster, and
-- fires the cross as he lands. The lines follow the mark from the start and
-- he is seen falling (the user's report of 2026-12-03: after he landed the
-- lines were too short to see and he snapped onto the mark).
function FALLEN_PATTERNS.dive(npc, run, t)
    local p = D.data.fallen.dive
    local hash = GetPtrHash(npc)
    local sprite = npc:GetSprite()
    hold(npc)
    if t == 1 then
        run.collision = npc.EntityCollisionClass
        run.offset = Vector(npc.SpriteOffset.X, npc.SpriteOffset.Y)
        npc.EntityCollisionClass = EntityCollisionClass and EntityCollisionClass.ENTCOLL_NONE or 0
        play("rise")
    end
    if t <= p.rise then
        npc.SpriteOffset = Vector(run.offset.X, run.offset.Y - p.height * t / p.rise)
        sprite.Color = Color(1, 1, 1, math.max(0, 1 - t / p.rise), 0, 0, 0)
        frameOf(npc, "Walk", t % 30)
        -- out of sight once he is up: rising alone left his feet on the screen
        -- (user report 2026-12-03) and a rage tint put his colour back
        if t == p.rise then npc.Visible = false end
        return false
    end
    local follow, lock = p.rise + p.follow, p.rise + p.follow + p.lock
    if t == p.rise + 1 then
        local m = Isaac.Spawn(EntityType.ENTITY_EFFECT, TARGET, 0, targetOf(npc).Position, Vector(0, 0), npc)
        run.mark = m and EntityPtr(m) or nil
        if run.mark then
            marks[#marks + 1] = run.mark
            own(npc, m)
        end
        -- his cross's lines ride on the mark
        run.diag = diagonalFor(npc, run)
        run.diveBase = run.diag and 45 or 0
        run.lines = {}
        for _, a in ipairs(crossAngles(run.diveBase)) do
            run.lines[#run.lines + 1] = tell(hash, targetOf(npc).Position, a, nil)
        end
    end
    local mark = run.mark and run.mark.Ref
    if t <= follow then
        local at = Vector(targetOf(npc).Position.X, targetOf(npc).Position.Y)
        if mark then mark.Position = at end
        for _, line in ipairs(run.lines or {}) do line.from = at end
    end
    if t == follow then play("charge") end
    -- the mark stays, and while he falls his cross turns with the player (a
    -- dive only comes in a rage; see crossAim), stopping and flashing
    -- `aimLock` updates before he lands
    if t > follow and t < lock - p.aimLock and mark then
        run.diveBase = turnCross(run.diveBase, angleTo(mark.Position, targetOf(npc).Position), D.data.fallen.aimTurn)
        for k, line in ipairs(run.lines or {}) do line.angle = run.diveBase + (k - 1) * 90 end
    end
    if t == lock - p.aimLock then lockTells(hash) end
    if t > follow and t < lock then
        -- he falls onto the mark, faster and faster
        local at = mark and mark.Position or npc.Position
        local k = (t - follow) / p.lock
        npc.Position = Vector(at.X, at.Y)
        npc.Visible = true
        npc.SpriteOffset = Vector(run.offset.X, run.offset.Y - p.height * (1 - k * k))
        sprite.Color = Color(1, 1, 1, math.min(1, k * 2), 0, 0, 0)
        frameOf(npc, "Walk", t % 30)
        return false
    end
    if t == lock then
        -- he lands: the cross fires
        local at = mark and mark.Position or npc.Position
        npc.Position = Vector(at.X, at.Y)
        npc.SpriteOffset = run.offset
        npc.Visible = true
        sprite.Color = Color(1, 1, 1, 1, 0, 0, 0)
        npc.EntityCollisionClass = run.collision or 4
        if mark then mark:Remove() end
        dropTells(hash)
        for _, a in ipairs(crossAngles(run.diveBase or 0)) do beam(npc, npc.Position, a, p.beam) end
        play("fire")
        play("rise")
        Game():ShakeScreen(8)
        run.fired = true
    end
    if t >= lock then frameOf(npc, "Attack2", math.min(52, 30 + t - lock)) end
    return t >= lock + p.beam + 12
end

function FALLEN_PATTERNS.cross_combo(npc, run, t)
    local p = D.data.fallen.cross_combo
    hold(npc)
    local spans = { p.first + p.lock, p.next + p.lock, p.next + p.lock }
    local start = 1
    for i, span in ipairs(spans) do
        if t < start + span then
            crossStep(npc, run, t - start + 1, span - p.lock, p.lock, p.beam, i == 2)
            return false
        end
        start = start + span
    end
    return t >= start + 14
end

function FALLEN_PATTERNS.pincer(npc, run, t)
    local p = D.data.fallen.pincer
    local room = Game():GetRoom()
    local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
    local left = run.role ~= "x"
    local corner = left and Vector(tl.X + 30, tl.Y + 30) or Vector(br.X - 30, tl.Y + 30)
    local hash = GetPtrHash(npc)
    if t <= p.move then
        local k = t / p.move
        run.from = run.from or Vector(npc.Position.X, npc.Position.Y)
        npc.Position = run.from + (corner - run.from) * k
        hold(npc)
        frameOf(npc, "Walk", t % 30)
        return false
    end
    hold(npc)
    local s = t - p.move
    local target = targetOf(npc).Position
    local want = angleTo(npc.Position, target)
    if s == 1 then
        run.aim = want
        run.line = tell(hash, npc.Position, want, nil)
    end
    if s < p.tell then
        -- the line follows the player until it flashes
        run.aim = run.aim + math.max(-p.turn, math.min(p.turn, turn(run.aim, want)))
        run.line.angle = run.aim
    elseif s == p.tell then
        lockTells(hash)
        play("charge")
        npc:SetColor(Color(1, 1, 1, 1, 0.6, 0, 0), p.lock, 3, true, false)
        run.aimed = { from = Vector(npc.Position.X, npc.Position.Y), angle = run.aim,
            at = Vector(target.X, target.Y) }
    end
    frameOf(npc, "Attack2", math.min(52, s))
    if s == p.tell + p.lock then
        dropTells(hash)
        beam(npc, npc.Position, run.aim, p.beam)
        play("fire")
        run.fired = true
    end
    return s >= p.tell + p.lock + p.beam + 6
end

-- ------------------------------------------------------------------ Satan patterns
local SATAN_PATTERNS = {}

local function arms(npc)
    local a = D.data.satan.arm
    return Vector(npc.Position.X - a.x, npc.Position.Y + a.y), Vector(npc.Position.X + a.x, npc.Position.Y + a.y)
end

function SATAN_PATTERNS.rain(npc, run, t)
    local rage, kind = run.rage, SATAN
    local room = Game():GetRoom()
    local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
    local cols = param(kind, "rain", "columns", rage)
    local width = (br.X - tl.X) / cols
    local hash = GetPtrHash(npc)
    local waves = param(kind, "rain", "waves", rage)
    frameOf(npc, "Attack01", math.min(56, t))
    -- wave k: told, flashing, fired; odd columns on even waves, even on odd
    local start = 1
    for k = 0, waves - 1 do
        local tellT = k == 0 and param(kind, "rain", "tell", rage) or param(kind, "rain", "again", rage)
        local lockT = k == 0 and param(kind, "rain", "lock", rage) or param(kind, "rain", "againLock", rage)
        local s = t - start
        if s == 0 then
            for i = 0, cols - 1 do
                if i % 2 == k % 2 then
                    tell(hash, Vector(tl.X + (i + 0.5) * width, tl.Y), 90, nil)
                end
            end
            play("satanCharge")
        end
        if s == tellT then lockTells(hash) end
        if s == tellT + lockT then
            dropTells(hash)
            for i = 0, cols - 1 do
                if i % 2 == k % 2 then
                    beam(npc, Vector(tl.X + (i + 0.5) * width, tl.Y), 90, param(kind, "rain", "beam", rage))
                end
            end
        end
        start = start + tellT + lockT + 2
    end
    return t >= start + 12
end

-- The scissors' legs for one moving beam: close from `open` to `gap` short
-- of the still beam, open out to `wide`, come back to `open`, `cycles` times
-- with a `hold` after each leg but the last; each leg turns at `rate`. Returns
-- the legs as { swing towards the arms' line, updates } and the whole time.
local function scissorsLegs(rage)
    local p = function(key) return param(SATAN, "scissors", key, rage) end
    local open, wide, closed = p("open"), p("wide"), p("still") + p("gap")
    local rate, hold, cycles = p("rate"), p("hold"), p("cycles")
    -- closed, they wait while the up/down beams are told, fire and are gone:
    -- opening while those still burned shut the way out (user report
    -- 2026-12-03, "위아래 혈사가 사라지기도전에 넓혀져서 못피한다고")
    local closedHold = p("crossTell") + p("crossLock") + p("crossBeam") + 4
    local legs, at = {}, 0
    for c = 1, cycles do
        for k, swing in ipairs({ open - closed, -(wide - closed), wide - open }) do
            local span = math.ceil(math.abs(swing) / rate)
            legs[#legs + 1] = { at = at, swing = swing, span = span, closes = k == 1 }
            at = at + span + (k == 1 and closedHold or hold)
        end
    end
    return legs, at - hold
end

function SATAN_PATTERNS.scissors(npc, run, t)
    local rage, kind = run.rage, SATAN
    -- first he flies to the middle of the room (user requests 2026-12-03)
    local arrive = param(kind, "scissors", "arrive", rage)
    if t == 1 then
        run.landedAt = nil
        startFlight(npc, run, Game():GetRoom():GetCenterPos())
    end
    if run.flight or not run.landedAt then
        if stepFlight(npc, run) and not run.landedAt then run.landedAt = t end
        frameOf(npc, "Walk", t % 18)
        return false
    end
    if t - run.landedAt < arrive then
        frameOf(npc, "Walk", t % 18)
        return false
    end
    t = t - run.landedAt - arrive + 1
    local tellT, lockT = param(kind, "scissors", "tell", rage), param(kind, "scissors", "lock", rage)
    local open = param(kind, "scissors", "open", rage)
    local hash = GetPtrHash(npc)
    local L, R = arms(npc)
    -- along each arm two still beams `still` degrees above and below the arms'
    -- line, and beyond them one beam above and one below that start at `open`
    -- and move by scissorsLegs.
    -- { arm, angle, towards the arms' line (+1 / -1) }
    local still = param(kind, "scissors", "still", rage)
    local fixed = { { L, 180 + still }, { L, 180 - still }, { R, -still }, { R, still } }
    local moving = { { L, 180 + open, -1 }, { L, 180 - open, 1 }, { R, -open, 1 }, { R, open, -1 } }
    frameOf(npc, "Attack01", math.min(20, t))
    if t == 1 then
        for _, b in ipairs(fixed) do tell(hash, b[1], b[2], nil) end
        for _, b in ipairs(moving) do tell(hash, b[1], b[2], nil) end
        play("satanCharge")
    end
    if t == tellT then lockTells(hash) end
    local legs, life = scissorsLegs(rage)
    if t == tellT + lockT then
        dropTells(hash)
        for _, b in ipairs(fixed) do beam(npc, b[1], b[2], life + 2) end
        for _, b in ipairs(moving) do
            local turns = {}
            for _, leg in ipairs(legs) do
                turns[#turns + 1] = { at = leg.at, delta = b[3] * leg.swing, speed = math.abs(leg.swing) / leg.span }
            end
            beam(npc, b[1], b[2], life + 2, { turns = turns })
        end
    end
    -- each time 1 and 4 have closed, two beams from where he stands, straight
    -- up and straight down, told first, for the room above and below him (user
    -- requests 2026-12-03: "줄어들면 십자 혈사한번 쏘고", then "십자가아니라 위아래로만":
    -- a cross's arms along the lane hit the one safe place). His own sounds and
    -- poses: the Fallen's crossStep plays an animation Satan does not have
    local fire = tellT + lockT
    local ct, cl = param(kind, "scissors", "crossTell", rage), param(kind, "scissors", "crossLock", rage)
    for _, leg in ipairs(legs) do
        if leg.closes then
            local c = t - (fire + leg.at + leg.span) + 1
            if c == 1 then
                for _, a in ipairs({ 90, 270 }) do tell(hash, npc.Position, a, nil) end
                play("satanCharge")
            elseif c == ct then
                lockTells(hash)
            elseif c == ct + cl then
                dropTells(hash)
                for _, a in ipairs({ 90, 270 }) do
                    beam(npc, npc.Position, a, param(kind, "scissors", "crossBeam", rage))
                end
            end
        end
    end
    return t >= fire + life + 6
end

-- Spin (회전 혈사, Satan only, user design 2026-12-03): from his place at the
-- top, `beams` beams evenly round (six, "6갈래로") whose lines follow the player
-- until they flash. They fire, wait `pause`, and then twitch quickly one way
-- and the other `moves` times (user request 2026-12-03: "6갈래 더 빠르게 완전
-- 빠르게 ... 좀 더 불규칙하게 ... 여러번 왔다갔다해도돼 방향"), never more than
-- `swing` from where they were aimed, so the middle between two lines stays
-- safe ("무조건 피할 수 있는"). The turns come from his own RNG.
local function spinTurns(run, rage)
    local function p(key) return param(SATAN, "spin", key, rage) end
    local swing, least, rate = p("swing"), p("least"), p("rate")
    local holdMin, holdMax = p("holdMin"), p("holdMax")
    local turns, at, offset = {}, p("pause"), 0
    local dir = run.rng:RandomInt(2) == 0 and 1 or -1
    for _ = 1, p("moves") do
        local room = dir > 0 and (swing - offset) or (swing + offset)
        if room < least then
            dir = -dir
            room = dir > 0 and (swing - offset) or (swing + offset)
        end
        local amount = least + run.rng:RandomFloat() * math.max(0, room - least)
        local span = math.max(1, math.ceil(amount / rate))
        turns[#turns + 1] = { at = at, delta = dir * amount, speed = amount / span }
        offset = offset + dir * amount
        at = at + span + holdMin + run.rng:RandomInt(holdMax - holdMin + 1)
        -- back the other way, or in a rage now and then on the same way (a fake)
        least = p("least")
        local onward = dir > 0 and (swing - offset) or (swing + offset)
        local fakeLeast = p("fakeLeast")
        if fakeLeast and onward >= fakeLeast and run.rng:RandomFloat() < p("fake") then
            least = fakeLeast
        else
            dir = -dir
        end
    end
    return turns, at
end

function SATAN_PATTERNS.spin(npc, run, t)
    local rage, kind = run.rage, SATAN
    local function p(key) return param(kind, "spin", key, rage) end
    local hash = GetPtrHash(npc)
    frameOf(npc, "Attack03", math.min(30, t))
    if t == 1 then
        run.aim = angleTo(npc.Position, targetOf(npc).Position)
        run.lines = {}
        for k = 0, p("beams") - 1 do run.lines[k + 1] = tell(hash, npc.Position, run.aim + k * 360 / p("beams"), nil) end
        play("satanCharge")
    end
    if t < p("aim") then
        local want = angleTo(npc.Position, targetOf(npc).Position)
        run.aim = run.aim + math.max(-p("turn"), math.min(p("turn"), turn(run.aim, want)))
    elseif t == p("aim") then
        lockTells(hash)
    end
    for k, line in ipairs(run.lines or {}) do line.angle = run.aim + (k - 1) * 360 / p("beams") end
    local fire = p("aim") + p("lock")
    if t == fire then
        dropTells(hash)
        local turns, life = spinTurns(run, rage)
        run.spin = { turns = turns, life = life }
        for k = 0, p("beams") - 1 do
            beam(npc, npc.Position, run.aim + k * 360 / p("beams"), life + 2, { turns = turns })
        end
    end
    return run.spin ~= nil and t >= fire + run.spin.life + 6
end

function SATAN_PATTERNS.slam(npc, run, t)
    local rage, kind = run.rage, SATAN
    local tellT, lockT = param(kind, "slam", "tell", rage), param(kind, "slam", "lock", rage)
    local again = param(kind, "slam", "again", rage)
    local gap, speed = param(kind, "slam", "gap", rage), param(kind, "slam", "speed", rage)
    local count, shift = param(kind, "slam", "walls", rage), param(kind, "slam", "shift", rage)
    local room = Game():GetRoom()
    local tl, br = room:GetTopLeftPos(), room:GetBottomRightPos()
    local hash = GetPtrHash(npc)
    -- a wall comes down from `y0`, or in a rage every second one up from `yB`;
    -- a wall down the room crosses from `x0` or `xB`
    local y0, yB = tl.Y + 10, br.Y - 10
    local x0, xB = tl.X + 10, br.X - 10
    local length = math.floor((yB - y0) / speed)
    local vspeed = param(kind, "slam", "vspeed", rage) or speed
    local across = math.floor((xB - x0) / vspeed)
    local alternate = param(kind, "slam", "alternate", rage) == true
    local vertical = param(kind, "slam", "vertical", rage) or 0
    frameOf(npc, "Attack03", math.min(49, t))
    if t == 1 then
        -- every wall's start and gap, each gap within `shift` of the last
        run.walls = {}
        local start, centre = 1, nil
        local lo, hi = tl.X + gap / 2 + 20, br.X - gap / 2 - 20
        local first = param(kind, "slam", "first", rage)
        for i = 1, count do
            local want = lo + run.rng:RandomFloat() * (hi - lo)
            if centre then
                want = math.max(centre - shift, math.min(centre + shift, want))
            elseif first then
                -- the first gap is within `first` of where the player is
                want = targetOf(npc).Position.X + (want - lo) / (hi - lo) * 2 * first - first
            end
            centre = math.max(lo, math.min(hi, want))
            local told = i == 1 and tellT or again
            local up = alternate and i % 2 == 0
            run.walls[i] = { start = start, tell = told, from = centre - gap / 2, to = centre + gap / 2,
                owner = tostring(hash) .. ":" .. i, up = up, side = up and "bottom" or "top", travel = length }
            start = start + told + lockT
        end
        -- in a rage the walls down the room, each fired halfway between two
        -- walls across it
        local vgap = param(kind, "slam", "vgap", rage) or gap
        local vlo, vhi = tl.Y + vgap / 2 + 15, br.Y - vgap / 2 - 15
        local vcentre = nil
        for j = 1, vertical do
            local before = run.walls[2 * j - 1]
            if not before then break end
            local fire = before.start + before.tell + lockT + math.floor((again + lockT) / 2)
            local want
            if vcentre then
                want = vlo + run.rng:RandomFloat() * (vhi - vlo)
                local most = param(kind, "slam", "vshift", rage)
                want = math.max(vcentre - most, math.min(vcentre + most, want))
            else
                local most = param(kind, "slam", "vfirst", rage)
                want = targetOf(npc).Position.Y + (run.rng:RandomFloat() * 2 - 1) * most
            end
            vcentre = math.max(vlo, math.min(vhi, want))
            local right = j % 2 == 0
            run.walls[#run.walls + 1] = { start = fire - again - lockT, tell = again, from = vcentre - vgap / 2,
                to = vcentre + vgap / 2, owner = tostring(hash) .. ":v" .. j, down = true,
                side = right and "right" or "left", right = right, travel = across }
        end
        table.sort(run.walls, function(a, b) return a.start < b.start end)
        play("slam")
        Game():ShakeScreen(6)
    end
    local ends = 0
    for _, w in ipairs(run.walls) do
        local s = t - w.start
        ends = math.max(ends, w.start + w.tell + lockT + w.travel)
        if w.down then
            -- a wall down the room, its gap a stretch of height
            local x, dir = w.right and xB or x0, w.right and -1 or 1
            if s == 0 then
                tell(w.owner, Vector(x, tl.Y), 90, w.from - tl.Y)
                tell(w.owner, Vector(x, br.Y), -90, br.Y - w.to)
                play("satanCharge")
            end
            if s == w.tell then lockTells(w.owner) end
            if s == w.tell + lockT then
                dropTells(w.owner)
                local function at(y) return function(age) return Vector(x + dir * vspeed * age, y) end end
                beam(npc, Vector(x, tl.Y), 90, w.travel + 2, { posAt = at(tl.Y) }, w.from - tl.Y)
                beam(npc, Vector(x, br.Y), -90, w.travel + 2, { posAt = at(br.Y) }, br.Y - w.to)
            end
        else
            local y, dir = w.up and yB or y0, w.up and -1 or 1
            if s == 0 then
                tell(w.owner, Vector(tl.X, y), 0, w.from - tl.X)
                tell(w.owner, Vector(br.X, y), 180, br.X - w.to)
                play("satanCharge")
            end
            if s == w.tell then lockTells(w.owner) end
            if s == w.tell + lockT then
                dropTells(w.owner)
                local function at(x) return function(age) return Vector(x, y + dir * speed * age) end end
                beam(npc, Vector(tl.X, y), 0, length + 2, { posAt = at(tl.X) }, w.from - tl.X)
                beam(npc, Vector(br.X, y), 180, length + 2, { posAt = at(br.X) }, br.X - w.to)
                if w.up then play("rise") end
            end
        end
    end
    return t >= ends + 6
end

-- ------------------------------------------------------------------ the run
local function runOf(npc)
    local hash = GetPtrHash(npc)
    local run = runs[hash]
    if not run then
        local rng = RNG()
        rng:SetSeed(math.max(1, (npc.InitSeed or 1) + npc.Type), 35)
        run = { rng = rng, kind = npc.Type, restUntil = 0, born = Game():GetFrameCount(), count = 0,
            ptr = EntityPtr(npc) }
        runs[hash] = run
    end
    return run
end

local function poolFor(kind, run, duo)
    local c = cfg(kind)
    local list = {}
    for _, name in ipairs(c.patterns) do list[#list + 1] = name end
    if run.rage then
        for _, name in ipairs(c.rageOnly) do list[#list + 1] = name end
        if duo and c.duoRageOnly then
            for _, name in ipairs(c.duoRageOnly) do list[#list + 1] = name end
        end
    end
    if c.comboOrder then
        for _, name in ipairs(c.comboOrder) do list[#list + 1] = name end
    end
    return list
end

-- What comes next (user requests 2026-12-03: "같은 패턴은 최대한 같이 쓰지말고",
-- then "패턴도 최대한 같은패턴 사용하지말고 다양하게"): never anything sharing a
-- pattern with the last one (a combo shares its own two), one never picked
-- first, otherwise one of the half picked longest ago, at random. Simulated on
-- 300 seeds of 60 picks each: every pattern comes about as often as the others
-- and none comes back with only one other between.
local function partsOf(name, combos)
    local parts = { name }
    local combo = combos and combos[name]
    if combo then
        for _, part in ipairs(combo) do parts[#parts + 1] = part end
    end
    return parts
end

local function noteChoice(run, name, combos)
    run.picks = (run.picks or 0) + 1
    run.shown = run.shown or {}
    run.shown[name] = run.picks
    run.lastParts = {}
    for _, part in ipairs(partsOf(name, combos)) do run.lastParts[part] = true end
end

local function sharesLast(run, name, combos)
    if not run.lastParts then return false end
    for _, part in ipairs(partsOf(name, combos)) do
        if run.lastParts[part] then return true end
    end
    return false
end

local function pickVaried(run, list, combos)
    run.shown = run.shown or {}
    local all, cands, seen = {}, {}, {}
    for _, name in ipairs(list) do
        if not seen[name] then
            seen[name] = true
            local entry = { name = name, at = run.shown[name] or -1, key = run.rng:RandomFloat() }
            all[#all + 1] = entry
            if not sharesLast(run, name, combos) then cands[#cands + 1] = entry end
        end
    end
    if #cands == 0 then
        for _, entry in ipairs(all) do
            if entry.name ~= run.last then cands[#cands + 1] = entry end
        end
        if #cands == 0 then cands = all end
    end
    local fresh = {}
    for _, entry in ipairs(cands) do
        if entry.at < 0 then fresh[#fresh + 1] = entry end
    end
    local from = fresh
    if #fresh == 0 then
        table.sort(cands, function(a, b)
            if a.at ~= b.at then return a.at < b.at end
            return a.key < b.key
        end)
        from = {}
        for i = 1, math.max(1, math.ceil(#cands / 2)) do from[i] = cands[i] end
    end
    local name = from[run.rng:RandomInt(#from) + 1].name
    noteChoice(run, name, combos)
    return name
end

local function choose(kind, run, duo)
    local c = cfg(kind)
    if run.forced then
        local name = run.forced
        run.forced = nil
        noteChoice(run, name, c.combos)
        return name
    end
    return pickVaried(run, poolFor(kind, run, duo), c.combos)
end

local function begin(npc, run, name, role)
    run.pattern, run.t, run.role, run.fired = name, 0, role, false
    run.patternRage = run.rage == true
    run.firedBrimstone = false
    run.c, run.lines, run.line, run.mark, run.from = nil, nil, nil, nil, nil
    run.count = run.count + 1
    D.evidence.started[name] = (D.evidence.started[name] or 0) + 1
    ConchBlessing.printDebug("[Plunder] %s: %s%s%s", npc.Type == SATAN and "Satan" or "Fallen", name,
        role and (" as " .. role) or "", run.rage and " (rage)" or "")
end

local function start(npc, run, name, role)
    run.last = name
    local combos = cfg(npc.Type).combos
    local combo = combos and combos[name]
    if combo then
        D.evidence.started[name] = (D.evidence.started[name] or 0) + 1
        run.queue = { table.unpack(combo, 2) }
        begin(npc, run, combo[1], role)
    else
        run.queue = nil
        begin(npc, run, name, role)
    end
end

local function finish(npc, run, frame)
    run.pattern = nil
    dropTells(GetPtrHash(npc))
    hold(npc)
    if run.queue and #run.queue > 0 then
        run.linkTo = table.remove(run.queue, 1)
        run.linkUntil = frame + cfg(npc.Type).link
        D.evidence.links = D.evidence.links + 1
        play("link")
        return
    end
    run.queue = nil
    run.restUntil = frame + (run.rage and cfg(npc.Type).rageRest or cfg(npc.Type).rest)
end

local function checkRage(npc, run)
    if run.rage or (npc.MaxHitPoints or 0) <= 0 then return end
    if npc.HitPoints <= npc.MaxHitPoints * D.data.rageAt then
        run.rage = true
        D.evidence.rage = D.evidence.rage + 1
        npc:SetColor(Color(1, 1, 1, 1, 0.8, 0, 0), 12, 3, true, false)
        play("rage")
    end
end


-- Between patterns the Fallen keeps about `hover` from the player and Satan
-- is back at the top middle of the room, teleported there.
local function idle(npc, run, frame)
    if npc.Type == SATAN then
        local home = satanHome()
        if run.flight then
            stepFlight(npc, run)
        elseif (home - npc.Position):Length() > 4 then
            startFlight(npc, run, home)
        else
            hold(npc)
        end
        -- on the ground he can always be hit: whatever left him without
        -- collision, a pattern never starts mid-flight now (below)
        if not run.flight and npc.EntityCollisionClass == NO_COLLISION then
            npc.EntityCollisionClass = ALL_COLLISION
        end
        -- Always his walk: "Flap" holds only a pair of wings set lower down
        -- (084.000_satan.anm2), so as his animation it left him bodiless
        -- between patterns in a rage (the user's "중간중간 사탄이 사라진다") and as
        -- an overlay it drew a second pair of wings under him (the user's
        -- screenshot, 2026-12-03); his rage shows in his red tint
        frameOf(npc, "Walk", frame % 18)
        return
    end
    local c = D.data.fallen
    local player = targetOf(npc)
    local away = npc.Position - player.Position
    if away:Length() < 1 then away = Vector(0, -1) end
    local side = run.side or 0
    local want = player.Position + away:Resized(c.hover) + Vector(side * 60, 0)
    local d = want - npc.Position
    local v = d * 0.06
    if v:Length() > c.speed then v = v:Resized(c.speed) end
    npc.Velocity = v
    frameOf(npc, "Walk", frame % 30)
end

local function busy(run) return run.pattern ~= nil or run.linkTo ~= nil or run.waitFor ~= nil end

-- Satan starts every pattern from his place, landed: with no rest after a
-- pattern the next one began where the scissors had left him, in the middle of
-- the room (user report 2026-12-03, "8혈사 패턴 끝나고 무조건 자기자리로
-- 돌아가게해줘 6자도 원래 위에있을때 기준이야"); until then he flies home.
local function awayFromHome(npc, run)
    return npc.Type == SATAN and (run.flight ~= nil or (satanHome() - npc.Position):Length() > 4)
end

-- The two Fallen of a fight, the first one leading.
local function duoOf(npc)
    local list = bound.fallens()
    if #list < 2 then return nil end
    local a, b = list[1], list[2]
    if GetPtrHash(npc) == GetPtrHash(a) then return a, b, "lead" end
    if GetPtrHash(npc) == GetPtrHash(b) then return a, b, "partner" end
    return nil
end

-- The leader picks for both: together for a joint pattern, else one after
-- the other.
local function startDuo(lead, partner, frame)
    local lr, pr = runOf(lead), runOf(partner)
    local rage = lr.rage or pr.rage
    lr.rage, pr.rage = rage or lr.rage, rage or pr.rage
    local name = choose(FALLEN, lr, true)
    if D.data.fallen.joint[name] then
        local a, b = jointRoles(lr)
        start(lead, lr, name, a)
        start(partner, pr, name, b)
    else
        start(lead, lr, name)
        pr.waitFor = { name = name, lead = EntityPtr(lead) }
        pr.last = name
    end
end

local function step(npc, run, frame)
    run.t = run.t + 1
    current = run.pattern
    local patterns = npc.Type == SATAN and SATAN_PATTERNS or FALLEN_PATTERNS
    -- his beams start from where he stood when they were told
    if npc.Type == SATAN then hold(npc) end
    local fn = patterns[run.pattern]
    -- a pattern keeps the rage it began with: read afresh every update, a rage
    -- reached mid-pattern changed its timing (a calm scissors' beams were spent
    -- while it waited out a raging length, the pause the user saw, 2026-12-03);
    -- the rage counts from the next pattern
    local rage = run.rage
    if run.patternRage ~= nil then run.rage = run.patternRage end
    local done = (not fn) or fn(npc, run, run.t)
    run.rage = rage
    current = nil
    if done then finish(npc, run, frame) end
end

-- Whether Satan has stood up from his statue (his patterns run from then on).
function D.standing(npc)
    local run = runs[GetPtrHash(npc)]
    return run ~= nil and run.awake == true
end

function D.onPreNpcUpdate(_, npc)
    if npc.Variant ~= 0 or not bound.isOurs(npc) then return nil end
    -- his death is the engine's; his pattern went with him (D.update)
    if D.dying(npc) then return nil end
    local frame = Game():GetFrameCount()
    local run = runOf(npc)
    if npc.Type == SATAN and not run.awake then
        -- the statue and his standing up stay the engine's
        if npc.State == WALK and (npc.MaxHitPoints or 0) > 0 then run.awake = true else return nil end
    end
    if npc.Type == FALLEN and frame - run.born < D.data.fallen.start then return true end
    checkRage(npc, run)
    if run.rage then npc:SetColor(Color(1, 0.65, 0.65, 1, 0.2, 0, 0), 2, 1, false, false) end
    if run.linkTo then
        if awayFromHome(npc, run) then
            idle(npc, run, frame)
            return true
        end
        hold(npc)
        if frame < run.linkUntil then return true end
        local name = run.linkTo
        run.linkTo = nil
        begin(npc, run, name, run.role)
    end
    if run.waitFor then
        -- the second Fallen: his turn comes once the first has fired
        idle(npc, run, frame)
        -- not before the first has finished his pattern, so the two never
        -- stack two patterns on the player
        local lead = live(run.waitFor.lead)
        local lr = lead and runs[GetPtrHash(lead)]
        if not lead or not lr or not (lr.pattern or lr.linkTo) then
            if not run.waitFor.at then run.waitFor.at = frame + D.data.fallen.partnerGap end
        end
        if run.waitFor.at and frame >= run.waitFor.at then
            local name = run.waitFor.name
            run.waitFor = nil
            begin(npc, run, name)
        else
            return true
        end
    end
    if not run.pattern then
        -- Satan lands first: a pattern begun mid-flight left him hanging in the
        -- air without collision, untouchable, and then jumped him home in one
        -- update when it ended (user reports 2026-12-03, "무적되던데", "텔포")
        if (run.forced == nil and (frame < run.restUntil or run.hold)) or awayFromHome(npc, run) then
            idle(npc, run, frame)
            return true
        end
        if npc.Type == FALLEN then
            local lead, partner, role = duoOf(npc)
            if lead then
                local lr, pr = runOf(lead), runOf(partner)
                lr.side, pr.side = -1, 1   -- they hover on two sides of the player
                if role == "partner" and run.forced == nil then
                    idle(npc, run, frame)
                    return true
                end
                if busy(pr) and run.forced == nil then idle(npc, run, frame); return true end
                if run.forced and D.data.fallen.joint[run.forced] then
                    local name = run.forced
                    run.forced = nil
                    lr.last = name
                    local a, b = jointRoles(lr)
                    start(lead, lr, name, a)
                    start(partner, pr, name, b)
                elseif run.forced then
                    local name = run.forced
                    run.forced = nil
                    start(lead, lr, name)
                    pr.waitFor = { name = name, lead = EntityPtr(lead) }
                else
                    startDuo(lead, partner, frame)
                end
                if not run.pattern then idle(npc, run, frame); return true end
            else
                start(npc, run, choose(FALLEN, run, false))
            end
        else
            start(npc, run, choose(SATAN, run, false))
        end
    end
    step(npc, run, frame)
    return true
end

-- ------------------------------------------------------------------ update and drawing
local function satanAttackFiring()
    -- a pattern of his that has fired keeps it going until it ends, so the
    -- gaps between waves (rain, walls, boxes) do not cut it
    for _, run in pairs(runs) do
        if run.pattern and run.firedBrimstone then return true end
    end
    for _, list in pairs(owned) do
        if list.satan then
            for _, ptr in ipairs(list) do
                local e = ptr.Ref
                if e and e:Exists() and e.Type == (EntityType and EntityType.ENTITY_LASER or 7) then return true end
            end
        end
    end
    return false
end

-- The engine sets the built-in loop's ambient volume to zero outside its own
-- attack. Separate IDs let Plunder play the same samples on its own timing.
local function megaBlastIds(sfx)
    if blastIds then return blastIds end
    blastIds = {}
    local missing = false
    for _, part in ipairs({ "start", "loop", "finish" }) do
        local name = D.data.satan.megaBlast[part]
        local id = Isaac.GetSoundIdByName and Isaac.GetSoundIdByName(name)
        if type(id) == "number" and id > 0 then
            blastIds[part] = id
            if type(sfx.Preload) == "function" then sfx:Preload(id) end
        else
            missing = true
        end
    end
    if missing then ConchBlessing.printError("Missing Plunder Mega Blast sounds. Restart the game to reload sounds.xml.") end
    return blastIds
end

local function stopBlastSounds(sfx)
    if blastIds then
        for _, id in pairs(blastIds) do
            if sfx:IsPlaying(id) then sfx:Stop(id) end
        end
    end
    blastVolume, blastLoopVolume = nil, nil
end

function D.stopBrimstoneSounds()
    if blastIds then stopBlastSounds(SFXManager()) end
    blastStartedAt = nil
end

local function updateBlastSound(frame)
    local firing = satanAttackFiring()
    if not (firing or blastStartedAt) then return end
    local starting = firing and blastStartedAt == nil
    if starting then blastStartedAt = frame end
    if not firing then blastStartedAt = nil end

    local audio = D.data.satan.megaBlast
    local volume = Sound.volume(audio.volume)
    if not firing or volume == 0 then
        if blastVolume then
            local sfx = SFXManager()
            stopBlastSounds(sfx)
            if not firing and volume > 0 and blastIds.finish then
                sfx:Play(blastIds.finish, volume, 0, false, 1)
            end
        end
        return
    end

    local sfx = SFXManager()
    local ids = megaBlastIds(sfx)
    if not (ids.start or ids.loop) then return end
    if starting then
        if ids.finish and sfx:IsPlaying(ids.finish) then sfx:Stop(ids.finish) end
        if ids.start then sfx:Play(ids.start, volume, 0, false, 1) end
    end
    local startPlaying = ids.start and (starting or sfx:IsPlaying(ids.start))
    if ids.loop then
        local volumeForLoop = volume
        if startPlaying then
            -- The original start sample is loudest at the attack's onset.
            local fade = math.max(0, math.min(1, (frame - blastStartedAt - audio.loopHold) / audio.loopFade))
            volumeForLoop = volume * (audio.loopIntro + (1 - audio.loopIntro) * fade)
        end
        if not sfx:IsPlaying(ids.loop) then
            sfx:Play(ids.loop, volumeForLoop, 0, true, 1)
        elseif volumeForLoop ~= blastLoopVolume then
            sfx:AdjustVolume(ids.loop, volumeForLoop)
        end
        blastLoopVolume = volumeForLoop
    end
    if blastVolume and volume ~= blastVolume and startPlaying then
        sfx:AdjustVolume(ids.start, volume)
    end
    blastVolume = volume
end

function D.update(frame)
    -- a guard that died takes his whole pattern with him
    for hash, run in pairs(runs) do
        if not live(run.ptr) then
            if run.kind == SATAN then D.stopBrimstoneSounds() end
            local dead = run.ptr and run.ptr.Ref
            if run.flight and dead and dead:Exists() then
                dead.SpriteOffset = run.flight.offset
                dead.EntityCollisionClass = run.flight.collision
            end
            dropGuard(hash, dead)
            runs[hash] = nil
        end
    end
    if #beams > 0 then
        local keep = {}
        for _, s in ipairs(beams) do
            local laser = live(s.ptr)
            laser = laser and laser:ToLaser()
            if laser then
                local age = frame - s.born
                if s.turns then
                    if s.native then
                        for _, turnStep in ipairs(s.turns) do
                            if turnStep.at == age and age > 0 then rotate(laser, turnStep.delta, turnStep.speed) end
                        end
                    else
                        laser.AngleDegrees = turnedAngle(s.start, s.turns, age)
                    end
                end
                if s.posAt then laser.Position = s.posAt(age) end
                if s.lengthAt then
                    -- a beam that shortens (the closing box); gone once nothing is left
                    local d = s.lengthAt(age)
                    if d <= 1 then
                        laser:Remove()
                    elseif type(laser.SetMaxDistance) == "function" then
                        laser:SetMaxDistance(d)
                    else
                        laser.MaxDistance = d
                    end
                end
                keep[#keep + 1] = s
            end
        end
        beams = keep
    end
    updateBlastSound(frame)
end

local function isReflectionPass()
    local room = Game():GetRoom()
    return RenderMode ~= nil and type(room.GetRenderMode) == "function"
        and room:GetRenderMode() == RenderMode.RENDER_WATER_REFLECT
end

function D.onRender()
    if #tells == 0 or isReflectionPass() then return end
    if pixel == nil then
        local ok, s = pcall(function()
            local sp = Sprite()
            sp:Load("gfx/effects/conch_upgrade_pixel.anm2", true)
            sp:Play("Idle", true)
            return sp
        end)
        pixel = ok and s or false
    end
    if not pixel then return end
    local frame = Game():GetFrameCount()
    local c = D.data.tellColor
    for _, t in ipairs(tells) do
        local length = t.length or reach(t.from, t.angle)
        local a = Isaac.WorldToScreen(t.from)
        local b = Isaac.WorldToScreen(t.from + Vector.FromAngle(t.angle) * length)
        local d = b - a
        local width = t.lock and D.data.lockWidth or D.data.tellWidth
        -- the 1-pixel sprite grows from its corner; start half the width to the
        -- side so the line is centred on the beam's way (lines the other way
        -- were a width off, the user's screenshot of a cross)
        local len = d:Length()
        if len > 0 then a = a - Vector(-d.Y / len, d.X / len) * (width / 2) end
        local alpha = t.lock and ((frame % 4 < 2) and 1 or 0.55) or (0.35 + 0.15 * math.sin((frame - t.born) * 0.3))
        pixel.Color = t.lock and Color(1, 0.85, 0.85, alpha, 0.4, 0, 0) or Color(c[1], c[2], c[3], alpha, 0, 0, 0)
        pixel.Scale = Vector(len, width)
        pixel.Rotation = t.angle
        pixel:Render(a)
    end
end

-- The fight is over (won, or the room left): every line, steered beam and mark goes.
function D.clear()
    D.stopBrimstoneSounds()
    muteUntil = -1
    for _, s in ipairs(beams) do
        local laser = s.ptr and s.ptr.Ref
        if laser and laser:Exists() then laser:Remove() end
    end
    for _, list in pairs(owned) do
        for _, ptr in ipairs(list) do
            local e = ptr.Ref
            if e and e:Exists() then e:Remove() end
        end
    end
    owned = {}
    for _, m in ipairs(marks) do
        local e = m.Ref
        if e and e:Exists() then e:Remove() end
    end
    runs, tells, beams, marks, soundFrame = {}, {}, {}, {}, {}
end

D._test = {
    bound = function() return bound end,
    runs = function() return runs end,
    tells = function() return tells end,
    beams = function() return beams end,
    force = function(npc, name) runOf(npc).forced = name end,
    hold = function(npc, on) runOf(npc).hold = on end,
    startFlight = function(npc, to) startFlight(npc, runOf(npc), to) end,
    reach = reach,
    turn = turn,
    fallen = FALLEN_PATTERNS,
    satan = SATAN_PATTERNS,
    scissorsLegs = scissorsLegs,
    diagonalFor = diagonalFor,
    spinTurns = spinTurns,
    pickVaried = pickVaried,
    partsOf = partsOf,
}

return D
