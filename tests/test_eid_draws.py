"""What EID notes of an item pool draw that Underdog answers or Conch Pearl replaces.

EID (main.lua, 5.28) keeps the first MC_POST_GET_COLLECTIBLE value of a draw as a
crane game's prize and as the item behind a pedestal under Flip. The engine
double below runs that callback for every nested draw and not for a draw a
MC_PRE_GET_COLLECTIBLE answer replaces, as measured in game (docs/items/underdog.md).
The bookkeeping double is EID's own, reduced to one room.
"""
from pathlib import Path
import unittest

from lupa.lua53 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]

SETUP = r'''
package=nil
local cache={}
function ConchBlessingRequire(name)
    if not cache[name] then cache[name]=load(loadsource(name),name)() end
    return cache[name]
end
Color=function(...) return {...} end
CacheFlag=setmetatable({},{__index=function() return 1 end})
EntityType={ENTITY_PICKUP=5}
PickupVariant={PICKUP_COLLECTIBLE=100}
ItemConfig={TAG_QUEST=1<<15}
RoomType=setmetatable({},{__index=function(_,k) return k end})
ItemPoolType={}
CRANE,ROOM=23,84
UNDERDOG,PEARL,OWN=12,13,14
qualities={[1]=0,[2]=1,[3]=2,[4]=3,[5]=4,[25]=1,[UNDERDOG]=2,[PEARL]=4,[OWN]=4}
Isaac={GetItemIdByName=function(n) return ({["Underdog"]=UNDERDOG,["Conch Pearl"]=PEARL})[n] or -1 end,
    GetItemConfig=function() return {GetCollectible=function(_,id)
        return qualities[id] and {Quality=qualities[id],HasTags=function() return false end} end} end,
    GetPlayer=function() return holder end}
holder={inv={}}
function holder:GetCollectibleNum(id) return self.inv[id] or 0 end
function holder:HasCollectible(id) return self:GetCollectibleNum(id)>0 end
function RNG()
    local r={s=1}
    function r:SetSeed(s) self.s=math.floor(s)%4294967296 if self.s==0 then self.s=1 end end
    function r:Next()
        local x=self.s
        x=x ~ ((x<<13)&0xffffffff); x=x ~ (x>>17); x=x ~ ((x<<5)&0xffffffff)
        self.s=x&0xffffffff
        return self.s
    end
    function r:RandomFloat() return self:Next()/4294967296 end
    function r:RandomInt(n) return self:Next()%n end
    return r
end
-- The engine's draw: the first PRE answer replaces it without a POST call.
ids,exhausted={1,2,3,4,5},false
pre,post={},{}
pool={RemoveCollectible=function() end}
function pool:GetCollectible(poolType,decrease,seed)
    for _,f in ipairs(pre) do local id=f(nil,poolType,decrease,seed) if id then return id end end
    local id=exhausted and 25 or ids[(seed*2654435761%4294967296)*#ids//4294967296+1]
    for _,f in ipairs(post) do local other=f(nil,id,poolType,decrease,seed) if other then return other end end
    return id
end
function Game() return {GetItemPool=function() return pool end,GetNumPlayers=function() return 1 end,
    GetLevel=function() return {GetCurrentRoomIndex=function() return ROOM end} end} end
-- EID's own notes. `cranes` are the InitSeeds of the machines in the room, `flipSeed`
-- the pedestal whose item behind is drawn next.
cranes,flipSeed={},nil
function withEID()
    EID={CraneItemType={},flipItemPositions={}}
    function EID:postGetCollectible(id,poolType)
        if poolType==CRANE then
            for _,seed in ipairs(cranes) do
                if not EID.CraneItemType[tostring(seed)] then EID.CraneItemType[tostring(seed)]=id break end
            end
        end
        if flipSeed then
            EID.flipItemPositions[ROOM]=EID.flipItemPositions[ROOM] or {}
            EID.flipItemPositions[ROOM][flipSeed]={id,67}
        end
        flipSeed=nil
    end
    table.insert(post,1,function(_,id,poolType) EID:postGetCollectible(id,poolType) end)
end
ConchBlessing={Locale={text=function() return "" end},printDebug=function() end,printError=error,
    ItemData={CONCH_PEARL={type="passive",id=PEARL},KRONOS={type="passive",id=OWN,pool={"ROOM_TREASURE"}}}}
Underdog=ConchBlessingRequire("scripts.items.collectibles.underdog")
Pearl=ConchBlessingRequire("scripts.items.collectibles.conch_pearl")
pre={Pearl.onPreGetCollectible,Underdog.onPreGetCollectible}
post={Pearl.onPostGetCollectible}
-- n draws for a new crane each, and n for a pedestal's item behind: how often EID names another item.
function wrongNotes(n)
    local crane,flip=0,0
    for s=1,n do
        cranes[#cranes+1]=s
        if EID.CraneItemType[tostring(s)]~=nil then crane=crane+1 end
        local prize=pool:GetCollectible(CRANE,true,s*7919)
        if EID.CraneItemType[tostring(s)]~=prize then crane=crane+1 end
        flipSeed=s
        local behind=pool:GetCollectible(0,true,s*104729)
        if EID.flipItemPositions[ROOM][s][1]~=behind then flip=flip+1 end
    end
    return crane,flip
end
'''


class EidDrawTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.globals().loadsource = lambda name: (ROOT / (name.replace('.', '/') + '.lua')).read_text(encoding='utf-8')
        self.lua.execute(SETUP)

    def run_lua(self, script):
        return self.lua.execute(script)

    def test_eid_names_the_item_that_appears(self):
        for held in ('', 'holder.inv[UNDERDOG]=1', 'holder.inv[UNDERDOG]=2', 'holder.inv[PEARL]=1', 'holder.inv[PEARL]=10'):
            with self.subTest(held=held):
                self.setUp()
                result = self.run_lua(f'withEID() {held} local a,b=wrongNotes(400) '
                                      'return a,b,Underdog._test.evidence().peeks-Underdog._test.evidence().draws,'
                                      'Pearl._test.evidence().redraws+Pearl._test.evidence().conversions')
                self.assertEqual(result[:2], (0, 0))
                # The draws did go through peeks or redraws that EID saw as well.
                self.assertGreater(result[2], 100) if 'UNDERDOG' in held else self.assertEqual(result[2], 0)
                self.assertGreater(result[3], 100) if 'PEARL' in held else self.assertEqual(result[3], 0)

    def test_a_draw_left_to_the_engine_is_noted_from_the_engine(self):
        result = self.run_lua('''
            withEID() holder.inv[UNDERDOG]=1 cranes={7} exhausted=true
            local prize=pool:GetCollectible(CRANE,true,99)
            flipSeed=7 pool:GetCollectible(0,true,99)
            return prize,EID.CraneItemType["7"],EID.flipItemPositions[ROOM][7]
        ''')
        self.assertEqual(result, (25, 25, None))

    def test_earlier_notes_and_other_rooms_stay(self):
        result = self.run_lua('''
            withEID() holder.inv[UNDERDOG]=2
            EID.CraneItemType["1"]=4 EID.CraneItemType["1Drop5"]=4
            EID.flipItemPositions={[ROOM]={[9]={3,20}},[90]={[9]={5,20}}}
            cranes={1}
            for s=1,200 do pool:GetCollectible(CRANE,true,s) pool:GetCollectible(0,true,s) end
            return EID.CraneItemType["1"],EID.CraneItemType["1Drop5"],EID.flipItemPositions[ROOM][9][1],EID.flipItemPositions[90][9][1]
        ''')
        self.assertEqual(result, (4, 4, 3, 5))

    def test_draws_work_without_eid_or_with_an_unknown_one(self):
        for eid in ('nil', '{}', '{CraneItemType={},flipItemPositions={}}'):
            with self.subTest(eid=eid):
                self.setUp()
                result = self.run_lua(f'EID={eid} holder.inv[UNDERDOG]=1 return pool:GetCollectible(CRANE,true,5)')
                self.assertIn(result, (1, 2, 3, 4, 5))


if __name__ == '__main__':
    unittest.main()
