"""Shipped EID adapter with a double matching the installed public registration API.

This verifies only owned descriptions and language transitions; actual EID rendering
is covered by cb test locale in the game.
"""
from pathlib import Path
import unittest
from lupa.lua53 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]


class EIDLanguageTests(unittest.TestCase):
    def setUp(self):
        self.lua=LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute('''
            effective='kr';native='ko_kr';selected='auto';callbacks={};errors={}
            package.loaded['scripts.conch_blessing_config']={
                GetCurrentLanguage=function() return effective end,
                GetEIDLanguage=function() return native end,
                GetSelectedLanguage=function() return selected end}
            package.loaded['scripts.lib.isaacscript-common']={ModCallbackCustom={PRE_ITEM_PICKUP=12}}
            ModCallbacks={MC_POST_GAME_STARTED=1,MC_POST_UPDATE=2,MC_POST_RENDER=3}
            ConchBlessing={printDebug=function() end,printError=function(msg) errors[#errors+1]=msg end,
                AddCallback=function(_,key,fn) callbacks[key]=fn end,AddCallbackCustom=function() end}
            function makeItem(id,kind)
                local item={id=id,type=kind,name={},description={},eid={}}
                for _,lang in ipairs({'en','kr','urimal'}) do
                    item.name[lang]=kind..' '..lang;item.description[lang]='HUD '..lang
                    item.eid[lang]={'Line '..lang..' 1','Next '..lang..' 2'}
                end
                return item
            end
            ConchBlessing.ItemData={C=makeItem(900,'passive'),T=makeItem(900,'trinket'),F=makeItem(901,'trinket')}
            ConchBlessing.ItemData.T.specials={en={append={'EN gold','EN box','EN both'}},
                kr={append={'KR gold','KR box','KR both'}},urimal={append={'URI gold','URI box','URI both'}}}
            ConchBlessing.ItemData.F.specials={en={normal={2,3},moms_box={4,5},both={6,7}},
                kr={normal={2,3},moms_box={4,5},both={6,7}},urimal={normal={2,3},moms_box={4,5},both={6,7}}}
            function makeProvider()
                local p={Config={Language=native},descriptions={},ItemNames={},GoldenTrinketData={},_currentMod='Other Mod',writes=0,goldWrites=0}
                for _,lang in ipairs({'en_us','ko_kr','ja_jp','zh_cn'}) do
                    p.descriptions[lang]={custom={['5.100.1']={1,'vanilla','unchanged','Vanilla'},
                        ['5.100.9999']={9999,'other','untouched','Other Mod'}},goldenTrinketEffects={[9999]={'other gold'}}}
                    p.ItemNames[lang]={['5.100.9999']='other'}
                end
                function p:CreateDescriptionTableIfMissing(kind,lang)
                    self.descriptions[lang]=self.descriptions[lang] or {}
                    self.descriptions[lang][kind]=self.descriptions[lang][kind] or {}
                    self.ItemNames[lang]=self.ItemNames[lang] or {}
                end
                function p:addCollectible(id,desc,name,lang)
                    if self.fail then error('registration failure') end
                    self:CreateDescriptionTableIfMissing('custom',lang)
                    self.descriptions[lang].custom['5.100.'..id]={id,name,desc,self._currentMod}
                    self.ItemNames[lang]['5.100.'..id]=name;self.writes=self.writes+1
                end
                function p:addTrinket(id,desc,name,lang)
                    self:CreateDescriptionTableIfMissing('custom',lang)
                    self.descriptions[lang].custom['5.350.'..id]={id,name,desc,self._currentMod}
                    self.ItemNames[lang]['5.350.'..id]=name;self.writes=self.writes+1
                end
                function p:addGoldenTrinketTable(id,data) self.GoldenTrinketData[id]=data;self.goldWrites=self.goldWrites+1 end
                return p
            end
            EID=makeProvider()
            function tick() callbacks[2]() end
            function entry(lang,key) return EID.descriptions[lang].custom[key] end
        ''')
        self.source=(ROOT/'scripts/eid_language.lua').read_text(encoding='utf-8')
        self.load()

    def load(self):
        self.lua.execute(self.source)

    def test_each_card_registers_its_own_eid_icon_once(self):
        self.lua.execute('''
            package.loaded['scripts.items.cards.eid_icons']={URUZ={width=10,height=9,left=4,top=7}}
            loads={}
            function Sprite() local s={}; function s:Load(path) loads[#loads+1]=path end; return s end
            icons={}
            function EID:addIcon(name,anim,frame,w,h,l,t,sprite) icons[name]={anim,frame,w,h,l,t,sprite} end
            function EID:addCard() end
            local card={key='URUZ',anm2='005.300_uruz.anm2',type='rune',mimiccharge=4,
                name={en='Uruz',kr='우루즈',urimal='우루즈'},eid={en={'x'},kr={'x'},urimal={'x'}}}
            ConchBlessing.EID.addOptLangCard(77,card)
            local icon=icons.Card77
            assert(icon and icon[1]=='HUDSmall' and icon[2]==0 and icon[3]==10 and icon[4]==9
                and icon[5]==4 and icon[6]==7 and loads[1]=='gfx/005.300_uruz.anm2', 'Card77 icon')
            ConchBlessing.EID.addOptLangCard(77,card)
            assert(#loads==1,'one sprite per card')
            ConchBlessing.EID.addOptLangCard(78,{key='MISSING',anm2='x.anm2',name=card.name,eid=card.eid})
            assert(icons.Card78==nil and #errors==1,'a card without a measured placement reports once')
        ''')

    def test_holiday_overlay_changes_only_our_rows_and_golden_effects(self):
        self.lua.execute('''
            effective='urimal';callbacks[3]() -- also refresh while paused
            assert(entry('ko_kr','5.100.900')[2]=='passive urimal')
            assert(entry('ko_kr','5.350.900')[2]=='trinket urimal')
            assert(entry('en_us','5.100.900')[2]=='passive en')
            assert(EID.descriptions.ko_kr.goldenTrinketEffects[900][2]=='URI box')
            assert(EID.descriptions.ko_kr.goldenTrinketEffects[901][2]:find('urimal',1,true))
            assert(EID.descriptions.ko_kr.goldenTrinketEffects[901][2]:find('{{ColorGold}}4',1,true))
            assert(EID.descriptions.ko_kr.goldenTrinketEffects[9999][1]=='other gold')
            assert(entry('ko_kr','5.100.9999')[3]=='untouched' and entry('ko_kr','5.100.1')[3]=='unchanged')
            assert(EID.Config.Language=='ko_kr' and EID._currentMod=='Other Mod')
            assert(EID.descriptions.urimal==nil and EID.ItemNames.urimal==nil)
        ''')

    def test_mod_name_follows_our_language(self):
        # EID keeps one display name per mod; ours follows our language, while
        # the key our items are tagged with stays the English one.
        self.lua.execute('''
            local key="Conch's Blessing"
            assert(EID.ModIndicator[key].Name=='소라고둥의 축복',tostring(EID.ModIndicator[key].Name))
            effective='en';tick();assert(EID.ModIndicator[key].Name==key)
            effective='urimal';tick();assert(EID.ModIndicator[key].Name=='소라고둥의 축복')
            effective='en';callbacks[3]();assert(EID.ModIndicator[key].Name==key,'also while paused')
            effective='kr';tick();assert(EID.ModIndicator[key].Name=='소라고둥의 축복')
            assert(entry('ko_kr','5.100.900')[4]==key and EID._currentMod=='Other Mod')
        ''')

    def test_manual_english_then_korean_restores_canonical_entries(self):
        self.lua.execute('''
            effective='en';tick();assert(entry('ko_kr','5.100.900')[2]=='passive en')
            assert(EID.descriptions.ko_kr.goldenTrinketEffects[900][1]=='EN gold')
            effective='kr';tick();assert(entry('ko_kr','5.100.900')[2]=='passive kr')
            assert(EID.descriptions.ko_kr.goldenTrinketEffects[900][1]=='KR gold')
        ''')

    def test_native_eid_switch_restores_previous_slot_and_overlays_new_slot(self):
        self.lua.execute('''
            effective='urimal';tick();native='en_us';EID.Config.Language='en_us';tick()
            assert(entry('en_us','5.100.900')[2]=='passive urimal')
            assert(entry('ko_kr','5.100.900')[2]=='passive kr')
            assert(EID.descriptions.ko_kr.goldenTrinketEffects[900][1]=='KR gold')
            assert(EID.descriptions.en_us.goldenTrinketEffects[900][1]=='URI gold')
            assert(EID.GoldenTrinketData[900].append and EID.GoldenTrinketData[901].fullReplace)
            effective='en';tick();assert(entry('en_us','5.100.900')[2]=='passive en')
        ''')

    def test_unchanged_update_and_render_do_not_register_again(self):
        self.lua.execute('''
            local before,gold=EID.writes,EID.goldWrites
            for i=1,100 do tick();callbacks[3]() end
            assert(EID.writes==before and EID.goldWrites==gold)
        ''')

    def test_game_start_reports_once_when_eid_item_range_misses_our_collectibles(self):
        self.lua.execute('''
            local function started() callbacks[1]() end
            started();assert(#errors==0,'a provider without the method reports nothing')
            eidHighest=900;function EID:GetMaxCollectibleID() return eidHighest end
            started();assert(#errors==0,'trinket 901 is not a collectible')
            function EID:GetMaxCollectibleID() error('provider failure') end
            started();assert(#errors==0)
            eidHighest=899;function EID:GetMaxCollectibleID() return eidHighest end
            started();assert(#errors==1,'one report')
            assert(errors[1]:find('collectible 899 but ours reach 900',1,true),errors[1])
            started();assert(#errors==1,'the cache lasts the session, so later starts stay quiet')
        ''')

    def test_manual_urimal_overlays_polish_then_restores_english_fallback(self):
        self.lua.execute('''
            native='pl';EID.Config.Language='pl';effective='urimal'
            EID.descriptions.pl={custom={['5.100.9999']={9999,'polish other','unchanged','Other Mod'}},
                goldenTrinketEffects={[9999]={'foreign gold'}}}
            EID.ItemNames.pl={['5.100.9999']='polish other'}
            tick()
            assert(entry('pl','5.100.900')[2]=='passive urimal')
            assert(entry('pl','5.350.900')[2]=='trinket urimal')
            assert(EID.descriptions.pl.goldenTrinketEffects[900][1]=='URI gold')
            assert(entry('pl','5.100.9999')[2]=='polish other')
            assert(EID.descriptions.pl.goldenTrinketEffects[9999][1]=='foreign gold')
            native='en_us';EID.Config.Language='en_us';tick()
            assert(entry('en_us','5.100.900')[2]=='passive urimal')
            assert(entry('pl','5.100.900')[2]=='passive en')
            assert(EID.descriptions.pl.goldenTrinketEffects[900][1]=='EN gold')
            assert(EID.Config.Language=='en_us' and EID._currentMod=='Other Mod')
        ''')

    def test_extra_native_targets_restore_after_reload_and_do_not_leak_to_new_provider(self):
        self.lua.execute("native='pl';effective='urimal';EID.Config.Language='pl';tick();native='ko_kr'")
        self.load()
        self.lua.execute('''
            assert(entry('pl','5.100.900')[2]=='passive en')
            assert(entry('ko_kr','5.100.900')[2]=='passive urimal')
            EID=makeProvider();tick();assert(EID.descriptions.pl==nil)
        ''')

    def test_eid_overrides_add_eids_own_override_lines_once(self):
        # A double of EID's AddConditional/AddItemConditional/AddSynergyConditional
        # (features/eid_conditionals_funcs.lua): each condition is a copy of the
        # options with its owned item's name and icon, appended per ID.
        self.lua.execute('''
            CollectibleType={COLLECTIBLE_BRIMSTONE=118,COLLECTIBLE_TECHNOLOGY=68}
            ConchBlessing.ItemData.C.eidOverrides={'BRIMSTONE','TECHNOLOGY','NOPE'}
            local function copy(t) local n={};for k,v in pairs(t or {}) do n[k]=v end;return n end
            function withConditionals(p)
                p.DescriptionConditions={['5.100.118']={{layer=666,modifierText='Overrides',foreign=true}}}
                p.collectiblesToCheck={}
                function p:AddConditional(IDs,fn,mod,extra)
                    if type(IDs)~='table' then IDs={IDs} end
                    for _,id in ipairs(IDs) do
                        local key=type(id)=='string' and id or '5.100.'..id
                        self.DescriptionConditions[key]=self.DescriptionConditions[key] or {}
                        local n=copy(extra);n.func=fn;n.modifierText=mod
                        table.insert(self.DescriptionConditions[key],n)
                    end
                end
                function p:AddItemConditional(IDs,owned,mod,extra)
                    if type(owned)~='table' then owned={owned} end
                    for _,o in ipairs(owned) do
                        self.collectiblesToCheck[o]=true
                        local n=copy(extra);n.variableText='{{NameOnly5.100.'..o..'}}';n.bulletpoint='Item5.100.'..o
                        self:AddConditional(IDs,function() return true end,mod,n)
                    end
                end
                function p:AddSynergyConditional(IDs,owned,m1,m2,e1,e2)
                    self:AddItemConditional(IDs,owned,m1,e1);self:AddItemConditional(owned,IDs,m2 or m1,e2 or e1)
                end
                return p
            end
            function ours(key)
                local list,found={},EID.DescriptionConditions[key] or {}
                for _,c in ipairs(found) do if c.conchBlessing then list[#list+1]=c end end
                return list,#found
            end
            function expectRegistered(label)
                local onBrimstone,all=ours('5.100.118')
                assert(#onBrimstone==1 and all==2,label..': one line on Brimstone beside the foreign one')
                local c=onBrimstone[1]
                assert(c.modifierText=='Overridden' and c.conchBlessing=='C' and c.layer==1100 and c.checkLayers
                    and c.variableText=='{{NameOnly5.100.900}}' and c.bulletpoint=='Item5.100.900',label..': Overridden')
                assert(#ours('5.100.68')==1,label..': one line on Technology')
                local onItem=ours('5.100.900')
                assert(#onItem==2 and onItem[1].modifierText=='Overrides' and onItem[2].modifierText=='Overrides',
                    label..': the item lists both')
                assert(EID.DescriptionConditions['5.100.118'][1].foreign,label..': the foreign line stays first')
            end
            EID=withConditionals(makeProvider());tick()
            expectRegistered('first')
            assert(#errors==1 and errors[1]:find('NOPE',1,true),'an unknown name reports once')
            for i=1,50 do tick();callbacks[3]() end
            expectRegistered('after updates')
            assert(#errors==1,'no report again')
        ''')
        self.lua.execute("ModCallbacks.MC_PRE_MOD_UNLOAD=74")
        self.load()  # a luamod reload runs the file again over the same provider
        self.lua.execute('''
            tick();expectRegistered('after reload')
            callbacks[74](nil,ConchBlessing)
            local _,all=ours('5.100.118')
            assert(#ours('5.100.118')==0 and #ours('5.100.68')==0 and #ours('5.100.900')==0 and all==1,
                'unload takes ours out and leaves the foreign line')
            local before=EID;EID=withConditionals(makeProvider());tick()
            expectRegistered('a new provider')
            assert(#ours('5.100.900')==2)
        ''')

    def test_an_override_a_third_item_undoes_hides_on_both_sides_while_it_is_held(self):
        # User: "단순 무효화였다가 다시 살아나는 시너지는 그 조건에 따라서 표시해주고",
        # "조건이면 무효화 숨김": an entry's `unless` and the row's
        # `eidOverridesUnless` hide the line while anyone holds one of them.
        self.lua.execute('''
            CollectibleType={COLLECTIBLE_BRIMSTONE=118,COLLECTIBLE_TECHNOLOGY=68,COLLECTIBLE_TECH_X=395,
                COLLECTIBLE_INNER_EYE=2}
            ConchBlessing.ItemData.C.eidOverrides={'TECHNOLOGY',{'BRIMSTONE',unless={'TECH_X'}}}
            local function copy(t) local n={};for k,v in pairs(t or {}) do n[k]=v end;return n end
            local owned={}
            local function provider()
                local p=makeProvider()
                p.DescriptionConditions={};p.collectiblesToCheck={}
                function p:ConditionalItemCheck(id) return owned[id]==true end
                function p:AddConditional(IDs,fn,mod,extra)
                    if type(IDs)~='table' then IDs={IDs} end
                    for _,id in ipairs(IDs) do
                        local key='5.100.'..id
                        self.DescriptionConditions[key]=self.DescriptionConditions[key] or {}
                        local n=copy(extra);n.func=fn;n.modifierText=mod
                        table.insert(self.DescriptionConditions[key],n)
                    end
                end
                function p:AddItemConditional(IDs,ownedIDs,mod,extra)
                    if type(ownedIDs)~='table' then ownedIDs={ownedIDs} end
                    for _,o in ipairs(ownedIDs) do
                        self.collectiblesToCheck[o]=true
                        local n=copy(extra);n.variableText='{{NameOnly5.100.'..o..'}}';n.bulletpoint='Item5.100.'..o
                        self:AddConditional(IDs,function() return self:ConditionalItemCheck(o) end,mod,n)
                    end
                end
                function p:AddSynergyConditional(IDs,ownedIDs,m1,m2,e1,e2)
                    self:AddItemConditional(IDs,ownedIDs,m1,e1);self:AddItemConditional(ownedIDs,IDs,m2 or m1,e2 or e1)
                end
                return p
            end
            local function lines(key)
                local out={}
                for _,c in ipairs(EID.DescriptionConditions[key] or {}) do
                    if c.conchBlessing and c.func() then out[#out+1]=c.modifierText..' '..c.variableText end
                end
                return table.concat(out,'|')
            end
            EID=provider();tick()
            owned={[900]=true,[118]=true,[68]=true}
            assert(lines('5.100.118')=='Overridden {{NameOnly5.100.900}}',lines('5.100.118'))
            assert(lines('5.100.900')=='Overrides {{NameOnly5.100.68}}|Overrides {{NameOnly5.100.118}}',lines('5.100.900'))
            assert(EID.collectiblesToCheck[395] and EID.collectiblesToCheck[118] and EID.collectiblesToCheck[900])
            owned[395]=true
            assert(lines('5.100.118')=='','Tech X undoes it: '..lines('5.100.118'))
            assert(lines('5.100.900')=='Overrides {{NameOnly5.100.68}}',lines('5.100.900'))
            assert(lines('5.100.68')=='Overridden {{NameOnly5.100.900}}','the plain one stays')
            local c=EID.DescriptionConditions['5.100.118'][1]
            assert(c.layer==1100 and c.checkLayers and c.bulletpoint=='Item5.100.900' and c.conchBlessing=='C')
            ConchBlessing.ItemData.C.eidOverridesUnless={'INNER_EYE'}
            EID=provider();tick()
            owned={[900]=true,[118]=true,[68]=true,[2]=true}
            assert(lines('5.100.68')=='' and lines('5.100.118')=='' and lines('5.100.900')=='',
                'the row-wide list undoes every line')
            owned[2]=nil
            assert(lines('5.100.68')~='' and lines('5.100.118')~='')
        ''')

    def test_eid_overrides_name_this_mods_collectibles_by_key(self):
        # `own:KEY` resolves to the row's collectible ID; a trinket or an unknown key
        # is reported, not registered.
        got=self.lua.execute('''
            CollectibleType={COLLECTIBLE_BRIMSTONE=118}
            local ids=ConchBlessing.EID.overriddenIds({eidOverrides={'BRIMSTONE','own:C','own:F','own:NOPE'}})
            return table.concat(ids,','),#errors,tostring(errors[1]),tostring(errors[2])
        ''')
        self.assertEqual(got[0],'118,900')
        self.assertEqual(got[1],2)
        self.assertIn('own:F',got[2]);self.assertIn('own:NOPE',got[3])

    def test_replaced_late_or_partial_provider_rebuilds_owned_registration(self):
        self.lua.execute('''
            effective='urimal';EID=nil;tick();EID=makeProvider();tick()
            assert(entry('ko_kr','5.100.900')[2]=='passive urimal')
            local new=makeProvider();local addGold=new.addGoldenTrinketTable;new.addGoldenTrinketTable=nil
            EID=new;tick();assert(entry('ko_kr','5.100.900')[2]=='passive urimal')
            EID.addGoldenTrinketTable=addGold;tick()
            assert(EID.descriptions.ko_kr.goldenTrinketEffects[900][1]=='URI gold')
        ''')

    def test_registration_error_restores_context_and_retries_without_log_spam(self):
        self.lua.execute('''
            EID=makeProvider();EID.fail=true;tick();tick()
            assert(EID._currentMod=='Other Mod' and #errors==1)
            EID.fail=false;tick();assert(entry('ko_kr','5.100.900')[2]=='passive kr')
        ''')

    def test_reload_rebuilds_changed_text_and_fallback_never_claims_unknown_native_code(self):
        self.lua.execute("ConchBlessing.ItemData.C.name.kr='new Korean name'")
        self.load()
        self.lua.execute('''
            assert(entry('ko_kr','5.100.900')[2]=='new Korean name')
            effective='missing';assert(ConchBlessing.EID.refreshLanguage())
            assert(entry('ko_kr','5.100.900')[2]=='passive en')
            assert(EID.descriptions.missing==nil)
        ''')


if __name__=='__main__': unittest.main()
