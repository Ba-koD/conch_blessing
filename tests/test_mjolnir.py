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
EntityType={ENTITY_PLAYER=1,ENTITY_FAMILIAR=3,ENTITY_KNIFE=8,ENTITY_EFFECT=1000}
EffectVariant={BOMB_CRATER=18,LASER_IMPACT=50,HAEMO_TRAIL=111,BRIMSTONE_BALL=113}
TearVariant={BLOOD=1,FETUS=50}
spawned={}
exploded={}
shakes=0
EntityPartition={ENEMY=8}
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
        if kind==8 then for _,k in ipairs(knives) do
            if not k.removed and (variant==nil or k.Variant==variant) and (sub==nil or k.SubType==sub) then out[#out+1]=k end
        end end
        return out end,
    FindInRadius=function(pos,r) local out={}
        for _,e in ipairs(enemies) do if not e.removed and e.Position:Distance(pos)<=r then out[#out+1]=e end end
        return out end,
    WorldToScreen=function(p) return p end,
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
    function k:Reset() self.flying=false; self.velocity=0; self.distance=0 end
    function k:Shoot(charge,range) self.flying=true; self.velocity=10; self.shot=range end
    knives[#knives+1]=k
    return k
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
    function e:HasEntityFlags() return false end
    function e:TakeDamage(n) self.taken[#self.taken+1]=n end
    function e:AddFreeze() self.frozen=self.frozen+1 end
    function e:SetColor() end
    function e:AddVelocity(v) self.Velocity=self.Velocity+v end
    enemies[#enemies+1]=e
    return e
end
M=ConchBlessingRequire('scripts.items.collectibles.mjolnir')
T=M._test
function tick() frame=frame+1; M.onUpdate() end
'''


class MjolnirTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.globals().loadsource = source
        self.lua.execute(SETUP)

    def run_lua(self, code):
        return self.lua.execute(code)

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
        # 동일하게 작동하는 망치박히는거야". The extra clubs hang off the first
        # (their Parent) and stayed out spinning where it planted.
        got = self.run_lua('''
            local rings={}
            ConchBlessing.wave={fireRing=function(player,at) rings[#rings+1]=at.X..','..at.Y end, fireFrom=function() end}
            local p=player(1); local k=club(p)
            local function extra(y) local e=club(p); e.Parent=k; e.SpawnerEntity=p; e.Position=Vector(100,y); return e end
            local up, down = extra(270), extra(330)
            tick()
            local mainFound = T.state(p).club and T.state(p).club.Ref==k
            k.flying, k.velocity = true, 12; up.flying, down.flying = true, true; tick()
            k.velocity=3; k.Position=Vector(334,300); up.Position=Vector(330,230); down.Position=Vector(330,370); tick()
            k.velocity=-1; tick()
            local st=T.state(p)
            local spots=#st.spots
            local hidden = k.Visible==false and up.Visible==false and down.Visible==false
            local craters=0 for _,e in ipairs(spawned) do if e.Variant==18 and not e.removed then craters=craters+1 end end
            local landing=#rings
            up.Position=Vector(334,226)
            local nearUp, nearDown, nearMain, both = enemy(334,196), enemy(330,400), enemy(370,300), enemy(334,263)
            for i=1,30 do k.velocity=-1; tick() end
            local moved = st.spots[2].spot.Y==226
            local snap={nearUp.frozen, nearDown.frozen, nearMain.frozen, #nearUp.taken, #nearDown.taken, #nearMain.taken,
                both.frozen, #both.taken}
            up.Position=Vector(300,150); k.velocity=-1; tick()   -- the holder moves: the hidden club swings round with it
            local stays = st.spots[2].spot.Y==226 and up.EntityCollisionClass==0
            local pulses=#rings-landing
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0)
            local shown = k.Visible==true and up.Visible==true and down.Visible==true
            local left=0 for _,e in ipairs(spawned) do if e.Variant==18 and not e.removed then left=left+1 end end
            ConchBlessing.wave=nil
            return mainFound, spots, hidden, craters, landing, pulses, snap[1], snap[2], snap[3],
                snap[4], snap[5], snap[6], moved, shown, left, snap[7], snap[8], stays''')
        self.assertTrue(got[0])                       # the first club is the hammer the state follows
        self.assertEqual(tuple(got[1:3]), (3, True))  # three hammers planted, the spinning clubs hidden
        self.assertEqual(got[3], 3)                   # a crater under each
        self.assertEqual(tuple(got[4:6]), (3, 3))     # a ring from each as they land and each second
        self.assertEqual(tuple(got[6:9]), (1, 1, 1))      # each field paralyses its own enemy for a second
        self.assertEqual(tuple(got[9:12]), (1, 1, 1))     # and hits it once in those 30 updates
        self.assertTrue(got[12])                      # a spot follows its club as it settles
        self.assertTrue(got[13])                      # called back: all shown again
        self.assertEqual(got[14], 0)                  # and the craters gone
        self.assertEqual(tuple(got[15:17]), (2, 2))   # in two fields: paralysed and hit by both
        self.assertTrue(got[17])                      # once settled its spot stays, the hidden club hitting nothing
        # (user: "멀티샷 쏜거 왜 내가 움직일때마다 위치가 움직이는거지")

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
            local p=player(1); local k=club(p); local hb=hitbox(k)
            local a,b=enemy(130,300),enemy(130,320)
            p.rolls={0.1,0.5}
            M.onPostEntityTakeDamage(nil,a,4,0,EntityRef(p),0,EntityRef(hb))
            M.onPostEntityTakeDamage(nil,b,4,0,EntityRef(p),0,EntityRef(hb))
            local before=#a.taken
            tick()
            return before, a.taken[1], #b.taken, calls[1]''')
        self.assertEqual(tuple(got), (0, 12, 0, 'mjolnir_bolt'))   # lightning 3x (user: "번개 데미지는 일괄적으로 3배로 올려")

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
            local path=enemy(220,300)
            tick()
            local skinned=k.spr.sheet
            k.flying, k.velocity = true, 12; tick()
            local out=T.state(p).phase
            M.onPostEntityTakeDamage(nil,path,4,0,EntityRef(k),0,nil)   -- passes through: marked
            k.velocity=3; k.Position=Vector(334,300); tick()
            k.velocity=-1; tick()
            local st=T.state(p)
            local planted, spot, struck = st.phase, st.spot.X, path.taken[1]
            local crater=spawned[1]
            local still = k.Visible==false and crater.Variant==18 and crater.SpriteScale.X==0.45 and shakes==1
            local near, far = enemy(334,335), enemy(334,400)
            for i=1,12 do k.velocity=-1; tick() end
            local pinned = k.velocity==0 and math.abs(k.distance-234)<0.01
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0)
            local back, speed = T.state(p).phase, k.velocity
            local shown = k.Visible==true and crater.removed==true
            M.onPostEntityTakeDamage(nil,path,4,0,EntityRef(k),0,nil)
            local side=enemy(100,200)
            k.flying=false; tick()
            return skinned, out, planted, spot, struck, #near.taken, near.frozen, #far.taken, pinned, back, speed,
                T.state(p).phase, path.taken[2], path.taken[3], side.taken[1], side.Velocity.Y < 0, still, shown''')
        self.assertEqual(got[0], 'gfx/effects/conch_mjolnir_club.png')
        self.assertEqual(tuple(got[1:5]), ('out', 'planted', 334, 12))
        self.assertEqual(got[5], 1)          # hit as it is reached, again only after a second
        self.assertEqual(got[6], 1)          # paralysed for that second
        self.assertEqual(got[7], 0)          # outside the field
        self.assertTrue(got[8])
        self.assertEqual(tuple(got[9:12]), ('back', -20, 'hand'))
        self.assertEqual(sorted([got[12], got[13]]), [4, 12])  # ring 1x and the mark's bolt 3x
        self.assertEqual(got[14], 4)
        self.assertTrue(got[15])
        self.assertTrue(got[16])   # planted: the spinning club hidden over a small crater, one shake
        self.assertTrue(got[17])   # called back: the club shown again, the crater gone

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
            local firstDown = st.phase=='lob' and #st.spots==1 and st.spots[1].spot.X==330
            second.removed=true; tick()
            local craters=0 for _,x in ipairs(spawned) do if x.Variant==18 and not x.removed then craters=craters+1 end end
            local planted = st.phase=='planted' and #st.spots==2 and st.spots[2].spot.X==300 and st.spots[2].spot.Y==350
                and k.Visible==false and not k.flying and not p:CanShoot()
            local e=enemy(220,300) -- on the first hammer's way home
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0)
            local back = st.phase=='back' and #st.returns==2
            local left=0 for _,x in ipairs(spawned) do if x.Variant==18 and not x.removed then left=left+1 end end
            for i=1,20 do tick() end
            local caught = st.phase=='hand' and k.Visible==true and p:CanShoot() and st.returns==nil
            return hiddenAtOnce, held, lobbed, hidden, theirsShown, drawn, firstDown, planted, craters, shakes,
                back, left, e.taken[1], #e.taken, caught''')
        self.assertTrue(got[0])                 # the rocket is hidden from the start
        self.assertTrue(got[1])                 # charging: the hammer stays in hand
        self.assertTrue(got[2])                 # let go: the bone stays in the hand, hidden, no attack; every rocket hidden
        self.assertTrue(got[3])                 # the rocket stays hidden after the engine's update
        self.assertTrue(got[4])                 # a rocket of someone without the hammer is left alone
        self.assertEqual(got[5], 2)             # a hammer drawn on each rocket's arc
        self.assertTrue(got[6])                 # the first lands where its explosion went off
        self.assertTrue(got[7])                 # both planted where their rockets exploded, the bone still in hand
        self.assertEqual(tuple(got[8:10]), (2, 2))   # a crater and a shake for each
        self.assertTrue(got[10])                # a press calls both back
        self.assertEqual(got[11], 0)            # the craters go
        self.assertAlmostEqual(got[12], 4)      # the hammer flying home hits what it passes for the holder's 4...
        self.assertEqual(got[13], 3)            # ...and marks it: struck (2x) at the catch, then the catch's ring
        self.assertTrue(got[14])                # caught: the bone shown again and the attack back

    def test_an_item_that_charges_the_bone_still_throws_a_drawn_hammer_on_a_held_attack(self):
        # User: "공통 규칙이야. 망치는 무조건 휘두르기, 차징은 던지기", "몬폐눈물 아예
        # 망치던지는걸로", "차징하면 무조건 망치가 박히고 거기서 wave가 나오게". With
        # Brimstone, Lung, Cursed Eye, Chocolate Milk or C Section the bone's charge
        # counts from the press and the engine never throws (`cb test mjolnir chargemode`).
        got = self.run_lua('''
            local p=player(1); local k=club(p); tick()
            p.aim=Vector(1,0)
            for i=1,40 do p.charge=i+1; tick() end
            local e=enemy(150,300) -- on the throw's path, outside the field (put there after the spin)
            local st=T.state(p)
            -- charging: the bone in the hand is hidden, its hammer drawn swinging round
            local locked = st.phase=='hand' and not p:CanShoot() and k.Visible==false and st.spinAt~=nil
            p.aim=Vector(0,0); p.charge=0; tick()
            local out = st.phase=='out' and st.drawn==true and k.Visible==false and not k.flying
            renders={}; M.onRoomRender(); local drawnOut=#renders>0
            for i=1,15 do tick() end
            local spot=st.spots and st.spots[1] and st.spots[1].spot
            local planted = st.phase=='planted' and #st.spots==1
            local hits={table.unpack(e.taken)}
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0)
            local back=st.phase=='back'
            for i=1,20 do tick() end
            local caught = st.phase=='hand' and k.Visible==true and p:CanShoot()
            return locked, out, drawnOut, planted, spot and spot.X, spot and spot.Y, hits[1], hits[2], back, caught''')
        self.assertTrue(got[0])                       # held past the bone's own throw time: the attack is locked, the hammer swinging round
        self.assertTrue(got[1])                       # let go: a drawn hammer is out, the bone hidden in the hand
        self.assertTrue(got[2])
        self.assertTrue(got[3])                       # it plants
        self.assertAlmostEqual(got[4], 100 + 3.78 * 28, places=3)   # the plain throw's distance for a 40-update hold
        self.assertEqual(got[5], 300)
        self.assertAlmostEqual(got[6], 4)             # what it passes takes the holder's damage...
        self.assertAlmostEqual(got[7], 12)            # ...and is struck (3x) when it plants
        self.assertTrue(got[8])                       # a press calls it back
        self.assertTrue(got[9])                       # caught: the attack back

    def test_a_press_held_from_the_recall_into_the_hand_charges_from_the_catch(self):
        # User: "날아가는 중에 캔슬하고 다시 던지는키 누르면 차징이 안되고 던진다" (the
        # engine's charge ran on while the hammer was away), then "캔슬시킨 키 꾹누르면
        # 차징안되는것도 좀 부자연스러워서 근본적인 원인을 해결해줘".
        got = self.run_lua('''
            local p=player(1); local k=club(p); tick()
            k.flying, k.velocity = true, 12; tick()               -- the engine threw it
            p.aim=Vector(1,0); tick()                              -- a press calls it back...
            local st=T.state(p)
            local back = st.phase=='back' and st.carried==true
            for i=1,3 do tick() end                                 -- ...held on its way home
            p.charge=40                                             -- the engine's charge ran on
            k.flying=false; tick()                                  -- caught, still held
            local caught = st.phase=='hand' and p:CanShoot()
            tick()
            local fresh = p.charge==0 and st.hold==1 and st.carried==nil
            for i=1,13 do tick() end
            local charging = st.hold==14 and st.spinAt~=nil and p:CanShoot()
            return back, caught, fresh, charging''')
        self.assertEqual(tuple(got), (True, True, True, True))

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
            local tapped = st.flings==nil and st.phase=='hand'
            p.aim=Vector(1,0)
            p.charge=0; tick()
            for i=1,12 do p.charge=p.charge+1; tick() end             -- a hold past the lock
            local locked = p.charge==0 and st.locked~=nil and not p:CanShoot()
            p.aim=Vector(0,0); tick()
            return first, held, tapped, locked''')
        self.assertEqual(tuple(got), (True, True, True, True))

    def test_soy_milks_bone_swings_on_taps_and_throws_drawn_only_from_a_charge(self):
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
            local tapped = st.phase=='hand' and st.flings==nil and p:CanShoot()
            p.aim=Vector(1,0); soy(11)
            local before = st.chargeMode==nil and p.charge<=1 and p:CanShoot()
            soy(2)
            local locked = st.chargeMode==true and st.locked~=nil and not p:CanShoot()
            for i=1,9 do tick() end
            p.aim=Vector(0,0); tick()
            local thrown = st.flings~=nil and #st.flings==1 and st.flings[1].reach
            return tapCharge, tapMode==nil, tapped, before, locked, thrown''')
        self.assertLessEqual(got[0], 1)    # a tap's charge held under the engine's throw
        self.assertTrue(got[1])            # not taken for an item's charge
        self.assertTrue(got[2])            # a swing, nothing thrown
        self.assertTrue(got[3])            # swinging on, held, up to the lock
        self.assertTrue(got[4])            # swung again while held: its throw is drawn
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
            return taken, locked, st.flings~=nil''')
        self.assertEqual(tuple(got), (True, True, True))

    def test_charging_swings_the_hammer_round_as_far_as_a_swing_reaches_with_lightning(self):
        # User: "차징중에는 망치를 빙빙 돌리는거 가능한가? 이거는 번개안되는 내데미지 피해로",
        # then "돌리는것도 번개 터지게 해주고, 실제 공격범위만큼 돌리는걸로해줘".
        got = self.run_lua('''
            local p=player(1); local k=club(p); p.Luck=50; tick()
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
            p.aim=Vector(0,0); tick()
            local shown = k.Visible==true and T.state(p).spinAt==nil
            return before, spins, bolts, #far.taken>0, #out.taken, drawn, hidden, shown''')
        self.assertTrue(got[0])                 # not before the hold is a charge
        self.assertTrue(2 <= got[1] <= 3)       # the holder's damage once a turn as the head passes
        self.assertEqual(got[2], got[1])        # luck 50: every hit rolls lightning (3x)
        self.assertTrue(got[3])                 # as far as a swing reaches...
        self.assertEqual(got[4], 0)             # ...and no farther
        self.assertTrue(got[5])
        self.assertTrue(got[6])                 # the bone in the hand hidden while the hammer swings round
        self.assertTrue(got[7])                 # let go: the bone shown again

    def test_a_spin_ends_when_the_engine_throws_the_bone_and_is_not_drawn_while_planted(self):
        # The plain bone is thrown by the engine on release; the spin left on was
        # drawn beside the holder while the hammer stood planted (user: "멀티샷이나
        # 인큐, 페어 없는데도 여러개로 보이는 현상", "지금이 딱 이상태야").
        got = self.run_lua('''
            local p=player(1); local k=club(p); tick()
            p.aim=Vector(1,0)
            for i=1,20 do tick() end
            local st=T.state(p)
            local spinning = st.spinAt~=nil and k.Visible==false
            k.flying, k.velocity, k.Position = true, 12, Vector(300,300); tick()                  -- held on: the engine throws it
            local thrown = st.phase=='out' and st.spinAt==nil and k.Visible==true
            p.aim=Vector(0,0); tick()
            k.velocity=0; tick()                                     -- it stops and plants
            local planted = st.phase=='planted'
            renders={}; M.onRoomRender()
            local near=0
            for _,r in ipairs(renders) do if math.abs(r.x-100)<70 and math.abs(r.y-300)<70 then near=near+1 end end
            return spinning, thrown, planted, near''')
        self.assertEqual(tuple(got), (True, True, True, 0))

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
                renders={}; floor(); M.onRoomRender(); M.onKnifeRender(nil, k, Vector(0,0))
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
            local fly = st.phase=='out' and straps() or {}            -- trailing behind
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
            local shown = mine.Visible==true and theirs.Visible==true
            return mineN, theirN, offsets[1], offsets[2], offsets[3], shares[1], hidden, hits>0, drawn, shown''')
        self.assertEqual(tuple(got[0:2]), (3, 3))             # three round the holder, three round Incubus
        self.assertEqual(tuple(got[2:5]), (0, 120, 240))      # evenly spaced
        self.assertAlmostEqual(got[5], 0.75)                  # Incubus's at its share
        self.assertTrue(got[6])                               # both clubs hidden while their hammers swing round
        self.assertTrue(got[7])                               # Incubus's hammers hit round Incubus at 0.75 of 1x
        self.assertEqual(got[8], 6)                           # all six drawn
        self.assertTrue(got[9])                               # let go: both clubs back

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
            for i=1,40 do p.charge=i+1; tick() end                 -- a drawn throw (the bone's own charge counts at once)
            p.aim=Vector(0,0); p.charge=0
            theirs.flying=true                                      -- the engine throws the familiar's club too
            tick()
            local st=T.state(p)
            local pets = st.pets and #st.pets or 0
            local takenBack = theirs.flying==false and theirs.Visible==false
            for i=1,20 do tick() end
            local pet=st.pets and st.pets[1]
            local planted = pet and pet.state=='planted'
            local spot = pet and pet.spot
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
            local back = st.pets and st.pets[1] and st.pets[1].state=='back'
            for i=1,40 do tick() end
            local left=0 for _,e in ipairs(spawned) do if e.Variant==18 and not e.removed then left=left+1 end end
            return pets, takenBack, planted, spot.X, spot.Y, craters, bolts, frozen, drawnAtSpot, back, st.pets==nil,
                theirs.Visible, left''')
        self.assertEqual(got[0], 1)                       # one hammer from Incubus along the holder's throw
        self.assertTrue(got[1])                           # the engine's own throw of its club taken back, the club hidden
        self.assertTrue(got[2])                           # it plants
        self.assertAlmostEqual(got[3], 100 + 3.78 * 28, places=3)   # the throw's distance, from where Incubus stands
        self.assertEqual(got[4], 200)
        self.assertEqual(got[5], 2)                       # a crater under each hammer
        self.assertEqual(got[6], 2)                       # its field: lightning at 0.75 of 3x as it is entered and a second later
        self.assertEqual(got[7], 2)                       # paralysed each time
        self.assertEqual(got[8], 1)                       # drawn planted
        self.assertTrue(got[9])                           # called back with the holder's
        self.assertTrue(got[10])                          # home
        self.assertTrue(got[11])                          # the club in Incubus's hand again
        self.assertEqual(got[12], 0)                      # no crater left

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
            local n, widest, nearest, farthest = #st.flings, 0, math.huge, 0
            for _,f in ipairs(st.flings) do
                widest=math.max(widest, math.abs(f.dir:GetAngleDegrees()))
                nearest=math.min(nearest, f.reach); farthest=math.max(farthest, f.reach)
            end
            for i=1,30 do tick() end
            return n, widest, nearest, farthest, st.phase, #st.spots''')
        self.assertEqual(got[0], 14)                      # fourteen hammers, one a tear
        self.assertTrue(5 < got[1] <= 20)                 # scattered up to 20 degrees either side
        full = 3.78 * 28
        self.assertTrue(full * 0.6 - 1e-6 <= got[2] < got[3] <= full + 1e-6)   # short of the throw's distance at random
        self.assertEqual(got[4], 'planted')
        self.assertEqual(got[5], 14)                      # every one plants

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
            local afterLead=#st.spots
            tick()
            local far=0
            for _,planted in ipairs(st.spots) do far=math.max(far, planted.spot:Distance(Vector(420,300))) end
            local damage=exploded[1] and exploded[1].damage
            return queued, drawn, afterLead, #st.spots, #exploded, damage, far, st.phase''')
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
            local spot=st.spots and st.spots[1] and st.spots[1].spot
            return kept, st.phase, spot and spot.X - 100''')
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

    def test_above_thirty_tears_a_press_spins_and_throws_each_turn_gone_three_seconds_after_landing(self):
        # User: "연사가 10을 넘어가면, 누르자마자 망치돌리고 망치를 자동으로 던지는데 해당
        # 망치는 기존 차징발사랑 동일하게 던지고 3초후에 사라지게해줘", then "연사 10으로한거
        # 30으로 올려주고 한바퀴 돌때마다 던지도록해주라". (The double counts a render
        # frame an update: a turn is 24 here, 12 updates in the game.)
        got = self.run_lua('''
            local p=player(1); local k=club(p); p.MaxFireDelay=0.2; tick()   -- 25 tears: not yet
            p.aim=Vector(1,0); for i=1,30 do tick() end
            local st=T.state(p)
            local below = st.pets==nil and st.autoOn==nil
            p.aim=Vector(0,0); tick()
            p.MaxFireDelay=-0.25; for i=1,40 do tick() end              -- 40 tears
            local inPath=enemy(100+120, 300)
            p.aim=Vector(1,0); tick()
            local spinning = st.spinAt~=nil and not p:CanShoot() and st.pets==nil   -- the head starts behind
            for i=1,11 do tick() end
            local beforeHalf = st.pets==nil                          -- 165 degrees round
            tick()
            local first = st.pets and #st.pets or 0                  -- half a turn: the head at the aim
            for i=1,23 do tick() end
            local second = #st.pets
            tick()
            local third = #st.pets                                   -- a turn later
            p.aim=Vector(0,0); tick()
            local released = p:CanShoot() and st.spinAt==nil
            local pet=st.pets[1]
            for i=1,60 do if pet.state=='planted' then break end tick() end
            local planted = pet.state=='planted' and math.abs(pet.spot.X-(100+3.78*63))<1e-3
            local hits=#inPath.taken                              -- passed, then struck as it lands
            for i=1,5 do tick() end
            local craters=0 for _,e in ipairs(spawned) do if e.Variant==18 and not e.removed then craters=craters+1 end end
            local plantedNow=0 for _,q in ipairs(st.pets) do if q.state=='planted' then plantedNow=plantedNow+1 end end
            craters = craters==plantedNow and craters or -craters
            local function has(x) for _,q in ipairs(st.pets or {}) do if q==x then return true end end return false end
            for i=1,200 do if (pet.tick or 0) >= 85 then break end tick() end
            local stillOne = has(pet)                                -- planted 85 updates
            for i=1,10 do tick() end
            local gone = not has(pet)
            for i=1,200 do if st.pets==nil then break end tick() end  -- and the last
            local left=0 for _,e in ipairs(spawned) do if e.Variant==18 and not e.removed then left=left+1 end end
            return first, spinning and beforeHalf, second, third, released, planted, hits, craters, gone, left, stillOne, below''')
        self.assertTrue(got[11])             # at 25 tears a hold charges as ever
        self.assertEqual(got[0], 1)          # one as the head comes round to the aim
        self.assertTrue(got[1])              # spinning from the press, the bone locked
        self.assertEqual(got[2], 1)          # nothing more within the turn
        self.assertEqual(got[3], 2)          # the next a turn later
        self.assertTrue(got[4])              # let go: the attack back, the spin over
        self.assertTrue(got[5])              # planted the farthest throw away
        self.assertGreaterEqual(got[6], 2)   # hit on the way, and lightning on landing
        self.assertGreaterEqual(got[7], 1)   # a crater under each planted
        self.assertTrue(got[10])             # still there just short of 3 s planted
        self.assertTrue(got[8])              # gone 3 s after landing
        self.assertEqual(got[9], 0)          # no crater left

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
        # User: "Flat Stone은 퉁퉁 튕기잖아. 튕길때마다 번개치고 마지막에 멈추는거".
        got = self.run_lua('''
            CollectibleType={COLLECTIBLE_FLAT_STONE=540}
            local p=player(1); local k=club(p)
            local has=p.HasCollectible
            function p:HasCollectible(id) return id==540 or has(self,id) end
            tick()
            p.aim=Vector(1,0)
            for i=1,40 do tick() end
            local locked = not p:CanShoot()
            local e=enemy(164,330)                                  -- beside the first touchdown, off the path
            p.aim=Vector(0,0); tick()
            local st=T.state(p)
            local hops = st.flings and #st.flings[1].hops
            local high, n = 0, 0
            while st.phase=='out' and n<40 do
                tick(); n=n+1
                local f=st.flings and st.flings[1]
                if f then high=math.max(high, f.height or 0) end
            end
            local bolts=0 for _,n in ipairs(e.taken) do if n==12 then bolts=bolts+1 end end
            return locked, hops, high, st.phase, st.spots[1].spot.X, e.taken[1], bolts, n''')
        self.assertTrue(got[0])                     # every throw drawn: the attack locked at the throw's hold
        self.assertEqual(got[1], 2)                 # 106 px: two hops
        self.assertGreater(got[2], 10)              # up off the floor between touchdowns
        self.assertEqual(got[3], 'planted')         # the last touchdown plants it
        self.assertAlmostEqual(got[4], 100 + 3.78 * 28, places=3)
        self.assertEqual(got[5], 12)                # struck first by the first touchdown's lightning (3x)...
        self.assertGreaterEqual(got[6], 1)          # ...and by the field's once it plants, if it reaches
        self.assertEqual(got[7], 12)                # 7 + 5 updates in the air

    def test_the_plain_bone_and_a_tap_are_left_to_the_engine(self):
        got = self.run_lua('''
            local p=player(1); local k=club(p); tick()
            local bone={GetWeaponType=function() return WeaponType.WEAPON_BONE end, GetCharge=function() return 0 end}
            -- the plain bone: its press swings, then its charge sits at 1 for 11 updates
            p.aim=Vector(1,0); p.charge=0; tick(); M.onWeaponFired(nil,Vector(1,0),nil,p,bone)
            for i=2,30 do p.charge=(i<13) and 1 or (i-11); tick() end
            local plain = p:CanShoot() and T.state(p).chargeMode==nil
            p.aim=Vector(0,0); p.charge=0; tick()
            local plainLeft = T.state(p).phase=='hand' and T.state(p).drawn==nil
            -- an item's charge, let go early: a swing, nothing locked or thrown
            p.aim=Vector(1,0)
            for i=1,6 do p.charge=i+1; tick() end
            local tapping = p:CanShoot() and T.state(p).chargeMode==true
            p.aim=Vector(0,0); p.charge=0; tick()
            local tapLeft = T.state(p).phase=='hand' and T.state(p).drawn==nil and p:CanShoot()
            -- held through a door: the hold goes on, locked (user: "방넘어갈때 차징
            -- 초기화됨"); let go it throws; a room change with the hammer out gives
            -- the attack back
            p.aim=Vector(1,0)
            for i=1,20 do p.charge=i+1; tick() end
            local heldLocked = not p:CanShoot()
            M.onNewRoom()
            local st=T.state(p)
            local kept = not p:CanShoot() and st.hold==20 and st.chargeMode==true
            p.charge=0; tick()
            kept = kept and st.hold==21 and not p:CanShoot()
            p.aim=Vector(0,0); tick()
            kept = kept and st.flings~=nil and st.phase=='out'
            M.onNewRoom()
            local backAfterRoom = kept and p:CanShoot() and st.phase=='hand'
            -- with Epic Fetus the charge is its rocket's: nothing is locked
            p.charge=0; tick()
            CollectibleType={COLLECTIBLE_EPIC_FETUS=168}
            p.epic=true; p.aim=Vector(1,0)
            for i=1,30 do p.charge=i+1; tick() end
            local epicOpen = p:CanShoot()
            return plain, plainLeft, tapping, tapLeft, heldLocked, backAfterRoom, epicOpen''')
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
            -- 100 world units are 65 px; the screen scaled about the field's spot
            local w2s=Isaac.WorldToScreen
            Isaac.WorldToScreen=function(v) return Vector(334+(v.X-334)*0.65, 300+(v.Y-300)*0.65) end
            local p=player(1); local k=club(p)
            tick()
            renders={}; floor(); local idle=#renders
            k.flying, k.velocity = true, 12; tick()
            k.velocity=3; k.Position=Vector(334,300); tick()
            k.velocity=-1; tick()
            local function reach()
                local far, rim = 0, 0
                for _,r in ipairs(renders) do
                    local d=math.sqrt((r.x-334)^2+(r.y-300)^2)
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
            k.flying, k.velocity = true, 12; tick()
            M.onPostEntityTakeDamage(nil,path,4,0,EntityRef(k),0,nil)
            M.onRoomRender()                 -- it pops in from nothing...
            frame=frame+20
            renders={}; M.onRoomRender()     -- ...and is full size after
            local over, top, bottom = 0, 999, -999
            for _,r in ipairs(renders) do
                if math.abs(r.x-220)<=5 and r.y<290 then over=over+1; top=math.min(top,r.y); bottom=math.max(bottom,r.y) end
            end
            k.velocity=3; k.Position=Vector(334,300); tick()
            k.velocity=-1; tick()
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
            k.flying, k.velocity = true, 12; tick()
            k.velocity=3; k.Position=Vector(334,300); tick()
            sounds={}
            k.velocity=-1; tick()
            local landed={}
            for _,s in ipairs(sounds) do landed[#landed+1]=s.id end
            sounds={}
            for i=1,12 do k.velocity=-1; tick() end
            local empty=#sounds
            enemy(334,320)
            for i=1,12 do k.velocity=-1; tick() end
            local bolts = 0
            for _,s in ipairs(sounds) do
                if s.id==#"Conch Dragon Bolt" then bolts=bolts+1 end
            end
            return landed[1], landed[2], #landed, empty, bolts''')
        self.assertEqual(tuple(got[0:3]), (52, 136, 2))   # a ground pound under a lightning burst
        self.assertEqual(got[3], 0)          # nothing to burn, nothing heard
        self.assertEqual(got[4], 1)          # the field's lightning, once a second (user: "장판에 있으면 1초마다 번개로")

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
            k.flying, k.velocity = true, 12; tick()
            k.velocity=3; k.Position=Vector(334,300); tick()
            local before=#rings
            k.velocity=-1; tick()
            local landed, at = #rings, frame
            for i=1,29 do k.velocity=-1; tick() end
            local early=#rings
            k.velocity=-1; tick()
            local second=#rings
            for i=1,60 do k.velocity=-1; tick() end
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
        self.assertEqual(tuple(got[7:9]), (334, 300))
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

    def test_the_brimstone_ball_and_the_holders_tears_are_electric_orbs(self):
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
            for _,t in ipairs({tear,blood,tooth,fetus}) do M.onTearUpdate(nil,t) end
            local sheets = tear.sprite.sheet=='gfx/effects/conch_mjolnir_orb_tears.png'
                and blood.sprite.sheet=='gfx/effects/conch_mjolnir_orb_tears.png' and tear.Color.colorize==nil
            local toothTint = tooth.sprite.sheet=='gfx/bulletatlas.png' and tooth.Color.colorize~=nil
            local fetusPlain = fetus.Color.colorize==nil and fetus.sprite.sheet=='gfx/bulletatlas.png'
            tear.sprite.sheet='gfx/bulletatlas.png'; tear.FrameCount=5; M.onTearUpdate(nil,tear)   -- the engine reloads it
            local redressed = tear.sprite.sheet=='gfx/effects/conch_mjolnir_orb_tears.png'
            frame=7; renders={}; M.onRoomRender(); local arcs=#renders
            p.copies=0; tear.FrameCount=30; M.onTearUpdate(nil,tear)
            local back=tear.Color[1]=='orig' and tear.sprite.sheet=='gfx/bulletatlas.png' and tear.data.cbMjolnirOrb==false
            M.onModUnload()
            return ballDressed, other.sprite.loads==0 and other.Color.colorize==nil, trail.Color.colorize~=nil,
                farTrail.Color.colorize==nil, sheets, toothTint, fetusPlain, redressed, arcs, back,
                ball.Color==orig and ball.sprite.file=='gfx/1000.113_brimstone ball.anm2', flash, after, plain''')
        self.assertTrue(got[0])               # the holder's ball: the vanilla art in white (user: "색깔만 바꾸는것도")
        self.assertTrue(got[1])               # another player's ball keeps its own
        self.assertTrue(got[2])               # the ball's blood trail turns 진 blue...
        self.assertTrue(got[3])               # ...but not a trail elsewhere
        self.assertTrue(got[4])               # plain and blood tears take the orb sheet
        self.assertTrue(got[5])               # a tear without one (a tooth) is tinted instead
        self.assertTrue(got[6])               # C Section's fetuses keep their look
        self.assertTrue(got[7])               # the sheet goes back on when the engine reloads the sprite
        self.assertGreaterEqual(got[8], 4 * 2 * 3 * 3)   # ball and 3 tears: 3 arcs of 3 strokes, glow and core, and more
        self.assertTrue(got[9])               # without the hammer the tear's own look comes back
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
            tick(); k.flying, k.velocity = true, 12; tick()
            p.aim=Vector(0,1); tick()
            local phase, speed = T.state(p).phase, k.velocity
            k.velocity=-20; tick()
            return phase, speed, T.state(p).phase''')
        self.assertEqual(tuple(got), ('back', -20, 'back'))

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
                       'cache = "firedelay weapon"', 'stackable = true'):
            self.assertIn(needle, row)
        self.assertLess(text.index('\n    MJOLNIR = {'), text.index('\n    RAT = {'))

    def test_eid_text_follows_the_users_wording(self):
        phrases = {'en': '#{{Warning}} Requires REPENTOGON!', 'kr': '#{{Warning}} REPENTOGON이 필요합니다!',
                   'urimal': '#{{Warning}} 덧붙임 도우미(REPENTOGON)가 있어야 합니다!'}
        for lang, phrase in phrases.items():
            text = (ROOT / f'scripts/locale/{lang}.lua').read_text(encoding='utf-8')
            block = re.search(r'\n        MJOLNIR = \{(.*?)\n        \},', text, re.S)[1]
            lines = re.findall(r'"([^"]*)"', block.split('eid = {', 1)[1].split('synergies = {', 1)[0])
            self.assertEqual(lines[-1], phrase, lang)
            # The ring's radius and the field's factor stay out (user decision).
            self.assertNotIn('150', block, lang)
            self.assertNotIn('0.3', block, lang)
        kr = (ROOT / 'scripts/locale/kr.lua').read_text(encoding='utf-8')
        # Cut to one row a line (user: "기본 EID 설명 좀 많이 줄여주고 비교해줄수있나").
        # The bone club's engine fire rate x0.5 is stated (user: "EID에 연사 ×0.5 적고").
        # Lightning 3x (user: "번개 데미지는 일괄적으로 3배로 올려"); the field's
        # lightning and paralysis every second ("장판에 있으면 1초마다 번개로 해주라. 마비는 추가된거고").
        # Rechecked against the code, still a row a line (user: "코드기반으로 적고 시너지는 한줄로
        # 설명이 끝나면 한줄로적어서 간략하게하고 본설명은 최대한 간략하게"): the swing's knockback,
        # the copies' +25%. Dr. Fetus has no line: its bomb is taken away, an override.
        # Above 30 tears the auto-throw each turn, planted 3 s (user: "연사가 10을 넘어가면, 누르자마자
        # 망치돌리고 망치를 자동으로 던지는데 해당 망치는 기존 차징발사랑 동일하게 던지고 3초후에 사라지게해줘",
        # then "연사 10으로한거 30으로 올려주고 한바퀴 돌때마다 던지도록해주라").
        for line in ('"망치로 휘둘러 내 데미지 피해 + 밀침"', '"#{{Tears}} 연사 ×0.5"', '"#번개는 내 데미지의 3배"',
                     '"#던진 망치에 맞으면 박힐/돌아올 때 번개"', '"#박힌 망치: 주변에 1초마다 번개 + 마비"', '"#휘두르거나 돌리면 20%(럭당 4%) 번개"',
                     '"#중첩 시 개당 망치 크기·피해 +25%"', '"#연사 30 초과: 한 바퀴마다 자동 투척 (3초)"',
                     'flat_stone = "던진 망치가 튈 때마다 번개, 끝에 박힘"'):
            self.assertIn(line, kr)
        self.assertIn('name = "묠니르"', kr)


if __name__ == '__main__':
    unittest.main()
