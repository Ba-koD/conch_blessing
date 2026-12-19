local require = ConchBlessingRequire or require -- reloadable loader, see main.lua
-- Decisions: docs/items/mjolnir.md, docs/items/wave.md
local Provenance = require("scripts.lib.damage_provenance")
local S = {}

-- Store each bit of the crest where the hammer actually passed. Older
-- points move radially away from their own origin, even after release.
local function point(row, x, y, radius, angle, born)
    local radians = math.rad(angle)
    row.points[#row.points+1] = { x=x, y=y, radius=radius, dx=math.cos(radians), dy=math.sin(radians),
        born=born, angle=angle }
end

function S.emit(st, key, origin, angle, radius, frame, profile)
    st.spiralHeads = st.spiralHeads or {}
    local row = st.spiralHeads[key]
    if not row or frame > row.frame + 1 or angle < row.angle then
        row = { points={}, hits={}, frame=frame, x=origin.X, y=origin.Y, angle=angle,
            speed=profile.speed, reach=profile.reach, damage=profile.damage,
            onStrike=profile.onStrike, brim=profile.brim }
        st.spirals = st.spirals or {}
        st.spirals[#st.spirals+1] = row
        st.spiralHeads[key] = row
        point(row,origin.X,origin.Y,radius,angle-profile.width/2,frame)
    elseif frame ~= row.frame then
        local steps = math.max(1, math.ceil((angle-row.angle)/8))
        for i=1,steps do
            local t=i/steps
            point(row,row.x+(origin.X-row.x)*t,row.y+(origin.Y-row.y)*t,radius,
                row.angle+(angle-row.angle)*t-profile.width/2,row.frame+t)
        end
    end
    row.x,row.y,row.frame,row.angle,row.radius,row.width = origin.X,origin.Y,frame,angle,radius,profile.width
end

local function advance(row, now)
    local pts = row.points
    local n=0
    for i=1,#pts do
        local p = pts[i]
        local distance = (now-p.born)*row.speed
        if distance <= row.reach then
            local r = p.radius+distance
            p.px,p.py = p.x+p.dx*r,p.y+p.dy*r
            p.alpha = math.min(1,(1-distance/row.reach)/0.3)
            n=n+1
            pts[n]=p
        end
    end
    for i=#pts,n+1,-1 do pts[i]=nil end
    if n==0 then return false end
    -- The short front on the hammer itself has Wave's current fan angle.
    row.tip = nil
    if row.frame==now then
        local a = math.rad(row.angle+row.width/2)
        row.tip={px=row.x+row.radius*math.cos(a),py=row.y+row.radius*math.sin(a),alpha=1,angle=row.angle}
    end
    return true
end

local function contact(row, position, size)
    local x,y=position.X,position.Y
    local pts=row.points
    local r=size+row.speed*0.5+2
    for i=#pts,1,-1 do
        local a,b=pts[i],pts[i+1] or row.tip
        if b and x>=math.min(a.px,b.px)-r and x<=math.max(a.px,b.px)+r
            and y>=math.min(a.py,b.py)-r and y<=math.max(a.py,b.py)+r then
            local dx,dy=b.px-a.px,b.py-a.py
            local u,v=x-a.px,y-a.py
            local t=math.max(0,math.min(1,(u*dx+v*dy)/math.max(.0001,dx*dx+dy*dy)))
            if (u-dx*t)^2+(v-dy*t)^2<=r*r then return true end
        end
    end
end

function S.update(st, player, frame, valid)
    if not st.spirals then return end
    local wave = ConchBlessing.wave
    if not (wave and wave.spinProfile and wave.spinProfile(player)) then
        st.spirals,st.spiralHeads=nil,nil
        return
    end
    local enemies={}
    for _,e in ipairs(Isaac.GetRoomEntities()) do
        local npc=e:ToNPC()
        if valid(npc) then enemies[#enemies+1]=npc end
    end
    for i=#st.spirals,1,-1 do
        local row=st.spirals[i]
        if not advance(row,frame) then
            table.remove(st.spirals,i)
        else
            for _,npc in ipairs(enemies) do
                local hash=GetPtrHash(npc)
                local touching=contact(row,npc.Position,npc.Size)
                -- A continuous overlap is a single crossing, however fast
                -- the hammer turns. Leaving the wave rearms the target.
                if not touching then
                    row.hits[hash]=nil
                elseif not row.hits[hash] and valid(npc) then
                    row.hits[hash]=true
                    local accepted
                    Provenance.withTriggeredSource(player,"mjolnir_wave",nil,"mjolnir_wave",function()
                        accepted = npc:TakeDamage(row.damage,0,EntityRef(player),0)
                    end)
                    if accepted ~= false and row.onStrike then row.onStrike(npc) end
                end
            end
        end
    end
    if #st.spirals==0 then st.spirals,st.spiralHeads=nil,nil end
end

function S.draw(st,pixel,line,current)
    if not st.spirals then return end
    local tick=Isaac.GetFrameCount()//3
    for _,row in ipairs(st.spirals) do
        local last
        for i=1,#row.points+(row.tip and 1 or 0) do
            local p=row.points[i] or row.tip
            local pos=Isaac.WorldToScreen(Vector(p.px,p.py))
            if i>3 and (i+tick)%6==0 and p.alpha>.4 then
                local a=row.points[i-3]
                current(pixel,Isaac.WorldToScreen(Vector(a.px,a.py)),pos,i*31,tick)
            end
            if row.tip and row.head and i==#row.points then
                current(pixel,row.head,pos,77,tick)
            end
            if last then
                pixel.Color=row.brim and Color(.83,.06,.11,p.alpha) or Color(.37,.78,1,p.alpha)
                line(pixel,last,pos,row.brim and 5 or 3)
                pixel.Color=row.brim and Color(1,.65,.51,p.alpha) or Color(.84,.95,1,p.alpha)
                line(pixel,last,pos,1)
            end
            last=pos
        end
    end
end
return S
