"""파동 (Wave) through its shipped Lua: the user's design (2026-12-12) is
Larynx's positive answer, the "sonic" mode of the wave preview. Every tear a
living holder fires becomes a 70-degree wave sweeping out to their range at
nine units an update times their shot speed, striking each target it reaches
once for the tear's damage x (1 - (distance / reach)^2), full at the source and
nothing at the end; the holder has damage x0.4, tears x2 and range x2
(2026-12-13). The tear rides along unseen and strikes
through ForceCollide. These are Lua regressions with doubles, not proof of
engine behaviour (`cb test wave`).
"""
from pathlib import Path
import math
import unittest

from lupa.lua53 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]


def source(name):
    return (ROOT / (name.replace('.', '/') + '.lua')).read_text(encoding='utf-8')


SETUP = r'''
package=nil
local cache={}
function ConchBlessingRequire(name)
    if not cache[name] then cache[name]=load(loadsource(name),name)() end
    return cache[name]
end
ModCallbacks={MC_POST_FIRE_TEAR=61,MC_POST_RENDER=2}
CallbackPriority={LATE=100}
CacheFlag={CACHE_DAMAGE=1,CACHE_FIREDELAY=2,CACHE_RANGE=8,CACHE_WEAPON=1<<20}
TearFlags={TEAR_PIERCING=2,TEAR_HOMING=4,TEAR_STICKY=8,TEAR_BOOGER=16,TEAR_SPORE=32,TEAR_BOUNCE=64,
    TEAR_ORBIT=128,TEAR_ORBIT_ADVANCED=256,TEAR_TRACTOR_BEAM=512,TEAR_CONTINUUM=1024,TEAR_BOOMERANG=2048,
    TEAR_SHIELDED=4096,TEAR_LASER=8192}
DamageFlag={DAMAGE_LASER=1}
GridCollisionClass={COLLISION_NONE=0,COLLISION_WALL=4,COLLISION_WALL_EXCEPT_PLAYER=5}
GridEntityType={GRID_ROCK=2,GRID_POOP=14,GRID_WALL=15,GRID_DOOR=16}
WeaponType={WEAPON_TEARS=1,WEAPON_BRIMSTONE=2,WEAPON_LASER=3,WEAPON_KNIFE=4,WEAPON_BOMBS=5,WEAPON_ROCKETS=6,
    WEAPON_MONSTROS_LUNGS=7,WEAPON_LUDOVICO_TECHNIQUE=8,WEAPON_TECH_X=9,WEAPON_BONE=10,WEAPON_SPIRIT_SWORD=13,
    WEAPON_FETUS=14,WEAPON_UMBILICAL_WHIP=15}
EntityCollisionClass={ENTCOLL_NONE=0,ENTCOLL_PLAYERONLY=1,ENTCOLL_PLAYEROBJECTS=2,ENTCOLL_ENEMIES=3,ENTCOLL_ALL=4}
EntityGridCollisionClass={GRIDCOLL_NONE=0}
EntityType={ENTITY_TEAR=2,ENTITY_FAMILIAR=3,ENTITY_LASER=7,ENTITY_PROJECTILE=9,ENTITY_FIREPLACE=33,ENTITY_SHOPKEEPER=17,ENTITY_POOP=245,ENTITY_MOVABLE_TNT=292}
CollectibleType={COLLECTIBLE_LUDOVICO_TECHNIQUE=329,COLLECTIBLE_BRIMSTONE=118,COLLECTIBLE_TECHNOLOGY=68,
    COLLECTIBLE_TECH_X=395,COLLECTIBLE_MONSTROS_LUNG=229}
LaserVariant={THICK_RED=1,THIN_RED=2,BRIM_TECH=9}
LaserSubType={LASER_SUBTYPE_RING_PROJECTILE=2}
EntityFlag={FLAG_FRIENDLY=1}
registered={}
WAVE=77
ConchBlessing={}
function ConchBlessing:AddPriorityCallback(id,priority,fn) registered[#registered+1]={id=id,priority=priority,fn=fn} end
function ConchBlessing:AddCallback(id,fn) registered[#registered+1]={id=id,fn=fn} end
function ConchBlessing.printError(msg) errors[#errors+1]=msg end
errors={}
function EntityPtr(e) return {Ref=e} end
function EntityRef(e) return {Entity=e} end
Vector=setmetatable({Zero={X=0,Y=0}},{__call=function(_,x,y) return {X=x,Y=y} end})
function GetPtrHash(e) return e.hash end
local nextHash=0
function hashed(t) nextHash=nextHash+1; t.hash=nextHash; return t end
entities={}
-- a 20 x 12 grid, cell 0 centred on (20, 20): walls round the edge, and
-- `walls[index]` for more
room={walls={},grids={},gridHits={}}
-- `grids[index]` holds a grid entity's type; DamageGrid answers true for poop
-- only, like the engine, and records every call
function room:GetGridEntity(i)
    local kind=self.grids[i]
    if not kind then return nil end
    return {GetType=function() return kind end}
end
function room:DamageGrid(i,amount)
    self.gridHits[#self.gridHits+1]={index=i,amount=amount}
    return self.grids[i]==GridEntityType.GRID_POOP
end
function cellAt(x,y) return (y//40)*20+(x//40) end
function room:GetClampedPosition(p) return p end
function room:GetTopLeftPos() return Vector(40,40) end
function room:GetBottomRightPos() return Vector(760,440) end
function room:GetGridPosition(i) return Vector(20+(i%20)*40,20+(i//20)*40) end
function room:GetGridWidth() return 20 end
function room:GetGridHeight() return 12 end
function room:GetGridCollision(i)
    local col,row=i%20,i//20
    if col==0 or row==0 or col==19 or row==11 or self.walls[i] then return GridCollisionClass.COLLISION_WALL end
    return GridCollisionClass.COLLISION_NONE
end
function wallColumn(col) for row=0,11 do room.walls[row*20+col]=true end end
frame=0
players={}
function Game() return {GetRoom=function() return room end,GetNumPlayers=function() return #players end,
    GetFrameCount=function() return frame end} end
alltears={}
Isaac={GetItemIdByName=function(name) return name=='Wave' and WAVE or -1 end,
    GetPlayer=function(i) return players[i+1] end,
    GetRoomEntities=function() return entities end,
    FindByType=function(t)
        if t==EntityType.ENTITY_TEAR then return alltears end
        if t==EntityType.ENTITY_FAMILIAR then return familiars end
        if t==EntityType.ENTITY_PROJECTILE then return projectiles end
        if t==EntityType.ENTITY_LASER then return lasers end
        return {} end}
familiars={}
projectiles={}
lasers={}
function projectile(x,y)
    local e=hashed({Position=Vector(x,y),Size=8,dead=false})
    function e:Exists() return not self.dead end
    function e:IsDead() return self.dead end
    function e:Die() self.dead=true end
    projectiles[#projectiles+1]=e
    return e
end
function player(copies, range, shotSpeed)
    local p=hashed({copies=copies or 1,TearRange=range or 260,ShotSpeed=shotSpeed or 1,dead=false,ghost=false,
        enabled={},Position=Vector(100,280),MaxFireDelay=10,Type=1,Damage=3.5})
    function p:GetCollectibleNum(id) return id==WAVE and self.copies or 0 end
    function p:IsDead() return self.dead end
    function p:Exists() return not self.dead end
    function p:IsCoopGhost() return self.ghost end
    function p:ToPlayer() return self end
    function p:GetData() self.data=self.data or {}; return self.data end
    function p:EnableWeaponType(w,on) self.enabled[w]=on end
    function p:HasWeaponType(w) return self.has and self.has[w] or false end
    function p:GetShootingInput() return Vector(1,0) end
    function p:FireTear(pos,vel) return tear(self,pos.X,pos.Y,vel.X,vel.Y,self.Damage) end
    function p:AddCacheFlags() end
    function p:EvaluateItems() self.evaluated=(self.evaluated or 0)+1 end
    players[#players+1]=p
    return p
end
function tear(owner,x,y,vx,vy,damage)
    local t=hashed({SpawnerEntity=owner,Position=Vector(x,y),Velocity=Vector(vx,vy),CollisionDamage=damage or 3.5,
        TearFlags=0,Visible=true,EntityCollisionClass=4,GridCollisionClass=5,data={},gone=false,collided={},
        Type=EntityType.ENTITY_TEAR,Height=-23,FallingSpeed=0.3,FallingAcceleration=0})
    alltears[#alltears+1]=t
    function t:Exists() return not self.gone end
    function t:IsDead() return false end
    function t:ToPlayer() return nil end
    function t:ToTear() return self end
    function t:GetData() return self.data end
    function t:HasTearFlags(f) return self.TearFlags&f==f end
    function t:AddTearFlags(f) self.TearFlags=self.TearFlags|f end
    function t:ClearTearFlags(f) self.TearFlags=self.TearFlags&~f end
    function t:Remove() self.gone=true end
    function t:ForceCollide(target,force)
        self.collided[#self.collided+1]={target=target,damage=self.CollisionDamage,force=force,
            piercing=self:HasTearFlags(TearFlags.TEAR_PIERCING),x=self.Position.X,y=self.Position.Y,
            sticking=self.TearFlags&(8|16|32)}
        target.struck[#target.struck+1]=self.CollisionDamage
        return false
    end
    return t
end
function target(x,y,opts)
    opts=opts or {}
    local e=hashed({Position=Vector(x,y),Size=opts.size or 10,Type=opts.type or 10,
        EntityCollisionClass=opts.class or 4,friendly=opts.friendly,vulnerable=opts.vulnerable~=false,struck={},
        taken={}})
    function e:ToNPC() return self end
    function e:ToPlayer() return nil end
    function e:IsDead() return false end
    function e:Exists() return true end
    function e:HasEntityFlags() return self.friendly==true end
    function e:IsVulnerableEnemy() return self.vulnerable end
    function e:TakeDamage(amount) self.taken[#self.taken+1]=amount end
    entities[#entities+1]=e
    return e
end
M=ConchBlessingRequire('scripts.items.collectibles.wave')
T=M._test
function update(n) for _=1,n or 1 do frame=frame+1; M.onUpdate() end end
'''


class WaveTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.globals().loadsource = source
        self.lua.execute(SETUP)

    def run_lua(self, code):
        return self.lua.execute(code)

    def test_falloff_is_full_at_the_source_and_nothing_at_the_end(self):
        self.assertAlmostEqual(self.run_lua('return T.falloff(0,260)'), 1.0)
        self.assertAlmostEqual(self.run_lua('return T.falloff(260,260)'), 0.0)
        self.assertAlmostEqual(self.run_lua('return T.falloff(400,260)'), 0.0)
        for d in (30, 90, 130, 200):
            x = d / 260
            self.assertAlmostEqual(self.run_lua(f'return T.falloff({d},260)'), 1 - x * x, places=9)
        values = self.run_lua('local t={} for d=0,260,10 do t[#t+1]=T.falloff(d,260) end return table.unpack(t)')
        self.assertTrue(all(a > b for a, b in zip(values, values[1:])))

    def test_the_fan_widens_with_damage_toward_seventy_degrees(self):
        got = self.run_lua('''
            local out={}
            for _,d in ipairs({0,3.5,10,20,50,1000}) do out[#out+1]=T.angleOf({Damage=d}) end
            return table.unpack(out)''')
        want = [20 + 50 * d / (d + 4) for d in (0, 3.5, 10, 20, 50, 1000)]
        for g, w in zip(got, want):
            self.assertAlmostEqual(g, w, places=9)
        self.assertTrue(all(a < b for a, b in zip(got, got[1:])))
        self.assertLess(got[-1], 70)

    def test_a_weak_holder_fires_a_narrow_fan(self):
        got = self.run_lua('''
            local p=player(1)
            p.Damage=1.4 -- Isaac's 3.5 with the item's x0.4: a 33-degree fan
            local function at(deg)
                local a=math.rad(deg)
                return target(100+math.cos(a)*100,280+math.sin(a)*100,{size=0})
            end
            local list={at(0),at(14),at(24)}
            M.onFireTear(nil,tear(p,100,280,10,0))
            update(40)
            return #list[1].struck, #list[2].struck, #list[3].struck''')
        self.assertEqual(tuple(got), (1, 1, 0))

    def test_the_fan_is_seventy_degrees_wide(self):
        # rays 5 degrees apart reach half a gap (at least 6) to either side;
        # an enormous damage opens the fan to its full 70 degrees
        got = self.run_lua('''
            local p=player(1)
            p.Damage=1e12
            local function at(deg,size)
                local a=math.rad(deg)
                return target(100+math.cos(a)*100,280+math.sin(a)*100,{size=size})
            end
            local list={at(0,0),at(34,0),at(38,0),at(41,0),at(180,0),at(44,10),at(47,10)}
            M.onFireTear(nil,tear(p,100,280,10,0))
            update(40)
            local out={}
            for i,e in ipairs(list) do out[i]=#e.struck end
            return table.unpack(out)''')
        self.assertEqual(tuple(got), (1, 1, 1, 0, 0, 1, 0))

    def test_rays_cover_the_fan_or_the_whole_ring(self):
        got = self.run_lua('''
            local fan=T.makeRays(0,0,1,0,math.rad(35))
            local ring,spacing,closed=T.makeRays(0,0,1,0,math.pi)
            return #fan, fan[1].t, fan[#fan].t, math.deg(math.atan(fan[1].dy,fan[1].dx)), #ring, math.deg(spacing),
                closed''')
        self.assertEqual(got[0], 15)
        self.assertEqual((got[1], got[2]), (-1, 1))
        self.assertAlmostEqual(got[3], -35)
        self.assertEqual(got[4], 72)
        self.assertAlmostEqual(got[5], 5)
        self.assertTrue(got[6])

    def test_a_wall_stops_the_front_and_nothing_behind_it_is_struck(self):
        got = self.run_lua('''
            wallColumn(6)
            local p=player(1)
            local before,beyond=target(180,280),target(300,280)
            local t=tear(p,100,280,10,0)
            M.onFireTear(nil,t)
            update(40)
            return #before.struck, #beyond.struck, T.evidence().walled>0, t.gone, #M.waves()''')
        self.assertEqual(tuple(got), (1, 0, True, True, 0))

    def test_a_wave_hits_each_grid_cell_it_passes_once(self):
        # poop in the fan's path takes one grid hit, however many rays cross
        # its cell; a rock is asked too
        # (the engine leaves it); poop behind the shooter is never asked
        got = self.run_lua('''
            local p=player(1)
            p.Damage=1e12
            local poop,rock,behind=cellAt(220,280),cellAt(300,280),cellAt(20+40,280)
            room.grids[poop]=GridEntityType.GRID_POOP
            room.grids[rock]=GridEntityType.GRID_ROCK
            room.grids[behind]=GridEntityType.GRID_POOP
            M.onFireTear(nil,tear(p,100,280,10,0,10))
            update(40)
            local onPoop,onRock,onBehind,amount=0,0,0,nil
            for _,h in ipairs(room.gridHits) do
                if h.index==poop then onPoop=onPoop+1; amount=h.amount end
                if h.index==rock then onRock=onRock+1 end
                if h.index==behind then onBehind=onBehind+1 end
            end
            return onPoop, onRock, onBehind, amount, T.evidence().gridHits''')
        on_poop, on_rock, on_behind, amount, grid_hits = got
        self.assertEqual((on_poop, on_rock, on_behind, grid_hits), (1, 1, 0, 1))
        # one tear's hit, whatever the tear's damage
        self.assertEqual(amount, 1)

    def test_doors_and_walls_are_never_hit(self):
        got = self.run_lua('''
            local p=player(1)
            local door=cellAt(180,280)
            room.grids[door]=GridEntityType.GRID_DOOR
            M.onFireTear(nil,tear(p,100,280,10,0))
            update(40)
            local n=0
            for _,h in ipairs(room.gridHits) do if h.index==door then n=n+1 end end
            return n''')
        self.assertEqual(got, 0)

    def test_a_bouncing_tear_bounces_its_front_off_the_wall(self):
        got = self.run_lua('''
            wallColumn(5)
            local p=player(1)
            local behind=target(60,280)
            local t=tear(p,100,280,10,0)
            t.TearFlags=TearFlags.TEAR_BOUNCE
            M.onFireTear(nil,t)
            update(40)
            local plain=tear(p,100,280,10,0)
            local other=target(60,300)
            M.onFireTear(nil,plain)
            update(40)
            return #behind.struck, T.evidence().bounced>0, #other.struck''')
        # bounced back from the wall at 200 it reaches 60 after 240 of its 260; the plain
        # tear's front never comes back
        self.assertEqual(tuple(got), (1, True, 0))
        share = self.run_lua('return T.falloff(230,260)')
        self.assertAlmostEqual(self.run_lua('return T.evidence().last[1].share'), share, places=2)

    def test_what_a_fired_tear_becomes(self):
        cases = {
            # shot from the player or a familiar and moving: a fan
            'true,10,-23,0.3,0': 'fan',
            # Haemolacria's lob lands soon but leaves the player: still a fan
            'true,10,-32.7,-8.9,0.8': 'fan',
            # Aquarius EX's spew far from the player, landing within a second: a ring
            'false,10,-23.4,-10,1.3': 'ring',
            # Rose of the Rainmaker's rain falling from 500 up: a ring
            'false,0,-500,20,2': 'ring',
            # Copernicus' ring tears hover far from the player: left alone
            'false,0,-23.4,0,-0.1': 'placed',
            # Anti-Gravity's tears hover by the player: left alone
            'true,0,-23.8,0.3,0': 'placed',
            # a far tear flying on normally: a fan
            'false,10,-23.3,0.4,0': 'fan',
        }
        for args, want in cases.items():
            self.assertEqual(self.run_lua(f'return T.classify({args})'), want, args)

    def test_a_tear_falling_from_elsewhere_makes_a_ring_where_it_lands(self):
        got = self.run_lua('''
            local p=player(1,520)
            local rain=tear(p,400,280,0,0,4)
            rain.Height,rain.FallingSpeed,rain.FallingAcceleration=-300,20,2
            local east,west,south,far=target(460,280),target(340,280),target(400,340),target(400+200,280)
            M.onFireTear(nil,rain)
            update(1)
            local waiting=#M.falling()
            rain.Height=-40
            update(1)
            local w=M.waves()[1]
            local ring=w and w.half==math.pi and #w.rays
            update(30)
            return waiting, ring, w and w.reach, #east.struck, #west.struck, #south.struck, #far.struck,
                rain.gone, T.evidence().rings''')
        self.assertEqual(tuple(got), (1, 36, 130, 1, 1, 1, 0, True, 1))

    def test_a_tear_fired_by_a_familiar_far_from_the_player_is_a_shot(self):
        got = self.run_lua('''
            local p=player(1)
            local fly=hashed({Position=Vector(400,280),Player=p})
            function fly:ToFamiliar() return self end
            familiars[#familiars+1]=fly
            local bone=tear(p,402,280,2,0)
            bone.FallingSpeed,bone.FallingAcceleration=-10,1.3
            M.onFireTear(nil,bone)
            update(1)
            local w=M.waves()[1]
            return w and w.half < math.pi, #M.falling()''')
        self.assertEqual(tuple(got), (True, 0))

    def test_reach_follows_range_and_speed_follows_shot_speed(self):
        self.assertEqual(self.run_lua('return T.reachOf(player(1,260))'), 260)
        self.assertEqual(self.run_lua('return T.reachOf(player(1,20))'), 60)
        self.assertEqual(self.run_lua('return T.speedOf(player(1,260,1))'), 9)
        self.assertEqual(self.run_lua('return T.speedOf(player(1,260,2))'), 18)
        self.assertEqual(self.run_lua('return T.speedOf(player(1,260,0.1))'), 4)

    def test_a_holders_tear_becomes_an_unseen_untouchable_carrier(self):
        got = self.run_lua('''
            local p=player(1)
            local t=tear(p,100,280,10,0)
            M.onFireTear(nil,t)
            local waiting=#M.waves()
            update(1)
            return waiting, #M.waves(), t.Visible, t.EntityCollisionClass, t.data[M.CARRIER], t.FallingSpeed,
                t.FallingAcceleration''')
        # it waits for the end of the update (whatever fired it sets its fall first)
        self.assertEqual(tuple(got), (0, 1, False, 0, True, 0, 0))

    def test_tears_of_non_holders_and_dead_holders_stay_tears(self):
        got = self.run_lua('''
            local none=player(0)
            local dead=player(1); dead.dead=true
            local ghost=player(1); ghost.ghost=true
            local a,b,c=tear(none,100,280,10,0),tear(dead,100,280,10,0),tear(ghost,100,280,10,0)
            M.onFireTear(nil,a); M.onFireTear(nil,b); M.onFireTear(nil,c)
            update(1)
            return #M.waves(), a.Visible, b.Visible, c.Visible''')
        self.assertEqual(tuple(got), (0, True, True, True))

    def test_a_tear_placed_with_no_speed_is_left_alone(self):
        # Astro's Linen Shroud places its ring tears with FireTear and a zero
        # velocity; they are not shots and must not turn into waves.
        got = self.run_lua('''
            local p=player(1)
            local t=tear(p,100,280,0,0)
            local slow=tear(p,100,280,0.3,0)
            M.onFireTear(nil,t); M.onFireTear(nil,slow)
            update(1)
            local fans=0
            for _,w in ipairs(M.waves()) do if not w.borrowed then fans=fans+1 end end
            return fans, t.Visible, slow.Visible, t.EntityCollisionClass, t.data[M.CARRIER], #M.emitters()''')
        # no wave of its own, touchable again, no carrier: it stays and emits instead
        self.assertEqual(tuple(got), (0, True, True, 4, None, 2))

    def test_the_wave_strikes_each_target_once_with_its_share_through_the_tear(self):
        got = self.run_lua('''
            local p=player(1)
            local near,far=target(160,280),target(300,280)
            local t=tear(p,100,280,10,0,4)
            M.onFireTear(nil,t)
            update(40)
            local c=t.collided
            return #near.struck, #far.struck, near.struck[1], far.struck[1], c[1].force, c[1].piercing,
                t.TearFlags, t.gone, #M.waves(), T.evidence().forced''')
        near_share = self.run_lua('return T.falloff(50,260)')
        far_share = self.run_lua('return T.falloff(190,260)')
        self.assertEqual(got[0], 1)
        self.assertEqual(got[1], 1)
        self.assertAlmostEqual(got[2], 4 * near_share)
        self.assertAlmostEqual(got[3], 4 * far_share)
        self.assertTrue(got[4])            # forced
        self.assertTrue(got[5])            # piercing while it struck
        self.assertEqual(got[6], 0)        # piercing taken back afterwards
        self.assertTrue(got[7])            # the carrier is removed at the end
        self.assertEqual(got[8], 0)
        self.assertEqual(got[9], 2)

    def test_a_tear_already_piercing_keeps_piercing(self):
        got = self.run_lua('''
            local p=player(1)
            target(160,280)
            local t=tear(p,100,280,10,0)
            t.TearFlags=TearFlags.TEAR_PIERCING
            M.onFireTear(nil,t)
            update(10)
            return t.TearFlags''')
        self.assertEqual(got, 2)

    def test_targets_outside_the_reach_friends_and_intangible_ones_are_left_alone(self):
        got = self.run_lua('''
            local p=player(1,200)
            local beyond=target(100+215,280)
            local friend=target(160,280,{friendly=true})
            local under=target(170,280,{class=EntityCollisionClass.ENTCOLL_NONE})
            local stone=target(180,280,{vulnerable=false})
            local fire=target(190,280,{vulnerable=false,type=EntityType.ENTITY_FIREPLACE})
            local t=tear(p,100,280,10,0)
            M.onFireTear(nil,t)
            update(40)
            return #beyond.struck, #friend.struck, #under.struck, #stone.struck, #fire.struck, #fire.taken,
                T.evidence().lost''')
        # a fireplace takes the tear's damage straight (a tear forced into it
        # would die there with a splash); the carrier is never lost
        self.assertEqual(tuple(got), (0, 0, 0, 0, 0, 1, 0))

    def test_a_lost_carrier_still_strikes_with_the_holder_as_source(self):
        got = self.run_lua('''
            local p=player(1)
            local e=target(250,280)
            local t=tear(p,100,280,10,0,4)
            M.onFireTear(nil,t)
            update(2)
            t.gone=true
            update(40)
            return #e.struck, #e.taken, e.taken[1], T.evidence().fallback''')
        share = self.run_lua('return T.falloff(140,260)')
        self.assertEqual(got[0], 0)
        self.assertEqual(got[1], 1)
        self.assertAlmostEqual(got[2], 4 * share)
        self.assertEqual(got[3], 1)

    def test_attacks_are_locked_to_tears(self):
        got = self.run_lua('''
            local p=player(1)
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            local off=0
            for w,on in pairs(p.enabled) do if w~=WeaponType.WEAPON_TEARS and on==false then off=off+1 end end
            local without=player(0)
            M.onEvaluateCache(nil,without,CacheFlag.CACHE_WEAPON)
            return p.enabled[WeaponType.WEAPON_TEARS], off, next(without.enabled)==nil''')
        # every weapon but the tears is off (Monstro's Lung, Ludovico and Tech X
        # stay only while held)
        self.assertEqual(tuple(got), (True, 12, True))

    def test_items_held_decide_the_look_and_weapon_when_the_engine_reports_another(self):
        # the engine reports only the winning weapon (Mom's Knife over
        # Brimstone, Dr. Fetus over Tech X, Brimstone over Monstro's Lung)
        got = self.run_lua('''
            local function case(weapon, items)
                local p=player(1)
                p.has={[WeaponType[weapon]]=true}
                function p:HasCollectible(id) for _,i in ipairs(items) do if i==id then return true end end return false end
                M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
                local on={}
                for name,w in pairs(WeaponType) do if p.enabled[w] then on[#on+1]=name end end
                table.sort(on)
                return table.concat(on,"+").."/"..T.traitsOf(nil,p).style
            end
            return case("WEAPON_KNIFE",{CollectibleType.COLLECTIBLE_BRIMSTONE}),
                case("WEAPON_KNIFE",{CollectibleType.COLLECTIBLE_TECHNOLOGY}),
                case("WEAPON_BOMBS",{CollectibleType.COLLECTIBLE_TECH_X,CollectibleType.COLLECTIBLE_BRIMSTONE}),
                case("WEAPON_BRIMSTONE",{CollectibleType.COLLECTIBLE_MONSTROS_LUNG,CollectibleType.COLLECTIBLE_BRIMSTONE}),
                case("WEAPON_LASER",{CollectibleType.COLLECTIBLE_MONSTROS_LUNG,CollectibleType.COLLECTIBLE_TECHNOLOGY}),
                case("WEAPON_ROCKETS",{CollectibleType.COLLECTIBLE_TECH_X,CollectibleType.COLLECTIBLE_MONSTROS_LUNG})''')
        self.assertEqual(list(got), ['WEAPON_TEARS/sonic+brimstone', 'WEAPON_TEARS/sonic+laser',
                                     'WEAPON_TECH_X/sonic+brimstone', 'WEAPON_MONSTROS_LUNGS/sonic+brimstone',
                                     'WEAPON_MONSTROS_LUNGS/sonic+laser', 'WEAPON_TECH_X/sonic'])

    def test_lung_and_ludovico_stay_and_every_weapon_is_recorded(self):
        got = self.run_lua('''
            local p=player(1)
            p.has={[WeaponType.WEAPON_MONSTROS_LUNGS]=true,[WeaponType.WEAPON_BRIMSTONE]=true}
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            local w=T.weaponsOf()[p.hash]
            return p.enabled[WeaponType.WEAPON_MONSTROS_LUNGS], p.enabled[WeaponType.WEAPON_LUDOVICO_TECHNIQUE],
                p.enabled[WeaponType.WEAPON_TEARS], p.enabled[WeaponType.WEAPON_BRIMSTONE], w.lung, w.brimstone,
                w.laser''')
        self.assertEqual(tuple(got), (True, False, False, False, True, True, False))

    def fire_with(self, setup, targets, frames=40, flags=0, x=100, y=280):
        return self.run_lua(f'''
            local p=player(1)
            {setup}
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            local list={{}}
            for i,o in ipairs({targets}) do list[i]=target(o[1],o[2],{{size=o[3] or 10}}) end
            local t=tear(p,{x},{y},10,0,10)
            t.TearFlags={flags}
            M.onFireTear(nil,t)
            update({frames})
            local out={{}}
            for i,e in ipairs(list) do
                local sum=0
                for _,d in ipairs(e.struck) do sum=sum+d end
                for _,d in ipairs(e.taken) do sum=sum+d end
                out[#out+1]=#e.struck+#e.taken
                out[#out+1]=sum
            end
            local w=M.waves()[1]
            out[#out+1]=w and w.style or "-"
            return table.unpack(out)''')

    def brimstone_pass(self, shot_speed, side=0):
        # a Brimstone wave through one target 100 ahead (size 10, `side` off
        # the line): the frame of every strike on it and each amount
        return self.run_lua(f'''
            local p=player(1,260,{shot_speed})
            p.has={{[WeaponType.WEAPON_BRIMSTONE]=true}}
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            local e=target(200,280+{side},{{size=10}})
            local frames, amounts = {{}}, {{}}
            local t=tear(p,100,280,10,0,10)
            M.onFireTear(nil,t)
            local seen, speed=0, 0
            for i=1,80 do
                update(1)
                if i==1 then speed=M.waves()[1].speed end
                local n=#e.struck+#e.taken
                while seen<n do
                    seen=seen+1
                    frames[#frames+1]=i
                    amounts[#amounts+1]=(e.struck[seen] or e.taken[seen-#e.struck] or 0)
                end
            end
            return table.concat(frames,","), speed, T.falloff(90,260)''')

    def test_brimstones_band_strikes_every_two_updates_while_it_touches(self):
        # every 2 updates while the band (40 deep) touches the target, each a
        # whole strike: from the front reaching its near edge until the band's
        # back has passed its far edge, (40 + 2 x 10) / speed updates
        frames, speed, share = self.brimstone_pass(1)
        frames = [int(f) for f in frames.split(',')]
        gaps = [b - a for a, b in zip(frames, frames[1:])]
        self.assertTrue(all(g == 2 for g in gaps), gaps)
        window = (40 + 2 * 10) / speed
        self.assertGreaterEqual(len(frames), int(window / 2))
        self.assertLessEqual(len(frames), int(window / 2) + 2)

    def test_brimstones_hits_have_no_cap_a_slower_band_touches_longer(self):
        fast = self.brimstone_pass(1.5)[0].split(',')
        slow = self.brimstone_pass(0.5)[0].split(',')
        # (the old rule struck three times whatever the speed)
        self.assertGreater(len(slow), len(fast) + 2)
        self.assertGreater(len(slow), 3)

    def test_brimstones_band_lets_go_of_a_target_beside_its_reach(self):
        # a target the band only grazes at its side is struck, then let go
        # once the front has passed (its strikes stop well before the end)
        frames = self.brimstone_pass(1)[0].split(',')
        self.assertGreater(len(frames), 1)
        last = int(frames[-1])
        self.assertLess(last, 40)

    def test_technology_strikes_near_and_far_alike(self):
        got = self.fire_with('p.has={[WeaponType.WEAPON_LASER]=true}', '{{150,280},{330,280}}')
        self.assertEqual((got[0], got[2]), (1, 1))
        self.assertAlmostEqual(got[1], 10.0)
        self.assertAlmostEqual(got[3], 10.0)

    def test_brimstone_and_technology_together(self):
        got = self.run_lua('''
            local p=player(1)
            p.has={[WeaponType.WEAPON_LASER]=true,[WeaponType.WEAPON_BRIMSTONE]=true}
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            local traits=T.traitsOf(nil,p)
            return traits.style, traits.flat, traits.multi.gap''')
        self.assertEqual(tuple(got), ('sonic+brimstone+zap', True, 2))

    def ring_shot(self, radius, items='', variant=2, targets='{}'):
        # a holder of Tech X fires a charged ring (a stub laser) of `radius`
        # from (140, 280) going right at 10 an update; returns the hits on each
        # target, the first one's damage, whether the laser went, the wave's
        # style and the rings counted
        return self.run_lua(f'''
            local p=player(1,520)
            p.has={{[WeaponType.WEAPON_TECH_X]=true}}
            local held={{{items}}}
            function p:HasCollectible(id) for _,i in ipairs(held) do if i==id then return true end end return false end
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            local list={{}}
            for _,pos in ipairs({targets}) do list[#list+1]=target(pos[1],pos[2]) end
            local ring=hashed({{Type=EntityType.ENTITY_LASER,Variant={variant},SubType=2,Position=Vector(140,280),
                Velocity=Vector(10,0),Radius={radius},CollisionDamage=3.26,SpawnerEntity=p,InitSeed=7,data={{}},gone=false}})
            function ring:GetData() return self.data end
            function ring:ToLaser() return self end
            function ring:IsCircleLaser() return true end
            function ring:Remove() self.gone=true end
            lasers[#lasers+1]=ring
            update(1)
            local w=M.waves()[1]
            local style=w and w.style or "none"
            update(60)
            local out={{}}
            for _,e in ipairs(list) do out[#out+1]=#e.struck+#e.taken end
            local first=list[1] and (list[1].struck[1] or list[1].taken[1]) or 0
            return first, ring.gone, style, T.evidence().techRings, p.enabled[WeaponType.WEAPON_TECH_X],
                p.enabled[WeaponType.WEAPON_TEARS], table.unpack(out)''')

    def test_tech_x_stays_and_its_ring_becomes_a_wave_of_its_size(self):
        # a third-charged ring (radius 33): a target 25 off its line is inside
        # the band it sweeps, one 55 off (its edge 45 off) is not, nothing
        # behind is struck
        got = self.ring_shot(33, targets='{{400,305},{400,335},{60,280}}')
        first, gone, style, rings, techx, tears = got[:6]
        self.assertEqual((gone, rings, techx, tears), (True, 1, True, False))
        self.assertEqual(style, 'sonic')
        self.assertEqual(tuple(got[6:]), (1, 0, 0))
        self.assertGreater(first, 0)
        self.assertLessEqual(first, 3.26)
        # a full ring (radius 56) reaches the target 55 off too
        full = self.ring_shot(56, targets='{{400,305},{400,335},{60,280}}')
        self.assertEqual(tuple(full[6:]), (1, 1, 0))

    def test_a_tech_x_ring_with_technology_zero_is_a_field_inside(self):
        # a ring of radius 40 whose carrier has Technology Zero's flag: a target
        # the ring passes over sits inside it for a while and takes the field's
        # hits (30% of the holder's damage every 2 updates); one far off the
        # line takes none
        got = self.run_lua('''
            local p=player(1,520)
            p.Damage=2
            p.has={[WeaponType.WEAPON_TECH_X]=true}
            function p:HasCollectible() return false end
            local fire=p.FireTear
            function p:FireTear(pos,vel)
                local t=fire(self,pos,vel)
                t.TearFlags=TearFlags.TEAR_LASER
                return t
            end
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            local inside=target(300,280)
            local off=target(300,400)
            local ring=hashed({Type=EntityType.ENTITY_LASER,Variant=2,SubType=2,Position=Vector(140,280),
                Velocity=Vector(10,0),Radius=40,CollisionDamage=3,SpawnerEntity=p,InitSeed=7,data={},gone=false})
            function ring:GetData() return self.data end
            function ring:ToLaser() return self end
            function ring:IsCircleLaser() return true end
            function ring:Remove() self.gone=true end
            lasers[#lasers+1]=ring
            update(40)
            local field=0
            for _,a in ipairs(inside.taken) do if math.abs(a-0.6)<1e-6 then field=field+1 end end
            return field, #off.taken, T.evidence().diskHits''')
        self.assertGreaterEqual(got[0], 3)
        self.assertEqual(got[1], 0)
        self.assertGreaterEqual(got[2], 3)

    def test_a_tech_x_ring_wave_takes_brimstones_and_technologys_look(self):
        brim = self.ring_shot(40, items='CollectibleType.COLLECTIBLE_BRIMSTONE')
        tech = self.ring_shot(40, items='CollectibleType.COLLECTIBLE_TECHNOLOGY', variant=9)
        both = self.ring_shot(40, items='CollectibleType.COLLECTIBLE_BRIMSTONE,CollectibleType.COLLECTIBLE_TECHNOLOGY',
                              variant=9)
        # a thick red ring with no Brimstone item (Azazel's) is red too
        red = self.ring_shot(40, variant=1)
        self.assertEqual((brim[2], tech[2], both[2], red[2]),
                         ('sonic+brimstone', 'sonic+laser', 'sonic+brimstone+zap', 'sonic+brimstone'))

    def test_orbit_sends_the_wave_all_round(self):
        got = self.fire_with('', '{{200,280},{20+40,280}}', flags='TearFlags.TEAR_ORBIT')
        self.assertEqual((got[0], got[2]), (1, 1))

    def test_tractor_beam_sends_a_line(self):
        got = self.fire_with('p.Damage=1e12', '{{200,280,0},{200,305,0},{200,330,0}}',
                             flags='TearFlags.TEAR_TRACTOR_BEAM')
        self.assertEqual((got[0], got[2], got[4]), (1, 0, 0))

    def test_tractor_beams_line_follows_the_player_at_full_damage(self):
        # the player steps 50 down once the tear is out: the line follows him,
        # strikes a target 50 below the old line at the tear's full damage and
        # leaves the old line alone
        def run(move):
            return self.run_lua(f'''
                local p=player(1,520)
                p.Damage=1.4
                local below=target(300,330)
                local old=target(300,280)
                local t=tear(p,100,280,10,0,10)
                t.TearFlags=TearFlags.TEAR_TRACTOR_BEAM
                M.onFireTear(nil,t)
                update(2)
                if {move} then p.Position=Vector(100,330) end
                update(40)
                return #below.struck+#below.taken, below.struck[1] or below.taken[1] or 0, #old.struck+#old.taken''')
        stay = run('false')
        moved = run('true')
        self.assertEqual((stay[0], stay[2]), (0, 1))
        self.assertEqual((moved[0], moved[2]), (1, 0))
        self.assertAlmostEqual(moved[1], 10)

    def test_tractor_beams_line_turns_with_the_aim(self):
        got = self.run_lua('''
            local p=player(1,520)
            local above=target(100,140)
            local t=tear(p,100,280,10,0,10)
            t.TearFlags=TearFlags.TEAR_TRACTOR_BEAM
            M.onFireTear(nil,t)
            update(2)
            function p:GetShootingInput() return Vector(0,-1) end
            update(1)
            local ray=M.waves()[1].rays[1]
            local dx,dy=ray.dx,ray.dy
            function p:GetShootingInput() return Vector(0,0) end
            update(30)
            return dx, dy, #above.struck+#above.taken''')
        self.assertAlmostEqual(got[0], 0)
        self.assertAlmostEqual(got[1], -1)
        self.assertEqual(got[2], 1)

    def test_the_drawing_moves_half_a_step_between_updates(self):
        # a fan in flight drawn with stub sprites, on the update's own frame and
        # one render frame later: the farthest drawn point moves on half a step,
        # points keep their fractions, and the front is drawn as a curve
        got = self.run_lua('''
            local lines={}
            local fake={}
            function fake:Load() end
            function fake:Play() end
            function fake:Render(pos) lines[#lines+1]={x=pos.X,y=pos.Y,w=self.Scale.X,r=self.Rotation} end
            Sprite=function() return fake end
            Color=function(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            local renderFrame=100
            Isaac.GetFrameCount=function() return renderFrame end
            Isaac.WorldToScreen=function(v) return Vector(v.X,v.Y) end
            local p=player(1,520)
            p.Damage=20
            local t=tear(p,100,280,10,0,10)
            M.onFireTear(nil,t)
            update(12)
            local function draw()
                lines={}
                M.onRender()
                local far, whole=0, 0
                for _,l in ipairs(lines) do
                    local ex=l.x+math.cos(math.rad(l.r))*l.w
                    if ex>far then far=ex end
                    if l.x==math.floor(l.x) then whole=whole+1 end
                end
                return far, whole, #lines
            end
            local far0=draw()
            renderFrame=renderFrame+1
            local far1, whole, count=draw()
            return far1-far0, whole, count, #M.waves()[1].rays, M.waves()[1].speed''')
        moved, whole, count, rays, speed = got
        self.assertAlmostEqual(moved, speed / 2, delta=1.0)
        self.assertLess(whole, count / 2)
        self.assertGreater(count, (rays - 1) * 3)

    def test_crowded_tech_x_rings_stay_round(self):
        # forty small Tech X rings at once (a fast Tech X): the room is far over
        # the line budget, yet every ring keeps at least 12 stretches (they
        # once fell to two or three and were drawn as flat bars), and the
        # stretches of each ring all lie on its circle
        got = self.run_lua('''
            local lines={}
            local fake={}
            function fake:Load() end
            function fake:Play() end
            function fake:Render(pos) lines[#lines+1]={x=pos.X,y=pos.Y,w=self.Scale.X,h=self.Scale.Y,r=self.Rotation} end
            Sprite=function() return fake end
            Color=function(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            Isaac.GetFrameCount=function() return 100 end
            Isaac.WorldToScreen=function(v) return Vector(v.X,v.Y) end
            local p=player(1,520)
            p.has={[WeaponType.WEAPON_TECH_X]=true}
            function p:HasCollectible() return false end
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            for i=1,40 do
                local ring=hashed({Type=EntityType.ENTITY_LASER,Variant=2,SubType=2,
                    Position=Vector(120+(i%8)*20,120+(i//8)*50),Velocity=Vector(10,0),Radius=22,
                    CollisionDamage=1,SpawnerEntity=p,InitSeed=i,data={},gone=false})
                function ring:GetData() return self.data end
                function ring:ToLaser() return self end
                function ring:IsCircleLaser() return true end
                function ring:Remove() self.gone=true end
                lasers[#lasers+1]=ring
            end
            update(1)
            local waves=M.waves()
            update(2)
            M.onRender()
            -- each line's ends, matched to the ring whose circle they lie on
            local onCircle, total = 0, 0
            for _,l in ipairs(lines) do
                local a=math.rad(l.r)
                local ex,ey=l.x+math.cos(a)*(l.w-1),l.y+math.sin(a)*(l.w-1)
                total=total+1
                for _,w in ipairs(waves) do
                    local cx,cy=w.ox+w.ux*w.r,w.oy+w.uy*w.r
                    local d=math.sqrt((ex-cx)^2+(ey-cy)^2)
                    if math.abs(d-w.ringRadius)<6 then onCircle=onCircle+1 break end
                end
            end
            return #waves, total, onCircle''')
        waves, total, on_circle = got
        self.assertEqual(waves, 40)
        self.assertGreaterEqual(total, 40 * 12)
        self.assertGreaterEqual(on_circle, total * 0.9)

    def test_lines_go_through_isaac_drawline_where_it_exists(self):
        # with REPENTOGON's Isaac.DrawLine the same fan is drawn as DrawLine
        # calls (no sprite renders) in tinted's colours as KColors, with the
        # sprite's line count; without it, sprite renders as before
        got = self.run_lua('''
            local renders, drawn, kinds = 0, {}, {}
            local fake={}
            function fake:Load() end
            function fake:Play() end
            function fake:Render() renders=renders+1 end
            Sprite=function() return fake end
            Color=function(r,g,b,a) return {R=r,G=g,B=b,A=a,kind="Color"} end
            KColor=function(r,g,b,a) return {R=r,G=g,B=b,A=a,kind="KColor"} end
            Isaac.GetFrameCount=function() return 100 end
            Isaac.WorldToScreen=function(v) return Vector(v.X,v.Y) end
            local p=player(1,520)
            p.Damage=20
            local t=tear(p,100,280,10,0,10)
            M.onFireTear(nil,t)
            update(12)
            Isaac.DrawLine=nil
            M.onRender()
            local spriteLines=renders
            Isaac.DrawLine=function(a,b,c1,c2,w)
                drawn[#drawn+1]={a.X,a.Y,b.X,b.Y,w}
                kinds[c1.kind]=(kinds[c1.kind] or 0)+1
                if c1~=c2 then kinds.mismatch=(kinds.mismatch or 0)+1 end
            end
            renders=0
            M.onRender()
            return spriteLines, renders, #drawn, kinds.KColor or 0, kinds.Color or 0, kinds.mismatch or 0''')
        sprite_lines, renders, drawn, kcolor, color, mismatch = got
        self.assertGreater(sprite_lines, 20)
        self.assertEqual(renders, 0)
        self.assertGreaterEqual(drawn, sprite_lines)
        self.assertEqual(kcolor, drawn)
        self.assertEqual(color, 0)
        self.assertEqual(mismatch, 0)

    def test_a_failing_drawline_falls_back_to_the_sprite(self):
        # Isaac.DrawLine exists but throws: one error is reported, the waves
        # are drawn with the sprite from then on, and DrawLine is not tried
        # again; a colour with no KColor is drawn with the sprite too
        got = self.run_lua('''
            local renders, calls, errors = 0, 0, 0
            local fake={}
            function fake:Load() end
            function fake:Play() end
            function fake:Render() renders=renders+1 end
            Sprite=function() return fake end
            Color=function(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            KColor=function(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            ConchBlessing.printError=function(msg) if tostring(msg):find("DrawLine") then errors=errors+1 end end
            Isaac.GetFrameCount=function() return 100 end
            Isaac.WorldToScreen=function(v) return Vector(v.X,v.Y) end
            Isaac.DrawLine=function() calls=calls+1 error("no line drawing here") end
            local p=player(1,520)
            p.Damage=20
            local t=tear(p,100,280,10,0,10)
            M.onFireTear(nil,t)
            update(12)
            M.onRender()
            local first=renders
            M.onRender()
            local fallback=M.useDrawLine
            M.useDrawLine=true
            return first, renders-first, calls, errors, fallback''')
        first, second, calls, errors, use = got
        self.assertGreater(first, 20)
        self.assertEqual(second, first)
        self.assertEqual(calls, 1)
        self.assertEqual(errors, 1)
        self.assertFalse(use)

    def test_continuum_carries_the_front_through_the_opposite_wall(self):
        # the doubled range (520): out over the right wall to 100 past the
        # inner edge (860), back in from 100 past the left one (-60), on to 120
        without = self.fire_with('p.TearRange=520', '{{120,280}}', x=700, frames=80)
        with_ = self.fire_with('p.TearRange=520', '{{120,280}}', x=700, frames=80, flags='TearFlags.TEAR_CONTINUUM')
        self.assertEqual((without[0], with_[0]), (0, 1))

    def test_continuum_wraps_a_hundred_past_the_inner_edges(self):
        got = self.run_lua('''
            local p=player(1,520)
            local t=tear(p,700,280,10,0,10)
            t.TearFlags=TearFlags.TEAR_CONTINUUM
            M.onFireTear(nil,t)
            update(1)
            local w=M.waves()[1]
            local xs={}
            for _=1,30 do
                update(1)
                local ray=w.rays[math.ceil(#w.rays/2)]
                xs[#xs+1]=ray.x
            end
            local most,least=-1e9,1e9
            for _,x in ipairs(xs) do most=math.max(most,x); least=math.min(least,x) end
            return most, least, T.evidence().wrapped>0''')
        most, least, wrapped = got
        self.assertTrue(wrapped)
        self.assertLessEqual(most, 860)
        self.assertGreater(most, 800)      # flew on over the right wall
        self.assertGreaterEqual(least, -60)
        self.assertLess(least, 0)          # came back in from beyond the left wall

    def test_my_reflection_turns_back_and_strikes_again(self):
        got = self.run_lua('''
            local p=player(1)
            local e=target(200,280)
            local t=tear(p,100,280,10,0,10)
            t.TearFlags=TearFlags.TEAR_BOOMERANG
            M.onFireTear(nil,t)
            update(80)
            return #e.struck + #e.taken, e.struck[1], e.taken[1], T.evidence().turned''')
        n, first, second, turned = got
        self.assertEqual((n, turned), (2, 1))
        # out at full strength; back, fallen off from the turn (260 out, 160
        # back along the path)
        self.assertAlmostEqual(first, 10 * 1.0)
        self.assertAlmostEqual(second, 10 * self.run_lua('return T.falloff(150,260)'), delta=0.5)

    def test_lost_contact_blocks_one_shot_and_goes_on(self):
        got = self.run_lua('''
            local p=player(1)
            local a,b=projectile(180,280),projectile(260,280)
            local e=target(300,280)
            local t=tear(p,100,280,10,0,10)
            t.TearFlags=TearFlags.TEAR_SHIELDED
            M.onFireTear(nil,t)
            update(40)
            return a.dead, b.dead, #e.struck, T.evidence().blocked''')
        self.assertEqual(tuple(got), (True, False, 1, 1))

    def test_technology_zero_fills_the_area_between_two_waves(self):
        # a target between the two fronts is hit every 2 updates for 30% of
        # the player's damage, as laser damage; one beside the fan is not
        got = self.run_lua('''
            local p=player(1)
            local inside,beside=target(150,280,{size=10}),target(150,400,{size=10})
            local function shoot()
                local t=tear(p,100,280,10,0,10)
                t.TearFlags=TearFlags.TEAR_LASER
                M.onFireTear(nil,t)
            end
            shoot(); update(10); shoot()
            local first=frame
            update(8)
            return #inside.taken, inside.taken[1], #beside.taken, T.evidence().zeroHits''')
        n, amount, beside, hits = got
        self.assertGreaterEqual(n, 3)
        self.assertLessEqual(n, 5)
        self.assertAlmostEqual(amount, 3.5 * 0.3)
        self.assertEqual(beside, 0)
        self.assertEqual(hits, n)

    def test_a_new_room_forgets_every_wave(self):
        got = self.run_lua('''
            local p=player(1)
            local t=tear(p,100,280,10,0)
            M.onFireTear(nil,t)
            M.onNewRoom()
            return #M.waves(), t.gone''')
        self.assertEqual(tuple(got), (0, True))

    def test_registered_late_on_fire_tear(self):
        got = self.run_lua('''
            for _,r in ipairs(registered) do
                if r.id==ModCallbacks.MC_POST_FIRE_TEAR then return r.priority end
            end''')
        self.assertEqual(got, 100)


class WaveStickingTests(unittest.TestCase):
    def test_a_strike_lays_sticking_flags_aside_and_gives_them_back(self):
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.globals().loadsource = source
        lua.execute(SETUP)
        got = lua.execute('''
            local p=player(1)
            local e=target(160,280)
            local t=tear(p,100,280,10,0)
            t.TearFlags=8|16|32
            M.onFireTear(nil,t)
            update(10)
            return #t.collided, t.collided[1].sticking, t.TearFlags&(8|16|32)''')
        self.assertEqual(tuple(got), (1, 0, 56))


class WaveEmitterTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.globals().loadsource = source
        self.lua.execute(SETUP)

    def run_lua(self, code):
        return self.lua.execute(code)

    def test_a_placed_tear_stays_and_sends_out_small_rings(self):
        got = self.run_lua('''
            local p=player(1,520)
            local far=target(100+200,280)
            local near=target(100,280+60)
            local t=tear(p,100,280,0,0,4)
            M.onFireTear(nil,t)
            update(1)
            local w=M.waves()[1]
            return #M.emitters(), t.Visible, w and w.borrowed, w and w.reach, w and w.closed, w and #w.rays,
                T.evidence().pulses''')
        self.assertEqual(got[0], 1)
        self.assertTrue(got[1])
        self.assertTrue(got[2])
        self.assertEqual(got[3], 130)          # half the range
        self.assertTrue(got[4])                # a ring
        self.assertEqual(got[5], 36)           # rays 10 degrees apart
        self.assertEqual(got[6], 1)

    def test_an_emitter_strikes_through_itself_and_goes_back_as_it_was(self):
        got = self.run_lua('''
            local p=player(1,520)
            local e=target(160,280)
            local t=tear(p,100,280,0,0,4)
            t.Velocity=Vector(0,0)
            M.onFireTear(nil,t)
            update(12)
            return #e.struck, e.struck[1], t.Position.X, t.Position.Y, t.Velocity.X, t.CollisionDamage, t.TearFlags,
                t.gone, t.Visible''')
        share = self.run_lua('return T.falloff(50,130)')
        self.assertEqual(got[0], 1)
        self.assertAlmostEqual(got[1], 4 * share)
        self.assertEqual(tuple(got[2:]), (100, 280, 0, 4, 0, False, True))

    def test_a_ludovico_holder_steers_the_tear_ball_in_the_replaced_weapons_look(self):
        # with the Ludovico item the engine keeps Brimstone, Technology and Tech X
        # as their own weapons (laser rings); the wave turns each into the tear
        # ball, which pulses waves, and the waves keep the replaced weapon's look
        got = self.run_lua('''
            local out={}
            for _,w in ipairs({"WEAPON_BRIMSTONE","WEAPON_LASER","WEAPON_TECH_X"}) do
                local p=player(1,520)
                p.has={[WeaponType[w]]=true}
                function p:HasCollectible(id) return id==CollectibleType.COLLECTIBLE_LUDOVICO_TECHNIQUE end
                M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
                out[#out+1]=tostring(p.enabled[WeaponType[w]])
                out[#out+1]=tostring(p.enabled[WeaponType.WEAPON_LUDOVICO_TECHNIQUE])
                out[#out+1]=tostring(p.enabled[WeaponType.WEAPON_TEARS])
                out[#out+1]=T.traitsOf(nil,p).style
            end
            return table.unpack(out)''')
        self.assertEqual(list(got), ['false', 'true', 'false', 'sonic+brimstone',
                                     'false', 'true', 'false', 'sonic+laser',
                                     'false', 'true', 'false', 'sonic'])

    def test_without_the_ludovico_item_brimstone_falls_back_to_tears(self):
        got = self.run_lua('''
            local p=player(1,520)
            p.has={[WeaponType.WEAPON_BRIMSTONE]=true}
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            return tostring(p.enabled[WeaponType.WEAPON_LUDOVICO_TECHNIQUE]), tostring(p.enabled[WeaponType.WEAPON_TEARS])''')
        self.assertEqual(tuple(got), ('false', 'true'))

    def test_an_emitter_pulses_every_two_fire_intervals(self):
        self.assertEqual(self.run_lua('return T.pulseEvery(player(1))'), 22)
        got = self.run_lua('''
            local p=player(1,520)
            target(130,280)
            local t=tear(p,100,280,0,0,4)
            update(1)
            local first=T.evidence().pulses
            update(21)
            local before=T.evidence().pulses
            update(1)
            return first, before, T.evidence().pulses''')
        self.assertEqual(tuple(got), (1, 1, 2))

    def test_an_emitter_pulses_with_nothing_in_reach_too(self):
        got = self.run_lua('''
            local p=player(1,520)
            local e=target(100+300,280)
            tear(p,100,280,0,0,4)
            update(30)
            return T.evidence().pulses, #e.struck''')
        # frames 1 and 23; the target beyond its reach is never struck
        self.assertEqual(tuple(got), (2, 0))

    def test_a_tear_another_tear_made_emits_and_a_familiars_does_not(self):
        got = self.run_lua('''
            local p=player(1)
            local main=tear(p,100,280,10,0)
            local sub=tear(main,100,280,10,0)
            local familiar=hashed({Type=3})
            function familiar:ToPlayer() return nil end
            local fam=tear(familiar,100,280,10,0)
            update(1)
            local owners={}
            for _,e in ipairs(M.emitters()) do owners[#owners+1]=e.ref.Ref end
            return #M.emitters(), owners[1]==main or owners[2]==main, owners[1]==sub or owners[2]==sub''')
        # main is a tear the player fired without the wave taking it (no fire event here), so it
        # emits too; the familiar's tear never does
        self.assertEqual(tuple(got), (2, True, True))

    def test_tears_split_off_by_a_strike_never_emit(self):
        got = self.run_lua('''
            local p=player(1)
            local e=target(160,280)
            local shot=tear(p,100,280,10,0)
            local splits={}
            function shot:ForceCollide(target)
                target.struck[#target.struck+1]=self.CollisionDamage
                local s=tear(p,target.Position.X,280,0,10)
                M.onSplitTear(nil,s,self)
                splits[#splits+1]=s
                return false
            end
            M.onFireTear(nil,shot)
            update(10)
            return #splits, #M.emitters(), splits[1].data[M.MADE]''')
        self.assertEqual(tuple(got), (1, 0, True))

    def test_non_holders_tears_and_invisible_ones_do_not_emit(self):
        got = self.run_lua('''
            local holder=player(1)
            local other=player(0)
            tear(other,100,280,0,0)
            local hidden=tear(holder,100,280,0,0); hidden.Visible=false
            local harmless=tear(holder,100,280,0,0,0)
            update(1)
            return #M.emitters()''')
        self.assertEqual(got, 0)

    def test_holding_it_sets_the_stat_multipliers_and_losing_it_removes_them(self):
        got = self.run_lua('''
            local set={}
            local state={itemMultipliers={}}
            local um={}
            function um:SetItemMultiplier(p,id,stat,v) set[#set+1]=stat.."="..v
                state.itemMultipliers[id]=state.itemMultipliers[id] or {}
                state.itemMultipliers[id][stat]={value=v} end
            function um:RemoveItemMultiplier(p,id,stat) set[#set+1]=stat.."-"
                state.itemMultipliers[id][stat]=nil end
            ConchBlessing.stats={unifiedMultipliers=um}
            function ConchBlessing.getUnifiedMultiplierState() return state end
            local p=player(1)
            update(1)
            local held=table.concat(set,",")
            update(1)
            local again=#set
            p.copies=0
            update(1)
            return held, again, table.concat(set,",",4)''')
        held, again, removed = got
        self.assertEqual(held, "Damage=0.4,Tears=2,Range=2")
        self.assertEqual(again, 3)
        self.assertEqual(removed, "Damage-,Tears-,Range-")

    def test_a_homing_tears_wave_diffracts_round_a_wall_edge(self):
        # a wall jutting down from the top (x 320-360, y 40-240) hides a target
        # behind it (420, 200) from the shooter (100, 260); the plain wave stops
        # at the wall, a homing tear's wave bends round the wall's lower end
        def run(flags):
            return self.run_lua(f'''
                for row=1,5 do room.walls[row*20+8]=true end
                local p=player(1,520)
                p.Damage=1.4
                local hidden=target(420,200)
                local t=tear(p,100,260,10,0,10)
                t.TearFlags={flags}
                M.onFireTear(nil,t)
                update(60)
                return #hidden.struck+#hidden.taken, T.evidence().diffracted''')
        plain, made_plain = run(0)
        bent, made = run(4)
        self.assertEqual((plain, made_plain), (0, 0))
        self.assertEqual(bent, 1)
        self.assertGreater(made, 0)

    def test_a_flat_wall_met_at_an_angle_does_not_bend_the_wave(self):
        # shooting up-right toward the top wall: the fan's upper rays stop at
        # the wall, but a flat wall has no edge, so nothing diffracts
        got = self.run_lua('''
            local p=player(1,520)
            p.Damage=1.4
            local t=tear(p,200,140,8,-6,10)
            t.TearFlags=4
            M.onFireTear(nil,t)
            update(60)
            return T.evidence().diffracted, T.evidence().walled''')
        self.assertEqual(got[0], 0)
        self.assertGreater(got[1], 0)

    def test_a_homing_wave_bends_round_an_enemy_body(self):
        # an enemy (size 20) in the middle of the fan stops the rays that meet
        # it; the front bends round its sides into the shadow and strikes a
        # target hidden right behind it, while the plain wave passes through
        def run(flags):
            return self.run_lua(f'''
                local p=player(1,520)
                p.Damage=1.4
                local block=target(220,280,{{size=20}})
                local behind=target(300,280)
                local t=tear(p,100,280,10,0,10)
                t.TearFlags={flags}
                M.onFireTear(nil,t)
                update(60)
                return #behind.struck+#behind.taken, T.evidence().diffracted, T.evidence().bodyStops or 0,
                    #block.struck+#block.taken''')
        plain = run(0)
        bent = run(4)
        self.assertEqual((plain[0], plain[1], plain[2], plain[3]), (1, 0, 0, 1))
        self.assertEqual(bent[0], 1)
        self.assertGreater(bent[1], 0)
        self.assertGreater(bent[2], 0)
        self.assertEqual(bent[3], 1)

    def test_only_a_tear_that_becomes_a_wave_stays_silent(self):
        # every holder tear is muted at its init; a shot becomes a wave and
        # stays silent, a placed tear stays a tear and gets the tear sound back
        got = self.run_lua('''
            SoundEffect={SOUND_NULL=0,SOUND_TEARS_FIRE=153}
            local played={}
            function SFXManager() return {Play=function(_,id,v) played[#played+1]=id end} end
            local p=player(1)
            local function make(vx)
                local t=tear(p,100,280,vx,0,4)
                t.FrameCount=0
                function t:SetInitSound(id) self.initSound=id end
                M.onTearInit(nil,t)
                M.onFireTear(nil,t)
                return t
            end
            local shot=make(10)
            update(1)
            local afterShot=#played
            local placed=make(0)
            update(1)
            return shot.initSound, placed.initSound, afterShot, #played, played[1], T.evidence().unmuted''')
        shot_sound, placed_sound, after_shot, total, first, unmuted = got
        self.assertEqual((shot_sound, placed_sound), (0, 0))
        self.assertEqual(after_shot, 0)
        self.assertEqual((total, first, unmuted), (1, 153, 1))


    def test_a_fast_fire_rate_makes_each_wave_sound_quieter_when_enabled(self):
        # rateRef on: at 5 sounds a second each is sqrt(2.7 / 5) of the volume
        # (the stream stays as loud as at 2.7 a second); off, all the same
        def run(rate_ref, walk):
            return self.run_lua('''
                local played={}
                function SFXManager() return {Play=function(_,id,v,_,_,pitch) played[#played+1]={v,pitch} end} end
                Isaac.GetSoundIdByName=function() return 900 end
                M.data.rateRef=%s
                M.data.scaleWalk=%s
                local p=player(1)
                for i=1,12 do
                    local t=tear(p,100,280,10,0,4)
                    M.onFireTear(nil,t)
                    update(6)
                end
                local out={}
                for _,v in ipairs(played) do out[#out+1]=v[1]; out[#out+1]=v[2] end
                return table.concat(out, ",")''' % (rate_ref, walk))
        def parse(text):
            values = [float(v) for v in text.split(',')]
            return values[0::2], values[1::2]
        plain, _ = parse(run('nil', 'false'))
        quiet, _ = parse(run('2.7', 'false'))
        _, notes = parse(run('nil', 'true'))
        self.assertEqual(len(plain), 12)
        self.assertTrue(all(abs(v - plain[0]) < 1e-9 for v in plain))
        self.assertAlmostEqual(quiet[-1], plain[0] * (2.7 / 5) ** 0.5, delta=0.02)
        ratios = [round(12 * math.log2(n), 3) for n in notes]
        self.assertTrue(all(r in (0, 3, 5, 7, 10, 12) for r in ratios), ratios)
        self.assertTrue(all(a != b for a, b in zip(ratios, ratios[1:])), ratios)


    def test_waves_turn_through_eight_voices_so_none_is_cut_off(self):
        # the engine keeps one voice per sound, so a wave sound must not be
        # played again before it has finished: eight separate sounds in turn,
        # at most one every 3 updates, give each 24 updates (0.8 s)
        got = self.run_lua('''
            local played={}
            local frames={}
            function SFXManager() return {Play=function(_,id)
                played[#played+1]=id
                frames[#played]=Game():GetFrameCount()
            end} end
            Isaac.GetSoundIdByName=function(name)
                local n=tonumber(name:match("Conch Wave (%d)$"))
                return n and 900+n or (name=="Conch Wave" and 900 or -1)
            end
            local p=player(1)
            for i=1,40 do
                local t=tear(p,100,280,10,0,4)
                M.onFireTear(nil,t)
                update(1)
            end
            -- the shortest time between two plays of one voice
            local last, shortest = {}, 1e9
            for i,id in ipairs(played) do
                local f = frames[i]
                if last[id] then shortest = math.min(shortest, f - last[id]) end
                last[id] = f
            end
            local distinct = 0
            for _ in pairs(last) do distinct = distinct + 1 end
            return #played, distinct, shortest, played[1]''')
        plays, distinct, shortest, first = got
        self.assertGreaterEqual(plays, 10)
        self.assertEqual(distinct, 8)
        self.assertGreaterEqual(shortest, 24)
        self.assertNotEqual(first, 900)


class WaveDataTest(unittest.TestCase):
    def test_registry_row(self):
        items = (ROOT / 'scripts/conch_blessing_items.lua').read_text(encoding='utf-8')
        row = items[items.index('    WAVE = {'):items.index('    -- The twelve zodiac items')]
        self.assertIn('origin = { id = CollectibleType.COLLECTIBLE_LARYNX, type = "collectible" }', row)
        self.assertIn('flag = "positive"', row)
        self.assertIn('cache = "damage firedelay range weapon"', row)
        self.assertNotIn('stackable', row)

    def test_eid_says_repentogon_is_required(self):
        for lang, line in (('kr', 'REPENTOGON이 필요합니다!'), ('en', 'Requires REPENTOGON!'),
                           ('urimal', '덧붙임 도우미(REPENTOGON)가 있어야 합니다!')):
            text = (ROOT / f'scripts/locale/{lang}.lua').read_text(encoding='utf-8')
            block = text[text.index('        WAVE = {'):]
            block = block[:block.index('        },\n')]
            self.assertIn(line, block, lang)



if __name__ == '__main__':
    unittest.main()
