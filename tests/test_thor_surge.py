"""The Thor set's gauge and surge through the shipped Lua (docs/systems/thor_set.md):
the gauge counted in the holder's own bolts, the drain that grows to a ceiling,
the lightning that refills it, the completion's one volley, and what is saved.
Lua regressions with doubles, not proof of engine behaviour (`cb test mjolnir
thor_complete`, `thor_gauge`, `thor_volley`, `thor_endless`).
"""
from pathlib import Path
import unittest

from lupa.lua53 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]


def source(name):
    return (ROOT / (name.replace('.', '/') + '.lua')).read_text(encoding='utf-8')


SETUP = r'''
package=nil
saved={}
local stubs={
    ['scripts.lib.sound_volume']={volume=function(v) return v end},
    ['scripts.lib.damage_provenance']={},
    ['scripts.lib.run_save_cache']={player=function() return saved end},
    ['scripts.locale.init']={text=function() return '' end, textIn=function() return '' end},
    ['scripts.entities.definitions']=setmetatable({},{__index=function() return {} end}),
}
ConchBlessingRequire=function(name) return stubs[name] or error('unexpected require '..name) end
Vector=setmetatable({},{__call=function(_,x,y)
    return setmetatable({X=x,Y=y},{__add=function(a,b) return Vector(a.X+b.X,a.Y+b.Y) end,
        __sub=function(a,b) return Vector(a.X-b.X,a.Y-b.Y) end, __mul=function(a,b) return Vector(a.X*b,a.Y*b) end,
        __index={Length=function(v) return math.sqrt(v.X*v.X+v.Y*v.Y) end}}) end})
Color=function(...) return {...} end
EntityPtr=function(e) return {Ref=e} end
GetPtrHash=function(e) return e.hash end
CacheFlag={CACHE_FLYING=128}
EntityFlag={FLAG_FRIENDLY=1}
frame=100
stage=1
function Game() return {GetFrameCount=function() return frame end, GetNumPlayers=function() return 1 end,
    Darken=function() end, GetLevel=function() return {GetStage=function() return stage end} end} end
SFXManager=function() return {Play=function() end} end
p={hash=1,Damage=4,Position=Vector(100,100),Velocity=Vector(0,0)}
function p:ToPlayer() return self end
function p:Exists() return true end
function p:IsDead() return false end
function p:AddCacheFlags() end
function p:EvaluateItems() end
enemies={}
function enemy(hash)
    local e={hash=hash,Position=Vector(200,100),taken={}}
    function e:ToNPC() return self end
    function e:Exists() return true end
    function e:IsDead() return false end
    function e:IsVulnerableEnemy() return true end
    function e:HasEntityFlags() return false end
    enemies[#enemies+1]=e
    return e
end
Isaac={GetItemIdByName=function(n) return #n end, GetSoundIdByName=function() return 1 end,
    GetEntityVariantByName=function() return 0 end, GetPlayer=function() return p end,
    GetRoomEntities=function() return enemies end}
ConchBlessing={}
rings={}
-- Mjolnir's own strike, as mjolnir.lua has it: the volley's bolts never reach `struck`.
ConchBlessing.mjolnir={addBolt=function() end, thunderRing=function(_,_,harmless) rings[#rings+1]=harmless end,
    strike=function(player,npc,scale,second,volley)
        local damage=player.Damage*T.boltDamage(player)*scale
        npc.taken[#npc.taken+1]=damage
        if not volley then T.struck(player,npc,npc.Position,damage,scale,second) end
    end}
T=load(source('scripts.items.sets.thor'),'thor')()
T.active=function() return true end
T.setup({API_VERSION=1, RegisterSet=function() end,
    IsSetModCostumeEnabled=function() return false end,
    AddSetCallback=function(_,_,fn) complete=fn end})
function strike(e,scale) ConchBlessing.mjolnir.strike(p,e,scale or 1) end
function state() return T._test.state(p) end
function tick() frame=frame+1; T.onUpdate() end
-- How long a full gauge's surge lasts with `strikes(age)` bolts an update (at most `limit`).
function surge(limit, strikes)
    tick()
    state().gauge=T.gaugeFull()
    tick()
    assert(state().surge,'no surge')
    for age=1,limit do
        for _=1,strikes and strikes(age) or 0 do strike(target) end
        tick()
        if not state().surge then return age end
    end
    return nil
end
target=enemy(9)
'''


class ThorSurgeTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.globals().source = source
        self.lua.execute(SETUP)

    def run_lua(self, code):
        return self.lua.execute(code)

    def test_a_bolt_of_20_fills_a_gauge_of_2000_whatever_the_stage_and_damage(self):
        # User: "대략 번개데미지가 20이라면 게이지는 2000정도로 되게".
        for damage, stage in ((4, 1), (4, 11), (50, 6)):
            got = self.run_lua(f'''
                p.Damage,stage={damage},{stage}; tick(); state().gauge=0; target.taken={{}}
                strike(target)
                return target.taken[1], state().gauge, T.gaugeFull()''')
            self.assertAlmostEqual(got[1], 1)
            self.assertAlmostEqual(got[0] / got[1] * got[2], 100 * 5 * damage)
        self.assertEqual(100 * 5 * 4, 2000)

    def test_a_weaker_bolt_fills_less(self):
        self.assertAlmostEqual(self.run_lua('tick(); strike(target,0.5); return state().gauge'), 0.5)

    def test_with_no_lightning_a_full_gauge_lasts_five_seconds(self):
        self.assertEqual(self.run_lua('return surge(1000)'), 150)

    def test_the_drain_only_grows_up_to_ten_times_its_start(self):
        # User: "점점 소모폭이 커지게", then "좀 더 빡세게".
        got = self.run_lua('''
            local prior=T.drain(0)
            for age=1,675 do assert(T.drain(age)>prior,age); prior=T.drain(age) end
            return T.drain(150)/T.drain(0), T.drain(675)/T.drain(0), T.drain(5000)/T.drain(0)''')
        for ratio, want in zip(got, (3, 10, 10)):
            self.assertAlmostEqual(ratio, want)

    def test_only_striking_faster_than_the_ceiling_keeps_the_surge(self):
        # User, of the choices offered: "많이 때리면 무한". A bolt in the surge strikes twice.
        slow = self.run_lua('return surge(5000, function(age) return age%5==0 and 1 or 0 end)')
        self.assertGreater(slow, 180)
        self.assertLess(slow, 240)
        fast = self.run_lua('return surge(5000, function() return 1 end)')    # 60 bolts a second, twice each
        self.assertGreater(fast, 540)
        self.assertLess(fast, 640)
        self.assertIsNone(self.run_lua('return surge(5000, function() return 2 end)'))

    def test_each_surge_begins_at_the_first_drain_again(self):
        self.assertEqual(tuple(self.run_lua('local a=surge(1000); return a, surge(1000)')), (150, 150))

    def test_completing_the_set_strikes_every_enemy_once_and_starts_no_surge(self):
        # User: "토르세트 처음 완성하면 번개치는걸로하고"; "번개 피해만 추가".
        got = self.run_lua('''
            local far=enemy(10); far.Position=Vector(500,300)
            complete(p,nil,true,'progress')
            for _=1,30 do tick() end
            return #target.taken, target.taken[1], #far.taken, far.taken[1], state().gauge, state().surge, rings[1]''')
        self.assertEqual(tuple(got), (1, 20, 1, 20, 0, False, True))

    def test_a_run_started_or_continued_with_the_set_strikes_nothing(self):
        self.assertEqual(self.run_lua('''
            complete(p,nil,true,'bootstrap'); for _=1,30 do tick() end; return #target.taken'''), 0)

    def test_a_continued_surge_keeps_its_gauge_and_its_drain(self):
        got = self.run_lua('''
            surge(60); local gauge,age=state().gauge,state().age
            T.onGameExit(); T.onGameStarted(); tick()
            return gauge, age, state().gauge, state().age, state().surge, T.drain(age+1)''')
        self.assertTrue(got[4])
        self.assertEqual(got[3], got[1] + 1)
        self.assertAlmostEqual(got[2], got[0] - got[5])

    def test_a_gauge_saved_as_damage_starts_over(self):
        self.assertEqual(self.run_lua('''
            saved.thorSet={gauge=310,surge=false}; T.onGameStarted(); tick()
            return state().gauge'''), 0)


if __name__ == '__main__':
    unittest.main()
