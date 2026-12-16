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
WeaponType={WEAPON_TEARS=1,WEAPON_BRIMSTONE=2,WEAPON_LASER=3,WEAPON_KNIFE=4,WEAPON_BOMBS=5,WEAPON_ROCKETS=6,
    WEAPON_MONSTROS_LUNGS=7,WEAPON_LUDOVICO_TECHNIQUE=8,WEAPON_TECH_X=9,WEAPON_BONE=10,WEAPON_NOTCHED_AXE=11,
    WEAPON_URN_OF_SOULS=12,WEAPON_SPIRIT_SWORD=13,WEAPON_FETUS=14,WEAPON_UMBILICAL_WHIP=15}
EntityType={ENTITY_PLAYER=1,ENTITY_KNIFE=8,ENTITY_EFFECT=1000}
EffectVariant={BOMB_CRATER=18,LASER_IMPACT=50,HAEMO_TRAIL=111,BRIMSTONE_BALL=113}
TearVariant={BLOOD=1,FETUS=50}
spawned={}
shakes=0
EntityPartition={ENEMY=8}
EntityFlag={FLAG_FRIENDLY=1<<29}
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
    function s:Load() end
    function s:SetFrame() end
    function s:ReplaceSpritesheet() end
    function s:LoadGraphics() end
    function s:Render(pos) renders[#renders+1]={x=pos.X,y=pos.Y,alpha=self.Color and self.Color[4]} end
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
    Spawn=function(kind,variant,sub,pos) local e={Type=kind,Variant=variant,Position=pos,SpriteScale=Vector(1,1)}
        function e:Exists() return not self.removed end
        function e:Remove() self.removed=true end
        spawned[#spawned+1]=e; return e end}
function Game() return {GetFrameCount=function() return frame end, GetNumPlayers=function() return #players end,
    ShakeScreen=function() shakes=shakes+1 end,
    GetRoom=function() return {GetClampedPosition=function(_,pos) return pos end} end} end
function player(copies)
    local p=entity({Type=1,Variant=0,SubType=0,Position=Vector(100,300),Velocity=Vector(0,0),Damage=4,Luck=0,
        TearRange=260,MaxFireDelay=10,copies=copies or 1,dead=false,aim=Vector(0,0),enabled={},rolls={}})
    function p:ToPlayer() return self end
    function p:ToNPC() return nil end
    function p:IsDead() return self.dead end
    function p:GetCollectibleNum(id) return id==700 and self.copies or id==701 and (self.waves or 0) or 0 end
    function p:GetWeapon(slot) local me=self return {GetCharge=function() return me.charge or 0 end,
        GetModifiers=function() return me.modifiers or 0 end} end
    function p:HasCollectible(id) return (id==118 and self.brimstone) or (id==168 and self.epic) or false end
    function p:EnableWeaponType(w,on) self.enabled[w]=on end
    function p:GetShootingInput() return self.aim end
    function p:SetCanShoot(v) self.canShoot=v end
    function p:CanShoot() return self.canShoot~=false end
    function p:GetCollectibleRNG() local me=self return {RandomFloat=function() return table.remove(me.rolls,1) or 0.99 end} end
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
    local k=entity({Type=8,Variant=1,SubType=0,Parent=owner,Position=owner.Position,Scale=1,SpriteScale=Vector(1,1),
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

    def test_field_radius_is_range_times_fifteen_hundredths_of_a_tile(self):
        self.assertAlmostEqual(self.run_lua('return T.fieldRadius(260)'), 39)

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
            local pulses=#rings-landing
            p.aim=Vector(1,0); tick(); p.aim=Vector(0,0)
            local shown = k.Visible==true and up.Visible==true and down.Visible==true
            local left=0 for _,e in ipairs(spawned) do if e.Variant==18 and not e.removed then left=left+1 end end
            ConchBlessing.wave=nil
            return mainFound, spots, hidden, craters, landing, pulses, nearUp.frozen, nearDown.frozen, nearMain.frozen,
                #nearUp.taken, #nearDown.taken, #nearMain.taken, moved, shown, left, both.frozen, #both.taken''')
        self.assertTrue(got[0])                       # the first club is the hammer the state follows
        self.assertEqual(tuple(got[1:3]), (3, True))  # three hammers planted, the spinning clubs hidden
        self.assertEqual(got[3], 3)                   # a crater under each
        self.assertEqual(tuple(got[4:6]), (3, 3))     # a ring from each as they land and each second
        self.assertEqual(tuple(got[6:9]), (30, 30, 30))   # each field holds its own enemy
        self.assertEqual(tuple(got[9:12]), (5, 5, 5))     # and burns it 5 times a second
        self.assertTrue(got[12])                      # a spot follows its club as it settles
        self.assertTrue(got[13])                      # called back: all shown again
        self.assertEqual(got[14], 0)                  # and the craters gone
        self.assertEqual(tuple(got[15:17]), (60, 10))  # in two fields: held and burnt by both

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
        self.assertEqual(tuple(got), (0, 8, 0, 'mjolnir_bolt'))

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
            local near, far = enemy(334,335), enemy(334,360)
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
        self.assertEqual(tuple(got[1:5]), ('out', 'planted', 334, 8))
        self.assertEqual(got[5], 2)          # 12 updates: a burn every 6
        self.assertEqual(got[6], 12)         # frozen every update
        self.assertEqual(got[7], 0)          # outside the field
        self.assertTrue(got[8])
        self.assertEqual(tuple(got[9:12]), ('back', -20, 'hand'))
        self.assertEqual(sorted([got[12], got[13]]), [4, 8])   # ring 1x and the mark's bolt 2x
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
            local e=enemy(150,300) -- on the throw's path, outside the field
            p.aim=Vector(1,0)
            for i=1,40 do p.charge=i+1; tick() end
            local st=T.state(p)
            local locked = st.phase=='hand' and not p:CanShoot() and k.Visible~=false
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
        self.assertTrue(got[0])                       # held past the bone's own throw time: the attack is locked, the hammer in hand
        self.assertTrue(got[1])                       # let go: a drawn hammer is out, the bone hidden in the hand
        self.assertTrue(got[2])
        self.assertTrue(got[3])                       # it plants
        self.assertAlmostEqual(got[4], 100 + 3.78 * 28, places=3)   # the plain throw's distance for a 40-update hold
        self.assertEqual(got[5], 300)
        self.assertAlmostEqual(got[6], 4)             # what it passes takes the holder's damage...
        self.assertAlmostEqual(got[7], 8)             # ...and is struck when it plants
        self.assertTrue(got[8])                       # a press calls it back
        self.assertTrue(got[9])                       # caught: the attack back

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
            -- held and the room changes: the attack comes back
            p.aim=Vector(1,0)
            for i=1,20 do p.charge=i+1; tick() end
            local heldLocked = not p:CanShoot()
            M.onNewRoom()
            local backAfterRoom = p:CanShoot()
            -- with Epic Fetus the charge is its rocket's: nothing is locked
            p.aim=Vector(0,0); p.charge=0; tick()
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
            return floor~=nil, idle, first, far, rim, #renders''')
        self.assertTrue(got[0])          # drawn in the floor pass, under the enemies
        self.assertEqual(got[1], 0)      # nothing while the hammer is in hand
        self.assertLess(got[2], 13)      # it lands small (a quarter) and spreads
        self.assertLessEqual(got[3], 40.6)   # range 260 x 0.15 = 39, the rim crackling 1.5 either way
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
        self.assertEqual(got[5], 8)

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
            local zaps, quiet, spread = 0, true, true
            for _,s in ipairs(sounds) do
                if s.id==134 then zaps=zaps+1 end
                if s.volume>0.6 then quiet=false end
                if s.pitch<0.92 or s.pitch>1.08 then spread=false end
            end
            return landed[1], landed[2], #landed, empty, zaps, quiet, spread''')
        self.assertEqual(tuple(got[0:3]), (52, 136, 2))   # a ground pound under a lightning burst
        self.assertEqual(got[3], 0)          # nothing to burn, nothing heard
        self.assertEqual(got[4], 2)          # a crackle with each burn (every 6 updates)
        self.assertTrue(got[5])              # under Jacob's Ladder's 0.6
        self.assertTrue(got[6])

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
        for line in ('"공격이 망치로 변하며 내 데미지 피해"', '"#{{Tears}} 연사 ×0.5"', '"#번개는 내 데미지의 2배"',
                     '"#던진 망치에 맞으면 박힐/돌아올 때 번개"'):
            self.assertIn(line, kr)
        self.assertIn('name = "묠니르"', kr)


if __name__ == '__main__':
    unittest.main()
