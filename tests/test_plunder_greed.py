"""Plunder's Greed patterns (user design 2026-12-02: "좀 어려웠으면", then
"패턴 사이 너무 딜레이 짧게 가져가지말고, 연계패턴 추가해서 어렵지만 패턴 파악하면
피하기 쉽게", and sounds).

Only the Greed a Plunder fight brings is touched. The moment the engine picks
his summon (state 13) one of five patterns or three combos runs instead, never
the same twice in a row; every pattern opens with its own tell and sound and a
windup; after it he rests; under half health he rages: more coins, faster,
combos weigh twice and a pattern also starts by itself after a shorter rest.
His coins pass rocks and walls and fly out of the room.
These offline doubles check the module's own rules; the engine side (his
states, frames and movement while his AI is skipped) is measured in game.
"""
import unittest
from pathlib import Path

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
function Color(r,g,b,a,ro,go,bo) return {R=r,G=g,B=b,A=a,RO=ro or 0,GO=go or 0,BO=bo or 0} end
function EntityPtr(e) return {Ref=e} end
function GetPtrHash(e) return e end
EntityType={ENTITY_EFFECT=1000,ENTITY_PROJECTILE=9,ENTITY_ULTRA_COIN=293}
SoundEffect={SOUND_ULTRA_GREED_PULL_SLOT=435,SOUND_ULTRA_GREED_SPIT=434,SOUND_ULTRA_GREED_SPINNING=440,
    SOUND_CASH_REGISTER=274,SOUND_ULTRA_GREED_ROAR_1=432,SOUND_ULTRA_GREED_COINS_FALLING=428,
    SOUND_ULTRA_GREED_TURN_GOLD_1=430,SOUND_ULTRA_GREED_COIN_DESTROY=427,SOUND_ULTRA_GREED_SLOT_STOP=437,
    SOUND_ULTRA_GREED_ROAR_2=433}
sounds={}
function SFXManager() return {Play=function(_,id,v) sounds[#sounds+1]={id=id,v=v} end} end
scale=1
function ConchBlessingRequire(name)
    if name=='scripts.lib.sound_volume' then return {volume=function(v) return v*scale end} end
end
ConchBlessing={printDebug=function() end}
frame=0
room={}
function room:GetClampedPosition(p) return p end
function Game() return {GetFrameCount=function() return frame end, GetRoom=function() return room end} end
function RNG()
    local r={s=1}
    function r:SetSeed(s) self.s=s end
    function r:Next() self.s=(self.s*1103515245+12345)%2147483648; return self.s end
    function r:RandomInt(n) return (self:Next()//65536)%n end
    function r:RandomFloat() return ((self:Next()//65536)%10000)/10000 end
    return r
end
spawned={}
function entity(t,v,pos,vel)
    local e={Type=t,Variant=v,Position=pos,Velocity=vel or Vector(0,0),alive=true,data={},flags=0,
        Color=Color(1,1,1,1,0,0,0)}
    function e:Exists() return self.alive end
    function e:Die() self.alive=false; self.died=true end
    function e:AddProjectileFlags(f) self.flags=self.flags|f end
    function e:IsDead() return false end
    function e:Remove() self.alive=false end
    function e:GetData() return self.data end
    function e:ToProjectile() return self.Type==9 and self or nil end
    function e:ToNPC() return self.Type~=9 and self.Type~=1000 and self or nil end
    return e
end
player=entity(1,0,Vector(320,400)); player.Velocity=Vector(2,0)
Isaac={Spawn=function(t,v,s,pos,vel,spawner)
        local e=entity(t,v,pos,vel); e.spawner=spawner; e.SpawnerEntity=spawner; spawned[#spawned+1]=e; return e end,
    FindByType=function(t,v)
        local n={}
        for _,e in ipairs(spawned) do if e.alive and e.Type==t and (v==nil or e.Variant==v) then n[#n+1]=e end end
        return n end,
    GetPlayer=function() return player end}
function greed(hp,maxhp)
    local sprite={anim=nil,frame=0,FlipX=false}
    function sprite:SetFrame(a,f) self.anim=a; self.frame=f end
    local g=entity(50,0,Vector(320,200))
    g.State=4; g.StateFrame=0; g.HitPoints=hp or 100; g.MaxHitPoints=maxhp or 100; g.InitSeed=7; g.sprite=sprite
    g.colors={}
    function g:GetSprite() return self.sprite end
    function g:GetPlayerTarget() return player end
    function g:SetColor(c) self.colors[#self.colors+1]=c end
    function g:CollidesWithGrid() return false end
    return g
end
ours={}
marked={}
G=load(LOADSOURCE,'plunder_greed')()
G.bind({isOurs=function(n) return ours[n]==true end, mark=function(e) marked[#marked+1]=e end})
T=G._test
function step(g)
    frame=frame+1
    local skip=G.onPreNpcUpdate(nil,g)
    if g.Velocity then g.Position=g.Position+g.Velocity end
    for _,e in ipairs(spawned) do if e.Type==9 and e.alive then
        e.Position=e.Position+e.Velocity
        if e.flags&16==16 then e.Color=Color(0.2,0.2,0.2,0.5,0.69,0.69,0.69) end
    end end
    G.update(frame)
    return skip
end
function coins()
    local n={}
    for _,e in ipairs(spawned) do if e.Type==9 and e.Variant==7 then n[#n+1]=e end end
    return n
end
function busy(g) local r=T.runs()[g]; return r and (r.pattern or r.linkTo) end
function played(id) local n=0 for _,s in ipairs(sounds) do if s.id==id then n=n+1 end end return n end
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


class PlunderGreedTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        src = (ROOT / 'scripts/items/collectibles/plunder_greed.lua').read_text(encoding='utf-8')
        self.lua.execute(SETUP.replace('LOADSOURCE', '[==[' + src + ']==]'))

    def run_lua(self, code):
        return self.lua.execute(code)

    def test_only_the_fights_greed_is_touched(self):
        result = self.run_lua('''
            local g=greed(); g.State=13
            local skip=step(g)
            return skip, #spawned, T.runs()[g]==nil, #sounds
        ''')
        self.assertEqual(result, (None, 0, True, 0))

    def test_patterns_come_varied(self):
        # User request 2026-12-03: "패턴도 최대한 같은패턴 사용하지말고 다양하게"
        # (see the same test for the Fallen and Satan)
        self.lua.execute(VARIETY)
        result = self.run_lua('''
            local list={}
            for _,n in ipairs(G.data.patterns) do list[#list+1]=n end
            for _,n in ipairs(G.data.comboOrder) do list[#list+1]=n end
            return variety(G._test.pickVaried, list, G.data.combos)
        ''')
        self.assertEqual(result[:3], (0, 0, 0), result)
        self.assertGreaterEqual(float(result[3]), 0.75, result)
        self.assertLessEqual(float(result[4]), 1.25, result)

    def test_the_summon_starts_a_pattern_and_he_walks_again_after(self):
        result = self.run_lua('''
            local g=greed(); ours[g]=true; g.State=13; T.force(g,'ring')
            local first=step(g)
            local n=1
            while busy(g) do step(g); n=n+1; if n>200 then break end end
            return first, T.runs()[g].last, g.State, n, g.Velocity.X, g.Velocity.Y
        ''')
        self.assertEqual(result, (True, 'ring', 4, 26, 0, 0))

    def test_ring_a_tell_then_two_rings_of_ten_the_second_half_a_step_turned(self):
        result = self.run_lua('''
            local g=greed(); ours[g]=true; g.State=13; T.force(g,'ring')
            local d=G.data.ring
            for _=1,d.first-1 do step(g) end
            local before=#coins()
            for _=1,20 do step(g) end
            local c=coins()
            local a1=math.deg(math.atan(c[1].Velocity.Y,c[1].Velocity.X))
            local a2=math.deg(math.atan(c[11].Velocity.Y,c[11].Velocity.X))
            return before, #c, string.format('%.1f',c[1].Velocity:Length()), string.format('%.0f %.0f',a1,a2),
                c[1].FallingSpeed, c[1].FallingAccel, g.sprite.anim, played(435), played(434), #g.colors>0
        ''')
        # nothing before the windup ends; the lever pull, then a spit for each ring
        self.assertEqual(result, (0, 20, '7.0', '0 18', 0, -0.1, 'Attack02', 1, 2, True))

    def test_spiral_three_turning_arms_after_its_windup(self):
        result = self.run_lua('''
            local g=greed(); ours[g]=true; g.State=13; T.force(g,'spiral')
            local d=G.data.spiral
            for _=1,d.windup-1 do step(g) end
            local before=#coins()
            for _=1,d.length+d.recover+3 do step(g) end
            local c=coins()
            local a=function(i) return math.deg(math.atan(c[i].Velocity.Y,c[i].Velocity.X)) end
            local turn=(a(4)-a(1))%360
            return before, #c, d.length//d.every*d.arms, string.format('%.0f', math.min(turn,360-turn)), busy(g),
                played(440)
        ''')
        self.assertEqual(result, (0, 60, 60, '11', None, 1))

    def test_boomerang_slows_stops_and_flies_back_at_him_with_a_ka_ching(self):
        result = self.run_lua('''
            local g=greed(); ours[g]=true; g.State=13; T.force(g,'boomerang')
            for _=1,G.data.boomerang.first do step(g) end
            local c=coins(); local first=c[1]
            local aimed=math.deg(math.atan(first.Velocity.Y,first.Velocity.X))
            local v0=first.Velocity:Length()
            step(g); local v1=first.Velocity:Length()
            local ching=played(274)
            for _=1,G.data.boomerang.back-1 do step(g) end
            local home=(g.Position-first.Position)
            local cosine=(home.X*first.Velocity.X+home.Y*first.Velocity.Y)/(home:Length()*first.Velocity:Length())
            return #c, string.format('%.1f',v0), string.format('%.2f',v1/v0), string.format('%.1f',first.Velocity:Length()),
                string.format('%.2f',cosine), string.format('%.0f',aimed), ching, played(274)
        ''')
        # the first coin flies straight at the player (below him); the ka-ching comes as they turn back
        self.assertEqual(result, (12, '10.0', '0.92', '9.0', '1.00', '90', 0, 1))

    def test_rain_marks_the_player_and_ahead_then_bomb_coins_fall(self):
        result = self.run_lua('''
            local g=greed(); ours[g]=true; g.State=13; T.force(g,'rain')
            local d=G.data.rain
            for _=1,d.first do step(g) end
            local marks1=0; for _,e in ipairs(spawned) do if e.Type==1000 and e.Variant==30 then marks1=marks1+1 end end
            local firstMark
            for _,e in ipairs(spawned) do if e.Type==1000 then firstMark=firstMark or e end end
            for _=1,d.warn do step(g) end
            local bombs=0; for _,e in ipairs(spawned) do if e.Type==293 and e.Variant==2 then bombs=bombs+1 end end
            for _=1,(d.waves-1)*d.gap+d.warn+2 do step(g) end
            local total=0; for _,e in ipairs(spawned) do if e.Type==293 then total=total+1 end end
            return marks1, firstMark.Position.X, firstMark.Position.Y, bombs, total, #marked, firstMark.alive,
                played(432), played(428)
        ''')
        # the first wave: the player's spot and 20 updates ahead of them (velocity 2,0)
        self.assertEqual(result, (2, 320, 400, 2, 6, 6, False, 1, 3))

    def test_rush_dashes_leave_coins_that_split_sideways(self):
        result = self.run_lua('''
            local g=greed(); ours[g]=true; g.State=13; T.force(g,'rush')
            local d=G.data.rush
            for _=1,d.windup+2 do step(g) end
            local dashing=g.Velocity:Length()
            local n=d.windup+2
            while busy(g) do step(g); n=n+1; if n>400 then break end end
            local trail=0
            for _,e in ipairs(spawned) do if e.Type==9 and e.Velocity:Length()==0 then trail=trail+1 end end
            for _=1,d.split+2 do step(g) end
            local left=0; for _,r in ipairs(T.shots()) do if r.kind=='trail' then left=left+1 end end
            local sides=0; for _,e in ipairs(spawned) do if e.Type==9 and e.Velocity:Length()>0 then sides=sides+1 end end
            return string.format('%.0f',dashing), n, 1+d.dashes*(d.windup+d.longest), trail, d.dashes*(d.longest//d.drop),
                left, sides==trail*2, played(430), played(427)>0, d.dashes
        ''')
        self.assertEqual(result[0], '14')
        self.assertEqual(result[1], result[2])
        self.assertEqual(result[3], result[4])
        # two dashes, each with its windup's turn-gold sound
        # (user request 2026-12-03: "돌진패턴 기본 두번에 분노때는 4번")
        self.assertEqual(result[5:], (0, True, 2, True, 2))

    def test_a_raging_rush_dashes_four_times(self):
        result = self.run_lua('''
            local g=greed(40,100); ours[g]=true; g.State=13; T.force(g,'rush')
            local n=0
            repeat step(g); n=n+1 until not busy(g) or n>600
            return played(430), g.HitPoints<g.MaxHitPoints*G.data.rageAt, n<=600
        ''')
        self.assertEqual(result, (4, True, True))

    def test_he_rests_after_a_pattern_and_a_summon_meanwhile_is_turned_to_walking(self):
        result = self.run_lua('''
            local g=greed(); ours[g]=true; g.State=13; T.force(g,'ring')
            while busy(g) or not T.runs()[g].last do step(g) end
            local rest=T.runs()[g].restUntil-frame
            g.State=13
            local skip=step(g)
            local during=g.State
            frame=T.runs()[g].restUntil
            g.State=13
            local after=step(g)
            return rest, skip, during, G.evidence.rested, after, busy(g)~=nil
        ''')
        self.assertEqual(result, (75, None, 4, 1, True, True))

    def test_a_combo_runs_its_two_parts_with_a_pause_between(self):
        result = self.run_lua('''
            local g=greed(); ours[g]=true; g.State=13; T.force(g,'ring_boomerang')
            local n=0
            while T.runs()[g].pattern=='ring' or n==0 do step(g); n=n+1 end
            local link=T.runs()[g].linkTo
            local paused=0
            while T.runs()[g].linkTo do
                local skip=step(g); if skip and g.Velocity.X==0 then paused=paused+1 end
            end
            local second=T.runs()[g].pattern
            while busy(g) do step(g) end
            return n, link, paused, second, G.evidence.ring_boomerang, G.evidence.ring, G.evidence.boomerang,
                G.evidence.links, played(437), T.runs()[g].last, g.State
        ''')
        self.assertEqual(result, (26, 'boomerang', 12, 'boomerang', 1, 1, 1, 1, 1, 'ring_boomerang', 4))

    def test_every_combo_is_two_known_patterns(self):
        result = self.run_lua('''
            local out={}
            for _,name in ipairs(G.data.comboOrder) do
                local c=G.data.combos[name]
                out[#out+1]=name..'='..table.concat(c,'+')..':'..tostring(G.data[c[1]]~=nil and G.data[c[2]]~=nil)
            end
            return table.concat(out,' ')
        ''')
        self.assertEqual(result, 'ring_boomerang=ring+boomerang:true rush_spiral=rush+spiral:true rain_ring=rain+ring:true')

    def test_rage_under_half_health_more_coins_and_patterns_unasked(self):
        result = self.run_lua('''
            local g=greed(50,100); ours[g]=true
            step(g)
            local rage=T.runs()[g].rage
            local started=busy(g)~=nil
            g2=greed(50,100); ours[g2]=true; g2.State=13; T.force(g2,'ring')
            local before=#spawned
            repeat step(g2) until not busy(g2)
            local rest=T.runs()[g2].restUntil-frame
            local c=0; for i=before+1,#spawned do if spawned[i].Type==9 then c=c+1 end end
            return rage, started, c, G.evidence.rage, #g.colors>0, played(433), rest
        ''')
        self.assertEqual(result, (True, True, 42, 2, True, 2, 60))

    def test_never_the_same_twice_in_a_row_and_every_kind_comes(self):
        result = self.run_lua('''
            local g=greed(); ours[g]=true
            local seen, repeats, last = {}, 0, nil
            for _=1,60 do
                T.runs()[g] = T.runs()[g]
                if T.runs()[g] then T.runs()[g].restUntil=0 end
                g.State=13
                local guard=0
                repeat step(g); guard=guard+1 until not busy(g) or guard>800
                local name=T.runs()[g].last
                if name==last then repeats=repeats+1 end
                seen[name]=true; last=name
            end
            local kinds=0; for _ in pairs(seen) do kinds=kinds+1 end
            return repeats, kinds
        ''')
        self.assertEqual(result, (0, 8))

    def test_every_sound_follows_the_mods_sound_setting(self):
        result = self.run_lua('''
            scale=0.5
            local g=greed(); ours[g]=true; g.State=13; T.force(g,'ring')
            for _=1,30 do step(g) end
            local ok=#sounds>0
            for _,s in ipairs(sounds) do
                local want
                for _,cue in pairs(G.data.sounds) do if cue[1]==s.id then want=cue[2]*0.5 end end
                ok = ok and want ~= nil and math.abs(s.v-want)<1e-9
            end
            return ok, #sounds
        ''')
        self.assertEqual(result, (True, 3))

    def test_his_coins_pass_rocks_and_fly_out_of_the_room(self):
        # User requests 2026-12-03: "동전 지형관통으로해줘", then, when they broke
        # at the wall, "그니깐 방밖으로 날아가게하라고". Measured that day: a GHOST
        # coin passes a rock a plain one breaks on, and the wall too; one far
        # outside, where nobody sees it, is removed.
        result = self.run_lua('''
            function room:GetTopLeftPos() return Vector(60,140) end
            function room:GetBottomRightPos() return Vector(580,420) end
            local g=greed(); ours[g]=true; g.State=13; T.force(g,'ring')
            for _=1,G.data.ring.first do step(g) end
            local c=coins()
            local ghost=0
            for _,e in ipairs(c) do if e.flags&16==16 then ghost=ghost+1 end end
            -- the coin flying right (angle 0) leaves the room past x 580
            local right=c[1]
            local outside=false
            for _=1,80 do
                step(g)
                if right.alive and right.Position.X>600 then outside=true end
            end
            local tracked=false
            for _,r in ipairs(T.shots()) do if r.ptr.Ref==right then tracked=true end end
            return #c, ghost, outside, right.alive, right.died==true,
                right.Position.X>580+G.data.outside, tracked
        ''')
        self.assertEqual(result, (10, 10, True, False, False, True, False))

    def test_his_coins_keep_their_own_yellow(self):
        # User request 2026-12-03: "spectral 한다해도 기본 노란색은 유지해줘".
        # Measured that day: the engine paints a GHOST coin grey and half
        # see-through (0.2, 0.5 alpha, 0.69 offset) in every update of the
        # coin; set back after it, the coin renders in its own colour.
        result = self.run_lua('''
            local g=greed(); ours[g]=true; g.State=13; T.force(g,'ring')
            for _=1,G.data.ring.first do step(g) end
            local c=coins()
            local own=Isaac.Spawn(9,7,0,Vector(320,220),Vector(0,5),g)
            own.Color=Color(1,0.9,0.4,1,0,0,0)
            local bad=0
            for _=1,10 do
                step(g)
                for _,e in ipairs(c) do
                    if e.alive and (e.Color.R~=1 or e.Color.A~=1 or e.Color.RO~=0) then bad=bad+1 end
                end
            end
            return #c, bad, own.flags, own.Color.R, own.Color.G, own.Color.B, own.Color.A, own.Color.RO
        ''')
        self.assertEqual(result, (10, 0, 16, 1, 0.9, 0.4, 1, 0))

    def test_his_own_three_shots_pass_rocks_too(self):
        # his three-shot attack comes out as coins (plunder.lua); they are
        # adopted once with the same flag, and nobody else's coin is touched
        result = self.run_lua('''
            local g=greed(); ours[g]=true
            step(g)
            local own=Isaac.Spawn(9,7,0,Vector(320,220),Vector(0,5),g)
            local other=Isaac.Spawn(9,7,0,Vector(100,220),Vector(0,5),entity(50,0,Vector(0,0)))
            step(g); step(g)
            local n=0
            for _,r in ipairs(T.shots()) do if r.ptr.Ref==own then n=n+1 end end
            return own.flags, n, other.flags, #T.shots()
        ''')
        self.assertEqual(result, (16, 1, 0, 1))

    def test_clear_takes_every_coin_mark_and_bomb_coin(self):
        result = self.run_lua('''
            local g=greed(); ours[g]=true; g.State=13; T.force(g,'rain')
            for _=1,G.data.rain.first+G.data.rain.warn+2 do step(g) end
            T.force(g,'ring'); g.State=13
            for _=1,20 do step(g) end
            local before=0; for _,e in ipairs(spawned) do if e.alive then before=before+1 end end
            G.clear()
            local after=0; for _,e in ipairs(spawned) do if e.alive then after=after+1 end end
            return before>0, after, #T.shots(), #T.drops(), #T.minions(), T.runs()[g]==nil
        ''')
        self.assertEqual(result, (True, 0, 0, 0, 0, True))


if __name__ == '__main__':
    unittest.main()
