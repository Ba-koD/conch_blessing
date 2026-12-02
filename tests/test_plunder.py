"""약탈 (Plunder) through its shipped Lua: the user's design (2026-12-02) is
Steam Sale's negative answer. Shops stay as they are. A coin price the holder
cannot pay takes every coin they have and brings Greed with health twice their
damage per coin short; a heart price is never paid and brings the Fallen (one
for at most one heart, two above), each with twenty times their damage in
health; winning hands the pickup over at once, and nothing the fight's enemies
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
function room:SetClear(v) self.clear=v end
function room:IsClear() return self.clear end
function room:GetDoor(slot) if slot<4 then return {Close=function() room.closed=room.closed+1 end} end end
function room:GetClampedPosition(p) return p end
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
    GetFreeNearPosition=function(p) return p end, GetPlayer=function(i) return players[i+1] end}
players={}
touched={}
function player(coins,max,red,soul,copies)
    local p={coins=coins or 0,max=max or 6,red=red or 6,soul=soul or 0,bone=0,copies=copies or 1,dead=false,
        Position=Vector(100,280),Damage=3.5}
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
            for _,c in ipairs({{15,5},{30,0},{15,15},{15,40},{1,0},{-1000,0},{-1,99},{-2,0},{-3,0},{-4,0},{-7,0},
                {-8,0},{-9,0},{-5,0},{-6,0},{0,0}}) do out[#out+1]=show(M.planFor(c[1],c[2])) end
            return table.concat(out,' ')
        ''')
        self.assertEqual(result, 'greed:10:20 greed:30:60 buy buy greed:1:2 buy fallen:1:20 fallen:2:20 fallen:2:20 '
                                 'fallen:2:20 fallen:1:20 fallen:1:20 fallen:2:20 buy buy buy')

    def test_health_follows_the_damage(self):
        result = self.run_lua('''
            return M.healthFor(20,3.5), M.healthFor(60,10), M.healthFor(20,0)
        ''')
        self.assertEqual(result, (70.0, 600.0, 1))

    def test_a_coin_fight_pays_every_coin_shuts_the_doors_and_locks_the_pickup(self):
        result = self.run_lua('''
            local p=player(5); p.Damage=4; local k=pickup(15); local other=pickup(3)
            local blocked=M.onPickupCollision(nil,k,p)
            local npc=spawned[1]
            local again=M.onPickupCollision(nil,k,p)
            local otherHit=M.onPickupCollision(nil,other,p)
            return blocked, p.coins, #spawned, npc.Type, npc.MaxHitPoints, npc.HitPoints, room.clear, room.closed,
                again, otherHit==nil, k.Price, npc.data.__ConchBlessingPlunder, (npc.flags or 0)&EntityFlag.FLAG_NO_REWARD~=0
        ''')
        self.assertEqual(result, (True, 0, 1, 50, 80, 80, False, 4, True, True, 15, True, True))

    def test_a_coin_price_that_can_be_paid_is_paid_as_usual(self):
        result = self.run_lua('''
            local p=player(15)
            return M.onPickupCollision(nil,pickup(15),p), p.coins, #spawned
        ''')
        self.assertEqual(result, (None, 15, 0))

    def test_a_heart_price_is_never_paid_and_brings_the_fallen(self):
        result = self.run_lua('''
            local p=player(9,6,6,0); p.Damage=5; local k=pickup(-2)
            M.onPickupCollision(nil,k,p)
            local types, hp = {}, {}
            for _,n in ipairs(spawned) do types[#types+1]=n.Type; hp[#hp+1]=n.MaxHitPoints end
            spawned={}
            M.reset()
            M.onPickupCollision(nil,pickup(-1),player(0,6,6,0))
            return p.coins, p.max, p.red, table.concat(types,','), table.concat(hp,','), #spawned
        ''')
        self.assertEqual(result, (9, 6, 6, '81,81', '100,100', 1))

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
            local notPickup=M.onEntitySpawn(nil,9,0,0,nil,nil,greed,14)   -- Greed's shots stay
            local effect={Variant=0,InitSeed=11,alive=true}; function effect:Remove() self.alive=false end
            local other={Variant=0,InitSeed=99,alive=true}; function other:Remove() self.alive=false end
            M.onEffectInit(nil,effect); M.onEffectInit(nil,other)
            return before, table.concat(fromGreed,','), fromStranger, fromNobody, notPickup, effect.alive, other.alive
        ''')
        self.assertEqual(result, (None, '1000,0,0,11', None, None, None, False, True))

    def test_drops_are_stopped_for_a_while_after_the_fight_then_not(self):
        result = self.run_lua('''
            local k=pickup(15)
            M.onPickupCollision(nil,k,player(0))
            local greed=spawned[1]
            greed.dead=true
            tick(M.look.lockShake+1)             -- won, the lock breaks, the pickup is touched for its owner
            k.alive=false
            tick()                               -- taken: the fight is over
            local soon=M.onEntitySpawn(nil,5,20,1,nil,nil,greed,21)
            tick(M.data.guard+2)
            local late=M.onEntitySpawn(nil,5,20,1,nil,nil,greed,22)
            return soon~=nil, late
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

    def test_the_enemies_leap_out_of_the_item_untouchable_until_they_land(self):
        result = self.run_lua('''
            local p=player(0); local k=pickup(-2)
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
            local dimmed=k.Color.R<0.9 and T.look().lock~=nil and next(T.look().chains)~=nil
            spawned[1].dead=true
            tick()
            local snapped=next(T.look().chains)==nil
            local gibs=0; for _,e in ipairs(effects) do if e.Variant==163 then gibs=gibs+1 end end
            tick(M.look.lockShake)
            local back=k.Color.R==0.9 and k.Color.G==0.8 and k.Color.B==0.7 and k.Color.RO==0.1
                and k.SpriteOffset.X==1 and k.SpriteOffset.Y==2
            local heard={}; for _,id in ipairs(sounds) do heard[#heard+1]=id end
            return dimmed, snapped, gibs, back, table.concat(heard,',')
        ''')
        self.assertEqual(result, (True, True, 3, True, '286,59,504,156'))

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
                M.eidLine(pickup(-2),player(0,6,6,0)), M.eidLine(pickup(-1),player(50)),
                M.eidLine(pickup(15),player(0,6,6,0,0)), M.eidLine(pickup(-1000),player(0))
        ''')
        self.assertEqual(result, ('ui.plunder.greed:20', 'ui.plunder.greed:60', None, 'ui.plunder.fallen:2|20',
                                  'ui.plunder.fallen:1|20', None, None))

    def test_registry_row_and_text(self):
        registry = (ROOT / 'scripts/conch_blessing_items.lua').read_text(encoding='utf-8')
        row = registry[registry.index('    PLUNDER = {'):registry.index('    -- The twelve zodiac items')]
        self.assertIn('origin = { id = CollectibleType.COLLECTIBLE_STEAM_SALE, type = "collectible" }', row)
        self.assertIn('flag = "negative"', row)
        for key in ('prePickupCollision = "plunder.onPickupCollision"', 'preEntitySpawn = "plunder.onEntitySpawn"',
                    'postEffectInit = "plunder.onEffectInit"'):
            self.assertIn(key, row)
        self.assertNotIn('stackable', row)
        for lang in ('kr', 'en', 'urimal'):
            text = (ROOT / ('scripts/locale/%s.lua' % lang)).read_text(encoding='utf-8')
            entry = text[text.index('        PLUNDER = {'):]
            entry = entry[:entry.index('\n        },\n')]
            self.assertIn('REPENTOGON', entry, lang)  # the hand-over uses ForceCollide: recommended
            ui = re.search(r'        plunder = \{ greed = "([^"]*)", fallen = "([^"]*)" \}', text)
            self.assertIsNotNone(ui, lang)
            self.assertEqual(ui.group(1).count('%s'), 1, lang)
            self.assertEqual(ui.group(2).count('%s'), 2, lang)
        kr = (ROOT / 'scripts/locale/kr.lua').read_text(encoding='utf-8')
        self.assertIn('name = "약탈"', kr)
        self.assertIn('"#그리드 체력은 모자란 돈 1원마다 내 공격력의 2배입니다",', kr)


if __name__ == '__main__':
    unittest.main()
