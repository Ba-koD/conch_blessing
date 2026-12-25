"""약탈 (Plunder) through its shipped Lua: the user's design (2026-12-02) is
Steam Sale's negative answer. Shops stay as they are. A coin price the holder
cannot pay takes every coin they have and brings Greed with health the coins
short times their DPS times the item's quality, at least 1 (2026-12-03); a heart deal that would leave them less health than its price is not paid and
brings the Fallen (one for at most one heart, two above) or Satan, 66 times their
DPS in health for a two-heart deal; winning hands the pickup over at once, and nothing the fight's enemies
spawn as a pickup ever appears. Covers the rules, the fight's start, lock, win
and hand-over, the stopped drops, the room flag, the EID line and the registry
and text. These are Lua regressions with doubles, not proof of engine
behaviour (`cb test plunder`).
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
function ConchBlessingRequire(name)
    if not cache[name] then cache[name]=load(loadsource(name),name)() end
    return cache[name]
end
local V={}
V.__index=V
Vector=setmetatable({},{__call=function(_,x,y) return setmetatable({X=x,Y=y},V) end})
V.__add=function(a,b) return Vector(a.X+b.X,a.Y+b.Y) end
V.__sub=function(a,b) return Vector(a.X-b.X,a.Y-b.Y) end
V.__mul=function(a,b) if type(a)=='number' then return Vector(b.X*a,b.Y*a) end return Vector(a.X*b,a.Y*b) end
function V:Length() return math.sqrt(self.X*self.X+self.Y*self.Y) end
function V:Resized(n) local l=self:Length(); return Vector(self.X/l*n,self.Y/l*n) end
function V:Distance(o) return (self-o):Length() end
Vector.Zero=Vector(0,0)
EntityType={ENTITY_GREED=50,ENTITY_FALLEN=81,ENTITY_PICKUP=5,ENTITY_EFFECT=1000}
PickupVariant={PICKUP_COLLECTIBLE=100,PICKUP_HEART=10}
PickupPrice={PRICE_ONE_HEART=-1,PRICE_TWO_HEARTS=-2,PRICE_THREE_SOULHEARTS=-3,PRICE_ONE_HEART_AND_TWO_SOULHEARTS=-4,
    PRICE_SPIKES=-5,PRICE_SOUL=-6,PRICE_ONE_SOUL_HEART=-7,PRICE_TWO_SOUL_HEARTS=-8,PRICE_ONE_HEART_AND_ONE_SOUL_HEART=-9,
    PRICE_FREE=-1000}
DoorSlot={NUM_DOOR_SLOTS=8}
EntityFlag={FLAG_NO_REWARD=1<<42}
RoomDescriptor={FLAG_NO_REWARD=1<<7}
desc={Flags=1}
level={}
function level:GetCurrentRoomIndex() return 84 end
function level:GetRoomByIdx(i) return i==84 and desc or nil end
PLUNDER=900
errors={}
ConchBlessing={printDebug=function() end, printError=function(m) errors[#errors+1]=m end,
    Locale={text=function(path,...) return path..':'..table.concat({...},'|') end}}
function GetPtrHash(e) return e end
function EntityPtr(e) return {Ref=e} end
-- the room
room={clear=true,closed=0,center=Vector(320,280)}
function room:GetCenterPos() return self.center end
function room:GetTopLeftPos() return Vector(60,140) end
function room:GetBottomRightPos() return Vector(580,420) end
function room:SetClear(v) self.clear=v end
function room:IsClear() return self.clear end
function room:GetDoor(slot) if slot<4 then return {Close=function() room.closed=room.closed+1 end} end end
function room:GetClampedPosition(p) return p end
-- a 15x9 grid of paths; the engine's statue marks a cell 2000
room.paths={}
function room:GetGridSize() return 135 end
function room:GetGridPath(i) return self.paths[i] or 0 end
function room:SetGridPath(i,v) self.paths[i]=v end
function room:GetGridEntity(i) return nil end
spawned={}
frame=100
effects={}
sounds={}
function Color(r,g,b,a,ro,go,bo) return {R=r,G=g,B=b,A=a or 1,RO=ro or 0,GO=go or 0,BO=bo or 0} end
EntityCollisionClass={ENTCOLL_NONE=0}
EntityGridCollisionClass={GRIDCOLL_NONE=0}
EffectVariant={POOF01=15,CHAIN_GIB=163}
SoundEffect={SOUND_SUMMON_POOF=286,SOUND_KEY_DROP0=59,SOUND_CHAIN_BREAK=504,SOUND_UNLOCK00=156}
function SFXManager() return {Play=function(_,id) sounds[#sounds+1]=id end} end
function Game() return {GetRoom=function() return room end, GetLevel=function() return level end,
    GetFrameCount=function() return frame end,
    Spawn=function(_,t,v,pos,vel,spawner,sub,seed)
        local npc={Type=t,Variant=v,Position=pos,MaxHitPoints=100,HitPoints=100,seed=seed,dead=false,data={},
            EntityCollisionClass=4,GridCollisionClass=5,SpriteOffset=Vector(0,0),Velocity=Vector(0,0)}
        function npc:ToNPC() return self end
        function npc:GetData() return self.data end
        function npc:AddEntityFlags(f) self.flags=(self.flags or 0)|f end
        function npc:Exists() return true end
        function npc:IsDead() return self.dead end
        spawned[#spawned+1]=npc
        return npc
    end,
    GetNumPlayers=function() return #players end} end
Isaac={Spawn=function(t,v,s,pos) local e={Type=t,Variant=v,Position=pos}; effects[#effects+1]=e; return e end,
    GetItemIdByName=function(n) return n=='Plunder' and PLUNDER or -1 end,
    GetFreeNearPosition=function(p) return p end, GetPlayer=function(i) return players[i+1] end,
    GetItemConfig=function() return {GetCollectible=function(_,id)
        return qualities[id] and {Quality=qualities[id]} or nil end} end}
-- item qualities: Sad Onion 1, Breakfast 0, Brimstone 4
qualities={[1]=1,[25]=0,[118]=4}
players={}
touched={}
function player(coins,max,red,soul,copies)
    local p={coins=coins or 0,max=max or 6,red=red or 6,soul=soul or 0,bone=0,copies=copies or 1,dead=false,
        Position=Vector(100,280),Damage=3.5,MaxFireDelay=14}
    function p:ToPlayer() return self end
    function p:ForceCollide(other) touched[#touched+1]=other end
    function p:Exists() return true end
    function p:GetCollectibleNum(id) return id==PLUNDER and self.copies or 0 end
    function p:IsDead() return self.dead end
    function p:GetNumCoins() return self.coins end
    function p:AddCoins(n) self.coins=self.coins+n end
    function p:GetMaxHearts() return self.max end
    function p:GetHearts() return self.red end
    function p:GetSoulHearts() return self.soul end
    function p:GetBoneHearts() return self.bone end
    players[#players+1]=p
    return p
end
function pickup(price,variant,sub)
    local k={Price=price,Variant=variant or 100,SubType=sub or 1,InitSeed=77,Position=Vector(430,280),
        AutoUpdatePrice=true,Velocity=Vector(0,0),alive=true,Color=Color(1,1,1,1,0,0,0),SpriteOffset=Vector(0,0)}
    function k:ToPickup() return self end
    function k:Exists() return self.alive end
    return k
end
function tick(n) for _=1,(n or 1) do frame=frame+1; M.onUpdate() end end
M=ConchBlessingRequire('scripts.items.collectibles.plunder')
T=M._test
'''


class PlunderTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.globals().loadsource = source
        self.lua.execute(SETUP)

    def run_lua(self, code):
        return self.lua.execute(code)

    def test_what_a_touch_starts(self):
        result = self.run_lua('''
            local function show(p) if not p then return 'buy' end
                return p.kind..':'..(p.short or p.count)..':'..p.times end
            local out={}
            local dying={max=0,red=0,soul=0}
            for _,c in ipairs({{15,5},{30,0},{15,15},{15,40},{1,0},{-1000,0},{-1,99},{-2,0},{-3,0},{-4,0},{-7,0},
                {-8,0},{-9,0},{-5,0},{-6,0},{0,0}}) do out[#out+1]=show(M.planFor(c[1],c[2],dying)) end
            local healthy={max=6,red=6,soul=0}
            out[#out+1]=show(M.planFor(-1,0,healthy))
            out[#out+1]=show(M.planFor(-2,0,healthy))
            out[#out+1]=show(M.planFor(-2,0,{max=4,red=4,soul=0}))
            return table.concat(out,' ')
        ''')
        # 2026-12-02: a heart deal is taken by force when paying would leave less
        # health than the price: three hearts and a two-heart deal leave one.
        self.assertEqual(result, 'greed:10:10 greed:30:30 buy buy greed:1:1 buy fallen:1:33 fallen:2:33 fallen:2:33 '
                                 'fallen:2:33 fallen:1:33 fallen:1:33 fallen:2:33 buy buy buy buy fallen:2:33 fallen:2:33')

    def test_a_heart_deal_kills_when_hearts_are_missing_or_nothing_would_be_left(self):
        result = self.run_lua('''
            local s=M.wouldKill
            return
                s(-1,{max=2,red=2,soul=0}),   -- the last container: dies
                s(-1,{max=2,red=2,soul=2}),   -- a soul heart is left
                s(-1,{max=4,red=4,soul=0}),
                s(-2,{max=4,red=4,soul=0}),   -- both containers: dies
                s(-2,{max=6,red=2,soul=0}),   -- an empty container goes, two red are left
                s(-4,{max=2,red=2,soul=2}),   -- two soul hearts missing
                s(-4,{max=2,red=2,soul=4}),   -- everything paid: dies
                s(-4,{max=2,red=2,soul=6}),
                s(-3,{max=0,red=0,soul=6}),   -- all three soul hearts: dies
                s(-3,{max=0,red=0,soul=8}),
                s(-3,{max=0,red=0,soul=6,bone=2}), -- a bone heart is left
                s(-7,{max=0,red=0,soul=2}),
                s(15,{max=0,red=0,soul=0}),   -- a coin price is no heart deal
                s(-1,nil)
        ''')
        self.assertEqual(result, (True, False, False, True, False, True, True, False, True, False, False, True, False,
                                  False))

    def test_a_heart_deal_is_too_dear_when_less_health_than_its_price_would_be_left(self):
        # User decisions 2026-12-02 and 2026-12-03: fight when what is left after
        # paying is less than the price, both in soul half hearts with a red half
        # heart (and a container's half of a price) worth three.
        result = self.run_lua('''
            local s=M.tooDear
            return
                s(-1,{max=6,red=6,soul=0}),   -- one heart from three: two left, as much as the price
                s(-1,{max=4,red=4,soul=0}),   -- one heart from two: one left, as much as the price
                s(-1,{max=4,red=1,soul=0}),   -- half a heart left: less
                s(-2,{max=6,red=6,soul=0}),   -- two hearts from three: one left, less
                s(-2,{max=8,red=8,soul=0}),   -- two hearts from four: two left
                s(-2,{max=6,red=6,soul=2}),   -- one heart and a soul heart left: four soul hearts' worth of six
                s(-3,{max=0,red=0,soul=10}),  -- two soul hearts left of three
                s(-3,{max=0,red=0,soul=12}),
                s(-4,{max=4,red=4,soul=6}),   -- one heart and a soul heart left of three
                s(-7,{max=0,red=0,soul=4}),
                s(-1,{max=2,red=2,soul=0,bone=1}), -- an empty bone heart left: one hit
                s(-1,{max=2,red=4,soul=0,bone=1}), -- a full bone heart left
                s(-1,{max=0,red=0,soul=6}),   -- no container to pay: taken by force
                s(15,{max=0,red=0,soul=0}),
                s(-1,nil),
                M.leftAfter(-2,{max=6,red=6,soul=2}), M.priceOf(-4), M.leftAfter(-1,{max=0,red=0,soul=6}),
                s(-1,{max=2,red=2,soul=2}),   -- the last container for a soul heart: less
                s(-1,{max=2,red=2,soul=4}),   -- two soul hearts left: less than a heart
                s(-1,{max=2,red=2,soul=6}),   -- three soul hearts left: a heart's worth
                s(-2,{max=4,red=4,soul=8}),   -- four soul hearts left: less than two hearts
                s(-2,{max=4,red=4,soul=12}),  -- six soul hearts left: two hearts' worth
                s(-4,{max=2,red=2,soul=10}),  -- three soul hearts left of a heart and two soul hearts
                s(-4,{max=2,red=2,soul=14})
        ''')
        self.assertEqual(result, (False, False, True, True, False, True, True, False, True, False, True, False, True,
                                  False, False, 8, 10, None, True, True, False, True, False, True, False))

    def test_health_follows_the_damage(self):
        result = self.run_lua('''
            return M.healthFor(20,3.5), M.healthFor(60,10), M.healthFor(20,0)
        ''')
        self.assertEqual(result, (70.0, 600.0, 1))

    def test_a_coin_fight_pays_every_coin_shuts_the_doors_and_locks_the_pickup(self):
        result = self.run_lua('''
            local p=player(5); p.Damage=4; local k=pickup(15,100,118); local other=pickup(3)
            local blocked=M.onPickupCollision(nil,k,p)
            local npc=spawned[1]
            local again=M.onPickupCollision(nil,k,p)
            local otherHit=M.onPickupCollision(nil,other,p)
            return blocked, p.coins, #spawned, npc.Type, npc.MaxHitPoints, npc.HitPoints, room.clear, room.closed,
                again, otherHit==nil, k.Price, npc.data.__ConchBlessingPlunder, (npc.flags or 0)&EntityFlag.FLAG_NO_REWARD~=0
        ''')
        # Brimstone (quality 4), 10 coins short, DPS 8 (tears 2 x damage 4): 320
        self.assertEqual(result, (True, 0, 1, 50, 320, 320, False, 4, True, True, 15, True, True))

    def test_a_coin_price_that_can_be_paid_is_paid_as_usual(self):
        result = self.run_lua('''
            local p=player(15)
            return M.onPickupCollision(nil,pickup(15),p), p.coins, #spawned
        ''')
        self.assertEqual(result, (None, 15, 0))

    def test_a_deadly_heart_deal_is_not_paid_and_brings_the_fallen(self):
        result = self.run_lua('''
            local p=player(9,4,4,0); p.Damage=5; local k=pickup(-2)
            M.onPickupCollision(nil,k,p)
            local types, hp = {}, {}
            for _,n in ipairs(spawned) do types[#types+1]=n.Type; hp[#hp+1]=n.MaxHitPoints end
            spawned={}
            M.reset()
            M.onPickupCollision(nil,pickup(-1),player(0,2,2,0))
            return p.coins, p.max, p.red, table.concat(types,','), table.concat(hp,','), #spawned
        ''')
        # 33 times the DPS each (tears 2 x damage 5), 66 for the deal (2026-12-03)
        self.assertEqual(result, (9, 4, 4, '81,81', '330.0,330.0', 1))

    def test_a_heart_deal_that_can_be_paid_is_paid_as_usual(self):
        result = self.run_lua('''
            -- three hearts pay one; four hearts pay two (two are left, as much as the price)
            local p=player(0,6,6,0)
            local a=M.onPickupCollision(nil,pickup(-1),p)
            local b=M.onPickupCollision(nil,pickup(-2),player(0,8,8,0))
            local before=#spawned
            -- three hearts and a two-heart deal would leave one: taken by force (2026-12-02)
            local q=player(0,6,6,0)
            M.onPickupCollision(nil,pickup(-2),q)
            return a, b, before, #spawned > 0, q.max, q.red
        ''')
        self.assertEqual(result, (None, None, 0, True, 6, 6))

    def test_winning_hands_the_pickup_over_where_it_stands(self):
        result = self.run_lua('''
            local p=player(0); local k=pickup(15); local origin=k.Position
            M.onPickupCollision(nil,k,p)
            tick()
            local waiting=k.Price
            local before=#touched
            spawned[1].dead=true
            tick(M.look.lockShake)
            local early=#touched
            tick()
            local free,auto,unmoved=k.Price,k.AutoUpdatePrice,(k.Position.X==origin.X and k.Position.Y==origin.Y)
            local touchedOwner=touched[#touched]==k
            local lets=M.onPickupCollision(nil,k,p)
            local other=player(0)
            local stranger=M.onPickupCollision(nil,k,other)
            k.alive=false
            tick()
            return waiting, before, early, free, auto, unmoved, touchedOwner, lets==nil, stranger, T.fight()==nil
        ''')
        self.assertEqual(result, (15, 0, 0, -1000, False, True, True, True, True, True))

    def test_without_repentogon_the_won_pickup_is_left_free(self):
        result = self.run_lua('''
            local p=player(0); p.ForceCollide=nil; local k=pickup(15)
            M.onPickupCollision(nil,k,p)
            spawned[1].dead=true
            tick(M.look.lockShake+1)
            return k.Price, T.fight()==nil, M.onPickupCollision(nil,k,p)
        ''')
        self.assertEqual(result, (-1000, True, None))

    def test_only_the_fight_enemies_drops_are_stopped(self):
        result = self.run_lua('''
            local before=M.onEntitySpawn(nil,5,20,1,nil,nil,nil,3)  -- no fight yet
            M.onPickupCollision(nil,pickup(15),player(0))
            local greed=spawned[1]
            local stranger={data={}}; function stranger:GetData() return self.data end
            local fromGreed=M.onEntitySpawn(nil,5,20,1,nil,nil,greed,11)
            local fromStranger=M.onEntitySpawn(nil,5,20,1,nil,nil,stranger,12)
            local fromNobody=M.onEntitySpawn(nil,5,20,1,nil,nil,nil,13)
            local shot=M.onEntitySpawn(nil,9,0,0,nil,nil,greed,14)   -- Greed's shots come out as coins (2026-12-02)
            -- made as what it is (never swapped for an empty effect: that crashed the
            -- Fallen's split, 2026-12-03) and removed as it starts, by its seed
            local coin={InitSeed=11,alive=true}; function coin:Remove() self.alive=false end
            local other={InitSeed=99,alive=true}; function other:Remove() self.alive=false end
            local stoppedGreed, stoppedStranger = T.stopped()[11]==true, T.stopped()[12]==true
            M.onPickupInit(nil,coin); M.onPickupInit(nil,other)
            local hopper={InitSeed=11,alive=true}; function hopper:Remove() self.alive=false end
            M.onNpcInit(nil,hopper)                  -- a seed is removed once
            return before, fromGreed, stoppedGreed, stoppedStranger, fromStranger, fromNobody, table.concat(shot,','),
                coin.alive, other.alive, hopper.alive
        ''')
        self.assertEqual(result, (None, None, True, False, None, None, '9,7,0,14', False, True, True))

    def test_a_spawner_without_getdata_is_still_the_fights_enemy(self):
        # Without REPENTOGON, MC_PRE_ENTITY_SPAWN hands over a spawner that has no
        # GetData (measured 2026-12-25: the Fallen came, Satan stayed a statue and
        # Greed's shots stayed shots): the same entity in the room answers for it.
        result = self.run_lua('''
            EntityType.ENTITY_PROJECTILE=9
            ProjectileVariant={PROJECTILE_COIN=7}
            function GetPtrHash(e) return e.real or e end
            function Isaac.FindByType(t,v)
                local out={}
                for _,e in ipairs(spawned) do if e.Type==t and e.Variant==v then out[#out+1]=e end end
                return out
            end
            M.onPickupCollision(nil,pickup(15),player(0))
            local greed=spawned[1]
            local stranger={Type=50,Variant=0,data={}}; function stranger:GetData() return self.data end
            table.insert(spawned,1,stranger)
            local function bare(e) return {Type=e.Type,Variant=e.Variant,real=e} end
            local drop=M.onEntitySpawn(nil,5,20,1,nil,nil,bare(greed),11)
            local shot=M.onEntitySpawn(nil,9,0,0,nil,nil,bare(greed),12)
            local other=M.onEntitySpawn(nil,5,20,1,nil,nil,bare(stranger),13)
            return T.stopped()[11]==true, drop, table.concat(shot or {},','), T.stopped()[13]==nil, other
        ''')
        self.assertEqual(result, (True, None, '9,7,0,12', True, None))

    def test_drops_are_stopped_for_a_while_after_the_fight_then_not(self):
        result = self.run_lua('''
            local k=pickup(15)
            M.onPickupCollision(nil,k,player(0))
            local greed=spawned[1]
            greed.dead=true
            tick(M.look.lockShake+1)             -- won, the lock breaks, the pickup is touched for its owner
            k.alive=false
            tick()                               -- taken: the fight is over
            M.onEntitySpawn(nil,5,20,1,nil,nil,greed,21)
            local soon=T.stopped()[21]==true
            greed.Exists=function() return false end   -- its body is gone
            tick(M.data.guard+2)
            M.onEntitySpawn(nil,5,20,1,nil,nil,greed,22)
            return soon, T.stopped()[22]
        ''')
        self.assertEqual(result, (True, None))

    def test_the_room_pays_no_clear_reward_and_gets_its_flag_back(self):
        result = self.run_lua('''
            local p=player(0); local k=pickup(15)
            M.onPickupCollision(nil,k,p)
            local during=desc.Flags
            spawned[1].dead=true
            tick(M.look.lockShake+1); k.alive=false; tick()
            local stillFlagged=desc.Flags
            room.clear=true
            tick()
            local after=desc.Flags
            desc.Flags=1|RoomDescriptor.FLAG_NO_REWARD; room.clear=true; spawned={}
            local k2=pickup(15); M.onPickupCollision(nil,k2,player(0))
            spawned[1].dead=true; tick(M.look.lockShake+1); k2.alive=false; tick(2)
            return during, stillFlagged, after, desc.Flags, T.flagged()==nil
        ''')
        self.assertEqual(result, (1 | 128, 1 | 128, 1, 1 | 128, True))

    def test_half_the_deadly_heart_deals_bring_satan(self):
        result = self.run_lua('''
            local satan=0
            for seed=1,20000 do if M.satanRoll(seed) < M.data.satanChance then satan=satan+1 end end
            local seedS, seedF
            for seed=1,100 do
                if not seedS and M.satanRoll(seed) < 0.5 then seedS=seed end
                if not seedF and M.satanRoll(seed) >= 0.5 then seedF=seed end
            end
            local dying={max=0,red=0,soul=0}
            local function show(p) return p and (p.kind..':'..(p.count or p.short)..':'..p.times) or 'buy' end
            return string.format('%.3f', satan/20000), show(M.planFor(-1,0,dying,seedS)), show(M.planFor(-2,0,dying,seedS)),
                show(M.planFor(-2,0,dying,seedF)), show(M.planFor(-2,0,{max=8,red=8,soul=0},seedS)),
                show(M.planFor(15,0,dying,seedS)), M.satanRoll(seedS)==M.satanRoll(seedS)
        ''')
        rate = float(result[0])
        self.assertTrue(0.48 < rate < 0.52, rate)
        self.assertEqual(result[1:], ('satan:1:33', 'satan:1:66', 'fallen:2:33', 'buy', 'greed:15:15', True))

    def test_the_fights_greed_is_not_hurt_by_his_own_bomb_coins(self):
        # Measured 2026-12-03: one bomb coin's blast took 40 off a Greed under
        # it (source 293.2). User request: "막아주고".
        result = self.run_lua('''
            local function thing(data, spawner)
                local e={data=data, SpawnerEntity=spawner}
                function e:GetData() return self.data end
                return e
            end
            local KEY='__ConchBlessingPlunder'
            local greed=thing({[KEY]=true})
            local coin=thing({[KEY..'Minion']=true})
            local blast=thing({}, coin)            -- an explosion the coin left
            local tear=thing({})                    -- the player's attack
            local otherGreed=thing({})              -- a Greed of no fight
            return M.onGreedDamage(nil, greed, 40, 4, {Entity=coin}),
                M.onGreedDamage(nil, greed, 40, 4, {Entity=blast}),
                M.onGreedDamage(nil, greed, 3.5, 0, {Entity=tear}),
                M.onGreedDamage(nil, otherGreed, 40, 4, {Entity=coin}),
                M.onGreedDamage(nil, greed, 1, 0, nil)
        ''')
        self.assertEqual(result, (False, False, None, None, None))

    def test_a_satan_fight_wakes_him_at_once_and_stops_everything_he_spawns(self):
        result = self.run_lua('''
            local seed=1; while M.satanRoll(seed) >= 0.5 do seed=seed+1 end
            local p=player(0,2,2,0); p.Damage=4; local k=pickup(-2); k.InitSeed=seed
            M.onPickupCollision(nil,k,p)
            local s=spawned[1]
            local one=#spawned
            local statue=s.Type==84 and s.StateFrame==M.data.satanWake
            s.MaxHitPoints=600; s.HitPoints=600   -- as he appears, before his first update
            tick()
            local early=s.MaxHitPoints
            s.MaxHitPoints=0; s.HitPoints=0       -- the statue
            tick()
            local stillStatue=s.MaxHitPoints
            s.MaxHitPoints=600; s.HitPoints=600   -- he stands up
            tick()
            local hp=s.MaxHitPoints
            s.MaxHitPoints=600; tick()             -- set once only
            local fallen=M.onEntitySpawn(nil,81,0,0,nil,nil,s,5)
            local leech=M.onEntitySpawn(nil,55,1,0,nil,nil,s,6)
            local legs=M.onEntitySpawn(nil,84,10,0,nil,nil,s,7)
            local shot=M.onEntitySpawn(nil,9,0,0,nil,nil,s,8)
            local laser=M.onEntitySpawn(nil,7,1,0,nil,nil,s,9)
            local st=T.stopped()
            return one, statue, early, stillStatue, hp, s.MaxHitPoints, st[5]==true and fallen==nil,
                st[6]==true and leech==nil, st[7]==true and legs==nil, shot, laser
        ''')
        self.assertEqual(result, (1, True, 600, 0, 528.0, 600, True, True, True, None, None))

    def test_a_dead_satan_stays_the_engines_when_it_makes_him_alive_again(self):
        # Measured 2026-12-25: the update after his death he is alive again with
        # 0.00001 health while the engine plays the death.
        result = self.run_lua('''
            local seed=1; while M.satanRoll(seed) >= 0.5 or M.freeRoll(seed) < M.data.freeChance do seed=seed+1 end
            local p=player(0,2,2,0); p.Damage=4; local k=pickup(-2); k.InitSeed=seed
            M.onPickupCollision(nil,k,p)
            local s=spawned[1]
            s.MaxHitPoints=0; s.HitPoints=0; tick()     -- the statue: not dying
            local statue=T.fight()~=nil and not M.devils.dying(s)
            s.MaxHitPoints=600; s.HitPoints=600; tick()
            local standing=T.fight()~=nil and not T.fight().won
            s.State=4; s.Variant=0
            M.devils._test.runs()[GetPtrHash(s)]=nil
            s.dead=true
            local first=M.devils.onPreNpcUpdate(nil,s)
            s.dead=false; s.HitPoints=0.00001
            local again=M.devils.onPreNpcUpdate(nil,s)
            local known=M.devils._test.runs()[GetPtrHash(s)]
            tick()
            return statue, standing, first, again, known, T.fight()==nil or T.fight().won
        ''')
        self.assertEqual(result, (True, True, None, None, None, True))

    def test_the_summoning_sound_is_silent_until_satan_stands_up(self):
        # Measured 2026-12-25: his statue wakes on the fight's 7th update and the
        # engine plays 265 at twice the volume with it, past the "first 3 updates".
        result = self.run_lua('''
            local seed=1; while M.satanRoll(seed) >= 0.5 or M.freeRoll(seed) < M.data.freeChance do seed=seed+1 end
            local p=player(0,2,2,0); p.Damage=4; local k=pickup(-2); k.InitSeed=seed
            M.onPickupCollision(nil,k,p)
            local s=spawned[1]
            tick(7)
            local waking=M.onPreSfx(nil,265)
            local blast,again=M.onPreSfx(nil,239),M.onPreSfx(nil,239)
            tick(40)
            local rising=M.onPreSfx(nil,265)
            M.devils._test.runs()[GetPtrHash(s)]={awake=true}
            return waking, blast, again, rising, M.onPreSfx(nil,265)
        ''')
        self.assertEqual(result, (False, None, False, False, None))

    def test_the_summoning_sound_of_greed_is_silent_on_his_first_updates_only(self):
        result = self.run_lua('''
            M.onPickupCollision(nil,pickup(15),player(0))
            tick(3)
            local first=M.onPreSfx(nil,265)
            tick(1)
            return first, M.onPreSfx(nil,265)
        ''')
        self.assertEqual(result, (False, None))

    def test_the_cells_his_statue_blocks_are_freed_and_others_left_alone(self):
        # Measured 2026-12-03: Satan's statue sets the cell under him to path
        # 2000 and the engine never frees it (the user's invisible statue).
        result = self.run_lua('''
            local seed=1; while M.satanRoll(seed) >= 0.5 or M.freeRoll(seed) < M.data.freeChance do seed=seed+1 end
            room.paths={[10]=1000,[11]=3000}       -- a pit and a wall from before the fight
            local p=player(0,2,2,0); p.Damage=4; local k=pickup(-2); k.InitSeed=seed
            M.onPickupCollision(nil,k,p)
            room.paths[40]=2000; room.paths[69]=2000  -- his statue, where he appeared and leapt
            tick()
            local freed=room:GetGridPath(40)==0 and room:GetGridPath(69)==0
            local kept=room:GetGridPath(10)==1000 and room:GetGridPath(11)==3000
            tick(M.data.statueScan+5)
            room.paths[70]=2000                    -- long after: no longer his to free
            tick()
            return freed, kept, room:GetGridPath(70)
        ''')
        self.assertEqual(result, (True, True, 2000))

    def test_the_stop_lasts_while_a_dying_enemy_still_exists(self):
        result = self.run_lua('''
            local k=pickup(15)
            M.onPickupCollision(nil,k,player(0))
            local greed=spawned[1]
            greed.dead=true                      -- dead, still playing its death
            tick(M.look.lockShake+1); k.alive=false; tick()
            tick(M.data.guard+30)
            M.onEntitySpawn(nil,84,10,0,nil,nil,greed,31)
            local during=T.stopped()[31]==true
            greed.Exists=function() return false end
            tick(M.data.guard+2)
            M.onEntitySpawn(nil,84,10,0,nil,nil,greed,32)
            return during, T.stopped()[32], T.lingering()==nil
        ''')
        self.assertEqual(result, (True, None, True))

    def test_the_enemies_leap_out_of_the_item_untouchable_until_they_land(self):
        result = self.run_lua('''
            local p=player(0,4,4,0); local k=pickup(-2)
            M.onPickupCollision(nil,k,p)
            local a,b=spawned[1],spawned[2]
            local startAtItem=(a.Position.X==k.Position.X and a.Position.Y==k.Position.Y)
            local ghost=a.EntityCollisionClass==0 and a.GridCollisionClass==0
            tick(M.look.leap/2)
            local midAir=a.SpriteOffset.Y<0 and a.Position.X~=k.Position.X
            tick(M.look.leap)
            local landed=a.EntityCollisionClass==4 and a.GridCollisionClass==5 and a.SpriteOffset.Y==0
            local smoke=effects[1] and effects[1].Variant
            return startAtItem, ghost, midAir, landed, smoke, sounds[1]
        ''')
        self.assertEqual(result, (True, True, True, True, 15, 286))

    def test_the_item_is_marked_and_gets_its_look_back(self):
        result = self.run_lua('''
            local p=player(0); local k=pickup(15)
            k.Color=Color(0.9,0.8,0.7,1,0.1,0,0); k.SpriteOffset=Vector(1,2)
            M.onPickupCollision(nil,k,p)
            tick(M.look.flash+1)
            -- the lock alone, no chain to the enemy (user request 2026-12-03)
            local dimmed=k.Color.R<0.9 and T.look().lock~=nil and T.look().chains==nil
            spawned[1].dead=true
            tick()
            local snapped=true
            local gibs=0; for _,e in ipairs(effects) do if e.Variant==163 then gibs=gibs+1 end end
            tick(M.look.lockShake)
            local back=k.Color.R==0.9 and k.Color.G==0.8 and k.Color.B==0.7 and k.Color.RO==0.1
                and k.SpriteOffset.X==1 and k.SpriteOffset.Y==2
            local heard={}; for _,id in ipairs(sounds) do heard[#heard+1]=id end
            return dimmed, snapped, gibs, back, table.concat(heard,',')
        ''')
        self.assertEqual(result, (True, True, 0, True, '286,59,156'))

    def test_leaving_mid_fight_gives_the_look_back(self):
        result = self.run_lua('''
            local p=player(0); local k=pickup(15); k.Color=Color(1,1,1,1,0,0,0)
            M.onPickupCollision(nil,k,p)
            tick(M.look.flash+1)
            local a=spawned[1]
            M.reset()
            return k.Color.R, a.EntityCollisionClass, T.look().lock==nil, next(T.look().leaps)==nil
        ''')
        self.assertEqual(result, (1, 4, True, True))

    def test_leaving_the_room_takes_the_flag_off(self):
        result = self.run_lua('''
            desc.Flags=1
            M.onPickupCollision(nil,pickup(15),player(0))
            local during=desc.Flags
            M.reset()
            return during, desc.Flags, T.guard()
        ''')
        self.assertEqual(result, (1 | 128, 1, 0))

    def test_nothing_happens_without_it_or_without_a_price(self):
        result = self.run_lua('''
            local a=player(5,6,6,0,0)
            local r1=M.onPickupCollision(nil,pickup(15),a)
            local d=player(0); d.dead=true
            local r2=M.onPickupCollision(nil,pickup(15),d)
            local e=player(0)
            local r3=M.onPickupCollision(nil,pickup(15,100,0),e) -- an emptied pedestal
            local r4=M.onPickupCollision(nil,pickup(-1000),e)    -- free
            local r5=M.onPickupCollision(nil,pickup(0),e)        -- not for sale
            return r1, r2, r3, r4, r5, #spawned, a.coins
        ''')
        self.assertEqual(result, (None, None, None, None, None, 0, 5))

    def test_one_fight_at_a_time_for_its_room(self):
        result = self.run_lua('''
            local p=player(0); local k=pickup(15); local k2=pickup(15)
            M.onPickupCollision(nil,k,p)
            local second=M.onPickupCollision(nil,k2,p)
            local count=#spawned
            M.reset()
            return second==nil, count, T.fight()==nil
        ''')
        self.assertEqual(result, (True, 1, True))

    def test_the_eid_line(self):
        result = self.run_lua('''
            return M.eidLine(pickup(15),player(5)), M.eidLine(pickup(30),player(0)), M.eidLine(pickup(15),player(99)),
                M.eidLine(pickup(-2),player(0,4,4,0)), M.eidLine(pickup(-1),player(50,2,2,0)),
                M.eidLine(pickup(-1),player(0,6,6,0)),
                (function() local seed=1; while M.satanRoll(seed) >= 0.5 do seed=seed+1 end
                    local k=pickup(-2); k.InitSeed=seed; return M.eidLine(k,player(0,4,4,0)) end)(),
                M.eidLine(pickup(15),player(0,6,6,0,0)), M.eidLine(pickup(-1000),player(0))
        ''')
        # The enemy's health for the reader's DPS (7) or damage (3.5) now, then
        # how it was worked out (user requests 2026-12-02 and 2026-12-03).
        self.assertEqual(result, ('ui.plunder.greed:70|7|1|10', 'ui.plunder.greed:210|7|1|30', None,
                                  'ui.plunder.fallen:2|231|7|33', 'ui.plunder.fallen:1|231|7|33', None,
                                  'ui.plunder.satan:462|7|66', None, None))

    def test_greed_follows_the_coins_short_the_dps_and_the_quality(self):
        # User decision 2026-12-03: "내 DPS(연사 X 공격력) X 아이템 퀄리티(최소 1)",
        # keeping the coins short; the Fallen and Satan stay on the damage.
        result = self.run_lua('''
            local function hp(coins, sub, delay, damage)
                spawned={}; M.reset()
                local p=player(coins); p.MaxFireDelay=delay; p.Damage=damage
                M.onPickupCollision(nil,pickup(15,100,sub),p)
                return spawned[1] and spawned[1].MaxHitPoints
            end
            local fast=player(5); fast.MaxFireDelay=4
            return hp(5,1,14,3.5), hp(5,118,14,3.5), hp(5,25,14,3.5), hp(0,118,14,3.5), hp(5,118,4,3.5),
                hp(5,118,14,7), M.eidLine(pickup(15,100,118),fast), M.eidLine(pickup(15,100,25),player(5)),
                M.eidLine(pickup(-2),player(0,4,4,0)), M.dpsOf(fast)
        ''')
        # quality 1, 4, 0 (counted as 1); 15 short; tears 6; damage 7
        self.assertEqual(result, (70.0, 280.0, 70.0, 420.0, 840.0, 560.0, 'ui.plunder.greed:840|21|4|10',
                                  'ui.plunder.greed:70|7|1|10', 'ui.plunder.fallen:2|231|7|33', 21.0))

    def test_one_deal_in_ten_is_taken_for_free_and_nothing_says_so(self):
        # User requests 2026-12-03: one fight in ten is skipped and the deal is
        # simply taken, decided by its seed; nothing shows it beforehand.
        result = self.run_lua('''
            local free=0
            for seed=1,20000 do if M.freeRoll(seed) < M.data.freeChance then free=free+1 end end
            local seedF, seedN
            for seed=1,200 do
                if not seedF and M.freeRoll(seed) < 0.1 then seedF=seed end
                if not seedN and M.freeRoll(seed) >= 0.1 then seedN=seed end
            end
            local p=player(5); local k=pickup(15); k.InitSeed=seedF
            local line=M.eidLine(k,p)
            local r=M.onPickupCollision(nil,k,p)
            local freeOne=table.concat({tostring(r), k.Price, tostring(k.AutoUpdatePrice), p.coins, #spawned,
                tostring(T.fight()==nil)}, ',')
            local q=player(5); local n=pickup(15); n.InitSeed=seedN
            local r2=M.onPickupCollision(nil,n,q)
            return string.format('%.3f', free/20000), line, freeOne, r2, q.coins, #spawned
        ''')
        rate = float(result[0])
        self.assertTrue(0.09 < rate < 0.11, rate)
        # its description names Greed as usual; touched, it is free at once
        self.assertEqual(result[1], 'ui.plunder.greed:70|7|1|10')
        self.assertEqual(result[2], 'nil,-1000,false,5,0,true')
        self.assertEqual(result[3:], (True, 0, 1))

    def test_the_free_roll_is_shown_nowhere(self):
        for lang in ('kr', 'en', 'urimal'):
            text = (ROOT / ('scripts/locale/%s.lua' % lang)).read_text(encoding='utf-8')
            entry = text[text.index('        PLUNDER = {'):]
            entry = entry[:entry.index('\n        },\n')]
            for word in ('10%', '1할', 'free', '무료', '공짜'):
                self.assertNotIn(word, entry, lang)
            ui = text[text.index('        plunder = {'):]
            ui = ui[:ui.index('\n')]
            self.assertNotIn('free', ui, lang)

    def test_the_fights_fallen_never_splits(self):
        # User request 2026-12-03: his split crashed the game; it is gone. The
        # moment the engine puts him in his split state (13) he walks again.
        result = self.run_lua('''
            local p=player(0,4,4,0); local k=pickup(-2)
            M.onPickupCollision(nil,k,p)
            local f=spawned[1]
            local played
            f.State=13; f.StateFrame=9
            f.GetSprite=function() return {Play=function(_,a) played=a end} end
            T.noSplit(nil,f)
            local stranger={State=13,StateFrame=9,data={}}; function stranger:GetData() return self.data end
            T.noSplit(nil,stranger)
            return f.State, f.StateFrame, played, stranger.State
        ''')
        self.assertEqual(result, (4, 0, 'Walk', 13))

    def test_only_the_fights_greed_gets_the_patterns(self):
        # User request 2026-12-02: the patterns are for the Greed Plunder brings,
        # and the bomb coins his coin rain drops count as the fight's (their
        # drops stopped, no reward).
        result = self.run_lua('''
            local G=M.greed
            local p=player(5); local k=pickup(15)
            local stranger={Type=50,Variant=0,data={}}; function stranger:GetData() return self.data end
            local B=G._test.bound()
            local outside=B.isOurs(stranger)
            M.onPickupCollision(nil,k,p)
            local greed=spawned[1]
            local bomb={data={},flags=0}
            function bomb:GetData() return self.data end
            function bomb:ToNPC() return self end
            function bomb:AddEntityFlags(f) self.flags=self.flags|f end
            local plainBomb=M.isFightEnemy(bomb)
            B.mark(bomb)
            local during=B.isOurs(greed)
            M.reset()
            return outside, during, B.isOurs(stranger), plainBomb, M.isFightEnemy(bomb), bomb.flags==EntityFlag.FLAG_NO_REWARD,
                B.isOurs(greed)
        ''')
        self.assertEqual(result, (False, True, False, False, True, True, False))

    def test_greeds_own_shots_come_out_as_coins(self):
        # User request 2026-12-02: his three normal shots are coins too; his
        # coin rings and anyone else's shots stay as they are.
        result = self.run_lua('''
            EntityType.ENTITY_PROJECTILE=9
            ProjectileVariant={PROJECTILE_COIN=7}
            local p=player(5); local k=pickup(15)
            M.onPickupCollision(nil,k,p)
            local greed=spawned[1]
            local shot=M.onEntitySpawn(nil,9,0,0,Vector(0,0),Vector(0,0),greed,601)
            local coin=M.onEntitySpawn(nil,9,7,0,Vector(0,0),Vector(0,0),greed,602)
            local stranger={Type=10,GetData=function() return {} end}
            local other=M.onEntitySpawn(nil,9,0,0,Vector(0,0),Vector(0,0),stranger,603)
            M.reset()
            local after=M.onEntitySpawn(nil,9,0,0,Vector(0,0),Vector(0,0),greed,604)
            return shot[1], shot[2], shot[3], shot[4], coin, other, after, T.evidence.shots
        ''')
        self.assertEqual(result, (9, 7, 0, 601, None, None, None, 1))

    def test_health_is_shown_whole_or_to_one_decimal(self):
        result = self.run_lua('''
            return M.formatHealth(175), M.formatHealth(17.5), M.formatHealth(10/3), M.formatHealth(1)
        ''')
        self.assertEqual(result, ('175', '17.5', '3.3', '1'))

    def test_registry_row_and_text(self):
        registry = (ROOT / 'scripts/conch_blessing_items.lua').read_text(encoding='utf-8')
        start = registry.index('    PLUNDER = {')  # this row only, not the rows appended after it
        row = registry[start:registry.index('\n    },\n', start)]
        self.assertIn('origin = { id = CollectibleType.COLLECTIBLE_STEAM_SALE, type = "collectible" }', row)
        self.assertIn('flag = "negative"', row)
        for key in ('prePickupCollision = "plunder.onPickupCollision"', 'preEntitySpawn = "plunder.onEntitySpawn"',
                    'postPickupInit = "plunder.onPickupInit"', 'postNPCInit = "plunder.onNpcInit"'):
            self.assertIn(key, row)
        self.assertNotIn('stackable', row)
        for lang in ('kr', 'en', 'urimal'):
            text = (ROOT / ('scripts/locale/%s.lua' % lang)).read_text(encoding='utf-8')
            entry = text[text.index('        PLUNDER = {'):]
            entry = entry[:entry.index('\n        },\n')]
            self.assertIn('REPENTOGON', entry, lang)  # the hand-over uses ForceCollide: recommended
            ui = re.search(r'        plunder = \{ greed = "([^"]*)", fallen = "([^"]*)", satan = "([^"]*)" \}', text)
            self.assertIsNotNone(ui, lang)
            # Greed: health, DPS, quality, coins short; the others: health, DPS
            # and multiple (and the Fallen's count first)
            self.assertEqual(ui.group(1).count('%s'), 4, lang)
            self.assertEqual(ui.group(2).count('%s'), 4, lang)
            self.assertEqual(ui.group(3).count('%s'), 3, lang)
        kr = (ROOT / 'scripts/locale/kr.lua').read_text(encoding='utf-8')
        self.assertIn('name = "약탈"', kr)
        self.assertIn('"#특수 그리드 체력은 모자란 동전 x 내 DPS x 아이템 퀄리티(최소 1)입니다",', kr)
        # the guards are called special in every language (user request 2026-12-03)
        for lang, word in (('kr', '특수'), ('urimal', '특수'), ('en', 'Special')):
            text = (ROOT / f'scripts/locale/{lang}.lua').read_text(encoding='utf-8')
            line = re.search(r'plunder = \{ greed = "([^"]*)", fallen = "([^"]*)", satan = "([^"]*)" \}', text)
            for part in line.groups():
                self.assertIn(word, part, lang)

    def test_quitting_unloads_after_the_engine_and_calls_none_of_it(self):
        # On quit the game frees itself and its sound manager before it unloads the
        # mods: Game() is nil by then, and a sound call crashes the process.
        result = self.run_lua('''
            local ids={['Conch Plunder Mega Blast Start']=901,['Conch Plunder Mega Blast Loop']=900,['Conch Plunder Mega Blast End']=902}
            Isaac.GetSoundIdByName=function(name) return ids[name] or -1 end
            local playing={}
            function SFXManager() return {IsPlaying=function(_,id) return playing[id]==true end,
                Play=function(_,id) playing[id]=true end, Stop=function(_,id) playing[id]=nil end} end
            ModCallbacks={MC_PRE_MOD_UNLOAD=74}
            local unload
            function ConchBlessing:AddCallback(id,fn) if id==74 then unload=fn end end
            local devils=load(loadsource('scripts.items.collectibles.plunder'),'plunder')().devils
            local satan={data={},Exists=function() return true end,IsDead=function() return false end,
                GetData=function(self) return self.data end}
            devils._test.runs()[satan]={ptr=EntityPtr(satan),pattern={},firedBrimstone=true}
            devils.update(frame)
            local before=playing[900]
            local game,manager=Game,SFXManager
            Game=function() return nil end
            SFXManager=function() error('the engine is already freed') end
            unload(nil,ConchBlessing)
            Game,SFXManager=game,manager
            unload(nil,ConchBlessing)   -- a reload still stops the blast
            return before, next(playing)==nil
        ''')
        self.assertEqual(result, (True, True))

if __name__ == '__main__':
    unittest.main()
