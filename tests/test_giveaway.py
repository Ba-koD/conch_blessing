"""무료 배포 (Giveaway) through its shipped Lua: the user's design (2026-11-30)
is Steam Sale's positive answer, after a store's weekly free games, which are
free only for a limited time: while a living player holds it, each pickup for
sale is given away free with chance 25% per copy every living player holds
together, judged once by the pickup's own seed, and the giveaway ends when the
room is left (coming back, the item has its own price and is not judged
again). Covers the chance and its cap, the seed roll's spread, judging once,
the visit's end, whose copies count and which pickups are touched. These are
Lua regressions with doubles, not proof of engine behaviour (`cb test
giveaway`).
"""
from pathlib import Path
import unittest

from lupa.lua53 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]

SETUP = r'''
package=nil
GIVE=33
FREE=-1000
PickupPrice={PRICE_FREE=FREE,PRICE_ONE_HEART=-1}
PickupVariant={PICKUP_COLLECTIBLE=100}
EntityType={ENTITY_PICKUP=5}
frame=0
players={}
function player(copies,dead,ghost)
    local p={copies=copies,dead=dead,ghost=ghost}
    function p:GetCollectibleNum(id) return id==GIVE and self.copies or 0 end
    function p:IsDead() return self.dead==true end
    function p:IsCoopGhost() return self.ghost==true end
    players[#players+1]=p
    return p
end
function Game() return {GetFrameCount=function() return frame end,GetNumPlayers=function() return #players end} end
Isaac={GetItemIdByName=function(name) return name=='Giveaway' and GIVE or -1 end,
    GetPlayer=function(i) return players[i+1] end}
function GetPtrHash(e) return e.hash end
nextHash=0
-- A pickup's saves live on the double; a reroll gives it a new seed and a new save.
function pickup(price,seed,auto)
    nextHash=nextHash+1
    return {hash=nextHash,Type=5,Variant=100,SubType=1,Price=price,engine=price,InitSeed=seed,
        AutoUpdatePrice=auto~=false,save={}}
end
-- The engine sets its own price on every update, then the item's callback runs.
function update(p)
    if p.AutoUpdatePrice then p.Price=p.engine end
    M.onPickupUpdate(nil,p)
    frame=frame+1
end
loaded=true
roomSave={}
ConchBlessing={SaveManager={IsLoaded=function() return loaded end,
    GetNoRerollPickupSave=function(p) return p.save end, GetRoomSave=function() return roomSave end}}
-- Seeds whose roll is under / over a chance.
function seedUnder(chance, from)
    for seed=from or 1,1000000 do if M.roll(seed)<chance then return seed end end
end
function seedOver(chance, from)
    for seed=from or 1,1000000 do if M.roll(seed)>=chance then return seed end end
end
'''


class GiveawayTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime()
        self.lua.execute(SETUP)
        self.lua.globals().seedHash = self.lua.execute(
            (ROOT / 'scripts/lib/seed_hash.lua').read_text(encoding='utf-8'))
        self.lua.execute("function ConchBlessingRequire(name) assert(name=='scripts.lib.seed_hash') return seedHash end")
        src = (ROOT / 'scripts/items/collectibles/giveaway.lua').read_text(encoding='utf-8')
        self.lua.execute(src)
        self.lua.execute('M=ConchBlessing.giveaway')

    def run_lua(self, code):
        return self.lua.execute(code)

    def test_chance_per_copy_reaches_certainty_at_four(self):
        out = self.run_lua('''
            local c=M._test.chanceFor
            return string.format("%.2f,%.2f,%.2f,%.2f,%.2f,%.2f", c(0),c(1),c(2),c(3),c(4),c(9))''')
        self.assertEqual(out, '0.00,0.25,0.50,0.75,1.00,1.00')
        items = (ROOT / 'scripts/conch_blessing_items.lua').read_text(encoding='utf-8')
        row = items[items.index('    GIVEAWAY = {'):]
        row = row[:row.index('\n    },')]
        self.assertIn('stackCap = 4,', row)
        self.assertIn('stackShared = true', row)

    def test_roll_is_fixed_per_seed_and_spread_evenly(self):
        out = self.run_lua('''
            local r=M.roll
            local same = r(123456)==r(123456) and r(1)~=r(2)
            local lo, hi = 1, 0
            local function sample(first, step, n)
                local u=0
                for i=0,n-1 do
                    local v=r(first+i*step)
                    if v<lo then lo=v end
                    if v>hi then hi=v end
                    if v<0.25 then u=u+1 end
                end
                return u/n
            end
            local small = sample(1, 1, 20000)
            local large = sample(2000000000, 7919, 20000)
            return string.format("%s %.4f %.4f %.6f %.6f", tostring(same), small, large, lo, hi)''')
        same, small, large, lo, hi = out.split()
        self.assertEqual(same, 'true')
        self.assertAlmostEqual(float(small), 0.25, delta=0.01)
        self.assertAlmostEqual(float(large), 0.25, delta=0.01)
        self.assertGreaterEqual(float(lo), 0.0)
        self.assertLess(float(hi), 1.0)

    def test_a_pickup_is_given_away_by_its_roll_for_the_whole_visit(self):
        out = self.run_lua('''
            player(1)
            local free, paid = pickup(15, seedUnder(0.25)), pickup(15, seedOver(0.25))
            local deal = pickup(-1, seedUnder(0.25, 50))
            local prices = {}
            for _=1,5 do update(free); update(paid); update(deal) end
            return table.concat({free.Price, paid.Price, deal.Price, tostring(free.save.giveaway),
                tostring(paid.save.giveaway)}, ",")''')
        self.assertEqual(out, '-1000,15,-1000,true,true')

    def test_leaving_the_room_ends_it_and_it_is_not_judged_again(self):
        out = self.run_lua('''
            player(5)                      -- every pickup is given away
            local p = pickup(15, 77)
            update(p)
            local during = p.Price
            M.reset()                       -- the room is left; coming back
            for _=1,3 do update(p) end
            return during..","..p.Price''')
        self.assertEqual(out, '-1000,15')

    def test_a_reroll_is_a_new_item_and_is_judged_anew(self):
        out = self.run_lua('''
            player(5)
            local p = pickup(15, 77)
            update(p)
            M.reset()
            update(p)
            local after = p.Price
            p.InitSeed = 78; p.save = {}   -- rerolled: new seed, new pickup save
            update(p)
            return after..","..p.Price''')
        self.assertEqual(out, '15,-1000')

    def test_nobody_holding_it_judges_and_touches_nothing(self):
        out = self.run_lua('''
            player(0); player(3,true); player(3,false,true)
            local p = pickup(15, seedUnder(0.25))
            for _=1,3 do update(p) end
            local before = p.Price..","..tostring(p.save.giveaway)
            players[1].copies = 1          -- now someone living holds it
            update(p)
            return before..","..p.Price..","..tostring(p.save.giveaway)''')
        self.assertEqual(out, '15,nil,-1000,true')

    def test_losing_it_mid_visit_restores_the_price_until_it_is_held_again(self):
        out = self.run_lua('''
            local holder = player(5)
            local p = pickup(15, 5)
            update(p)
            holder.copies = 0
            update(p)
            local without = p.Price
            holder.copies = 1
            update(p)
            return without..","..p.Price''')
        self.assertEqual(out, '15,-1000')

    def test_only_engine_kept_prices_for_sale_are_touched(self):
        out = self.run_lua('''
            player(5)
            local fixed, none = pickup(15, 5, false), pickup(0, 5)
            update(fixed); update(none)
            return fixed.Price..","..none.Price..","..tostring(fixed.save.giveaway)..","..tostring(none.save.giveaway)''')
        self.assertEqual(out, '15,0,nil,nil')

    def test_an_unloaded_save_waits_instead_of_judging(self):
        out = self.run_lua('''
            player(5)
            loaded = false
            local p = pickup(15, 5)
            update(p)
            local waiting = p.Price..","..tostring(p.save.giveaway)
            loaded = true
            update(p)
            return waiting..","..p.Price''')
        self.assertEqual(out, '15,nil,-1000')

    def test_living_players_copies_count_together_once_a_frame(self):
        out = self.run_lua('''
            local a = player(1); player(1); player(5,true)
            local first = M.copiesHeld()
            a.copies = 3
            local same = M.copiesHeld()
            frame = frame + 1
            return first..","..same..","..M.copiesHeld()''')
        self.assertEqual(out, '2,2,4')


    def test_the_price_tag_is_hidden_while_given_away_and_put_back(self):
        out = self.run_lua('''
            function Color(r,g,b,a,ro,go,bo) return {R=r,G=g,B=b,A=a,RO=ro or 0,GO=go or 0,BO=bo or 0} end
            function EntityPtr(e) return {Ref=e} end
            local holder = player(5)
            local p = pickup(15, 5)
            p.tag = {Color=Color(1,1,1,1)}
            function p:GetPriceSprite() return self.tag end
            function p:Exists() return true end
            function p:ToPickup() return self end
            update(p)
            local hidden = p.tag.Color.A
            holder.copies = 0
            update(p)
            local back = p.tag.Color.A
            holder.copies = 5
            update(p)
            local again = p.tag.Color.A
            M.reset()
            return hidden..","..back..","..again..","..p.tag.Color.A''')
        self.assertEqual(out, '0,1,0,1')

    def test_the_label_is_drawn_only_on_a_given_away_pickup(self):
        out = self.run_lua('''
            drawn = {}
            -- The engine's Font is a callable table, not a function (the label
            -- once checked type(Font) and never drew).
            Font = setmetatable({}, {__call=function()
                return {Load=function() end, IsLoaded=function() return true end,
                    GetStringWidth=function(_, s) return #s * 5 end, GetLineHeight=function() return 8 end,
                    DrawStringScaled=function(_, s, x, y) drawn[#drawn+1]=s.."@"..x..","..y end}
            end})
            function KColor() return {} end
            local function vec(x,y) return setmetatable({X=x,Y=y},{__add=function(a,b) return vec(a.X+b.X,a.Y+b.Y) end}) end
            -- A large room scrolled by (30,-20): WorldToScreen holds the scroll, the
            -- render callback's offset is that scroll, WorldToRenderPosition has none.
            Isaac.WorldToScreen=function(v) return vec(v.X+30, v.Y-20) end
            Isaac.WorldToRenderPosition=function(v) return vec(v.X, v.Y) end
            player(5)
            local free = pickup(15, 5); free.Position=vec(100,100); free.PositionOffset=vec(0,0)
            local paid = pickup(0, 6); paid.Position=vec(200,100); paid.PositionOffset=vec(0,0)
            update(free); update(paid)
            M.onPickupRender(nil, free, {X=30,Y=-20}); M.onPickupRender(nil, paid, {X=30,Y=-20})
            return table.concat(drawn, ";")''')
        # "FREE!" is 25 wide and 8 tall here, centred on the price tag 12 below the
        # pickup, moved by the scroll once (it was twice: drawn a scroll away).
        self.assertEqual(out, 'FREE!@118,88')


    def test_the_label_is_the_picture_once_the_game_has_loaded_it(self):
        out = self.run_lua('''
            rendered = {}
            function Vector(x, y) return {X=x, Y=y} end
            function Color(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            Sprite = setmetatable({}, {__call=function()
                local s = {}
                function s:Load(path) self.path = path end
                function s:IsLoaded() return true end
                function s:GetDefaultAnimation() return self.path and "Idle" or "" end
                function s:SetFrame(anim, frame) self.anim = anim end
                function s:Render(pos) rendered[#rendered+1] = self.path.."|"..self.anim.."@"..pos.X..","..pos.Y end
                return s
            end})
            local function vec(x,y) return setmetatable({X=x,Y=y},{__add=function(a,b) return vec(a.X+b.X,a.Y+b.Y) end}) end
            -- A large room scrolled by (30,-20): WorldToScreen holds the scroll, the
            -- render callback's offset is that scroll, WorldToRenderPosition has none.
            Isaac.WorldToScreen=function(v) return vec(v.X+30, v.Y-20) end
            Isaac.WorldToRenderPosition=function(v) return vec(v.X, v.Y) end
            player(5)
            local free = pickup(15, 5); free.Position=vec(100,100); free.PositionOffset=vec(0,0)
            update(free)
            M.onPickupRender(nil, free, {X=30,Y=-20})
            return table.concat(rendered, ";")..";"..M._test.evidence().pictures''')
        self.assertEqual(out, 'gfx/items/shop/conch_giveaway_free.anm2|Idle@130,92;1')


    def test_a_picture_the_game_could_not_open_falls_back_to_the_font(self):
        out = self.run_lua('''
            drawn, rendered = {}, 0
            function Vector(x, y) return {X=x, Y=y} end
            function Color(r,g,b,a) return {R=r,G=g,B=b,A=a} end
            -- IsLoaded says yes, but no animation was read (a new file before a restart).
            Sprite = setmetatable({}, {__call=function()
                return {Load=function() end, IsLoaded=function() return true end,
                    GetDefaultAnimation=function() return "" end, SetFrame=function() end,
                    Render=function() rendered = rendered + 1 end}
            end})
            Font = setmetatable({}, {__call=function()
                return {Load=function() end, IsLoaded=function() return true end,
                    GetStringWidth=function(_, s) return #s * 5 end, GetLineHeight=function() return 8 end,
                    DrawStringScaled=function(_, s) drawn[#drawn+1]=s end}
            end})
            function KColor() return {} end
            local function vec(x,y) return setmetatable({X=x,Y=y},{__add=function(a,b) return vec(a.X+b.X,a.Y+b.Y) end}) end
            -- A large room scrolled by (30,-20): WorldToScreen holds the scroll, the
            -- render callback's offset is that scroll, WorldToRenderPosition has none.
            Isaac.WorldToScreen=function(v) return vec(v.X+30, v.Y-20) end
            Isaac.WorldToRenderPosition=function(v) return vec(v.X, v.Y) end
            player(5)
            local free = pickup(15, 5); free.Position=vec(100,100); free.PositionOffset=vec(0,0)
            update(free)
            M.onPickupRender(nil, free, {X=30,Y=-20})
            return rendered..","..table.concat(drawn, ";")..","..M._test.evidence().pictures''')
        self.assertEqual(out, '0,FREE!,0')


    def test_a_reroll_keeps_a_given_away_item_free_for_the_visit(self):
        out = self.run_lua('''
            player(1)
            local p = pickup(15, seedUnder(0.25))
            update(p)
            local before = p.Price
            -- A die rerolls it into an item whose own roll would not be free.
            p.InitSeed = seedOver(0.25); p.save = {}
            update(p); update(p)
            local after, judged = p.Price, tostring(p.save.giveaway)
            M.reset()                       -- left and came back
            update(p)
            return before..","..after..","..judged..","..p.Price''')
        self.assertEqual(out, '-1000,-1000,true,15')

    def test_buying_a_given_away_item_uses_it_up_and_a_refill_is_new(self):
        out = self.run_lua('''
            player(1)
            local p = pickup(15, seedUnder(0.25))
            update(p)
            local free = p.Price
            -- Bought: the pedestal is empty and the engine gives it no price.
            p.SubType = 0; p.engine = 0
            update(p)
            local bought = tostring(M.isFree(p))..":"..p.Price
            -- Restock fills the same pedestal with a new item (new seed, new save).
            p.SubType = 7; p.engine = 15; p.InitSeed = seedOver(0.25); p.save = {}
            update(p)
            return free..","..bought..","..p.Price..","..tostring(p.save.giveaway)''')
        self.assertEqual(out, '-1000,false:0,15,true')

    def test_a_removed_pickup_leaves_nothing_for_its_pointer(self):
        out = self.run_lua('''
            player(5)
            local p = pickup(15, 5)
            update(p)
            M.onEntityRemove(nil, p)
            local q = pickup(15, 6); q.hash = p.hash; q.save = {giveaway = true}
            update(q)
            return p.Price..","..q.Price''')
        self.assertEqual(out, '-1000,15')


    def test_a_seed_laid_again_rolls_anew(self):
        # The Restock machine lays a slot's new pickup with the same seed every
        # time; each new pickup is judged with how many came before on that seed.
        out = self.run_lua('''
            player(1)
            local seed, values, frees = 4242, {}, 0
            for i = 1, 40 do
                local p = pickup(15, seed)   -- a new pickup each time: new save
                update(p)
                values[M._test.rolled(p)] = true
                if p.Price == FREE then frees = frees + 1 end
            end
            local distinct = 0
            for _ in pairs(values) do distinct = distinct + 1 end
            return distinct..","..roomSave.giveawaySeeds[tostring(seed)]..","..tostring(frees > 0 and frees < 40)''')
        self.assertEqual(out, '40,40,true')

    def test_the_first_judgment_of_a_seed_is_its_plain_roll(self):
        out = self.run_lua('''
            return tostring(M.roll(77) == M.roll(77, 0)) .. "," .. tostring(M.roll(77, 1) ~= M.roll(77, 0))''')
        self.assertEqual(out, 'true,true')


if __name__ == '__main__':
    unittest.main()
