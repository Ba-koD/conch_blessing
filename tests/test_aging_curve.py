"""에이징 커브 (Aging Curve) and 유아 퇴행 (Infant Regression) through their
shipped Lua and the per-copy room clock they share (`scripts/lib/copy_ages.lua`).

The design (2026-12-01): Aging Curve ages from each copy's own pickup, one room
cleared at a time. Per copy at age a: damage 10 - 0.2a, tears 5 - 0.1a,
range 5 - 0.1a tiles, shot speed and speed 1 - 0.02a, with no floor of the
item's own, and luck 0.1 a room past the 30th room cleared. Infant
Regression (Binky's positive answer) carries Isaac through regression stages
by the rooms cleared since its oldest copy's pickup: child (tears x1.25,
damage x0.9, size x0.9), toddler from the 25th room (x1.6, x0.75, x0.8) and
newborn from the 50th (x2, x0.6, x0.7), through StatsAPI multipliers and the
size cache; while a player holds both, every room cleared makes each Aging
Curve copy a room younger. Covers the
curves, the per-copy ages (a late copy is a new prime, a lost copy takes the
newest, losing every copy forgets the record), the save gate before game start,
co-op ghosts, the synergy, the cache evaluation through StatsAPI and the room
clear handlers. These are Lua regressions with doubles, not proof of engine
behaviour (`cb test aging_curve`, `cb test infant_regression`).
"""
from pathlib import Path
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
CacheFlag={CACHE_DAMAGE=1,CACHE_FIREDELAY=2,CACHE_SHOTSPEED=4,CACHE_RANGE=8,CACHE_SPEED=16,CACHE_LUCK=1024,
    CACHE_SIZE=2048}
ModCallbacks={MC_POST_GAME_STARTED=15,MC_PRE_GAME_EXIT=17}
AGING,INFANT=31,32
added={}
callbacks={}
local function stat(name)
    return {applyAddition=function(player,amount) added[#added+1]={player=player,stat=name,amount=amount} end}
end
loaded=true
saves={}
SaveManager={IsLoaded=function() return loaded end,
    GetRunSave=function(player) saves[player]=saves[player] or {}; return saves[player] end}
ConchBlessing={stats={damage=stat('damage'),tears=stat('tears'),speed=stat('speed'),range=stat('range'),
    shotSpeed=stat('shotSpeed'),luck=stat('luck')},SaveManager=SaveManager}
function ConchBlessing:AddCallback(id,fn) callbacks[id]=callbacks[id] or {}; table.insert(callbacks[id],fn) end
Isaac={GetItemIdByName=function(name)
    if name=='Aging Curve' then return AGING elseif name=='Infant Regression' then return INFANT end
    return -1 end,
    GetPlayer=function(i) return players[i+1] end}
players={}
function GetPtrHash(p) return p end
function Game() return {GetNumPlayers=function() return #players end} end
function player(aging,infant)
    local p={copies={[AGING]=aging or 0,[INFANT]=infant or 0},flags=0,evaluated=0,ghost=false,SpriteScale=1}
    function p:GetCollectibleNum(id) return self.copies[id] or 0 end
    function p:AddCacheFlags(f) self.flags=self.flags|f end
    function p:EvaluateItems() self.evaluated=self.evaluated+1 end
    function p:Exists() return true end
    function p:IsCoopGhost() return self.ghost end
    players[#players+1]=p
    return p
end
function fire(id) for _,fn in ipairs(callbacks[id] or {}) do fn() end end
A=ConchBlessingRequire('scripts.items.collectibles.aging_curve')
I=ConchBlessingRequire('scripts.items.collectibles.infant_regression')
ages=ConchBlessingRequire('scripts.lib.copy_ages')
fire(ModCallbacks.MC_POST_GAME_STARTED)
function list(t)
    if not t then return 'nil' end
    local out={}
    for i,v in ipairs(t) do out[i]=string.format('%g',v) end
    return table.concat(out,',')
end
function evaluate(p)
    added={}
    p.SpriteScale=1
    for _,flag in ipairs({1,2,4,8,16,1024,2048}) do A.onEvaluateCache(nil,p,flag); I.onEvaluateCache(nil,p,flag) end
    local out={}
    for _,a in ipairs(added) do out[#out+1]=a.stat..'='..string.format('%.4f',a.amount) end
    return table.concat(out,' ')
end
function clears(n) for _=1,n do assert(A.onRoomClear()==nil); assert(I.onRoomClear()==nil) end end
'''


class AgingCurveTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.globals().loadsource = source
        self.lua.execute(SETUP)

    def run_lua(self, code):
        return self.lua.execute(code)

    def test_registry_rows_and_text(self):
        registry = (ROOT / 'scripts/conch_blessing_items.lua').read_text(encoding='utf-8')
        aging = registry[registry.index('    AGING_CURVE = {'):registry.index('    CEREAL = {')]
        self.assertIn('origin = { id = CollectibleType.COLLECTIBLE_GROWTH_HORMONES, type = "collectible" }', aging)
        self.assertIn('flag = "neutral"', aging)
        self.assertIn('stackable = true', aging)
        self.assertIn('evaluateCache = "agingCurve.onEvaluateCache"', aging)
        self.assertIn('postRoomClear = "agingCurve.onRoomClear"', aging)
        self.assertNotIn('postNewLevel', aging)
        for flag in ('damage', 'firedelay', 'speed', 'range', 'shotspeed', 'luck'):
            self.assertIn(flag, aging[aging.index('cache = '):].split('\n')[0])
        start = registry.index('    INFANT_REGRESSION = {')  # this row only, not the rows appended after it
        infant = registry[start:registry.index('\n    },\n', start)]
        self.assertIn('origin = { id = CollectibleType.COLLECTIBLE_BINKY, type = "collectible" }', infant)
        self.assertIn('flag = "positive"', infant)
        self.assertNotIn('stackable', infant, 'more copies change nothing')
        self.assertIn('cache = "firedelay damage size"', infant)
        self.assertIn('evaluateCache = "infantRegression.onEvaluateCache"', infant)
        self.assertIn('postRoomClear = "infantRegression.onRoomClear"', infant)
        self.assertIn('postUpdate = "infantRegression.onUpdate"', infant)
        self.assertIn('[{ type = "collectible", name = "Aging Curve" }] = "aging_curve"', infant)
        for lang in ('en', 'kr', 'urimal'):
            text = (ROOT / f'scripts/locale/{lang}.lua').read_text(encoding='utf-8')
            for key, numbers in (('AGING_CURVE', ('+10', '+5', '+1.0', '-0.2', '-0.1', '-0.02',
                                                  '30', '0.1')),
                                 ('INFANT_REGRESSION', ('x1.25', 'x0.9', '25', 'x1.6', 'x0.75', '50', 'x2',
                                                        'x0.6'))):
                entry = text[text.index(key + ' = {'):]
                entry = entry[:entry.index('\n        },\n')]
                self.assertNotIn('REPENTOGON', entry, (lang, key))
                for number in numbers:
                    self.assertIn(number, entry, (lang, key, number))
            self.assertIn('aging_curve = ', text[text.index('INFANT_REGRESSION = {'):])

    def test_the_aging_formulas(self):
        result = self.run_lua('''
            local out={}
            for _,field in ipairs({'damage','tears','range','shotSpeed','speed','luck'}) do
                local row={}
                for _,age in ipairs({0,1,10,20,50,60,-10}) do row[#row+1]=string.format('%g',A._test.amount(field,age)) end
                out[#out+1]=field..':'..table.concat(row,',')
            end
            return table.concat(out,' ')
        ''')
        self.assertEqual(result,
                         'damage:10,9.8,8,6,0,-2,12 tears:5,4.9,4,3,0,-1,6 '
                         'range:200,196,160,120,0,-40,240 shotSpeed:1,0.98,0.8,0.6,0,-0.2,1.2 '
                         'speed:1,0.98,0.8,0.6,0,-0.2,1.2 luck:0,0,0,0,2,3,0')

    def test_the_regression_stages(self):
        result = self.run_lua('''
            local row={}
            for _,rooms in ipairs({0,24,25,49,50,100}) do row[#row+1]=I._test.stageAt(rooms) end
            return table.concat(row,',')
        ''')
        self.assertEqual(result, '1,1,2,2,3,3')

    def test_a_new_copy_starts_at_its_prime(self):
        result = self.run_lua('local p=player(1); return evaluate(p), list(A.ages(p))')
        self.assertEqual(result, ('damage=10.0000 tears=5.0000 shotSpeed=1.0000 range=200.0000 speed=1.0000', '0'))

    def test_room_clears_age_every_copy_from_its_own_pickup(self):
        result = self.run_lua('''
            local p=player(1); A.ages(p); clears(10)
            p.copies[AGING]=2; local a=list(A.ages(p)); clears(10)
            return a, list(A.ages(p)), evaluate(p), p.evaluated>0
        ''')
        self.assertEqual(result[0], '10,0')
        self.assertEqual(result[1], '20,10')
        # 6 + 8 damage, 3 + 4 tears, 120 + 160 range, 0.6 + 0.8 speeds
        self.assertEqual(result[2], 'damage=14.0000 tears=7.0000 shotSpeed=1.4000 range=280.0000 speed=1.4000')
        self.assertTrue(result[3])

    def test_fifty_rooms_leave_only_luck_and_past_it_the_stats_go_negative(self):
        result = self.run_lua('''
            local p=player(1); A.ages(p); clears(50); local at50=evaluate(p); clears(10)
            return at50, evaluate(p)
        ''')
        self.assertEqual(result[0], 'luck=2.0000')
        self.assertEqual(result[1], 'damage=-2.0000 tears=-1.0000 shotSpeed=-0.2000 range=-40.0000 '
                                    'speed=-0.2000 luck=3.0000')

    def test_a_lost_copy_takes_the_newest_and_losing_all_forgets(self):
        result = self.run_lua('''
            local p=player(1); A.ages(p); clears(5); p.copies[AGING]=2; A.ages(p); clears(5)
            p.copies[AGING]=1; local one=list(A.ages(p))
            p.copies[AGING]=0; evaluate(p); local gone=saves[p].agingCurve==nil
            p.copies[AGING]=1
            return one, gone, list(A.ages(p))
        ''')
        self.assertEqual(result, ('10', True, '0'))

    def test_infant_regression_turns_the_clock_back_past_the_prime(self):
        result = self.run_lua('''
            local p=player(1); A.ages(p); clears(20)
            p.copies[INFANT]=1; I._test.tracker.ages(p); clears(30)
            local a,i=list(A.ages(p)),list(I._test.tracker.rooms(p))
            local both=evaluate(p)
            p.copies[INFANT]=0; clears(5)
            return a, i, both, list(A.ages(p))
        ''')
        self.assertEqual(result[0], '-10')
        self.assertEqual(result[1], '30')
        # Aging Curve at -10: damage 12, tears 6, range 240, speeds 1.2; its
        # luck follows the 50 rooms it has seen cleared (user decision
        # 2026-12-01: luck keeps rising). Infant Regression adds nothing: its
        # stages are multipliers.
        self.assertEqual(result[2], 'damage=12.0000 tears=6.0000 shotSpeed=1.2000 range=240.0000 '
                                    'speed=1.2000 luck=2.0000')
        self.assertEqual(result[3], '-5')

    def test_rooms_cleared_only_grow_while_the_age_runs_back(self):
        result = self.run_lua('''
            local p=player(1,1); A.ages(p); clears(4); p.copies[AGING]=2; A.ages(p); clears(2)
            return list(A.ages(p)), list(A._test.tracker.rooms(p))
        ''')
        self.assertEqual(result, ('-6,-2', '6,2'))

    def test_the_step_follows_the_holder_of_infant_regression_only(self):
        result = self.run_lua('''
            local a=player(1,1); local b=player(1,0); A.ages(a); A.ages(b); clears(3)
            return list(A.ages(a)), list(A.ages(b)), A._test.stepFor(true), A._test.stepFor(false)
        ''')
        self.assertEqual(result, ('-3', '3', -1, 1))

    def test_nothing_is_read_or_written_before_game_start(self):
        result = self.run_lua('''
            fire(ModCallbacks.MC_PRE_GAME_EXIT)
            local p=player(1); clears(3)
            local before=evaluate(p)
            local touched=saves[p]~=nil
            fire(ModCallbacks.MC_POST_GAME_STARTED)
            return before, touched, list(A.ages(p)), p.evaluated
        ''')
        self.assertEqual(result[0], '')
        self.assertFalse(result[1])
        self.assertEqual(result[2], '0')
        self.assertGreaterEqual(result[3], 1, 'game start evaluates every holder again')

    def test_an_unloaded_save_is_left_alone(self):
        result = self.run_lua('loaded=false; local p=player(1); clears(2); return evaluate(p), saves[p]==nil')
        self.assertEqual(result, ('', True))

    def test_a_coop_ghost_does_not_age(self):
        result = self.run_lua('''
            local p=player(1); A.ages(p); p.ghost=true; clears(4); p.ghost=false
            return list(A.ages(p))
        ''')
        self.assertEqual(result, '0')

    def test_non_holders_get_nothing_and_keep_no_record(self):
        result = self.run_lua('local p=player(0,0); clears(3); return evaluate(p), saves[p] and saves[p].agingCurve')
        self.assertEqual(result, ('', None))

    def test_the_stage_follows_the_oldest_copy_and_shrinks_isaac(self):
        result = self.run_lua('''
            local p=player(0,1); I._test.tracker.ages(p); clears(30); p.copies[INFANT]=2
            evaluate(p)
            local toddler=string.format('%.2f',p.SpriteScale)
            clears(20); evaluate(p)
            return toddler, string.format('%.2f',p.SpriteScale), (I.stage(p))
        ''')
        self.assertEqual(result, ('0.80', '0.70', 3))

    def test_the_multipliers_follow_the_stage_and_leave_with_the_item(self):
        result = self.run_lua('''
            local state={}
            local um={}
            function um:SetItemMultiplier(p,id,stat,v) state[p]=state[p] or {itemMultipliers={}}
                state[p].itemMultipliers[id]=state[p].itemMultipliers[id] or {}
                state[p].itemMultipliers[id][stat]={value=v} end
            function um:RemoveItemMultiplier(p,id,stat) state[p].itemMultipliers[id][stat]=nil end
            ConchBlessing.stats.unifiedMultipliers=um
            ConchBlessing.getUnifiedMultiplierState=function(p) return state[p] end
            local p=player(0,1)
            local function read()
                local row=state[p] and state[p].itemMultipliers[INFANT] or {}
                return string.format('%s/%s', tostring(row.Tears and row.Tears.value), tostring(row.Damage and row.Damage.value))
            end
            I.onUpdate(); local child=read()
            clears(25); local toddler=read()
            clears(25); local newborn=read()
            local before=p.evaluated; I.onUpdate(); I.onUpdate(); local quiet=p.evaluated==before
            p.copies[INFANT]=0; I.onUpdate(); local gone=read()
            p.copies[INFANT]=1; I.onUpdate(); local again=read()
            return child, toddler, newborn, quiet, gone, again
        ''')
        self.assertEqual(result, ('1.25/0.9', '1.6/0.75', '2/0.6', True, 'nil/nil', '1.25/0.9'))

if __name__ == '__main__':
    unittest.main()
