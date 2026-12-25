"""Offline runner/coverage regressions. Requires lupa (Lua 5.3).

These tests validate orchestration and the test oracles, not Isaac's engine.
Run from any directory: python -m unittest discover -s tests -v
"""
from pathlib import Path
import re
import unittest

from lupa.lua53 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]


class BenchTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.globals().root = ROOT.as_posix()
        self.lua.execute(r"""
            package.path = root .. '/?.lua;' .. package.path
            callbacks, logs, restarts = {}, {}, {}
            ModCallbacks = { MC_POST_UPDATE=1, MC_POST_GAME_STARTED=2, MC_POST_NEW_ROOM=3,
                MC_EXECUTE_CMD=4, MC_INPUT_ACTION=5, MC_POST_TRIGGER_WEAPON_FIRED=6, MC_USE_ITEM=7,
                MC_POST_RENDER=8, MC_POST_NPC_DEATH=9, MC_PRE_SPAWN_CLEAN_AWARD=10,
                MC_POST_PICKUP_INIT=11, MC_POST_CURSE_EVAL=12, MC_POST_FIRE_TEAR=61 }
            ConchBlessing = { ItemData = {} }
            EntityType = { ENTITY_PICKUP=5 }
            PickupVariant = { PICKUP_COLLECTIBLE=100 }
            function ConchBlessing:AddCallback(id, fn)
                callbacks[id] = callbacks[id] or {}
                table.insert(callbacks[id], fn)
            end
            function dispatch(id, ...)
                for _, fn in ipairs(callbacks[id] or {}) do fn(nil, ...) end
            end
            player = {}
            Isaac = {
                GetPlayer = function() return player end,
                ConsoleOutput = function(s) logs[#logs+1] = s end,
                DebugString = function() end,
                ExecuteCommand = function(cmd) restarts[#restarts+1] = cmd; pendingRestart=true end,
                GetRoomEntities = function() return {} end,
            }
            function tick()
                dispatch(ModCallbacks.MC_POST_UPDATE)
                if pendingRestart then pendingRestart=false; dispatch(ModCallbacks.MC_POST_GAME_STARTED, false) end
            end
            function drain()
                for _=1,1000 do if not bench.isRunning() then return end; tick() end
                error('runner did not terminate')
            end
            function output() return table.concat(logs) end
            bench = require('scripts.dev.test_bench')
        """)

    def run_lua(self, script):
        self.lua.execute(script)

    def test_perf_rejects_a_room_change_or_lost_combat_targets(self):
        self.run_lua('''
            require('scripts.dev.perf_probe')
            local level={GetCurrentRoomIndex=function() return 84 end}
            local room={GetFrameCount=function() return 350 end}
            Game=function() return {GetLevel=function() return level end,GetRoom=function() return room end} end
            local ctx={roomIndex=84,roomAge=50,enemies={}}
            for i=1,10 do
                ctx.enemies[i]={Ref={Exists=function() return true end,IsDead=function() return false end}}
            end
            local tested=0
            for _,op in ipairs(bench.describe('cb test perf')) do
                if op.kind=='require' and op.label:find('enemies stayed',1,true) then
                    assert(op.fn(nil,ctx))
                    ctx.roomIndex=85; assert(not op.fn(nil,ctx)); ctx.roomIndex=84
                    ctx.roomAge=200; assert(not op.fn(nil,ctx)); ctx.roomAge=50
                    local ref=ctx.enemies[1].Ref
                    ctx.enemies[1].Ref=nil; assert(not op.fn(nil,ctx)); ctx.enemies[1].Ref=ref
                    tested=tested+1
                end
            end
            assert(tested==2)
        ''')

    def test_perf_displacement_is_constrained_only_near_exits_in_stress_windows(self):
        self.run_lua("""
            require('scripts.dev.perf_probe')
            Vector={Zero={X=0,Y=0}}
            local first={Position={X=250,Y=200},Velocity={X=1,Y=2}}
            local second={Position={X=100,Y=399},Velocity={X=0,Y=5}}
            local room={}
            function room:GetClampedPosition(pos,margin)
                return {X=pos.X,Y=math.min(400-margin,pos.Y)}
            end
            Game=function() return {GetNumPlayers=function() return 2 end,GetRoom=function() return room end} end
            Isaac.GetPlayer=function(i) return i==0 and first or second end
            local got=0
            for _,op in ipairs(bench.describe('cb test perf')) do
                if op.kind=='until' and op.label=='all items, empty room' then
                    local ctx={updates=0,given={}}
                    op.fn(first,ctx)
                    assert(first.Position.X==250 and first.Velocity.Y==2)
                    assert(second.Position.Y<399 and second.Velocity.Y==0 and ctx.corrections==1)
                    op.fn(first,ctx)
                    assert(ctx.corrections==1)
                    got=got+1
                end
            end
            assert(got==1)
        """)

    def test_perf_lightning_rejects_merged_misdirected_or_extra_hits(self):
        self.run_lua("""
            require('scripts.dev.perf_probe')
            DamageFlag={DAMAGE_IGNORE_ARMOR=8}
            GetPtrHash=function(npc) return npc.hash end
            local checked=0
            for _,op in ipairs(bench.describe('cb test perf lightning')) do
                if op.kind=='check' then
                    local wet=op.label:find('wet',1,true)~=nil
                    local ctx={targets={},before={},hits={},elapsed=0}
                    for id=1,10 do
                        ctx.before[id]=1000
                        ctx.targets[id]={hash=id,HitPoints=wet and 760 or 880}
                        for i=1,(wet and 132 or 12) do
                            ctx.hits[#ctx.hits+1]={hash=id,amount=i<=12 and 10 or 1,flags=8}
                        end
                    end
                    assert(op.fn(nil,ctx))
                    local h=ctx.hits[1]
                    h.flags=0; assert(not op.fn(nil,ctx)); h.flags=8
                    h.hash=2; assert(not op.fn(nil,ctx)); h.hash=1
                    ctx.hits[#ctx.hits+1]={hash=11,amount=10,flags=8}
                    assert(not op.fn(nil,ctx)); table.remove(ctx.hits)
                    ctx.targets[1].HitPoints=ctx.targets[1].HitPoints+1
                    assert(not op.fn(nil,ctx))
                    ctx.targets[1].HitPoints=ctx.targets[1].HitPoints-1
                    if wet then
                        -- Same HP loss, ten separate shocks collapsed into one direct hit.
                        for i=1,10 do table.remove(ctx.hits) end
                        ctx.hits[#ctx.hits+1]={hash=10,amount=10,flags=8}
                        assert(not op.fn(nil,ctx))
                    end
                    checked=checked+1
                end
            end
            assert(checked==2)
        """)

    def test_plunder_post_requires_the_correct_position_for_the_actual_door_layout(self):
        self.load_item_probe()
        self.run_lua("""
            DoorSlot={UP0=1,UP1=5}
            function Vector(x,y)
                return {X=x,Y=y,Distance=function(self,p)
                    return math.sqrt((self.X-p.X)^2+(self.Y-p.Y)^2)
                end}
            end
            local doors={}
            local room={}
            function room:GetCenterPos() return Vector(320,280) end
            function room:GetTopLeftPos() return Vector(60,140) end
            function room:GetDoor(i) return doors[i] end
            function room:GetDoorSlotPosition(i) return Vector(doors[i] or 320,120) end
            Game=function() return {GetRoom=function() return room end} end
            local check
            for _,op in ipairs(bench.describe('cb test plunder satan_patterns')) do
                if op.kind=='check' and op.label:find('between patterns',1,true) then check=op.fn end
            end
            local function at(x,y) return check(nil,{satan={Ref={Position=Vector(x,y)}}}) end
            assert(at(320,200) and not at(320,160))
            doors[1]=320
            assert(at(320,160) and not at(320,200) and not at(320,172))
            doors[1]=200
            assert(at(320,200) and not at(200,160))
            doors[5]=330
            assert(at(330,160) and not at(320,200))
        """)

    def test_restart_isolation_and_summary(self):
        self.run_lua("""
            order={}
            for _, name in ipairs({'first','second'}) do
                bench.register({command=name, restartCommand='restart 0', build=function(p)
                    p.act(function() order[#order+1]=name; assert(#restarts == #order) end)
                    p.check('pass', function() return true, 'ok' end)
                    p.check('skip', function() return nil, 'optional API absent' end)
                end})
            end
            assert(bench.startSuite('suite', {'first','second'}))
            assert(not bench.start('first', true))
            drain()
            assert(#restarts == 3 and #order == 2)
            assert(output():find('suite END: 2 PASS, 0 FAIL, 2 SKIP',1,true))
        """)

    def test_floor_curses_only_change_in_isolated_benches_and_respect_explicit_cases(self):
        self.run_lua("""
            local eval=callbacks[12][1]
            local ctx
            bench.register({command='floor', build=function(p)
                p.act(function(_,c) ctx=c end)
                p.wait(2)
                p.check('ran',function() return true,'ok' end)
            end})
            assert(eval(nil,127)==nil)
            assert(bench.start('floor',true))
            assert(eval(nil,127)==0)
            tick(); tick()
            for n=0,127 do assert(eval(nil,n)==0) end
            ctx.floorCurseMask=2
            assert(eval(nil,32)==0 and eval(nil,34)==2)
            ctx.caseCtx={forceFloorCurse=1}
            assert(eval(nil,34)==1)
            ctx.caseCtx=nil
            assert(eval(nil,34)==2)
            tick(); tick()
            assert(bench.isRunning() and eval(nil,127)==nil, 'leaked into final restart')
            drain()
            assert(bench.start('floor',false))
            assert(eval(nil,127)==nil)
            drain()
            assert(bench.start('floor',true))
            bench.stop()
            assert(eval(nil,127)==nil)
            drain()
            bench.register({command='next',build=function(p) p.wait(1) end})
            assert(bench.startSuite('suite',{'floor','next'}))
            tick(); tick(); tick(); tick()
            assert(eval(nil,127)==0,'suite hand-off must remain isolated')
            drain()
            assert(eval(nil,127)==nil)
        """)

    def test_environment_guard_observes_persistent_modifiers_before_fixture_and_only_once(self):
        self.run_lua("""
            local game, level, seeds = {Challenge=0}, {}, {}
            Game=function() return game end
            game.GetLevel=function() return level end
            game.GetSeeds=function() return seeds end
            game.GetDebugFlags=function() return game.debug end
            level.GetCurses=function() return game.curse or 0 end
            SeedEffect={SEED_NORMAL=0,SEED_SPEED=6,NUM_SEEDS=80}
            seeds.HasSeedEffect=function(_,id) assert(id==6); return game.fast end
            DebugFlag={INFINITE_HP=4,HIGH_DAMAGE=8,INFINITE_ITEM_CHARGES=128,HIGH_LUCK=256,QUICK_KILL=512}
            local ran=0
            bench.register({command='guard',build=function(p)
                p.act(function() ran=ran+1; game.curse=2 end)
                p.wait(1)
                p.check('deliberate curse',function() return game.curse==2,'ok' end)
            end})
            local function run() assert(bench.start('guard',true)); drain() end
            for _,flag in pairs(DebugFlag) do game.debug=flag; run() end
            game.debug=64; game.fast=true; run()
            game.fast=false; game.Challenge=7; run()
            game.Challenge=0; game.curse=32; run()
            assert(ran==0 and output():find('SEED_SPEED') and output():find('challenge=7')
                and output():find('unexpected curses=32') and output():find('debug=HIGH_LUCK'), output())
            game.curse=0; run()
            assert(ran==1 and output():find('PASS deliberate curse'),output())
            game.curse=0; game.GetDebugFlags=nil; game.GetSeeds=nil; run(); assert(ran==2)
            game.Challenge=3; assert(bench.start('guard',false)); drain(); assert(ran==3)
        """)

    def test_mode_sweep_restores_original_difficulty_on_finish_and_cancel(self):
        self.run_lua("""
            PlayerType={PLAYER_ISAAC=0}; Challenge={CHALLENGE_NULL=0}
            local modes={}
            Isaac.StartNewGame=function(player,ch,mode)
                assert(player==0 and ch==0)
                modes[#modes+1]=mode
                pendingRestart=true
            end
            bench.register({command='sweep',build=function(p)
                p.act(function(_,c) c.restoreDifficulty=#modes end)
                p.wait(2)
                p.check('done',function() return true,'ok' end)
            end})
            assert(bench.start('sweep',true));drain()
            assert(bench.start('sweep',true));tick();tick()
            assert(bench.stop())
            dispatch(ModCallbacks.MC_POST_RENDER)
            drain()
            assert(#modes==2 and modes[1]==0 and modes[2]==1 and #restarts==2)
        """)

    def test_water_probe_checks_actual_destination_and_never_warps_into_the_mineshaft(self):
        self.run_lua("""
            local plans={}
            local S={rows={}}
            S.add=function(_,name,_,fn)
                S.rows[#S.rows+1]={}
                plans[name]=fn
            end
            package.loaded['scripts.dev.item_scenarios']=S
            package.loaded['scripts.dev.item_test_support']={}
            LevelStage={STAGE1_2=2,STAGE2_2=4}
            StageType={STAGETYPE_REPENTANCE=4,STAGETYPE_REPENTANCE_B=5}
            RoomSubType={MINESHAFT_LOBBY=11}
            require('scripts.dev.dragon_water_probe')
            local level={stage=4,kind=4,curse=0}
            local desc={}
            for i=1,3 do
                desc[i]={Data={Subtype=i==2 and 11 or 1,Variant=10000+i},ListIndex=i,SafeGridIndex=40+i}
            end
            function level:GetStage() return self.stage end
            function level:GetStageType() return self.kind end
            function level:GetCurses() return self.curse end
            function level:GetRooms() return {Size=#desc,Get=function(_,i) return desc[i+1] end} end
            function level:GetRoomByIdx(idx,dim)
                if dim==(idx==43 and 1 or 0) then return desc[idx-40] end
            end
            local game={GetLevel=function() return level end,
                GetSeeds=function() return {GetStartSeedString=function() return 'TEST' end} end}
            Game=function() return game end
            local ops={}
            local function skip() end
            plans.water_mines({act=function(fn) ops[#ops+1]=fn end,section=skip,require=skip,
                waitUntil=skip,wait=skip,check=skip},42)
            local ctx={floor='4c'}
            ops[3](nil,ctx)
            assert(#ctx.list==1 and ctx.list[1].grid==41 and ctx.skipped==2)
            ctx.floor='4d'
            assert(not pcall(ops[3],nil,ctx),'wrong floor must fail')
            level.kind=5; level.curse=32
            assert(not pcall(ops[3],nil,ctx),'rerouted floor must fail')
            level.curse=0
            ops[3](nil,ctx)
            assert(#ctx.list==1 and ctx.skipped==2)
            level.stage=2;ctx.floor='2d'
            ops[3](nil,ctx)
            assert(#ctx.list==3 and ctx.list[3].dim==1 and ctx.skipped==0)
        """)

    def test_a_bench_without_checks_reports_measured_not_passing(self):
        """A bench that only records (notes and fixture requires) passed its
        fixture, nothing more: it says so under its END line and a suite counts
        its PASS apart (user: "다 pass로 처리하는거야?", Mjolnir's probes)."""
        self.run_lua("""
            bench.register({command='probe', restartCommand='restart 0', build=function(p)
                p.require('fixture', function() return true, 'ok' end)
                p.note('measured', function() return 'n=3' end)
            end})
            bench.register({command='tested', restartCommand='restart 0', build=function(p)
                p.require('fixture', function() return true, 'ok' end)
                p.check('behaviour', function() return true, 'ok' end)
            end})
            assert(bench.startSuite('suite', {'probe','tested'}))
            drain()
            local text = output()
            assert(text:find('probe END: 0 PASS, 0 FAIL, 0 SKIP ==\\n  MEASURED: no checks',1,true), text)
            assert(not text:find('tested END: 1 PASS, 0 FAIL, 0 SKIP ==\\n  MEASURED',1,true), text)
            assert(text:find('suite END: 1 PASS, 0 FAIL, 0 SKIP',1,true), text)
            assert(text:find('READY fixture',1,true) and not text:find('PASS fixture',1,true))
            assert(text:find('MEASURED 1 benches without checks: probe',1,true), text)
        """)

    def test_only_explicit_checks_can_pass_and_skips_need_a_reason(self):
        self.run_lua("""
            bench.register({command='truth',build=function(p)
                p.require('fixture',function() return true,'ready' end)
                p.guard('sanity',function() return true,'clean' end)
                p.check('number',function() return 0,'fake' end)
                p.check('text',function() return 'false' end)
                p.check('table',function() return {} end)
                p.check('forgot',function() end)
                p.check('white',function() return nil,'  ' end)
                p.check('unavailable',function() return nil,'no API' end)
                p.guard('leak',function() return false,'one survived' end)
                p.check('observed',function() return true,'measured' end)
            end})
            assert(bench.start('truth',false)); drain()
            local log=output()
            assert(log:find('truth END: 1 PASS, 6 FAIL, 1 SKIP',1,true),log)
            for _,expected in ipairs({'GUARD sanity','READY fixture','FAIL leak','invalid outcome of type number',
                'missing outcome and SKIP reason','SKIP unavailable','PASS observed'}) do
                assert(log:find(expected,1,true),expected)
            end
            bench.register({command='bad',build=function(p)
                p.require('invalid',function() return 1 end)
                p.check('never',function() return true end)
            end})
            assert(bench.start('bad',false)); drain()
            assert(output():find('bad END: 0 PASS, 1 FAIL, 0 SKIP',1,true))
        """)

    def test_look_marks_the_action_before_a_late_note_and_closes_on_error(self):
        self.run_lua("""
            draws=0
            Vector=function(x,y) return {X=x,Y=y} end
            Color=function(r,g,b) return {r,g,b} end
            Sprite=function() return {Load=function() end, SetFrame=function() end,
                Render=function() draws=draws+1 end} end
            bench.register({command='look',build=function(p)
                p.section('motion','moves right')
                p.wait(2)
                p.section('review')
                p.wait(2)
                p.note('LOOK',function() return 'returning' end)
                p.section('plain')
                p.wait(2)
                p.note('lookalike',function() return 'no marker' end)
                p.guard('cleanup',function() return true end)
            end})
            assert(bench.start('look',false))
            for i=1,12 do tick();dispatch(ModCallbacks.MC_POST_RENDER) end
            local log=output()
            assert(log:find('VISUAL 1 BEGIN look | motion',1,true),log)
            assert(log:find('VISUAL 1 END frames=2',1,true) and log:find('VISUAL 2 END frames=2',1,true),log)
            assert(log:find('REVIEW 2 visual windows',1,true) and log:find('MEASURED: no checks',1,true),log)
            assert(log:find('look END: 0 PASS, 0 FAIL, 0 SKIP',1,true) and draws==128,draws)
            bench.register({command='broken',build=function(p)
                p.wait(1)
                p.note('look: colour',function() return 'blue' end)
                p.act(function() error('stopped') end)
            end})
            Sprite=nil
            assert(bench.start('broken',false));tick();dispatch(ModCallbacks.MC_POST_RENDER);drain()
            assert(output():find('VISUAL 3 UNAVAILABLE',1,true),output())
            assert(output():find('VISUAL 3 END frames=0',1,true))
            assert(output():find('broken END: 0 PASS, 1 FAIL',1,true))
        """)

    def test_repeated_title_captures_the_previous_motion_but_static_checks_are_manual(self):
        self.run_lua("""
            bench.register({command='timing',build=function(p)
                p.section('movement')
                p.wait(2)
                p.section('movement','watch from the start')
                p.section('menu','requires the actual menu')
                p.check('text',function() return true end)
            end})
            local ops=bench.describe('timing')
            assert(ops[1].look=='watch from the start' and not ops[3].look)
            assert(ops[4].manual and not ops[4].look)
            assert(bench.start('timing',false)); drain()
            assert(output():find('REVIEW 1 visual windows',1,true))
            assert(output():find('MANUAL 1 criteria',1,true))
            assert(output():find('timing END: 1 PASS, 0 FAIL',1,true))
        """)

    def test_a_bench_does_not_start_while_another_mod_holds_the_controls(self):
        # Inventory Descriptions answers every action with "not pressed" while
        # its list is open; benches that shoot or walk would all fail.
        self.run_lua("""
            InputHook={IS_ACTION_PRESSED=0,IS_ACTION_TRIGGERED=1,GET_ACTION_VALUE=2}
            ButtonAction={ACTION_RIGHT=1,ACTION_SHOOTRIGHT=5}
            listOpen=true
            local idesc={Name='Inventory Descriptions'}
            Isaac.GetCallbacks=function(id)
                assert(id==ModCallbacks.MC_INPUT_ACTION)
                return {{Mod={Name='Quiet'},Function=function() return nil end},
                        {Mod=idesc,Function=function(mod,entity,hook,action)
                            assert(mod==idesc and entity==player and hook==InputHook.IS_ACTION_PRESSED)
                            if listOpen then return false end end}}
            end
            ran=0
            bench.register({command='walker', build=function(p) p.act(function() ran=ran+1 end) end})
            assert(not bench.start('walker', false),'started while the controls were held')
            assert(not bench.startSuite('suite', {'walker'}),'a suite started while the controls were held')
            assert(output():find('Inventory Descriptions is holding',1,true), output())
            listOpen=false
            assert(bench.start('walker', false)); drain(); assert(ran==1)
        """)

    def test_suite_restarts_into_each_members_own_character(self):
        self.run_lua("""
            for i, name in ipairs({'as_isaac','as_maggy','as_cain'}) do
                bench.register({command=name, restartCommand='restart '..(i-1),
                    finalRestartCommand=name=='as_cain' and 'restart 0' or nil,
                    build=function(p) p.check('ran', function() return true, 'ok' end) end})
            end
            assert(bench.startSuite('chars', {'as_isaac','as_maggy','as_cain'}))
            drain()
            assert(table.concat(restarts,'|')=='restart 0|restart 1|restart 2|restart 0',table.concat(restarts,'|'))
            restarts={}
            bench.register({command='alone', restartCommand='restart 5', build=function(p) p.check('ran', function() return true, 'ok' end) end})
            bench.start('alone', true); drain()
            assert(table.concat(restarts,'|')=='restart 5|restart 5','a single bench clears with its own command')
        """)

    def test_progress_renders_real_suite_index_wait_and_cancellation(self):
        self.run_lua("""
            local drawn={}
            Isaac.GetScreenWidth=function() return 800 end
            Isaac.GetTextWidth=function(text) return #text*5 end
            Isaac.RenderText=function(text,x,y,r,g,b,a)
                if r~=0 then drawn[#drawn+1]=text end
            end
            local function screen()
                drawn={}; dispatch(ModCallbacks.MC_POST_RENDER); return table.concat(drawn,' | ')
            end
            assert(screen()=='','idle HUD must be empty')
            local commands={}
            for i=1,209 do
                commands[i]='cb test item'..i..' lifecycle'
                bench.register({command=commands[i],build=function(p)
                    p.section('acquisition and removal'); p.wait(3)
                end})
            end
            bench.startSuite('cb test',commands)
            local s=screen()
            assert(s:find('1/209 Test - '..commands[1],1,true),s)
            assert(s:find('Restarting test run',1,true),s)
            tick(); tick()
            s=screen()
            assert(s:find('acquisition and removal',1,true),s)
            assert(s:find('Step 2/2: Wait: 2 ticks remaining',1,true),s)
            tick(); assert(screen():find('1 ticks remaining',1,true))
            tick(); tick()
            s=screen(); assert(s:find('1/209',1,true) and s:find('clearing test run',1,true),s)
            tick()
            s=screen(); assert(s:find('2/209 Test - '..commands[2],1,true),s)
            bench.stop()
            s=screen(); assert(s:find('Cancelled - clearing test run',1,true),s)
            drain(); assert(screen()=='','cancelled suite HUD must disappear')
        """)

    def test_progress_wait_deadline_wraps_inside_screen_and_single_run_finishes(self):
        self.run_lua("""
            local drawn={}
            Isaac.GetScreenWidth=function() return 240 end
            Isaac.GetTextWidth=function(text) return #text*6 end
            Isaac.RenderText=function(text,x,y,r,g,b,a)
                assert(x>=16 and x+#text*6<=225,'progress overflows narrow screen')
                if r~=0 then drawn[#drawn+1]=text end
            end
            local ready=false
            bench.register({command='cb test kronos box_of_friends',build=function(p)
                p.section('KRONOS / temporary room effect')
                p.waitUntil(function() return ready end,30,'observe actual familiar absorption')
                p.check('completed',function() return true,'ok' end)
            end})
            bench.start('cb test kronos box_of_friends',false); tick()
            dispatch(ModCallbacks.MC_POST_RENDER)
            local s=table.concat(drawn,' ')
            assert(s:find('1/1 Test',1,true),s)
            assert(s:find('observe actual familiar absorption',1,true),s)
            assert(s:find('timeout in 29 ticks',1,true),s)
            ready=true; drain(); drawn={}; dispatch(ModCallbacks.MC_POST_RENDER)
            assert(#drawn==0,'completed single test HUD must disappear')
        """)

    def test_progress_render_failure_reports_once_without_stalling_bench(self):
        self.run_lua("""
            Isaac.RenderText=function() error('render unavailable') end
            bench.register({command='short',build=function(p) p.wait(4) end})
            bench.start('short',false)
            dispatch(ModCallbacks.MC_POST_RENDER); dispatch(ModCallbacks.MC_POST_RENDER)
            local _,count=output():gsub('Progress display failed:','')
            assert(count==1,'render failure must not flood the log')
            drain(); assert(bench.status()=='idle')
            assert(output():find('short END: 0 PASS, 0 FAIL',1,true))
        """)

    def test_timeout_aborts_dependent_actions_and_runs_next_member(self):
        self.run_lua("""
            bench.register({command='timeout', build=function(p)
                p.waitUntil(function() return false end, 2, 'expected transition')
                p.act(function() error('must not run after timeout') end)
            end})
            bench.register({command='next', build=function(p) p.check('next runs',function() return true end) end})
            bench.startSuite('suite', {'timeout','next'}); drain()
            assert(output():find('timed out after 2 updates',1,true))
            assert(not output():find('must not run after timeout',1,true))
            assert(output():find('suite END: 1 PASS, 1 FAIL, 0 SKIP',1,true))
        """)

    def test_build_action_wait_and_cleanup_errors(self):
        self.run_lua("""
            for _, kind in ipairs({'build','action','wait','cleanup','section'}) do
                bench.register({command=kind, cleanup=function() if kind=='cleanup' then error('cleanup failure') end end,
                    onSection=function() if kind=='section' then error('section failure') end end,
                    build=function(p)
                        if kind=='build' then error('build failure') end
                        p.section('start')
                        if kind=='action' then p.act(function() error('action failure') end) end
                        if kind=='wait' then p.waitUntil(function() error('wait failure') end,2) end
                    end})
            end
            bench.startSuite('suite', {'build','action','wait','cleanup','section'}); drain()
            assert(#restarts==6)
            assert(output():find('suite END: 0 PASS, 5 FAIL, 0 SKIP',1,true))
        """)

    def test_failed_prerequisite_aborts_only_its_bench(self):
        self.run_lua("""
            for _, mode in ipairs({'false','error','skip'}) do
                bench.register({command=mode,build=function(p)
                    p.require('fixture ready',function()
                        if mode=='error' then error('fixture broken') end
                        if mode=='skip' then return nil,'optional provider absent' end
                        return false,'unexpected fixture state'
                    end)
                    p.act(function() error('dependent action executed') end)
                end})
            end
            bench.register({command='next',build=function(p) p.check('next runs',function() return true end) end})
            bench.startSuite('suite',{'false','error','skip','next'}); drain()
            assert(not output():find('dependent action executed',1,true))
            assert(output():find('suite END: 1 PASS, 2 FAIL, 1 SKIP',1,true))
        """)

    def test_game_over_recovers_without_update_callbacks(self):
        self.run_lua("""
            local dead=false
            player.IsDead=function() return dead end
            local execute=Isaac.ExecuteCommand
            Isaac.ExecuteCommand=function(cmd) dead=false; execute(cmd) end
            bench.register({command='dies',build=function(p)
                p.wait(100)
                p.act(function() error('dead-player dependent action') end)
            end})
            bench.register({command='next',build=function(p) p.check('next runs',function() return true end) end})
            bench.startSuite('suite',{'dies','next'}); tick(); tick()
            dead=true
            dispatch(ModCallbacks.MC_POST_RENDER) -- no POST_UPDATE during game over
            assert(pendingRestart)
            pendingRestart=false; dispatch(ModCallbacks.MC_POST_GAME_STARTED,false)
            drain()
            assert(output():find('test player died',1,true))
            assert(not output():find('dead-player dependent action',1,true))
            assert(output():find('suite END: 1 PASS, 1 FAIL, 0 SKIP',1,true))
        """)

    def test_expected_revival_pauses_steps_but_has_a_render_deadline(self):
        self.run_lua("""
            local dead=false
            player.IsDead=function() return dead end
            bench.register({command='revival',build=function(p)
                p.act(function(_,ctx) ctx.expectedDeathFrames=2; dead=true end)
                p.check('alive after revival',function(_,ctx) ctx.expectedDeathFrames=nil; return not dead end)
            end})
            bench.start('revival',false); tick()
            assert(not output():find('alive after revival',1,true))
            dispatch(ModCallbacks.MC_POST_RENDER)
            dead=false; drain()
            assert(output():find('revival END: 1 PASS, 0 FAIL, 0 SKIP',1,true))
            logs={}
            bench.start('revival',false); tick()
            for _=1,3 do dispatch(ModCallbacks.MC_POST_RENDER) end
            assert(output():find('revival timeout',1,true))
            assert(not output():find('PASS alive after revival',1,true))
            assert(pendingRestart)
        """)

    def test_unregistered_target_markers_are_not_counted_as_a_death(self):
        self.run_lua("""
            H=require('scripts.dev.item_test_support')
            local npc={GetData=function() return {__ConchBlessingTestTarget=12} end}
            assert(not H.deathObserved(player,{deathToken=12}))
            dispatch(ModCallbacks.MC_POST_NPC_DEATH,npc)
            assert(not H.deathObserved(player,{deathToken=12}),'a marker without tracked entity identity passed')
            assert(not H.deathObserved(player,{deathToken=13}))
            H.cleanup({})
            assert(not H.deathObserved(player,{deathToken=12}))
        """)

    def test_cancellation_restores_run_and_keeps_total(self):
        self.run_lua("""
            cleaned=0
            bench.register({command='slow',cleanup=function() cleaned=cleaned+1 end,build=function(p) p.wait(500) end})
            bench.register({command='never',build=function() error('should not start') end})
            bench.startSuite('suite', {'slow','never'}); tick(); tick()
            assert(bench.stop()); assert(bench.stop()); drain()
            assert(cleaned==1 and #restarts==2)
            assert(output():find('Finished 1/2 benches (CANCELLED',1,true))
            assert(not output():find('never START',1,true))
            assert(bench.status()=='idle')
        """)

    def test_invalid_suites_do_not_partially_start(self):
        self.run_lua("""
            bench.register({command='ok',build=function() end})
            assert(not pcall(bench.startSuite,'bad',{'ok','missing'}))
            assert(not pcall(bench.startSuite,'bad',{'ok','ok'}))
            assert(not pcall(bench.startSuite,'bad',{}))
            assert(not bench.isRunning() and #restarts==0)
            assert(not pcall(bench.register,{command='ok',build=function() end}))
        """)

    def test_stop_before_initial_restart_never_builds_plan(self):
        self.run_lua("""
            bench.register({command='cancel_early',build=function() error('cancelled plan ran') end})
            bench.start('cancel_early',true); bench.stop(); drain()
            assert(#restarts==1)
            assert(not output():find('cancelled plan ran',1,true))
        """)

    def test_no_player_deadline_and_unexpected_restart(self):
        self.run_lua("""
            bench.register({command='lost',maxUpdates=2,build=function(p) p.wait(100) end})
            bench.start('lost',false); player=nil; drain()
            assert(output():find('bench deadline',1,true))
            player={}; bench.start('lost',false)
            dispatch(ModCallbacks.MC_POST_GAME_STARTED,false)
            assert(not bench.isRunning())
            assert(output():find('unexpected restart',1,true))
        """)

    def load_item_probe(self):
        source = (ROOT / 'scripts/conch_blessing_items.lua').read_text(encoding='utf-8-sig')
        starts = list(re.finditer(r'^    ([A-Z_0-9]+) = \{', source, re.M))
        rows = []
        for i, match in enumerate(starts):
            block = source[match.end():starts[i+1].start() if i+1 < len(starts) else len(source)]
            item_type = re.search(r'type\s*=\s*"(passive|active|trinket|familiar)"', block).group(1)
            pending = bool(re.search(r'WorkingNow\s*=\s*true', block))
            rows.append((match.group(1), item_type, pending))
        self.assertTrue(rows, 'no ItemData rows parsed')
        self.lua.globals().expected_rows = len(rows)
        self.run_lua("""
            TrinketType={TRINKET_GOLDEN_FLAG=32768}
            Game=function() return {GetNumPlayers=function() return 1 end} end
        """)
        for i, (key, item_type, pending) in enumerate(rows):
            self.lua.globals().ConchBlessing.ItemData[key] = self.lua.table_from(
                {'type': item_type, 'id': i+1000, 'WorkingNow': pending})
        self.run_lua("""
            probe=require('scripts.dev.item_probe')
            assert(#probe.keys == expected_rows)
            for _, key in ipairs(probe.keys) do
                local item=ConchBlessing.ItemData[key]
                assert(bench.get(probe.commands[key]), key..' missing command')
                if not item.WorkingNow then assert(probe.contracts[key],key..' missing behavior contract') end
            end
        """)
    def test_every_registry_row_has_command_and_released_contract(self):
        self.load_item_probe()
        # Build every plan with real builders (no gameplay actions); catches absent
        # functions/enum use at construction time and unintended closure capture.
        self.run_lua("""
            CacheFlag={}; CollectibleType={}; PlayerType={}; ActiveSlot={}; EntityType={};
            for _, key in ipairs(probe.keys) do
                local n=0
                local p=setmetatable({}, {__index=function() return function() n=n+1 end end})
                bench.get(probe.commands[key]).build(p)
                assert(n>0, key..' empty plan')
            end
            for _,row in ipairs(probe.scenarios.rows) do
                if not row.external then
                    local n=0
                    local p=setmetatable({}, {__index=function() return function() n=n+1 end end})
                    bench.get(row.command).build(p)
                    assert(n>0,row.command..' empty scenario')
                end
            end
            local total=0
            for key,item in pairs(require('scripts.locale.en').items) do
                for name in pairs(item.synergies or {}) do
                    local command=assert((probe.scenarios.coverage[key] or {})[name],key..':'..name..' missing synergy case')
                    assert(bench.get(command) or command=='cb test appraisal detail',command..' missing command')
                    total=total+1
                end
            end
            assert(total==215,'update the documented synergy inventory when it changes')
            local fields=probe.scenarios.coverage.MJOLNIR
            assert(fields.strange_attractor=='cb test mjolnir attractor' and fields.lump_of_coal=='cb test mjolnir coal')
            assert(not fields.nine_volt and not fields.technology_zero)
            for _,name in ipairs({'cb test kronos detail','cb test live_eye detail','cb test appraisal detail'}) do
                bench.register({command=name,build=function() end})
            end
            local suite=probe.suiteCommands(probe.keys)
            local seen={}
            for _,command in ipairs(suite) do
                assert(not seen[command],'duplicate suite entry '..command)
                seen[command]=true
            end
            scenario_count=#probe.scenarios.rows
            suite_count=#suite
            local selected
            bench.startSuite=function(_,commands) selected=commands end
            for _,group in ipairs({'damage','conditions','synergies'}) do
                dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..group)
                assert(selected and #selected>0,group..' group is empty')
                for _,command in ipairs(selected) do assert(bench.get(command),command..' not registered') end
            end
            bench.start('cb test snake lifecycle',false); drain()
            assert(output():find('0 PASS, 0 FAIL, 1 SKIP',1,true))
        """)

    def test_parameter_commands_route_all_items_and_cases(self):
        self.load_item_probe()
        self.run_lua("""
            local started, selected, label, restart
            bench.start=function(name,withRestart) started=name; restart=withRestart end
            bench.startSuite=function(name,commands) label=name; selected=commands end
            for _,name in ipairs({'cb test kronos detail','cb test live_eye detail','cb test appraisal detail'}) do
                bench.register({command=name,build=function() end})
            end
            for _,key in ipairs(probe.keys) do
                dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..string.lower(key))
                assert(label=='cb test '..string.lower(key))
                local expected=probe.suiteCommands({key})
                assert(table.concat(selected,'|')==table.concat(expected,'|'),key..' wrong item suite')
                dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..key..' lifecycle')
                assert(started==probe.commands[key] and restart==true,key..' wrong lifecycle')
                assert(started=='cb test '..string.lower(key)..' lifecycle')
            end
            for _,row in ipairs(probe.scenarios.rows) do
                dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..row.key..' '..row.name)
                assert(started==row.command and restart==true,row.command..' unreachable case')
                assert(not row.command:match('^conch_test_'),'legacy command exposed')
            end
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'CONCH_TEST','  KrOnOs   BoX_Of_FrIeNdS  ')
            assert(started=='cb test kronos box_of_friends')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'kronos detail')
            assert(started=='cb test kronos detail')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'all')
            assert(label=='cb test' and #selected==584,'update the documented suite count when it changes (got '..#selected..')')
            local chargeCount=0
            for _,command in ipairs(selected) do
                if command=='cb test mjolnir techcharge' then chargeCount=chargeCount+1 end
            end
            assert(chargeCount==1,'the charge and laser path regression runs once in the default suite')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test dragon')
            assert(table.concat(selected,'|')=='cb test dragon lifecycle|cb test dragon boss_armor')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'rat characters')
            assert(label=='cb test rat characters' and #selected==34,'every selectable character once')
            for _,name in ipairs(selected) do assert(name:match('^cb test rat same_')) end
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'severed_oath compare')
            assert(label=='cb test severed_oath compare' and #selected==50)
            assert(selected[1]=='cb test severed_oath compare_capacity0_native')
            assert(selected[2]=='cb test severed_oath compare_capacity0_oath')
            for _,name in ipairs(selected) do
                assert(not bench.get(name).reuseGroup,'comparison arm reused a consumed pool')
                assert(bench.get(name).resetReason:find('consumes pools',1,true))
            end
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'severed_oath birthright')
            assert(label=='cb test severed_oath birthright' and #selected==22)
            assert(selected[1]=='cb test severed_oath birthright_first_visit_birthright')
            assert(selected[2]=='cb test severed_oath birthright_first_visit_oath')
            for _,name in ipairs(selected) do
                assert(not bench.get(name).reuseGroup,'Birthright arm reused a consumed pool')
                assert(bench.get(name).resetReason:find('consumes pools',1,true))
            end
            -- Family Combo against its vanilla control, Binge Eater, case by case.
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'kids_menu parity')
            assert(label=='cb test kids_menu parity' and #selected==24)
            assert(selected[1]=='cb test kids_menu parity_first_visit_binge')
            assert(selected[2]=='cb test kids_menu parity_first_visit_kids')
            for _,name in ipairs(selected) do
                assert(not bench.get(name).reuseGroup,'Binge Eater arm reused a changed run')
                assert(bench.get(name).resetReason:find('fresh run',1,true))
            end
            local previous=selected
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'severed_oath compare extra')
            assert(selected==previous,'trailing parameter started a broader suite')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'severed_oath cycles')
            assert(label=='cb test severed_oath cycles' and #selected==4)
            assert(table.concat(selected,'|')=='cb test severed_oath cycle_ownership|cb test severed_oath dice_copy_split'
                ..'|cb test severed_oath cycle_stacking|cb test severed_oath golden_cycle')
        """)

    def test_aliases_detailed_helpers_and_shared_probes_use_the_single_command(self):
        self.load_item_probe()
        self.run_lua('''
            local started,selected,helper,helped,rng,rounding
            bench.start=function(name) started=name end
            bench.startSuite=function(_,commands) selected=commands end
            for _,name in ipairs({'cb test kronos detail','cb test live_eye detail','cb test appraisal detail'}) do
                bench.register({command=name,build=function() end,help=function() helped=true end,
                    handle=function(action,words,p) helper=table.concat(words,' '); return p==player end})
            end
            bench.register({command='cb test locale',build=function() end})
            for alias,key in pairs({appraisal='APPRAISAL_CERTIFICATE',belt='UTILITY_BELT',liveeye='LIVE_EYE'}) do
                dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..alias)
                assert(table.concat(selected,'|')==table.concat(probe.suiteCommands({key}),'|'))
            end
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'kronos detail caption 8'); assert(helper=='caption 8')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'kronos detail help'); assert(helped)
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'locale'); assert(started=='cb test locale')
            -- The console's split of `cb test locale`; the pre-rename word still works,
            -- and any other `cb` word starts nothing.
            started=nil; dispatch(ModCallbacks.MC_EXECUTE_CMD,'conch_test','locale'); assert(started=='cb test locale')
            started=nil; dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','tset locale'); assert(started==nil)
            started=nil; dispatch(ModCallbacks.MC_EXECUTE_CMD,'CB','TEST locale'); assert(started=='cb test locale')
            package.loaded['scripts.dev.rng_probe']={run=function(params) rng=params end}
            package.loaded['scripts.dev.stat_rounding_probe']={execute=function(params) rounding=params end}
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'rng 2000 luck 5'); assert(rng=='2000 luck 5')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'rounding sweep 6'); assert(rounding=='sweep 6')
            local listed=0
            package.loaded['scripts.dev.morph_probe']={list=function() listed=listed+1; return {'a','b'} end,
                commandFor=function(word)
                    if word==nil then return 'cb test morph' end
                    if word=='kronos' then return 'cb test morph kronos' end
                end}
            started=nil; dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'morph'); assert(started=='cb test morph')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'morph kronos'); assert(started=='cb test morph kronos')
            started=nil; dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'morph list'); assert(listed==1 and started==nil)
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'morph live_eye'); assert(started==nil,'pending item has no applied bench')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'morph kronos extra'); assert(started==nil,'trailing words rejected')
            bench.isRunning=function() return true end
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'rng 9'); assert(rng=='2000 luck 5')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'kronos detail caption 9'); assert(helper=='caption 8')
        ''')

    def test_thurisaz_cases_helpers_and_parameters_route_through_cb_test(self):
        self.load_item_probe()
        self.run_lua("""
            local enum=function() return setmetatable({}, {__index=function(_, k) return #k end}) end
            CollectibleType, FamiliarVariant, EntityType, PickupVariant = enum(), enum(), enum(), enum()
            UseFlag={USE_NOANIM=1,USE_NOANNOUNCER=2}
            local Rune=require('scripts.dev.thurisaz_probe')
            local names={'basic','more','flies','temporary','kronos','stand_ins','exclusions','conversion',
                'gb_bug','clear_rune','card','drop','pool','repick_1','repick_2','repick_3','repick_4','repick_5'}
            assert(#Rune.commands()==#names)
            for i,name in ipairs(names) do
                local command='cb test thurisaz '..name
                assert(Rune.commands()[i]==command and Rune.commandFor(name)==command)
                local def=bench.get(command); assert(def and def.restartCommand=='restart 0', command)
                local ops=0
                local plan=setmetatable({}, {__index=function() return function() ops=ops+1 end end})
                def.build(plan); assert(ops>5, command..' built no steps')
            end
            local started,suiteName,suiteList,helped
            bench.start=function(name) started=name end
            bench.startSuite=function(name,list) suiteName=name; suiteList=list end
            Rune.helper=function(name,words) helped=name..':'..table.concat(words,' ') end
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'thurisaz')
            assert(suiteName=='cb test thurisaz' and #suiteList==#names)
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'thurisaz kronos'); assert(started=='cb test thurisaz kronos')
            started=nil
            for _,params in ipairs({'thurisaz typo','thurisaz kronos extra','thurisaz list extra','thurisaz give 2 3','thurisaz ledger x'}) do
                dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..params)
            end
            assert(started==nil and helped==nil,'invalid parameters started something')
            assert(output():find('Unknown case: typo',1,true))
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'thurisaz give 2'); assert(helped=='give:thurisaz give 2')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'thurisaz ledger'); assert(helped=='ledger:thurisaz ledger')
            assert(started==nil,'a helper never starts a bench')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'thurisaz list')
            assert(output():find('cb test thurisaz drop',1,true) and output():find('give [N]',1,true))
        """)

    def test_uruz_cases_and_helpers_route_through_cb_test(self):
        self.load_item_probe()
        self.run_lua("""
            local enum=function() return setmetatable({}, {__index=function(_, k) return #k end}) end
            CollectibleType, FamiliarVariant, EntityType, PickupVariant = enum(), enum(), enum(), enum()
            UseFlag={USE_NOANIM=1,USE_NOANNOUNCER=2}
            local Rune=require('scripts.dev.uruz_probe')
            local names={'kills','stack','room_keeps','expires','hit_keeps','clear_rune','card'}
            assert(#Rune.commands()==#names)
            for i,name in ipairs(names) do
                local command='cb test uruz '..name
                assert(Rune.commands()[i]==command and Rune.commandFor(name)==command)
                local def=bench.get(command); assert(def and def.restartCommand=='restart 0', command)
                local ops=0
                local plan=setmetatable({}, {__index=function() return function() ops=ops+1 end end})
                def.build(plan); assert(ops>5, command..' built no steps')
            end
            local started,suiteName,suiteList,helped
            bench.start=function(name) started=name end
            bench.startSuite=function(name,list) suiteName=name; suiteList=list end
            Rune.helper=function(name,words) helped=name..':'..table.concat(words,' ') end
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'uruz')
            assert(suiteName=='cb test uruz' and #suiteList==#names)
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'uruz stack'); assert(started=='cb test uruz stack')
            started=nil
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'uruz typo')
            assert(started==nil and helped==nil and output():find('Unknown case: typo',1,true))
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'uruz earned'); assert(helped=='earned:uruz earned')
        """)

    def test_conch_ticket_cases_helpers_and_alias_route_through_cb_test(self):
        self.load_item_probe()
        self.run_lua("""
            local enum=function() return setmetatable({}, {__index=function(_, k) return #k end}) end
            CollectibleType, FamiliarVariant, EntityType, PickupVariant, ButtonAction = enum(), enum(), enum(), enum(), enum()
            local Ticket=require('scripts.dev.conch_ticket_probe')
            local names={'pick','rooms','use','card','pool','tarot_cloth'}
            assert(#Ticket.commands()==#names)
            for i,name in ipairs(names) do
                local command='cb test conch_ticket '..name
                assert(Ticket.commands()[i]==command and Ticket.commandFor(name)==command)
                local def=bench.get(command); assert(def and def.restartCommand=='restart 0', command)
                local ops=0
                local plan=setmetatable({}, {__index=function() return function() ops=ops+1 end end})
                def.build(plan); assert(ops>5, command..' built no steps')
            end
            local started,suiteName,suiteList,helped
            bench.start=function(name) started=name end
            bench.startSuite=function(name,list) suiteName=name; suiteList=list end
            Ticket.helper=function(name,words) helped=name..':'..table.concat(words,' ') end
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'ticket')
            assert(suiteName=='cb test conch_ticket' and #suiteList==#names, 'the short name runs the suite')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'conch_ticket use'); assert(started=='cb test conch_ticket use')
            started=nil
            for _,params in ipairs({'ticket typo','ticket use extra','ticket queue extra','ticket give 1 2'}) do
                dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..params)
            end
            assert(started==nil and helped==nil,'invalid parameters started something')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'ticket queue'); assert(helped=='queue:ticket queue')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'conch_ticket give 3'); assert(helped=='give:conch_ticket give 3')
            dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..'ticket list')
            assert(output():find('cb test conch_ticket card',1,true) and output():find('queue | clear',1,true))
        """)

    def test_sequential_bundle_uses_one_run_and_aborts_on_failed_boundary(self):
        self.run_lua('''
            local S=require('scripts.dev.item_scenarios'); local H=require('scripts.dev.item_test_support')
            Game=function() return {GetFrameCount=function() return 10 end} end
            local seen,cleaned={},{}
            for _,name in ipairs({'a','b','c'}) do
                S.add('FIXTURE',name,{},function(p)
                    p.act(function(_,ctx)
                        assert(ctx.marker==nil,'case context leaked')
                        ctx.marker=name; seen[#seen+1]=name
                        ctx.cleanupFns={function() cleaned[#cleaned+1]=name end}
                    end)
                    p.waitUntil(function(_,ctx) return ctx.marker==name end,2,'case context')
                    p.eq('scoped equation',function(_,ctx) return ctx.marker end,name)
                end)
            end
            local fail
            S.sequenceBundle('FIXTURE','batch',{}, {'a','b','c'},nil,function(p)
                p.require('clean boundary',function(_,ctx) return ctx.marker~=fail end)
            end)
            local build=S.rows[#S.rows].build
            bench.register({command='wrapped',build=function(p) build(p,1) end,cleanup=H.cleanup})
            bench.start('wrapped',true); drain()
            assert(table.concat(seen)=='abc' and table.concat(cleaned)=='abc')
            assert(#restarts==2,'bundle restarted between cases')
            seen={}; cleaned={}; restarts={}; fail='b'
            bench.start('wrapped',true); drain()
            assert(table.concat(seen)=='ab' and table.concat(cleaned)=='ab','failed case cleanup or abort was lost')
            assert(#restarts==2 and output():find('FAIL clean boundary',1,true))
            assert(output():find('NOT RUN FIXTURE / c',1,true),'unexecuted case hidden by bundle summary')
        ''')

    def test_an_items_around_frames_every_case_and_its_bundles(self):
        """`S.around[key]` wraps each of the item's cases, bundled ones too: Mjolnir
        ends every case on "every full hold let go threw" this way."""
        self.run_lua('''
            local S=require('scripts.dev.item_scenarios'); local H=require('scripts.dev.item_test_support')
            Game=function() return {GetFrameCount=function() return 10 end} end
            local trail={}
            S.around.FRAMED=function(p,id,build)
                p.act(function() trail[#trail+1]='in' end)
                build(p,id)
                p.check('closing check',function() trail[#trail+1]='out'; return true,'ok' end)
            end
            for _,name in ipairs({'a','b'}) do
                S.add('FRAMED',name,{},function(p) p.act(function() trail[#trail+1]=name end) end)
            end
            S.add('PLAIN','c',{},function(p) p.act(function() trail[#trail+1]='c' end) end)
            S.sequenceBundle('FRAMED','batch',{}, {'a','b'})
            local bundle=S.rows[#S.rows].build
            bench.register({command='wrapped',build=function(p) bundle(p,1) end,cleanup=H.cleanup})
            bench.start('wrapped',true); drain()
            assert(table.concat(trail,' ')=='in a out in b out',table.concat(trail,' '))
            assert(not output():find('MEASURED',1,true),'the closing check makes it a test')
            trail={}
            local plain
            for _,row in ipairs(S.rows) do if row.key=='PLAIN' then plain=row.build end end
            bench.register({command='plain',build=function(p) plain(p,1) end,cleanup=H.cleanup})
            bench.start('plain',true); drain()
            assert(table.concat(trail,' ')=='c',table.concat(trail,' '))
        ''')

    def test_command_help_and_invalid_parameters_never_start_a_run(self):
        self.load_item_probe()
        self.run_lua("""
            bench.start=function() error('must not start a bench') end
            bench.startSuite=function() error('must not start a suite') end
            for _,params in ipairs({'kronos typo','kronos box_of_friends extra','all extra',
                'status extra','damage extra','does_not_exist','list does_not_exist'}) do
                dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..params)
            end
            for _,params in ipairs({'list','kronos list','list kronos','kronos help'}) do
                dispatch(ModCallbacks.MC_EXECUTE_CMD,'cb','test '..params)
            end
            local log=output()
            assert(not log:find('FAIL',1,true),log)
            assert(log:find('Unknown case: typo',1,true))
            assert(log:find('Unexpected parameter: extra',1,true))
            assert(log:find('cb test kronos box_of_friends',1,true))
            assert(log:find('cb test kronos lifecycle',1,true))
            assert(log:find('cb test kronos detail',1,true))
            assert(not log:find('conch_test_',1,true),log)
        """)

    def test_atropos_choice_oracles_reject_return_and_cross_room_deletion(self):
        self.load_item_probe()
        self.run_lua("""
            local checks={}
            local capture=function(label,fn) checks[label]=fn end
            local plan=setmetatable({check=capture,require=capture},
                {__index=function() return function() end end})
            bench.get('cb test atropos death_certificate').build(plan)
            local dimension,roomIndex,mode=2,81,0
            Game=function() return {GetLevel=function() return {
                GetDimension=function() return dimension end,
                GetCurrentRoomDesc=function() return {ListIndex=roomIndex} end,
            } end} end
            RoomTransition={GetTransitionMode=function() return mode end}
            local stayed=checks['choice stays in the selected room after pickup completion']
            local ctx={stockIndex=81,beforeReward=0,rewardId=1,
                otherStock='1@100.00,100.00;2@200.00,100.00',otherStockCount=2}
            assert(stayed(player,ctx))
            dimension=0; assert(not stayed(player,ctx)); dimension=2
            roomIndex=80; assert(not stayed(player,ctx)); roomIndex=81
            mode=1; assert(not stayed(player,ctx)); mode=0 -- return started but not arrived
            EntityType={ENTITY_PICKUP=5}; PickupVariant={PICKUP_COLLECTIBLE=100}
            local rows={}
            Isaac.FindByType=function() return rows end
            local function pedestal(id,x)
                return {ToPickup=function() return {SubType=id,Position={X=x,Y=100},
                    Exists=function() return true end} end}
            end
            local cleared=checks['choice removes remaining collectible pedestals']
            local revisited=checks['closed room stays empty on revisit']
            local preserved=checks['choice preserves other room stock']
            assert(cleared(player,ctx) and revisited(player,ctx))
            assert(not preserved(player,ctx)) -- a sweep of every DC room must fail
            rows={pedestal(1,100),pedestal(2,200)}
            assert(preserved(player,ctx))
            assert(not cleared(player,ctx) and not revisited(player,ctx))
            rows={pedestal(3,100),pedestal(2,200)}
            assert(not preserved(player,ctx)) -- equal count with replaced stock must fail
            rows={pedestal(2,200),pedestal(1,100)}
            assert(preserved(player,ctx)) -- enumeration order is not room identity
            local received=checks['selected collectible is retained exactly once']
            local count=1; player.GetCollectibleNum=function() return count end
            assert(received(player,ctx))
            count=0; assert(not received(player,ctx))
            count=2; assert(not received(player,ctx))
        """)

    def test_hp_oracle_rejects_a_spawn_without_damage_and_wrong_damage(self):
        self.run_lua("""
            H=require('scripts.dev.item_test_support')
            local p={act=function() end,require=function() end}
            function p.waitUntil(fn) observed=fn end
            function p.check(_,fn) compare=fn end
            H.sampleAttackDamage(p,function() return 12 end,function() end)
            local ctx={damageBefore=100,damageExpected=12,hitCapture={hits={},variant='2:0:0'}}
            ctx.target={HitPoints=100,Remove=function() end}
            ctx.attack={Exists=function() return true end,Remove=function() end}
            assert(observed(nil,ctx)==false,'a spawned attack without HP loss must not pass')
            ctx.hitCapture.hits={{amount=5}}
            ctx.target.HitPoints=95
            assert(observed(nil,ctx)==false,'wait for HP commit after the isolated hit')
            assert(observed(nil,ctx)==true)
            assert(compare(nil,ctx)==false,'wrong actual HP loss must fail')
            ctx.target={HitPoints=88,Remove=function() end}
            ctx.attack={Exists=function() return true end,Remove=function() end}
            ctx.hitCapture.hits={{amount=12}}
            assert(observed(nil,ctx)==true)
            assert(compare(nil,ctx)==true)
        """)

    def test_award_pickup_evidence_excludes_later_vanilla_reward(self):
        self.run_lua("""
            Game=function() return {GetFrameCount=function() return 7 end} end
            EntityCollisionClass={ENTCOLL_NONE=0}
            -- Production callback registration precedes loading the observer.
            ConchBlessing:AddCallback(ModCallbacks.MC_PRE_SPAWN_CLEAN_AWARD,function()
                dispatch(ModCallbacks.MC_POST_PICKUP_INIT,{Variant=10,SubType=3})
            end)
            H=require('scripts.dev.item_test_support')
            bench.isRunning=function() return true end
            local capture=H.capturePickups(nil,true)
            dispatch(ModCallbacks.MC_PRE_SPAWN_CLEAN_AWARD)
            dispatch(ModCallbacks.MC_POST_PICKUP_INIT,{Variant=20,SubType=1})
            assert(capture.count==2)
            assert(#H.awardPickups()==1)
            assert(H.awardPickups()[1].variant==10 and H.awardPickups()[1].subtype==3)
            H.cleanup({})
            assert(#H.awardPickups()==0)
        """)

    def test_kronos_grant_oracles_match_the_authoritative_description(self):
        self.run_lua("""
            local descriptions=require('scripts.locale.en').items.KRONOS.synergies
            local cases=require('scripts.dev.kronos_synergy_cases')
            for name,description in pairs(descriptions) do
                local spec=assert(cases[name],'missing independent Kronos case '..name)
                local text=type(description)=='table' and table.concat(description,' ') or description
                local grant=text:match('Gains {c:([%w_]+)}') or text:match('Gains a {c:([%w_]+)}')
                assert(grant==spec.grant,'grant contract drift: '..name)
                if grant then
                    assert(spec.cap==(text:find('first time only',1,true) and 1 or 0),'grant cap drift: '..name)
                end
                local percent=text:match('(%d+)%% chance to ignore damage')
                assert(spec.block==(percent and tonumber(percent)/100 or nil),'barrier contract drift: '..name)
                assert(not not spec.excluded==not not text:find('Cannot be absorbed',1,true),'exclusion contract drift: '..name)
            end
            for name in pairs(cases) do assert(descriptions[name],'orphaned Kronos case '..name) end
        """)

    def test_money_tear_oracle_rejects_stale_contribution(self):
        self.run_lua("""
            H=require('scripts.dev.item_test_support')
            C=require('scripts.dev.item_test_stats')
            contribution=0
            ConchBlessing.getUnifiedMultiplierState=function() return {itemAdditions={[7]={Tears={cumulative=contribution}}}} end
            player.GetNumCoins=function() return 10 end
            player.MaxFireDelay=9
            function evaluate(n)
                local checks={}
                C.MONEY_TEAR.stage({check=function(label,fn) checks[#checks+1]=fn end},7,n)
                local ok=checks[1](player,{base={Tears=3}})
                return ok
            end
            contribution=1.32; assert(evaluate(2))
            assert(not evaluate(1)) -- stale double stack
            contribution=0.66; assert(evaluate(1)); assert(not evaluate(0)) -- orphan final copy
            contribution=0; assert(evaluate(0))
        """)

    def test_dynamic_stats_oracle_rejects_stale_output_in_each_stat(self):
        self.run_lua("""
            D=require('scripts.dev.item_test_dynamic')
            local checks={}
            local plan=setmetatable({check=function(label,fn)
                if label=='owned effect follows new stats without reacquisition' then checks[#checks+1]=fn end
            end}, {__index=function() return function() end end})
            D.build(plan,'F_MINUS',7,1,{})
            assert(#checks==2)
            local base={Damage=3.5,Tears=3,Range=6.5,Luck=0,Speed=1,ShotSpeed=1}
            local boosted={Damage=11.5,Tears=5,Range=8,Luck=20,Speed=1.2,ShotSpeed=1.5}
            local owned={Damage=3.5,Tears=3,Range=6.5,Luck=5,Speed=1,ShotSpeed=1}
            local ctx={dynamicRaw={base=base,boosted=boosted},dynamicOwnedBase=owned}
            local function set(stat,value)
                if stat=='Tears' then player.MaxFireDelay=30/value-1
                elseif stat=='Range' then player.TearRange=value*40
                elseif stat=='Speed' then player.MoveSpeed=value
                else player[stat]=value end
            end
            for index, profile in ipairs({boosted,base}) do
                for stat,value in pairs(profile) do set(stat,value+(stat=='Luck' and 5 or 0)) end
                assert(checks[index](player,ctx))
                for stat,value in pairs(profile) do
                    local correct=value+(stat=='Luck' and 5 or 0)
                    set(stat,correct+0.3)
                    assert(not checks[index](player,ctx),'stale '..stat..' accepted')
                    set(stat,correct)
                end
            end
        """)

    def test_breath_oracles_detect_stale_attack_count_and_projectile_stats(self):
        self.run_lua("""
            C=require('scripts.dev.item_test_combat')
            local checks={}
            local plan=setmetatable({check=function(label,fn) checks[label]=fn end},
                {__index=function() return function() end end})
            C.FIRE_BREATH.stage(plan,7,1)
            player.Damage=10; player.MaxFireDelay=9; player.TearRange=240; player.ShotSpeed=1.4; player.Luck=5
            local ctx={requiredTriggers=10,shots={triggers=10,count=3,damages={3},
                samples={{range=240,speed=14,chance=0.25}}}}
            local count=checks['burst projectile count follows current tears']
            local interval=checks['burst occurs at the required real attack count']
            local damage=checks['projectile damage scales with remaining copies']
            local motion=checks['emitted flame status chance follows live luck']
            assert(count(player,ctx) and interval(player,ctx) and damage(player,ctx) and motion(player,ctx))
            ctx.shots.count=2; assert(not count(player,ctx)); ctx.shots.count=3
            ctx.shots.triggers=15; assert(not interval(player,ctx)); ctx.shots.triggers=10
            ctx.shots.damages={1.05}; assert(not damage(player,ctx))
            -- Default vanilla flame mode carries no custom motion state.
            ctx.shots.samples[1].range=nil; ctx.shots.samples[1].speed=nil
            assert(motion(player,ctx),'default projectile incorrectly requires custom motion fields')
            for _, change in ipairs({{'chance',0}}) do
                local sample=ctx.shots.samples[1]; local saved=sample[change[1]]
                sample[change[1]]=change[2]; assert(not motion(player,ctx)); sample[change[1]]=saved
            end
        """)

    def test_soflam_oracle_checks_actual_hp_loss_not_only_spawn(self):
        self.run_lua("""
            package.loaded['scripts.lib.damage_provenance']={hasAppliedDamageCallback=function() return true end}
            C=require('scripts.dev.item_test_combat')
            local check
            local plan=setmetatable({check=function(label,fn)
                if label=='actual missile HP loss is three times current damage' then check=fn end
            end}, {__index=function() return function() end end})
            C.SOFLAM.stage(plan,7,1)
            assert(check)
            local ctx={hpBeforeStrike=100000,procDamage=9,target={HitPoints=99973}}
            assert(check(player,ctx))
            ctx.target.HitPoints=100000; assert(not check(player,ctx)) -- a spawned but harmless missile
            ctx.target.HitPoints=99989.5; assert(not check(player,ctx)) -- stale 3.5 damage
        """)

    def test_soflam_lock_warning_oracle_uses_engine_playback(self):
        self.run_lua("""
            package.loaded['scripts.lib.damage_provenance']={hasAppliedDamageCallback=function() return true end}
            C=require('scripts.dev.item_test_combat')
            SoundEffect=SoundEffect or {}; SoundEffect.SOUND_DR_REMOTE_WARNING=855
            local playing=false
            SFXManager=function() return {IsPlaying=function(_,id) assert(id==855); return playing end} end
            local checks,waits={},{}
            local plan=setmetatable({check=function(label,fn) checks[label]=fn end,
                waitUntil=function(fn,_,label) waits[label]=fn end},
                {__index=function() return function() end end})
            C.SOFLAM.stage(plan,7,1)
            local reticle=checks['lock-on warning plays as the reticle appears; silent when removed']
            local landing=checks['lock-on warning does not replay when the missile lands']
            local listen=waits['listen after the missile lands']
            assert(reticle and landing and listen)
            local function fresh() return {warningStarts=0,warningPlaying=false} end
            local ctx=fresh(); playing=true; assert(reticle(player,ctx))
            playing=false; local done
            for _=1,10 do done=listen(player,ctx) end
            assert(done and landing(player,ctx), 'one warning, then silence at landing')
            ctx=fresh(); playing=true; reticle(player,ctx)
            playing=false; listen(player,ctx); playing=true; listen(player,ctx)
            assert(not landing(player,ctx), 'a replay at landing is caught')
            ctx=fresh(); playing=false; assert(not reticle(player,ctx), 'a silent reticle is caught')
            checks={}; C.SOFLAM.stage(plan,7,0)
            local removed=checks['lock-on warning plays as the reticle appears; silent when removed']
            assert(checks['lock-on warning does not replay when the missile lands']==nil)
            ctx=fresh(); assert(removed(player,ctx))
            ctx=fresh(); playing=true; assert(not removed(player,ctx), 'a warning without the item is caught')
        """)

    def test_held_keys_survive_reloads_without_stacking_and_unload_restores(self):
        # User: "지금 수동으로 묠니르 수거가안되는데 버근가" after a reload mid-bench:
        # the old wrapper still held a fire key until the game restarted.
        self.run_lua("""
            local raw = function(action) return action == 99 end
            Input = { IsActionPressed = raw }
            local held = true
            package.loaded['scripts.dev.held_keys'] = nil
            local Keys = require('scripts.dev.held_keys')
            assert(Keys.install(function(action) return held and action == 3 end))
            assert(Input.IsActionPressed(3, 0) and Input.IsActionPressed(99, 0))
            -- a reload: a new module wraps the game's own function, not the old wrapper
            package.loaded['scripts.dev.held_keys'] = nil
            local Again = require('scripts.dev.held_keys')
            assert(Again.install(function() return false end))
            assert(not Input.IsActionPressed(3, 0), 'the old bench key still reads as held')
            assert(Input.IsActionPressed(99, 0))
            assert(Again.uninstall() and Input.IsActionPressed == raw)
            ConchBlessingDevRawIsActionPressed = nil
            Input = nil
        """)

    def test_lua_syntax(self):
        check = self.lua.eval('function(s,n) local f,e=load(s,n); return f~=nil,e end')
        for path in (ROOT / 'scripts/dev').glob('*.lua'):
            good, error = check(path.read_text(encoding='utf-8-sig'), str(path))
            self.assertTrue(good, error)

    def test_eternal_flame_oracle_preserves_earned_reward(self):
        self.run_lua("""
            H=require('scripts.dev.item_test_support')
            C=require('scripts.dev.item_test_stats')
            assert(C.ETERNAL_FLAME.permanent)
            for _, n in ipairs({1,2,1,0,1,0}) do
                local checks={}
                C.ETERNAL_FLAME.stage(setmetatable({
                    check=function(label,fn)
                        if label:find('earned curse',1,true) then checks[#checks+1]=fn end
                    end,
                },{__index=function() return function() end end}),7,n)
                local ctx={base={Damage=3.5,Tears=3},flameDamage=3,flameTears=1}
                player.Damage=6.5; player.MaxFireDelay=6.5 -- 4 SPS
                for _, check in ipairs(checks) do assert(check(player,ctx)) end
                player.Damage=3.5 -- stale held-only implementation after loss
                assert(not checks[1](player,ctx))
                player.Damage=9.5 -- inventory alone re-awarded the old curse
                assert(not checks[1](player,ctx))
                player.MaxFireDelay=9 -- permanent tear reward lost
                assert(not checks[2](player,ctx))
            end
        """)

    def test_eternal_flame_fixture_removes_generated_floor_curse_before_acquisition(self):
        self.run_lua("""
            local curse=5; local ctx={}; local checked=false
            Game=function() return {GetLevel=function() return {
                GetCurses=function() return curse end,
                RemoveCurses=function(_,mask) curse=curse & (~mask) end} end} end
            player.GetEternalHearts=function() return 0 end
            local C=require('scripts.dev.item_test_stats')
            C.ETERNAL_FLAME.prepare({act=function(fn) fn(player,ctx) end,
                require=function(_,fn) assert(fn());checked=true end})
            assert(curse==0 and checked and ctx.flameDamage==0 and ctx.flameTears==0)
        """)

    def test_dragon_oracle_checks_familiars_lightning_and_contact(self):
        self.run_lua("""
            C=require('scripts.dev.item_test_combat')
            ConchBlessing.ItemData.AZURE_DRAGON={entity={variant=778}}
            DamageFlag={DAMAGE_IGNORE_ARMOR=1<<30}
            -- Lightning is 55% of damage; one bolt per enemy every 5 * (MaxFireDelay + 1) updates (55 at the base).
            ConchBlessing.azureDragon={data={lightningDamageMultiplier=0.55,parts={}},
                _test={strikeCooldownFor=function(delay) return 5*((delay or 10)+1) end}}
            CollectibleType=CollectibleType or {}; CollectibleType.COLLECTIBLE_BFFS=247
            function player:HasCollectible() return false end
            for _, n in ipairs({0,1,2}) do
                local checks={}
                local plan=setmetatable({check=function(label,fn) checks[label]=fn end},
                    {__index=function() return function() end end})
                C.AZURE_DRAGON.stage(plan,7,n)
                assert(checks['one dragon per copy'], 'missing familiar count check')
                assert(checks['Azure Dragon grants no flight or spectral tears'], 'missing flag check')
                if n==0 then
                    assert(checks['every enemy the snout runs into is struck for 55% of the current damage']==nil)
                else
                    local strike=checks['every enemy the snout runs into is struck for 55% of the current damage']
                    local rhythm=checks['a dragon strikes the same enemy at most once every 5 / tears seconds']
                    local contact=checks['contact deals 5% of current damage every tick']
                    assert(strike and rhythm and contact)
                    player.Damage=10
                    local H=require('scripts.dev.item_test_support')
                    -- hits[i] lists the recorded dragon hits on target i as {amount, frame}.
                    local function targets(losses, hits)
                        local t,hp,log={},{},{}
                        for i,loss in ipairs(losses) do
                            hp[i]=1000; t[i]={HitPoints=1000-loss}
                            log[t[i]]=(hits and hits[i]) or (loss>0 and {{loss,i*100}} or {})
                        end
                        H.dragonHits=function(target,atLeast)
                            local out={}
                            for _,h in ipairs(log[target] or {}) do
                                if not atLeast or h[1]>=atLeast then
                                    out[#out+1]={amount=h[1],frame=h[2],dragon=h[3],flags=h[1]>=2.5 and 1<<30 or 0}
                                end
                            end
                            return out
                        end
                        H.dragonDamage=function(target) local sum=0 for _,h in ipairs(log[target] or {}) do sum=sum+h[1] end return sum end
                        return {targets=t,hp=hp}
                    end
                    assert(strike(player,targets({5.5,5.5,5.5,0,0,0})))
                    assert(strike(player,targets({11.5,5.5,5.5,0,0,0},{{{5.5,10},{5.5,70},{0.5,71}}})), 'body contact and repeat bolts are accounted for')
                    assert(not strike(player,targets({5.5,5.5,0,0,0,0})), 'too few strikes caught')
                    assert(not strike(player,targets({5.5,5.5,3,0,0,0})), 'weak bolt caught')
                    assert(not strike(player,targets({7,5.5,5.5,0,0,0},{{{5.5,10}}})), 'unexplained HP loss caught')
                    assert(rhythm(player,targets({11,0,0,0,0,0},{{{5.5,10},{5.5,70}}})))
                    assert(not rhythm(player,targets({11,0,0,0,0,0},{{{5.5,10},{5.5,40}}})), 'double strike caught')
                    assert(rhythm(player,targets({11,0,0,0,0,0},{{{5.5,10,'a'},{5.5,40,'b'}}})), 'two dragons keep their own rhythm')
                    assert(not rhythm(player,targets({16.5,0,0,0,0,0},{{{5.5,10,'a'},{5.5,40,'b'},{5.5,60,'a'}}})), 'one dragon striking twice caught')
                    local biter={HitPoints=1000-20}
                    local ctx={contactHp=1000,contactExpected=0.5,biter=biter}
                    local function contactHits(n,extra)
                        local list={}
                        for i=1,n do list[#list+1]={0.5,i} end
                        if extra then list[#list+1]={extra,99} end
                        H.dragonHits=function() local out={} for _,h in ipairs(list) do out[#out+1]={amount=h[1],frame=h[2]} end return out end
                        H.dragonDamage=function() local sum=0 for _,h in ipairs(list) do sum=sum+h[1] end return sum end
                    end
                    contactHits(40); assert(contact(player,ctx))
                    contactHits(40,5.5); biter.HitPoints=1000-25.5; assert(contact(player,ctx), 'a bolt on top is fine')
                    contactHits(4); biter.HitPoints=1000-2; assert(not contact(player,ctx), 'missing contact caught')
                    contactHits(200); biter.HitPoints=1000-100; assert(not contact(player,ctx), 'contact counted per part caught')
                end
            end
        """)

    def test_sword_oracle_rejects_single_copy_evolution(self):
        self.run_lua("""
            C=require('scripts.dev.item_test_stats')
            ConchBlessing.ItemData.TYRFING={id=8}
            local check
            local plan=setmetatable({check=function(label,fn)
                if label:find('300th kill converts every sword',1,true) then check=fn end
            end}, {__index=function() return function() end end})
            C.SEALED_DEMON_SWORD.finish(plan,7)
            assert(check, 'missing all-copy evolution assertion')
            local swords,tyrfings=0,3
            player.GetCollectibleNum=function(_,id) return id==7 and swords or tyrfings end
            assert(check(player))
            swords,tyrfings=2,1
            assert(not check(player))
            swords,tyrfings=0,1
            assert(not check(player))
        """)

    def test_tyrfing_kill_stacking_and_fixed_hit_loss(self):
        # Exercise shipped arithmetic and save handling with engine doubles.
        # Actual damage/death callback delivery still needs the in-game bench.
        self.run_lua("""
            local saved={tyrfing={accumulatedDamage=0}}
            local copies,applied=1,nil
            local sm={GetRunSave=function() return saved end,Save=function() end}
            package.loaded['scripts.lib.save_manager']=sm
            package.loaded['scripts.lib.enemy_utils']={isMonsterKind=function(npc) return npc.monster end}
            DamageFlag={DAMAGE_NO_PENALTIES=1<<28}
            ConchBlessing.printDebug=function() end
            ConchBlessing.stats={damage={applyAddition=function(_,value) applied=value end}}
            CacheFlag={CACHE_DAMAGE=1}
            Isaac.GetItemIdByName=function() return 77 end
            Game=function() return {GetNumPlayers=function() return 1 end,GetPlayer=function() return player end} end
            player.HasCollectible=function() return copies>0 end
            player.GetCollectibleNum=function() return copies end
            player.ToPlayer=function() return player end
            player.AddCacheFlags=function() end
            player.EvaluateItems=function() end
            require('scripts.items.collectibles.tyrfing')
            local item=ConchBlessing.tyrfing
            local function equal(actual,expected) assert(math.abs(actual-expected)<1e-9,tostring(actual)..' ~= '..expected) end
            for _, n in ipairs({1,2,3}) do
                copies=n; saved.tyrfing.accumulatedDamage=4
                item.onNPCDeath(nil,{monster=true})
                local earned=4+0.05*n
                equal(saved.tyrfing.accumulatedDamage,earned)
                item.onEntityTakeDamage(nil,player,1,0,nil,0)
                equal(saved.tyrfing.accumulatedDamage,earned*0.5)
                item.onEntityTakeDamage(nil,player,1,DamageFlag.DAMAGE_NO_PENALTIES,nil,0) -- self-inflicted: ignored
                item.onNPCDeath(nil,{monster=false}) -- furniture: ignored
                equal(saved.tyrfing.accumulatedDamage,earned*0.5)
                item.onEntityTakeDamage(nil,player,1,0,nil,0)
                equal(saved.tyrfing.accumulatedDamage,earned*0.25)
            end
            copies=2; saved.tyrfing.accumulatedDamage=0
            item.onNPCDeath(nil,{monster=true})
            copies=1; item.onEvaluateCache(nil,player,CacheFlag.CACHE_DAMAGE)
            equal(applied,0.1) -- partial loss does not rescale past earnings
            item.onNPCDeath(nil,{monster=true}); equal(saved.tyrfing.accumulatedDamage,0.15)
            copies=0; applied=nil
            item.onNPCDeath(nil,{monster=true})
            item.onEntityTakeDamage(nil,player,1,0,nil,0)
            item.onEvaluateCache(nil,player,CacheFlag.CACHE_DAMAGE)
            assert(applied==nil); equal(saved.tyrfing.accumulatedDamage,0.15)
            copies=3; item.onEvaluateCache(nil,player,CacheFlag.CACHE_DAMAGE)
            equal(applied,0.15) -- reacquisition restores the stored total once
            item.onNPCDeath(nil,{monster=true}); equal(saved.tyrfing.accumulatedDamage,0.3)
        """)


if __name__ == '__main__':
    unittest.main()
