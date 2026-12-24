"""Starting or continuing a run keeps the multipliers other mods stored in StatsAPI.

StatsAPI loads every mod's rows when a run is continued. The core's own
game-start callback then reset the whole table, so another mod's saved bonus
(Item Synergy Plus's devil deals) was gone after each continue. StatsAPI 1.0.7
and older (no GetPlayerSlot) does not empty the table between runs, so there a
new run still has to start by dropping everything.
"""
import re
import unittest
from pathlib import Path

from lupa.lua53 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
CORE = ROOT / "scripts/conch_blessing_core.lua"

WORLD = r"""
CacheFlag = { CACHE_ALL = 65535 }
ModCallbacks = { MC_POST_GAME_STARTED = 15 }
Isaac = { ConsoleOutput = function() end }
player = {
    AddCacheFlags = function() end,
    EvaluateItems = function(self) self.evaluated = true end,
    GetPlayerType = function() return 0 end,
}
Isaac.GetPlayer = function() return player end
Game = function() return { GetNumPlayers = function() return 1 end } end
StatsAPI = { GetPlayerInstanceKey = function() return "s1" end }

um = {}
local function drop(rows, id, stat)
    if not rows[id] then return end
    rows[id][stat] = nil
    if not next(rows[id]) then rows[id] = nil end
end
function um:RemoveItemAddition(_, id, stat)
    drop(self.s1.itemAdditions, id, stat)
    drop(self.s1.itemAdditiveMultipliers, id, stat)
end
function um:RemoveItemMultiplier(_, id, stat)
    drop(self.s1.itemMultipliers, id, stat)
    self:RemoveItemAddition(_, id, stat)
end
function um:ResetPlayer() self.s1 = nil end
hudResets = 0
display = { ResetForNewGame = function() hudResets = hudResets + 1 end }

function loaded()
    um.s1 = {
        itemMultipliers = { [801] = { Damage = {}, Tears = {} }, [900] = { Damage = {} }, ISP_DEVIL = { Damage = {} } },
        itemAdditions = { [802] = { Tears = {} }, [900] = { Luck = {} } },
        itemAdditiveMultipliers = { [802] = { Range = {} }, ISP_DEVIL = { Tears = {} } },
        statMultipliers = {},
    }
end

mod = { AddCallback = function(_, _, fn) onGameStarted = fn end }
ConchBlessing = {
    stats = { unifiedMultipliers = um, multiplierDisplay = display },
    ItemData = { OX = { id = 801 }, KRONOS = { id = 802 }, MISSING = { id = -1 } },
}
ConchBlessing_MCM = { loadConfigFromSaveManager = function() end }
"""


def core_part():
    text = CORE.read_text(encoding="utf-8")
    start = text.index("function ConchBlessing.getUnifiedPlayerKey(")
    callback = text.index("mod:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, function(_, isContinued)", start)
    end = re.compile(r"^end\)$", re.M).search(text, callback).end()
    return text[start:end]


class ContinueMultipliersTests(unittest.TestCase):
    def start(self, continued, released=False):
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.execute(WORLD)
        if not released:
            lua.execute("function StatsAPI:GetPlayerSlot() return 0 end")
        lua.execute(core_part())
        lua.execute("loaded()")
        lua.globals().onGameStarted(None, continued)
        return lua

    def keys(self, lua, field):
        return {str(k) for k in lua.eval(f"um.s1.{field}")}

    def assert_only_ours_dropped(self, lua):
        self.assertIsNotNone(lua.eval("um.s1"), "the whole table was reset")
        self.assertEqual(self.keys(lua, "itemMultipliers"), {"900", "ISP_DEVIL"})
        self.assertEqual(self.keys(lua, "itemAdditions"), {"900"})
        self.assertEqual(self.keys(lua, "itemAdditiveMultipliers"), {"ISP_DEVIL"})
        self.assertEqual(lua.eval("hudResets"), 0, "other mods' HUD rows were dropped")
        self.assertTrue(lua.eval("player.evaluated"))

    def test_a_continued_run_keeps_other_mods_rows_and_drops_ours(self):
        for released in (False, True):
            with self.subTest(released=released):
                self.assert_only_ours_dropped(self.start(True, released))

    def test_a_new_run_keeps_what_other_mods_registered_before_it_started(self):
        self.assert_only_ours_dropped(self.start(False))

    def test_a_new_run_on_the_released_statsapi_starts_empty(self):
        lua = self.start(False, released=True)
        self.assertIsNone(lua.eval("um.s1"))
        self.assertEqual(lua.eval("hudResets"), 1)


if __name__ == "__main__":
    unittest.main()
