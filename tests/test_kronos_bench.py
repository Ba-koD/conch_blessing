"""Evidence and cleanup for the paired Kronos in-game comparisons."""
import unittest

import test_item_bench


class KronosEvidenceTests(unittest.TestCase):
    def setUp(self):
        fixture = test_item_bench.BenchTests()
        fixture.setUp()
        self.run_lua = fixture.run_lua
        self.run_lua("""
            ModCallbacks.MC_PRE_GAME_EXIT=101
            ModCallbacks.MC_PRE_MOD_UNLOAD=102
            ConchBlessing.ItemData.KRONOS={id=900}
            ConchBlessing.kronos={data={blacklist={}}}
            FamiliarVariant={BLOODSHOT_EYE=116,TWISTED_BABY=235}
            EntityType.ENTITY_TEAR=2
            EntityType.ENTITY_LASER=7
            function GetPtrHash(e) return e.ptr end
            chars=require('scripts.dev.item_test_kronos_characters')
            require('scripts.dev.item_test_kronos_forms')
        """)

    def test_only_projectiles_born_in_the_matching_window_can_deal_damage(self):
        self.run_lua("""
            local trace=chars._traceProjectile
            local function trial()
                return {key='pet:116',shots=0,tears=0,hits=0,hp=0,born={}}
            end
            local pet={Type=3,Variant=116,GetData=function() return {} end}
            function pet:ToFamiliar() return self end
            local projectile={Type=2,InitSeed=13,ptr=1,SpawnerEntity=pet,
                ToFamiliar=function() end,ToPlayer=function() end}
            for _,kind in ipairs({EntityType.ENTITY_LASER,EntityType.ENTITY_TEAR}) do
                projectile.Type=kind
                local t=trial()
                trace(t,projectile,3.5)
                trace(t,projectile)
                trace(t,projectile)
                trace(t,pet,2)
                trace(t,projectile,0)
                projectile.InitSeed=14
                trace(t,projectile,99)
                projectile.InitSeed=13
                pet.Variant=235
                trace(t,projectile,99)
                pet.Variant=116
                assert(t.shots==1 and t.hits==0 and t.hp==0)
                trace(t,projectile,3.5)
                assert(t.hits==1 and t.hp==3.5 and t.tears==(kind==2 and 1 or 0))
                local stale=trial()
                trace(stale,projectile,3.5)
                assert(stale.hp==0)
            end
        """)

    def test_no_combining_different_ranges_or_firing_without_a_hit(self):
        self.run_lua("""
            for _,v in ipairs({116,235}) do
                local pet={variant=v,anchor='eye',name='test'}
                local native,anchor='pet:'..v,'anchor:eye'
                local actual={shots=1,tears=0,hits=1,hp=3.5}
                local ctx={real={},kronos={[anchor]=actual},projectileTrials={}}
                local function check() return chars._compareAttack(ctx,pet) end
                assert(check()==false)
                ctx.projectileTrials[native]=actual
                assert(check()==false,'mixed the ordinary and supplementary windows')
                for _,field in ipairs({'hp','shots','hits'}) do
                    ctx.projectileTrials[anchor]={shots=1,tears=0,hits=1,hp=3.5}
                    ctx.projectileTrials[anchor][field]=0
                    assert(check()==false,field)
                end
                ctx.projectileTrials[anchor]=actual
                assert(check()==true)
                ctx.real[native]=actual
                ctx.kronos[anchor]=nil
                assert(check()==false,'the original comparison cannot be masked')
            end
        """)

    def set_up_forms(self):
        self.run_lua("""
            ItemType={ITEM_FAMILIAR=3}
            CollectibleType={COLLECTIBLE_BROTHER_BOBBY=8,NUM_COLLECTIBLES=733}
            ItemConfig={TAG_BABY=1,TAG_FLY=2}
            PlayerForm={PLAYERFORM_BABY=1,PLAYERFORM_LORD_OF_THE_FLIES=2}
            function has(self,tag) return tag~=nil and self.Tags & tag~=0 end
            item={Tags=9,Type=3,HasTags=has}
            Isaac.GetItemConfig=function() return {GetCollectible=function(_,id) if id==8 then return item end end} end
            command='cb test kronos transformation_multi'
            local ops=bench.describe(command)
            for _,op in ipairs(ops) do
                if op.label=='an absorbable familiar counts toward several sets' then choose=op.fn end
                if op.label=='the original familiar tags are restored' then restore=op.fn end
                if op.label=='absorbing it keeps every one of its sets' then kept=op.fn end
            end
            assert(choose and restore and kept)
        """)

    def test_multi_set_tag_restored_on_success_abort_unload_and_exit(self):
        self.set_up_forms()
        self.run_lua("""
            for _,stop in ipairs({'success','abort','unload','exit'}) do
                local ctx={multi={}}
                assert(choose(player,ctx))
                assert(item.Tags==11 and ctx.formItem.id==8 and not ctx.target)
                if stop=='success' then assert(restore(player,ctx))
                elseif stop=='unload' then
                    dispatch(102,{})
                    assert(item.Tags==11)
                    dispatch(102,ConchBlessing)
                elseif stop=='exit' then dispatch(101)
                else bench.get(command).cleanup(ctx) end
                assert(item.Tags==9,stop)
                bench.get(command).cleanup(ctx)
            end
        """)

    def test_native_candidate_preferred_and_inadequate_setup_rejected(self):
        self.set_up_forms()
        self.run_lua("""
            local ctx={multi={{id=40,absorbable=false},{id=41,name='test',forms={'A','B'},absorbable=true}}}
            assert(choose(player,ctx))
            assert(ctx.formItem.id==41 and item.Tags==9 and not ctx.target)
            ctx={multi={}}
            local original=item
            item=nil
            assert(choose(player,ctx)==false)
            item=setmetatable({}, {__index=original,__newindex=function() error('read only') end})
            assert(choose(player,ctx)==false)
            assert(item.Tags==9)
            item=original
            assert(choose(player,ctx))
            item.Tags=9
            assert(kept(player,ctx)==false,'missing tag must not narrow the comparison')
            assert(restore(player,ctx))
        """)


if __name__ == '__main__':
    unittest.main()
