local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- What is seen before Job's Blessing uses the R Key (user design 2026-12-08):
-- the game slows down and stops, everything but the area round the holder
-- darkens, light comes down, a halo descends and stops over their head, and
-- both rise together. Only then does jobs_blessing.lua use the key.
--
-- REPENTOGON's MC_PRE_UPDATE cancels an update by returning true: a growing
-- share of them while time slows down, then every one. Rendering goes on, so
-- the scene runs on render frames (60 a second), held while the pause menu is
-- open. Nobody is hurt, and no key is ever withheld (user request 2026-12-08).
-- Everything is drawn; nothing is spawned.
-- From the dark on the holder's own draw is held back
-- (MC_PRE_PLAYER_RENDER) and made once over the dark with the engine's
-- Entity:Render, so costumes and poses are the game's and they can rise. Their
-- knife, laser or effect would stay behind, so it is hidden as the light comes.
-- The game is never left standing: an error, or updates cancelled with no
-- render frame between them, ends the scene in "done", where updates run again.
local Sound = require("scripts.lib.sound_volume")
local Scene = {}

Scene.PHASES = { "slow", "hush", "dark", "light", "halo", "rest", "rise", "fade" }
Scene.data = { -- render frames
    slow = 300, -- 5 seconds of slowing down (user request 2026-12-15; it was 3.5)
    hush = 20,
    dark = 60,
    light = 60,
    halo = 90,
    rest = 36,
    rise = 120,
    fade = 30,
}
Scene.jump = 60         -- a longer step in one update is a teleport and stays whole
Scene.stallLimit = 900  -- updates cancelled in a row with no render frame
Scene.leaveFrames = 180 -- render frames the dark stays after the key if no new room comes

local VEIL, DARK = { 5 / 255, 5 / 255, 13 / 255 }, 0.95
local HOLE, HOLE_UP, HOLE_WIDE = 80, 14, 2.6 -- half the spotlight art, its height over the feet, its first scale
local BEAM_TALL = 222                        -- the light art's height above its foot
local BEAMS = { { 0.9, 0.34 }, { 0.5, 0.36 } } -- a wide shaft and its core: width, alpha
local HALO_UP, GLOW_UP = 5, 34               -- over the costume's own place (clear of the head); the glow over that
local RISE_PAST = 14                         -- beyond the top of the screen

local scene   -- { ref, at, clock, acc, stalled, phase, progress, leaving, music, drawing, hidden, rows, places, updates, ran, paused, waiting }
local broken  -- an error in a scene: no more of them this session
local sprites = {}

local function callbackId(name)
    local id = ModCallbacks and ModCallbacks[name]
    return type(id) == "number" and id or nil
end
local preUpdate, hudRender = callbackId("MC_PRE_UPDATE"), callbackId("MC_POST_HUD_RENDER")
local preRender = callbackId("MC_PRE_RENDER")
local playerRender = callbackId("MC_PRE_PLAYER_RENDER")

-- Not Game:IsPaused, which is also true inside MC_PRE_UPDATE and on every render
-- frame after a cancelled update (measured 2026-12-08).
local function menuOpen()
    return type(PauseMenu) == "table" and PauseMenu.GetState() ~= PauseMenuStates.CLOSED
end

local function owner() return scene and scene.ref.Ref and scene.ref.Ref:ToPlayer() end

-- ------------------------------------------------------------------ sound
local CUES = {
    light = "SOUND_CHOIR_UNLOCK",
    rest = "SOUND_HOLY",
    rise = "SOUND_HEAVENS_DOOR_ENTER",
}

local function music(fn)
    if type(MusicManager) ~= "nil" then pcall(function() fn(MusicManager()) end) end
end

local function resumeMusic()
    if not scene or not scene.music then return end
    scene.music = nil
    music(function(m) m:Resume() end)
    music(function(m) m:ResetPitch() end)
end

-- What is fixed to the holder: their knives, lasers and effects.
local function hideAttached()
    local mine = owner()
    if not mine then return end
    scene.hidden = {}
    for _, entity in ipairs(Isaac.GetRoomEntities()) do
        local kind = entity.Type
        if kind == EntityType.ENTITY_LASER or kind == EntityType.ENTITY_KNIFE or kind == EntityType.ENTITY_EFFECT then
            local parent = entity.Parent
            if entity.Visible and parent and GetPtrHash(parent) == GetPtrHash(mine) then
                entity.Visible = false
                scene.hidden[#scene.hidden + 1] = EntityPtr(entity)
            end
        end
    end
end

local function showAttached()
    for _, ref in ipairs(scene.hidden or {}) do
        if ref.Ref then ref.Ref.Visible = true end
    end
end

-- ------------------------------------------------------------------ slowing down
-- Time itself runs slower: whole updates are left out, so fuses, explosions,
-- grids, fire delay and every timer slow down alike. `acc` is the slowed time
-- in updates and `updates` how many have run; an update runs as soon as the
-- slowed time could pass the last one before the next chance (the engine gives
-- one every second render frame), so everything is always shown somewhere on
-- its way through its last three places and glides. It has no velocity then
-- (the engine draws ahead by it), and stands where the engine put it again
-- before the next update. Should an update come late, it goes on past its
-- newest place along its velocity for up to one more, instead of standing.
--
-- The engine puts back, just before it offers each update, every place a
-- render frame without an update gave an entity (measured 2026-12-14 with
-- `cb test jobs_blessing sword`: set to 580.2 after a frame, 576.7 again as
-- the next update was offered). An update that runs is put back anyway; one
-- the scene leaves out would leave the entity a frame behind and then jump
-- (the stutter the user saw), so the glide is shown again when one is left
-- out.
local function pace() return (1 + math.cos(math.pi * scene.progress)) / 2 end

-- The camera moves on every render frame, toward where the players are; in an
-- update they stand where the engine put them, a step ahead of where they
-- are shown, so it ran ahead after each update and back after each frame
-- without one (measured 2026-12-14 in a room wider than the screen, `cb test
-- jobs_blessing slow_camera`: +3 to +7 pixels, then -0.5 to -2.5; telling it
-- to look at where they are shown, SetFocusPosition, changed nothing). So the
-- scene holds the camera itself from its first frame to its last: just
-- before each frame is drawn it is put where a smooth follow of the players,
-- as they are shown, has brought it, starting from where the engine had it
-- and as fast as it was moving (over its first two frames, an update and a
-- frame between, so the engine's step back and forth evens out). In a new
-- room it starts over from the engine's camera there. Putting the camera
-- just before a frame is drawn moves that frame only; the engine's own camera
-- goes on as before and has it back as soon as the scene lets go.
Scene.cameraMode = "snap" -- "none" leaves the camera to the engine (for the bench)
Scene.cameraLag = 18      -- render frames the follow takes to settle (critically damped)

local function camera()
    local room = Game():GetRoom()
    local cam = type(room.GetCamera) == "function" and room:GetCamera()
    return cam and type(cam.SnapToPosition) == "function" and cam or nil
end

-- The room position at the middle of the screen, the one SnapToPosition takes
-- (measured 2026-12-15, `cb test jobs_blessing camera_probe`: asked 40
-- further right, the middle moved 40 and the scroll 26). Worked out from two
-- WorldToScreen points: ScreenToWorld answered differently before and after
-- a frame was drawn (90 apart), while the camera stood still.
local function screenCenter()
    if type(Isaac.WorldToScreen) ~= "function" or type(Isaac.GetScreenWidth) ~= "function" then return nil end
    local o = Isaac.WorldToScreen(Vector(0, 0))
    local ax = (Isaac.WorldToScreen(Vector(100, 0)).X - o.X) / 100
    local ay = (Isaac.WorldToScreen(Vector(0, 100)).Y - o.Y) / 100
    if ax == 0 or ay == 0 then return nil end
    return Vector((Isaac.GetScreenWidth() / 2 - o.X) / ax, (Isaac.GetScreenHeight() / 2 - o.Y) / ay)
end

local function focus()
    local game, x, y, n = Game(), 0, 0, 0
    for i = 0, game:GetNumPlayers() - 1 do
        local player = game:GetPlayer(i)
        if player and player:Exists() and not player:IsDead() then
            x, y, n = x + player.Position.X, y + player.Position.Y, n + 1
        end
    end
    if n == 0 then return nil end
    return x / n, y / n
end

-- One axis of a critically damped follow (Unity's SmoothDamp), one frame long.
local function follow(at, speed, target)
    local omega = 2 / Scene.cameraLag
    local e = 1 / (1 + omega + 0.48 * omega * omega + 0.235 * omega * omega * omega)
    local change = at - target
    local temp = speed + omega * change
    return target + (change + temp) * e, (speed - omega * temp) * e
end

local showOffsets -- with show(), below

function Scene.onPreRender()
    if scene and scene.phase == "slow" and showOffsets then showOffsets() end
    if not scene or Scene.cameraMode ~= "snap" or scene.leaving then return end
    local cam, here = camera(), screenCenter()
    if not cam or not here then return end
    local c = scene.cam
    if not c then
        -- Two frames watched, then taken over where the engine had it and
        -- as fast as it went over them.
        local seen = scene.camSeen or {}
        scene.camSeen = seen
        seen[#seen + 1] = { here.X, here.Y }
        if #seen < 3 then return end
        c = { here.X, here.Y, (here.X - seen[1][1]) / 2, (here.Y - seen[1][2]) / 2 }
        scene.cam, scene.camSeen = c, nil
    elseif scene.phase == "slow" then
        local fx, fy = focus()
        if fx then
            c[1], c[3] = follow(c[1], c[3], fx)
            c[2], c[4] = follow(c[2], c[4], fy)
        end
    end
    cam:SnapToPosition(Vector(c[1], c[2]))
end

-- A part's place `part` of the way through its last three places (0 to 2).
local function through3(at, part)
    local i = part < 1 and 1 or 3
    local share = part < 1 and part or part - 1
    return at[i] + (at[i + 2] - at[i]) * share, at[i + 1] + (at[i + 3] - at[i + 1]) * share
end

local function partNow() return math.max(0, math.min(3, scene.acc - scene.updates + 2)) end

-- The height a tear or a shot is drawn at (its PositionOffset, which changes
-- only in updates) glides the same way; past its newest it goes on by its
-- last step, having no velocity of its own. The engine sets it back on every
-- frame without an update, just before drawing (measured 2026-12-15, `cb test
-- jobs_blessing slow_entities`: what the scene set after one frame was the
-- engine's own value again by MC_PRE_RENDER), so it is set there too.
showOffsets = function()
    local part = partNow()
    for _, row in ipairs(scene.rows) do
        local entity, off = row.ref.Ref, row.off
        if entity and off then
            if part <= 2 then
                entity.PositionOffset = Vector(through3(off, part))
            else
                entity.PositionOffset = Vector(off[5] + (off[5] - off[3]) * (part - 2), off[6] + (off[6] - off[4]) * (part - 2))
            end
        end
    end
end

local function show()
    local part = partNow()
    for _, row in ipairs(scene.rows) do
        local entity, at = row.ref.Ref, row.at
        if entity then
            local x, y
            if part <= 2 then
                x, y = through3(at, part)
            else
                x, y = at[5] + row.vx * (part - 2), at[6] + row.vy * (part - 2)
            end
            entity.Position = Vector(x, y)
            entity.Velocity = Vector(0, 0)
        end
    end
    showOffsets()
end

local function putBack()
    for _, row in ipairs(scene.rows) do
        local entity = row.ref.Ref
        if entity then
            entity.Position, entity.Velocity = Vector(row.at[5], row.at[6]), Vector(row.vx, row.vy)
            if row.off then entity.PositionOffset = Vector(row.off[5], row.off[6]) end
        end
    end
    scene.rows = {}
end

-- The last three of a part, the newest last; a longer step than `Scene.jump`
-- starts it over.
local function shift(at, x, y)
    if at and (x - at[5]) ^ 2 + (y - at[6]) ^ 2 < Scene.jump ^ 2 then return { at[3], at[4], at[5], at[6], x, y } end
    return { x, y, x, y, x, y }
end

function Scene.onPostUpdate()
    if not scene or scene.phase ~= "slow" then return end
    scene.updates = scene.updates + 1
    if scene.waiting then scene.acc = scene.updates end
    local rows, places = {}, {}
    for _, entity in ipairs(Isaac.GetRoomEntities()) do
        local hash, now, velocity, po = GetPtrHash(entity), entity.Position, entity.Velocity, entity.PositionOffset
        local x, y, was = now.X, now.Y, scene.places[hash]
        local at = shift(was and was.at, x, y)
        local off = po and shift(was and was.off, po.X, po.Y)
        places[hash] = { at = at, off = off }
        local offMoved = off and (off[1] ~= po.X or off[2] ~= po.Y)
        if at[1] ~= x or at[2] ~= y or velocity.X ~= 0 or velocity.Y ~= 0 or offMoved then
            rows[#rows + 1] = { ref = EntityPtr(entity), at = at, vx = velocity.X, vy = velocity.Y, off = offMoved and off or nil }
        end
    end
    scene.rows, scene.places = rows, places
    show()
end

local function enter(phase)
    if phase == "slow" then
        scene.music = true
        music(function(m) m:PitchSlide(0.4) end)
    elseif phase == "hush" then
        music(function(m) m:Pause() end)
    elseif phase == "light" then
        hideAttached()
    end
    local id = CUES[phase] and SoundEffect and SoundEffect[CUES[phase]]
    if id then SFXManager():Play(id, Sound.volume(1)) end
end

-- ------------------------------------------------------------------ the clock
local function setPhase()
    local left = scene.clock
    local name, progress = "done", 1
    for _, phase in ipairs(Scene.PHASES) do
        local frames = Scene.data[phase]
        if left < frames then
            name, progress = phase, left / frames
            break
        end
        left = left - frames
    end
    local changed = name ~= scene.phase
    scene.phase, scene.progress = name, progress
    if changed then enter(name) end
end

local function toDone()
    scene.clock = 0
    for _, phase in ipairs(Scene.PHASES) do scene.clock = scene.clock + Scene.data[phase] end
    scene.phase, scene.progress = "done", 1
end

function Scene.start(player)
    if not preUpdate or not playerRender or broken or scene then return false end
    scene = { ref = EntityPtr(player), at = { 0, 0 }, clock = 0, acc = 0, stalled = 0, rows = {}, places = {}, updates = -1 }
    setPhase()
    return true
end

-- Someone's scene; with a player, theirs and the key not used yet.
function Scene.running(player)
    if not scene then return false end
    if not player then return true end
    local mine = owner()
    return mine ~= nil and not scene.leaving and GetPtrHash(mine) == GetPtrHash(player)
end

function Scene.done(player) return Scene.running(player) and scene.phase == "done" end

function Scene.phase()
    if scene then return scene.phase, scene.progress end
    return nil
end

-- The key is being used: the dark stays until the run starts over.
function Scene.close()
    if not scene then return end
    resumeMusic()
    scene.leaving = 0
end

function Scene.stop()
    if not scene then return end
    resumeMusic()
    putBack()
    showAttached()
    scene = nil
end

local function fail(err)
    broken = true
    ConchBlessing.printError("Job's Blessing: the scene before the R Key stopped: " .. tostring(err))
    if scene then toDone() end
end

-- The engine opens its pause menu in the very update that sees the key, so
-- that update runs even while the game stands still.
function Scene.pausePressed()
    local game = Game()
    for i = 0, game:GetNumPlayers() - 1 do
        if Input.IsActionTriggered(ButtonAction.ACTION_PAUSE, game:GetPlayer(i).ControllerIndex) then return true end
    end
    return Input.IsActionTriggered(ButtonAction.ACTION_PAUSE, 0)
end

function Scene.onPreUpdate()
    if not scene then return nil end
    local due = scene.phase == "slow" and (scene.waiting or scene.acc + pace() > scene.updates)
    scene.ran = due or scene.phase == "done" or menuOpen() or Scene.pausePressed()
    if scene.ran then
        if scene.phase == "slow" or scene.phase == "done" then putBack() end
        return nil
    end
    scene.stalled = scene.stalled + 1
    if scene.stalled > Scene.stallLimit then
        fail("no render frame came")
        return nil
    end
    if scene.phase == "slow" then show() end
    return true
end

-- How far the holder has risen, on the screen.
local function risen(feetY)
    if scene.phase == "rise" then return (feetY + RISE_PAST) * scene.progress ^ 2 end
    return (scene.phase == "fade" or scene.phase == "done") and feetY + RISE_PAST or 0
end

-- ------------------------------------------------------------------ drawing
local function sprite(key, path, animation)
    if not sprites[key] then
        local s = Sprite()
        s:Load(path, true)
        s:SetFrame(animation, 0)
        sprites[key] = s
    end
    return sprites[key]
end

local function draw(s, x, y, sx, sy, r, g, b, a)
    s.Scale = Vector(sx, sy)
    s.Color = Color(r, g, b, a, 0, 0, 0)
    s:Render(Vector(x, y))
end

local function smooth(p) return p * p * (3 - 2 * p) end

-- 0 before `phase`, its eased progress in it, 1 after it.
local function through(phase)
    for _, name in ipairs(Scene.PHASES) do
        if name == scene.phase then return name == phase and smooth(scene.progress) or 0 end
        if name == phase then return 1 end
    end
    return 1
end

local function drawVeil(width, height, x, y, dark, fade)
    local pixel = sprite("pixel", "gfx/effects/conch_upgrade_pixel.anm2", "Idle")
    local r, g, b, a = VEIL[1], VEIL[2], VEIL[3], DARK * dark
    local half = math.floor(HOLE * (HOLE_WIDE + (1 - HOLE_WIDE) * dark) + 0.5)
    local left, top = math.floor(x) - half, math.floor(y) - HOLE_UP - half
    local function fill(x1, y1, x2, y2, alpha)
        x1, y1, x2, y2 = math.max(0, x1), math.max(0, y1), math.min(width, x2), math.min(height, y2)
        if x2 > x1 and y2 > y1 then draw(pixel, x1, y1, x2 - x1, y2 - y1, r, g, b, alpha) end
    end
    fill(0, 0, width, top, a)
    fill(0, top + 2 * half, width, height, a)
    fill(0, top, left, top + 2 * half, a)
    fill(left + 2 * half, top, width, top + 2 * half, a)
    local hole = sprite("hole", "gfx/effects/conch_upgrade_spotlight.anm2", "Idle")
    draw(hole, left + half, top + half, half / HOLE, half / HOLE, r, g, b, a)
    if fade > 0 then fill(0, 0, width, height, fade) end
end

local function drawLight(x, y, light, fade)
    local a = (1 - fade) * math.min(1, light * 3)
    if a <= 0 then return end
    local foot = (y + 6) * light
    local beam = sprite("beam", "gfx/effects/conch_jobs_light.anm2", "Beam")
    for _, part in ipairs(BEAMS) do
        draw(beam, x, foot, part[1], math.max(1, (foot + 20) / BEAM_TALL), 1, 0.88, 0.72, part[2] * a)
    end
    -- Motes drift up in it once it has landed.
    if light < 1 then return end
    local pixel = sprite("pixel", "gfx/effects/conch_upgrade_pixel.anm2", "Idle")
    for i = 1, 14 do
        local way = (scene.clock * (0.25 + (i * 7 % 5) * 0.07) + i * 37) % (y + 6)
        local side = math.sin(i * 2.4 + scene.clock * 0.02) * (12 + i * 5 % 22)
        local size = i % 3 == 0 and 2 or 1
        local shine = math.min(1, way / 24) * (0.55 + 0.35 * math.sin(i + scene.clock * 0.09))
        draw(pixel, math.floor(x + side), math.floor(y - way), size, size, 1, 0.97, 0.78, shine * a)
    end
end

local function drawHolder(player, up)
    scene.drawing = true
    local ok, err = pcall(function() player:Render(Vector(scene.at[1], scene.at[2] - up)) end)
    scene.drawing = nil
    if not ok then error(err, 0) end
end

local function covered() return scene and scene.phase ~= "slow" and scene.phase ~= "hush" end

-- The engine's own draw of the holder: its offset (a scrolling room's) is kept.
function Scene.onPlayerRender(_, player, offset)
    if not covered() or scene.drawing then return nil end
    local mine = owner()
    if not mine or GetPtrHash(mine) ~= GetPtrHash(player) then return nil end
    if Game():GetRoom():GetRenderMode() ~= RenderMode.RENDER_WATER_REFLECT then scene.at = { offset.X, offset.Y } end
    return false
end

local function drawHalo(player, x, y, feetY)
    local drop = 0
    if scene.phase == "halo" then drop = (feetY + 8) * (1 - scene.progress) ^ 3 end
    local size = player.SpriteScale
    local flash = scene.phase == "rest" and math.sin(math.pi * scene.progress) or 0
    local glow = sprite("glow", "gfx/effects/conch_jobs_light.anm2", "Glow")
    local top, wide = y - drop - HALO_UP, (26 + 8 * flash) / 66
    draw(glow, x, top - GLOW_UP * size.Y, wide, wide, 1, 0.92, 0.55, 0.45 + 0.5 * flash)
    local halo = sprite("halo", "gfx/characters/101_the halo.anm2", "HeadDown")
    draw(halo, x, top, size.X, size.Y, 1, 1, 1, 1)
end

local function drawAll()
    local player = owner()
    if not player or not covered() then return end
    local width, height = Isaac.GetScreenWidth(), Isaac.GetScreenHeight()
    local feet = Isaac.WorldToScreen(player.Position)
    local fade = through("fade")
    drawVeil(width, height, feet.X, feet.Y, through("dark"), fade)
    if fade >= 1 then return end
    drawLight(feet.X, feet.Y, through("light"), fade)
    if scene.phase == "fade" then return end
    local up, own = risen(feet.Y), player.SpriteOffset
    drawHolder(player, up)
    if scene.phase ~= "dark" and scene.phase ~= "light" then
        drawHalo(player, feet.X + own.X, feet.Y + own.Y - up, feet.Y)
    end
end

function Scene.onDraw()
    if not scene then return end
    local ok, err = pcall(drawAll)
    if not ok and not broken then fail(err) end
end

local function hudShown() return hudRender and Game():GetHUD():IsVisible() end

local function frame()
    local player = owner()
    if not player or player:IsDead() then
        Scene.stop()
        return
    end
    scene.stalled = 0
    if menuOpen() then return end
    if scene.phase == "slow" then
        -- A room transition holds it too (IsPaused is right after an update
        -- that ran), and an item held up or a fall through a trapdoor goes on
        -- at full speed to its end before everything stops.
        if scene.ran then scene.paused = Game():IsPaused() end
        scene.waiting = scene.paused or scene.clock + 1 >= Scene.data.slow
            and not (player:IsItemQueueEmpty() and player:IsExtraAnimationFinished())
        if scene.waiting then return end
        scene.acc = scene.acc + pace() / 2 -- two render frames to an update
        show()
    end
    if scene.leaving then
        scene.leaving = scene.leaving + 1
        if scene.leaving > Scene.leaveFrames then Scene.stop() end
        return
    end
    if scene.phase ~= "done" then
        scene.clock = scene.clock + 1
        setPhase()
    end
end

function Scene.onRender()
    if not scene then return end
    local ok, err = pcall(frame)
    if not ok and not broken then fail(err) end
    if scene and not hudShown() then Scene.onDraw() end
end

-- ------------------------------------------------------------------ the players
function Scene.onDamage(_, entity)
    if scene and entity and entity:ToPlayer() then return false end
    return nil
end

-- Walking out while the world slows down does not stop it.
function Scene.onNewRoom()
    if scene and scene.phase == "slow" then
        scene.rows, scene.places, scene.cam, scene.camSeen = {}, {}, nil, nil
    else
        Scene.stop()
    end
end
Scene.onGameStarted = function() Scene.stop() end
Scene.onGameExit = function() Scene.stop() end
function Scene.unload(_, mod)
    if mod == ConchBlessing or mod == ConchBlessing.originalMod then Scene.stop() end
end

-- Test hooks: the scene's own clock (dev benches read it each frame).
Scene._test = {
    state = function() return scene end,
}

if preUpdate and playerRender then
    local priority = rawget(_G, "CallbackPriority")
    local first, late = priority and priority.IMPORTANT or -200, priority and priority.LATE or 100
    ConchBlessing:AddPriorityCallback(preUpdate, late, function() return Scene.onPreUpdate() end)
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_POST_RENDER, late, function() Scene.onRender() end)
    if preRender then ConchBlessing:AddPriorityCallback(preRender, late, function() Scene.onPreRender() end) end
    if hudRender then
        -- Over the HUD, so it darkens too.
        ConchBlessing:AddPriorityCallback(hudRender, late, function()
            if scene and hudShown() then Scene.onDraw() end
        end)
    end
    ConchBlessing:AddPriorityCallback(playerRender, first, Scene.onPlayerRender)
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_ENTITY_TAKE_DMG, first, Scene.onDamage, EntityType.ENTITY_PLAYER)
    ConchBlessing:AddPriorityCallback(ModCallbacks.MC_POST_UPDATE, late, Scene.onPostUpdate)
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_NEW_ROOM, Scene.onNewRoom)
    ConchBlessing:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, Scene.onGameStarted)
    ConchBlessing:AddCallback(ModCallbacks.MC_PRE_GAME_EXIT, Scene.onGameExit)
    if ModCallbacks.MC_PRE_MOD_UNLOAD then
        ConchBlessing:AddCallback(ModCallbacks.MC_PRE_MOD_UNLOAD, Scene.unload)
    end
end

return Scene
