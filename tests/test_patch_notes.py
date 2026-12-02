"""패치노트 (Patch Notes) through its shipped Lua: the user's design (2026-12-02)
is Dataminer's neutral answer, a balance patch every new floor that adds up:
two different stats of six, each x1.2 or x0.8 (luck included, multiplied
like every other stat), or now
and then a special patch (hotfix cancels the latest nerf, big update patches
four stats, rollback undoes the previous floor, emergency maintenance gives 5
coins, bombs and keys and no patch, working-as-intended applies the latest
nerf again, balance changes lower the highest stat and raise the lowest,
season reset deletes every patch, bug fix removes the curses), an ordinary
patch when the special has nothing to act on. Covers the rolls, every kind,
the record, StatsAPI's multipliers and luck, the floor callback and the
banner. These are Lua regressions with doubles, not proof of engine
behaviour (`cb test patch_notes`).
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
CacheFlag={CACHE_LUCK=1024,CACHE_ALL=0xffff}
ModCallbacks={}
NOTES=900
loaded=true
saves={}
SaveManager={IsLoaded=function() return loaded end,
    GetRunSave=function(player) saves[player]=saves[player] or {}; return saves[player] end}
mults={}
um={}
function um:SetItemMultiplier(p,id,stat,v) mults[p]=mults[p] or {}; mults[p][stat]={value=v} end
function um:RemoveItemMultiplier(p,id,stat) if mults[p] then mults[p][stat]=nil end end
luckAdded={}
ConchBlessing={SaveManager=SaveManager,
    stats={unifiedMultipliers=um,luck={applyAddition=function(p,a) luckAdded[#luckAdded+1]=a end}},
    getUnifiedMultiplierState=function(p) return {itemMultipliers={[NOTES]=mults[p] or {}}} end,
    Locale={text=function(path,...) local a={...}; for i,v in ipairs(a) do a[i]=tostring(v) end
        return path..(#a>0 and (':'..table.concat(a,'|')) or '') end}}
function GetPtrHash(p) return p end
shown={}
curses=0
stage=2
level={}
function level:GetStage() return stage end
function level:GetCurses() return curses end
function level:RemoveCurses(c) curses=curses & ~c end
function level:UpdateVisibility() end
players={}
function Game() return {GetLevel=function() return level end,
    GetSeeds=function() return {GetStageSeed=function(_,s) return 1000+s end,GetStartSeed=function() return 7 end} end,
    GetNumPlayers=function() return #players end,
    GetHUD=function() return {ShowItemText=function(_,a,b) shown[#shown+1]=a..' / '..b end} end} end
Isaac={GetItemIdByName=function(n) return n=='Patch Notes' and NOTES or -1 end,GetPlayer=function(i) return players[i+1] end}
function player(copies,seed)
    local p={copies=copies or 1,InitSeed=seed or 11,dead=false,coins=0,bombs=0,keys=0,evaluated=0}
    function p:GetCollectibleNum(id) return id==NOTES and self.copies or 0 end
    function p:Exists() return true end
    function p:IsDead() return self.dead end
    function p:AddCacheFlags() end
    function p:EvaluateItems() self.evaluated=self.evaluated+1 end
    function p:AddCoins(n) self.coins=self.coins+n end
    function p:AddBombs(n) self.bombs=self.bombs+n end
    function p:AddKeys(n) self.keys=self.keys+n end
    players[#players+1]=p
    return p
end
M=ConchBlessingRequire('scripts.items.collectibles.patch_notes')
T=M._test
M.onGameStarted()
function fresh() return {changes={},floors={},season=1,minor=0} end
function active(r)
    local out={}
    for _,c in ipairs(r.changes) do if c.active then out[#out+1]=c.stat..(c.dir>0 and '+' or '-') end end
    return table.concat(out,' ')
end
function add(r,stat,dir) r.changes[#r.changes+1]={stat=stat,dir=dir,active=true}
    r.floors[#r.floors+1]={kind='patch',added={#r.changes},toggled={}} end
'''


class PatchNotesTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.globals().loadsource = source
        self.lua.execute(SETUP)

    def run_lua(self, code):
        return self.lua.execute(code)

    def test_registry_row_and_text(self):
        registry = (ROOT / 'scripts/conch_blessing_items.lua').read_text(encoding='utf-8')
        row = registry[registry.index('    PATCH_NOTES = {'):registry.index('    -- The twelve zodiac items')]
        self.assertIn('origin = { id = CollectibleType.COLLECTIBLE_DATAMINER, type = "collectible" }', row)
        self.assertIn('flag = "neutral"', row)
        self.assertNotIn('stackable', row)
        self.assertNotIn('cache =', row)
        self.assertNotIn('evaluateCache', row)
        self.assertIn('postNewLevel = "patchNotes.onNewLevel"', row)
        kr = (ROOT / 'scripts/locale/kr.lua').read_text(encoding='utf-8')
        entry = kr[kr.index('PATCH_NOTES = {'):]
        entry = entry[:entry.index('\n        },\n')]
        # the user's lines of 2026-12-02, verbatim, each behind its icon with
        # its chance after the name (user request the same day)
        for line in ('#{{ArrowUp}} 핫픽스(4%) : 최근 하향 취소', '#{{ArrowUpDown}} 대규모 업데이트(4%) : 능력치 4개를 상/하향',
                     '#{{ConchPatchRollback}} 롤백(3%) : 직전 패치 되돌리기',
                     '#{{Warning}} 긴급 점검(3%) : 패치 없음(동전, 폭탄, 열쇠 5개씩)',
                     '#{{ArrowDown}} 의도된 사항(2%) : 하향 한번 더',
                     '#{{ConchPatchBalance}} 밸런스 조정(2%) : 가장 높은건 하향, 가장 낮은건 상향',
                     '#{{ConchPatchSeasonReset}} 시즌 초기화(0.5%) : 패치 전부 삭제', '#{{ConchPatchBugFix}} 버그 수정(1.5%) : 저주 없애기'):
            self.assertIn(line, entry)
        self.assertNotIn('REPENTOGON', entry)

    def test_the_eid_icons_match_their_sheet_and_are_registered(self):
        import re
        anm2 = (ROOT / 'resources/gfx/ui/conch_patch_notes_eid.anm2').read_text(encoding='utf-8')
        frames = dict((name, int(width)) for name, width in re.findall(
            r'<Animation Name="(\w+)".*?Width="(\d+)" Height="11"', anm2, re.S))
        result = self.run_lua('''
            local added={}
            EID={addIcon=function(_,name,anim,frame,w,h,left,top,sprite)
                added[#added+1]=table.concat({name,anim,frame,w,h,left,top,tostring(sprite.path),tostring(sprite.sheet)},',') end}
            Sprite=function() return {Load=function(self,path) self.path=path end,
                ReplaceSpritesheet=function(self,layer,sheet) self.sheet=sheet end, LoadGraphics=function() end} end
            M.addEIDIcons(); M.addEIDIcons()
            table.sort(added)
            return table.concat(added,';')
        ''')
        self.assertEqual(result.split(';'), sorted(
            '%s,%s,0,%d,9,1,0,gfx/ui/conch_patch_notes_eid.anm2,gfx/ui/conch_patch_notes_eid.png' % ('ConchPatch' + anim, anim, width + 2)
            for anim, width in frames.items()))
        self.assertEqual(len(frames), 4)
        # the game reads an anm2's sheet path relative to the anm2's own folder
        sheet = re.search(r'<Spritesheet Path="([^"]+)"', anm2).group(1)
        self.assertTrue((ROOT / 'resources/gfx/ui' / sheet).is_file(), sheet)
        for lang in ('kr', 'en', 'urimal'):
            text = (ROOT / ('scripts/locale/%s.lua' % lang)).read_text(encoding='utf-8')
            for anim in frames:
                self.assertEqual(text.count('{{ConchPatch%s}}' % anim), 1, (lang, anim))

    def test_the_written_chances_are_the_module_chances(self):
        import re
        specials = self.run_lua('''
            local out={}
            for _,s in ipairs(M.data.specials) do out[#out+1]=s.key..'='..s.chance end
            return table.concat(out,' ')
        ''').split()
        chances = [float(s.split('=')[1]) for s in specials]
        order = ['hotfix', 'big_update', 'rollback', 'maintenance', 'intended', 'balance', 'season_reset', 'bug_fix']
        by_key = dict(s.split('=') for s in specials)

        def eid(lang):
            text = (ROOT / ('scripts/locale/%s.lua' % lang)).read_text(encoding='utf-8')
            entry = text[text.index('PATCH_NOTES = {'):]
            entry = entry[entry.index('eid = {'):entry.index('\n            },\n')]
            return re.findall(r'"(.*)",', entry)

        def urimal(percent):
            # canonical 할·푼·리·모, zero parts left out
            tenths = round(percent * 100)
            parts = []
            for unit, size in (('할', 1000), ('푼', 100), ('리', 10), ('모', 1)):
                if tenths >= size:
                    parts.append('%d%s' % (tenths // size, unit))
                    tenths %= size
            return ' '.join(parts)

        total = sum(chances)
        for lang, fmt in (('kr', lambda p: '%g%%' % p), ('en', lambda p: '%g%%' % p), ('urimal', urimal)):
            lines = eid(lang)
            self.assertIn(fmt(round(total * 100, 4)), lines[1], lang)
            for line, key in zip(lines[2:], order):
                self.assertIn('(%s)' % fmt(float(by_key[key]) * 100), line, (lang, key))

    def test_the_special_patches_and_their_chances(self):
        result = self.run_lua('''
            local out={}
            for _,v in ipairs({0,0.039,0.04,0.079,0.08,0.109,0.11,0.139,0.14,0.159,0.16,0.179,0.18,0.194,0.195,0.199,0.2,0.99}) do
                out[#out+1]=T.kindOf(v) end
            return table.concat(out,' ')
        ''')
        self.assertEqual(result, 'hotfix hotfix big_update big_update rollback rollback maintenance maintenance '
                                 'intended intended balance balance bug_fix bug_fix season_reset season_reset patch patch')

    def test_rolls_follow_the_chances_and_directions_are_even(self):
        result = self.run_lua('''
            local kinds,ups,n={},0,0
            for seed=1,200000 do
                local k=T.kindOf(T.roll(seed*2654435761,0)); kinds[k]=(kinds[k] or 0)+1
            end
            for seed=1,20000 do
                for _,p in ipairs(T.pickStats(seed*40503,2,1)) do n=n+1; if p.dir>0 then ups=ups+1 end end
            end
            return kinds.patch/200000, kinds.hotfix/200000, kinds.season_reset/200000, ups/n
        ''')
        self.assertAlmostEqual(result[0], 0.80, delta=0.005)
        self.assertAlmostEqual(result[1], 0.04, delta=0.002)
        self.assertAlmostEqual(result[2], 0.005, delta=0.001)
        self.assertAlmostEqual(result[3], 0.5, delta=0.01)

    def test_a_patch_rolls_different_stats(self):
        result = self.run_lua('''
            local ok=true
            for seed=1,500 do
                for _,count in ipairs({2,4}) do
                    local seen,picks={},T.pickStats(seed,count,1)
                    if #picks~=count then ok=false end
                    for _,p in ipairs(picks) do if seen[p.stat] then ok=false end; seen[p.stat]=true end
                end
            end
            local a,b=T.pickStats(77,2,1),T.pickStats(77,2,1)
            return ok, a[1].stat==b[1].stat and a[2].dir==b[2].dir
        ''')
        self.assertEqual(result, (True, True))

    def test_an_ordinary_patch_and_a_big_update(self):
        result = self.run_lua('''
            local r=fresh(); local f=T.applyFloor(r,5,false,'patch')
            local r2=fresh(); local g=T.applyFloor(r2,5,false,'big_update')
            return f.kind, #f.added, g.kind, #g.added, r.minor, r2.minor
        ''')
        self.assertEqual(result, ('patch', 2, 'big_update', 4, 1, 1))

    def test_hotfix_cancels_the_latest_nerf(self):
        result = self.run_lua('''
            local r=fresh(); add(r,'Tears',-1); add(r,'Range',1); add(r,'Speed',-1)
            local f=T.applyFloor(r,5,false,'hotfix')
            local empty=fresh(); local g=T.applyFloor(empty,5,false,'hotfix')
            return f.kind, active(r), g.kind
        ''')
        self.assertEqual(result, ('hotfix', 'Tears- Range+', 'patch'))

    def test_working_as_intended_nerfs_the_latest_nerf_again(self):
        result = self.run_lua('''
            local r=fresh(); add(r,'Tears',-1); add(r,'Range',1)
            local f=T.applyFloor(r,5,false,'intended')
            local g=T.applyFloor(fresh(),5,false,'intended')
            return f.kind, active(r), g.kind
        ''')
        self.assertEqual(result, ('intended', 'Tears- Range+ Tears-', 'patch'))

    def test_rollback_undoes_the_previous_floor_and_a_rollback_of_it_redoes_it(self):
        result = self.run_lua('''
            local r=fresh(); add(r,'Tears',-1)
            T.applyFloor(r,5,false,'hotfix')            -- Tears- cancelled
            local before=active(r)
            local f=T.applyFloor(r,5,false,'rollback')  -- the hotfix undone
            local after=active(r)
            local g=T.applyFloor(r,5,false,'rollback')  -- the rollback undone
            local m=fresh(); T.applyFloor(m,5,false,'maintenance')
            local h=T.applyFloor(m,5,false,'rollback')  -- nothing to undo
            return before, f.kind, after, g.kind, active(r), h.kind
        ''')
        self.assertEqual(result, ('', 'rollback', 'Tears-', 'rollback', '', 'patch'))

    def test_balance_changes_lower_the_highest_and_raise_the_lowest(self):
        result = self.run_lua('''
            local r=fresh(); add(r,'Damage',1); add(r,'Damage',1); add(r,'Speed',-1); add(r,'Luck',1)
            local f=T.applyFloor(r,5,false,'balance')
            local g=T.applyFloor(fresh(),5,false,'balance')
            return f.kind, f.high, f.low, g.kind
        ''')
        self.assertEqual(result, ('balance', 'Damage', 'Speed', 'patch'))

    def test_season_reset_deletes_every_patch(self):
        result = self.run_lua('''
            local r=fresh(); add(r,'Damage',1); add(r,'Speed',-1); r.minor=4
            local f=T.applyFloor(r,5,false,'season_reset')
            local g=T.applyFloor(fresh(),5,false,'season_reset')
            return f.kind, active(r), r.season, r.minor, g.kind
        ''')
        self.assertEqual(result, ('season_reset', '', 2, 0, 'patch'))

    def test_bug_fix_needs_a_curse_and_maintenance_patches_nothing(self):
        result = self.run_lua('''
            local f=T.applyFloor(fresh(),5,true,'bug_fix')
            local g=T.applyFloor(fresh(),5,false,'bug_fix')
            local m=T.applyFloor(fresh(),5,false,'maintenance')
            return f.kind, #f.added, g.kind, m.kind, #m.added
        ''')
        self.assertEqual(result, ('bug_fix', 0, 'patch', 'maintenance', 0))

    def test_the_stat_effects(self):
        result = self.run_lua('''
            local r=fresh(); add(r,'Tears',1); add(r,'Tears',1); add(r,'Tears',-1); add(r,'Luck',1)
            local lv=T.levels(r)
            return string.format('%.6f',T.effect('Tears',lv.Tears)), string.format('%.4f',T.effect('Luck',lv.Luck)),
                T.effect('Damage',lv.Damage), T.applied==nil
        ''')
        self.assertEqual(result, ('%.6f' % (1.2 * 1.2 * 0.8), '1.2000', 1.0, True))

    def test_a_new_floor_patches_a_holder_and_shows_the_notes(self):
        result = self.run_lua('''
            local p=player(1)
            M.onNewLevel()
            local r=saves[p].patchNotes
            local count=0; for _ in pairs(mults[p] or {}) do count=count+1 end
            for _=1,89 do M.onUpdate() end
            local before=#shown
            M.onUpdate()
            return #r.floors, r.minor, before, #shown, shown[1]
        ''')
        self.assertEqual(result[0], 1)
        self.assertEqual(result[1], 1)
        self.assertEqual(result[2], 0, 'the notes wait for the floor name banner')
        self.assertEqual(result[3], 1)
        self.assertTrue(result[4].startswith('ui.patch_notes.title:1.1 / '))

    def test_maintenance_and_bug_fix_through_the_floor(self):
        result = self.run_lua('''
            local p=player(1)
            T.force('maintenance'); M.onNewLevel()
            curses=4
            T.force('bug_fix'); M.onNewLevel()
            return p.coins, p.bombs, p.keys, curses, saves[p].patchNotes.floors[2].kind
        ''')
        self.assertEqual(result, (5, 5, 5, 0, 'bug_fix'))

    def test_multipliers_and_luck_follow_the_patches_while_held(self):
        result = self.run_lua('''
            local p=player(1)
            SaveManager.GetRunSave(p).patchNotes=fresh()
            local r=saves[p].patchNotes
            add(r,'Tears',1); add(r,'Range',-1); add(r,'Luck',1)
            p.Luck=0; T.sync(p)
            local tears,range,damage,luck=mults[p].Tears and mults[p].Tears.value, mults[p].Range and mults[p].Range.value,
                mults[p].Damage, mults[p].Luck and mults[p].Luck.value
            p.Luck=-2; M.onUpdate(); M.onUpdate()
            local same=string.format('%.4f',mults[p].Luck.value)
            p.copies=0; T.sync(p)
            local gone=next(mults[p])==nil
            return tears, range, damage==nil, luck, same, gone, saves[p].patchNotes~=nil
        ''')
        self.assertEqual(result, (1.2, 0.8, True, 1.2, '1.2000', True, True))

    def test_nothing_before_game_start_and_nobody_without_it(self):
        result = self.run_lua('''
            M.onGameExit()
            local a=player(1); M.onNewLevel()
            M.onGameStarted()
            local b=player(0); local c=player(1); c.dead=true
            M.onNewLevel()
            return saves[a] and saves[a].patchNotes and #saves[a].patchNotes.floors or 0,
                saves[b] and saves[b].patchNotes or 'none', saves[c] and saves[c].patchNotes or 'none'
        ''')
        self.assertEqual(result, (1, 'none', 'none'))

    def test_each_holder_gets_their_own_patch(self):
        result = self.run_lua('''
            local a=player(1,11); local b=player(1,99)
            local same=0
            for s=1,40 do
                stage=s; M.onNewLevel()
            end
            local ra,rb=saves[a].patchNotes,saves[b].patchNotes
            for i=1,#ra.changes do
                local x,y=ra.changes[i],rb.changes[i]
                if x and y and x.stat==y.stat and x.dir==y.dir then same=same+1 end
            end
            return #ra.floors, #rb.floors, same < #ra.changes
        ''')
        self.assertEqual(result, (40, 40, True))


if __name__ == '__main__':
    unittest.main()
