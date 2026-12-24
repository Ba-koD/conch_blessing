"""Item code and the parts of StatsAPI that every mod shares (Lua 5.3 doubles).

StatsAPI's LoadFromSaveManager puts back every mod's rows of a player, and the
minimum an applyAddition takes is a floor for the whole stat, not for the
amount added.
"""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from lupa.lua53 import LuaRuntime  # noqa: E402
from test_player_identity_contracts import PRELUDE, ROOT  # noqa: E402

STEROIDS = {
    "injectable_steroids": ("injectablsteroids", "injectableSteroids", 903),
    "power_training": ("powertraining", "powerTraining", 902),
}
TIMES = {"luck": ("Luck", "TIME_LUCK", 22), "power": ("Damage", "TIME_POWER", 21)}


class StatsAPIUsage(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.globals().root = ROOT.as_posix()
        self.lua.execute(PRELUDE)

    def test_steroids_come_back_from_their_rolls_alone(self):
        for module, (table, saved, item) in STEROIDS.items():
            with self.subTest(module):
                self.setUp()
                # A run saved by an old version also holds a copy of the shared table.
                self.lua.execute(f'''
                    local loads=0; function UM:LoadFromSaveManager() loads=loads+1 end
                    require('scripts.items.collectibles.{module}')
                    local p=newPlayer(0,11)
                    runSaves[11]={{unifiedMultipliers={{}},{saved}={{{{damage=1.25,tears=1.1,range=1,luck=1}}}}}}
                    ConchBlessing.{table}.onGameStarted(nil,true)
                    assert(loads==0,'every mod went back to its saved rows')
                    local row=UM[p.hash] and UM[p.hash].add[{item}]
                    local _,value=next(row and row.Damage or {{}})
                    assert(value==1.25,'the saved roll was not registered: '..tostring(value))
                ''')

    def test_time_bonuses_never_lift_a_low_stat(self):
        for name, (stat, key, trinket) in TIMES.items():
            for low in (-3, 0.7):
                with self.subTest(name, low=low):
                    self.setUp()
                    self.lua.execute(f'''
                        -- The same floor StatsAPI applies.
                        for field,stat in pairs({{luck='Luck',damage='Damage'}}) do
                            ConchBlessing.stats[field].applyAddition=function(p,v,low)
                                p[stat]=p[stat]+v; if low then p[stat]=math.max(low,p[stat]) end
                            end
                        end
                        ConchBlessing.stats.BASE_STATS={{luck=0,damage=3.5}}
                        ConchBlessing.ItemData.{key}={{id={trinket}}}
                        require('scripts.items.trinkets.time_{name}')
                        local T=ConchBlessing.time{name}trinket
                        local p=newPlayer(0,11); p.{stat}={low}
                        T.getPlayerState(p).permanentBonus=0.5
                        T.onEvaluateCache(nil,p,CacheFlag.CACHE_{stat.upper()})
                        assert(near(p.{stat},{low}+0.5),'{stat} {low} became '..p.{stat})
                    ''')


if __name__ == "__main__":
    unittest.main()
