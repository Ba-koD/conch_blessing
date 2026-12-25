"""Every EID description modifier this mod registers, on subjects that are no pickup.

EID (main.lua, features/eid_grid_descriptions.lua) describes the spikes of
Sanguine Bond as item 5.100.692 and keeps the spikes, a GridEntity without Type
or ToPickup, as descObj.Entity; EID then runs every modifier on it, held item or
not. An error there takes EID's whole text off the screen each frame. The other
subjects are a held item (no Entity) and a crane game's prize (the machine).
Modules are loaded whole over doubles that answer anything; the EID side is only
its registration call. In game: Isaac-Mod-Checks/checks/conch_eid_spikes.lua.
"""
from pathlib import Path
import re
import unittest

from lupa.lua53 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / 'scripts'
HELPER = SCRIPTS / 'lib/eid_subject.lua'
# Its modifiers are built inside the startup of the whole registry: read only.
REGISTRY = SCRIPTS / 'conch_blessing_items.lua'
SOURCES = {p: p.read_text(encoding='utf-8') for p in SCRIPTS.rglob('*.lua') if 'dev' not in p.relative_to(SCRIPTS).parts}
OWNERS = sorted(p for p, text in SOURCES.items() if 'EID:addDescriptionModifier(' in text and p != REGISTRY)
# `ConchBlessing.x = ConchBlessing.x or {}`: the module's own table, never a double.
OWN_TABLE = re.compile(r'ConchBlessing\.(\w+)\s*=\s*ConchBlessing\.\1 or \{\}')
# The described entity's own methods and fields, or a copy of it, without the helper.
DIRECT = re.compile(r'descObj\.Entity\s*[:.]|=\s*descObj\.Entity\b')

SETUP = r'''
package=nil
-- Answers any field, call, index or arithmetic with itself.
local meta={}
Any=setmetatable({},meta)
meta.__index=function() return Any end
meta.__newindex=function() end
meta.__call=function() return Any end
for _,op in ipairs({'__add','__sub','__mul','__div','__mod','__unm','__band','__bor','__bnot','__shl','__shr','__idiv','__pow'}) do
    meta[op]=function() return Any end
end
meta.__concat=function() return '' end
meta.__len=function() return 0 end
meta.__lt=function() return false end
meta.__le=function() return false end
meta.__pairs=function() return function() end end
setmetatable(_G,{__index=function(_,k) if k~='REPENTOGON' then return Any end end})
local cache={}
function ConchBlessingRequire(name)
    if name=='scripts.lib.eid_subject' then
        if not cache[name] then cache[name]=load(loadsource(name),name)() end
        return cache[name]
    end
    return Any
end
EntityType=setmetatable({ENTITY_PICKUP=5},{__index=function() return 1 end})
PickupVariant=setmetatable({PICKUP_COLLECTIBLE=100},{__index=function() return 1 end})
CacheFlag=setmetatable({},{__index=function() return 1 end})
OWN=5001
Isaac=setmetatable({GetItemIdByName=function() return OWN end,GetCardIdByName=function() return 90 end,
    GetTrinketIdByName=function() return 91 end},{__index=function() return Any end})
ConchBlessing=setmetatable({PocketData=setmetatable({},{__index=function() return {id=90} end})},{__index=function() return Any end})
Game=function() return setmetatable({GetNumPlayers=function() return 1 end},{__index=function() return Any end}) end
modifiers={}
EID={addDescriptionModifier=function(_,name,condition,callback) modifiers[#modifiers+1]={name=name,condition=condition,callback=callback} end,
    ClosestPlayerTo=function() return nil end}
subjects={
    held=function() return nil end,
    spikes=function() return setmetatable({VarData=0},{__index=function(_,k)
        if k=='GetType' or k=='GetVariant' then return function() return 100 end end end}) end,
    machine=function() return {Type=6,Variant=16,SubType=0,Price=0,ToPickup=function() return nil end} end,
}
-- EID:applyDescriptionModifier for one modifier.
function describe(modifier,item,subject)
    -- Older modules pass one function that edits the description in place.
    assert(type(modifier.condition)=='function' and modifier.condition~=Any and modifier.callback~=Any,'the module\'s own functions')
    local d={ObjType=5,ObjVariant=100,ObjSubType=item,Description='text',Entity=subjects[subject]()}
    local result=modifier.condition(d)
    if type(result)=='table' then for _,callback in ipairs(result) do d=callback(d) end
    elseif result then d=modifier.callback(d) end
    return type(d)=='table' and type(d.Description)=='string', tostring(d and d.Description)
end
'''


def load(path, text=None):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.globals().loadsource = lambda name: (ROOT / (name.replace('.', '/') + '.lua')).read_text(encoding='utf-8')
    lua.execute(SETUP)
    for name in OWN_TABLE.findall(text or SOURCES[path]):
        lua.execute(f'rawset(ConchBlessing,"{name}",{{}})')
    lua.globals().chunk, lua.globals().chunkname = text or SOURCES[path], '@' + path.name
    lua.execute('assert(load(chunk,chunkname))()')
    return lua


def failures(lua):
    found = []
    for i in range(1, int(lua.eval('#modifiers')) + 1):
        for item in ('692', 'OWN'):
            for subject in ('held', 'spikes', 'machine'):
                ok, *rest = lua.eval(f"pcall(describe,modifiers[{i}],{item},'{subject}')")
                if not (ok and rest[0]):
                    found.append((lua.eval(f'modifiers[{i}].name'), item, subject, rest[-1]))
    return found


class EidSubjectTests(unittest.TestCase):
    def test_every_modifier_takes_a_subject_that_is_no_pickup(self):
        self.assertGreaterEqual(len(OWNERS), 9, 'the modules that register a modifier')
        for path in OWNERS:
            with self.subTest(path.name):
                lua = load(path)
                self.assertEqual(int(lua.eval('#modifiers')), SOURCES[path].count('EID:addDescriptionModifier('))
                self.assertEqual(failures(lua), [])

    def test_the_first_release_of_underdog_fails_here(self):
        path = SCRIPTS / 'items/collectibles/underdog.lua'
        old = SOURCES[path].replace('EidSubject.pickup(descObj)', 'descObj.Entity and descObj.Entity:ToPickup()')
        self.assertNotEqual(old, SOURCES[path])
        found = failures(load(path, old))
        self.assertEqual({(name, subject) for name, _, subject, _ in found}, {('ConchBlessing_UnderdogPreview', 'spikes')})
        self.assertIn('ToPickup', found[0][3])

    def test_gebo_lists_nothing_on_the_spikes(self):
        lua = load(SCRIPTS / 'items/cards/gebo.lua')
        lua.execute('''
            ConchBlessing.gebo.anyHolder=function() return true end
            ConchBlessing.gebo.eidLine=function() return ' may become' end
            local _,held=describe(modifiers[1],692,'held')
            local _,spikes=describe(modifiers[1],692,'spikes')
            assert(held=='text may become' and spikes=='text', held..' | '..spikes)
        ''')

    def test_only_the_helper_touches_the_described_entity(self):
        direct = [f'{p.relative_to(ROOT).as_posix()}:{text[:m.start()].count(chr(10)) + 1}'
                  for p, text in SOURCES.items() if p != HELPER for m in DIRECT.finditer(text)]
        self.assertEqual(direct, [])

    def test_the_helper_tells_a_pickup_from_the_rest(self):
        lua = load(HELPER)
        lua.execute('''
            local M=ConchBlessingRequire('scripts.lib.eid_subject')
            local item={Type=5}; function item:ToPickup() return self end
            assert(M.pickup({Entity=item})==item and not M.isGrid({Entity=item}))
            assert(M.pickup({Entity=subjects.spikes()})==nil and M.isGrid({Entity=subjects.spikes()}))
            assert(M.pickup({Entity=subjects.machine()})==nil and not M.isGrid({Entity=subjects.machine()}))
            assert(M.pickup({})==nil and not M.isGrid({}))
        ''')


if __name__ == '__main__':
    unittest.main()
