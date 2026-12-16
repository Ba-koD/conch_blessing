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
ModCallbacks={MC_POST_FIRE_TEAR=61,MC_POST_RENDER=2,MC_POST_LASER_INIT=47,MC_ENTITY_TAKE_DMG=11}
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

    def test_brimstone_band_keeps_hits_beyond_the_front_at_its_outer_corner(self):
        multi, full_hit = self.run_lua('''
            local p=player(1,60)
            p.has={[WeaponType.WEAPON_BRIMSTONE]=true}
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            local enemy=target(167,297,{size=8})
            local t=tear(p,100,280,10,0,10)
            t.TearFlags=TearFlags.TEAR_TRACTOR_BEAM
            M.onFireTear(nil,t)
            update(20)
            return T.evidence().multi, enemy.struck[1] or 0
        ''')
        self.assertGreater(multi, 0)
        self.assertAlmostEqual(full_hit, 10)

    def test_technology_strikes_near_and_far_alike(self):
        got = self.fire_with('p.has={[WeaponType.WEAPON_LASER]=true}', '{{150,280},{330,280}}')
        self.assertEqual((got[0], got[2]), (1, 1))
        self.assertAlmostEqual(got[1], 10.0)
        self.assertAlmostEqual(got[3], 10.0)

    def test_brimstone_and_technology_together(self):
        got = self.fire_with('p.has={[WeaponType.WEAPON_LASER]=true,[WeaponType.WEAPON_BRIMSTONE]=true}',
                             '{{150,280},{330,280}}')
        near_hits, near_damage, far_hits, far_damage = got[:4]
        self.assertGreater(near_hits, 1)
        self.assertGreater(far_hits, 1)
        self.assertAlmostEqual(near_damage, near_hits * 15)
        self.assertAlmostEqual(far_damage, far_hits * 15)

    def ring_shot(self, radius, items='', variant=2, targets='{}', damage=3.26):
        # a holder of Tech X fires a charged ring (a stub laser) of `radius`
        # from (140, 280) going right at 10 an update; returns the hits on each
        # target, the first one's damage, whether the laser went, the wave's
        # style and the rings counted, and each target's damage events
        return self.run_lua(f'''
            local p=player(1,520)
            p.has={{[WeaponType.WEAPON_TECH_X]=true}}
            local held={{{items}}}
            function p:HasCollectible(id) for _,i in ipairs(held) do if i==id then return true end end return false end
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            local list={{}}
            for _,pos in ipairs({targets}) do list[#list+1]=target(pos[1],pos[2]) end
            local ring=hashed({{Type=EntityType.ENTITY_LASER,Variant={variant},SubType=2,Position=Vector(140,280),
                Velocity=Vector(10,0),Radius={radius},CollisionDamage={damage},SpawnerEntity=p,InitSeed=7,data={{}},gone=false}})
            function ring:GetData() return self.data end
            function ring:ToLaser() return self end
            function ring:IsCircleLaser() return true end
            function ring:Remove() self.gone=true end
            lasers[#lasers+1]=ring
            update(1)
            local w=M.waves()[1]
            local style=w and w.style or "none"
            local out, last = {{}}, {{}}
            for i=1,#list do out[i], last[i] = {{}}, 0 end
            for _=1,60 do
                update(1)
                for i,e in ipairs(list) do
                    local count = #e.struck + #e.taken
                    for j=last[i]+1,count do
                        out[i][#out[i]+1] = {{ frame, e.struck[j] or e.taken[j-#e.struck] }}
                    end
                    last[i] = count
                end
            end
            return ring.gone, style, T.evidence().techRings, p.enabled[WeaponType.WEAPON_TECH_X],
                p.enabled[WeaponType.WEAPON_TEARS], out''')

    def test_tech_x_stays_and_its_ring_becomes_a_wave_of_its_size(self):
        # a third-charged ring (radius 33): a target 25 off its line is inside
        # the band it sweeps, one 55 off (its edge 45 off) is not, nothing
        # behind is struck
        got = self.ring_shot(33, targets='{{400,305},{400,335},{60,280}}')
        gone, style, rings, techx, tears, by_target = got
        self.assertEqual((gone, rings, techx, tears), (True, 1, True, False))
        self.assertEqual(style, 'sonic')
        self.assertGreaterEqual(len(by_target[1]), 2)
        self.assertEqual((len(by_target[2]), len(by_target[3])), (0, 0))
        self.assertTrue(all(0 < hit[2] <= 3.26 for hit in by_target[1].values()))
        # a full ring (radius 56) reaches the target 55 off too
        full = self.ring_shot(56, targets='{{400,305},{400,335},{60,280}}')
        self.assertEqual([len(full[5][i]) > 0 for i in range(1, 4)], [True, True, False])

    def test_tech_x_ring_layers_falloff_and_multihit_with_native_combo_damage(self):
        for items, damage, flat in (
            ('', 3.26, False),
            ('CollectibleType.COLLECTIBLE_BRIMSTONE', 3.26, False),
            ('CollectibleType.COLLECTIBLE_TECHNOLOGY', 3.26, True),
            ('CollectibleType.COLLECTIBLE_BRIMSTONE,CollectibleType.COLLECTIBLE_TECHNOLOGY', 4.89, True),
        ):
            with self.subTest(items=items):
                self.setUp()
                by_target = self.ring_shot(40, items=items, damage=damage, targets='{{265,280},{460,280},{460,360}}')[5]
                near, far, off = ([hits[i] for i in range(1, len(hits) + 1)]
                                  for hits in (by_target[1], by_target[2], by_target[3]))
                self.assertGreaterEqual(len(near), 2)
                self.assertGreaterEqual(len(far), 2)
                self.assertFalse(off)
                for hits in (near, far):
                    self.assertTrue(all(b[1] - a[1] >= 2 for a, b in zip(hits, hits[1:])))
                if flat:
                    for hit in near + far:
                        self.assertAlmostEqual(hit[2], damage)
                else:
                    self.assertGreater(min(hit[2] for hit in near), max(hit[2] for hit in far))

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
        self.assertEqual((brim[1], tech[1], both[1], red[1]),
                         ('sonic+brimstone', 'sonic+laser', 'sonic+brimstone+zap', 'sonic+brimstone'))

    def test_base_game_tear_becomes_a_wave_and_keeps_damage_source(self):
        got = self.run_lua('''
            Isaac.GetSoundIdByName=function() return 123 end
            SFXManager=function() return {Play=function() end} end
            local p=player(1,260)
            p.EnableWeaponType=nil
            local t=tear(p,100,280,10,0,10)
            t.ForceCollide=nil
            local a,b=target(150,280),target(300,280)
            local sources={}
            for i,e in ipairs({a,b}) do
                local take=e.TakeDamage
                function e:TakeDamage(d,flags,source)
                    sources[i]=source.Entity
                    take(self,d)
                end
            end
            for _,cb in ipairs(registered) do
                if cb.id==ModCallbacks.MC_POST_FIRE_TEAR then cb.fn(nil,t) end
            end
            update(50)
            return T.evidence().fired, T.evidence().forced, T.evidence().direct, #a.taken, #b.taken,
                a.taken[1], b.taken[1], sources[1]==t and sources[2]==t, t.gone, #errors''')
        self.assertEqual(tuple(got[:5]), (1, 0, 2, 1, 1))
        self.assertGreater(got[5], got[6])
        self.assertGreater(got[6], 0)
        self.assertEqual(tuple(got[7:]), (True, True, 0))

    def test_base_game_primary_lasers_become_waves_without_a_native_hit(self):
        for weapon, variant, subtype, tech, expected_style in (
            ('WEAPON_BRIMSTONE', 1, 0, False, 'sonic+brimstone'),
            ('WEAPON_LASER', 2, 0, True, 'sonic+laser'),
            ('WEAPON_BRIMSTONE', 9, 0, True, 'sonic+brimstone+zap'),
            ('WEAPON_TECH_X', 2, 2, False, 'sonic'),
        ):
            with self.subTest(weapon=weapon, variant=variant):
                self.setUp()
                got = self.run_lua(f'''
                    local p=player(1,520)
                    p.EnableWeaponType=nil
                    p.has={{[WeaponType.{weapon}]=true}}
                    local original=p.FireTear
                    function p:FireTear(pos,vel)
                        local t=original(self,pos,vel)
                        t.ForceCollide=nil
                        return t
                    end
                    function p:HasCollectible(id)
                        return {str(tech).lower()} and id==CollectibleType.COLLECTIBLE_TECHNOLOGY
                    end
                    local function beam(owner, parent, subtype)
                        local b=hashed({{Type=EntityType.ENTITY_LASER,Variant={variant},SubType=subtype,
                            Position=Vector(100,280),Velocity=Vector(10,0),AngleDegrees=0,
                            CollisionDamage=6,Radius=36,SpawnerEntity=owner,Parent=parent,InitSeed=11,Visible=true,data={{}}}})
                        function b:GetData() return self.data end
                        function b:ToLaser() return self end
                        function b:IsCircleLaser() return self.SubType==2 end
                        function b:Exists() return not self.gone end
                        function b:Remove() self.gone=true end
                        lasers[#lasers+1]=b
                        return b
                    end
                    local playerTwo=player(0,520)
                    local shot=beam(p,p,{subtype})
                    local nonHolder=beam(playerTwo,playerTwo,{subtype})
                    local unrelated=beam(p,shot,4)
                    local e=target(230,280)
                    local damage
                    for _,cb in ipairs(registered) do
                        if cb.id==ModCallbacks.MC_POST_LASER_INIT then
                            for _,entity in ipairs(lasers) do cb.fn(nil,entity) end
                        elseif cb.id==ModCallbacks.MC_ENTITY_TAKE_DMG then
                            damage=cb.fn
                        end
                    end
                    local hidden,blocked,others=not shot.Visible, damage(nil,e,6,0,EntityRef(shot))==false,
                        damage(nil,e,6,0,EntityRef(unrelated))==nil and damage(nil,e,6,0,EntityRef(nonHolder))==nil
                    update(1)
                    local wave=M.waves()[1]
                    local style,nativeBase,factor=wave.style,wave.base,wave.damageMultiplier
                    local released=damage(nil,e,6,0,EntityRef(shot))==nil
                    update(60)
                    return hidden,blocked,others,released,shot.gone,nonHolder.Visible,unrelated.Visible,
                        style,nativeBase,factor,#e.taken,e.taken[1],T.evidence().fired
                ''')
                self.assertEqual(tuple(got[:7]), (True,) * 7)
                self.assertEqual(tuple(got[7:10]), (expected_style, 6, None))
                self.assertGreater(got[10], 0)
                if tech:
                    self.assertAlmostEqual(got[11], 6)
                else:
                    self.assertGreater(got[11], 0)
                    self.assertLess(got[11], 6)
                self.assertEqual(got[12], 1)

    def test_another_items_attack_sends_one_wave_from_where_it_is_aimed(self):
        # Mjolnir's swing (docs/items/mjolnir.md): one fan from the holder toward
        # the swing, only for a Wave holder, carried by a hidden tear of theirs.
        got = self.run_lua('''
            local p=player(1,520)
            local none=player(0,520)
            local sent=M.fireFrom(p,Vector(100,280),Vector(10,0),5)
            local wave=M.waves()[1]
            local refused=M.fireFrom(none,Vector(100,280),Vector(10,0),5)
            local still=M.fireFrom(p,Vector(100,280),Vector(0,0),5)
            local e=target(170,280)
            update(30)
            return sent, wave~=nil and wave.ux, wave~=nil and wave.oy, refused, still, #M.waves()<=1, #e.struck==1,
                T.evidence().fired''')
        self.assertEqual(tuple(got[0:3]), (True, 1, 280))
        self.assertFalse(got[3])
        self.assertFalse(got[4])
        self.assertTrue(got[5])
        self.assertTrue(got[6])
        self.assertEqual(got[7], 1)

    def test_another_items_landing_sends_one_ring_wave_all_round(self):
        # Mjolnir's planted hammer (docs/items/mjolnir.md): a full ring of the
        # holder's reach from where it landed, only for a Wave holder.
        got = self.run_lua('''
            local p=player(1,520)
            local none=player(0,520)
            local sent=M.fireRing(p,Vector(200,280),5)
            local wave=M.waves()[1]
            local refused=M.fireRing(none,Vector(200,280),5)
            local left, right, above = target(140,280), target(260,280), target(200,220)
            update(30)
            return sent, wave~=nil and wave.half, wave~=nil and wave.ox, wave~=nil and wave.oy, refused,
                #left.struck, #right.struck, #above.struck, T.evidence().fired''')
        self.assertTrue(got[0])
        self.assertAlmostEqual(got[1], math.pi)
        self.assertEqual(tuple(got[2:4]), (200, 280))
        self.assertFalse(got[4])
        self.assertEqual(tuple(got[5:8]), (1, 1, 1))   # every side, once each
        self.assertEqual(got[8], 1)

    def test_another_items_wave_can_be_technologys_with_its_own_damage_and_freeze(self):
        # Mjolnir (user: "초당 내 데미지 절반으로 마비해줘. 마비 시간은 0.5초로 하고 기본
        # wave 발사되는것들은 tech 먹은 파동 기준으로해줘"): Technology's wave whatever
        # the holder has, a set damage, and each enemy struck frozen.
        got = self.run_lua('''
            local p=player(1,520)
            local function freezable(e) e.frozen={}; e.tints={}
                function e:AddFreeze(ref,n) self.frozen[#self.frozen+1]=n end
                function e:SetColor(c,n,priority) self.tints[#self.tints+1]={c,n,priority} end
                return e end
            local plainSent=M.fireRing(p,Vector(200,280),5)
            local plain=M.waves()[1]
            local near=freezable(target(260,280))
            update(30)
            local plainShare, plainFrozen = T.evidence().last[1].share, #near.frozen
            local sent=M.fireRing(p,Vector(200,280),6,{tech=true,damage=2,freeze=15,freezeColor='blue'})
            local wave=M.waves()[#M.waves()]
            local far=freezable(target(370,280))
            update(60)
            local shares, amounts = {}, {}
            for _,r in ipairs(T.evidence().last) do if r.frozen then shares[#shares+1]=r.share; amounts[#amounts+1]=r.amount end end
            return plainSent, plain.flat==nil, plain.style, plain.freeze==nil, plainFrozen==0, plainShare < 1,
                sent, wave.flat, wave.style, wave.base, wave.freeze, near.frozen[1], far.frozen[1], #far.frozen,
                shares[1], shares[2], amounts[1], amounts[2], wave.reach,
                #near.tints, near.tints[1] and near.tints[1][1], near.tints[1] and near.tints[1][2], #far.tints''')
        self.assertTrue(got[0])
        self.assertGreater(got[18], 200)          # the far target is well inside the reach
        self.assertEqual(tuple(got[1:3]), (True, 'sonic'))
        self.assertTrue(got[3])
        self.assertTrue(got[4])                   # the first plain ring froze nothing...
        self.assertTrue(got[5])                   # ...and fell off with distance
        self.assertTrue(got[6])
        self.assertEqual(tuple(got[7:11]), (True, 'sonic+laser', 2, 15))
        self.assertEqual(tuple(got[11:14]), (15, 15, 1))   # near and far, 15 updates each, once
        self.assertEqual(tuple(got[14:16]), (1.0, 1.0))    # no falloff, near or far
        self.assertEqual(tuple(got[16:18]), (2, 2))
        self.assertEqual(tuple(got[19:23]), (1, 'blue', 15, 1))   # tinted for the freeze's length, only by the freezing ring

    def test_brimstone_wall_prefers_its_sprite_and_falls_back_to_vanilla(self):
        script = '''
            local frames={}
            local draws={}
            function Sprite()
                local s={}
                function s:Load(path) self.path=path end
                function s:IsLoaded()
                    return not onlyVanilla or self.path~="gfx/effects/conch_wave_brimstone_wall.anm2"
                end
                function s:Play() end
                function s:SetFrame(name, n) frames[#frames+1]={name,n} end
                function s:Render() end
                function s:RenderLayer(id, pos)
                    draws[#draws+1]={self.path,id,self.Scale.X,self.Scale.Y,pos.X,pos.Y,self.Color.A}
                end
                return s
            end
            Color=function(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            Isaac.GetFrameCount=function() return frame*2 end
            Isaac.WorldToScreen=function(v) return Vector(v.X*0.65,v.Y*0.65) end
            local p=player(1,520)
            p.has={[WeaponType.WEAPON_BRIMSTONE]=true}
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            M.onFireTear(nil,tear(p,100,280,10,0,10))
            update(16)
            M.onRender()
            local widest=0
            for _,row in ipairs(draws) do widest=math.max(widest,row[3]*25.6) end
            return #draws,widest,draws[1][1],draws[1][2],draws[1][4],frames[1][1],frames[1][2]
            '''
        for fallback, path, layer, animation, frame in (
            (False, 'gfx/effects/conch_wave_brimstone_wall.anm2', 0, 'Wall', 4),
            (True, 'gfx/007.001_thick red laser.anm2', 1, 'LargeRedLaser', 0),
        ):
            with self.subTest(fallback=fallback):
                self.setUp()
                got = self.run_lua(f'onlyVanilla={str(fallback).lower()}\n' + script)
                self.assertGreater(got[0], 1)
                self.assertGreater(got[1], 23)
                self.assertEqual(got[2:4], (path, layer))
                self.assertGreater(got[4], 0)
                self.assertEqual(got[5:7], (animation, frame))

    def test_base_game_laser_can_finalize_after_init_without_dealing_damage_twice(self):
        got = self.run_lua('''
            local p=player(1,520)
            p.EnableWeaponType=nil
            p.has={[WeaponType.WEAPON_BRIMSTONE]=true}
            local laser=hashed({Type=EntityType.ENTITY_LASER,Variant=1,FrameCount=0,AngleDegrees=0,
                Position=Vector(100,280),CollisionDamage=0,SpawnerEntity=p,Visible=true,data={}})
            function laser:GetData() return self.data end
            function laser:ToLaser() return self end
            function laser:Exists() return not self.gone end
            function laser:Remove() self.gone=true end
            lasers[1]=laser
            M.onLaserInit(nil,laser)
            local visibleBefore=laser.Visible
            update(1)
            laser.SubType=0
            laser.CollisionDamage=7
            laser.FrameCount=1
            local source={Type=laser.Type, ToLaser=function() return laser end}
            local blocked
            for _,cb in ipairs(registered) do
                if cb.id==ModCallbacks.MC_ENTITY_TAKE_DMG then
                    blocked=cb.fn(nil,nil,7,0,EntityRef(source))==false
                end
            end
            update(1)
            local wave=M.waves()[1]
            return visibleBefore, blocked, laser.gone, T.evidence().fired, wave and wave.base
            ''')
        self.assertEqual(tuple(got), (True, True, True, 1, 7))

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

    def test_tractor_beams_wave_keeps_advancing_while_the_player_walks_back(self):
        travelled, speed, hits, damage = self.run_lua('''
            local p=player(1,520)
            p.Position=Vector(300,280)
            local enemy=target(405,280)
            local t=tear(p,300,280,10,0,10)
            t.TearFlags=TearFlags.TEAR_TRACTOR_BEAM
            M.onFireTear(nil,t)
            update(3)
            local wave=M.waves()[1]
            local before=wave.rays[1].x
            for i=1,12 do
                p.Position=Vector(300-wave.speed*i,280)
                update(1)
            end
            return wave.rays[1].x-before, wave.speed, #enemy.struck+#enemy.taken, enemy.struck[1] or 0
        ''')
        self.assertAlmostEqual(travelled, 12 * speed)
        self.assertEqual(hits, 1)
        self.assertAlmostEqual(damage, 10)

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

    def test_high_fire_keeps_impact_rings_at_separate_targets(self):
        busy_left, busy_right, quiet_left, quiet_right = self.run_lua('''
            local p=player(1,520)
            for i=1,36 do M.onFireTear(nil,tear(p,100,280,10,0)) end
            update(12)
            Sprite=function() return {Load=function() end, Play=function() end} end
            Color=function(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            KColor=Color
            Isaac.GetFrameCount=function() return frame end
            Isaac.WorldToScreen=function(v) return v end
            local drawingRings=false
            for i=1,100 do
                local name,draw=debug.getupvalue(M.onRender,i)
                if name=="drawRings" then
                    for j=1,30 do
                        local key,buffer=debug.getupvalue(draw,j)
                        if key=="rings" then
                            buffer.first,buffer.count=1,12
                            for k=1,12 do
                                buffer[k]={x=k%2==0 and 180 or 300,y=280,born=frame,style="sonic",size=1}
                            end
                            break
                        end
                    end
                    debug.setupvalue(M.onRender,i,function(...)
                        drawingRings=true
                        draw(...)
                        drawingRings=false
                    end)
                    break
                end
            end
            local left,right
            Isaac.DrawLine=function(a)
                if drawingRings then
                    if a.X<240 then left=left+1 else right=right+1 end
                end
            end
            local function draw(budget)
                M.lineBudget=budget
                left,right=0,0
                M.onRender()
                return left,right
            end
            local a,b=draw(600)
            return a,b,draw(6000)
        ''')
        self.assertGreater(busy_left, 0)
        self.assertGreater(busy_right, 0)
        self.assertLess(busy_left, quiet_left * 0.5)
        self.assertLess(busy_right, quiet_right * 0.5)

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

    def test_continuum_hits_the_same_enemy_once_per_pass(self):
        first, later, frames, damage = self.run_lua('''
            local p=player(1,2300)
            p.Damage=0 -- keep the fan from wrapping vertically in this horizontal loop
            local e=target(220,280)
            local t=tear(p,100,280,10,0,10)
            t.TearFlags=TearFlags.TEAR_CONTINUUM
            M.onFireTear(nil,t)
            update(265)
            local when, amounts = {}, {}
            for i, hit in ipairs(T.evidence().last) do
                when[i], amounts[i] = hit.frame, hit.amount
            end
            return #e.struck, #e.taken, when, amounts''')
        self.assertEqual((first, later), (1, 2))
        self.assertEqual(len(frames), 3)
        self.assertTrue(all(95 <= frames[i + 1] - frames[i] <= 110 for i in (1, 2)))
        self.assertGreater(damage[1], damage[2])
        self.assertGreater(damage[2], damage[3])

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

    def test_a_homing_wave_always_pierces_monsters_without_stopping_rays(self):
        # user invariant (2026-12-15): waves strictly pierce monsters and non-wall
        # obstacles; only walls stop, bounce or diffract them. Neither plain nor
        # homing waves kill rays on enemy bodies, so Brimstone + Spoon Bender keeps
        # its full multi-hit band and the visual line never erases on monsters.
        for flags in (0, 4):
            self.setUp()
            got = self.run_lua(f'''
                local p=player(1,520)
                p.Damage=1.4
                local block=target(220,280,{{size=20}})
                local behind=target(300,280)
                local t=tear(p,100,280,10,0,10)
                t.TearFlags={flags}
                M.onFireTear(nil,t)
                update(1)
                local w=M.waves()[1]
                update(25)
                local dead=0
                for _,r in ipairs(w.rays) do if r.dead then dead=dead+1 end end
                update(35)
                return #block.struck+#block.taken, #behind.struck+#behind.taken, dead, T.evidence().diffracted''')
            self.assertEqual(got, (1, 1, 0, 0), f'flags={flags} stopped rays on monster')

        # Brimstone + Spoon Bender keeps full multi-hit ticks on monsters
        self.setUp()
        hits = self.run_lua('''
            local p=player(1,520)
            p.Damage=3.5
            p.has={[WeaponType.WEAPON_BRIMSTONE]=true}
            function p:HasCollectible(id) return id==CollectibleType.COLLECTIBLE_BRIMSTONE end
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            local block=target(220,280,{size=20})
            local t=tear(p,100,280,10,0,10)
            t.TearFlags=TearFlags.TEAR_HOMING
            M.onFireTear(nil,t)
            update(60)
            return #block.struck+#block.taken''')
        self.assertGreaterEqual(hits, 4)

    def test_walls_stop_only_rays_that_hit_them_not_the_whole_wave(self):
        # Tiny Planet near the left wall: rays behind stop at the left wall,
        # while forward rays keep traveling and strike the enemy ahead
        ahead_hit, spent_at = self.run_lua('''
            local p=player(1,520)
            local ahead=target(300,280,{size=13})
            local t=tear(p,60,280,10,0,10)
            t.TearFlags=TearFlags.TEAR_ORBIT
            M.onFireTear(nil,t)
            update(60)
            return #ahead.struck, T.evidence().spentAt or -1''')
        self.assertEqual(ahead_hit, 1)
        self.assertGreater(spent_at, 400)

        # plain fan grazing a wall edge: center hits wall, outer rays still hit past it
        self.setUp()
        past_hit = self.run_lua('''
            for row=1,5 do room.walls[row*20+8]=true end
            local p=player(1,520)
            p.Damage=5
            local past=target(420,275,{size=13})
            local t=tear(p,100,220,10,0,10)
            M.onFireTear(nil,t)
            update(60)
            return #past.struck''')
        self.assertEqual(past_hit, 1)

    def test_homing_wave_diffracts_when_center_meets_a_wall_or_pillar(self):
        # walledCore must not kill a diffracting wave whose outer rays pass clear
        hidden_hit, diffracted, wall_ended = self.run_lua('''
            for row=1,5 do room.walls[row*20+8]=true end
            local p=player(1,520)
            p.Damage=5
            local hidden=target(420,200)
            local t=tear(p,100,220,10,0,10)
            t.TearFlags=TearFlags.TEAR_HOMING
            M.onFireTear(nil,t)
            update(60)
            return #hidden.struck+#hidden.taken, T.evidence().diffracted, T.evidence().wallEnded or 0''')
        self.assertEqual((hidden_hit, wall_ended), (1, 0))
        self.assertGreater(diffracted, 0)

        self.setUp()
        pillar_hit, pillar_diff, pillar_edges = self.run_lua('''
            room.walls[7*20+6]=true
            local p=player(1,520)
            p.Damage=5
            local hidden=target(340,300)
            local t=tear(p,100,300,10,0,10)
            t.TearFlags=TearFlags.TEAR_HOMING
            M.onFireTear(nil,t)
            update(60)
            return #hidden.struck+#hidden.taken, T.evidence().diffracted, T.evidence().edges or 0''')
        self.assertEqual((pillar_hit, pillar_edges), (1, 2))
        self.assertGreater(pillar_diff, 0)

    def test_homing_wave_diffracts_round_l_room_inner_corners_without_flat_wall_false_positives(self):
        for sx, sy, vx, vy, hx, hy in (
            (300, 120, 0, 10, 420, 280),
            (460, 260, -10, 0, 280, 140),
            (210, 170, 7.7, 6.4, 420, 260),
            (430, 320, -7.7, -6.4, 280, 140),
        ):
            self.setUp()
            hit, diffracted = self.run_lua(f'''
                for row=0,5 do for col=8,19 do room.walls[row*20+col]=true end end
                local p=player(1,520)
                p.Damage=5
                local hidden=target({hx},{hy})
                local t=tear(p,{sx},{sy},{vx},{vy},10)
                t.TearFlags=TearFlags.TEAR_HOMING
                M.onFireTear(nil,t)
                update(60)
                return #hidden.struck+#hidden.taken, T.evidence().diffracted''')
            self.assertEqual(hit, 1, f'L-room ({sx},{sy})->({vx},{vy}) missed hidden target')
            self.assertGreater(diffracted, 0)

        # flat outer walls and corners never diffract at any angle
        for deg in range(0, 360, 30):
            self.setUp()
            rad = math.radians(deg)
            diffracted = self.run_lua(f'''
                local p=player(1,520)
                p.Damage=5
                local t=tear(p,200,140,{math.cos(rad)*10},{math.sin(rad)*10},10)
                t.TearFlags=TearFlags.TEAR_HOMING
                M.onFireTear(nil,t)
                update(60)
                return T.evidence().diffracted''')
            self.assertEqual(diffracted, 0, f'flat wall false positive at deg={deg}')

    def test_tech_x_ring_wave_diffracts_round_a_wall_corner(self):
        # parallel Tech X ring rays resolve sign by position, not direction cross-product
        hidden_hit, diffracted, edges = self.run_lua('''
            for row=1,5 do room.walls[row*20+8]=true end
            local p=player(1,520)
            p.Damage=3.5
            p.has={[WeaponType.WEAPON_TECH_X]=true}
            function p:HasCollectible(id) return id==CollectibleType.COLLECTIBLE_TECH_X end
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            local hidden=target(400,200,{size=13})
            local t=tear(p,100,260,10,0,10)
            t.TearFlags=TearFlags.TEAR_HOMING
            M.onFireTear(nil,t)
            update(60)
            return #hidden.struck+#hidden.taken, T.evidence().diffracted, T.evidence().edges or 0''')
        self.assertGreaterEqual(hidden_hit, 1)
        self.assertGreaterEqual(edges, 1)
        self.assertGreater(diffracted, 0)

    def test_tractor_beam_keeps_rubber_cement_bounce_and_continuum_wrap(self):
        behind_hit, bounced = self.run_lua('''
            local p=player(1,520)
            p.Position=Vector(700,280)
            local behind=target(580,280,{size=13})
            local t=tear(p,700,280,10,0,10)
            t.TearFlags=TearFlags.TEAR_TRACTOR_BEAM | TearFlags.TEAR_BOUNCE
            M.onFireTear(nil,t)
            update(60)
            return #behind.struck+#behind.taken, T.evidence().bounced''')
        self.assertEqual(behind_hit, 1)
        self.assertEqual(bounced, 1)

        self.setUp()
        opp_hit, wrapped = self.run_lua('''
            local p=player(1,520)
            p.Position=Vector(700,280)
            local opp=target(120,280,{size=13})
            local t=tear(p,700,280,10,0,10)
            t.TearFlags=TearFlags.TEAR_TRACTOR_BEAM | TearFlags.TEAR_CONTINUUM
            M.onFireTear(nil,t)
            update(80)
            return #opp.struck+#opp.taken, T.evidence().wrapped''')
        self.assertEqual(opp_hit, 1)
        self.assertEqual(wrapped, 1)

    def test_tech_x_tech_zero_disk_follows_continuum_bounce_and_my_reflection(self):
        for flag, tx, sx, rng in (
            ('TearFlags.TEAR_LASER | TearFlags.TEAR_CONTINUUM', 120, 700, 520),
            ('TearFlags.TEAR_LASER | TearFlags.TEAR_BOUNCE', 480, 560, 520),
            ('TearFlags.TEAR_LASER | TearFlags.TEAR_BOOMERANG', 260, 100, 260),
        ):
            self.setUp()
            direct, disk_hits = self.run_lua(f'''
                local p=player(1,{rng})
                p.Position=Vector({sx},280)
                p.has={{[WeaponType.WEAPON_TECH_X]=true}}
                function p:HasCollectible(id) return id==CollectibleType.COLLECTIBLE_TECH_X end
                M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
                local e=target({tx},280,{{size=13}})
                local t=tear(p,{sx},280,10,0,10)
                t.TearFlags={flag}
                M.onFireTear(nil,t)
                update(90)
                return #e.struck, T.evidence().diskHits''')
            self.assertEqual(direct, 1, f'flag={flag} missed direct hit')
            self.assertGreater(disk_hits, 0, f'flag={flag} lost Tech Zero disk field')

    def test_tiny_planet_continuum_tech_zero_limits_long_fill_without_losing_currents(self):
        waves_n, drawn, max_len = self.run_lua('''
            local p=player(1,520)
            p.Position=Vector(680,240)
            for i=1,10 do
                local c=tear(p,680,240,10,0,10)
                c.TearFlags=TearFlags.TEAR_ORBIT | TearFlags.TEAR_CONTINUUM | TearFlags.TEAR_LASER
                M.onFireTear(nil,c)
                update(5)
            end
            local drawn, maxLen, longFill = 0, 0, 0
            local fake={Load=function() end, Play=function() end, Render=function() end}
            Sprite=function() return fake end
            Color=function(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            KColor=function(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            Isaac.GetFrameCount=function() return 100 end
            Isaac.WorldToScreen=function(v) return Vector(v.X,v.Y) end
            Isaac.DrawLine=function(u,v,_,_,width)
                drawn=drawn+1
                local dx,dy=v.X-u.X, v.Y-u.Y
                local l=math.sqrt(dx*dx+dy*dy)
                if l>maxLen then maxLen=l end
                if width==10 and l>160 then longFill=longFill+1 end
            end
            M.onRender()
            assert(longFill==0, "long opaque fill crossed a wrapped band")
            return #M.waves(), drawn, maxLen''')
        self.assertGreaterEqual(waves_n, 8)
        self.assertLess(max_len, 220)
        self.assertGreater(drawn, 100)

    def test_a_long_continuum_ring_does_not_draw_across_the_wrap_seam(self):
        arc_segments, longest = self.run_lua('''
            function room:GetTopLeftPos() return Vector(60,140) end
            function room:GetBottomRightPos() return Vector(580,420) end
            local p=player(1,1900)
            p.Position=Vector(320,280)
            local t=tear(p,320,280,10,0)
            t.TearFlags=TearFlags.TEAR_ORBIT | TearFlags.TEAR_CONTINUUM
            M.onFireTear(nil,t)
            update(175)
            Sprite=function() return {Load=function() end, Play=function() end} end
            Color=function(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            KColor=Color
            Isaac.GetFrameCount=function() return frame end
            Isaac.WorldToScreen=function(v) return v end
            M.lineBudget=200
            local count,longest=0,0
            Isaac.DrawLine=function(a,b)
                local length=math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2)
                if length>0 then count=count+1 end
                longest=math.max(longest,length)
            end
            M.onRender()
            return count,longest
        ''')
        self.assertGreater(arc_segments, 20)
        self.assertLess(longest, 160)

    def test_zero_crowding_preserves_two_local_currents_and_an_isolated_one(self):
        newest, second, older, remote, near_fill, far_fill = self.run_lua('''
            local function wave(x,y,born)
                local first={x=x,y=y}
                local second={x=x+24,y=y}
                local front={r=0,travel=200,speed=0,born=born,style="sonic",renderStyle="sonic+quiet",
                    rays={first,{x=x,y=y+9}},field={r=0,rays={second,{x=x+24,y=y+9}}}}
                table.insert(M.waves(),front)
            end
            wave(80,3,1)
            wave(80,22,2)
            wave(80,41,3)
            wave(400,22,4)
            Sprite=function() return {Load=function() end, Play=function() end} end
            Color=function(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            KColor=Color
            Isaac.GetFrameCount=function() return frame end
            Isaac.WorldToScreen=function(v) return v end
            local newest,second,older,remote,nearFill,farFill=0,0,0,0,0,0
            Isaac.DrawLine=function(a,b,c,_,width)
                if width==10 then
                    if a.X>300 then farFill=math.max(farFill,c.A) else nearFill=math.max(nearFill,c.A) end
                elseif width==1 then
                    if a.X>300 then remote=math.max(remote,c.A)
                    elseif (a.Y+b.Y)/2>37 then newest=math.max(newest,c.A)
                    elseif (a.Y+b.Y)/2>18 then second=math.max(second,c.A)
                    else older=math.max(older,c.A) end
                end
            end
            M.onRender()
            return newest,second,older,remote,nearFill,farFill
        ''')
        self.assertGreaterEqual(newest, 0.6)
        self.assertGreaterEqual(second, 0.4)
        self.assertGreater(older, 0.1)
        self.assertLess(older, 0.4)
        self.assertGreaterEqual(remote, 0.6)
        self.assertLess(near_fill, far_fill)
        self.assertAlmostEqual(far_fill, 0.1)

    def test_zero_high_fire_keeps_a_thin_connection_for_each_old_current(self):
        traces, faintest, brightest, second, newest = self.run_lua('''
            for i=1,24 do
                local y=64+i
                table.insert(M.waves(),{r=0,travel=200,speed=0,born=i,style="sonic",
                    renderStyle="sonic+quiet",rays={{x=160,y=y}},field={r=0,rays={{x=120,y=y}}}})
            end
            M.lineBudget=200
            Sprite=function() return {Load=function() end, Play=function() end} end
            Color=function(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            KColor=Color
            Isaac.GetFrameCount=function() return frame end
            Isaac.WorldToScreen=function(v) return v end
            local traces,faintest,brightest,second,newest=0,1,0,0,0
            Isaac.DrawLine=function(a,b,c,_,width)
                if a.X~=160 then return end
                if b.X==120 and a.Y==b.Y and a.Y<=85 and width==1 then
                    traces=traces+1
                    faintest=math.min(faintest,c.A)
                    brightest=math.max(brightest,c.A)
                elseif width==2 and a.Y==87 then
                    second=math.max(second,c.A)
                elseif width==2 and a.Y==88 then
                    newest=math.max(newest,c.A)
                end
            end
            M.onRender()
            return traces,faintest,brightest,second,newest
        ''')
        self.assertEqual(traces, 21)
        self.assertGreater(faintest, 0)
        self.assertLess(brightest, 0.1)
        self.assertGreaterEqual(second, 0.3)
        self.assertGreaterEqual(newest, 0.4)

    def test_zero_crowding_dims_old_wrapped_crests_instead_of_the_opening_wave(self):
        early, early_plain, late, late_plain = self.run_lua('''
            function room:GetTopLeftPos() return Vector(60,140) end
            function room:GetBottomRightPos() return Vector(580,420) end
            local p=player(1,1560)
            p.Position=Vector(320,280)
            local drawingFront,amount=false,0
            for i=1,100 do
                local key, draw=debug.getupvalue(M.onRender,i)
                if key=="drawFront" then
                    debug.setupvalue(M.onRender,i,function(...)
                        drawingFront=true
                        draw(...)
                        drawingFront=false
                    end)
                    break
                end
            end
            Sprite=function() return {Load=function() end, Play=function() end} end
            Color=function(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            KColor=Color
            Isaac.GetFrameCount=function() return frame end
            Isaac.WorldToScreen=function(v) return v end
            Isaac.DrawLine=function(a,b,c,_,width)
                local x,y=(a.X+b.X)/2,(a.Y+b.Y)/2
                if drawingFront and (x-320)^2+(y-280)^2<70^2 then
                    amount=amount+width*c.A*((a.X-b.X)^2+(a.Y-b.Y)^2)^0.5
                end
            end
            local function compare()
                amount=0
                M.onRender()
                local adjusted=amount
                local fields={}
                for i,w in ipairs(M.waves()) do
                    fields[i],w.field,w.zero=w.field,nil,false
                end
                amount=0
                M.onRender()
                for i,w in ipairs(M.waves()) do w.field,w.zero=fields[i],true end
                return adjusted,amount
            end
            local early,earlyPlain
            for i=1,190 do
                if i%5==1 then
                    local t=tear(p,320,280,10,0)
                    t.TearFlags=TearFlags.TEAR_ORBIT | TearFlags.TEAR_CONTINUUM | TearFlags.TEAR_LASER
                    M.onFireTear(nil,t)
                end
                update(1)
                if i==24 then early,earlyPlain=compare() end
            end
            return early,earlyPlain,compare()
        ''')
        self.assertGreater(early, 0)
        self.assertAlmostEqual(early, early_plain)
        self.assertGreater(late, 0)
        self.assertLess(late, late_plain * 0.5)

    def test_zero_renderer_cuts_equal_passes_that_wrapped_on_different_axes(self):
        same_pass_other_side, same_side = self.run_lua('''
            local older={rays={{x=110,y=100,wraps=1,wrapX=1}}}
            local ray={x=130,y=120,wraps=1,wrapY=1}
            table.insert(M.waves(),{r=0,travel=200,speed=0,born=5,style="sonic",
                renderStyle="sonic+quiet",rays={ray},field=older})
            Sprite=function() return {Load=function() end, Play=function() end} end
            Color=function(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            KColor=Color
            Isaac.GetFrameCount=function() return frame end
            Isaac.WorldToScreen=function(v) return v end
            local lines=0
            Isaac.DrawLine=function(a,b)
                if a.X~=b.X or a.Y~=b.Y then lines=lines+1 end
            end
            M.onRender()
            local cut=lines
            ray.wrapX,ray.wrapY=1,nil
            frame=frame+1
            M.onRender()
            return cut,lines-cut
        ''')
        self.assertEqual(same_pass_other_side, 0)
        self.assertGreater(same_side, 0)

    def test_zero_renderer_skips_offscreen_strokes_but_keeps_the_screen_edge(self):
        outside, at_edge, transitioning = self.run_lua('''
            local older={rays={{x=900,y=100}}}
            local ray={x=940,y=120}
            table.insert(M.waves(),{r=0,travel=200,speed=0,born=5,style="sonic",
                renderStyle="sonic+quiet",rays={ray},field=older})
            Sprite=function() return {Load=function() end, Play=function() end} end
            Color=function(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            KColor=Color
            Isaac.GetFrameCount=function() return frame end
            Isaac.GetScreenWidth=function() return 480 end
            Isaac.GetScreenHeight=function() return 270 end
            Isaac.WorldToScreen=function(v) return v end
            local lines
            Isaac.DrawLine=function(a,b)
                if a.X~=b.X or a.Y~=b.Y then lines=lines+1 end
            end
            local function draw()
                frame=frame+1
                lines=0
                M.onRender()
                return lines
            end
            local outside=draw()
            older.rays[1].x,ray.x=460,520
            local atEdge=draw()
            RoomTransition={GetTransitionMode=function() return 1 end}
            older.rays[1].x,ray.x=900,940
            return outside,atEdge,draw()
        ''')
        self.assertEqual(outside, 0)
        self.assertGreater(at_edge, 0)
        self.assertGreater(transitioning, 0)

    def test_brimstone_and_my_reflection_do_not_duplicate_followups_at_turn(self):
        gaps_ok = self.run_lua('''
            local p=player(1,260)
            p.Damage=3.5
            p.has={[WeaponType.WEAPON_BRIMSTONE]=true}
            function p:HasCollectible(id) return id==CollectibleType.COLLECTIBLE_BRIMSTONE end
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            local edge=target(355,280,{size=13})
            local frames={}
            local orig=edge.TakeDamage
            function edge:TakeDamage(a,f,s,c)
                frames[#frames+1]=frame
                return orig(self,a,f,s,c)
            end
            local origFC=nil
            local t=tear(p,100,280,10,0,10)
            t.TearFlags=TearFlags.TEAR_BOOMERANG
            local fc=t.ForceCollide
            function t:ForceCollide(e,low)
                if e==edge then frames[#frames+1]=frame end
                return fc(self,e,low)
            end
            M.onFireTear(nil,t)
            update(60)
            for i=2,#frames do
                if frames[i]-frames[i-1]==0 then return false end
            end
            return #frames >= 4''')
        self.assertTrue(gaps_ok)

    def test_brimstone_and_continuum_keeps_interval_multi_hits_across_wraps(self):
        # Tiny Planet + Brimstone + Continuum: keeps interval ticks across wrap boundaries
        direct, taken, multi = self.run_lua('''
            local p=player(1,1600)
            p.Damage=3.5
            p.Position=Vector(700,280)
            p.has={[WeaponType.WEAPON_BRIMSTONE]=true}
            function p:HasCollectible(id) return id==CollectibleType.COLLECTIBLE_BRIMSTONE end
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            local e=target(120,280,{size=15})
            local t=tear(p,700,280,10,0,10)
            t.TearFlags=TearFlags.TEAR_ORBIT | TearFlags.TEAR_CONTINUUM
            M.onFireTear(nil,t)
            update(150)
            return #e.struck, #e.taken, T.evidence().multi''')
        self.assertEqual(direct, 1)
        self.assertGreaterEqual(taken, 3)
        self.assertGreaterEqual(multi, 3)

        # Standard fan with Brimstone + Continuum hitting an enemy right on the wrap edge
        # and hitting again when wrapping around a second time
        self.setUp()
        hits_all, multi2 = self.run_lua('''
            local p=player(1,1800)
            p.Damage=3.5
            p.Position=Vector(680,280)
            p.has={[WeaponType.WEAPON_BRIMSTONE]=true}
            function p:HasCollectible(id) return id==CollectibleType.COLLECTIBLE_BRIMSTONE end
            M.onEvaluateCache(nil,p,CacheFlag.CACHE_WEAPON)
            local e=target(840,280,{size=15})
            local t=tear(p,680,280,10,0,10)
            t.TearFlags=TearFlags.TEAR_CONTINUUM
            M.onFireTear(nil,t)
            update(220)
            return #e.struck + #e.taken, T.evidence().multi''')
        self.assertGreaterEqual(hits_all, 6)
        self.assertGreaterEqual(multi2, 5)

    def test_my_reflection_turns_back_from_the_far_wall_when_range_exceeds_room(self):
        # with Wave's x2 range + My Reflection's range bonus, the whole front
        # reaches the far wall before `travel`; it must turn back from that wall
        # and strike the target a second time (weaker on the return)
        hits, out_dmg, back_dmg, turned = self.run_lua('''
            local p=player(1,900)
            p.Damage=3.5
            local e=target(240,280,{size=13})
            local t=tear(p,100,280,10,0,10)
            t.TearFlags=TearFlags.TEAR_BOOMERANG
            M.onFireTear(nil,t)
            update(180)
            local a = e.struck[1] or 0
            local b = e.taken[1] or e.struck[2] or 0
            return #e.struck + #e.taken, a, b, T.evidence().turned''')
        self.assertEqual((hits, turned), (2, 1))
        self.assertGreater(out_dmg, back_dmg)
        self.assertGreater(back_dmg, 0)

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
        start = items.index('    WAVE = {')  # this row only, not the rows appended after it
        row = items[start:items.index('\n    },\n', start)]
        self.assertIn('origin = { id = CollectibleType.COLLECTIBLE_LARYNX, type = "collectible" }', row)
        self.assertIn('flag = "positive"', row)
        self.assertIn('cache = "damage firedelay range weapon"', row)
        self.assertNotIn('stackable', row)

    def test_eid_describes_repentogon_collision_effects_as_optional(self):
        for lang, line in (('kr', 'REPENTOGON 사용 시'), ('en', 'With REPENTOGON'),
                           ('urimal', '덧붙임 도우미(REPENTOGON)를 쓰면')):
            text = (ROOT / f'scripts/locale/{lang}.lua').read_text(encoding='utf-8')
            block = text[text.index('        WAVE = {'):]
            block = block[:block.index('        },\n')]
            self.assertIn(line, block, lang)
            self.assertNotIn('{{Warning}}', block, lang)

    def test_brimstone_wall_frames_repeat_without_a_transparent_seam(self):
        from xml.etree import ElementTree
        from PIL import Image

        effects = ROOT / 'resources/gfx/effects'
        xml = ElementTree.parse(effects / 'conch_wave_brimstone_wall.anm2')
        wall = xml.find('.//Animation[@Name="Wall"]')
        frames = wall.findall('.//LayerAnimation[@LayerId="0"]/Frame')
        self.assertEqual(sum(int(frame.get('Delay')) for frame in frames), int(wall.get('FrameNum')))
        self.assertEqual(wall.get('FrameNum'), '12')
        pixels = xml.find('.//Spritesheet').get('Path')
        with Image.open(effects / pixels) as sheet:
            self.assertEqual(sheet.size, (32 * len(frames), 64))
            for frame in frames:
                x = int(frame.get('XCrop'))
                self.assertEqual(sheet.crop((x, 0, x + 32, 1)).tobytes(),
                                 sheet.crop((x, 63, x + 32, 64)).tobytes())
                self.assertEqual(sheet.getpixel((x + 16, 0))[3], 255)



if __name__ == '__main__':
    unittest.main()
