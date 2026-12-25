"""묠니르 (Mjolnir) through its shipped Lua: Holy Light's neutral answer turns
the attack into the Forgotten's bone club drawn as a hammer (docs/items/mjolnir.md).
Covers the numbers (copy scale, lightning chance, field radius), the damage
override of the club's swing and throw, the weapon and multishot rules, the
throw's plant, recall and catch with marks, field and ring, the resets, and the
registry row and EID text. These are Lua regressions with doubles, not proof of
engine behaviour (`cb test mjolnir <case>`).
"""
from pathlib import Path
import re
import unittest

from lupa.lua53 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]


def source(name):
    return (ROOT / (name.replace('.', '/') + '.lua')).read_text(encoding='utf-8')


SETUP = r'''
package=nil
local cache={}
calls={}
cache['scripts.lib.sound_volume']={volume=function(v) return v end}
cache['scripts.lib.damage_provenance']={
    getEligiblePlayerAttack=function(src,extra) return extra.Entity,src.Entity,{procChain={}} end,
    markTriggeredAttack=function(e,key,snapshot) e.procKey=key; e.inherited=snapshot end,
    withTriggeredSource=function(_,key,_,_,fn) calls[#calls+1]=key; return fn() end,
    hasAppliedDamageCallback=function() return true end}
function ConchBlessingRequire(name)
    if not cache[name] then cache[name]=load(loadsource(name),name)() end
    return cache[name]
end
local V={}
V.__index=V
Vector=setmetatable({},{__call=function(_,x,y) return setmetatable({X=x,Y=y},V) end})
V.__add=function(a,b) return Vector(a.X+b.X,a.Y+b.Y) end
V.__sub=function(a,b) return Vector(a.X-b.X,a.Y-b.Y) end
V.__mul=function(a,b) if type(a)=='number' then a,b=b,a end return Vector(a.X*b,a.Y*b) end
function V:Length() return math.sqrt(self.X*self.X+self.Y*self.Y) end
function V:Distance(o) return (self-o):Length() end
function V:Resized(n) local l=self:Length(); return Vector(self.X/l*n,self.Y/l*n) end
function V:GetAngleDegrees() return math.deg(math.atan(self.Y,self.X)) end
function V:Dot(o) return self.X*o.X+self.Y*o.Y end
function V:LengthSquared() return self.X*self.X+self.Y*self.Y end
Vector.Zero=Vector(0,0)
function Color(...) return {...} end
function EntityRef(e) return {Entity=e} end
function EntityPtr(e) return {Ref=e} end
function GetPtrHash(e) return e.hash end
CacheFlag={CACHE_WEAPON=1<<31}
ButtonAction={ACTION_SHOOTLEFT=4,ACTION_SHOOTRIGHT=5,ACTION_SHOOTUP=6,ACTION_SHOOTDOWN=7}
pressed={}
Input={IsActionPressed=function(action,index) return pressed[action]==true end}
WeaponType={WEAPON_TEARS=1,WEAPON_BRIMSTONE=2,WEAPON_LASER=3,WEAPON_KNIFE=4,WEAPON_BOMBS=5,WEAPON_ROCKETS=6,
    WEAPON_MONSTROS_LUNGS=7,WEAPON_LUDOVICO_TECHNIQUE=8,WEAPON_TECH_X=9,WEAPON_BONE=10,WEAPON_NOTCHED_AXE=11,
    WEAPON_URN_OF_SOULS=12,WEAPON_SPIRIT_SWORD=13,WEAPON_FETUS=14,WEAPON_UMBILICAL_WHIP=15}
EntityType={ENTITY_PLAYER=1,ENTITY_FAMILIAR=3,ENTITY_LASER=7,ENTITY_KNIFE=8,ENTITY_EFFECT=1000}
TearFlags={TEAR_JACOBS=1<<55}
EffectVariant={BOMB_CRATER=18,LASER_IMPACT=50,HAEMO_TRAIL=111,BRIMSTONE_BALL=113}
TearVariant={BLOOD=1,FETUS=50}
spawned={}
exploded={}
shakes=0
EntityPartition={ENEMY=8,PICKUP=16}
PickupVariant={PICKUP_COIN=20,PICKUP_KEY=30,PICKUP_CHEST=50,PICKUP_COLLECTIBLE=100,PICKUP_BIGCHEST=340,PICKUP_TROPHY=370,PICKUP_BED=380}
pickups={}
EntityFlag={FLAG_FRIENDLY=1<<29}
GridEntityType={GRID_TNT=12,GRID_POOP=14,GRID_FIREPLACE=13}
CallbackPriority={LATE=1000}
ModCallbacks={MC_EVALUATE_CACHE=8,MC_EVALUATE_MULTI_SHOT_PARAMS=1251,MC_PRE_BACKDROP_RENDER_WALLS=1105}
registered={}
plain={}
ConchBlessing={AddPriorityCallback=function(_,cb,prio,fn,filter)
    registered[#registered+1]={cb=cb,prio=prio,fn=fn,filter=filter} end,
    AddCallback=function(_,cb,fn,filter) plain[#plain+1]={cb=cb,fn=fn,filter=filter} end}
renders={}
function Sprite()
    local s={Scale=Vector(1,1),Rotation=0}
    function s:Load(path) self.path=path end
    function s:SetFrame(anim) self.anim=anim end
    function s:ReplaceSpritesheet() end
    function s:LoadGraphics() end
    function s:Render(pos) renders[#renders+1]={x=pos.X,y=pos.Y,alpha=self.Color and self.Color[4],color=self.Color,
        length=self.Scale and self.Scale.X, tall=self.Scale and self.Scale.Y, path=self.path, anim=self.anim,
        rotation=self.Rotation} end
    return s
end
played={}
function SFXManager() return {Play=function(_,id,volume,delay,loop,pitch) played[#played+1]=id
    sounds[#sounds+1]={id=id,volume=volume,pitch=pitch} end} end
sounds={}
frame=0
players={}
knives={}
enemies={}
local serial=0
local function entity(t)
    serial=serial+1
    t.hash=serial
    t.data=t.data or {}
    function t:GetData() return self.data end
    function t:Exists() return not self.removed end
    return t
end
Isaac={
    GetItemIdByName=function(n) return n=='Mjolnir' and 700 or n=='Wave' and 701 or -1 end,
    GetSoundIdByName=function(n) return #n end,
    GetPlayer=function(i) return players[i+1] end,
    GetFrameCount=function() return frame end,
    FindByType=function(kind,variant,sub)
        local out={}
        -- a knife removed this update is still listed until it ends, its data
        -- gone (`cb test mjolnir shots`: a spin's clubs let go were taken for a
        -- familiar's own, and it threw twice)
        if kind==8 then for _,k in ipairs(knives) do
            if (not k.removed or k.removedAt==frame) and (variant==nil or k.Variant==variant) and (sub==nil or k.SubType==sub) then out[#out+1]=k end
        end end
        return out end,
    FindInRadius=function(pos,r,part) local out={}
        for _,e in ipairs(part==16 and pickups or enemies) do if not e.removed and e.Position:Distance(pos)<=r then out[#out+1]=e end end
        return out end,
    WorldToScreen=function(p) return p end,
    WorldToRenderPosition=function(p) return p end,
    Explode=function(pos,source,damage) exploded[#exploded+1]={pos=pos,source=source,damage=damage} end,
    Spawn=function(kind,variant,sub,pos) local e={Type=kind,Variant=variant,Position=pos,SpriteScale=Vector(1,1)}
        function e:Exists() return not self.removed end
        function e:Remove() self.removed=true end
        spawned[#spawned+1]=e; return e end}
function Game() return {GetFrameCount=function() return frame end, GetNumPlayers=function() return #players end,
    ShakeScreen=function() shakes=shakes+1 end,
    GetRoom=function() return {GetClampedPosition=function(_,pos) return pos end} end} end
function player(copies)
    local p=entity({Type=1,Variant=0,SubType=0,Position=Vector(100,300),Velocity=Vector(0,0),Damage=4,Luck=0,
        TearRange=260,MaxFireDelay=21,copies=copies or 1,dead=false,aim=Vector(0,0),enabled={},rolls={},ControllerIndex=0,shots=1})
    function p:ToPlayer() return self end
    function p:ToNPC() return nil end
    function p:IsDead() return self.dead end
    function p:GetCollectibleNum(id) return id==700 and self.copies or id==701 and (self.waves or 0) or 0 end
    function p:GetWeapon(slot) local me=self return {GetCharge=function() return me.charge or 0 end,
        SetCharge=function(_,v) me.charge=v; me.cleared=(me.cleared or 0)+1 end,
        GetModifiers=function() return me.modifiers or 0 end} end
    function p:HasCollectible(id) return (id==118 and self.brimstone) or (id==168 and self.epic) or false end
    function p:GetMultiShotParams() local me=self return {GetNumTears=function() return me.shots end} end
    function p:GetMultiShotPositionVelocity(i,w,aim,speed,params)   -- the shots 10 degrees apart round the aim
        local a=math.rad(aim:GetAngleDegrees()+(i-(self.shots-1)/2)*10)
        return {Velocity=Vector(math.cos(a)*speed,math.sin(a)*speed)} end
    function p:EnableWeaponType(w,on) self.enabled[w]=on end
    function p:GetShootingInput() return self.aim end
    function p:SetCanShoot(v) self.canShoot=v end
    function p:CanShoot() return self.canShoot~=false end
    -- the engine's FireKnife: a bone club of `parent`'s (see `club` and `engine`)
    function p:FireKnife(parent, offset, cant, sub, variant)
        local k=club(parent); k.Variant=variant or 1; k.made=true; return k end
    function p:GetCollectibleRNG() local me=self return {RandomFloat=function() return table.remove(me.rolls,1) or 0.99 end,
        RandomInt=function(_,n) return math.min(n-1, math.floor((table.remove(me.rolls,1) or 0.99)*n)) end} end
    players[#players+1]=p
    return p
end
function sprite()
    local s={sheet='gfx/effects/effect_boneclub.png',loads=0,anim='Idle',frame=0,PlaybackSpeed=1}
    function s:GetAnimation() return self.anim end
    function s:GetFrame() return self.frame end
    function s:GetLayer(i) local me=self return {GetSpritesheetPath=function() return me.sheet end} end
    function s:ReplaceSpritesheet(i,path) self.sheet=path end
    function s:LoadGraphics() self.loads=self.loads+1 end
    return s
end
function club(owner)
    local k=entity({Type=8,Variant=1,SubType=0,Parent=owner,Position=owner.Position,PositionOffset=Vector(0,0),Visible=true,Scale=1,SpriteScale=Vector(1,1),
        Rotation=0,flying=false,velocity=0,distance=0,spr=sprite()})
    function k:ToKnife() return self end
    function k:ToPlayer() return nil end
    function k:GetSprite() return self.spr end
    function k:IsFlying() return self.flying end
    function k:GetKnifeVelocity() return self.velocity end
    function k:SetKnifeVelocity(v) self.velocity=v end
    function k:GetKnifeDistance() return self.distance end
    function k:SetKnifeDistance(d) self.distance=d end
    function k:Reset() self.flying=false; self.velocity=0; self.distance=0; self.Position=self.Parent.Position end
    function k:Remove() if not self.removed then self.removed=true; self.removedAt=frame; self.data={} end end
    function k:RemoveFromHitList(e) if self.hitList then self.hitList[e]=nil end end
    -- as measured (`cb test mjolnir clubshoot`): out to 1.035 x charge x range + 8.4,
    -- slowing 1.5 an update, then home
    function k:Shoot(charge,range) self.flying=true; self.shot=range; self.distance=0
        self.target=1.035*charge*range+8.4; self.velocity=math.sqrt(2*1.5*self.target) end
    knives[#knives+1]=k
    return k
end
-- The engine's update of every flying club, before the mod's. As measured
-- (`cb test mjolnir turnknife`) the velocity drops 1.5 an update, is still a
-- little over 0 the update it gets out, and turns the next; with Brimstone the
-- engine fires Mom's Knives off it from that turn on (`turnKnives`).
turnKnives=0
function engine()
    for _,k in ipairs(knives) do
        if k.flying and not k.removed and k.SubType~=4 then
            k.distance=k.distance+k.velocity
            k.velocity=k.velocity-1.5
            if k.target and k.distance>=k.target then k.distance=k.target; k.velocity=0.3; k.target=nil end
            if k.velocity<=0 then turnKnives=turnKnives+2 end
            if k.distance<=0 and k.velocity<0 then k.flying=false; k.distance=0; k.velocity=0 end
            local a=math.rad(k.Rotation)
            k.Position=k.Parent.Position+Vector(math.cos(a),math.sin(a))*k.distance
            contact(k)
        end
    end
end
-- The engine's contact hit of a flying club, as measured for the spin's clubs
-- (`cb test mjolnir spinclub`): an enemy it touches takes its CollisionDamage
-- through the damage callbacks, once, until the club takes it off its hit list.
-- (The thrown club's hits are given by hand in the tests that need them.)
function contact(k)
    if not k:GetData().cbMjolnirSpin then return end
    k.hitList=k.hitList or {}
    for _,e in ipairs(enemies) do
        if not e.removed and not k.hitList[e] and e.Position:Distance(k.Position)<=14+e.Size then
            k.hitList[e]=true
            local out=M.onEntityTakeDamage(nil,e,k.CollisionDamage or 0,0,EntityRef(k),0,nil)
            local amount=out and out.Damage or k.CollisionDamage
            e:TakeDamage(amount)
            M.onPostEntityTakeDamage(nil,e,amount,0,EntityRef(k),0,nil)
        end
    end
end
function hitbox(parent)
    local k=entity({Type=8,Variant=1,SubType=4,Scale=1,SpriteScale=Vector(1,1),spr=sprite()})
    function k:ToKnife() return self end
    function k:GetSprite() return self.spr end
    function k:ToPlayer() return nil end
    function k:GetHitboxParentKnife() return parent end
    knives[#knives+1]=k
    return k
end
function enemy(x,y)
    local e=entity({Type=10,Variant=0,SubType=0,Position=Vector(x,y),Velocity=Vector(1,1),Size=10,taken={},frozen=0})
    function e:ToNPC() return self end
    function e:ToPlayer() return nil end
    function e:IsDead() return false end
    function e:IsVulnerableEnemy() return true end
    function e:IsActiveEnemy() return true end
    function e:HasEntityFlags() return false end
    function e:TakeDamage(n) self.taken[#self.taken+1]=n end
    function e:AddFreeze(_,duration) self.frozen=self.frozen+1; self.freezeTicks=duration end
    function e:SetColor() end
    function e:AddVelocity(v) self.Velocity=self.Velocity+v end
    enemies[#enemies+1]=e
    return e
end
function pickup(x,y,variant,price)
    local e=entity({Type=5,Variant=variant or 20,SubType=1,Position=Vector(x,y),Velocity=Vector(0,0),Size=12,Price=price or 0})
    function e:ToPickup() return self end
    function e:IsDead() return self.dead==true end
    function e:IsShopItem() return self.Price~=0 end
    pickups[#pickups+1]=e
    return e
end
M=ConchBlessingRequire('scripts.items.collectibles.mjolnir')
T=M._test
function tick() frame=frame+1; engine(); M.onUpdate() end
-- every hammer of `p`'s in `state`
function hammers(p, state)
    local out={}
    for _,h in ipairs((T.state(p) or {}).hammers or {}) do if state==nil or h.state==state then out[#out+1]=h end end
    return out
end
-- A held throw: `held` updates of the press along `aim` (MaxFireDelay 21: 75 is
-- the farthest, 238 px), then let go.
function throw(p, held, aim)
    p.aim=aim or Vector(1,0)
    for i=1,held or 40 do tick() end
    p.aim=Vector(0,0); tick()
end
-- Updates until `p`'s throw is planted (at most n); how many it took.
function land(p, n)
    for i=1,n or 60 do
        if T.state(p).phase=='planted' then return i-1 end
        tick()
    end
end
-- Updates until every hammer is home.
function home(p, n)
    for i=1,n or 60 do
        if T.state(p).phase=='hand' then return i-1 end
        tick()
    end
end
'''


class MjolnirTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.globals().loadsource = source
        self.lua.execute(SETUP)

    def run_lua(self, code):
        return self.lua.execute(code)

    def test_current_preserves_both_strokes_and_measures_once_per_segment(self):
        self.run_lua("""
            local pixel,draws={},{}
            function pixel:Render(pos)
                draws[#draws+1]={pos=pos,angle=self.Rotation,w=self.Scale.X,h=self.Scale.Y,color=self.Color}
            end
            local vec=getmetatable(Vector.Zero)
            local angle,measured=vec.GetAngleDegrees,0
            function vec:GetAngleDegrees() measured=measured+1; return angle(self) end
            for _,target in ipairs({Vector(115,17),Vector(15,-83),Vector(-30,86)}) do
                draws={}; measured=0
                M.drawSpark(pixel,Vector(15,17),target,173,47)
                assert(#draws==10 and measured==5)
                for i=1,10,2 do
                    local a,b=draws[i],draws[i+1]
                    assert(a.h==3 and b.h==1 and a.w==b.w and a.angle==b.angle)
                    assert(a.pos.X==b.pos.X and a.pos.Y==b.pos.Y and a.color[4]==6/16 and b.color[4]==15/16)
                    local endpoint=draws[i+2] and draws[i+2].pos or target
                    assert(math.abs(a.pos.X+a.w*math.cos(math.rad(a.angle))-endpoint.X)<1e-6)
                    assert(math.abs(a.pos.Y+a.w*math.sin(math.rad(a.angle))-endpoint.Y)<1e-6)
                end
            end
            M.drawSpark(pixel,Vector.Zero,Vector(.1,0),1,0)
            assert(#draws==10 and measured==5)
        """)

    # ------------------------------------------------------------ numbers
    def test_copies_grow_the_hammer_by_a_quarter_each_without_a_cap(self):
        got = self.run_lua('return T.copyScale(1), T.copyScale(2), T.copyScale(5), T.copyScale(13)')
        self.assertEqual(tuple(got), (1, 1.25, 2, 4))

    def test_lightning_chance_is_twenty_percent_plus_four_per_luck_unclamped(self):
        got = self.run_lua('''return T.boltChance(0), T.boltChance(5), T.boltChance(-5), T.boltChance(25),
            T.rolls(0.19, 0), T.rolls(0.2, 0), T.rolls(0.999, 20), T.rolls(0, -6)''')
        self.assertAlmostEqual(got[0], 0.2)
        self.assertAlmostEqual(got[1], 0.4)
        self.assertAlmostEqual(got[2], 0.0)
        self.assertAlmostEqual(got[3], 1.2)
        self.assertEqual(tuple(got[4:]), (True, False, True, False))

    def test_field_radius_reaches_the_ring_drawn_range_times_fifteen_hundredths_px(self):
        # TearRange 260: the ring is 39 screen px, 60 world units
        self.assertAlmostEqual(self.run_lua('return T.fieldRadius(260)'), 60)

    # ------------------------------------------------------------ registrations
    def test_the_weapon_rule_runs_late_and_multishot_is_left_to_the_engine(self):
        # User: "멀티샷 복구해도될듯? 묠니르 중첩은 그대로해주고".
        got = self.run_lua('''local out={}
            for _,r in ipairs(registered) do out[#out+1]=r.cb..':'..r.prio..':'..tostring(r.filter) end
            return table.concat(out,' '), M.onMultiShotParams==nil''')
        self.assertEqual(got[0], '8:1000:%d' % (1 << 31))
        self.assertTrue(got[1])

    def test_the_club_replaces_every_other_weapon(self):
        got = self.run_lua('''
            local p=player(1)
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            local off={}
            for name,w in pairs(WeaponType) do if p.enabled[w]==false then off[#off+1]=name end end
            table.sort(off)
            local q=player(0)
            M.onEvaluateCache(nil,q,CacheFlag.CACHE_WEAPON)
            return p.enabled[WeaponType.WEAPON_BONE], table.concat(off,' '), next(q.enabled)==nil''')
        self.assertTrue(got[0])
        for name in ('WEAPON_TEARS', 'WEAPON_BRIMSTONE', 'WEAPON_KNIFE', 'WEAPON_SPIRIT_SWORD', 'WEAPON_FETUS',
                     'WEAPON_LUDOVICO_TECHNIQUE', 'WEAPON_TECH_X', 'WEAPON_UMBILICAL_WHIP'):
            self.assertIn(name, got[1])
        self.assertNotIn('WEAPON_BONE', got[1])
        self.assertTrue(got[2])

    def test_every_hammer_multishot_throws_plants_with_its_own_field_and_rings(self):
        # User: "전부 박히고 각자 장판인데 wave가 파동하는것도 전부 동일하게. 그냥
        # 동일하게 작동하는 망치박히는거야", "멀티샷 쏜거 왜 내가 움직일때마다 위치가
        # 움직이는거지": one engine club along each shot, each pinned where it stopped.
        got = self.run_lua('''
            local rings={}
            ConchBlessing.wave={fireRing=function(player,at) rings[#rings+1]=at.X..','..at.Y end, fireFrom=function() end}
            local p=player(1); p.shots=3; local k=club(p)
            tick()
            throw(p, 75); land(p)
            local st=T.state(p)
            local planted=hammers(p,'planted')
            local hidden = k.Visible==false
            for _,h in ipairs(planted) do hidden = hidden and h.knife==nil end
            for _,x in ipairs(knives) do if not x.removed and x:GetData().cbMjolnirHammer then hidden=false end end
            local craters=0 for _,e in ipairs(spawned) do if e.Variant==18 and not e.removed then craters=craters+1 end end
            local landing=#rings
            local a, mid = planted[1].spot, planted[2].spot           -- 41 px apart: the fields overlap
            local nearA, all = enemy(a.X, a.Y-50), enemy(mid.X, mid.Y)
            for i=1,30 do tick() end
            local snap={nearA.frozen, #nearA.taken, all.frozen, #all.taken}
            p.Position=Vector(60,200); tick()                        -- the holder moves: every spot stays
            local stays = planted[1].spot.X==a.X and planted[1].spot.Y==a.Y
            local pulses=#rings-landing
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0)
            local back=#hammers(p,'back')
            home(p)
            local shown = k.Visible==true and #hammers(p)==0
            local left=0 for _,e in ipairs(spawned) do if e.Variant==18 and not e.removed then left=left+1 end end
            ConchBlessing.wave=nil
            return #planted, hidden, craters, landing, pulses, snap[1], snap[2], snap[3], snap[4], stays, back, shown, left''')
        self.assertEqual(tuple(got[0:2]), (3, True))  # three hammers planted, drawn, no club of the engine's left
        self.assertEqual(got[2], 3)                   # a crater under each
        self.assertEqual(tuple(got[3:5]), (3, 3))     # a ring from each as they land and each second
        self.assertEqual(tuple(got[5:7]), (1, 1))     # one field: paralysed and hit once in those 30 updates
        self.assertEqual(tuple(got[7:9]), (3, 3))     # in all three: by each
        self.assertTrue(got[9])                       # the holder moving moves no spot
        self.assertEqual(got[10], 3)                  # called back: all three fly home
        self.assertTrue(got[11])                      # the bone shown again
        self.assertEqual(got[12], 0)                  # and the craters gone

    def test_an_extra_clubs_hits_follow_the_hammer_rules(self):
        got = self.run_lua('''
            local p=player(1); local k=club(p)
            local e2=club(p); e2.Parent=k; e2.SpawnerEntity=p
            local hb=hitbox(e2); local e=enemy(200,300)
            local swing=M.onEntityTakeDamage(nil,e,12,0,EntityRef(p),0,EntityRef(hb)).Damage
            local throw=M.onEntityTakeDamage(nil,e,6,0,EntityRef(e2),0,nil).Damage
            M.onPostEntityTakeDamage(nil,e,4,0,EntityRef(e2),0,nil)
            return swing, throw, T.state(p).marks[GetPtrHash(e)]~=nil''')
        self.assertAlmostEqual(got[0], 4)    # 12 native (3x) -> 1x the holder's 4
        self.assertAlmostEqual(got[1], 4)    # 6 native (1.5x) -> 1x
        self.assertTrue(got[2])              # its throw marks too

    # ------------------------------------------------------------ damage
    def test_swing_and_throw_deal_the_holders_damage_times_the_copy_scale(self):
        got = self.run_lua('''
            local p=player(1); local k=club(p); local hb=hitbox(k); local e=enemy(200,300)
            local swing=M.onEntityTakeDamage(nil,e,12,0,EntityRef(p),0,EntityRef(hb)).Damage
            local throw=M.onEntityTakeDamage(nil,e,6,0,EntityRef(k),0,nil).Damage
            p.copies=5
            local swing5=M.onEntityTakeDamage(nil,e,12,0,EntityRef(p),0,EntityRef(hb)).Damage
            local plain=M.onEntityTakeDamage(nil,e,12,0,EntityRef(p),0,nil)
            local other=player(0); local ok=club(other); local ohb=hitbox(ok)
            local foreign=M.onEntityTakeDamage(nil,e,12,0,EntityRef(other),0,EntityRef(ohb))
            return swing, throw, swing5, plain==nil, foreign==nil''')
        self.assertEqual(tuple(got), (4, 4, 8, True, True))

    def test_a_swing_hit_rolls_lightning_per_enemy_and_strikes_on_the_update(self):
        got = self.run_lua('''
            DamageFlag={DAMAGE_IGNORE_ARMOR=1<<30}
            local p=player(1); local k=club(p); local hb=hitbox(k)
            local a,b=enemy(130,300),enemy(130,320)
            local damage=a.TakeDamage
            function a:TakeDamage(amount,flags,source)
                assert(flags==1<<30 and source.Entity==p)
                damage(self,amount)
            end
            p.rolls={0.1,0.5}
            M.onPostEntityTakeDamage(nil,a,4,0,EntityRef(p),0,EntityRef(hb))
            M.onPostEntityTakeDamage(nil,b,4,0,EntityRef(p),0,EntityRef(hb))
            local before=#a.taken
            tick()
            return before, a.taken[1], #b.taken, calls[1]''')
        self.assertEqual(tuple(got), (0, 12, 0, 'mjolnir_bolt'))   # lightning 3x (user: "번개 데미지는 일괄적으로 3배로 올려")

    def test_current_and_thor_bolts_bypass_armor_but_recall_shockwave_does_not(self):
        self.run_lua('''
            DamageFlag={DAMAGE_IGNORE_ARMOR=1<<30}
            local p=player(1)
            local e=enemy(p.Position.X+20,p.Position.Y)
            local hits={}
            function e:TakeDamage(amount,flags,source)
                assert(source.Entity==p)
                hits[#hits+1]={amount,flags}
            end
            ConchBlessing.thor.active=function() return true end
            ConchBlessing.thor.gaugeFull=function() return 320 end
            M.weakHit(p,e,1)
            M.strike(p,e,1,true)
            M.strike(p,e,1,nil,true)
            M.thunderRing(p,1)
            assert(#hits==5)
            for i,amount in ipairs({2,20,20,20,4}) do
                assert(hits[i][1]==amount and hits[i][2]==(i==5 and 0 or 1<<30))
            end
        ''')

    def test_a_swing_hit_knocks_the_enemy_away_from_the_swinger(self):
        # User: "기본넉백 넣어줘 평타에".
        got = self.run_lua('''
            local p=player(1); local k=club(p); local hb=hitbox(k)
            local e=enemy(130,300); e.Velocity=Vector(0,0)
            local boss=enemy(100,340); boss.Velocity=Vector(0,0); function boss:IsBoss() return true end
            local path=enemy(160,300); path.Velocity=Vector(0,0)
            p.rolls={0.9,0.9}
            M.onPostEntityTakeDamage(nil,e,4,0,EntityRef(p),0,EntityRef(hb))
            M.onPostEntityTakeDamage(nil,boss,4,0,EntityRef(p),0,EntityRef(hb))
            M.onPostEntityTakeDamage(nil,path,4,0,EntityRef(k),0,nil)    -- a thrown hit: no push
            return e.Velocity.X, e.Velocity.Y, boss.Velocity.Y, path.Velocity.X''')
        self.assertAlmostEqual(got[0], 8)     # straight away from the holder at (100, 300)
        self.assertAlmostEqual(got[1], 0)
        self.assertAlmostEqual(got[2], 4)     # half on a boss
        self.assertAlmostEqual(got[3], 0)

    def test_a_drawn_hammer_puts_out_fires_and_hits_tnt_and_poop_where_it_passes_and_lands(self):
        # User: "망치가 눈물, 불 끌수있게해주고 tnt?도 상호작용할수있게해줘".
        got = self.run_lua('''
            local fire={Type=33,Variant=0,SubType=0,Position=Vector(300,300),Size=12,taken={},hash=50001}
            function fire:Exists() return true end
            function fire:TakeDamage(n) self.taken[#self.taken+1]=n end
            local far={Type=33,Variant=0,SubType=0,Position=Vector(300,380),Size=12,taken={},hash=50002}
            function far:Exists() return true end
            function far:TakeDamage(n) self.taken[#self.taken+1]=n end
            local find=Isaac.FindByType
            Isaac.FindByType=function(kind,...) if kind==33 then return {fire,far} end return find(kind,...) end
            local grids={[5]={kind=12},[9]={kind=14},[11]={kind=2}}   -- TNT, poop, a rock
            local damaged={}
            local game=Game
            Game=function()
                local g=game()
                g.GetRoom=function() return {GetClampedPosition=function(_,pos) return pos end,
                    GetGridIndex=function(_,pos) return math.floor(pos.X/40)+math.floor(pos.Y/1000)*100 end,
                    GetGridEntity=function(_,i) local row=grids[i]
                        return row and {GetType=function() return row.kind end} end,
                    DamageGrid=function(_,i,n) damaged[#damaged+1]=i..':'..n end} end
                return g end
            local p=player(1); club(p)
            local hits={}
            T.hitWorld(p, Vector(100,300), Vector(320,300), 16, 12, hits)       -- a pass
            T.hitWorld(p, Vector(100,300), Vector(320,300), 16, 12, hits)       -- the same pass again
            local spin={}
            T.hitWorld(p, Vector(290,300), Vector(310,300), 16, 12, spin, 10)
            frame=frame+5; T.hitWorld(p, Vector(290,300), Vector(310,300), 16, 12, spin, 10)
            frame=frame+10; T.hitWorld(p, Vector(290,300), Vector(310,300), 16, 12, spin, 10)
            T.hitWorld(p, Vector(370,300), Vector(370,300), 16, 12, {})          -- a hammer landing on the poop
            Isaac.FindByType=find; Game=game
            return #fire.taken, fire.taken[1], #far.taken, table.concat(damaged,',')''')
        self.assertEqual(got[0], 3)                 # once for the pass, twice for the spin 15 apart
        self.assertEqual(got[1], 12)                # the hammer's damage
        self.assertEqual(got[2], 0)                 # 80 px off the path: untouched
        self.assertIn('5:12', got[3])               # the TNT it passed over, once a pass
        self.assertEqual(got[3].count('5:'), 1)
        self.assertIn('9:12', got[3])               # the poop it landed on
        self.assertNotIn('11:', got[3])             # never a rock

    def test_terrain_permissions_follow_rolled_attack_flags_and_native_grid_destruction(self):
        got = self.run_lua('''
            TearFlags={TEAR_ACID=1,TEAR_ROCK=2,TEAR_EXPLOSIVE=4,TEAR_NO_GRID_DAMAGE=8}
            local p=player(1)
            local k=club(p)
            local grids={[1]=Vector(120,300),[2]=Vector(200,300),[3]=Vector(300,300),[4]=Vector(80,300),[5]=Vector(200,380)}
            local hits={}
            local room={GetGridIndex=function(_,v)
                    local best,dist=-1,20
                    for i,at in pairs(grids) do if at:Distance(v)<=dist then best,dist=i,at:Distance(v) end end
                    return best end,
                GetGridPosition=function(_,i) return grids[i] end,
                GetGridEntity=function(_,i) return i~=3 and grids[i] and {} or nil end,
                GetDoor=function(_,slot) return slot==0 and {Position=grids[3]} or nil end,
                DestroyGridWithSource=function(_,i,immediate,ref)
                    assert(immediate and ref.Entity==p); hits[#hits+1]=i end}
            Game=function() return {GetRoom=function() return room end} end
            local function count(flags)
                k:GetData().cbMjolnirTerrain=nil; k.TearFlags=flags
                local attack=M.terrain.forKnife(k)
                hits={}
                M.terrain.hit(p,attack,Vector(100,300),Vector(300,300),12,Vector(100,300))
                M.terrain.hit(p,attack,Vector(100,300),Vector(300,300),12,Vector(100,300))
                table.sort(hits)
                return table.concat(hits,',')
            end
            return count(0),count(1),count(2),count(4),count(9),count(10),count(12)''')
        self.assertEqual(got, ('', '1,2,3', '1,2,3', '1,2,3', '', '', ''))

    def test_returning_hammer_keeps_the_rolled_permission_after_the_knife_is_removed(self):
        got = self.run_lua('''
            TearFlags={TEAR_ACID=1,TEAR_ROCK=2,TEAR_EXPLOSIVE=4,TEAR_NO_GRID_DAMAGE=8}
            local p=player(1); local k=club(p); k.TearFlags=2
            local attack=M.terrain.forKnife(k)
            k.TearFlags=0; k:Remove()
            local hits=0
            local room={GetGridIndex=function() return 1 end, GetGridPosition=function() return Vector(200,300) end,
                GetGridEntity=function() return {} end, DestroyGrid=function(_,index,immediate)
                    assert(index==1 and immediate); hits=hits+1 end}
            Game=function() return {GetRoom=function() return room end} end
            M.terrain.hit(p,attack,Vector(220,300),Vector(180,300),16)
            M.terrain.hit(p,attack,Vector(220,300),Vector(180,300),16)
            M.terrain.newPass(attack)
            M.terrain.hit(p,attack,Vector(220,300),Vector(180,300),16)
            return hits''')
        self.assertEqual(got, 2)

    def test_terrain_destruction_falls_back_if_the_sourced_binding_rejects_the_entity_reference(self):
        got = self.run_lua('''
            TearFlags={TEAR_ROCK=2}
            local p=player(1); local k=club(p); k.TearFlags=2
            local attack=M.terrain.forKnife(k)
            local rejected, destroyed=0,0
            local room={GetGridIndex=function() return 1 end, GetGridPosition=function() return Vector(200,300) end,
                GetGridEntity=function() return {} end,
                DestroyGridWithSource=function() rejected=rejected+1; error('EntityRef expected, got table') end,
                DestroyGrid=function(_,index,immediate) assert(index==1 and immediate); destroyed=destroyed+1 end}
            Game=function() return {GetRoom=function() return room end} end
            M.terrain.hit(p,attack,Vector(200,300),Vector(200,300),16)
            M.terrain.newPass(attack)
            M.terrain.hit(p,attack,Vector(200,300),Vector(200,300),16)
            return rejected, destroyed''')
        self.assertEqual(got, (1, 2))

    def test_with_an_item_whose_charge_is_held_our_bar_shows_the_throws_charge(self):
        # User: "차지바가 계속 사라지는 문제도있네".
        got = self.run_lua('''
            local p=player(1); local k=club(p); p.brimstone=true; tick()
            local function bar()
                renders={}; M.onRoomRender()
                for _,r in ipairs(renders) do if r.path=='gfx/chargebar.anm2' then return r end end
            end
            local idle=bar()
            p.aim=Vector(1,0)
            for i=1,30 do p.charge=i+1; tick() end
            local mid=bar()
            for i=1,60 do p.charge=i+1; tick() end
            local full=bar()
            p.aim=Vector(0,0); p.charge=0; tick()
            local gone=bar()
            frame=frame+30
            local after=bar()
            return idle==nil, mid and mid.anim, full and full.anim, gone and gone.anim, after==nil,
                mid and mid.x-p.Position.X, mid and mid.y-p.Position.Y''')
        self.assertTrue(got[0])                     # nothing while not charging
        self.assertEqual(got[1], 'Charging')        # filling while held
        self.assertIn(got[2], ('StartCharged', 'Charged'))   # full at the farthest throw
        self.assertEqual(got[3], 'Disappear')       # let go
        self.assertTrue(got[4])
        self.assertEqual((got[5], got[6]), (12, -35))   # where the engine draws its own

    def test_a_swing_hit_does_not_push_the_holder_back(self):
        got = self.run_lua('''
            local p=player(1); local k=club(p); local hb=hitbox(k); local e=enemy(130,300)
            p.Velocity=Vector(1.5,0)
            M.onEntityTakeDamage(nil,e,12,0,EntityRef(p),0,EntityRef(hb))
            p.Velocity=Vector(-6,0)    -- the engine's push after the hit
            M.onUpdate()               -- the same update
            return p.Velocity.X''')
        self.assertEqual(got, 1.5)

    # ------------------------------------------------------------ the throw
    def test_throw_plants_burns_and_comes_back_on_a_press_with_marks_and_ring(self):
        got = self.run_lua('''
            local p=player(1); local k=club(p)
            local path=enemy(220,300)                                  -- past the spin's reach and the field's
            tick()
            local skinned=k.spr.sheet
            throw(p, 75)
            local st=T.state(p)
            local h=hammers(p)[1]; local hk=h.knife.Ref
            local out = st.phase=='out' and hk.made==true and hk.flying and hk.Parent==p
                and hk.spr.sheet=='gfx/effects/conch_mjolnir_club.png' and k.Visible==false and not k.flying
            -- the engine's club passes through: the holder's damage, and marked
            local dealt=M.onEntityTakeDamage(nil,path,3.5,0,EntityRef(hk),0,nil).Damage
            M.onPostEntityTakeDamage(nil,path,4,0,EntityRef(hk),0,nil)
            land(p)
            local planted, spot, struck = st.phase, h.spot.X, path.taken[1]
            local crater; for _,e in ipairs(spawned) do if e.Variant==18 then crater=e end end
            local still = hk.removed==true and h.knife==nil and crater.SpriteScale.X==0.45 and shakes==1
            local near, far = enemy(h.spot.X,335), enemy(h.spot.X,400)
            for i=1,12 do tick() end
            local stays = h.state=='planted' and h.spot.X==spot
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0)
            local back, moved = st.phase, spot - h.at.X                 -- drawn flying home
            local gone = crater.removed==true
            local side=enemy(100,200)
            home(p)
            return skinned, out, dealt, planted, spot, struck, #near.taken, near.frozen, #far.taken, stays, back, moved,
                st.phase, path.taken[2], path.taken[3], side.taken[1], side.Velocity.Y < 0, still, gone,
                path.taken[4], k.Visible==true and p:CanShoot()''')
        self.assertEqual(got[0], 'gfx/effects/conch_mjolnir_club.png')
        self.assertTrue(got[1])              # the engine's own club flies from the holder, dressed; the bone stays hidden in hand
        self.assertAlmostEqual(got[2], 4)    # what it hits takes the holder's damage
        self.assertEqual(got[3], 'planted')
        self.assertAlmostEqual(got[4], 100 + 3.78 * 63, places=3)   # the farthest throw
        self.assertEqual(got[5], 12)         # the mark struck (3x) as it lands
        self.assertEqual(got[6], 1)          # hit as it is reached, again only after a second
        self.assertEqual(got[7], 1)          # paralysed once that second
        self.assertEqual(got[8], 0)          # outside the field
        self.assertTrue(got[9])              # it stays where it stopped
        self.assertEqual(tuple(got[10:13]), ('back', 20, 'hand'))   # called back: home at 20 an update
        self.assertEqual(got[13], 4)         # hit as it passes on its way home, the holder's damage
        self.assertEqual(sorted([got[14], got[19]]), [4, 12])  # caught: the mark's bolt 3x and the ring 1x
        self.assertEqual(got[15], 4)
        self.assertTrue(got[16])
        self.assertTrue(got[17])   # planted: the engine's club gone, a small crater, one shake
        self.assertTrue(got[18])   # called back: the crater gone
        self.assertTrue(got[20])   # home: the bone in hand again

    def test_the_recall_carries_the_loose_pickups_it_passes_home_and_leaves_the_rest(self):
        # User: "꽂힌거 다시 돌아오게 시킬 때, 아이템을 가져오게 가능한가?", "픽업만 다
        # 끌고오게". The holder at x 100, the hammer planted at x 338 on y 300.
        got = self.run_lua('''
            local p=player(1); club(p); tick()
            throw(p, 75); land(p)
            local h=hammers(p)[1]
            local sx=h.spot.X
            local beside=pickup(sx, 312)                         -- by the planted hammer
            local onPath=pickup(220, 292, 30)                    -- a key on its way home
            local item=pickup(sx, 288, 100)                      -- an item on its pedestal
            local priced=pickup(200, 306, 20, 5)                 -- a shop's coin
            local trophy=pickup(260, 300, 370)
            local taken=pickup(240, 300); taken.dead=true         -- already being picked up (dead, "Collect")
            local far=pickup(sx, 400, 50)                        -- a chest out of its reach
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0)
            local rides=beside.Position.X==h.at.X and beside.Position.Y==h.at.Y and beside.Velocity.X==-20
            local inFlight=0
            for i=1,30 do
                if T.state(p).phase=='hand' then break end
                if onPath.Position.X==h.at.X and onPath.Position.Y==h.at.Y then inFlight=inFlight+1 end
                tick()
            end
            local left=0 for _ in pairs(T.carriedBy()) do left=left+1 end
            local function at(e,x,y) return e.Position.X==x and e.Position.Y==y end
            return rides, inFlight, at(beside,100,300), at(onPath,100,300), beside.Velocity:Length(), onPath.Velocity:Length(),
                at(item,sx,288), at(priced,200,306), at(trophy,260,300), at(taken,240,300), at(far,sx,400), left''')
        self.assertTrue(got[0])              # the first step home takes the pickup beside the hammer along
        self.assertGreater(got[1], 3)        # the key rides on the hammer from where it was reached
        self.assertEqual(list(got[2:4]), [True, True])   # both let go on the holder, for the engine's touch
        self.assertEqual(list(got[4:6]), [0, 0])   # at rest
        self.assertEqual(list(got[6:11]), [True, True, True, True, True])  # pedestal item, priced, fixture, touched, out of reach stay
        self.assertEqual(got[11], 0)         # nothing is left marked as carried

    def test_with_epic_fetus_the_drawn_hammer_is_lobbed_and_planted_where_the_rocket_explodes(self):
        # User: "에픽도 망치던지는걸로 안되나? 곡사포로 날아가는데 곡사포로 망치던지게?",
        # "폭발 후 그 자리에 박힘", then "망치만 그럼 그림으로하면될듯?", "로켓은 지우고",
        # "망치를 던지고 착탄점에 터지고 박히는것까지". The charged bone holds a small
        # rocket (1000.118) 4 px up in the hand; let go it climbs and falls on the
        # crosshair. The bone never leaves the hand (Brimstone would make the engine
        # fire knives off a club out of it).
        got = self.run_lua('''
            local n0=30000
            local function entity(t) n0=n0+1; t.hash=n0; t.data={}
                function t:GetData() return self.data end
                function t:Exists() return not self.removed end
                return t end
            local p=player(1); local k=club(p); tick()
            local function rocketOf(owner, y)
                local r=entity({Type=1000,Variant=118,SubType=0,SpawnerEntity=owner,Position=Vector(110,y or 300),
                    PositionOffset=Vector(-8,-4),Visible=true})
                M.onEffectInit(nil,r); return r end
            local rocket=rocketOf(p)
            local hiddenAtOnce = rocket.Visible==false
            local stranger=player(0); local theirs=rocketOf(stranger)
            for i=1,5 do tick() end
            local held = T.state(p).phase=='hand' and k.flying==false and k.Visible~=false and p:CanShoot()
            p.Position=Vector(120,300) -- move while holding the rocket
            local second=rocketOf(p, 320) -- multishot: another rocket at the release
            rocket.PositionOffset=Vector(0,-64); rocket.Position=Vector(150,300)
            second.PositionOffset=Vector(0,-64); second.Position=Vector(150,320)
            tick()
            local st=T.state(p)
            local lobbed = st.phase=='lob' and not k.flying and k.shot==nil and k.Visible==false and not p:CanShoot()
                and rocket.Visible==false and second.Visible==false
            rocket.Visible=true; M.onEffectUpdate(nil,rocket); local hidden=rocket.Visible==false
            M.onEffectUpdate(nil,theirs); local theirsShown=theirs.Visible==true and theirs.data.cbMjolnirLob==nil
            renders={}; M.onRoomRender()
            local drawn=0
            for _,r in ipairs(renders) do if r.x==150 and (r.y==236 or r.y==256) then drawn=drawn+1 end end
            rocket.Position=Vector(300,300); rocket.PositionOffset=Vector(0,-300)
            second.Position=Vector(300,340); second.PositionOffset=Vector(0,-300); tick()
            local far=entity({Type=1000,Variant=1,Position=Vector(900,300)}); M.onEffectInit(nil,far)
            local boom=entity({Type=1000,Variant=1,Position=Vector(330,300)}); M.onEffectInit(nil,boom)
            local boom2=entity({Type=1000,Variant=1,Position=Vector(300,350)}); M.onEffectInit(nil,boom2)
            rocket.removed=true; tick()
            local firstDown = st.phase=='lob' and #hammers(p,'planted')==1 and hammers(p,'planted')[1].spot.X==330
            second.removed=true; tick()
            local craters=0 for _,x in ipairs(spawned) do if x.Variant==18 and not x.removed then craters=craters+1 end end
            local down=hammers(p,'planted')
            assert(down[1].distance==210 and math.abs(down[2].distance-math.sqrt(180^2+50^2))<0.001)
            local planted = st.phase=='planted' and #down==2 and down[2].spot.X==300 and down[2].spot.Y==350
                and k.Visible==false and not k.flying and not p:CanShoot() and down[1].knife==nil
            local e=enemy(220,300) -- on the first hammer's way home
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0)
            local back = st.phase=='back' and #hammers(p,'back')==2
            local left=0 for _,x in ipairs(spawned) do if x.Variant==18 and not x.removed then left=left+1 end end
            for i=1,20 do tick() end
            local caught = st.phase=='hand' and k.Visible==true and p:CanShoot() and #hammers(p)==0
            return hiddenAtOnce, held, lobbed, hidden, theirsShown, drawn, firstDown, planted, craters, shakes,
                back, left, e.taken[1], #e.taken, caught''')
        self.assertTrue(got[0])                 # the rocket is hidden from the start
        self.assertTrue(got[1])                 # charging: the hammer stays in hand
        self.assertTrue(got[2])                 # let go: the bone stays in the hand, hidden, no attack; every rocket hidden
        self.assertTrue(got[3])                 # the rocket stays hidden after the engine's update
        self.assertTrue(got[4])                 # a rocket of someone without the hammer is left alone
        self.assertEqual(got[5], 2)             # a hammer drawn on each rocket's arc
        self.assertTrue(got[6])                 # the first lands where its explosion went off
        self.assertTrue(got[7])                 # both planted where their rockets exploded (no club at all), the bone still in hand
        self.assertEqual(tuple(got[8:10]), (2, 2))   # a crater and a shake for each
        self.assertTrue(got[10])                # a press calls both back
        self.assertEqual(got[11], 0)            # the craters go
        self.assertAlmostEqual(got[12], 4)      # the hammer flying home hits what it passes for the holder's 4...
        self.assertEqual(got[13], 3)            # ...and marks it: struck at the catch, then the catch's ring
        self.assertTrue(got[14])                # caught: the bone shown again and the attack back

    def test_an_item_that_charges_the_bone_still_throws_its_hammer_on_a_held_attack(self):
        # User: "공통 규칙이야. 망치는 무조건 휘두르기, 차징은 던지기", "몬폐눈물 아예
        # 망치던지는걸로", "차징하면 무조건 망치가 박히고 거기서 wave가 나오게". With
        # Brimstone, Lung, Cursed Eye, Chocolate Milk or C Section the bone's charge
        # counts from the press and the engine never throws (`cb test mjolnir chargemode`).
        got = self.run_lua('''
            local p=player(1); local k=club(p); tick()
            p.aim=Vector(1,0)
            for i=1,40 do p.charge=i+1; tick() end
            local e=enemy(150,300) -- on the throw's path (put there after the spin)
            local st=T.state(p)
            -- charging: the bone in the hand is hidden, its hammer drawn swinging round
            local locked = st.phase=='hand' and not p:CanShoot() and k.Visible==false and st.spinAt~=nil
            p.aim=Vector(0,0); p.charge=0; tick()
            local h=hammers(p)[1]
            local out = st.phase=='out' and #hammers(p)==1 and h.knife.Ref.made==true and k.Visible==false and not k.flying
            local dealt=M.onEntityTakeDamage(nil,e,3.5,0,EntityRef(h.knife.Ref),0,nil).Damage
            M.onPostEntityTakeDamage(nil,e,4,0,EntityRef(h.knife.Ref),0,nil)
            land(p)
            local planted = st.phase=='planted' and #hammers(p,'planted')==1
            local struck=e.taken[1]
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0)
            local back=st.phase=='back'
            home(p)
            local caught = st.phase=='hand' and k.Visible==true and p:CanShoot()
            return locked, out, dealt, planted, h.spot.X, h.spot.Y, struck, back, caught''')
        self.assertTrue(got[0])                       # held past the bone's own throw time: the attack is locked, the hammer swinging round
        self.assertTrue(got[1])                       # let go: an engine club is out, the bone hidden in the hand
        self.assertAlmostEqual(got[2], 4)             # what it passes takes the holder's damage...
        self.assertTrue(got[3])                       # it plants
        self.assertAlmostEqual(got[4], 100 + 3.78 * 28, places=3)   # the plain throw's distance for a 40-update hold
        self.assertEqual(got[5], 300)
        self.assertAlmostEqual(got[6], 12)            # ...and is struck (3x) when it plants
        self.assertTrue(got[7])                       # a press calls it back
        self.assertTrue(got[8])                       # caught: the attack back

    def test_a_press_held_from_the_recall_into_the_hand_charges_from_the_catch(self):
        # User: "날아가는 중에 캔슬하고 다시 던지는키 누르면 차징이 안되고 던진다" (the
        # engine's charge ran on while the hammer was away), then "캔슬시킨 키 꾹누르면
        # 차징안되는것도 좀 부자연스러워서 근본적인 원인을 해결해줘".
        got = self.run_lua('''
            local p=player(1); local k=club(p); tick()
            throw(p, 40); tick()
            p.aim=Vector(1,0); tick()                              -- a press calls it back...
            local st=T.state(p)
            local back = st.phase=='back'
            p.charge=40                                             -- ...held on its way home, the engine's charge running on
            home(p)                                                 -- caught, still held
            -- nothing charged the moment the attack is back, before the engine's next update
            local caught = st.phase=='hand' and p:CanShoot() and p.charge==0 and st.hold==0
            tick()
            local fresh = p.charge==0 and st.hold==1
            for i=1,13 do tick() end
            local charging = st.hold==14 and st.spinAt~=nil and not p:CanShoot()
            return back, caught, fresh, charging''')
        self.assertEqual(tuple(got), (True, True, True, True))

    def test_with_epic_fetus_a_press_held_from_the_recall_lobs_only_when_let_go(self):
        # User: "에픽 망치 회수하고 꾹누르면 바로 돌아와서 발사되는 문제". The bone's
        # weapon as the engine runs it (Weapon_Bone::Fire): held at charge 0 it
        # swings and sends a rocket in the hand off, at 1 it makes the rocket once
        # the swing is over, then counts up; let go, the rocket goes up and the
        # charge is left at 1. SetCanShoot(false) keeps it as it is.
        got = self.run_lua('''
            CollectibleType={COLLECTIBLE_EPIC_FETUS=168}
            local p=player(1); club(p); p.epic=true; p.charge=0; tick()
            local ready, flying, swinging, lobs, made = nil, nil, 0, 0, 0
            local function launch()
                flying, ready = ready, nil
                flying.PositionOffset=Vector(0,-64); flying.left=20; lobs=lobs+1
            end
            local function step()
                if flying then
                    flying.left=flying.left-1
                    if flying.left<=0 then flying.removed=true; flying=nil end
                end
                if p:CanShoot() then
                    swinging=math.max(0,swinging-1)
                    if p.aim.X==0 then
                        if ready then launch(); p.charge=1 else p.charge=0 end
                    elseif p.charge<=0 then
                        if ready then launch() end
                        p.charge, swinging = 1, 11
                    elseif swinging==0 then
                        if p.charge==1 and not ready then
                            made=made+1
                            ready={hash=40000+made,data={},Type=1000,Variant=118,SubType=0,SpawnerEntity=p,
                                Position=Vector(150,300),PositionOffset=Vector(0,-4),Visible=true}
                            function ready:GetData() return self.data end
                            function ready:Exists() return not self.removed end
                            M.onEffectInit(nil,ready)
                        end
                        p.charge=p.charge+1
                    end
                end
                tick()
            end
            local st=T.state(p)
            p.aim=Vector(1,0); for i=1,40 do step() end
            local held = lobs==0 and made==1
            p.aim=Vector(0,0); step()
            local up = st.phase=='lob' and lobs==1
            for i=1,30 do step() end
            local planted = st.phase=='planted'
            p.aim=Vector(1,0); step()                    -- the press that calls it back, held on
            local back = st.phase=='back'
            for i=1,60 do if st.phase=='hand' then break end step() end
            local caught = st.phase=='hand'
            for i=1,50 do step() end
            local waits = st.phase=='hand' and lobs==1 and made==2 and st.hold==50
            p.aim=Vector(0,0); step()
            local letGo = st.phase=='lob' and lobs==2 and p.charge==1
            -- a room change with the hammer away gives the attack back the same way
            p.aim=Vector(1,0); M.onNewRoom()
            local room = st.phase=='hand' and p:CanShoot() and p.charge==0
            return held, up, planted, back, caught, waits, letGo, room''')
        self.assertEqual(tuple(got), (True,) * 8)

    def test_an_item_charge_is_held_short_of_full_from_the_moment_it_shows(self):
        # User: "soy milk 먹고 몬폐먹고 하면 눈물이 바로나가네": with a charge that fills
        # within a tap the item fired on letting go, before the throw locked. Held
        # at chargeCount, not nothing: the engine swings the bone only with some.
        got = self.run_lua('''
            local p=player(1); local k=club(p); p.modifiers=8; tick()
            p.aim=Vector(1,0)
            p.charge=0; tick(); p.charge=2; tick(); p.charge=3; tick()  -- the item's charge rising with no swing
            local st=T.state(p)
            local first = st.chargeMode==true and p.charge==2 and p:CanShoot()
            for i=1,4 do p.charge=p.charge+1; tick() end              -- rising on (Soy Milk's charge fills in 9)
            local held = p.charge==2 and p:CanShoot()
            p.aim=Vector(0,0); tick()                                -- a tap: a swing, nothing fired
            local tapped = #hammers(p)==0 and st.phase=='hand'
            p.aim=Vector(1,0)
            p.charge=0; tick()
            for i=1,12 do p.charge=p.charge+1; tick() end             -- a hold past the lock
            local locked = p.charge==0 and st.locked~=nil and not p:CanShoot()
            p.aim=Vector(0,0); tick()
            return first, held, tapped, locked''')
        self.assertEqual(tuple(got), (True, True, True, True))

    def test_soy_milks_bone_swings_on_taps_and_throws_only_from_a_charge(self):
        # User: "지금 소이밀크 먹으면 연사가 7.5인데 너무느려 버근가?". Measured
        # (`cb test mjolnir chargetrace`): Soy Milk's press swings and reads 2 at
        # once, swings again every 4 updates while held, 1 more each; the engine
        # throws the bone let go at 2. Taken for an item's charge, every tap
        # waited on a lock and was thrown.
        got = self.run_lua('''
            local p=player(1); local k=club(p); p.MaxFireDelay=3; tick()
            local bone={GetWeaponType=function() return WeaponType.WEAPON_BONE end, GetCharge=function() return 0 end}
            local st=T.state(p)
            local function soy(n)                                     -- n updates held, Soy Milk's charge
                for i=1,n do
                    p.charge = i==1 and 0 or (p.charge>=1 and (i%4==2 and p.charge+1 or p.charge) or 2)
                    if i==2 then p.charge=2 end
                    tick()
                    if i%4==2 then M.onWeaponFired(nil,Vector(1,0),nil,p,bone) end
                end
            end
            p.aim=Vector(1,0); soy(3)
            local tapCharge, tapMode = p.charge, st.chargeMode
            p.aim=Vector(0,0); tick()
            local tapped = st.phase=='hand' and #hammers(p)==0 and p:CanShoot()
            p.aim=Vector(1,0); soy(11)
            local before = st.chargeMode==nil and p.charge<=1 and p:CanShoot()
            soy(2)
            local locked = st.locked~=nil and not p:CanShoot()
            for i=1,9 do tick() end
            p.aim=Vector(0,0); tick()
            local h=hammers(p)[1]
            local thrown = #hammers(p)==1 and h.knife.Ref.shot*1.035+8.4
            return tapCharge, tapMode==nil, tapped, before, locked, thrown''')
        self.assertLessEqual(got[0], 1)    # a tap's charge held under the engine's throw
        self.assertTrue(got[1])            # not taken for an item's charge
        self.assertTrue(got[2])            # a swing, nothing thrown
        self.assertTrue(got[3])            # swinging on, held, up to the lock
        self.assertTrue(got[4])            # held on past it: locked, a throw
        self.assertAlmostEqual(got[5], 3.78 * 63, places=3)   # full 9 updates past (3 x MaxFireDelay 3)

    def test_c_sections_charge_after_its_swing_is_still_an_items_charge(self):
        # C Section's press swings, then its charge counts on an update from where
        # it was left (`cb test mjolnir chargethrow`: held at 1 after the swing it
        # was never taken for an item's charge and never threw).
        got = self.run_lua('''
            local p=player(1); local k=club(p); tick()
            local bone={GetWeaponType=function() return WeaponType.WEAPON_BONE end, GetCharge=function() return 0 end}
            local st=T.state(p)
            p.aim=Vector(1,0); p.charge=0; tick(); M.onWeaponFired(nil,Vector(1,0),nil,p,bone)
            for i=2,4 do p.charge=(i==2 and 2 or p.charge+1); tick() end
            local taken = st.chargeMode==true and p.charge<=2
            for i=5,13 do p.charge=p.charge+1; tick() end
            local locked = st.locked~=nil and not p:CanShoot()
            p.aim=Vector(0,0); tick()
            return taken, locked, #hammers(p)>0''')
        self.assertEqual(tuple(got), (True, True, True))

    def test_charging_swings_the_hammer_round_as_far_as_a_swing_reaches_with_lightning(self):
        # User: "차징중에는 망치를 빙빙 돌리는거 가능한가? 이거는 번개안되는 내데미지 피해로",
        # then "돌리는것도 번개 터지게 해주고, 실제 공격범위만큼 돌리는걸로해줘".
        # At 3.3 tears (MaxFireDelay 8), the old speed: a turn is 24 here.
        got = self.run_lua('''
            local p=player(1); local k=club(p); p.Luck=50; p.MaxFireDelay=8; tick()
            local near=enemy(100,330)                               -- beside the holder
            local far=enemy(100+60,300)                             -- 60 out: inside a swing's 64 (+ size)
            local out=enemy(100,300-90)                             -- 90 out: past it
            p.aim=Vector(1,0)
            for i=1,11 do tick() end
            local before = #near.taken==0 and k.Visible~=false and T.state(p).spinAt==nil
            for i=1,60 do tick() end   -- the double counts one render frame an update: a turn is 24
            local spins, bolts = 0, 0
            for _,n in ipairs(near.taken) do if n==4 then spins=spins+1 elseif n==12 then bolts=bolts+1 end end
            local floor
            for _,r in ipairs(plain) do if r.cb==ModCallbacks.MC_PRE_BACKDROP_RENDER_WALLS then floor=r.fn end end
            renders={}; floor(); M.onRoomRender(); local drawn=#renders>0
            local hidden = k.Visible==false
            local outHits, farHit = #out.taken, #far.taken>0     -- before the catch's ring
            p.aim=Vector(0,0); tick()
            local st=T.state(p)
            local thrown = st.spinAt==nil and st.phase=='out' and #hammers(p)==1 and k.Visible==false
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0); home(p)
            local shown = thrown and k.Visible==true
            return before, spins, bolts, farHit, outHits, drawn, hidden, shown''')
        self.assertTrue(got[0])                 # not before the hold is a charge
        self.assertTrue(2 <= got[1] <= 3)       # the holder's damage once a turn as the head passes
        self.assertEqual(got[2], got[1])        # luck 50: every hit rolls lightning (3x)
        self.assertTrue(got[3])                 # as far as a swing reaches...
        self.assertEqual(got[4], 0)             # ...and no farther
        self.assertTrue(got[5])
        self.assertTrue(got[6])                 # the bone in the hand hidden while the hammer swings round
        self.assertTrue(got[7])                 # let go: thrown, the bone shown again once it is home

    def test_each_spinning_hammer_is_the_engines_club_held_out_flying_and_gone_with_the_spin(self):
        # User: "엔진 클럽으로 회전하고": each hammer of the spin is a club FireKnife made
        # and shot, held flying at the head's centre (a swing's 64 less the head's 16),
        # at the spin's angle, never turning, seen through (a hidden club hits nothing;
        # the hammer is drawn); its hit is the
        # spin's (the holder's damage), not a throw's mark; gone when the spin ends.
        got = self.run_lua('''
            local p=player(1); p.shots=3; local k=club(p); p.MaxFireDelay=8; tick()
            p.aim=Vector(1,0)
            for i=1,16 do tick() end
            local st=T.state(p)
            local mine={}
            for _,x in ipairs(knives) do if not x.removed and x:GetData().cbMjolnirSpin then mine[#mine+1]=x end end
            local held=#mine==3
            for _,x in ipairs(mine) do
                held = held and x.made and x.flying and x.Visible==true and x.Color[4]==0 and x.Parent==p and x.velocity==M.data.spinPush
                    and math.abs(x.distance-48)<0.01
            end
            local apart=(mine[2].Rotation-mine[1].Rotation)%360
            local e=enemy(mine[1].Position.X, mine[1].Position.Y); tick()
            local marked=next(st.marks)~=nil
            local hit=e.taken[1]
            p.aim=Vector(0,0); tick()
            local gone=true
            for _,x in ipairs(mine) do gone=gone and x.removed end
            return held, apart, hit, marked, gone, st.spinClubs==nil''')
        self.assertTrue(got[0])
        self.assertAlmostEqual(got[1], 120)   # three shots, spaced evenly
        self.assertEqual(got[2], 4)           # the holder's damage (spinDamage 1)
        self.assertFalse(got[3])              # a spin hit is no throw mark
        self.assertTrue(got[4])
        self.assertTrue(got[5])

    def test_a_spins_clubs_go_the_update_the_spin_stops_while_the_hold_goes_on(self):
        # With Epic Fetus and Brimstone the engine fired 5 Mom's Knives (`cb test
        # mjolnir epicbrim`): the rocket took the hold over, the spin stopped being
        # held out but its clubs were left flying, and turned. Gone that update.
        got = self.run_lua('''
            local p=player(1); local k=club(p); p.MaxFireDelay=8; tick()
            p.aim=Vector(1,0)
            for i=1,16 do tick() end
            local function spinning()
                local n=0
                for _,x in ipairs(knives) do if not x.removed and x:GetData().cbMjolnirSpin then n=n+1 end end
                return n end
            local before=spinning()
            local r={Type=1000,Variant=118,SubType=0,SpawnerEntity=p,Position=Vector(110,300),
                PositionOffset=Vector(-8,-4),Visible=true,hash=40001,data={}}
            function r:GetData() return self.data end
            function r:Exists() return not self.removed end
            M.onEffectInit(nil,r)                                    -- the rocket in the hand: a lob takes the hold
            tick()
            return before, spinning(), #T.state(p).lobs''')
        self.assertEqual(tuple(got), (1, 0, 1))

    def test_a_spin_ends_when_the_hammer_leaves_and_is_not_drawn_while_planted(self):
        # The spin left on was drawn beside the holder while the hammer stood
        # planted (user: "멀티샷이나 인큐, 페어 없는데도 여러개로 보이는 현상", "지금이
        # 딱 이상태야"). Every throw is a hammer of ours: should the engine throw
        # the bone anyway, it is back in the hand at once (user: "가끔 멀티샷 없는데도
        # 두개씩 나가는버그").
        got = self.run_lua('''
            local p=player(1); local k=club(p); tick()
            p.aim=Vector(1,0)
            for i=1,70 do tick() end
            local st=T.state(p)
            local spinning = st.spinAt~=nil and k.Visible==false
            k.flying, k.velocity = true, 12; tick()               -- the engine throws the bone anyway
            local kept = not k.flying and st.phase=='hand' and st.spinAt~=nil and #hammers(p)==0
            p.aim=Vector(0,0); tick()
            local thrown = st.phase=='out' and st.spinAt==nil and #hammers(p)==1
            land(p)
            local planted = st.phase=='planted'
            renders={}; M.onRoomRender()
            local near=0
            for _,r in ipairs(renders) do if math.abs(r.x-100)<70 and math.abs(r.y-300)<70 then near=near+1 end end
            return spinning, kept, thrown, planted, near''')
        self.assertEqual(tuple(got), (True, True, True, True, 0))

    def test_the_field_ring_is_drawn_as_far_as_the_field_reaches(self):
        # 100 world units are 65 screen px; the ring was drawn TearRange x 0.15 px
        # wide while the field reached TearRange x 0.15 world units (user: "망치
        # 박힌거 영역 들어와있는데 공격안되는 경우도있는데").
        got = self.run_lua('''
            local w2s=Isaac.WorldToScreen
            Isaac.WorldToScreen=function(v) return Vector(v.X*0.65, v.Y*0.65) end
            local p=player(1); local k=club(p); tick()
            local st=T.state(p)
            st.phase, st.radius, st.spots, st.plantedAt = 'planted', T.fieldRadius(p.TearRange), {{spot=Vector(200,200)}}, -1000
            local far=0
            lines={}
            M.onRoomRender()
            Isaac.WorldToScreen=w2s
            return T.fieldRadius(p.TearRange), p.TearRange''')
        self.assertAlmostEqual(got[0], got[1] * 0.15 / 0.65, places=6)

    def test_the_strap_hangs_from_the_held_hammer_pulls_while_it_swings_round_trails_in_flight_hangs_when_planted(self):
        # User: "망치 줄달아서 줄 달고 돌리는걸로 ... 박혀있을때도 줄 늘어진모습 보이고
        # 날아갈때도", "이 사진끝에 보이는 이런줄", then "들고있을때 hook이 안보이거든",
        # "그냥 그림으로 그리는게나을듯?": a drawn strap sprite at the grip's ring.
        got = self.run_lua('''
            local p=player(1); local k=club(p); p.brimstone=true; tick()   -- Brimstone: a drawn throw
            local floor
            for _,r in ipairs(plain) do if r.cb==ModCallbacks.MC_PRE_BACKDROP_RENDER_WALLS then floor=r.fn end end
            local function straps()
                renders={}; floor(); M.onRoomRender()
                for _,knife in ipairs(knives) do if not knife.removed then M.onKnifeRender(nil, knife, Vector(0,0)) end end
                local out={}
                for _,r in ipairs(renders) do
                    if r.path=='gfx/effects/conch_mjolnir_strap.anm2' then out[#out+1]=r end
                end
                return out
            end
            local held = straps()
            local heldAt = held[1] and {held[1].x - k.Position.X, held[1].y - k.Position.Y, held[1].anim}
            k.Position = k.Position + Vector(6,0)                     -- the holder moving right
            straps(); local moving
            for i=1,6 do local s=straps(); moving=s[1] and s[1].anim; k.Position=k.Position+Vector(6,0) end
            k.Position = p.Position
            p.aim=Vector(1,0)
            for i=1,6 do tick() end
            for i=1,10 do p.charge=i; tick() end
            local spin = straps()                                     -- pulled from the hands
            for i=1,30 do p.charge=i+10; tick() end
            p.aim=Vector(0,0); p.charge=0; tick(); tick()
            local st=T.state(p)
            local fly = st.phase=='out' and straps() or {}            -- the engine's club, trailing behind
            for i=1,40 do tick() end
            local plant = st.phase=='planted' and straps() or {}      -- down the handle
            local function names(list) local t={} for _,r in ipairs(list) do t[#t+1]=r.anim end return table.concat(t,',') end
            return #held, heldAt and heldAt[1], heldAt and heldAt[2], names(held), moving,
                names(spin), spin[1] and spin[1].tall*12 or -1, names(fly), names(plant)''')
        self.assertEqual(got[0], 1)                     # in the hand: one strap...
        self.assertAlmostEqual(got[1], 2.6)            # ...from the ring at the end of the grip (Idle cell 26.6 - pivot 24)
        self.assertAlmostEqual(got[2], 1.5)            # ...just under its centre
        self.assertEqual(got[3], 'Hang')
        self.assertIn(got[4], ('Hang-1', 'Hang-2'))     # walking right, it lags to the left
        self.assertEqual(got[5], 'Pulled')              # swinging round: pulled straight...
        self.assertGreaterEqual(got[6], 10)             # ...from the hands, at least its own length behind
        self.assertEqual(got[7], 'Hang')                # in flight, trailing (turned)
        self.assertEqual(got[8], 'Hang')                # planted, hanging down the handle

    def test_the_held_strap_takes_the_scroll_once_and_leans_only_with_the_club(self):
        # User: "큰방에서 좀 깨지는경우가 많음": in a scrolling room the render
        # callback's offset is the scroll WorldToScreen already holds; adding both
        # drew the strap a whole scroll away, and the camera's own moves leaned it.
        got = self.run_lua('''
            local p=player(1); local k=club(p); tick()
            local scroll=Vector(300,-180)
            Isaac.WorldToScreen=function(v) return v+scroll end
            local function strap(off)
                renders={}
                M.onKnifeRender(nil, k, off)
                for _,r in ipairs(renders) do if r.path=='gfx/effects/conch_mjolnir_strap.anm2' then return r end end
            end
            local a=strap(scroll)
            local dx, dy = a.x - k.Position.X, a.y - k.Position.Y
            local anims={}
            for i=1,8 do scroll=Vector(300+i*5,-180-i*3); anims[#anims+1]=strap(scroll).anim end
            return dx, dy, table.concat(anims, ',')''')
        self.assertAlmostEqual(got[0], 302.6)   # the ring 2.6 right of the club, moved by the scroll once
        self.assertAlmostEqual(got[1], -178.5)
        self.assertEqual(got[2], ','.join(['Hang'] * 8))  # the camera moving alone leaves it hanging straight

    def test_spinning_strap_connects_the_real_pommel_to_the_holders_hand_at_every_angle(self):
        got = self.run_lua('''
            local p=player(1); club(p); tick()
            local st=T.state(p)
            local familiar=player(0); familiar.Position=Vector(230,280)
            familiar.SpriteScale=Vector(0.75,0.75)
            p.PositionOffset=Vector(2,-3)
            p.SpriteScale=Vector(1.2,0.9)
            local scroll=Vector(-338,-182)
            Isaac.WorldToScreen=function(v) return v*0.65+scroll end
            local function turn(v,a)
                a=math.rad(a)
                return Vector(v.X*math.cos(a)-v.Y*math.sin(a),v.X*math.sin(a)+v.Y*math.cos(a))
            end
            local maxGrip,maxHand,samples=0,0,0
            for _,storm in ipairs({false,true}) do
                ConchBlessing.thor.active=function() return storm end
                -- The painted Spin cell: (16,4.4) for Mjolnir, (16.5,3.2) for the axe.
                local grip=storm and Vector(0.5,-12.8) or Vector(0,-11.6)
                for _,copies in ipairs({1,1.75,3}) do
                    st.scale=copies
                    for _,who in ipairs({p,familiar}) do
                        local size=who==p and 1 or 0.75
                        st.spinHammers={{who=EntityPtr(who),offset=0,size=size}}
                        st.spinAt=frame; st.spinRate=1; st.phase='hand'
                        for angle=0,350,10 do
                            st.spinBase=angle
                            renders={}; M.onFloorRender(); M.onRoomRender()
                            local hammer,strap
                            for _,r in ipairs(renders) do
                                if r.path=='gfx/effects/conch_mjolnir_strap.anm2' and r.anim=='Pulled' then strap=r end
                                if r.path=='gfx/008.001_Bone Club.anm2' then hammer=r end
                            end
                            assert(hammer,'the drawn hammer must exist')
                            local pommel=Vector(hammer.x,hammer.y)+turn(grip*(copies*size),hammer.rotation)
                            local pose=who.SpriteScale
                            local dir=turn(Vector(1,0),angle)
                            local hand=Isaac.WorldToScreen(who.Position+(who.PositionOffset or Vector.Zero))
                                +Vector(dir.X*6*pose.X,(dir.Y*6-6)*pose.Y)
                            local span=hand-pommel
                            if math.sin(math.rad(angle))<0 and span:Length()<10*copies*size then
                                hand=pommel+span:Resized(10*copies*size)
                            end
                            if pommel:Distance(hand)>=1 then
                                assert(strap,'the taut strap must exist')
                                local origin=Vector(strap.x,strap.y)
                                local tip=origin+turn(Vector(0,12*strap.tall),strap.rotation)
                                maxGrip=math.max(maxGrip,origin:Distance(pommel))
                                maxHand=math.max(maxHand,tip:Distance(hand))
                                samples=samples+1
                            end
                        end
                    end
                end
            end
            return maxGrip,maxHand,samples''')
        self.assertLess(got[0], 1e-6)
        self.assertLess(got[1], 1e-6)
        self.assertGreater(got[2], 400)

    def test_april_fools_club_skin_survives_equipment_updates(self):
        self.run_lua('''
            local p=player(1);local k=club(p);tick()
            local base=k.spr.sheet
            local art='gfx/effects/conch_mjolnir_club_af3d.png'
            ConchBlessing.AprilFools={OriginalSheet=function(path) return path==art and base or path end}
            k.spr.sheet=art
            local n=k.spr.loads
            for i=1,12 do tick() end
            assert(k.spr.sheet==art and k.spr.loads==n)
        ''')

    def test_each_engine_spin_cell_uses_its_own_sheet_pommel_and_render_transform(self):
        got = self.run_lua('''
            local p=player(1); local k=club(p); tick()
            local cases={
                {'gfx/effects/conch_mjolnir_club.png',{{4.4,16},{5.5,5.5},{16,4.4},{25.5,5.5},{26.6,16},{25.5,25.5},{16,26.6},{5.5,25.5}}},
                {'gfx/effects/conch_mjolnir_storm.png',{{3.2,15.5},{4.01,5.31},{16.5,3.2},{26.69,4.01},{27.8,16.5},{26.99,26.69},{15.5,27.8},{5.31,26.99}}},
                {'gfx/effects/conch_mjolnir_storm_cw.png',{{3.2,15.5},{6.01,3.31},{16.5,3.2},{28.69,6.01},{27.8,16.5},{25.99,28.69},{15.5,27.8},{3.31,25.99}}},
            }
            local pivots={{16,16},{14,14},{16,16},{18,14},{16,16},{18,18},{16,16},{14,18}}
            local spr=k:GetSprite(); spr.anim='Spin'; spr.Rotation=67; spr.Scale=Vector(0.8,1.2)
            k.SpriteScale=Vector(1.5,0.75)
            local at=k.Position+Vector(100,-50)
            local worst=0
            for _,case in ipairs(cases) do
                spr.sheet=case[1]
                for i,point in ipairs(case[2]) do
                    spr.frame=i-1
                    for _,flip in ipairs({false,true}) do
                        spr.FlipX, spr.FlipY=flip,flip
                        local x=(point[1]-pivots[i][1])*1.2*(flip and -1 or 1)
                        local y=(point[2]-pivots[i][2])*0.9*(flip and -1 or 1)
                        local a=math.rad(67)
                        local expected=at+Vector(x*math.cos(a)-y*math.sin(a),x*math.sin(a)+y*math.cos(a))
                        local anchor=T.clubRing(k,at)
                        worst=math.max(worst,anchor:Distance(expected))
                    end
                end
            end
            return worst''')
        self.assertLess(got, 1e-6)

    def test_planted_stormbreakers_strap_uses_the_knob_through_landing_and_recall(self):
        got = self.run_lua('''
            local p=player(3); club(p); tick()
            ConchBlessing.thor.active=function() return true end
            throw(p,40); land(p)
            local st=T.state(p)
            assert(st.phase=='planted')
            local function rendered()
                renders={}; M.onRoomRender()
                local strap,hammer
                for _,r in ipairs(renders) do
                    if r.path=='gfx/effects/conch_mjolnir_strap.anm2' then strap=r end
                    if r.path=='gfx/effects/conch_mjolnir_storm_planted.anm2' or r.path=='gfx/008.001_Bone Club.anm2' then hammer=r end
                end
                assert(strap and hammer)
                return strap,hammer
            end
            local worst=0
            for i=1,12 do
                local strap,hammer=rendered()
                local expected=Vector(hammer.x+15.97*hammer.length,hammer.y-22.47*hammer.tall+1.5*strap.tall)
                worst=math.max(worst,expected:Distance(Vector(strap.x,strap.y)))
                tick()
            end
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0)
            assert(st.phase=='back')
            local strap,hammer=rendered()
            local a=math.rad(hammer.rotation)
            local x,y=0.5*hammer.length,-12.8*hammer.tall
            local expected=Vector(hammer.x+x*math.cos(a)-y*math.sin(a),hammer.y+x*math.sin(a)+y*math.cos(a))
            return worst, expected:Distance(Vector(strap.x,strap.y))''')
        self.assertLess(got[0], 1e-6)
        self.assertLess(got[1], 1e-6)

    def test_with_multishot_and_familiars_the_charge_swings_a_hammer_per_shot_round_each(self):
        # User: "내가말한건 멀티샷일때 돌리는 망치 늘어나게하라는건데", "인큐페어같은애들도
        # 똑같이 돌릴때 여러개로 돌리고".
        got = self.run_lua('''
            local p=player(1); p.shots=3
            local inc={Type=3,Variant=80,SubType=0,Position=Vector(100,200),Player=p,hash=9001,data={}}
            function inc:GetData() return self.data end
            function inc:Exists() return true end
            function inc:ToFamiliar() return self end
            function inc:ToPlayer() return nil end
            local mine=club(p); local theirs=club(inc); theirs.CollisionDamage=3   -- 0.75 of Damage 4
            tick()
            local byInc=enemy(100,200+60)                          -- a swing's reach from Incubus, far from the holder
            p.aim=Vector(1,0)
            for i=1,40 do tick() end
            local st=T.state(p)
            local mineN, theirN, offsets, shares = 0, 0, {}, {}
            for _,row in ipairs(st.spinHammers or {}) do
                if row.who.Ref==p then mineN=mineN+1; offsets[#offsets+1]=row.offset
                else theirN=theirN+1; shares[#shares+1]=row.share end
            end
            local hidden = mine.Visible==false and theirs.Visible==false
            local hits=0 for _,n in ipairs(byInc.taken) do if math.abs(n-3)<1e-6 then hits=hits+1 end end
            renders={}; M.onRoomRender()
            local floor
            for _,r in ipairs(plain) do if r.cb==ModCallbacks.MC_PRE_BACKDROP_RENDER_WALLS then floor=r.fn end end
            floor()
            local drawn=0 for _,r in ipairs(renders) do if r.anim=='Spin' then drawn=drawn+1 end end
            p.aim=Vector(0,0); tick()
            local away = st.spinHammers==nil and mine.Visible==false and theirs.Visible==false and #hammers(p)==6
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0); home(p)
            local shown = away and mine.Visible==true and theirs.Visible==true
            return mineN, theirN, offsets[1], offsets[2], offsets[3], shares[1], hidden, hits>0, drawn, shown''')
        self.assertEqual(tuple(got[0:2]), (3, 3))             # three round the holder, three round Incubus
        self.assertEqual(tuple(got[2:5]), (0, 120, 240))      # evenly spaced
        self.assertAlmostEqual(got[5], 0.75)                  # Incubus's at its share
        self.assertTrue(got[6])                               # both clubs hidden while their hammers swing round
        self.assertTrue(got[7])                               # Incubus's hammers hit round Incubus at 0.75 of 1x
        self.assertEqual(got[8], 6)                           # all six drawn
        self.assertTrue(got[9])                               # let go: six hammers thrown, both clubs back once they are home

    def test_a_familiars_hammers_go_with_the_throw_plant_with_fields_and_fly_back(self):
        # User: "펫이 던진건 안박히는중인거같은데", "고정도 손본거맞지?".
        got = self.run_lua('''
            local p=player(1); p.Luck=50
            local inc={Type=3,Variant=80,SubType=0,Position=Vector(100,200),Player=p,hash=9001,data={}}
            function inc:GetData() return self.data end
            function inc:Exists() return true end
            function inc:ToFamiliar() return self end
            function inc:ToPlayer() return nil end
            local mine=club(p); local theirs=club(inc); theirs.CollisionDamage=3
            tick()
            p.aim=Vector(1,0)
            for i=1,40 do p.charge=i+1; tick() end                 -- the bone's own charge counts at once
            p.aim=Vector(0,0); p.charge=0
            theirs.flying=true                                      -- the engine throws the familiar's club too
            tick()
            local st=T.state(p)
            local fromInc={}
            for _,h in ipairs(hammers(p)) do if h.home.Ref==inc then fromInc[#fromInc+1]=h end end
            local takenBack = theirs.flying==false and theirs.Visible==false
            local pet=fromInc[1]
            local made = pet.knife.Ref.made==true and pet.knife.Ref.Parent==inc
            local dealt=M.onEntityTakeDamage(nil,enemy(-900,-900),3.5,0,EntityRef(pet.knife.Ref),0,nil).Damage
            land(p)
            local planted = pet.state=='planted'
            local spot = pet.spot
            local craters=0 for _,e in ipairs(spawned) do if e.Variant==18 and not e.removed then craters=craters+1 end end
            local inField=enemy(spot.X+10, spot.Y)
            for i=1,31 do tick() end
            local bolts=0 for _,n in ipairs(inField.taken) do if math.abs(n-9)<1e-6 then bolts=bolts+1 end end
            local frozen=inField.frozen
            renders={}; M.onRoomRender()
            local drawnAtSpot=0
            for _,r in ipairs(renders) do
                if math.abs(r.x-spot.X)<1 and math.abs(r.y-spot.Y)<30 and r.anim=='Spin' then drawnAtSpot=drawnAtSpot+1 end
            end
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0)           -- the holder calls its hammer back
            local back = pet.state=='back'
            home(p)
            local left=0 for _,e in ipairs(spawned) do if e.Variant==18 and not e.removed then left=left+1 end end
            return #fromInc, takenBack, made, dealt, planted, spot.X, spot.Y, craters, bolts, frozen, drawnAtSpot, back,
                #hammers(p)==0, theirs.Visible, left''')
        self.assertEqual(got[0], 1)                       # one hammer from Incubus along the holder's throw
        self.assertTrue(got[1])                           # the engine's own throw of its club taken back, the club hidden
        self.assertTrue(got[2])                           # an engine club flown from Incubus
        self.assertAlmostEqual(got[3], 3)                 # at Incubus's share (0.75) of the holder's 4
        self.assertTrue(got[4])                           # it plants
        self.assertAlmostEqual(got[5], 100 + 3.78 * 28, places=3)   # the throw's distance, from where Incubus stands
        self.assertEqual(got[6], 200)
        self.assertEqual(got[7], 2)                       # a crater under each hammer
        self.assertEqual(got[8], 2)                       # its field: lightning at 0.75 of 3x as it is entered and a second later
        self.assertEqual(got[9], 2)                       # paralysed each time
        self.assertEqual(got[10], 1)                      # drawn planted
        self.assertTrue(got[11])                          # called back with the holder's
        self.assertTrue(got[12])                          # home
        self.assertTrue(got[13])                          # the club in Incubus's hand again
        self.assertEqual(got[14], 0)                      # no crater left

    def test_monstros_lung_throws_its_burst_as_hammers(self):
        # User: "몬스트로 폐가 원래 눈물을 샷건처럼 쏘잖아 그 눈물들이 전부 망치가 되어서
        # 던지는거라고".
        got = self.run_lua('''
            local p=player(1); local k=club(p); p.modifiers=8; tick()
            for i=1,40 do p.rolls[#p.rolls+1]=(i%7)/7 end
            p.aim=Vector(1,0)
            for i=1,40 do p.charge=i+1; tick() end
            p.aim=Vector(0,0); p.charge=0; tick()
            local st=T.state(p)
            local list=hammers(p)
            local widest, nearest, farthest, made = 0, math.huge, 0, true
            for _,h in ipairs(list) do
                local hk=h.knife.Ref
                made = made and hk.made==true and hk.flying
                local reach=hk.shot*1.035+8.4
                widest=math.max(widest, math.abs((hk.Rotation+180)%360-180))
                nearest=math.min(nearest, reach); farthest=math.max(farthest, reach)
            end
            land(p)
            return #list, widest, nearest, farthest, st.phase, #hammers(p,'planted'), made''')
        self.assertEqual(got[0], 14)                      # fourteen hammers, one a tear
        self.assertTrue(5 < got[1] <= 20)                 # scattered up to 20 degrees either side
        full = 3.78 * 28
        self.assertTrue(full * 0.6 - 1e-6 <= got[2] < got[3] <= full + 1e-6)   # short of the throw's distance at random
        self.assertEqual(got[4], 'planted')
        self.assertEqual(got[5], 14)                      # every one plants
        self.assertTrue(got[6])                           # each an engine club

    def test_every_throw_is_the_engines_club_flown_from_its_thrower(self):
        # User: "테크 시너지로 테크가 연결될 때, 몬스트로폐는 안되던데 망치는 공통코드아님?",
        # then "코드 재사용하면 이럴일 없잖아. 일관되게 망치 던지고 망치가 남아있으면
        # 이럴일도없는데". Lung's burst and a familiar's share are FireKnife clubs
        # of their thrower's, so whatever the engine gives its thrown club
        # (Technology's beam, Tech X's ring, `cb test mjolnir techlink`) each gets;
        # the mod fires no laser of its own.
        got = self.run_lua('''
            CollectibleType={COLLECTIBLE_TECHNOLOGY=68, COLLECTIBLE_TECH_X=395}
            local p=player(1); local k=club(p); p.modifiers=8
            function p:HasCollectible(id) return id==68 or id==395 end
            local lasers=0
            function p:FireTechLaser() lasers=lasers+1 end
            function p:FireTechXLaser() lasers=lasers+1 end
            local inc={Type=3,Variant=80,SubType=0,Position=Vector(100,200),Player=p,hash=9001,data={}}
            function inc:GetData() return self.data end
            function inc:Exists() return true end
            function inc:ToFamiliar() return self end
            function inc:ToPlayer() return nil end
            local theirs=club(inc); theirs.CollisionDamage=3
            tick()
            for i=1,60 do p.rolls[#p.rolls+1]=(i%7)/7 end
            throw(p, 40)
            local st=T.state(p)
            local list=hammers(p)
            local engine=0
            for _,h in ipairs(list) do
                local hk=h.knife.Ref
                if hk.made and hk.flying and hk.Parent==h.home.Ref and hk:GetData().cbMjolnirHammer==h then engine=engine+1 end
            end
            local bone = st.club.Ref==k and not k.flying
            land(p)
            return #list, engine, bone, lasers, st.phase''')
        self.assertEqual(got[0], 28)          # fourteen from the holder, fourteen from Incubus
        self.assertEqual(got[1], got[0])      # every one an engine club of its thrower's
        self.assertTrue(got[2])               # the bone stays the hammer in hand
        self.assertEqual(got[3], 0)           # no laser of the mod's own
        self.assertEqual(got[4], 'planted')

    def test_the_engines_lasers_on_a_thrown_club_stay_on_the_hammer_planted_and_flying_home(self):
        # User: "테크 X시너지로 망치 박혔을때도 그대로 테크 레이저가 감긴다던가 테크가 나와
        # 망치사이에 연결된다던가 해야하는데". The engine rides a ring on the club and
        # joins a beam to it while it flies out (`cb test mjolnir techlink`); planted
        # and flying home the hammer keeps both, made again with the engine's
        # laser at the same radius and damage and held on it, gone once it is home.
        got = self.run_lua('''
            local p=player(1); local k=club(p); tick()
            local made={}
            local function laser(t)
                t.hash=5000+#made; t.data={}
                function t:GetData() return self.data end
                function t:Exists() return not self.removed end
                function t:Remove() self.removed=true end
                function t:ToLaser() return self end
                function t:SetInitSound(s) self.sound=s end
                function t:SetMaxDistance(d) self.MaxDistance=d end
                return t
            end
            local ring=laser({Radius=33, CollisionDamage=1.75, Position=Vector(0,0)})
            function ring:IsCircleLaser() return true end
            local beam=laser({CollisionDamage=3.5, Position=Vector(0,0), Parent=p, Variant=2, Timeout=-1})
            function beam:IsCircleLaser() return false end
            function beam:GetEndPoint() return self.tip end
            local engineOn=false
            local find=Isaac.FindByType
            Isaac.FindByType=function(kind,...)
                if kind~=7 then return find(kind,...) end
                local out={}
                if engineOn then out[1]=ring; out[2]=beam end
                for _,l in ipairs(made) do if not l.removed then out[#out+1]=l end end
                return out
            end
            function p:FireTechXLaser(at,v,r) local l=laser({Position=at,Radius=r,Timeout=5,kind='ring',PositionOffset=Vector(0,-20)})
                function l:IsCircleLaser() return true end; made[#made+1]=l; return l end
            -- the engine's beam ends 16 past its MaxDistance (techlink: 36 ended 52 out)
            function p:FireTechLaser(at) local l=laser({Position=at,Timeout=5,kind='beam'})
                function l:IsCircleLaser() return false end
                function l:GetEndPoint()
                    if not self.MaxDistance then return nil end
                    local a=math.rad(self.AngleDegrees or 0)
                    return self.Position+Vector(math.cos(a),math.sin(a))*(self.MaxDistance+16)
                end
                made[#made+1]=l; return l end
            local base=engine
            engine=function()
                base()
                local h=hammers(p)[1]
                local hk=h and h.knife and h.knife.Ref
                engineOn = hk~=nil and not hk.removed and hk.flying==true
                if engineOn then ring.Position=hk.Position; ring.Parent=hk; beam.Position=p.Position; beam.tip=hk.Position end
            end
            p.aim=Vector(1,0); for i=1,40 do tick() end; p.aim=Vector(0,0); tick()
            local flying = #made                                      -- flying, the engine's own: none of ours
            land(p) -- the landing render must already have its replacement pair
            local h=hammers(p)[1]
            local spot=h.spot
            local r,b
            for _,l in ipairs(made) do if l.kind=='ring' then r=l elseif l.kind=='beam' then b=l end end
            local planted = #made==2 and r~=nil and b~=nil and ring.removed and beam.removed
                and r.Position:Distance(spot)<1e-6 and r.Radius==33 and r.CollisionDamage==1.75 and r.data.cbMjolnirKept==true
                and math.abs(b.MaxDistance-(spot-p.Position):Length())<1e-6 and b.CollisionDamage==3.5 and r.sound~=nil
            for i=1,30 do tick() end
            local held = #made==2 and not r.removed and r.Timeout==10 and b.Timeout==10
                and b:GetEndPoint():Distance(spot)<1e-6                -- set short by what it went past: on the hammer
                and r.PositionOffset:Length()<1e-6
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0); tick()      -- called back
            local back = h.state=='back' and r.Position:Distance(h.at)<1e-6 and b:GetEndPoint():Distance(h.at)<1e-6
                and r.PositionOffset.Y==-20
            home(p); tick()
            local gone = r.removed==true and b.removed==true and #made==2
            return flying, planted, held, back, gone''')
        self.assertEqual(got[0], 0)    # flying out the engine's lasers ride on the club, none of ours
        self.assertTrue(got[1])        # planted: the same ring on it, the same beam to it, no new sound
        self.assertTrue(got[2])        # kept alive while it stays, not made again, the beam ending on it
        self.assertTrue(got[3])        # flying home they go with it
        self.assertTrue(got[4])        # and go when it is home

    def test_laser_audit_rejects_one_bad_render_even_between_successful_frames(self):
        self.run_lua('''
            local A=ConchBlessingRequire('scripts.dev.mjolnir_laser_audit')
            LaserVariant={THIN_RED=2}
            local p=player(1); club(p); tick()
            local st=T.state(p)
            local observe
            function ConchBlessing:AddCallback(_,fn) observe=fn end
            function ConchBlessing:RemoveCallback(_,fn) assert(fn==observe); observe=nil end
            Isaac.WorldToScreenDistance=function(v) return v*0.65 end
            local pos=Vector(300,250)
            local sprite={n=1,GetAnimation=function() return 'Laser0' end, GetFrame=function(s) return s.n end}
            local ring={Position=pos,PositionOffset=Vector.Zero,SpriteOffset=Vector.Zero,Variant=2,Visible=true,Timeout=10}
            function ring:Exists() return true end
            function ring:IsCircleLaser() return true end
            function ring:ToLaser() return self end
            function ring:GetSprite() return sprite end
            local blue={A=1,GetColorize=function() return {R=3,B=5,A=1} end}
            local red={A=1,GetColorize=function() return {R=1,B=0,A=1} end}
            ring.Radius,ring.Color=80,blue
            function ring:GetNonOptimizedSamples()
                local r=self.measured
                if not r then return {} end
                local list={pos+Vector(r,0),pos+Vector(0,r),pos-Vector(r,0),pos-Vector(0,r)}
                function list:Get(i) return self[i+1] end
                return list
            end
            local h={landedAt=1,spot=pos,keptLasers={ring1=EntityPtr(ring)},state='planted'}
            st.hammers={h}; st.phase='planted'
            for _,fault in ipairs({'ok','ring','field','wrong-head','dim','missing','hidden','stale','no-render','shrink','skip-path','sprite-red'}) do
                local ctx={cleanupFns={}}
                A.start(p,ctx,true,true)
                for n=1,10 do
                    frame=n
                    local bad=n==6 and fault or ''
                    local y=n==1 and -4 or 0
                    ring.PositionOffset=Vector(0,(bad=='ring' and -12 or y)/0.65)
                    ring.Visible=bad~='hidden'; sprite.n=bad=='dim' and 2 or 1
                    sprite.Color=bad=='sprite-red' and red or blue
                    ring.measured=bad~='skip-path' and (bad=='shrink' and 44 or 80) or nil
                    h.keptLasers.ring1=bad~='missing' and EntityPtr(ring) or nil
                    if bad~='stale' then
                        M.tracePlant(h,'rim',pos+Vector(bad=='field' and 3 or 0,0))
                        M.tracePlant(h,'storm',pos+Vector(1,30+y+(bad=='wrong-head' and 4 or 0)),Vector(2,2))
                    end
                    if fault~='no-render' then observe() end
                end
                local passed,why=A.check(nil,ctx)
                assert((passed==true)==(fault=='ok'),fault..' '..why)
                assert(not observe and not M.tracePlant)
            end
            LaserVariant.THICK_RED=1
            local held={Position=pos}
            h.knife,h.at,h.landedAt=EntityPtr(held),pos,3
            st.spinClubs,st.hold={held=h.knife},12+3*p.MaxFireDelay
            ring.Type=7
            for _,fault in ipairs({'ok','thin','gap','duplicate','red','resized','hidden','double-update','changed',
                    'shifted','no-back','duplicate-draw','lost-damage','shrink','no-spin','off-spin'}) do
                local ctx={cleanupFns={}}
                A.start(p,ctx,true,true,nil,true)
                for n,phase in ipairs({'spin','out','planted','planted','planted','planted','back'}) do
                    frame=n
                    st.phase,h.state=phase,phase
                    st.spinLinks=phase=='spin' and {one=h} or nil
                    if phase=='spin' and fault~='no-spin' then
                        M.traceSpin(h,pos+Vector(fault=='off-spin' and 4 or 0,-9),0,1)
                    end
                    ring.FrameCount,ring.Variant,ring.Visible=n,1,true
                    ring.PositionOffset,ring.Position=Vector.Zero,pos
                    ring.InitSeed,ring.CollisionDamage,ring.measured,ring.Radius=8,3.5,80,80
                    sprite.Color=blue
                    local list={ring}
                    if phase=='out' then
                        if fault=='thin' then ring.Variant=2
                        elseif fault=='gap' then list={}
                        elseif fault=='duplicate' then list[2]=ring
                        elseif fault=='red' then sprite.Color=red
                        elseif fault=='resized' then ring.measured,ring.Radius=40,40
                        elseif fault=='hidden' then ring.Visible=false
                        elseif fault=='double-update' then ring.FrameCount=n+1
                        elseif fault=='changed' then ring.InitSeed=10
                        elseif fault=='lost-damage' then ring.CollisionDamage=2
                        elseif fault=='shifted' then ring.Position=pos+Vector(10,0)
                        elseif fault=='shrink' then ring.measured=42 end
                    elseif phase=='planted' then
                        M.tracePlant(h,'rim',pos)
                        if n==4 and fault=='duplicate-draw' then M.tracePlant(h,'rim',pos) end
                        M.tracePlant(h,'storm',pos+Vector(1,30),Vector(2,2))
                    end
                    Isaac.GetRoomEntities=function() return list end
                    if phase~='back' or fault~='no-back' then observe() end
                end
                local passed,why=A.check(nil,ctx)
                assert((passed==true)==(fault=='ok'),fault..' '..why)
            end
            local function beam()
                local l={Type=7,Visible=true,Variant=9,InitSeed=3,PositionOffset=Vector(0,-8)}
                l.Color={A=1,GetColorize=function() return {R=3,B=5,A=1} end}
                function l:ToLaser() return self end
                function l:GetSprite() return {Color=blue} end
                function l:IsCircleLaser() return false end
                return l
            end
            for _,fault in ipairs({'ok','gap','duplicate','red','jump','replaced','impact'}) do
                local ctx={cleanupFns={}}
                A.start(p,ctx,false,false,function(l) return l.Variant==9 end)
                for n,phase in ipairs({'spin','out','planted','back'}) do
                    local l=beam(); local list={l}
                    st.phase=phase; st.spinLinks=phase=='spin' and {} or nil
                    if phase=='out' then
                        if fault=='gap' then list={}
                        elseif fault=='duplicate' then list[2]=beam()
                        elseif fault=='red' then l.Color.GetColorize=function() return {R=1,B=0,A=1} end
                        elseif fault=='jump' then l.PositionOffset=Vector(0,-23)
                        elseif fault=='replaced' then l.InitSeed=4
                        elseif fault=='impact' then list[2]={Type=1000,Variant=50,Visible=true,Parent={Type=7,Variant=2}} end
                    end
                    Isaac.GetRoomEntities=function() return list end
                    observe()
                end
                local passed,why=A.check(nil,ctx)
                assert((passed==true)==(fault=='ok'),fault..' '..why)
            end
        ''')

    def test_blood_ring_handoff_retains_one_attack_and_restores_follower_physics(self):
        self.run_lua('''
            LaserVariant={THIN_RED=2,THICK_RED=1}
            LaserSubType={LASER_SUBTYPE_RING_LUDOVICO=1}
            ModCallbacks.MC_PRE_LASER_UPDATE=500
            ModCallbacks.MC_POST_RENDER=501
            local callbacks={}
            function ConchBlessing:AddCallback(id,fn) callbacks[id]=fn end
            local L=load(loadsource('scripts.items.collectibles.mjolnir_lasers'))()
            local p=player(1)
            local k=club(p)
            local link={home=EntityPtr(p)}
            local st={spinLinks={one=link},spinClubs={one=EntityPtr(k)}}
            local function circle(parent,hash)
                local l={hash=hash,Parent=parent,data={},Position=k.Position,PositionOffset=Vector(0,-10),
                    Variant=2,SubType=3,Radius=80,Visible=true,CollisionDamage=3.5,FrameCount=0,spr={}}
                function l:Exists() return not self.removed end
                function l:GetSprite() return self.spr end
                function l.spr:GetAnimation() return 'Laser0' end
                function l.spr:GetFrame() return 1 end
                function l:IsCircleLaser() return true end
                function l:ToLaser() return self end
                function l:GetData() return self.data end
                function l:Remove() self.removed=true end
                function l:Update() self.FrameCount=self.FrameCount+1; assert(self.SubType==3) end
                return l
            end
            local native,other=circle(k,111),circle(p,222)
            local kept=circle(p,333)
            kept.Color,kept.Variant,kept.SubType={},1,2
            local made=0
            Isaac.FindByType=function() return {native,other} end
            local out={{club=k,hammer=link}}
            k:GetData().cbMjolnirRingRadius=40
            L.watch(p,out,true)
            assert(not native.removed and not link.keptLasers) -- no firing API
            function p:FireTechXLaser() made=made+1; return kept end
            L.watch(p,out,true)
            assert(native.removed and not native.Visible and not other.removed)
            assert(kept.FrameCount==1 and kept.Radius==40 and made==1)
            -- The update draws with a neutral sprite. Each render tints
            -- it once, even after the engine clears it on an in-between frame.
            assert(kept.spr.Color~=kept.Color and kept.spr.Color[1]==1)
            for i=1,2 do
                L.showReady()
                assert(kept.SubType==3 and kept.spr.Color==kept.Color)
                kept.spr.Color=nil
            end
            assert(callbacks[500](nil,kept)==true)
            k:GetData().cbMjolnirRingRadius=60
            L.watch(p,out,true); assert(kept.FrameCount==2 and kept.Radius==60)
            assert(callbacks[500](nil,kept)==true)
            local pending=L.releaseSpin(p,st)
            assert(kept.FrameCount==2)
            local h={home=EntityPtr(p),state='out'}
            L.handoff(pending,{h})
            assert(h.keptLasers.ring1.Ref==kept and not link.keptLasers.ring1)
            L.keep(p,h,Vector(70,200)); L.keep(p,h,Vector(70,200))
            assert(kept.FrameCount==3 and kept.Radius==60 and made==1)
            assert(kept.CollisionDamage==3.5 and kept.Position.X==70)
            L.showReady(); L.showReady(true); assert(kept.SubType==3)
            L.drop(h); L.showReady()
            assert(kept.removed and not kept.Visible and not other.removed)
        ''')

    def test_tech_x_scales_only_the_parented_ring_and_freezes_release_size(self):
        self.run_lua('''
            local L=ConchBlessingRequire('scripts.items.collectibles.mjolnir_lasers')
            local p=player(1)
            for _,delay in ipairs({0,2,10,21,32}) do
                p.MaxFireDelay=delay
                local full=math.max(1,3*delay)
                for hold=0,full+24 do
                    local expected=40+40*math.min(1,math.max(0,hold-12)/full)
                    assert(math.abs(M.techRadius(p,{hold=hold})-expected)<1e-6)
                end
                assert(M.techRadius(p,{home=EntityPtr(p)})==80)
                assert(M.techRadius(p,{hold=1,autoOn=true})==40)
                assert(M.techRadius(p,{hold=1+full,autoOn=true})==80)
            end
            p.MaxFireDelay=10
            local parent=club(p)
            local data=parent:GetData()
            local function ring(owner)
                local l={Parent=owner,Variant=2,SubType=3,Radius=80,CollisionDamage=3.5,hash=9204}
                function l:ToLaser() return self end
                function l:IsCircleLaser() return true end
                function l:Exists() return true end
                function l:GetData() return {} end
                function l:GetSprite() return {GetAnimation=function() return 'Laser0' end,GetFrame=function() return 1 end} end
                return l
            end
            local mine,other=ring(parent),ring(p)
            Isaac.FindByType=function() return {mine,other} end
            local h={home=EntityPtr(p)}
            for _,hold in ipairs({12,18,27}) do
                data.cbMjolnirRingRadius=M.techRadius(p,{hold=hold})
                L.watch(p,{{hammer=h,club=parent}},false)
                assert(mine.Radius==40+40*(hold-12)/30 and mine.CollisionDamage==3.5)
                assert(other.Radius==80)
            end
            p.MaxFireDelay=1
            assert(h.engineLasers.ring1.radius==60 and h.engineLasers.ring1.damage==3.5)
            local l=ring(parent)
            L.fitRing(l,nil); assert(l.Radius==80)
            l.Variant=1; L.fitRing(l,40); assert(l.Radius==80)
            l.Variant=2; l.IsCircleLaser=function() return false end
            L.fitRing(l,40); assert(l.Radius==80)
        ''')

    def test_charge_hides_the_stale_full_circle_only_until_the_real_path_is_ready(self):
        self.run_lua('''
            local L=ConchBlessingRequire('scripts.items.collectibles.mjolnir_lasers')
            local l={Variant=2,Visible=true,Radius=80,FrameCount=0,hash=1297,data={}}
            local sampled=80
            function l:ToLaser() return self end
            function l:GetData() return self.data end
            function l:IsCircleLaser() return true end
            function l:Exists() return true end
            function l:GetSprite() return {GetAnimation=function() return 'Laser0' end,GetFrame=function() return 1 end} end
            function l:GetNonOptimizedSamples()
                local p={1,2,3,4,5}
                function p:Get(i) return Vector(50+sampled*math.cos(math.pi*i/2),20+sampled*math.sin(math.pi*i/2)) end
                return p
            end
            L.fitRing(l,40)
            assert(l.Radius==40 and not l.Visible)
            L.showReady(); assert(not l.Visible)
            sampled=40; L.showReady(); assert(l.Visible)
            L.fitRing(l,55); assert(not l.Visible)
            L.showReady(true); assert(l.Visible)
            l.GetNonOptimizedSamples=nil; L.fitRing(l,58)
            assert(l.Radius==58 and l.Visible)
        ''')

    def test_only_a_technology_circle_on_a_hammer_holds_steady_exposure(self):
        self.run_lua('''
            local L=ConchBlessingRequire('scripts.items.collectibles.mjolnir_lasers')
            for _,variant in ipairs({1,2,9}) do
                for _,circle in ipairs({true,false}) do
                    for _,anim in ipairs({'Laser0','Laser1','Laser0Fade','LargeRedLaser'}) do
                        local s={GetAnimation=function() return anim end,GetFrame=function(t) return t.n end}
                        function s:SetFrame(name,n) assert(name==anim); self.n=n end
                        local laser={Variant=variant,IsCircleLaser=function() return circle end,GetSprite=function() return s end}
                        for n=0,2 do
                            s.n=n; L.steadyRing(laser)
                            local steady=variant==2 and circle and (anim=='Laser0' or anim=='Laser1')
                            assert(s.n==(steady and 1 or n))
                        end
                    end
                end
            end
        ''')

    def test_a_brimstone_tether_replaces_only_its_own_native_beam_and_stays_with_the_hammer(self):
        got = self.run_lua('''
            local L=ConchBlessingRequire('scripts.items.collectibles.mjolnir_lasers')
            local p,other=player(1),player(0)
            local k=club(p); k.Position=Vector(220,300)
            local h={home=EntityPtr(p)}
            local created,serial={},9000
            local function beam(owner,variant,tip)
                serial=serial+1
                local l={hash=serial,Parent=owner,Variant=variant,Timeout=-1,CollisionDamage=3.5,Position=owner.Position,
                    PositionOffset=Vector(0,-8),tip=tip,data={}}
                function l:GetData() return self.data end
                function l:Exists() return not self.removed end
                function l:Remove() self.removed=true end
                function l:ToLaser() return self end
                function l:IsCircleLaser() return false end
                function l:GetEndPoint()
                    if self.MaxDistance then return self.Position+Vector(1,0)*self.MaxDistance end
                    return self.tip end
                function l:SetMaxDistance(n) self.MaxDistance=n end
                return l
            end
            local native=beam(p,2,k.Position)
            native.Child={Type=EntityType.ENTITY_EFFECT,Variant=50,Visible=true}
            local foreign=beam(other,2,k.Position)
            function p:FireBrimstone(dir,source)
                assert(source==p); local l=beam(source,9,k.Position); created[#created+1]=l; return l end
            Isaac.FindByType=function(kind)
                local out={}; if kind~=7 then return out end
                for _,l in ipairs({native,foreign,created[1]}) do if l:Exists() then out[#out+1]=l end end
                return out end
            L.watch(p,{{hammer=h,club=k}},true)
            local l=created[1]
            local first=native.removed and not native.Visible and not native.Child.Visible and not foreign.removed
                and l and l.Variant==9 and l.CollisionDamage==3.5
            k.Position=Vector(250,300)
            L.watch(p,{{hammer=h,club=k}},true)
            local flight=#created==1 and l:GetEndPoint():Distance(k.Position)<1e-6
            L.keep(p,h,Vector(280,300))
            local planted=#created==1 and l:GetEndPoint():Distance(Vector(280,300))<1e-6
            L.drop(h)
            return first,flight,planted,l.removed,not foreign.removed''')
        self.assertEqual(got, (True, True, True, True, True))

    def test_native_tether_length_pairs_adjacent_holder_and_familiar_clubs_without_swapping_damage(self):
        got = self.run_lua('''
            local L=ConchBlessingRequire('scripts.items.collectibles.mjolnir_lasers')
            local p, familiar=player(1),player(0)
            familiar.Position=Vector(120,300)
            local first,second=club(p),club(familiar)
            first.Position=Vector(136,300); second.Position=Vector(156,300)
            local h1,h2={home=EntityPtr(p)},{home=EntityPtr(familiar)}
            local serial=9100
            local function beam(owner,length,damage,variant)
                serial=serial+1
                local l={hash=serial,Parent=owner,Variant=variant,Timeout=-1,CollisionDamage=damage,
                    Position=owner.Position,AngleDegrees=0,MaxDistance=length,PositionOffset=Vector(0,-8),data={}}
                function l:GetData() return self.data end
                function l:Exists() return not self.removed end
                function l:Remove() self.removed=true end
                function l:ToLaser() return self end
                function l:IsCircleLaser() return false end
                function l:GetEndPoint() return self.Position+Vector(self.MaxDistance+16,0) end
                function l:SetMaxDistance(n) self.MaxDistance=n end
                return l
            end
            local a,b=beam(p,36,3.5,2),beam(p,56,1.75,2)
            local made={}
            function p:FireBrimstone(_,source)
                local l=beam(source,0,0,9); made[#made+1]=l; return l end
            Isaac.FindByType=function() return {a,b} end
            L.watch(p,{{hammer=h1,club=first},{hammer=h2,club=second}},true)
            local l1,l2=h1.keptLasers.beam1.Ref,h2.keptLasers.beam1.Ref
            return #made,a.removed,b.removed,l1.CollisionDamage,l2.CollisionDamage,l1.Parent==p,l2.Parent==familiar''')
        self.assertEqual(got, (2, True, True, 3.5, 1.75, True, True))

    def test_the_auto_throw_is_an_engine_club_too(self):
        got = self.run_lua('''
            local p=player(1); local k=club(p); p.MaxFireDelay=-0.25; tick()
            p.aim=Vector(1,0); for i=1,13 do tick() end
            local auto=hammers(p)[1]
            return auto~=nil and auto.auto==true and auto.knife.Ref.made==true and auto.knife.Ref.flying==true
                and not k.flying''')
        self.assertTrue(got)

    def test_with_epic_fetus_monstros_lung_lobs_its_rockets_as_hammers_round_the_first(self):
        # User: "에픽 + 폐면 미사일이 더미로 떨어지는걸로아닌데 아닌가? 그럼 여기서도 동작을
        # 몬폐 실제 날아가는 폭탄수만큼 해야하지" (`cb test mjolnir spawns`: 3 or 4
        # rockets a shot, within 80 px of the first; the bone fires one).
        got = self.run_lua('''
            local n0=40000
            local function entity(t) n0=n0+1; t.hash=n0; t.data={}
                function t:GetData() return self.data end
                function t:Exists() return not self.removed end
                return t end
            local p=player(1); local k=club(p); p.modifiers=8; tick()
            p.rolls={0.9, 0.0,0.5, 0.25,1.0, 0.5,0.25, 0.75,0.5}  -- 4 rockets; angles and distances
            local rocket=entity({Type=1000,Variant=118,SubType=0,SpawnerEntity=p,Position=Vector(110,300),
                PositionOffset=Vector(-8,-4),Visible=true})
            M.onEffectInit(nil,rocket)
            local st=T.state(p)
            local queued=#st.lobs
            for i=1,5 do tick() end
            rocket.PositionOffset=Vector(0,-64); rocket.Position=Vector(200,300); tick()
            renders={}; M.onRoomRender()
            local drawn=0
            for _,r in ipairs(renders) do if r.anim=='Spin' then drawn=drawn+1 end end
            rocket.Position=Vector(400,300); rocket.PositionOffset=Vector(0,-300); tick()
            local boom=entity({Type=1000,Variant=1,Position=Vector(420,300)}); M.onEffectInit(nil,boom)
            rocket.removed=true; tick()
            local afterLead=#hammers(p,'planted')
            tick()
            local far=0
            for _,planted in ipairs(hammers(p,'planted')) do far=math.max(far, planted.spot:Distance(Vector(420,300))) end
            local damage=exploded[1] and exploded[1].damage
            return queued, drawn, afterLead, #hammers(p,'planted'), #exploded, damage, far, st.phase''')
        self.assertEqual(got[0], 4)          # the bone's rocket and three more
        self.assertEqual(got[1], 4)          # each drawn as a hammer in the air
        self.assertEqual(got[2], 4)          # all land with the first, where its rocket exploded
        self.assertEqual(got[3], 4)          # and stay
        self.assertEqual(got[4], 3)          # each of the rest explodes...
        self.assertAlmostEqual(got[5], 4 * 10 + 30)   # ...as the bone's rocket does
        self.assertLessEqual(got[6], 80)     # within 80 px of the first
        self.assertEqual(got[7], 'planted')

    def test_two_opposite_fire_keys_keep_the_charge_aimed_by_the_last_pressed(self):
        # User: "차징중에 다른키로 차징(왼쪽누르고있다가 왼쪽 누른상태로 오른쪽키 누르고
        # 왼쪽키 때기)이 전환이 안되는거같은데" (`cb test mjolnir switch`: the
        # shooting input reads 0,0 while both are held).
        got = self.run_lua('''
            local p=player(1); local k=club(p); p.brimstone=true; tick()
            pressed[4]=true; p.aim=Vector(-1,0)
            for i=1,20 do p.charge=i+1; tick() end
            pressed[5]=true; p.aim=Vector(0,0)                      -- right too: the input cancels out
            for i=1,5 do p.charge=0; tick() end
            local st=T.state(p)
            local kept = st.phase=='hand' and st.hold==25 and st.spinAt~=nil and st.aim.X==1
            pressed[4]=nil; p.aim=Vector(1,0)                       -- left let go
            for i=1,10 do tick() end
            pressed[5]=nil; p.aim=Vector(0,0); tick()
            for i=1,30 do tick() end
            local h=hammers(p,'planted')[1]
            return kept, st.phase, h and h.spot.X - 100''')
        self.assertTrue(got[0])                           # both held: still charging, aimed right
        self.assertEqual(got[1], 'planted')
        self.assertGreater(got[2], 0)                     # thrown right

    def test_tears_and_brimstone_balls_fired_with_the_lob_are_taken_away(self):
        # User: "몬스트로 눈물나갔는데 왜 패스야 그리고 혈사구체나갔는데 왜 패스야"
        # (`cb test mjolnir burst`: Lung's 14 tears and the ball came from the
        # holder as Epic Fetus's rocket went up).
        got = self.run_lua('''
            local p=player(1); local k=club(p); tick()
            local st=T.state(p); st.phase='lob'
            local function tear() local t={Type=2,Variant=1,FrameCount=0,SpawnerEntity=p,Position=Vector(100,300),data={},hash=7001}
                function t:GetData() return self.data end
                function t:Remove() self.removed=true end
                return t end
            local a=tear(); M.onTearUpdate(nil,a)
            local ball={Type=1000,Variant=113,FrameCount=0,SpawnerEntity=p,Position=Vector(100,300),data={},hash=7002}
            function ball:GetData() return self.data end
            function ball:Remove() self.removed=true end
            M.onEffectInit(nil,ball)
            local old=tear(); old.FrameCount=40; old.data.cbMjolnirOrb=false; st.phase='planted'
            M.onTearUpdate(nil,old)
            return a.removed==true, ball.removed==true, old.removed==nil''')
        self.assertEqual(tuple(got), (True, True, True))

    def test_dr_fetus_bombs_of_a_holder_are_taken_away_and_placed_bombs_stay(self):
        # User: "Dr. Fetus는 일단 무효화해줄수있나?": the bone with Dr. Fetus drops a
        # bomb at the feet as a charge starts (`cb test mjolnir spawns`).
        got = self.run_lua('''
            local p=player(1); local k=club(p); tick()
            local other=player(2); other.copies=0
            local function bomb(from, fetus, age) local b={Type=4,Variant=0,FrameCount=age or 0,SpawnerEntity=from,IsFetus=fetus,
                Position=Vector(100,300),data={},hash=7100}
                function b:GetData() return self.data end
                function b:Remove() self.removed=true end
                return b end
            local fired, placed, others, old = bomb(p,true), bomb(p,false), bomb(other,true), bomb(p,true,40)
            M.onBombInit(nil,fired); M.onBombInit(nil,placed); M.onBombUpdate(nil,others); M.onBombUpdate(nil,old)
            return fired.removed==true, placed.removed==nil, others.removed==nil, old.removed==nil''')
        self.assertEqual(tuple(got), (True, True, True, True))

    def test_every_throw_reaches_the_farthest_in_three_fire_delays_of_charge(self):
        # The engine's plain throw (`cb test mjolnir chargerate`): full at 3 x
        # MaxFireDelay, 238 px times its share; drawn throws follow it (user:
        # "던지는 차징속도는 연사비례").
        got = self.run_lua('''
            local a = T.throwReach(28, {MaxFireDelay=21})
            local b = T.throwReach(28, {MaxFireDelay=11})
            local c = T.throwReach(40, {MaxFireDelay=11})
            local d = T.throwReach(1, {MaxFireDelay=21})
            return a, b, c, d''')
        self.assertAlmostEqual(got[0], 3.78 * 28, places=3)            # base: as before
        self.assertAlmostEqual(got[1], 3.78 * 63 * 28 / 33, places=3)  # Sad Onion x4: 202 px, as the engine's 210
        self.assertAlmostEqual(got[2], 3.78 * 63, places=3)            # full past 33
        self.assertEqual(got[3], 50)                                   # never under the least

    def test_the_spin_turns_with_the_fire_rate_hitting_once_a_turn(self):
        # User: "돌리는 속도 스탯 비례해서 빠르게 해도되나?", "연사 비례하고 연사가
        # 높아야 지금수준으로 되게 해줘", "좀 더 빠르게 할 수는 있는데 적당히
        # 조절하라는거였어", "기본연사때 너무 느린데 저점 보완에 고점 고정하는법없나";
        # hits as often more (user: "같이 빨라짐").
        rates = list(self.run_lua('''
            local rates = {}
            for _, delay in ipairs({21, 9, 8, 5, 3, 1, -0.25, 200}) do rates[#rates+1] = M.spinRate({MaxFireDelay=delay}) end
            return rates''').values())

        def hits_at(delay):
            self.setUp()   # a fresh game each: the last one's players and enemies stay otherwise
            return self.run_lua('''
                local p=player(1); local k=club(p); p.Luck=-50; p.MaxFireDelay=%s; tick()
                local near=enemy(100,330)
                p.aim=Vector(1,0)
                for i=1,11 do tick() end                              -- the hold becomes a spin
                for i=1,96 do tick() end                              -- four turns at the old speed
                return #near.taken''' % delay)
        import math
        top = lambda tears: 1.5 * math.sqrt(tears / 7.5)
        self.assertAlmostEqual(rates[0], top(30 / 22))  # Mjolnir's own rate, 1.36 tears: 0.64x
        self.assertAlmostEqual(rates[1], top(3))        # 3 tears: 0.95x
        self.assertAlmostEqual(rates[2], 1)             # 3.3 tears: the old speed
        self.assertAlmostEqual(rates[3], top(5))        # 5 tears: 1.22x
        self.assertAlmostEqual(rates[4], 1.5)           # 7.5 tears: the fastest
        self.assertEqual(rates[5], 1.5)                 # 15 tears: no faster
        self.assertEqual(rates[6], 1.5)                 # 40 tears
        self.assertEqual(rates[7], 0.25)                # 0.15 tears: still seen turning
        slow, base, fast = hits_at(21), hits_at(8), hits_at(1)
        self.assertTrue(2 <= slow <= 3, slow)           # 96 updates, a turn 37.5 at 0.64x
        self.assertTrue(4 <= base <= 5, base)           # a turn 24
        self.assertTrue(6 <= fast <= 7, fast)           # a turn 16

    def test_above_thirty_tears_a_press_spins_and_throws_each_turn_gone_three_seconds_after_landing(self):
        # User: "연사가 10을 넘어가면, 누르자마자 망치돌리고 망치를 자동으로 던지는데 해당
        # 망치는 기존 차징발사랑 동일하게 던지고 3초후에 사라지게해줘", then "연사 10으로한거
        # 30으로 올려주고 한바퀴 돌때마다 던지도록해주라". (The double counts a render
        # frame an update: a turn is 24 here at the old speed, 12 updates in the
        # game; above 30 tears the spin is at its fastest, `spinMax`.)
        got = self.run_lua('''
            local p=player(1); local k=club(p); p.MaxFireDelay=0.2; tick()   -- 25 tears: not yet
            p.aim=Vector(1,0); for i=1,30 do tick() end
            local st=T.state(p)
            local below = #hammers(p)==0 and st.autoOn==nil and not p:CanShoot()   -- a charge, locked
            p.aim=Vector(0,0); tick()                                 -- thrown
            land(p); p.aim=Vector(1,0); tick(); p.aim=Vector(0,0); home(p)
            p.MaxFireDelay=-0.25; for i=1,40 do tick() end              -- 40 tears
            local half = 12 / M.data.spinMax                          -- the spin at its fastest: 8
            assert(half == math.floor(half), half)
            local inPath=enemy(100+120, 300)
            p.aim=Vector(1,0); tick()
            local spinning = st.spinAt~=nil and not p:CanShoot() and #hammers(p)==0   -- the head starts behind
            for i=1,half-1 do tick() end
            local beforeHalf = #hammers(p)==0                         -- just short of half a turn
            tick()
            local first = #hammers(p)                                 -- half a turn: the head at the aim
            local pet=hammers(p)[1]
            local made = pet.knife.Ref.made==true
            M.onPostEntityTakeDamage(nil,inPath,4,0,EntityRef(pet.knife.Ref),0,nil)   -- the club passes through
            for i=1,2*half-1 do tick() end
            local second = #hammers(p)
            tick()
            local third = #hammers(p)                                 -- a turn later
            p.aim=Vector(0,0); tick()
            local released = p:CanShoot() and st.spinAt==nil
            for i=1,60 do if pet.state=='planted' then break end tick() end
            local planted = pet.state=='planted' and math.abs(pet.spot.X-(100+3.78*63))<1e-3 and made and pet.knife==nil
            local hits=#inPath.taken                                  -- struck as it lands
            for i=1,5 do tick() end
            local craters=0 for _,e in ipairs(spawned) do if e.Variant==18 and not e.removed then craters=craters+1 end end
            local plantedNow=#hammers(p,'planted')
            craters = craters==plantedNow and craters or -craters
            local function has(x) for _,q in ipairs(hammers(p)) do if q==x then return true end end return false end
            for i=1,200 do if (pet.tick or 0) >= 85 then break end tick() end
            local stillOne = has(pet)                                 -- planted 85 updates
            for i=1,10 do tick() end
            local gone = not has(pet)
            for i=1,200 do if #hammers(p)==0 then break end tick() end   -- and the last
            local left=0 for _,e in ipairs(spawned) do if e.Variant==18 and not e.removed then left=left+1 end end
            return first, spinning and beforeHalf, second, third, released, planted, hits, craters, gone, left, stillOne, below''')
        self.assertTrue(got[11])             # at 25 tears a hold charges as ever
        self.assertEqual(got[0], 1)          # one as the head comes round to the aim
        self.assertTrue(got[1])              # spinning from the press, the bone locked
        self.assertEqual(got[2], 1)          # nothing more within the turn
        self.assertEqual(got[3], 2)          # the next a turn later
        self.assertTrue(got[4])              # let go: the attack back, the spin over
        self.assertTrue(got[5])              # planted the farthest throw away, an engine club
        self.assertGreaterEqual(got[6], 1)   # marked on the way, struck on landing
        self.assertGreaterEqual(got[7], 1)   # a crater under each planted
        self.assertTrue(got[10])             # still there just short of 3 s planted
        self.assertTrue(got[8])              # gone 3 s after landing
        self.assertEqual(got[9], 0)          # no crater left

    def test_thor_eye_trail_projects_each_spot_once_per_pass_and_tracks_scroll(self):
        self.run_lua('''
            local thor,p=ConchBlessing.thor,player(1)
            p.Visible=true; p.PositionOffset=Vector.Zero
            thor.active=function() return true end
            thor.gaugeFull=function() return 320 end
            local nulls,projections,scroll,draws,look=0,0,0,{},'HeadDown'
            Isaac.GetFrameCount=function() return frame*2 end
            Isaac.WorldToScreen=function(v) projections=projections+1; return v+Vector(scroll,0) end
            Isaac.ScreenToWorld=function(v) return v-Vector(scroll,0) end
            function p:GetSprite() return {GetOverlayAnimation=function() return look end} end
            function p:GetCostumeNullPos(name)
                nulls=nulls+1
                if look=='HeadUp' then return Vector.Zero end
                return Vector(name=='ConchThorEyeL' and -3 or 3,-8)
            end
            function Sprite()
                return {Load=function() end, SetFrame=function() end,
                    Render=function(self,pos) draws[#draws+1]=pos end}
            end
            for i=1,3 do
                frame=i; p.Position=Vector(150+i,120); draws={}; projections=0
                thor.onPostPlayerRender(nil,p,Vector.Zero)
            end
            assert(nulls==6 and projections==6)
            local prior=draws; draws={}; scroll=12; projections=0
            thor.onPostPlayerRender(nil,p,Vector(scroll,0))
            assert(#prior==#draws and #draws>0 and projections==6)
            for i,v in ipairs(draws) do assert(math.abs(v.X-prior[i].X-scroll)<0.00001) end
            frame=4; look='HeadUp'; projections=0
            thor.onPostPlayerRender(nil,p,Vector.Zero)
            assert(projections==0)
        ''')

    def test_pre_render_refreshes_only_the_current_knife_without_a_room_scan(self):
        self.run_lua('''
            local p=player(2); p.TearRange=600
            local k=club(p); local box=hitbox(k)
            Isaac.FindByType=function() error('render scanned other knives') end
            M.onPreKnifeRender(nil,k)
            assert(k:GetData().cbMjolnirSheet~=nil and box:GetData().cbMjolnirSheet==nil)
            M.onPreKnifeRender(nil,box)
            assert(box:GetData().cbMjolnirSheet~=nil)
            assert(math.abs(box.SpriteScale.X-k.SpriteScale.X*M.swingGrowth(p))<0.00001)
            p.TearRange=260
            M.onPreKnifeRender(nil,box)
            assert(math.abs(box.SpriteScale.X-k.SpriteScale.X*M.swingGrowth(p))<0.00001)
        ''')

    def test_a_familiars_club_is_the_holders_hammer_at_its_share(self):
        # User: "인큐 + 페어도 적용되게 못하나?". Incubus swings its own club, its
        # Parent the familiar (`cb test mjolnir familiars`: a swing 7.88 from
        # Incubus at Damage 3.5, the vanilla 3x at its 0.75).
        got = self.run_lua('''
            local p=player(1); p.Luck=50
            local inc={Type=3,Variant=80,SubType=0,Position=Vector(80,300),Player=p,hash=9001,data={}}
            function inc:GetData() return self.data end
            function inc:Exists() return true end
            function inc:ToFamiliar() return self end
            function inc:ToPlayer() return nil end
            local mine=club(p)
            local theirs=club(inc)                                    -- the familiar's club
            local hb=hitbox(theirs)
            tick()
            local picked = T.state(p).club and T.state(p).club.Ref==mine
            local e=enemy(200,300)
            local swing=M.onEntityTakeDamage(nil,e,4*0.75*3,0,EntityRef(inc),0,EntityRef(hb)).Damage
            M.onPostEntityTakeDamage(nil,e,swing,0,EntityRef(inc),0,EntityRef(hb))
            tick()
            local throw=M.onEntityTakeDamage(nil,e,4*0.75*1.5,0,EntityRef(theirs),0,nil).Damage
            M.onPostEntityTakeDamage(nil,e,throw,0,EntityRef(theirs),0,nil)
            local marked = T.state(p).marks[GetPtrHash(e)]~=nil
            M.onPreKnifeRender(nil, theirs); M.onPreKnifeRender(nil, hb)
            local sheets = {theirs.spr.sheet, hb.spr.sheet}
            p.copies=0; M.onPreKnifeRender(nil, theirs)
            return picked, swing, e.taken[1], throw, marked, sheets[1], sheets[2], theirs.spr.sheet''')
        self.assertTrue(got[0])                       # the holder's own club is still the one followed
        self.assertAlmostEqual(got[1], 3)             # swing: 1x at its 0.75 (Damage 4)
        self.assertAlmostEqual(got[2], 9)             # its bolt: 3x at its 0.75
        self.assertAlmostEqual(got[3], 3)             # throw: 1x at its 0.75
        self.assertTrue(got[4])                       # a thrown hit marks, as the holder's does
        self.assertEqual(got[5], 'gfx/effects/conch_mjolnir_club.png')
        self.assertEqual(got[6], 'gfx/effects/conch_mjolnir_club.png')   # its swing's whoosh too
        self.assertEqual(got[7], 'gfx/effects/effect_boneclub.png')      # Mjolnir let go: a bone again

    def test_with_flat_stone_the_throw_skips_with_lightning_at_each_touchdown_then_plants(self):
        # User: "Flat Stone은 퉁퉁 튕기잖아. 튕길때마다 번개치고 마지막에 멈추는거". The
        # engine hops the thrown club (`cb test mjolnir clubshoot`): its height over
        # the floor falls to 3.5 between hops and to 0 at the last.
        got = self.run_lua('''
            CollectibleType={COLLECTIBLE_FLAT_STONE=540}
            local p=player(1); local k=club(p)
            local has=p.HasCollectible
            function p:HasCollectible(id) return id==540 or has(self,id) end
            tick()
            p.aim=Vector(1,0)
            for i=1,75 do tick() end
            local locked = not p:CanShoot()
            p.aim=Vector(0,0); tick()
            local st=T.state(p)
            local hk=hammers(p)[1].knife.Ref
            local ys={-10,-22,-32,-38,-32,-22,-10,-3.5, -14,-24,-30,-24,-14,-4,0, 0,0,0}
            local e, struckAt, plantedAt
            for i,y in ipairs(ys) do
                hk.PositionOffset=Vector(0,y); tick()
                if i==8 then e=enemy(hk.Position.X, hk.Position.Y+30) end   -- beside the first touchdown
                if e and not struckAt and #e.taken>0 then struckAt=i end
                if not plantedAt and st.phase=='planted' then plantedAt=i end
            end
            local bolts=0 for _,n in ipairs(e.taken) do if n==12 then bolts=bolts+1 end end
            return locked, struckAt, bolts, st.phase, hammers(p)[1].spot.X, plantedAt''')
        self.assertTrue(got[0])                     # the attack locked at the throw's hold
        self.assertEqual(got[1], 9)                 # struck (3x) as the club rises off the first touchdown
        self.assertEqual(got[2], 1)                 # once: the field does not reach it
        self.assertEqual(got[3], 'planted')         # the last touchdown plants it
        self.assertAlmostEqual(got[4], 100 + 3.78 * 63, places=3)
        self.assertEqual(got[5], 15)                # down where it stopped

    def test_a_tap_is_left_to_the_engine_and_every_hold_past_the_lock_throws(self):
        # User: "공통 규칙이야. 망치는 무조건 휘두르기, 차징은 던지기": the plain bone's
        # hold throws a hammer of ours as an item's charge does; the engine never
        # throws the bone.
        got = self.run_lua('''
            local p=player(1); local k=club(p); tick()
            local bone={GetWeaponType=function() return WeaponType.WEAPON_BONE end, GetCharge=function() return 0 end}
            local st=T.state(p)
            -- the plain bone: its press swings, then its charge sits at 1 for 11 updates
            p.aim=Vector(1,0); p.charge=0; tick(); M.onWeaponFired(nil,Vector(1,0),nil,p,bone)
            for i=2,30 do p.charge=(i<13) and 1 or (i-11); tick() end
            local plain = not p:CanShoot() and st.chargeMode==nil and p.charge==0
            p.aim=Vector(0,0); p.charge=0; tick()
            local plainThrown = st.phase=='out' and #hammers(p)==1 and not k.flying
            land(p); p.aim=Vector(1,0); tick(); p.aim=Vector(0,0); home(p); tick()
            -- an item's charge, let go early: a swing, nothing locked or thrown
            p.aim=Vector(1,0)
            for i=1,6 do p.charge=i+1; tick() end
            local tapping = p:CanShoot() and st.chargeMode==true
            p.aim=Vector(0,0); p.charge=0; tick()
            local tapLeft = st.phase=='hand' and #hammers(p)==0 and p:CanShoot()
            -- held through a door: the hold goes on, locked (user: "방넘어갈때 차징
            -- 초기화됨"); let go it throws; a room change with the hammer out gives
            -- the attack back
            p.aim=Vector(1,0)
            for i=1,20 do p.charge=i+1; tick() end
            local heldLocked = not p:CanShoot()
            M.onNewRoom()
            local kept = not p:CanShoot() and st.hold==20 and st.chargeMode==true
            p.charge=0; tick()
            kept = kept and st.hold==21 and not p:CanShoot()
            p.aim=Vector(0,0); tick()
            kept = kept and #hammers(p)>0 and st.phase=='out'
            M.onNewRoom()
            local backAfterRoom = kept and p:CanShoot() and st.phase=='hand' and #hammers(p)==0
            -- with Epic Fetus the charge is its rocket's: nothing is locked
            p.charge=0; tick()
            CollectibleType={COLLECTIBLE_EPIC_FETUS=168}
            p.epic=true; p.aim=Vector(1,0)
            for i=1,30 do p.charge=i+1; tick() end
            local epicOpen = p:CanShoot()
            return plain, plainThrown, tapping, tapLeft, heldLocked, backAfterRoom, epicOpen''')
        self.assertEqual(tuple(got), (True, True, True, True, True, True, True))

    def test_losing_the_hammer_mid_lob_shows_the_rocket_and_gives_the_attack_back(self):
        got = self.run_lua('''
            local n0=30000
            local function entity(t) n0=n0+1; t.hash=n0; t.data={}
                function t:GetData() return self.data end
                function t:Exists() return not self.removed end
                return t end
            local p=player(1); local k=club(p); tick()
            local rocket=entity({Type=1000,Variant=118,SubType=0,SpawnerEntity=p,Position=Vector(110,300),
                PositionOffset=Vector(0,-80),Visible=true})
            M.onEffectInit(nil,rocket); tick()
            local lobbed=T.state(p).phase
            local locked=not p:CanShoot()
            p.copies=0; tick()
            return lobbed, locked, rocket.Visible, k.Visible, k.flying, p:CanShoot(), T.state(p)==nil''')
        self.assertEqual(tuple(got), ('lob', True, True, True, False, True, True))

    def test_a_drawn_hammer_away_gives_the_attack_back_on_room_change_exit_and_unload(self):
        got = self.run_lua('''
            local n0=30000
            local function entity(t) n0=n0+1; t.hash=n0; t.data={}
                function t:GetData() return self.data end
                function t:Exists() return not self.removed end
                return t end
            local p=player(1); local k=club(p); tick()
            local out={}
            for _,fn in ipairs({'onNewRoom','onGameExit','onModUnload'}) do
                local rocket=entity({Type=1000,Variant=118,SubType=0,SpawnerEntity=p,Position=Vector(110,300),
                    PositionOffset=Vector(0,-80),Visible=true})
                M.onEffectInit(nil,rocket); tick()
                local locked = T.state(p).phase=='lob' and not p:CanShoot() and k.Visible==false
                M[fn]()
                out[#out+1] = tostring(locked and p:CanShoot() and k.Visible==true)
                rocket.removed=true; tick()
            end
            return table.concat(out, ' ')''')
        self.assertEqual(got, 'true true true')

    def test_the_planted_field_is_drawn_on_the_floor_at_its_true_radius(self):
        got = self.run_lua('''
            local floor
            for _,r in ipairs(plain) do if r.cb==ModCallbacks.MC_PRE_BACKDROP_RENDER_WALLS then floor=r.fn end end
            local p=player(1); local k=club(p)
            tick()
            renders={}; floor(); local idle=#renders
            throw(p, 75); land(p)
            local s=hammers(p)[1].spot
            -- 100 world units are 65 px; the screen scaled about the field's spot
            local w2s=Isaac.WorldToScreen
            Isaac.WorldToScreen=function(v) return Vector(s.X+(v.X-s.X)*0.65, s.Y+(v.Y-s.Y)*0.65) end
            local function reach()
                local far, rim = 0, 0
                for _,r in ipairs(renders) do
                    local d=math.sqrt((r.x-s.X)^2+(r.y-s.Y)^2)
                    far=math.max(far,d)
                    if d>=37 and d<=41 then rim=rim+1 end
                end
                return far, rim
            end
            renders={}; floor(); local first=reach()
            frame=frame+30; renders={}; floor()
            local far, rim = reach()
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0)
            renders={}; floor()
            Isaac.WorldToScreen=w2s
            return floor~=nil, idle, first, far, rim, #renders''')
        self.assertTrue(got[0])          # drawn in the floor pass, under the enemies
        self.assertEqual(got[1], 0)      # nothing while the hammer is in hand
        self.assertLess(got[2], 13)      # it lands small (a quarter) and spreads
        self.assertLessEqual(got[3], 40.6)   # range 260 x 0.15 = 39 px (60 world units), the rim crackling 1.5 either way
        self.assertGreaterEqual(got[4], 96)  # 48 rim segments, a soft line and a core each
        self.assertEqual(got[5], 0)      # gone once it is called back

    def test_a_marked_enemy_shows_a_bolt_over_its_head_until_it_is_struck(self):
        got = self.run_lua('''
            local p=player(1); local k=club(p)
            local path=enemy(220,300)
            tick()
            renders={}; M.onRoomRender(); local before=0
            for _,r in ipairs(renders) do if math.abs(r.x-220)<=5 and r.y<290 then before=before+1 end end
            throw(p, 75)
            M.onPostEntityTakeDamage(nil,path,4,0,EntityRef(hammers(p)[1].knife.Ref),0,nil)
            M.onRoomRender()                 -- it pops in from nothing...
            frame=frame+20
            renders={}; M.onRoomRender()     -- ...and is full size after
            local over, top, bottom = 0, 999, -999
            for _,r in ipairs(renders) do
                if math.abs(r.x-220)<=5 and r.y<290 then over=over+1; top=math.min(top,r.y); bottom=math.max(bottom,r.y) end
            end
            land(p)
            renders={}; M.onRoomRender()
            local after=0
            for _,r in ipairs(renders) do if math.abs(r.x-220)<=5 and r.y<290 then after=after+1 end end
            return before, over, top, bottom, after, path.taken[1]''')
        self.assertEqual(got[0], 0)
        self.assertEqual(got[1], 6)          # the bolt's 3 strokes, a soft line and a core each
        self.assertGreater(got[2], 255)      # over the head (300 - 10 x 1.4 - 14 = 272), bobbing
        self.assertLess(got[3], 282)
        self.assertEqual(got[4], 0)          # struck as the hammer lands: the mark is gone
        self.assertEqual(got[5], 12)

    def test_the_landing_and_each_burn_play_the_games_lightning(self):
        got = self.run_lua('''
            local p=player(1); local k=club(p)
            tick()
            throw(p, 75)
            sounds={}
            land(p)
            local landed={}
            for _,s in ipairs(sounds) do landed[#landed+1]=s.id end
            sounds={}
            for i=1,12 do tick() end
            local empty=#sounds
            local h=hammers(p)[1]
            p.rolls={0.99, 0}
            enemy(h.spot.X, h.spot.Y+20)
            local function bolts()
                local n = 0
                for _,s in ipairs(sounds) do if s.id==#"Conch Dragon Bolt" then n=n+1 end end
                return n
            end
            for i=1,12 do tick() end
            local quiet=bolts()
            for i=1,30 do tick() end
            return landed[1], landed[2], #landed, empty, quiet, bolts()''')
        self.assertEqual(tuple(got[0:3]), (52, 136, 2))   # a ground pound under a lightning burst
        self.assertEqual(got[3], 0)          # nothing to burn, nothing heard
        self.assertEqual(got[4], 0)          # the first weak hit's roll failed: no bolt
        self.assertEqual(got[5], 1)          # the next, a second on, rolled one

    def test_the_field_hits_with_weak_lightning_each_second_and_each_hit_rolls_the_strong_bolt(self):
        # User: "약한 번개는 영역 내에 있으면 항상 연결된상태고, 내 데미지의 50%로"
        # "연쇄번개도 0.5초로 공유하고", "영역에서 약한 번개는 항상 때리고 때릴때마다 확률".
        got = self.run_lua('''
            local p=player(1); local k=club(p)
            tick()
            throw(p, 75); land(p)
            local h=hammers(p)[1]
            p.rolls={0.99, 0}
            local e=enemy(h.spot.X, h.spot.Y+20)
            tick()
            local first={#e.taken, e.taken[1], e.frozen, T.state(p).paralysed[GetPtrHash(e)].till-frame, #T.state(p).held}
            assert(e.freezeTicks==15)
            for i=1,29 do
                tick()
                assert((T.state(p).paralysed[GetPtrHash(e)]~=nil)==(i<15))
            end
            local early=#e.taken
            tick()
            return first[1], first[2], first[3], first[4], first[5], early, #e.taken, e.taken[2], e.taken[3], e.frozen''')
        self.assertEqual(tuple(got[0:5]), (1, 2, 1, 15, 1))  # at once: half of 4, paralysed 15 updates, the current on it
        self.assertEqual(got[5], 1)                          # nothing more inside the second
        self.assertEqual(tuple(got[6:10]), (3, 2, 12, 2))    # a second on: half again, its roll's 3x bolt, paralysed again

    def test_continuum_projects_overshoot_through_each_edge_and_inside_corner(self):
        self.run_lua('''
            local room={GetTopLeftPos=function() return Vector(60,80) end,
                GetBottomRightPos=function() return Vector(580,360) end}
            function room:IsPositionInRoom(v)
                return v.X>=60 and v.X<=580 and v.Y>=80 and v.Y<=360
                    and not (self.cut and v.X>320 and v.Y<220)
            end
            local function check(ox,oy,x,y,ex,ey)
                local p=M.projectiles.project(room,Vector(ox,oy),Vector(x,y))
                assert(room:IsPositionInRoom(p) and p:Distance(Vector(ex,ey))<.1,
                    ('got %.2f,%.2f expected %.2f,%.2f'):format(p.X,p.Y,ex,ey))
            end
            check(75,105,49,105,569,105)
            check(575,300,599,303,79,303)
            check(200,84,210,65,210,345)
            check(225,350,225,370,225,90)
            check(575,352,589,365,69,85)
            check(100,250,287,250,287,250)
            room.cut=true
            check(305,170,333,170,73,170)
            check(65,124,43,120,303,120)
            check(420,235,421,207,421,347)
            check(420,352,420,368,420,228)
            check(577,274,590,273,70,273)
            room.IsPositionInRoom=nil
            assert(M.projectiles.project(room,Vector(575,270),Vector(592,270)).X==72)
        ''')

    def test_continuum_uses_real_throw_flags_and_splits_terrain_at_the_wall(self):
        self.run_lua('''
            local p=player(1); club(p); tick()
            local game=Game()
            local room=game:GetRoom()
            room.GetTopLeftPos=function() return Vector(60,100) end
            room.GetBottomRightPos=function() return Vector(580,400) end
            game.GetRoom=function() return room end
            Game=function() return game end
            TearFlags.TEAR_CONTINUUM=4
            TearFlags.TEAR_ROCK=2
            local widths={}
            M.terrain.hit=function(_,terrain,a,b)
                if terrain then widths[#widths+1]=a:Distance(b) end
            end
            local launch=p.FireKnife
            function p:FireKnife(...)
                local k=launch(self,...)
                k.TearFlags=6
                function k:HasTearFlags(flag) return self.TearFlags & flag ~= 0 end
                function k:ClearTearFlags(flag) self.TearFlags=self.TearFlags & ~flag end
                return k
            end
            local advance=engine
            function engine()
                advance()
                for _,k in ipairs(knives) do
                    if k.flying and not k.removed then M.onKnifeUpdate(nil,k) end
                end
            end
            throw(p,75,Vector(-1,0))
            local hammer=hammers(p)[1]
            local k=hammer.knife.Ref
            for i=1,5 do tick() end
            assert(k.TearFlags==2 and k.Position.X>400 and k.Position.X<580)
            assert(hammer.knife.Ref==k and k:IsFlying())
            land(p)
            assert(math.abs(hammer.spot.X-(100+520-238.14))<1)
            assert(#widths>5)
            for _,width in ipairs(widths) do assert(width<32,'terrain sweep crossed the room') end
        ''')

    def test_lost_contact_triggers_only_on_a_damaging_field_and_preserves_friendly_shots(self):
        self.run_lua('''
            local p=player(1); club(p); tick()
            local other=player(1); club(other)
            EntityType.ENTITY_PROJECTILE=9
            TearFlags.TEAR_SHIELDED=2
            ProjectileFlags={CANT_HIT_PLAYER=1<<31}
            other.TearFlags=2
            throw(p,75); land(p)
            local center=hammers(p)[1].spot
            local shots={}
            local find=Isaac.FindByType
            Isaac.FindByType=function(kind,...)
                if kind==9 then return shots end
                return find(kind,...)
            end
            local function shot(x,friendly,reflected)
                local e={Position=center+Vector(x,0),Size=4}
                function e:Exists() return true end
                function e:ToProjectile() return self end
                function e:IsDead() return self.dead end
                function e:Die() self.dead=true end
                function e:HasProjectileFlags(flag) return reflected and flag==1<<31 end
                function e:HasEntityFlags(flag) return friendly and flag==EntityFlag.FLAG_FRIENDLY end
                shots[#shots+1]=e
                return e
            end
            local one,two,far,returned,friend=shot(0),shot(63),shot(65),shot(22,false,true),shot(-18,true)
            local e=enemy(center.X+10,center.Y)
            p.Luck=-10
            tick()
            assert(#e.taken==1 and not one.dead and not two.dead)
            p.TearFlags=2
            for i=1,29 do tick() end
            assert(not one.dead)
            tick()
            assert(one.dead and two.dead and not far.dead and not returned.dead and not friend.dead)
            local third=shot(20)
            e.TakeDamage=function() return false end
            for i=1,30 do tick() end
            assert(not third.dead)
            e.removed=true
            for i=1,31 do tick() end
            assert(not third.dead)
        ''')

    def test_coal_boosts_only_field_damage_by_throw_distance_and_battery_has_no_effect(self):
        self.run_lua('''
            CollectibleType={COLLECTIBLE_9_VOLT=116,COLLECTIBLE_LUMP_OF_COAL=132}
            local p=player(1); club(p); tick()
            function p:HasCollectible(id) return id==116 or id==132 and self.coal end
            local start=p.Position
            throw(p,75); land(p)
            local spot=hammers(p)[1].spot
            p.Position=Vector(200,380)
            local e=enemy(spot.X,spot.Y+20)
            p.rolls={0,0,0,0}
            for t=0,90 do
                if t==5 then p.coal=true end
                if t==76 then p.coal=false end
                local before=#e.taken
                tick()
                assert(#e.taken-before==(t%30==0 and 2 or 0),'field tick '..t)
                if t%30==0 then
                    local bonus=p.coal and start:Distance(spot)/40*0.6 or 0
                    assert(math.abs(e.taken[before+1]-2-bonus)<0.001 and e.taken[before+2]==12)
                end
                assert(e.frozen==1+t//30 and e.freezeTicks==15)
                assert((T.state(p).paralysed[GetPtrHash(e)]~=nil)==(t%30<15),'hold '..t)
            end
            assert(#p.rolls==0)
        ''')

    def test_coal_is_per_owner_and_per_field_and_keeps_wave_timing(self):
        self.run_lua('''
            CollectibleType={COLLECTIBLE_LUMP_OF_COAL=132}
            local p,other=player(1),player(1)
            other.Position=Vector(100,800)
            function p:HasCollectible(id) return id==132 end
            p.shots=3
            club(p); club(other); tick()
            throw(p,75); land(p)
            throw(other,75); land(other)
            local a,b=hammers(p)[2].spot,hammers(other)[1].spot
            local overlap=enemy(a.X,a.Y)
            local normal=enemy(b.X,b.Y)
            local pulses=0
            ConchBlessing.wave={fireRing=function(owner,_,_,opts)
                if owner==p then pulses=pulses+1; assert(opts.damage==2) end end}
            local late
            for t=0,29 do
                if t==10 then late=enemy(a.X,a.Y+4) end
                tick()
                assert(#overlap.taken==3 and normal.taken[1]==2)
                if late then assert(#late.taken==3) end
                assert(#normal.taken==1 and normal.frozen==1)
            end
            for i,h in ipairs(hammers(p)) do
                assert(math.abs(overlap.taken[i]-2-p.Position:Distance(h.spot)*0.6/40)<0.001)
            end
            assert(overlap.frozen==3 and late.frozen==3 and pulses==3)
        ''')

    def test_attractor_only_moves_nearby_hostiles_once_towards_the_closest_hammer(self):
        self.run_lua('''
            CollectibleType={COLLECTIBLE_STRANGE_ATTRACTOR=315}
            EntityFlag.FLAG_NO_KNOCKBACK=2
            local p=player(1); p.shots=3
            function p:HasCollectible(id) return id==315 and self.pull end
            club(p); tick(); throw(p,75); land(p)
            local spot=hammers(p)[2].spot
            local function dummy(x,y)
                local e=enemy(spot.X+x,spot.Y+y)
                e.Velocity=Vector.Zero
                return e
            end
            local e=dummy(85,0)
            local far=dummy(111,0)
            local rim=dummy(110,0)
            local anchored=dummy(90,0)
            function anchored:HasEntityFlags(flag) return flag==2 end
            local friendly=dummy(85,0)
            function friendly:HasEntityFlags(flag) return flag==EntityFlag.FLAG_FRIENDLY end
            local loot=pickup(spot.X+85,spot.Y)
            tick(); assert(e.Velocity:Length()==0)
            p.pull=true; tick()
            assert(e.Velocity.X==-1.5 and math.abs(e.Velocity.Y)<0.0001 and #e.taken==0)
            assert(rim.Velocity.X==-1.5 and far.Velocity:Length()==0)
            assert(anchored.Velocity:Length()==0 and friendly.Velocity:Length()==0 and loot.Velocity:Length()==0)
            e.Position=spot+Vector(50,0); tick()
            assert(#e.taken>0 and e.Velocity:Length()==0)
            p.pull=false; rim.Velocity=Vector.Zero; tick(); assert(rim.Velocity:Length()==0)
        ''')

    def test_with_jacobs_ladder_a_swing_hit_hops_weak_lightning_on_each_enemy_once(self):
        # User: "야곱의 사다리 + 묠니르는 연쇄번개 가능한거고", "야곱의 사다리
        # 연쇄번개는 약한번개를 튕기면서 확률적으로 강한번개를 내려치는거야", "약한 항상
        # + 강한 확률".
        got = self.run_lua('''
            local p=player(1); local k=club(p); local hb=hitbox(k)
            local has=p.HasCollectible
            local ladder=false
            function p:HasCollectible(id) return (id==494 and ladder) or has(self,id) end
            local reach=M.chain.reach(p)
            local a=enemy(130,300)
            local b=enemy(130+reach*0.6,300)
            local c=enemy(130+reach*1.2,300)
            local far=enemy(130+reach*1.2,300+reach*1.5)
            M.onPostEntityTakeDamage(nil,a,4,0,EntityRef(p),0,EntityRef(hb))
            for i=1,30 do tick() end
            local without=#a.taken+#b.taken+#c.taken+#far.taken
            ladder=true
            p.rolls={0.99, 0.99, 0}
            M.onPostEntityTakeDamage(nil,a,4,0,EntityRef(p),0,EntityRef(hb))
            tick()
            local started=#M.chain._test.links()
            local shown
            for i=1,30 do
                tick()
                if not shown and #M.hops==1 then shown=M.hops[1].till-frame end
            end
            M.onPostEntityTakeDamage(nil,a,4,0,EntityRef(p),0,EntityRef(hb))
            for i=1,30 do tick() end
            local h1, h2 = M.hops[1], M.hops[2]
            local drawn = h1.source.Ref==a and h1.ptr.Ref==b and h2.source.Ref==b and h2.ptr.Ref==c
            assert(b.freezeTicks==15 and c.freezeTicks==15)
            return without, started, #a.taken, b.taken[1], #b.taken, b.frozen, c.taken[1], c.taken[2], #c.taken, #far.taken,
                drawn, shown''')
        self.assertEqual(got[0], 0)                  # without it, a failed roll: nothing anywhere
        self.assertEqual(got[1], 1)                  # with it, the chain starts whatever the swing's roll
        self.assertEqual(got[2], 0)                  # a: the swing's own roll failed, no bolt
        self.assertEqual(tuple(got[3:6]), (2, 2, 2)) # b: half of 4 each swing, paralysed each time
        self.assertEqual(tuple(got[6:9]), (2, 12, 3))  # c: half, its roll's 3x bolt, then half again
        self.assertEqual(got[9], 0)                  # out of every one's reach
        self.assertTrue(got[10])                     # the current drawn a -> b, then b -> c
        self.assertEqual(got[11], 15)                # each shown while its enemy is paralysed

    def enable_arc_lasers(self):
        self.run_lua('''
            DamageFlag={DAMAGE_IGNORE_ARMOR=1<<30}
            arcs={}
            EntityLaser={ShootAngle=function(variant,from,angle,timeout,offset,owner)
                assert(variant==10)
                local l={data={},Type=7,Variant=variant,Position=from,SpawnerEntity=owner,angle=angle}
                function l:GetData() return self.data end
                function l:Exists() return not self.removed end
                function l:Remove() self.removed=true end
                function l:SetMaxDistance(d) self.distance=d end
                function l:SetOneHit(v) self.once=v end
                function l:ClearTearFlags(f) self.cleared=f end
                arcs[#arcs+1]=l
                return l
            end}
            function attempt(laser,target)
                return M.onEntityTakeDamage(nil,target,laser.CollisionDamage,2,
                    EntityRef(laser.SpawnerEntity),0,EntityRef(laser))
            end
            function accepted(laser,target)
                local info=attempt(laser,target)
                assert(info and info.DamageFlags==(2 | (1<<30)))
                target:TakeDamage(laser.CollisionDamage)
                M.onPostEntityTakeDamage(nil,target,laser.CollisionDamage,info.DamageFlags,
                    EntityRef(laser.SpawnerEntity),0,EntityRef(laser))
                assert(attempt(laser,target)==false)
            end
            function ladderOwner()
                local p=player(1); local k=club(p)
                function p:HasCollectible(id) return id==494 end
                tick()
                return p,k
            end
        ''')

    def test_thor_volt_has_a_separate_interval_and_four_hits_without_bolts(self):
        self.enable_arc_lasers()
        self.run_lua('''
            local p=ladderOwner()
            local storm=true
            ConchBlessing.thor.active=function(who) return storm and who==p end
            local shot={Position=Vector(300,300)}
            local targets={}
            for i=1,5 do targets[i]=enemy(355+(i-1)*125,300) end
            local data={}
            local start=frame
            M.chain.discharge(p,shot,data)
            assert(#arcs==1 and arcs[1].Position.X==300 and data.cbMjolnirZap==start+6)
            for i=1,4 do
                assert(#arcs==i and arcs[i].CollisionDamage==3)
                accepted(arcs[i],targets[i])
                tick()
                M.chain.discharge(p,shot,data)
                assert(#targets[i].taken==1 and targets[i].frozen==0)
            end
            assert(#arcs==4 and #targets[5].taken==0)
            tick(); M.chain.discharge(p,shot,data); assert(#arcs==4)
            tick(); M.chain.discharge(p,shot,data); assert(#arcs==5)
            storm=false
            assert(attempt(arcs[5],targets[1])==false)
            tick(); assert(#M.chain._test.links()==0)
        ''')

    def test_spiral_contact_requires_separation_and_uses_its_emission_point(self):
        self.run_lua('''
            local p=player(1)
            local st={}
            Isaac.GetRoomEntities=function() return enemies end
            ConchBlessing.wave={spinProfile=function() return 260 end}
            local target=enemy(200,300)
            local bolts=0
            local opts={speed=1,width=12,damage=2,reach=100,onStrike=function(n)
                assert(n==target); bolts=bolts+1
            end}
            for f=1,5 do
                M.spiral.emit(st,'one',p.Position,0,100,f,opts)
                if f==3 then target.Position=Vector(600,300) else target.Position=Vector(200,300) end
                M.spiral.update(st,p,f,M.lightning.isTarget)
            end
            assert(#target.taken==2 and target.taken[1]==2 and bolts==2)
            p.Position=Vector(300,300)
            M.spiral.update(st,p,16,M.lightning.isTarget)
            assert(st.spirals[1].points[1].px<220 and not st.spirals[1].tip)
            M.spiral.update(st,p,110,M.lightning.isTarget)
            assert(not st.spirals)
        ''')

    def test_c_section_owns_the_weapon_and_chooses_by_the_edge_of_the_target(self):
        self.run_lua('''
            local p=player(1)
            CollectibleType={COLLECTIBLE_C_SECTION=678}
            TearFlags.TEAR_FETUS_BONE=1
            function p:HasCollectible(id) return id==678 and self.section end
            p.section=true
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            assert(not p.enabled[WeaponType.WEAPON_BONE] and p.enabled[WeaponType.WEAPON_FETUS])
            Isaac.GetRoomEntities=function() return enemies end
            local home={Position=Vector(300,200)}
            local child={}
            local near=enemy(374,200)
            local far=enemy(180,200)
            M.fetus.aim(child,home,64,enemies,M.lightning.isTarget)
            assert(child.near and child.aim.X==1)
            near.Position=Vector(475,200)
            M.fetus.aim(child,home,64,enemies,M.lightning.isTarget)
            assert(not child.near and child.aim.X==-1)
            p.section=false
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            assert(p.enabled[WeaponType.WEAPON_BONE] and not p.enabled[WeaponType.WEAPON_FETUS])
        ''')

    def test_real_arc_only_damages_its_endpoint_once_and_chains_past_four(self):
        self.enable_arc_lasers()
        self.run_lua('''
            local p,k=ladderOwner()
            local targets={}
            for i=1,13 do targets[i]=enemy(i*160,300) end
            local rolls=0
            M.rollLightning=function(owner) assert(owner==p); rolls=rolls+1; return true end
            M.onPostEntityTakeDamage(nil,targets[1],4,0,EntityRef(p),0,EntityRef(hitbox(k)))
            tick()
            local start=frame
            for i=2,13 do
                assert(#arcs==i-1 and frame-start==i-2, 'expected one new laser per update')
                local beam=arcs[i-1]
                assert(beam and beam.SpawnerEntity==p and beam.once and beam.cleared==TearFlags.TEAR_JACOBS)
                assert(beam.procKey=='mjolnir_current' and beam.inherited.procChain)
                assert(beam.CollisionDamage==2 and beam.distance==160 and beam.Position.X==(i-1)*160)
                assert(attempt(beam,targets[i-1])==false)
                accepted(beam,targets[i])
                tick()
                assert(attempt(beam,targets[i])==false and attempt(beam,targets[i+1] or targets[1])==false)
                assert(targets[i].freezeTicks==15 and targets[i].taken[1]==2 and targets[i].taken[2]==12)
            end
            for i=1,15 do tick() end
            assert(#arcs==12 and rolls==13 and #M.hops==0 and #M.chain._test.links()==0)
            assert(#targets[1].taken==1 and targets[1].taken[1]==12)
            for i=2,13 do assert(#targets[i].taken==2) end
        ''')

    def test_arc_cancellation_owner_loss_and_reset_do_not_trigger_bolts(self):
        self.enable_arc_lasers()
        self.run_lua('''
            local p=ladderOwner()
            local a,b=enemy(100,300),enemy(330,300)
            local rolls=0
            M.rollLightning=function() rolls=rolls+1; return true end
            local function start()
                M.chain.start(p,a,0.5)
                tick()
            end
            start(); assert(#arcs==0)
            p.TearRange=410; start()
            assert(arcs[1].CollisionDamage==1 and attempt(arcs[1],b))
            tick() -- no applied callback
            assert(attempt(arcs[1],b)==false)
            start(); p.dead=true
            assert(attempt(arcs[2],b)==false)
            tick(); p.dead=false
            start(); M.chain.reset()
            assert(arcs[3].removed and #M.chain._test.links()==0)
            assert(rolls==0 and b.frozen==0 and #b.taken==0)
        ''')

    def test_swing_replaces_jacobs_flag_only_on_the_hitbox(self):
        self.enable_arc_lasers()
        self.run_lua('''
            local p,k=ladderOwner()
            local hb=hitbox(k)
            local flag=TearFlags.TEAR_JACOBS
            for _,e in ipairs({k,hb}) do
                e.TearFlags=flag|4
                function e:HasTearFlags(f) return self.TearFlags & f~=0 end
                function e:ClearTearFlags(f) self.TearFlags=self.TearFlags & ~f end
                function e:AddTearFlags(f) self.TearFlags=self.TearFlags|f end
            end
            M.onKnifeUpdate(nil,k); M.onKnifeUpdate(nil,hb)
            assert(hb.TearFlags==4 and k.TearFlags==(flag|4))
            M.chain.restore(hb)
            assert(hb.TearFlags==(flag|4))
            k.flying=true; M.onKnifeUpdate(nil,hb)
            assert(hb.TearFlags==(flag|4))
        ''')

    def test_the_planted_hammer_sends_a_ring_wave_as_it_lands_and_every_second(self):
        # User: "망치 박히면 wave 원형으로 쏘게해줘", then "박힌 망치에 wave 지속적으로
        # 발사되게해주고 초당 내 데미지 절반으로 마비해줘. 마비 시간은 0.5초로 하고 기본
        # wave 발사되는것들은 tech 먹은 파동 기준으로해줘". Wave decides whether the
        # holder has it; Mjolnir only says where, how hard and how long it freezes.
        got = self.run_lua('''
            local rings={}
            ConchBlessing.wave={fireRing=function(player,at,seed,opts)
                rings[#rings+1]={player=player,x=at.X,y=at.Y,frame=frame,tech=opts.tech,damage=opts.damage,freeze=opts.freeze,tint=opts.freezeColor} end,
                fireFrom=function() end}
            local p=player(2); local k=club(p)
            tick()
            throw(p, 75)
            local before=#rings
            land(p)
            local landed, at = #rings, frame
            for i=1,29 do tick() end
            local early=#rings
            tick()
            local second=#rings
            for i=1,60 do tick() end
            local held=#rings
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0)
            for i=1,40 do tick() end
            local after=#rings
            ConchBlessing.wave=nil
            local r1, r2 = rings[1], rings[2]
            return before, landed, early, second, held, after, r1.player==p, r1.x, r1.y, r2.frame-at,
                r1.tech, r1.damage, r1.freeze, rings[4].frame-rings[3].frame,
                r1.tint and r1.tint[1], r1.tint and r1.tint[3], r1.tint and r1.tint[7]''')
        self.assertEqual(tuple(got[0:6]), (0, 1, 1, 2, 4, 4))   # as it lands, then once a second until called back
        self.assertTrue(got[6])
        self.assertAlmostEqual(got[7], 100 + 3.78 * 63, places=3)   # where it planted
        self.assertEqual(got[8], 300)
        self.assertEqual(got[9], 30)
        self.assertTrue(got[10])                  # Technology's wave
        self.assertAlmostEqual(got[11], 4 * 0.5 * 1.25)   # half the damage, with the second copy's bonus
        self.assertEqual(got[12], 15)             # 0.5 s
        self.assertEqual(got[13], 30)
        # tinted 진's blue, the same as the field (user: "진 파랑색깔로 정정")
        self.assertEqual(tuple(got[14:17]), (0.85, 1.1, 0.45))

    def test_each_enemy_a_mjolnir_wave_strikes_rolls_lightning_like_a_swing_hit(self):
        # User: "파동으로 번개 trigger 되게해주라. 확률적으로". The swing's fan and a
        # planted hammer's ring both carry `onStrike`; each enemy struck rolls
        # 20% + 4% per luck and is struck for 3x the next update.
        got = self.run_lua('''
            local sent={}
            ConchBlessing.wave={fireFrom=function(player,at,dir,seed,ring,opts) sent[#sent+1]=opts end,
                fireRing=function(player,at,seed,opts) sent[#sent+1]=opts end}
            local p=player(1); club(p); tick()
            local weapon={GetWeaponType=function() return WeaponType.WEAPON_BONE end, GetCharge=function() return 0 end}
            M.onWeaponFired(nil,Vector(1,0),nil,p,weapon)
            local fan=sent[1] and sent[1].onStrike
            local a,b=enemy(200,300),enemy(220,300)
            p.rolls={0.19, 0.21}                       -- the first under 20%, the second over
            fan(a); fan(b); tick()
            local struckA, struckB = a.taken[1], b.taken[1]
            p.Luck=1; p.rolls={0.23}; fan(b); tick()   -- luck 1: 24%
            local lucky=b.taken[1]
            fan(nil); fan({})                          -- not an enemy: nothing
            ConchBlessing.wave=nil
            return struckA, struckB==nil, lucky''')
        self.assertAlmostEqual(got[0], 12)    # 3x Damage 4
        self.assertTrue(got[1])
        self.assertAlmostEqual(got[2], 12)

    def test_a_swing_sends_technologys_wave_or_brimstones_with_brimstone(self):
        got = self.run_lua('''
            local sent
            ConchBlessing.wave={fireFrom=function(player,at,dir,seed,ring,opts) sent={player=player,ring=ring,opts=opts} end}
            local p=player(1); club(p); tick()
            local weapon={GetWeaponType=function() return WeaponType.WEAPON_BONE end, GetCharge=function() return 0 end}
            M.onWeaponFired(nil,Vector(1,0),nil,p,weapon)
            ConchBlessing.wave=nil
            local plain = sent and sent.opts and sent.opts.tech
            CollectibleType={COLLECTIBLE_BRIMSTONE=118}
            local techs={}
            local tap={GetWeaponType=function() return WeaponType.WEAPON_BONE end, GetCharge=function() return 3 end}
            for _,how in ipairs({'item','bit'}) do
                local q=player(1); club(q); tick()
                if how=='item' then q.brimstone=true else q.modifiers=4 end
                ConchBlessing.wave={fireFrom=function(player,at,dir,seed,ring,opts) techs[#techs+1]=opts.tech end}
                M.onWeaponFired(nil,Vector(1,0),nil,q,tap)    -- with Brimstone a tap reads charge 3
            end
            local thrown=0
            ConchBlessing.wave={fireFrom=function() thrown=thrown+1 end}
            local r=player(1); club(r); tick()
            M.onWeaponFired(nil,Vector(1,0),nil,r,{GetWeaponType=function() return WeaponType.WEAPON_BONE end, GetCharge=function() return 30 end})
            ConchBlessing.wave=nil
            return sent and sent.player==p, sent and sent.ring==nil, plain, techs[1], techs[2], #techs, thrown''')
        self.assertEqual(tuple(got[0:3]), (True, True, True))
        # With Brimstone, the item or the weapon's bit, the waves are Brimstone's
        # (user: "웨이브 + 묠니르 + 혈사 하면 웨이브에서 나오는게 혈사웨이브로")
        self.assertEqual(tuple(got[3:5]), (False, False))
        self.assertEqual(got[5], 2)    # with Brimstone (which never throws) a tap's charge still makes it a swing
        self.assertEqual(got[6], 0)    # a charged throw without it sends none

    def test_the_ball_stays_electric_and_only_thor_electrifies_tears(self):
        # User: "혈사구체 ... 그냥 전기구체로 보이게 색깔이랑 지직거리는 이펙트",
        # "루도비코 ... 전기구체로 보이게", Monstro's Lung: "눈물만 전기로 꾸밈";
        # concept C "구전" picked, "여기에 전기 이펙트까지 추가해봐".
        got = self.run_lua('''
            function Color(...) local c={...}; function c:SetColorize(r,g,b,a) self.colorize={r,g,b,a} end; return c end
            local serial2=10000
            local function fakeSprite(file, sheet)
                local sp={file=file, sheet=sheet, anim='Idle', frame=2, loads=0}
                function sp:GetFilename() return self.file end
                function sp:GetLayer(i) local me=self; return {GetSpritesheetPath=function() return me.sheet end} end
                function sp:ReplaceSpritesheet(i,path) self.sheet=path end
                function sp:LoadGraphics() end
                function sp:Load(path) self.file=path; self.loads=self.loads+1; self.anim='' end
                function sp:Play(a) self.anim=a end
                function sp:GetAnimation() return self.anim end
                function sp:GetFrame() return self.frame end
                function sp:SetFrame(f) self.frame=f end
                return sp end
            local function ent(t) serial2=serial2+1; t.hash=serial2; t.data={}; t.Visible=true; t.Size=t.Size or 10
                t.Color=t.Color or {'orig'}; t.FrameCount=t.FrameCount or 1
                t.sprite=fakeSprite(t.Type==1000 and 'gfx/1000.113_brimstone ball.anm2' or 'gfx/002.000_tear.anm2', 'gfx/bulletatlas.png')
                function t:GetSprite() return self.sprite end
                function t:GetData() return self.data end
                function t:Exists() return not self.removed end
                function t:ToPlayer() return nil end
                return t end
            local p=player(1); club(p); tick()
            local orig={'orig'}
            local ball=ent({Type=1000,Variant=113,SpawnerEntity=p,Position=Vector(200,200),Color=orig})
            ball.sprite.anim='Appear'
            local other=ent({Type=1000,Variant=113,SpawnerEntity=player(0),Position=Vector(300,200)})
            M.onEffectInit(nil,ball); M.onEffectInit(nil,other)
            local white=M.data.ballWhite
            local ballDressed = ball.sprite.loads==1 and ball.sprite.file=='gfx/effects/conch_mjolnir_ball_white.anm2'
                and ball.sprite.anim=='Appear' and ball.sprite.frame==2
                and ball.Color[5]==0 and ball.Color.colorize and ball.Color.colorize[1]==white[1] and ball.Color.colorize[3]==white[3]
            ball.FrameCount=12; M.onEffectUpdate(nil,ball); local flash=ball.Color[5]
            ball.FrameCount=13; M.onEffectUpdate(nil,ball); local after=ball.Color[5]
            ball.FrameCount=14; M.onEffectUpdate(nil,ball); local plain=ball.Color[5]
            local trail=ent({Type=1000,Variant=111,Position=Vector(210,205)})
            local farTrail=ent({Type=1000,Variant=111,Position=Vector(400,200)})
            M.onEffectInit(nil,trail); M.onEffectInit(nil,farTrail)
            local tear=ent({Type=2,Variant=0,SpawnerEntity=p,Position=Vector(150,200),FrameCount=0})
            local blood=ent({Type=2,Variant=1,SpawnerEntity=p,Position=Vector(170,200),FrameCount=0})
            local tooth=ent({Type=2,Variant=2,SpawnerEntity=p,Position=Vector(190,200),FrameCount=0})
            local fetus=ent({Type=2,Variant=50,SpawnerEntity=p,Position=Vector(160,200),FrameCount=0})
            ConchBlessing.thor.active=function(owner) return owner==p and p.thor end
            for _,t in ipairs({tear,blood,tooth,fetus}) do
                M.onTearUpdate(nil,t)
                assert(not t.data.cbMjolnirOrb and t.Color[1]=='orig' and t.sprite.sheet=='gfx/bulletatlas.png')
            end
            p.thor=true
            for _,t in ipairs({tear,blood,tooth,fetus}) do M.onTearUpdate(nil,t) end
            local sheets = tear.sprite.sheet=='gfx/effects/conch_mjolnir_orb_tears.png'
                and blood.sprite.sheet=='gfx/effects/conch_mjolnir_orb_tears.png' and tear.Color.colorize==nil
            local toothTint = tooth.sprite.sheet=='gfx/bulletatlas.png' and tooth.Color.colorize~=nil
            local fetusTint = fetus.Color.colorize~=nil and fetus.sprite.sheet=='gfx/bulletatlas.png'
            tear.sprite.sheet='gfx/bulletatlas.png'; tear.FrameCount=5; M.onTearUpdate(nil,tear)   -- the engine reloads it
            local redressed = tear.sprite.sheet=='gfx/effects/conch_mjolnir_orb_tears.png'
            frame=7; renders={}; M.onRoomRender(); local arcs=#renders
            p.thor=false; tear.FrameCount=30; M.onTearUpdate(nil,tear)
            local back=tear.Color[1]=='orig' and tear.sprite.sheet=='gfx/bulletatlas.png' and tear.data.cbMjolnirOrb==false
            M.onModUnload()
            return ballDressed, other.sprite.loads==0 and other.Color.colorize==nil, trail.Color.colorize~=nil,
                farTrail.Color.colorize==nil, sheets, toothTint, fetusTint, redressed, arcs, back,
                ball.Color==orig and ball.sprite.file=='gfx/1000.113_brimstone ball.anm2', flash, after, plain''')
        self.assertTrue(got[0])               # the holder's ball: the vanilla art in white (user: "색깔만 바꾸는것도")
        self.assertTrue(got[1])               # another player's ball keeps its own
        self.assertTrue(got[2])               # the ball's blood trail turns 진 blue...
        self.assertTrue(got[3])               # ...but not a trail elsewhere
        self.assertTrue(got[4])               # plain and blood tears take the orb sheet
        self.assertTrue(got[5])               # a tear without one (a tooth) is tinted instead
        self.assertTrue(got[6])               # a fetus keeps its own sheet and gains crackle
        self.assertTrue(got[7])               # the sheet goes back on when the engine reloads the sprite
        self.assertGreaterEqual(got[8], 4 * 2 * 3 * 3)   # ball and 3 tears: 3 arcs of 3 strokes, glow and core, and more
        self.assertTrue(got[9])               # losing the set restores the original tear
        self.assertTrue(got[10])              # the mod unloading restores the ball's animation and colour
        self.assertEqual(tuple(got[11:14]), (0.35, 0.15, 0))   # a flash every 12 updates

    def test_the_orb_sheet_follows_the_vanilla_tear_layout_it_stands_in_for(self):
        # The tear sheet replaces layer 0 of the vanilla tear and blood tear
        # animations, so every cell they crop must hold an orb.
        import os
        from PIL import Image
        fx = os.path.join(ROOT, 'resources', 'gfx', 'effects')
        vanilla = os.path.join(ROOT, '..', '..', 'extracted_resources', 'resources', 'gfx')
        sheet = Image.open(os.path.join(fx, 'conch_mjolnir_orb_tears.png')).convert('RGBA')
        self.assertEqual(sheet.size, (256, 128))
        for name in ('002.000_tear.anm2', '002.001_blood tear.anm2'):
            path = os.path.join(vanilla, name)
            if not os.path.exists(path):
                continue
            text = Path(path).read_text(encoding='utf-8')
            crops = re.findall(r'XPivot="16" YPivot="16" XCrop="(\d+)" YCrop="(\d+)" Width="32" Height="32"', text)
            self.assertEqual(len(crops), 13, name)
            for x, y in crops:
                r, g, b, a = sheet.getpixel((int(x) + 16, int(y) + 16))
                self.assertEqual(a, 255, (name, x, y))       # an orb at every cell's pivot...
                self.assertGreaterEqual(b, r, (name, x, y))  # ...white or blue, never red

    def test_with_wave_the_brimstone_ball_goes_and_nothing_is_thrown(self):
        # User: "웨이브 + 묠니르 + 혈사 하면 웨이브에서 나오는게 혈사웨이브로 되게
        # 못하나? 기존 혈사구체 나가는거 없애고?", then "애초에 왜 던짐? 포가튼
        # 공격방식 그대로 사용하는대신 이미지만 바꾸기로한거아님? 그러면 다른게없어야지".
        got = self.run_lua('''
            local n0=40000
            local function ball(owner)
                n0=n0+1
                local b={Type=1000,Variant=113,SpawnerEntity=owner,Position=Vector(150,300),Color={},hash=n0,data={},FrameCount=0,
                    Visible=true}
                function b:GetData() return self.data end
                function b:Exists() return not self.removed end
                function b:Remove() self.removed=true end
                function b:GetSprite() return {} end
                return b end
            function Color(...) local c={...}; function c:SetColorize(r,g,b,a) self.colorize={r,g,b,a} end; return c end
            local p=player(1); p.waves=1; local k=club(p)
            p.charge=30; tick()
            local b=ball(p); M.onEffectInit(nil,b)
            tick(); tick()
            local q=player(1); club(q); tick()
            local kept=ball(q); M.onEffectInit(nil,kept)
            return b.removed==true, not k.flying and k.shot==nil, T.state(p).phase,
                kept.removed==nil and kept.Color.colorize~=nil''')
        self.assertTrue(got[0])                # with Wave the ball goes
        self.assertTrue(got[1])                # and the hammer is not thrown in its place
        self.assertEqual(got[2], 'hand')
        self.assertTrue(got[3])                # without Wave the ball stays, painted white

    def test_the_white_ball_is_the_vanilla_ball_without_its_red_tint(self):
        import os
        vanilla = os.path.join(ROOT, '..', '..', 'extracted_resources', 'resources', 'gfx', '1000.113_brimstone ball.anm2')
        mine = Path(ROOT, 'resources', 'gfx', 'effects', 'conch_mjolnir_ball_white.anm2').read_text(encoding='utf-8')
        self.assertIn('Spritesheet Path="effect_brimstoneball.png"', mine)   # the vanilla sheet, beside it in gfx/effects
        self.assertNotIn('GreenTint="0"', mine)
        if os.path.exists(vanilla):
            frames = lambda t: re.findall(r'<Frame [^>]*?XCrop="(\d+)"\s+YCrop="(\d+)"[^>]*?Delay="(\d+)"', t)
            self.assertEqual(frames(mine), frames(Path(vanilla).read_text(encoding='utf-8')))

    def test_orb_arcs_fork_and_crackle_across_the_face_in_some_shapes(self):
        got = self.run_lua('''
            function Color(...) local c={...}; function c:SetColorize() end; return c end
            local p=player(1); club(p); tick()
            ConchBlessing.thor.active=function(owner) return p==owner end
            local t={Type=2,Variant=2,SpawnerEntity=p,Position=Vector(150,200),FrameCount=0,Size=10,Visible=true,
                Color={}, data={}, hash=20001}
            function t:GetData() return self.data end
            function t:Exists() return true end
            function t:GetSprite() return {} end
            M.onTearUpdate(nil,t)
            local counts, seen = {}, {}
            for f=0,3*40,3 do frame=f; renders={}; M.onRoomRender(); counts[#renders]=true end
            for n in pairs(counts) do seen[#seen+1]=n end
            table.sort(seen)
            return seen[1], seen[#seen]''')
        self.assertEqual(got[0], 18)          # a shape with neither: 3 arcs x 3 strokes x 2
        self.assertGreater(got[1], 21)        # some shapes fork and crackle

    def test_the_holders_swing_sounds_heavier(self):
        got = self.run_lua('''
            local none=M.onPreSfxPlay(nil,252,1,0,false,1.0,0)
            local p=player(1); local k=club(p)
            tick()
            local idle=M.onPreSfxPlay(nil,252,1,0,false,1.0,0)
            k.spr.anim='Swing'; k.spr.frame=0
            local whoosh=M.onPreSfxPlay(nil,252,1,0,false,1.0,0)
            k.spr.frame=3
            local hit=M.onPreSfxPlay(nil,77,1,0,false,1.5,0)
            local other=M.onPreSfxPlay(nil,77,1,0,false,1.0,0)
            return none==nil, idle==nil, whoosh[5], whoosh[1], hit[5], other==nil''')
        self.assertTrue(got[0])              # nobody holds it: untouched
        self.assertTrue(got[1])              # not a swing: untouched
        self.assertAlmostEqual(got[2], 0.5)  # the whoosh, low (user: "0.5로해줘")
        self.assertEqual(got[3], 252)
        self.assertAlmostEqual(got[4], 1.15)
        self.assertTrue(got[5])              # only the club's own hit sound

    def test_a_fast_fire_rate_plays_the_swing_faster_to_finish_it(self):
        got = self.run_lua('''
            local p=player(1); local k=club(p)
            p.MaxFireDelay=10; k.spr.anim='Swing'; tick()
            local slow=k.spr.PlaybackSpeed
            p.MaxFireDelay=3; tick()
            local fast=k.spr.PlaybackSpeed
            k.spr.anim='Idle'; tick()
            local idle=k.spr.PlaybackSpeed
            return slow, fast, idle''')
        self.assertEqual(got[0], 1)          # a swing every 11 updates finishes on its own
        self.assertAlmostEqual(got[1], 2.25) # Soy Milk: a swing every 4 updates, 9 frames in 4
        self.assertEqual(got[2], 1)

    def test_a_press_while_it_flies_out_turns_it_home_without_planting(self):
        got = self.run_lua('''
            local p=player(1); local k=club(p)
            tick(); throw(p, 75); tick()
            local st=T.state(p); local h=hammers(p)[1]; local hk=h.knife.Ref
            p.aim=Vector(0,1); tick()
            local phase, state = st.phase, h.state
            local turned = hk.removed==true and h.at.X==hk.Position.X-20   -- the club gone, drawn home from where it was
            home(p)
            local craters=0 for _,e in ipairs(spawned) do if e.Variant==18 then craters=craters+1 end end
            return phase, state, turned, st.phase, craters''')
        self.assertEqual(tuple(got), ('back', 'back', True, 'hand', 0))

    def test_range_grows_the_swing_where_it_is_and_does_not_push_it_out(self):
        # User: "때리는 위치가아니라 그냥 때리는 범위가 전체적으로 커지는건데". The
        # engine pushes the hitbox out with range (74 out at 700) and steers it
        # by its Velocity; what a swing hits is the hitbox's SpriteScale
        # (`cb test mjolnir swingarea`).
        got = self.run_lua('''
            local p=player(1); local k=club(p); tick()
            local function swingAt(range, n)
                p.TearRange=range; p.copies=n
                local h=hitbox(k); h.Position=p.Position+Vector(74,0); h.Velocity=Vector(3,0)
                M.onKnifeUpdate(nil, h)
                return h
            end
            local far=swingAt(700, 1)
            local farOut, farStill, farGrown = far.Position.X-p.Position.X, far.Velocity.X, far.SpriteScale.X
            local base=swingAt(260, 1)
            local two=swingAt(700, 2)
            return farOut, farStill, farGrown, base.Position.X-p.Position.X, base.SpriteScale.X, two.SpriteScale.X,
                T.swingReach(p, 1), M.data.swingGrow''')
        self.assertAlmostEqual(got[0], (74 + 3) * 8 / 74, places=4)   # brought in to where it is at 260
        self.assertEqual(got[1], 0)                                    # and held there
        # grown instead, to reach as far as the engine's push (0.15 a unit) at every
        # range: a swing grown s hits enemies 8 + 64 s out
        self.assertAlmostEqual(got[7], 0.15 / 64)
        self.assertAlmostEqual(got[2], 1 + 0.15 / 64 * 440, places=6)
        self.assertAlmostEqual(got[3], 74)                             # at 260 the engine's own swing
        self.assertAlmostEqual(got[4], 1)
        self.assertAlmostEqual(got[5], 1.25 * (1 + 0.15 / 64 * 440), places=6)  # a second copy grows it too
        self.assertAlmostEqual(got[6], 8 + 56 * (1 + 0.15 / 64 * 440), places=4)  # the spin reaches as far

    def test_the_engines_club_is_only_ever_flying_out(self):
        # With Brimstone the engine fires Mom's Knives off a thrown club from
        # the update it turns until it is home (`cb test mjolnir turnknife`);
        # user: "나가는 비행만 엔진으로". The club goes the update before it turns.
        got = self.run_lua('''
            local p=player(1); p.shots=3; local k=club(p); tick()
            local seen, turned, away = 0, 0, 0
            local function look()
                for _,x in ipairs(knives) do
                    if not x.removed and x:GetData().cbMjolnirHammer then
                        seen=seen+1
                        if x.velocity<=0 then turned=turned+1 end
                        if T.state(p).phase~='out' then away=away+1 end
                    end
                end
            end
            p.aim=Vector(1,0); for i=1,75 do tick(); look() end
            p.aim=Vector(0,0)
            for i=1,40 do tick(); look() end
            p.aim=Vector(1,0); tick(); look(); p.aim=Vector(0,0)
            for i=1,40 do tick(); look() end
            -- called back while still flying out
            p.aim=Vector(1,0); for i=1,75 do tick(); look() end
            p.aim=Vector(0,0); for i=1,6 do tick(); look() end
            p.aim=Vector(1,0); tick(); look(); p.aim=Vector(0,0)
            for i=1,40 do tick(); look() end
            return seen>0, turned, away, turnKnives, T.state(p).phase''')
        self.assertEqual(tuple(got), (True, 0, 0, 0, 'hand'))

    def test_losing_the_item_restores_the_club_and_a_new_room_resets(self):
        got = self.run_lua('''
            local p=player(2); local k=club(p); tick()
            local dressed, scale = k.spr.sheet, k.Scale
            k.flying, k.velocity = true, 5; tick(); M.onNewRoom()
            local reset = k.flying==false and T.state(p).phase=='hand'
            p.copies=0; tick()
            return dressed, scale, reset, k.spr.sheet, k.Scale, T.state(p)==nil''')
        self.assertEqual(tuple(got), ('gfx/effects/conch_mjolnir_club.png', 1.25, True,
                                      'gfx/effects/effect_boneclub.png', 1, True))

    def test_the_swings_hitbox_wears_the_hammer_and_keeps_pace(self):
        got = self.run_lua('''
            local p=player(1); local k=club(p); local hb=hitbox(k)
            p.MaxFireDelay=3; k.spr.anim='Swing'; tick()
            local worn, speed = hb.spr.sheet, hb.spr.PlaybackSpeed
            M.onModUnload()
            return worn, speed, hb.spr.sheet''')
        self.assertEqual(got[0], 'gfx/effects/conch_mjolnir_club.png')   # it draws the whoosh
        self.assertAlmostEqual(got[1], 2.25)
        self.assertEqual(got[2], 'gfx/effects/effect_boneclub.png')

    def test_the_scythe_takes_the_clubs_animations_and_keeps_the_engines_layer_split(self):
        got = self.run_lua('''
            local function scytheSprite(hitbox)
                local s=sprite()
                s.file='gfx/008.002_bone scythe.anm2'
                s.shown={[0]=not hitbox,[1]=hitbox}
                function s:GetFilename() return self.file end
                function s:Load(path) self.file=path; self.shown={[0]=true,[1]=true}; self.sheet='scythe sheet' end
                function s:Play(a) self.anim=a end
                function s:SetFrame(f) self.frame=f end
                function s:GetLayer(i) local me=self
                    return {GetSpritesheetPath=function() return me.sheet end,
                        SetVisible=function(_,v) me.shown[i]=v end} end
                return s
            end
            local p=player(1); local k=club(p); k.Variant=2; k.spr=scytheSprite(false)
            local hb=hitbox(k); hb.Variant=2; hb.spr=scytheSprite(true)
            k.spr.anim='Swing'; k.spr.frame=3; tick()
            local club={k.spr.file, k.spr.sheet, k.spr.shown[0], k.spr.shown[1], k.spr.anim, k.spr.frame}
            local box={hb.spr.file, hb.spr.sheet, hb.spr.shown[0], hb.spr.shown[1]}
            M.onModUnload()
            return club[1], club[2], club[3], club[4], club[5], club[6], box[1], box[2], box[3], box[4],
                k.spr.file, k.spr.shown[0], k.spr.shown[1], hb.spr.file, hb.spr.shown[0], hb.spr.shown[1]''')
        club_anm2, sheet = 'gfx/008.001_Bone Club.anm2', 'gfx/effects/conch_mjolnir_club.png'
        self.assertEqual(tuple(got[0:6]), (club_anm2, sheet, True, False, 'Swing', 3))   # the hammer, no whoosh
        self.assertEqual(tuple(got[6:10]), (club_anm2, sheet, False, True))            # the whoosh alone
        scythe = 'gfx/008.002_bone scythe.anm2'
        self.assertEqual(tuple(got[10:16]), (scythe, True, False, scythe, False, True))

    def test_unload_restores_every_dressed_club(self):
        got = self.run_lua('''
            local p=player(3); local k=club(p); local hb=hitbox(k); tick()
            local s1, s2 = k.Scale, hb.Scale
            M.onModUnload()
            return s1, s2, k.spr.sheet, k.Scale, hb.Scale''')
        self.assertEqual(tuple(got), (1.5, 1.5, 'gfx/effects/effect_boneclub.png', 1, 1))

    # ------------------------------------------------------------ registry and text
    def test_registry_row(self):
        text = (ROOT / 'scripts/conch_blessing_items.lua').read_text(encoding='utf-8')
        row = re.search(r'\n    MJOLNIR = \{(.*?)\n    \},', text, re.S)[1]
        for needle in ('Isaac.GetItemIdByName("Mjolnir")', 'pool = { RoomType.ROOM_ANGEL }', 'quality = 4,',
                       'shopprice = 40,', 'CollectibleType.COLLECTIBLE_HOLY_LIGHT', 'flag = "neutral"',
                       'cache = "firedelay weapon"', 'stackable = true',
                       'CollectibleType.COLLECTIBLE_STRANGE_ATTRACTOR, type = "collectible" }] = "strange_attractor"',
                       'CollectibleType.COLLECTIBLE_LUMP_OF_COAL, type = "collectible" }] = "lump_of_coal"'):
            self.assertIn(needle, row)
        self.assertNotIn('COLLECTIBLE_9_VOLT', row)
        self.assertLess(text.index('\n    MJOLNIR = {'), text.index('\n    RAT = {'))

    def test_flooded_room_shocks_per_strike_with_scaled_damage_but_no_recursive_current(self):
        self.run_lua("""
            local p=player(1)
            local near,far=enemy(80,100),enemy(400,300)
            local g=Game()
            local room={wet=false,HasWater=function(r) return r.wet end}
            g.GetRoom=function() return room end
            Game=function() return g end
            Isaac.GetRoomEntities=function() return enemies end
            local m=ConchBlessing.mjolnir
            m.strike(p,near,1)
            assert(#near.taken==1 and #far.taken==0 and near.taken[1]==12)
            room.wet=true
            m.strike(p,near,0.75)
            assert(#near.taken==3 and near.taken[2]==9 and math.abs(near.taken[3]-0.9)<0.0001)
            assert(#far.taken==1 and math.abs(far.taken[1]-0.9)<0.0001)
            m.strike(p,nil,1,nil,nil,Vector(1,1))
            assert(#far.taken==2 and math.abs(far.taken[2]-1.2)<0.0001)
            p.rolls={0.99}
            m.weakHit(p,near,1)
            assert(#near.taken==5 and #far.taken==2)
            local gauge=0
            ConchBlessing.thor.active=function() return true end
            ConchBlessing.thor.struck=function(_,_,_,power) gauge=gauge+power end
            m.strike(p,near,1)
            m.strike(p,near,1,true)
            m.strike(p,near,1,nil,true)
            assert(gauge==40 and #near.taken==11 and #far.taken==5)
            for i=3,5 do assert(far.taken[i]==2) end
            room.wet=false
            m.strike(p,near,1)
            assert(gauge==60 and #near.taken==12 and #far.taken==5)
        """)

    def test_eid_text_follows_the_users_wording(self):
        # The compact base description retains the full hammer attack/recall
        # cycle, including guaranteed mark lightning, pickups and the catch ring.
        expected = {
            'en': [
                '1x hammer damage. Swing/spin/field hits: 20% (+4%/luck) for 3x lightning',
                '#{{Tears}} Tears ×0.5. Electricity and lightning ignore armor',
                "#{{Room}} {{ColorYellow}}Flooded rooms: +10% of each bolt's damage to all enemies{{CR}}",
                '#Charge: throw & plant. Press to recall, pulling pickups. Flight hits: lightning on land/catch',
                '#Planted: 50% damage/s, 0.5s paralysis',
                '#Catch: 1x damage shockwave & knockback',
                '%THOR_ISP%', '#{{Warning}} Requires REPENTOGON!',
            ],
            'kr': [
                '망치 100% 피해, 휘두름·회전·전기장 적중 시 20%(럭당 +4%)로 3배 낙뢰',
                '#{{Tears}} 연사 ×0.5, 전기·낙뢰는 방어력 무시',
                '#{{Room}} {{ColorYellow}}물이 찬 방에서 낙뢰마다 모든 적에게 낙뢰 피해의 10% 추가{{CR}}',
                '#차징해 던져 박고 재입력 회수(픽업도 끌고 옴). 비행 중 맞힌 적은 착지·회수 때 확정 낙뢰',
                '#박힘: 매초 50% 피해·0.5초 마비',
                '#회수 완료: 100% 피해 충격파·넉백',
                '%THOR_ISP%', '#{{Warning}} REPENTOGON이 필요합니다!',
            ],
            'urimal': [
                '망치 1배 아픔, 휘두름·돌림·전기장 적중 시 2할(행운마다 4푼 더)로 3배 벼락',
                '#{{Tears}} 쏘는 빠르기 ×0.5, 전기와 벼락은 방어력 무시',
                '#{{Room}} {{ColorYellow}}물이 찬 방에서 벼락마다 모든 적이 벼락 아픔의 1할만큼 더 다침{{CR}}',
                '#모아 던져 박고 다시 눌러 돌아옴(주울 것도 끌고 옴). 비행 적중 시 착지·회수 때 반드시 벼락',
                '#박힘: 1초마다 5할 아픔·0.5초 저림',
                '#손에 오면: 1배 아픔·밀침 물결',
                '%THOR_ISP%', '#{{Warning}} 덧붙임 도우미(REPENTOGON)가 있어야 합니다!',
            ],
        }
        for lang, expected_lines in expected.items():
            text = (ROOT / f'scripts/locale/{lang}.lua').read_text(encoding='utf-8')
            block = re.search(r'\n        MJOLNIR = \{(.*?)\n        \},', text, re.S)[1]
            lines = re.findall(r'"([^"]*)"', block.split('eid = {', 1)[1].split('synergies = {', 1)[0])
            self.assertEqual(lines, expected_lines, lang)
            # The ring's radius and the field's factor stay out (user decision).
            self.assertNotIn('150', block, lang)
            self.assertNotIn('0.3', block, lang)
        kr = (ROOT / 'scripts/locale/kr.lua').read_text(encoding='utf-8')
        self.assertIn('flat_stone = "던진 망치가 튈 때마다 번개, 끝에 박힘"', kr)
        self.assertIn('name = "묠니르"', kr)


if __name__ == '__main__':
    unittest.main()
