-- A LOOK is a request for visual review, never a gameplay assertion.
-- The matching frames in a game-window recording carry the same serial
-- as the log. This survives restarts, duplicate video frames and slow loads.
local V = {}
-- Different reloads should not silently accept an old recording that
-- happened to contain the same number of scenes.
local serial = type(Isaac.GetTime) == "function" and math.floor(Isaac.GetTime()) % 65535 or 0

function V.prepare(run)
    local section, previous
    for _,op in ipairs(run.ops) do
        if op.kind == "section" then
            previous, section = section, op
            -- Older cases repeat their title at the end to describe an
            -- animation. Start the recording at the original section.
            if op.look and previous and previous.title == op.title and previous.hasTime and not previous.look then
                previous.look, op.look = op.look, nil
            end
        elseif op.kind == "wait" or op.kind == "until" then
            if section then section.hasTime = true end
        elseif op.kind == "note" and type(op.label) == "string" and op.label:lower():match("^look%f[%A]") then
            op.visual = true
            if section then section.visual = true else run.visualIntro = true end
        end
    end
    for _,op in ipairs(run.ops) do
        -- A synchronous check (e.g. an EID string lookup) never displays
        -- that screen. Keep the criterion for a separate manual check.
        if op.kind == "section" and op.look and not op.hasTime then
            op.manual, op.look = op.look, nil
        end
    end
end

local function open(run, title, out)
    serial = serial % 65535 + 1
    run.visual = { id = serial, frames = 0 }
    run.results.visual = (run.results.visual or 0) + 1
    out(run.def, ("   VISUAL %d BEGIN %s | %s"):format(serial,run.def.command,title))
end

function V.close(run, out)
    local v = run.visual
    if not v then return end
    out(run.def, ("   VISUAL %d END frames=%d"):format(v.id,v.frames))
    run.visual = nil
end

function V.section(run, op, out)
    V.close(run,out)
    if op.visual or op.look then open(run,op.title,out) end
    if op.look then out(run.def, "   LOOK: " .. op.look) end
    if op.manual then
        run.results.manual = (run.results.manual or 0) + 1
        out(run.def, "   MANUAL (no rendered interval): " .. op.manual)
    end
end

function V.note(run, op, detail, out)
    if op.visual then out(run.def, "   LOOK: " .. op.label .. " " .. tostring(detail)) end
end

local function draw(v)
    if not v.pixel then
        local pixel = Sprite()
        pixel:Load("gfx/effects/conch_upgrade_pixel.anm2", true)
        pixel:SetFrame("Idle", 0)
        pixel.Scale = Vector(7, 6)
        v.pixel, v.one, v.zero = pixel, Color(1,0,1,1), Color(0,1,0,1)
    end
    -- The first 24 cells use the same layout as the water probe, with a
    -- distinct signature. The low byte distinguishes repeated captures.
    local code = 0xB6000000 | ((v.id & 65535) << 8) | (v.frames & 255)
    for i = 0,31 do
        v.pixel.Color = code & (1 << (31-i)) ~= 0 and v.one or v.zero
        v.pixel:Render(Vector(12 + i * 7, 9))
    end
    v.frames = v.frames + 1
end

function V.begin(run, out)
    if run.visualIntro then open(run,run.section,out) end
end

function V.render(run, out)
    local v = run.visual
    if not v or v.error or run.finished then return end
    local ok,err = pcall(draw,v)
    if not ok then
        v.error = true
        out(run.def, ("   VISUAL %d UNAVAILABLE %s"):format(v.id,tostring(err)))
    end
end

return V
