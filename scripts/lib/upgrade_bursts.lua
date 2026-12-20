-- Decisions: docs/systems/magic_conch_upgrades.md
-- Draw-only scenes. No tears, bombs, field records or changes to the room.
local Burst = {}
-- Numeric arrays shared with the standalone player via sync_upgrade_preview.py.
Burst.pulses = { 3, 31, 52, 67, 78, 86, 92, 96 }
Burst.speed = { 5.8, 6.9, 8.1, 9.5, 11.2, 13.3, 15.5, 18.5 }
Burst.beeps = { 73, 79, 85, 90, 94, 97 }
-- Offsets from the foot of the pedestal, in the preview's native pixels.
Burst.sites = {
    { -133,-74 }, { 135,34 }, { 126,-75 }, { -137,40 },
    { -143,-20 }, { 149,-23 }, { -76,-85 }, { 68,55 },
    { 75,-84 }, { -103,17 }, { 101,-5 }, { -84,-31 },
    { 50,22 }, { -45,-65 }, { 48,-57 }, { -44,8 }, { 0,0 }
}

local function round(x) return math.floor(x + 0.5) end
local function sat(x) return math.max(0, math.min(1, x)) end
local function smooth(x)
    x = sat(x)
    return x * x * (3 - 2 * x)
end
local function rgb(r, g, b) return { r/255, g/255, b/255 } end
local rim, blue, body, white = rgb(64,88,129), rgb(132,171,249), rgb(185,207,252), rgb(255,255,255)
local spark, ember, green = rgb(255,236,143), rgb(255,146,74), rgb(180,202,69)
local red, yellow = rgb(255,50,28), rgb(255,246,179)

-- The maximum distance from a chord to the true radius is r*(1-cos(pi/n)).
-- Keep that error below 0.36 native pixels, even on the largest final wave.
local circles = {}
for n = 16, 64, 8 do
    local chord = 2*math.sin(math.pi/n)
    local circle = { chord=chord, limit=0.36/(1-math.cos(math.pi/n)) }
    for i = 1, n do
        local a, b = (i-1)*2*math.pi/n, i*2*math.pi/n
        local x, y = math.cos(a), math.sin(a)
        local dx, dy = math.cos(b)-x, math.sin(b)-y
        circle[i] = { x=x, y=y, dx=dx, dy=dy, angle=math.deg(math.atan(dy, dx)),
            nx=dy/(2*chord), ny=-dx/(2*chord) }
    end
    circles[#circles+1] = circle
end

local function crest(s, api, x, y, age, index)
    local big = not index
    local length = big and 59 or (128 + 8*(index-1)) / Burst.speed[index]
    if age < 0 or age >= length then return end
    local u = age / length
    local r = big and 19+age*4.65 or 10+age*Burst.speed[index]
    local w = (big and 13+7*u or 3+math.floor((index-1)*0.4)+2*u)
    local fade = big and 0.8 or 0.52
    local opacity = 1-smooth((u-fade)/(1-fade))
    if not big then opacity = opacity * 0.86 * (1-smooth((s.frame-s.impact+2)/2)) end
    local circle = circles[#circles]
    for _, candidate in ipairs(circles) do
        if r <= candidate.limit then circle = candidate; break end
    end
    api.stroke(s, x, y, r, w+3, rim, 0.65*opacity, circle)
    api.stroke(s, x, y, r, w+1, blue, 0.9*opacity, circle)
    api.stroke(s, x, y, r, w*0.78, body, opacity, circle)
    api.stroke(s, x, y, r, w*0.36, white, 0.98*opacity, circle)
    api.sample(s, big and "waveFinal" or "wave"..index, r)
    if big and age < 54 then
        for n = 0, 47 do
            local d, a = r - (n%5+1)*3-4, 2.4*n
            if d >= 16 then
                api.rect(s, x+math.cos(a)*d, y+math.sin(a)*d, n%2+1, 2, n%2 == 1 and body or white, opacity*0.8)
            end
        end
    end
end

function Burst.wave(s, api, x, y)
    local age, size = s.frame-s.impact, 1
    if age < 0 then
        for j, start in ipairs(Burst.pulses) do
            local d = s.frame-start
            crest(s, api, x, y, d, j)
            if d >= 0 and d < 6 then size = math.max(size, 1+(1-d/6)*(0.08+0.012*(j-1))) end
        end
        local dark = smooth((age+10)/9)
        if dark > 0 then api.veil(s, { 8/255, 14/255, 32/255 }, 0.22*dark) end
        size = size-0.21*dark
    else
        if age < 6 then api.veil(s, { 193/255, 224/255, 1 }, 0.18*(1-age/6)) end
        crest(s, api, x, y, age)
        size = 1+0.3*(1-smooth(age/9))
    end
    size = round(size*16)/16
    api.item(s, age >= 0, x, y, size, size, api.color(1,1,1,1))
end

-- Shrink only out-of-room destinations. Keep every landing independent of
-- the item's floating animation and the camera. The last slot is the pedestal.
function Burst.prepare(s)
    local room, pos = Game():GetRoom(), s.pos
    s.mineSites = {}
    for i, offset in ipairs(Burst.sites) do
        local dx, dy = offset[1], offset[2]
        if i < #Burst.sites and room.IsPositionInRoom then
            local factor = 1
            while factor > 0.1 and not room:IsPositionInRoom(
                Vector(pos.X+dx*factor/0.65, pos.Y+(dy*factor+10)/0.65), 8) do
                factor = factor - 0.1
            end
            dx, dy = round(dx*factor), round(dy*factor)
        end
        s.mineSites[i] = { dx, dy }
    end
end

local function explosion(s, api, x, y, age, scale)
    local sprite = s.assets.explosion
    -- Every blast in this pass has the same age and uses the same vanilla sprite.
    if s.blastAge ~= age then sprite:SetFrame("Explosion", age); s.blastAge = age end
    api.render(sprite, x, y, scale)
    for k = 0, 8 do
        if age >= 11 then break end
        local a, r = k*2.4, scale*(11+age*(3+k%3))
        api.rect(s, x+math.cos(a)*r, y-16*scale+math.sin(a)*r*0.66-age+0.08*age*age,
            2, 2, k%2 == 1 and spark or ember, 1-age/11)
    end
end

local function flashing(i, f, age, last)
    if not last then return f >= 57 or (age+3*(i-1))%23 < 3 end
    if f < 65 then return age%6 < 2 end
    for _, start in ipairs(Burst.beeps) do if f == start or f == start+1 then return true end end
    return false
end

local function showMine(s, api, i, x, y, tx, ty)
    local last, f = i == #s.mineSites, s.frame
    local age, bang = f-(11+i*2), last and s.impact or 65
    if age < -10 or f >= bang+19 then return end
    if f >= bang then
        explosion(s, api, tx, ty, f-bang, last and 1.16 or 0.43)
        return "blast", tx, ty
    end
    local u = sat(1+age/10)
    local mx, gy = round(x+(tx-x)*u), round(y+(ty-y)*u)
    local my = gy-round(128*u*(1-u))
    -- A vertical throw still spins. Once landed even the blinking dud keeps
    -- exactly the same pivot until its own blast, including the change frame.
    local spin = (1-u)*(tx < x and 3.3 or -3.3)
    local scale = last and 1.35 or 1
    local lit = flashing(i, f, age, last)
    local prefix = last and "Dud" or ""
    local sprite = s.assets.mine
    if age < 0 then sprite:SetFrame(prefix.."Fall", 0)
    elseif age < 8 then sprite:SetFrame(prefix.."Land", age)
    else sprite:SetFrame(prefix.."Idle", lit and 0 or 4) end
    api.rect(s, mx-7*scale, gy, 15*scale, 2, { 0.11,0.09,0.06 }, 0.22+0.23*u)
    api.render(sprite, mx, my, scale, scale, nil, math.deg(spin))
    if age >= 6 and lit then
        api.rect(s, mx-scale, my-6*scale, 4*scale, 2*scale, red, 1)
        api.rect(s, mx, my-6*scale, 2*scale, scale, yellow, 1)
    end
    if age >= 0 and age < 6 then
        for sign = -1, 1, 2 do
            api.rect(s, mx+sign*(8+age), my-3*math.sin(age*math.pi/5), 2, 2, green, 0.9-age*0.14)
        end
    end
    return age < 0 and "fall" or "land", mx, my
end

function Burst.mines(s, api, x, y, pos)
    local f, age = s.frame, s.frame-s.impact
    local ax, ay = round(pos.X), round(pos.Y)+10
    local size = age >= 0 and 1+0.3*(1-smooth(age/9)) or (f >= 3 and f < 36 and f%2 == 0 and 1.08 or 1)
    size = round(16*size)/16
    api.item(s, age >= 0, x, y, size, size, api.color(1,1,1,1))
    -- All seventeen mines share a fixed-layout sheet, including the dud.
    if f >= 3 and f < s.impact and ConchBlessing.AprilFools then
        ConchBlessing.AprilFools.Apply(s.assets.mine)
    end
    local count, blasts = 0, 0
    for i, offset in ipairs(s.mineSites) do
        local phase, mx, my = showMine(s, api, i, x, y, ax+offset[1], ay+offset[2])
        if phase then
            if phase == "blast" then blasts = blasts+1 else count = count+1 end
            if i == #s.mineSites then
                api.sample(s, "lastMine", { phase=phase, x=mx-ax, y=my-ay })
            end
        end
    end
    api.sample(s, "mines", count)
    api.sample(s, "explosions", blasts)
end
return Burst
