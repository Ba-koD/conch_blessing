"""Plunder's Fallen and Satan Brimstone patterns (user design 2026-12-03).

Only the Fallen and Satan a Plunder fight brings are touched. Every beam is
told by a line drawn on the screen that flashes before the beam fires; after a
pattern the guard rests. Two Fallen either fire a joint pattern together
(cross: + and x; pincer) or one after the other, never stacking two patterns.
These offline doubles check the module's own rules; the engine side (lasers,
animations, movement) is measured in game.
"""
import unittest
import wave
from pathlib import Path
from xml.etree import ElementTree

from lupa.lua53 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]

SETUP = r'''
package=nil
local V={}
V.__index=V
Vector=setmetatable({},{__call=function(_,x,y) return setmetatable({X=x,Y=y},V) end})
V.__add=function(a,b) return Vector(a.X+b.X,a.Y+b.Y) end
V.__sub=function(a,b) return Vector(a.X-b.X,a.Y-b.Y) end
V.__mul=function(a,b) if type(a)=='number' then return Vector(b.X*a,b.Y*a) end return Vector(a.X*b,a.Y*b) end
function V:Length() return math.sqrt(self.X*self.X+self.Y*self.Y) end
function V:Resized(n) local l=self:Length(); return Vector(self.X/l*n,self.Y/l*n) end
function V:GetAngleDegrees() return math.deg(math.atan(self.Y,self.X)) end
Vector.FromAngle=function(a) local r=math.rad(a); return Vector(math.cos(r),math.sin(r)) end
function Color(...) return {...} end
function EntityPtr(e) return {Ref=e} end
function GetPtrHash(e) return e end
EntityType={ENTITY_EFFECT=1000,ENTITY_FALLEN=81,ENTITY_SATAN=84}
NpcState={STATE_MOVE=4}
LaserVariant={THICK_RED=1}
EffectVariant={TARGET=30}
EntityCollisionClass={ENTCOLL_NONE=0}
sounds={}
ambient={}       -- id -> the frames it was asked for
playing={}
looping={}
stopped={}
adjusted={}
errors={}
soundScale=1
function SFXManager() return {
    Play=function(_,id,v,d,loop)
        sounds[#sounds+1]={id=id,v=v}; playing[id]=true
        if loop then looping[id]=true end
    end,
    Stop=function(_,id) playing[id]=nil; looping[id]=nil; stopped[#stopped+1]=id end,
    AdjustVolume=function(_,id,v) adjusted[id]=v end,
    IsPlaying=function(_,id) return playing[id]==true end,
    SetAmbientSound=function(_,id,v,p) ambient[id]=ambient[id] or {}; table.insert(ambient[id],frame) end} end
function ConchBlessingRequire(name)
    if name=='scripts.lib.sound_volume' then return {volume=function(v) return v*soundScale end} end
end
ConchBlessing={printDebug=function() end,printError=function(msg) errors[#errors+1]=msg end}
frame=0
shakes=0
room={}
function room:GetTopLeftPos() return Vector(60,140) end
function room:GetBottomRightPos() return Vector(580,420) end
function room:GetCenterPos() return Vector(320,280) end
function Game() return {GetFrameCount=function() return frame end, GetRoom=function() return room end,
    ShakeScreen=function() shakes=shakes+1 end} end
function RNG()
    local r={s=1}
    function r:SetSeed(s) self.s=s end
    function r:Next() self.s=(self.s*1103515245+12345)%2147483648; return self.s end
    function r:RandomInt(n) return (self:Next()//65536)%n end
    function r:RandomFloat() return ((self:Next()//65536)%10000)/10000 end
    return r
end
function entity(t,v,pos)
    local e={Type=t,Variant=v,Position=pos,Velocity=Vector(0,0),alive=true,data={}}
    function e:Exists() return self.alive end
    function e:IsDead() return false end
    function e:Remove() self.alive=false end
    function e:GetData() return self.data end
    return e
end
spawned={}
Isaac={Spawn=function(t,v,s,pos) local e=entity(t,v,pos); spawned[#spawned+1]=e; return e end,
    GetPlayer=function() return player end, WorldToScreen=function(p) return Vector(p.X*0.65,p.Y*0.65) end}
Isaac.GetSoundIdByName=function(name)
    return ({
        ['Conch Plunder Mega Blast Start']=901,
        ['Conch Plunder Mega Blast Loop']=900,
        ['Conch Plunder Mega Blast End']=902,
    })[name] or -1
end
lasers={}
laserInitSound=false
EntityLaser={ShootAngle=function(variant,from,angle,timeout,offset,source)
    local l=entity(7,variant,from); l.AngleDegrees=angle; l.Timeout=timeout; l.source=source; l.born=frame
    l.from=Vector(from.X,from.Y)
    function l:ToLaser() return self end
    if laserInitSound then function l:SetInitSound(id) self.initSound=id end end
    function l:SetMaxDistance(d) self.max=d end
    -- the engine turns a beam at `speed` a frame (its sign is the way), from the
    -- next frame on, and stops only on reaching `delta` (measured 2026-12-03:
    -- told -30 at +1 it turned on past +119)
    function l:SetActiveRotation(delay,delta,speed) self.rot={left=delta,speed=speed} end
    lasers[#lasers+1]=l
    return l
end}
player=entity(1,0,Vector(320,360))
function npc(t,hp,maxhp,at)
    local sprite={anim=nil,frame=0,Color=nil}
    function sprite:SetFrame(a,f) self.anim=a; self.frame=f end
    function sprite:SetOverlayFrame(a,f) self.overlay=a end
    function sprite:RemoveOverlay() self.overlay=nil end
    local g=entity(t,0,at or Vector(320,200))
    g.State=4; g.StateFrame=0; g.HitPoints=hp or 100; g.MaxHitPoints=maxhp or 100; g.InitSeed=7; g.sprite=sprite
    g.SpriteOffset=Vector(0,0); g.EntityCollisionClass=4; g.colors={}
    function g:GetSprite() return self.sprite end
    function g:GetPlayerTarget() return player end
    function g:SetColor(c) self.colors[#self.colors+1]=c end
    function g:CollidesWithGrid() return false end
    return g
end
ours={}
fallens={}
D=load(LOADSOURCE,'plunder_devils')()
D.bind({isOurs=function(n) return ours[n]==true end, fallens=function() return fallens end})
T=D._test
function step(...)
    frame=frame+1
    for _,l in ipairs(lasers) do
        if l.rot and l.rot.left~=0 then
            local d=l.rot.speed
            if (l.rot.left>0)==(d>0) and math.abs(l.rot.left)<=math.abs(d) then d=l.rot.left end
            l.AngleDegrees=l.AngleDegrees+d; l.rot.left=l.rot.left-d
            if math.abs(l.rot.left)<1e-9 then l.rot.left=0 end
        end
    end
    local skips={}
    for i,g in ipairs({...}) do skips[i]=D.onPreNpcUpdate(nil,g); g.Position=g.Position+g.Velocity end
    D.update(frame)
    return table.unpack(skips)
end
function busy(g) local r=T.runs()[g]; return r and (r.pattern or r.linkTo or r.waitFor) end
function newLasers(from) local n={} for i=from+1,#lasers do n[#n+1]=lasers[i] end return n end
function angles(list) local a={} for _,l in ipairs(list) do a[#a+1]=string.format('%.0f',l.AngleDegrees%360) end table.sort(a) return table.concat(a,' ') end
function played(id) local n=0 for _,s in ipairs(sounds) do if s.id==id then n=n+1 end end return n end
-- a ready Fallen: ours, landed, held so the test can force a pattern
function readyFallen(at)
    local f=npc(81,100,100,at); ours[f]=true; fallens[#fallens+1]=f
    T.hold(f,true)
    for _=1,D.data.fallen.start do step(f) end
    return f
end
'''

DODGE = r'''
-- A player who stands still while a raging cross is told (the worst case for
-- an aimed one) and, once its lines stop and flash, walks 4 px an update
-- straight off the nearest arm; under a dive's mark he walks away from it.
-- hits counts the updates a live beam came within 26 of him (16 + 10).
function dodgeUpdate()
    local p=player.Position
    local best, bd, bdx, bdy
    local mark
    for _,t in ipairs(T.tells()) do
        local a=math.rad(t.angle); local dx,dy=math.cos(a),math.sin(a)
        local px,py=p.X-t.from.X,p.Y-t.from.Y
        if t.lock then
            local along=px*dx+py*dy
            local perp=-px*dy+py*dx
            if along>-26 and (not bd or math.abs(perp)<math.abs(bd)) then bd=perp; bdx=dx; bdy=dy; best=t end
        elseif (Vector(px,py)):Length()<70 then mark=t.from end
    end
    local function clamp(x,y) return math.max(70,math.min(570,x)), math.max(150,math.min(410,y)) end
    local mx,my=0,0
    if best and math.abs(bd)<40 then
        -- of sixteen ways, the one that takes him furthest off the arm once the
        -- walls have stopped him (on it, either side will do)
        local function perpOf(x,y) return -(x-best.from.X)*bdy+(y-best.from.Y)*bdx end
        local keep=bd>=0 and 1 or -1
        if math.abs(bd)<2 then
            -- on the arm: the side the walls leave more room on
            local nx,ny=-bdy,bdx
            local ax,ay=clamp(p.X+40*nx,p.Y+40*ny)
            local bx,by=clamp(p.X-40*nx,p.Y-40*ny)
            keep=math.abs(perpOf(ax,ay))>=math.abs(perpOf(bx,by)) and 1 or -1
        end
        local bestGain=-math.huge
        for k=0,15 do
            local a=k*math.pi/8
            local x,y=clamp(p.X+4*math.cos(a),p.Y+4*math.sin(a))
            local gain=perpOf(x,y)*keep
            if gain>bestGain then bestGain=gain; mx,my=x-p.X,y-p.Y end
        end
    elseif mark then
        local d=p-mark
        -- standing on it: toward the middle of the room, not into a corner
        if d:Length()<1 then d=Vector(320,280)-p end
        if d:Length()<1 then d=Vector(1,1) end
        d=d:Resized(4); mx,my=d.X,d.Y
    end
    local x=math.max(70,math.min(570,p.X+mx)); local y=math.max(150,math.min(410,p.Y+my))
    player.Position=Vector(x,y)
end
function beamHits()
    local n=0
    for _,l in ipairs(lasers) do
        if l.alive~=false and frame-l.born<=l.Timeout and frame>=l.born then
            local a=math.rad(l.AngleDegrees); local dx,dy=math.cos(a),math.sin(a)
            local px,py=player.Position.X-l.Position.X,player.Position.Y-l.Position.Y
            local along=math.max(0,math.min(l.max or 2000,px*dx+py*dy))
            local ex,ey=px-along*dx,py-along*dy
            if math.sqrt(ex*ex+ey*ey)<26 then n=n+1 end
        end
    end
    return n
end
'''

VARIETY = r'''
-- picks 60 patterns on each of 200 seeds; returns what a varied order needs
function variety(pick, list, combos)
    local function parts(name)
        local p={[name]=true}
        if combos and combos[name] then for _,q in ipairs(combos[name]) do p[q]=true end end
        return p
    end
    local function share(a,b) for q in pairs(parts(a)) do if parts(b)[q] then return true end end return false end
    local adjacent, between, late, count, total = 0, 0, 0, {}, 0
    for seed=1,200 do
        local r=RNG(); r:SetSeed(seed)
        local run={rng=r}
        local seq={}
        for k=1,60 do
            local name=pick(run, list, combos); run.last=name; seq[k]=name
            count[name]=(count[name] or 0)+1; total=total+1
        end
        for k=2,#seq do if share(seq[k-1],seq[k]) then adjacent=adjacent+1 end end
        for k=3,#seq do if seq[k-2]==seq[k] then between=between+1 end end
        local firstAt={}
        for k,name in ipairs(seq) do if not firstAt[name] then firstAt[name]=k end end
        for _,name in ipairs(list) do if not firstAt[name] or firstAt[name]>2*#list then late=late+1 end end
    end
    local lo, hi = 1, 0
    for _,name in ipairs(list) do
        local share=(count[name] or 0)/total
        lo=math.min(lo,share); hi=math.max(hi,share)
    end
    return adjacent, between, late, string.format('%.2f', lo*#list), string.format('%.2f', hi*#list)
end
'''


class PlunderDevilsTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        src = (ROOT / 'scripts/items/collectibles/plunder_devils.lua').read_text(encoding='utf-8')
        self.lua.execute(SETUP.replace('LOADSOURCE', '[==[' + src + ']==]'))

    def run_lua(self, code):
        return self.lua.execute(code)

    def test_only_the_fights_guards_are_touched(self):
        result = self.run_lua('''
            local f=npc(81); local s=npc(84)
            local a,b=step(f,s)
            return a, b, #lasers, T.runs()[f]==nil
        ''')
        self.assertEqual(result, (None, None, 0, True))

    def test_the_fallen_waits_after_landing_then_attacks_by_himself(self):
        result = self.run_lua('''
            local f=npc(81); ours[f]=true; fallens={f}
            local early=step(f)
            local started
            for i=2,D.data.fallen.start+1 do step(f); if T.runs()[f].pattern then started=i; break end end
            return early, started
        ''')
        self.assertEqual(result, (True, 13))

    def test_fan_lines_follow_him_then_flash_then_three_beams(self):
        result = self.run_lua('''
            local f=readyFallen(); T.force(f,'fan')
            local p=D.data.fallen.fan
            step(f)
            local t0=T.tells()[2].angle
            player.Position=Vector(500,200)               -- he moves; the lines follow
            for _=1,p.aim-2 do step(f) end
            local followed=T.tells()[2].angle
            step(f)                                         -- the lines stop and flash
            local locked=T.tells()[1].lock==true
            player.Position=Vector(100,400)                -- too late now
            local before=#lasers
            for _=1,p.lock do step(f) end
            local fired=newLasers(before)
            return string.format('%.0f',t0), string.format('%.0f',followed), locked, #fired,
                #T.tells(), played(547), played(304)
        ''')
        self.assertEqual(result[0], '90')
        self.assertTrue(abs(float(result[1])) < 10, result[1])
        self.assertEqual(result[2:], (True, 3, 0, 1, 1))

    def test_cross_four_beams(self):
        result = self.run_lua('''
            local f=readyFallen(); T.force(f,'cross')
            local p=D.data.fallen.cross
            local before=#lasers
            for _=1,p.tell+p.lock do step(f) end
            return angles(newLasers(before))
        ''')
        # alone he fires + or x at random (user request 2026-12-03)
        self.assertIn(result, ('0 180 270 90', '135 225 315 45'))

    def test_charge_runs_at_the_player_then_a_cross_where_he_stops(self):
        result = self.run_lua('''
            local f=readyFallen(Vector(320,150)); T.force(f,'charge')
            local p=D.data.fallen.charge
            for _=1,p.windup+2 do step(f) end
            local moving=f.Velocity:Length()
            local before=#lasers
            local n=0
            while busy(f) and n<300 do step(f); n=n+1 end
            local fired=newLasers(before)
            return string.format('%.0f',moving), #fired, angles(fired), f.Position.Y>150
        ''')
        # alone his cross is + or x at random (user request 2026-12-03)
        self.assertEqual((result[0], result[1], result[3]), ('13', 4, True))
        self.assertIn(result[2], ('0 180 270 90', '135 225 315 45'))

    def test_rage_only_patterns_wait_for_the_rage(self):
        result = self.run_lua('''
            local f=readyFallen(); T.hold(f,false)
            local seen={}
            for _=1,40 do
                local r=T.runs()[f]; r.restUntil=0
                local n=0
                repeat step(f); n=n+1 until (not busy(f) and r.last) or n>400
                seen[r.last]=true
            end
            local calm=(seen.double_aim or seen.dive or seen.cross_combo or seen.pincer) and 'rage' or 'calm'
            f.HitPoints=40
            seen={}
            for _=1,60 do
                local r=T.runs()[f]; r.restUntil=0
                local n=0
                repeat step(f); n=n+1 until not busy(f) or n>400
                seen[r.last]=true
            end
            return calm, seen.double_aim==true, seen.dive==true, seen.cross_combo==true, seen.pincer==true
        ''')
        # pincer needs two Fallen
        self.assertEqual(result, ('calm', True, True, True, False))

    def test_dive_rises_marks_the_player_lands_on_the_mark_and_fires_a_cross(self):
        # The cross's lines ride on the mark from the start and he is seen
        # falling onto it (user report 2026-12-03).
        result = self.run_lua('''
            local f=readyFallen(); T.runs()[f].rage=true; T.force(f,'dive')
            local p=D.data.fallen.dive
            for _=1,p.rise do step(f) end
            local up=f.SpriteOffset.Y
            local hidden=f.Visible==false
            player.Position=Vector(200,380)
            for _=1,4 do step(f) end
            local lines=#T.tells()
            local onMark=T.tells()[1].from.X==200 and T.tells()[1].from.Y==380
            for _=1,p.follow-4 do step(f) end
            -- the mark has stopped; the lines turn with the player until
            -- `aimLock` updates before he lands
            local locked=T.tells()[1].lock~=true
            for _=1,math.floor(p.lock/2) do step(f) end
            local falling=f.Visible and f.SpriteOffset.Y<0 and f.SpriteOffset.Y>-200
            local before=#lasers
            for _=1,p.lock-math.floor(p.lock/2) do step(f) end
            local landed=string.format('%.0f,%.0f',f.Position.X,f.Position.Y)
            local fired=#newLasers(before)
            local n=0
            while busy(f) and n<200 do step(f); n=n+1 end
            return up, hidden, lines, onMark, locked, falling, landed, f.SpriteOffset.Y, f.Visible, fired,
                #T.tells(), shakes>0
        ''')
        self.assertEqual(result, (-200, True, 4, True, True, True, '200,380', 0, True, 4, 0, True))

    def test_a_raging_cross_turns_with_the_player_until_it_flashes(self):
        # User request 2026-12-03: "분노에서는 십자 x하는거 다 플레이어 유도로해주라".
        result = self.run_lua('''
            local f=readyFallen(Vector(320,200)); T.runs()[f].rage=true
            player.Position=Vector(320,360)
            T.force(f,'cross')
            local p=D.data.fallen.cross
            local follow={}
            for i=1,p.rage.tell-1 do
                player.Position=Vector(320+i*3,360)          -- he walks right
                step(f)
            end
            -- an arm is on him when the lines stop
            local arm=math.huge
            local want=math.deg(math.atan(player.Position.Y-200,player.Position.X-320))
            for _,t in ipairs(T.tells()) do arm=math.min(arm, math.abs(((t.angle-want+180)%360)-180)) end
            step(f)                                            -- the lines stop and flash
            local locked=T.tells()[1].lock==true
            local at=T.tells()[1].angle
            player.Position=Vector(200,300)                    -- he moves away: they stay
            for _=1,p.rage.lock-1 do step(f) end
            local still=T.tells()[1] and T.tells()[1].angle==at
            local before=#lasers
            step(f)
            local fired=newLasers(before)
            local same=false
            for _,l in ipairs(fired) do if math.abs(((l.AngleDegrees-at+180)%360)-180)<1e-6 then same=true end end
            return arm<1, locked, still, #fired, same
        ''')
        self.assertEqual(result, (True, True, True, 4, True))

    def test_every_raging_cross_is_aimed_and_still_dodged(self):
        # Standing still until the lines flash, then walking off the arm (4 px
        # an update), the player is never hit by a raging cross: alone, the
        # charge's, the dive's and the cross combo's; the dive's arm is on him
        # when its lines flash.
        self.lua.execute(DODGE)
        result = self.run_lua('''
            local out={}
            for _,name in ipairs({'cross','charge','dive','cross_combo'}) do
                for _,start in ipairs({{320,360},{150,300},{500,380},{320,250},{90,170},{550,400},{90,400}}) do
                    for k=#lasers,1,-1 do lasers[k]=nil end
                    local f=readyFallen(Vector(320,180)); T.runs()[f].rage=true
                    player.Position=Vector(start[1],start[2])
                    T.force(f,name)
                    local hits, n, aimed = 0, 0, nil
                    step(f)
                    while busy(f) and n<400 do
                        dodgeUpdate(); step(f); n=n+1
                        hits=hits+beamHits()
                        if name=='dive' and aimed==nil and T.tells()[1] and T.tells()[1].lock then
                            local t=T.tells()[1]
                            local want=math.deg(math.atan(player.Position.Y-t.from.Y,player.Position.X-t.from.X))
                            local d=math.huge
                            for _,l in ipairs(T.tells()) do d=math.min(d, math.abs(((l.angle-want+180)%360)-180)) end
                            aimed=d<=D.data.fallen.aimTurn+1e-6
                        end
                    end
                    out[#out+1]=name..':'..hits..(aimed==false and ':unaimed' or '')
                    ours[f]=nil; f.alive=false
                    for k=#fallens,1,-1 do fallens[k]=nil end
                end
            end
            return table.concat(out,' ')
        ''')
        for part in result.split():
            self.assertTrue(part.endswith(':0'), result)

    def test_two_raging_fallen_are_still_dodged(self):
        # The same player against two raging Fallen: the joint cross (one arm
        # on him) and the charge, dive and cross combo one after the other.
        self.lua.execute(DODGE)
        result = self.run_lua('''
            local out={}
            for _,name in ipairs({'cross','charge','dive','cross_combo'}) do
                for _,start in ipairs({{320,360},{150,300},{500,380},{90,170},{550,400}}) do
                    for k=#lasers,1,-1 do lasers[k]=nil end
                    player.Position=Vector(start[1],start[2])
                    local a=readyFallen(Vector(200,180)); local b=readyFallen(Vector(440,180))
                    T.runs()[a].rage=true; T.runs()[b].rage=true
                    T.force(a,name)
                    local hits, n = 0, 0
                    step(a,b)
                    while (busy(a) or busy(b)) and n<600 do
                        dodgeUpdate(); step(a,b); n=n+1
                        hits=hits+beamHits()
                    end
                    out[#out+1]=name..':'..hits
                    ours[a]=nil; a.alive=false; ours[b]=nil; b.alive=false
                    for k=#fallens,1,-1 do fallens[k]=nil end
                end
            end
            return table.concat(out,' ')
        ''')
        for part in result.split():
            self.assertTrue(part.endswith(':0'), result)

    def test_a_raging_joint_cross_keeps_only_one_arm_on_the_player(self):
        # No two patterns on the player at once: the one fired as + has an arm
        # on him, the one fired as x keeps him in the middle of a gap; both
        # turn with him.
        result = self.run_lua('''
            local a=readyFallen(Vector(200,200)); local b=readyFallen(Vector(440,200))
            T.runs()[a].rage=true; T.runs()[b].rage=true
            player.Position=Vector(300,380)
            T.force(a,'cross')
            local p=D.data.fallen.cross
            local before=#lasers
            for _=1,p.rage.tell+p.rage.lock+1 do step(a,b) end
            local function nearest(src)
                local best=math.huge
                for _,l in ipairs(newLasers(before)) do
                    if l.source==src then
                        local want=math.deg(math.atan(player.Position.Y-l.Position.Y,player.Position.X-l.Position.X))
                        best=math.min(best, math.abs(((l.AngleDegrees-want+180)%360)-180))
                    end
                end
                return best
            end
            local ra, rb = T.runs()[a], T.runs()[b]
            local plus = ra.role=='plus' and a or b
            local x = plus==a and b or a
            return #newLasers(before), nearest(plus)<1, math.abs(nearest(x)-45)<1
        ''')
        self.assertEqual(result, (8, True, True))

    def test_two_fallen_cross_together_plus_and_x(self):
        result = self.run_lua('''
            local a=readyFallen(Vector(200,200)); local b=readyFallen(Vector(440,200))
            T.force(a,'cross')
            local p=D.data.fallen.cross
            local before=#lasers
            for _=1,p.tell+p.lock+1 do step(a,b) end
            local fired=newLasers(before)
            local froma, fromb = {}, {}
            for _,l in ipairs(fired) do if l.source==a then froma[#froma+1]=l else fromb[#fromb+1]=l end end
            return #fired, angles(froma), angles(fromb), froma[1].born==fromb[1].born
        ''')
        self.assertEqual(result, (8, '0 180 270 90', '135 225 315 45', True))

    def test_the_pincer_aims_at_the_player_and_crosses_where_he_stood(self):
        # User request 2026-12-03: the X from the two top corners crosses on the
        # player, the lines following him until they flash, not fixed diagonals.
        result = self.run_lua('''
            local a=readyFallen(Vector(200,200)); local b=readyFallen(Vector(440,200))
            local ra=T.runs()[a]; ra.rage=true
            T.force(a,'pincer')
            local p=D.data.fallen.pincer
            local before=#lasers
            for _=1,p.move+5 do step(a,b) end
            player.Position=Vector(420,330)       -- he moves while the lines follow him
            for _=1,p.tell+p.lock do step(a,b) end
            local fired=newLasers(before)
            local function off(l)
                local d=Vector.FromAngle(l.AngleDegrees)
                local q=player.Position-l.from
                return math.abs(q.X*d.Y-q.Y*d.X)
            end
            local corners=fired[1].from.Y<180 and fired[2].from.Y<180 and math.abs(fired[1].from.X-fired[2].from.X)>400
            return #fired, off(fired[1])<1, off(fired[2])<1, corners, fired[1].born==fired[2].born,
                T.runs()[a].aimed~=nil and T.runs()[b].aimed~=nil
        ''')
        self.assertEqual(result, (2, True, True, True, True, True))

    def test_which_cross_a_fallen_fires(self):
        # User request 2026-12-03: alone + or x at random; of two, calm, the
        # leader only + and the other only x; in a rage both at random.
        result = self.run_lua('''
            local solo=readyFallen(Vector(200,200))
            local alone={}
            for k=1,30 do alone[T.diagonalFor(solo, T.runs()[solo]) and 'x' or '+']=true end
            solo.alive=false; step(); fallens={}
            local a=readyFallen(Vector(200,200)); local b=readyFallen(Vector(440,200))
            local lead, other = {}, {}
            for k=1,12 do
                lead[T.diagonalFor(a, T.runs()[a]) and 'x' or '+']=true
                other[T.diagonalFor(b, T.runs()[b]) and 'x' or '+']=true
            end
            T.runs()[a].rage=true; T.runs()[b].rage=true
            local raged={}
            for k=1,30 do raged[T.diagonalFor(b, T.runs()[b]) and 'x' or '+']=true end
            local function shapes(t) return (t['+'] and '+' or '')..(t['x'] and 'x' or '') end
            return shapes(alone), shapes(lead), shapes(other), shapes(raged)
        ''')
        self.assertEqual(result, ('+x', '+', 'x', '+x'))

    def test_every_beam_of_every_pattern_is_told_first(self):
        # User request 2026-12-03: every attack needs a warning (the charge's
        # cross fired untold). Each pattern, calm and in a rage, one Fallen,
        # two Fallen and Satan: every beam's guard had a line on the screen the
        # update before it fired.
        result = self.run_lua('''
            local bad={}
            local function run(make, name)
                local guards=make()
                local g=guards[1]
                T.force(g,name)
                local before=#lasers
                local hadLine=false
                local n=0
                repeat
                    local lines=#T.tells()
                    local count=#lasers
                    step(table.unpack(guards))
                    for i=count+1,#lasers do
                        if lines==0 then bad[#bad+1]=name..'@'..tostring(n) end
                    end
                    n=n+1
                until (#lasers>before and not busy(g) and not (guards[2] and busy(guards[2]))) or n>1500
                if #lasers==before then bad[#bad+1]=name..' fired nothing' end
                for _,x in ipairs(guards) do x.alive=false end
                step(); fallens={}
            end
            local function fallen(rage)
                return function()
                    local f=readyFallen(Vector(200,200)); T.runs()[f].rage=rage; return {f}
                end
            end
            local function pair(rage)
                return function()
                    local a=readyFallen(Vector(200,200)); local b=readyFallen(Vector(440,200))
                    T.runs()[a].rage=rage; T.runs()[b].rage=rage; return {a,b}
                end
            end
            local function satan(rage)
                return function()
                    local s=npc(84,rage and 200 or 600,600,Vector(320,170)); ours[s]=true; T.hold(s,true); step(s)
                    return {s}
                end
            end
            for _,name in ipairs({'fan','cross','charge','dash'}) do
                run(fallen(false),name); run(fallen(true),name); run(pair(false),name)
            end
            for _,name in ipairs({'double_aim','dive','cross_combo'}) do run(fallen(true),name) end
            run(pair(true),'pincer')
            for _,name in ipairs({'rain','scissors','slam','spin'}) do run(satan(false),name); run(satan(true),name) end
            return table.concat(bad,' ')
        ''')
        self.assertEqual(result, '')

    def test_mega_blast_starts_with_the_beams_and_sustains_between_waves(self):
        result = self.run_lua('''
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s)
            T.force(s,'rain')
            local before=#lasers
            local n=0
            repeat step(s); n=n+1 until #lasers>before or n>200
            local on=playing[901] and not looping[901] and looping[900]
            local firstLoopVolume=sounds[#sounds].v
            for _,l in ipairs(lasers) do l.alive=false end   -- the first wave is gone
            step(s)
            local between=looping[900]==true
            for _=1,60 do step(s) end
            -- the sustain is at full volume from the first beam (user report
            -- 2026-12-03, "아예 안 들림"; faded in from a fifth before)
            local fade=firstLoopVolume==D.data.satan.megaBlast.volume and adjusted[900]==nil
            local m=0
            repeat step(s); m=m+1 until not busy(s) or m>400
            for _,l in ipairs(lasers) do l.alive=false end
            step(s)
            local ending=not playing[900] and not playing[901] and playing[902] and not looping[902]
            D.clear()
            return on, between, fade, played(901), played(900), ending, played(902), playing[902]==nil, played(5)
        ''')
        self.assertEqual(result, (True, True, True, 1, 1, True, 1, True, 0))

    def test_mega_blast_references_the_games_original_samples(self):
        vanilla = ROOT.parent.parent / 'extracted_resources/resources'
        if not (vanilla / 'sounds.xml').is_file():
            self.skipTest('vanilla sound registry has not been extracted')
        native_registry = ElementTree.parse(vanilla / 'sounds.xml').getroot()
        registry = ElementTree.parse(ROOT / 'content/sounds.xml').getroot()
        for part, native_id in [('start', 278), ('loop', 279), ('finish', 280)]:
            with self.subTest(part=part):
                name = self.lua.eval(f'D.data.satan.megaBlast.{part}')
                samples = registry.findall(f"sound[@name='{name}']/sample")
                self.assertEqual(len(samples), 1)
                native = native_registry.find(f"sound[@id='{native_id}']/sample")
                native_path = native_registry.attrib['root'] + native.attrib['path']
                ours = registry.attrib['root'] + samples[0].attrib['path']
                # the same file, under another spelling of its path: the
                # engine keeps the sample under vanilla's exact path silent
                # outside its own Mega Blast (recorded 2026-12-03)
                self.assertEqual(ours.lower(), native_path.lower())
                self.assertNotEqual(ours, native_path)
                path = vanilla / native_path
                if not path.is_file():
                    path = vanilla / native_path.lower()
                with wave.open(str(path), 'rb') as sound:
                    self.assertEqual((sound.getnchannels(), sound.getsampwidth(), sound.getcomptype()), (1, 2, 'NONE'))
                    self.assertGreater(sound.getnframes(), sound.getframerate())

    def test_satan_dying_cuts_the_blast_sounds(self):
        result = self.run_lua('''
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s)
            T.force(s,'spin')
            local p=D.data.satan.spin
            for _=1,p.aim+p.lock+2 do step(s) end
            local on=looping[900]==true
            s.alive=false
            step()
            return on, not playing[900] and not playing[901], played(902)
        ''')
        self.assertEqual(result, (True, True, 0))

    def test_mute_and_volume_changes_affect_the_active_loop(self):
        result = self.run_lua('''
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s)
            T.force(s,'spin')
            soundScale=0
            local volume=D.data.satan.megaBlast.volume
            for _=1,D.data.satan.spin.aim+D.data.satan.spin.lock+2 do step(s) end
            local muted=played(900)==0 and played(901)==0
            soundScale=0.5; step(s)
            local started=looping[900] and sounds[#sounds].v==0.5*volume and played(901)==0
            soundScale=0.3; step(s)
            local adjustedInPlace=played(900)==1 and adjusted[900]==0.3*volume
            soundScale=0; step(s)
            local stoppedByMute=looping[900]==nil and stopped[#stopped]==900
            soundScale=1; step(s)
            D.clear()
            return muted, started, adjustedInPlace, stoppedByMute, played(900)==2 and looping[900]==nil
        ''')
        self.assertEqual(result, (True, True, True, True, True))

    def test_missing_registration_is_reported_once_without_restarting_vanilla_audio(self):
        result = self.run_lua('''
            Isaac.GetSoundIdByName=function() return -1 end
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s)
            T.force(s,'spin')
            local p=D.data.satan.spin
            for _=1,p.aim+p.lock+6 do step(s) end
            return #errors, next(ambient)==nil, played(278)+played(279)+played(280)+played(281)
        ''')
        self.assertEqual(result, (1, True, 0))

    def test_satan_flies_to_the_top_middle_and_to_the_middle_for_the_scissors(self):
        # User requests 2026-12-03: his place is the top middle of the room; for
        # the scissors he flies quickly to the middle, and back, passing through
        # nothing on the way; after them a + cross from the middle.
        result = self.run_lua('''
            local s=npc(84,600,600,Vector(100,380)); ours[s]=true; T.hold(s,true)
            local fly=D.data.satan.fly
            for _=1,fly.most+2 do step(s) end
            local home=string.format('%.0f,%.0f',s.Position.X,s.Position.Y)
            T.force(s,'scissors')
            local p=D.data.satan.scissors
            local before=#lasers
            step(s); step(s)
            local flying=s.EntityCollisionClass==0 and s.SpriteOffset.Y<0
            for _=1,fly.most do step(s) end
            local mid=string.format('%.0f,%.0f',s.Position.X,s.Position.Y)
            local n=0
            repeat step(s); n=n+1 until not busy(s) or n>900
            local fired=newLasers(before)
            local last2={fired[#fired-1],fired[#fired]}
            local cross=angles(last2)
            local fromMid=last2[1].Position.X==320 and last2[1].Position.Y==280
            for _=1,fly.most+4 do step(s) end
            local back=(s.Position-Vector(320,200)):Length()<2 and s.EntityCollisionClass==4 and s.SpriteOffset.Y==0
            return home, flying, mid, #fired, cross, fromMid, back
        ''')
        # room 60..580 x 140..420: top middle (320, 200), middle (320, 280); the
        # scissors' 8 beams and then a + of 4 from the middle
        # the scissors' 8 beams and, as they close, two straight up and down
        self.assertEqual(result, ('320,200', True, '320,280', 10, '270 90', True, True))

    def test_satan_lands_before_a_pattern_and_can_always_be_hit_again(self):
        # User reports 2026-12-03 ("무적되던데", "텔포"): a pattern begun while he
        # still flew home left him without collision for good, hanging in the
        # air, and then jumped him home in one update.
        result = self.run_lua('''
            local s=npc(84,600,600,Vector(100,380)); ours[s]=true; T.hold(s,true)
            step(s); step(s)
            local flying=s.EntityCollisionClass==0
            T.hold(s,false); T.force(s,'spin')
            step(s)
            local waited=T.runs()[s].pattern==nil
            local n=0
            repeat step(s); n=n+1 until T.runs()[s].pattern~=nil or n>100
            local landed=(s.Position-Vector(320,200)):Length()<2 and s.EntityCollisionClass==4
                and s.SpriteOffset.Y==0
            -- a flight taken again mid-air gives back what the first one borrowed
            local t=npc(84,600,600,Vector(100,380)); ours[t]=true; T.hold(t,true)
            step(t); step(t)
            T.startFlight(t, Vector(320,280))
            for _=1,2*D.data.satan.fly.most+4 do step(t) end
            local again=t.EntityCollisionClass==4 and t.SpriteOffset.Y==0
            return flying, waited, landed, again
        ''')
        self.assertEqual(result, (True, True, True, True))

    def test_patterns_come_varied(self):
        # User requests 2026-12-03: "같은 패턴은 최대한 같이 쓰지말고", then
        # "패턴도 최대한 같은패턴 사용하지말고 다양하게". Over 200 seeds of 60 picks:
        # nothing shares a pattern with the one before it (a combo shares its
        # own), none comes back with one other between, every one has come by
        # twice the pool's length, and each comes about as often as the others
        # (its share times the pool's size, lowest and highest).
        self.lua.execute(VARIETY)
        satan = self.run_lua('''
            local c=D.data.satan
            local list={}
            for _,n in ipairs(c.patterns) do list[#list+1]=n end
            for _,n in ipairs(c.comboOrder) do list[#list+1]=n end
            return variety(T.pickVaried, list, c.combos)
        ''')
        fallen = self.run_lua('''
            local c=D.data.fallen
            local list={}
            for _,n in ipairs(c.patterns) do list[#list+1]=n end
            for _,n in ipairs(c.rageOnly) do list[#list+1]=n end
            return variety(T.pickVaried, list, c.combos)
        ''')
        for result in (satan, fallen):
            self.assertEqual(result[:3], (0, 0, 0), result)
            self.assertGreaterEqual(float(result[3]), 0.75, result)
            self.assertLessEqual(float(result[4]), 1.25, result)

    def test_a_forced_pattern_counts_as_picked(self):
        result = self.run_lua('''
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s)
            local r=T.runs()[s]
            T.force(s,'spin')
            step(s)
            return r.shown and r.shown.spin~=nil, r.lastParts and r.lastParts.spin==true
        ''')
        self.assertEqual(result, (True, True))

    def test_satan_stands_right_in_front_of_a_door_in_the_top_wall(self):
        result = self.run_lua('''
            DoorSlot={UP0=1,UP1=5}
            function room:GetDoor(slot) if slot==1 then return {} end end
            function room:GetDoorSlotPosition(slot) return Vector(320,120) end
            local at=D.home()
            room.GetDoor=nil
            local none=D.home()
            return string.format('%.0f,%.0f',at.X,at.Y), string.format('%.0f,%.0f',none.X,none.Y)
        ''')
        # a door at (320,120): he stands 40 in front of it; no door: the top middle
        self.assertEqual(result, ('320,160', '320,200'))

    def test_spin_aims_at_the_player_then_twitches_both_ways_within_its_swing(self):
        # User requests 2026-12-03: six beams aimed at the player, then quick
        # and irregular, several times one way and the other ("완전 빠르게 ...
        # 불규칙하게 ... 여러번 왔다갔다"), never more than `swing` from the aim so
        # the middle between two lines stays safe.
        result = self.run_lua('''
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s)
            player.Position=Vector(220,380)          -- below him, to the left
            T.force(s,'spin')
            local p=D.data.satan.spin
            local before=#lasers
            for _=1,p.aim+p.lock do step(s) end
            local fired=newLasers(before)
            local a0=fired[1].AngleDegrees
            local toPlayer=math.deg(math.atan(380-200,220-320))
            local aimed=math.abs(((a0-toPlayer+180)%360)-180)<4
            local most, fastest, ways, last, prev = 0, 0, 0, nil, a0
            local n=0
            repeat
                step(s); n=n+1
                local a=fired[1].AngleDegrees
                most=math.max(most, math.abs(a-a0))
                local d=a-prev
                fastest=math.max(fastest, math.abs(d))
                if math.abs(d)>0.01 then
                    local w=d>0 and 1 or -1
                    if w~=last then ways=ways+1; last=w end
                end
                prev=a
            until not busy(s) or n>600
            return #fired, aimed, most<=p.swing+0.01, ways>=3, fastest>=p.rate*0.7, string.format('%.0f',p.swing)
        ''')
        self.assertEqual(result, (6, True, True, True, True, '50'))

    def test_spin_turns_come_from_his_rng_and_stay_within_reach(self):
        # Every pattern's turns differ, each goes `least` or more (a raging
        # fake, on the same way after a stop, `fakeLeast`) at most `rate` an
        # update, and the beams never leave `swing` of the aim.
        result = self.run_lua('''
            local p=D.data.satan.spin
            local ok, seen, counts = true, {}, {}
            for seed=1,60 do
                for _,rage in ipairs({false,true}) do
                    local rng=RNG(); rng:SetSeed(seed,35)
                    local turns, life = T.spinTurns({rng=rng}, rage)
                    local rate=rage and p.rage.rate or p.rate
                    local offset=0
                    for i,turn in ipairs(turns) do
                        offset=offset+turn.delta
                        if math.abs(offset)>p.swing+1e-6 then ok=false end
                        local fake=rage and i>1 and (turn.delta>0)==(turns[i-1].delta>0)
                        if math.abs(turn.delta)<(fake and p.rage.fakeLeast or p.least)-1e-6 then ok=false end
                        if turn.speed>rate+1e-6 then ok=false end
                    end
                    counts[rage and 'rage' or 'calm']=#turns
                    seen[string.format('%.3f',turns[1].delta)]=true
                    if life<=turns[#turns].at then ok=false end
                end
            end
            local kinds=0
            for _ in pairs(seen) do kinds=kinds+1 end
            return ok, counts.calm, counts.rage, kinds>10
        ''')
        self.assertEqual(result, (True, 4, 6, True))

    def test_only_a_raging_spin_goes_on_the_same_way_and_a_little_slower(self):
        # User requests 2026-12-03: "멈춘 다음에 그방향 그대로 진행할수도있어. 그대신
        # 속도는 아주살짝 늦추면될듯", then "같은방향 페이크는 분노에만넣자".
        result = self.run_lua('''
            local p=D.data.satan.spin
            local same, total = {calm=0, rage=0}, {calm=0, rage=0}
            for seed=1,200 do
                for _,rage in ipairs({false,true}) do
                    local key=rage and 'rage' or 'calm'
                    local rng=RNG(); rng:SetSeed(seed,35)
                    local turns=T.spinTurns({rng=rng}, rage)
                    for i=2,#turns do
                        total[key]=total[key]+1
                        if (turns[i].delta>0)==(turns[i-1].delta>0) then same[key]=same[key]+1 end
                    end
                end
            end
            return same.calm, same.rage/total.rage>0.1 and same.rage/total.rage<0.4, p.rage.rate<1.6 and p.rage.rate>=1.4
        ''')
        self.assertEqual(result, (0, True, True))

    def test_raging_spin_is_quicker_with_more_turns(self):
        result = self.run_lua('''
            local s=npc(84,200,600); ours[s]=true; T.hold(s,true); step(s)
            player.Position=Vector(320,380)
            T.force(s,'spin')
            local p=D.data.satan.spin
            local before=#lasers
            for _=1,p.rage.aim+p.rage.lock do step(s) end
            local fired=newLasers(before)
            local turns=0
            for _,b in ipairs(T.beams()) do if b.turns then turns=math.max(turns,#b.turns) end end
            return #fired, turns, T.runs()[s].rage, p.rage.rate>p.rate
        ''')
        self.assertEqual(result, (6, 6, True, True))

    def test_a_calm_pair_fire_their_own_cross_in_the_game(self):
        # User report 2026-12-03: two live Fallen both fired + from their
        # charges. The leader's charge ends in +, the other's in x.
        result = self.run_lua('''
            local a=readyFallen(Vector(200,200)); local b=readyFallen(Vector(440,200))
            T.force(a,'charge')
            local before=#lasers
            local n=0
            repeat step(a,b); n=n+1 until #lasers>=before+8 or n>800
            local fired=newLasers(before)
            local first, second = {}, {}
            for i=1,math.min(8,#fired) do
                if fired[i].source==a then first[#first+1]=fired[i] else second[#second+1]=fired[i] end
            end
            return #fired, angles(first), angles(second)
        ''')
        self.assertEqual(result, (8, '0 180 270 90', '135 225 315 45'))

    def test_two_fallen_take_turns_the_second_after_the_first_is_done(self):
        result = self.run_lua('''
            local a=readyFallen(Vector(200,200)); local b=readyFallen(Vector(440,200))
            T.force(a,'fan')
            local doneA, startB
            for i=1,300 do
                step(a,b)
                if not doneA and T.runs()[a].last=='fan' and not T.runs()[a].pattern then doneA=frame end
                if not startB and T.runs()[b].pattern then startB=frame end
                if doneA and startB then break end
            end
            return doneA~=nil and startB~=nil and startB-doneA >= D.data.fallen.partnerGap, T.runs()[b].pattern
        ''')
        self.assertEqual(result, (True, 'fan'))

    def test_he_rests_after_a_pattern(self):
        result = self.run_lua('''
            local f=readyFallen(); T.force(f,'cross')
            local n=0
            repeat step(f); n=n+1 until not busy(f) or n>300
            local r=T.runs()[f]
            T.hold(f,false)
            local rest=r.restUntil-frame
            step(f)
            local still=busy(f)
            frame=r.restUntil
            step(f)
            return rest, still, busy(f)~=nil
        ''')
        self.assertEqual(result, (75, None, True))

    def test_satan_is_left_alone_until_he_stands_up(self):
        result = self.run_lua('''
            local s=npc(84,0,0); ours[s]=true; s.State=3
            local statue=step(s)
            s.State=4; s.MaxHitPoints=600; s.HitPoints=600
            local awake=step(s)
            return statue, awake, T.runs()[s].awake
        ''')
        self.assertEqual(result, (None, True, True))

    def test_rain_odd_columns_then_even_from_the_top_wall_down(self):
        result = self.run_lua('''
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s); T.force(s,'rain')
            local before=#lasers
            local n=0
            repeat step(s); n=n+1 until not busy(s) or n>300
            local fired=newLasers(before)
            local xs={}
            for i,l in ipairs(fired) do xs[i]=string.format('%.0f',l.Position.X) end
            return #fired, fired[1].AngleDegrees, fired[1].Position.Y, table.concat(xs,' ')
        ''')
        # room 60..580: eight columns 65 wide, centres 92.5, 157.5, ...
        self.assertEqual(result[0:3], (8, 90, 140))
        self.assertEqual(result[3], '92 222 352 482 158 288 418 548')

    def test_scissors_60_to_28_to_120_and_back_to_60(self):
        # The user's corrections (2026-12-03): along each arm, numbered from the
        # top, 2 and 3 stay 8 degrees above and below the arms' line; 1 and 4
        # start at 60, close to 28 (one Isaac short of 2 and 3), open out to
        # 100 and come back to 60; the engine turns them, each the right way.
        result = self.run_lua('''
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s); T.force(s,'scissors')
            local p=D.data.satan.scissors
            local legs=T.scissorsLegs(false)
            local before=#lasers
            local n0=0 repeat step(s); n0=n0+1 until #lasers>before or n0>300
            local fired=newLasers(before)
            local function a(l) return string.format('%.0f',l.AngleDegrees%360) end
            local function all() local o={} for i,l in ipairs(fired) do o[i]=a(l) end return table.concat(o,' ') end
            local seen={all()}
            for k=1,#legs do
                for _=1,legs[k].span do step(s) end
                seen[#seen+1]=all():sub(1,#all())
                if k<#legs then for _=1,legs[k+1].at-legs[k].at-legs[k].span do step(s) end end
            end
            return #fired, table.concat(seen,' | '), fired[1].Position.X<s.Position.X, fired[3].Position.X>s.Position.X,
                fired[5].rot~=nil, fired[1].rot==nil
        ''')
        # still: left 188 172, right 352 8. moving (left up, left down, right up, right down):
        # still 15 off: left 195 165, right 345 15; moving 60 off 240 120 300 60 -> 41 off 221 139 319 41
        # -> 100 off 280 80 260 100 -> back to 60 off
        self.assertEqual(result, (8, '195 165 345 15 240 120 300 60 | 195 165 345 15 221 139 319 41 | '
                                     '195 165 345 15 280 80 260 100 | 195 165 345 15 240 120 300 60',
                                  True, True, True, True))

    def test_raging_scissors_once_but_quicker(self):
        # User request 2026-12-03: once in a rage too, but quicker.
        result = self.run_lua('''
            local calm, calmLife = T.scissorsLegs(false)
            local rage, rageLife = T.scissorsLegs(true)
            return #calm, #rage, rageLife < calmLife
        ''')
        self.assertEqual(result, (3, 3, True))

    def test_scissors_turn_at_one_steady_rate(self):
        # every leg turns at `rate` (1 degree an update, 1.3 in a rage), the
        # upper and lower beams alike
        result = self.run_lua('''
            local out={}
            for _,rage in ipairs({false,true}) do
                local legs=T.scissorsLegs(rage)
                local most=0
                for _,leg in ipairs(legs) do most=math.max(most, math.abs(leg.swing)/leg.span) end
                out[#out+1]=string.format('%.2f',most)
            end
            return table.concat(out,' ')
        ''')
        # quicker since the user's report of 2026-12-03 (too long a time to hit
        # him from the lane): 1.6 and 2 degrees an update
        self.assertEqual(result, '1.60 2.38')

    def test_a_rage_reached_mid_pattern_counts_from_the_next_one(self):
        # User report 2026-12-03: entering a rage during the scissors paused
        # him (the pattern took the raging length while its calm beams were
        # spent). A scissors begun calm ends as a calm one does.
        result = self.run_lua('''
            local function length(rageMidway)
                local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s)
                T.force(s,'scissors')
                local before=#lasers
                local n=0
                repeat step(s); n=n+1 until #lasers>before or n>300
                if rageMidway then s.HitPoints=200 end
                repeat step(s); n=n+1 until not busy(s) or n>2000
                local raged=T.runs()[s].rage
                s.alive=false; step()
                return n, raged
            end
            local calm=length(false)
            local mid, raged=length(true)
            return calm==mid, raged
        ''')
        self.assertEqual(result, (True, True))

    def test_scissors_leave_one_isaac_between_1_and_2_and_a_narrow_lane(self):
        # User requests 2026-12-03: one person's room between 1 and 2 (and 3
        # and 4) when closed, and a narrower lane between 2 and 3. A thick beam
        # hurts 16 to each side and Isaac is 10 across each way (measured in
        # game that day): 150 from his arm between 1 and 2, 200 in the lane.
        result = self.run_lua('''
            local p=D.data.satan.scissors
            return 150*math.rad(p.gap)-2*16, 200*math.rad(2*p.still)-2*16
        ''')
        # wider since the user's request of 2026-12-03 ("중앙 간격 더 넓히고 ...
        # 좁히는거 덜 좁히게"): more than one Isaac each, less than three
        self.assertGreaterEqual(result[0], 2 * 10)
        self.assertLess(result[0], 2 * 10 * 3)
        self.assertGreaterEqual(result[1], 2 * 10)
        self.assertLess(result[1], 2 * 10 * 4)

    def test_a_turn_against_the_delta_would_never_stop_so_the_speed_takes_its_sign(self):
        # Measured 2026-12-03: the engine turns by the speed's sign. The
        # scissors' left upper beam turns the negative way and must stop.
        result = self.run_lua('''
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s); T.force(s,'scissors')
            local p=D.data.satan.scissors
            local before=#lasers
            local n0=0 repeat step(s); n0=n0+1 until #lasers>before or n0>300
            local l=newLasers(before)[5]
            local a0=l.AngleDegrees
            for _=1,T.scissorsLegs(false)[1].span+2 do step(s) end   -- within the hold after the close
            return string.format('%.0f',l.AngleDegrees-a0), l.rot.speed<0
        ''')
        # 240 (60 off the arms' line) down to 221 (41 off)
        self.assertEqual(result, ('-19', True))

    def test_rain_is_slower_calm_and_goes_at_its_first_pace_in_a_rage(self):
        # User request 2026-12-03: the calm delay becomes the rage one and calm
        # is slower. Waves come `again + againLock + 2` updates apart.
        result = self.run_lua('''
            local function gaps(hp)
                local s=npc(84,hp,600); ours[s]=true; T.hold(s,true); step(s); T.force(s,'rain')
                local before=#lasers
                local n=0
                repeat step(s); n=n+1 until not busy(s) or n>400
                local fired=newLasers(before)
                local seen, out = {}, {}
                for _,l in ipairs(fired) do if not seen[l.born] then seen[l.born]=true; out[#out+1]=l.born end end
                local g={}
                for i=2,#out do g[#g+1]=out[i]-out[i-1] end
                return table.concat(g,' ')
            end
            local p=D.data.satan.rain
            return gaps(600), gaps(200), p.rage.tell, p.rage.again, p.tell>p.rage.tell, p.again>p.rage.again
        ''')
        self.assertEqual(result, ('44', '30 30', 30, 20, True, True))

    def test_slam_walls_with_gaps_come_down_one_after_another(self):
        # User request 2026-12-03: several walls, each with its own gap, the
        # next told while the last comes down; a gap is never far from the last.
        result = self.run_lua('''
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s); T.force(s,'slam')
            local p=D.data.satan.slam
            local before=#lasers
            for _=1,p.tell+p.lock+1 do step(s) end
            local l,r=lasers[#lasers-1],lasers[#lasers]
            local y0=l.Position.Y
            for _=1,10 do step(s) end
            local gap=(580-60)-l.max-r.max
            local moved=l.Position.Y-y0
            local n=0
            repeat step(s); n=n+1 until not busy(s) or n>800
            local fired=newLasers(before)
            local centres, far = {}, 0
            for i=1,#fired,2 do
                local c=60+fired[i].max+((580-60)-fired[i].max-fired[i+1].max)/2
                centres[#centres+1]=c
                if #centres>1 then far=math.max(far, math.abs(c-centres[#centres-1])) end
            end
            return l.AngleDegrees, r.AngleDegrees, string.format('%.0f',gap), moved, #fired, far<=p.shift+0.01, shakes>0
        ''')
        self.assertEqual(result, (0, 180, '100', 40, 6, True, True))

    def test_the_first_gap_is_near_the_player(self):
        # Checked against Isaac at 4 px an update (the user's measure,
        # 2026-12-03): a gap anywhere in the room could not be reached in time.
        result = self.run_lua('''
            local out={}
            for _,x in ipairs({100,320,540}) do
                local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s)
                player.Position=Vector(x,300)
                T.force(s,'slam'); step(s)
                local w=T.runs()[s].walls[1]
                out[#out+1]=math.abs((w.from+w.to)/2-math.max(130,math.min(510,x)))<=D.data.satan.slam.first+0.01
                s.alive=false; step()
            end
            return table.unpack(out)
        ''')
        self.assertEqual(result, (True, True, True))

    def test_raging_walls_come_from_all_four_sides_in_turn(self):
        # User requests 2026-12-03: in a rage a wall comes down from the top,
        # the next up from the bottom ("위에거 피하고 아래거 피하고"), six of them,
        # and walls down the room from the left and the right come in between
        # ("세로벽은 ... 가로벽이랑 혼합해서 ... 분노에서만"); each gap within reach of
        # the last of its kind, the first one down within reach of the player.
        result = self.run_lua('''
            local s=npc(84,200,600); ours[s]=true; T.hold(s,true); step(s)
            player.Position=Vector(320,300)
            T.force(s,'slam')
            local p=D.data.satan.slam
            local before=#lasers
            local n=0
            repeat step(s); n=n+1 until (#lasers>before and not busy(s)) or n>900
            local fired=newLasers(before)
            local sides, gaps = {}, {}
            for _,w in ipairs(T.runs()[s].walls) do sides[#sides+1]=w.side end
            local hfar, vfar, hlast, vlast, firstV = 0, 0, nil, nil, nil
            local moved={}
            for i=1,#fired,2 do
                local l=fired[i]
                local across=(l.AngleDegrees%180)==0
                if across then
                    local c=60+l.max+((580-60)-l.max-fired[i+1].max)/2
                    if hlast then hfar=math.max(hfar,math.abs(c-hlast)) end
                    hlast=c
                    moved[#moved+1]=l.Position.Y>l.from.Y and 'down' or 'up'
                else
                    local c=140+l.max+((420-140)-l.max-fired[i+1].max)/2
                    if vlast then vfar=math.max(vfar,math.abs(c-vlast)) end
                    if not firstV then firstV=c end
                    vlast=c
                    moved[#moved+1]=l.Position.X>l.from.X and 'right' or 'left'
                end
            end
            return T.runs()[s].rage, #fired, table.concat(sides,' '), table.concat(moved,' '),
                hfar<=p.rage.shift+0.01, vfar<=p.rage.vshift+0.01, math.abs(firstV-300)<=p.rage.vfirst+0.01,
                played(D.data.sounds.rise[1])
        ''')
        self.assertEqual(result, (True, 18, 'top left bottom top right bottom top left bottom',
                                  'down right up down left up down right up', True, True, True, 3))

    def test_calm_walls_only_come_down(self):
        result = self.run_lua('''
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s); T.force(s,'slam')
            local n=0
            repeat step(s); n=n+1 until not busy(s) or n>900
            local sides={}
            for _,w in ipairs(T.runs()[s].walls) do sides[#sides+1]=w.side end
            return table.concat(sides,' ')
        ''')
        self.assertEqual(result, 'top top top')

    def test_dash_follows_the_player_then_bursts_along_the_way_he_went(self):
        # The user's pick of 2026-12-03: the dash's line follows the player and
        # flashes, he dashes along it, and the way he went bursts a moment later.
        result = self.run_lua('''
            local f=readyFallen(Vector(320,200)); T.force(f,'dash')
            local p=D.data.fallen.dash
            local before=#lasers
            local from=Vector(f.Position.X,f.Position.Y)
            local n, stopped, fired = 0, nil, nil
            repeat
                step(f); n=n+1
                local c=T.runs()[f].c
                if c and c.phase=='trail' and not stopped then stopped=frame end
                if #lasers>before and not fired then fired=frame end
            until not busy(f) or n>400
            local l=newLasers(before)[1]
            local c=T.runs()[f].c
            local went=(f.Position-c.from):Length()
            return #newLasers(before), string.format('%.0f',l.AngleDegrees), math.abs(l.max-went)<0.5,
                fired-stopped, l.from.X==c.from.X and l.from.Y==c.from.Y, l.max>150
        ''')
        # straight down at the player below him, as long as the way he went, 14 updates after he stopped
        self.assertEqual(result, (1, '90', True, 14, True, True))

    def test_raging_dash_twice(self):
        result = self.run_lua('''
            local f=readyFallen(Vector(200,200)); T.runs()[f].rage=true; T.force(f,'dash')
            local before=#lasers
            local n=0
            repeat step(f); n=n+1 until not busy(f) or n>600
            return #newLasers(before)
        ''')
        self.assertEqual(result, 2)

    def test_cage_and_combos(self):
        result = self.run_lua('''
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s)
            local cage=#D.data.satan.rageOnly   -- the cage was dropped (user request 2026-12-03)
            T.force(s,'slam_scissors')
            n=0
            local order={}
            repeat
                step(s); n=n+1
                local r=T.runs()[s]
                if r.pattern and order[#order]~=r.pattern then order[#order+1]=r.pattern end
            until not busy(s) or n>600
            return cage, table.concat(order,'>'), D.evidence.links
        ''')
        self.assertEqual(result, (0, 'slam>scissors', 1))

    def test_after_the_scissors_he_flies_home_before_the_next_pattern(self):
        # User report 2026-12-03: with no rest the next pattern began in the
        # middle of the room where the scissors left him ("8혈사 패턴 끝나고
        # 무조건 자기자리로 돌아가게해줘 6자도 원래 위에있을때 기준이야").
        result = self.run_lua('''
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s)
            local r=T.runs()[s]
            local home=D.home()
            T.force(s,'scissors')
            local n=0
            repeat step(s); n=n+1 until not busy(s) or n>2000
            local leftAt=(s.Position-home):Length()
            T.hold(s,false)
            local flew, k = 0, 0
            while not busy(s) and k<200 do
                step(s); k=k+1
                if r.flight then flew=flew+1 end
            end
            local startAt=(s.Position-home):Length()
            -- a forced pattern waits for home too
            local s2=npc(84,600,600); ours[s2]=true; T.hold(s2,true); step(s2)
            s2.Position=home+Vector(0,160)
            T.force(s2,'spin')
            step(s2)
            local waited=not busy(s2)
            local m=0
            while not busy(s2) and m<200 do step(s2); m=m+1 end
            return leftAt>40, flew>0, startAt<=4, waited, (s2.Position-home):Length()<=4
        ''')
        self.assertEqual(result, (True, True, True, True, True))

    def test_satan_starts_his_next_pattern_at_once(self):
        # user request 2026-12-03: "패턴 딜레이 0으로해줄수있나 사탄만"
        result = self.run_lua('''
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s)
            local r=T.runs()[s]
            T.force(s,'rain')
            local n=0
            repeat step(s); n=n+1 until not busy(s) or n>600
            T.hold(s,false)
            local rest=r.restUntil-frame
            local waited=0
            while not busy(s) and waited<60 do step(s); waited=waited+1 end
            return n<=600, rest, r.flight==nil, waited
        ''')
        self.assertEqual(result, (True, 0, True, 1))

    def test_satan_rage_keeps_his_body_and_rests_no_more(self):
        result = self.run_lua('''
            local s=npc(84,200,600); ours[s]=true; T.hold(s,true)
            step(s)
            local r=T.runs()[s]
            step(s)
            -- his walk, never "Flap" (only a lower pair of wings, no body)
            local flap=s.sprite.anim..'+'..tostring(s.sprite.overlay)
            T.force(s,'rain')
            step(s)
            local attacking=s.sprite.anim..'+'..tostring(s.sprite.overlay)
            local n=0
            repeat step(s); n=n+1 until not busy(s) or n>300
            return r.rage, flap, attacking, r.restUntil-frame, played(241)
        ''')
        self.assertEqual(result, (True, 'Walk+nil', 'Attack01+nil', 0, 1))

    def test_the_engines_own_laser_sound_for_a_beam_of_ours_is_cancelled(self):
        # Measured 2026-12-03: a thick beam plays its own laser sound at full
        # volume on the next update; ours plays once per volley, quieter.
        result = self.run_lua('''
            local f=readyFallen(); T.force(f,'cross')
            local p=D.data.fallen.cross
            for _=1,p.tell+p.lock do step(f) end
            local fired=frame
            local now=D.onPreSfx(nil,7)             -- the engine's, the update it fired
            frame=fired+1
            local next=D.onPreSfx(nil,211)          -- and the next
            local other=D.onPreSfx(nil,38)          -- not a laser sound
            frame=fired+3
            local later=D.onPreSfx(nil,7)           -- a laser later on is not ours
            return now, next, other, later, played(304)
        ''')
        self.assertEqual(result, (False, False, None, None, 1))

    def test_our_lasers_mute_their_own_init_sound_when_the_method_is_available(self):
        result = self.run_lua('''
            laserInitSound=true
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s)
            T.force(s,'scissors')
            for _=1,200 do
                step(s)
                if #lasers>0 then break end
            end
            local muted=0
            for _,l in ipairs(lasers) do if l.initSound==0 then muted=muted+1 end end
            return #lasers, muted, played(900), D.onPreSfx(nil,7)
        ''')
        self.assertEqual(result, (8, 8, 1, None))

    def test_a_guard_who_dies_mid_pattern_takes_all_of_it_with_him(self):
        # User request 2026-12-03: a wall's lines were left after Satan died.
        result = self.run_lua('''
            local s=npc(84,200,600); ours[s]=true; T.hold(s,true); step(s); T.force(s,'slam')
            local p=D.data.satan.slam
            local before=#lasers
            for _=1,p.tell+p.lock+12 do step(s) end    -- a wall fired, the next ones told
            local fired=newLasers(before)
            local lines=#T.tells()
            s.alive=false
            step()
            local alive=0
            for _,l in ipairs(fired) do if l.alive then alive=alive+1 end end
            local f=readyFallen(); T.force(f,'cross')
            local fb=#lasers
            for _=1,D.data.fallen.cross.tell+D.data.fallen.cross.lock do step(f) end
            local cross=newLasers(fb)
            f.alive=false
            step()
            local crossAlive=0
            for _,l in ipairs(cross) do if l.alive then crossAlive=crossAlive+1 end end
            return #fired>0, lines>0, #T.tells(), alive, #cross, crossAlive
        ''')
        self.assertEqual(result, (True, True, 0, 0, 4, 0))

    def test_a_dead_guards_lines_go_and_clear_takes_everything(self):
        result = self.run_lua('''
            local f=readyFallen(); T.force(f,'cross')
            for _=1,3 do step(f) end
            local lines=#T.tells()
            f.alive=false
            step(f)
            local after=#T.tells()
            local s=npc(84,600,600); ours[s]=true; T.hold(s,true); step(s); T.force(s,'scissors')
            local before=#lasers
            local n0=0 repeat step(s); n0=n0+1 until #lasers>before or n0>300
            step(s); step(s)
            local steered=#T.beams()
            D.clear()
            return lines, after, steered, #T.beams(), #T.tells(), T.runs()[s]==nil
        ''')
        self.assertEqual(result, (4, 0, 4, 0, 0, True))


if __name__ == '__main__':
    unittest.main()
