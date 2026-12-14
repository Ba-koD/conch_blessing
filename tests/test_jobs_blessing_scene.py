"""욥의 축복's scene before the R Key (user design 2026-12-08), through its shipped
Lua: the game slows down and stops, all but Isaac goes dark, light and a halo
come down, both rise, then the R Key. These check the clock, the updates it
cancels and that everything borrowed is given back; how it looks is judged in
game (`cb test jobs_blessing sword`).
"""
from pathlib import Path
import sys
import unittest

from lupa.lua53 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tests'))
from test_jobs_blessing import SETUP, source  # noqa: E402

PHASES = 'slow hush dark light halo rest rise fade'
FRAMES = 300 + 20 + 60 + 60 + 90 + 36 + 120 + 30

# Engine doubles the scene draws and sounds with, on top of the item's own.
ENGINE = r'''
ModCallbacks.MC_PRE_UPDATE=1026
ModCallbacks.MC_POST_RENDER=2
ModCallbacks.MC_POST_UPDATE=1
ModCallbacks.MC_PRE_PLAYER_RENDER=1082
RenderMode={RENDER_WATER_REFLECT=5}
ButtonAction={ACTION_PAUSE=12}
Input={IsActionTriggered=function(action) return pauseKey==true and action==12 end}
PauseMenuStates={CLOSED=0,OPEN=1}
PauseMenu={GetState=function() return menu and 1 or 0 end}
ModCallbacks.MC_POST_HUD_RENDER=1024
ModCallbacks.MC_INPUT_ACTION=13
ModCallbacks.MC_ENTITY_TAKE_DMG=11
ModCallbacks.MC_POST_NEW_ROOM=19
ModCallbacks.MC_POST_GAME_STARTED=15
ModCallbacks.MC_PRE_GAME_EXIT=17
ModCallbacks.MC_PRE_MOD_UNLOAD=73
CallbackPriority.EARLY=-100
InputHook={IS_ACTION_PRESSED=0,IS_ACTION_TRIGGERED=1,GET_ACTION_VALUE=2}
EntityType.ENTITY_PLAYER=1
EntityType.ENTITY_LASER=7; EntityType.ENTITY_KNIFE=8; EntityType.ENTITY_EFFECT=1000
roomEntities={}
Isaac.GetRoomEntities=function() return roomEntities end
SoundEffect=setmetatable({},{__index=function() return 1 end})
local vec={}
vec.__index=vec
vec.__add=function(a,b) return Vector(a.X+b.X,a.Y+b.Y) end
vec.__sub=function(a,b) return Vector(a.X-b.X,a.Y-b.Y) end
vec.__mul=function(a,b)
    if type(a)=="number" then a,b=b,a end
    if type(b)=="table" then return Vector(a.X*b.X,a.Y*b.Y) end
    return Vector(a.X*b,a.Y*b)
end
Vector=setmetatable({},{__call=function(_,x,y) return setmetatable({X=x,Y=y},vec) end})
Vector.Zero=Vector(0,0); Vector.One=Vector(1,1)
function Color(...) return {...} end
function KColor(...) return {...} end
drawFails=false
draws=0
local function sprite()
    local s=setmetatable({},{__index=function() return function() end end})
    s.Load=function() end
    s.IsLoaded=function() return true end
    s.Render=function() draws=draws+1; if drawFails then error("draw failed") end end
    return s
end
Sprite=setmetatable({},{__call=sprite})
music={}
local function recorder(log)
    return setmetatable({},{__index=function(_,name) return function(_,...) log[#log+1]=name; return false end end})
end
function MusicManager() return recorder(music) end
sounds={}
function SFXManager() return recorder(sounds) end
Isaac.GetScreenWidth=function() return 480 end
Isaac.GetScreenHeight=function() return 270 end
-- The screen's middle shows camAt (the engine's camera); a snap moves that
-- frame only, as in the game.
camAt=Vector(240,135)
snaps={}
Isaac.WorldToScreen=function(v) return Vector(v.X-camAt.X+240,v.Y-camAt.Y+135) end
Isaac.WorldToRenderPosition=function(v) return Vector(v.X,v.Y) end
Isaac.GetFrameCount=function() return frame end
Isaac.GetTime=function() return frame*33 end
local base=Game
function Game()
    local g=base()
    g.IsPaused=function() return transition or cancelled==true end  -- also true after a cancelled update
    g.GetHUD=function() return {IsVisible=function() return true end} end
    g.GetRoom=function() return {GetType=function() return 1 end,
        GetRenderScrollOffset=function() return Vector(0,0) end, GetRenderMode=function() return 1 end,
        GetCenterPos=function() return Vector(240,135) end, GetBottomRightPos=function() return Vector(440,240) end,
        GetCamera=function() return {SnapToPosition=function(_,v) snaps[#snaps+1]={v.X,v.Y} end} end} end
    return g
end
local oldPlayer=player
function player()
    local p=oldPlayer()
    p.Type=1; p.Visible=true; p.Velocity=Vector(0,0); p.FireDelay=0; p.sprite={PlaybackSpeed=1}
    function p:GetSprite() return self.sprite end
    p.Position=Vector(240,180); p.PositionOffset=Vector(0,0); p.SpriteOffset=Vector(3,-5); p.SpriteScale=Vector(1,1)
    -- The engine's draw: its own callback may hold it back.
    p.drawn={}
    function p:Render(offset)
        if Scene.onPlayerRender(nil,self,offset)~=false then self.drawn[#self.drawn+1]=offset.Y end
    end
    return p
end
messages={}
ConchBlessing.printError=function(m) messages[#messages+1]=tostring(m) end
function ConchBlessing:AddCallback(id,fn) registered[#registered+1]={id=id} end
'''

LOAD = r'''
Scene=ConchBlessing.jobsblessing.scene
function thing(kind,parent)
    local e={Type=kind,hash=500+#roomEntities,Visible=true,Parent=parent,Velocity=Vector(8,0),Position=Vector(100,100),sprite={PlaybackSpeed=1}}
    function e:GetSprite() return self.sprite end
    function e:ToPlayer() return nil end
    roomEntities[#roomEntities+1]=e
    return e
end
-- One second of the real game is 60 render frames and 30 updates.
function play(p,frames)
    local ran,cancelled=0,0
    for i=1,frames do
        if i%2==0 then
            if Scene.onPreUpdate()==true then cancelled=cancelled+1 else ran=ran+1; tick(p) end
        end
        Scene.onRender(); Scene.onDraw()
    end
    return ran,cancelled
end
function toPhase(p,name)
    for _=1,2000 do
        if Scene.phase()==name then return true end
        Scene.onRender()
    end
    return false
end
'''


class SceneTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.globals().loadsource = source
        head, tail = SETUP.split('M=ConchBlessingRequire(', 1)
        self.lua.execute(head + ENGINE + 'M=ConchBlessingRequire(' + tail + LOAD)

    def run_lua(self, code):
        return self.lua.execute(code)

    def test_the_phases_run_in_order_for_their_frames(self):
        result = self.run_lua('''
            local p=player()
            local none=Scene.phase()==nil and Scene.running()==false
            local started,again=Scene.start(p),Scene.start(p)
            local order,count,last={},0,nil
            for _=1,2000 do
                local name,progress=Scene.phase()
                assert(type(progress)=="number" or name=="done","progress")
                if progress then assert(progress>=0 and progress<=1,"progress "..progress) end
                if name~=last then order[#order+1]=name; last=name end
                if name=="done" then break end
                Scene.onRender(); count=count+1
            end
            return none, started, again, table.concat(order," "), count, table.concat(Scene.PHASES," "),
                Scene.done(p), Scene.running(p)
        ''')
        self.assertEqual(result, (True, True, False, PHASES + ' done', FRAMES, PHASES, True, True))

    def test_time_slows_down_to_a_stop_and_everything_glides(self):
        result = self.run_lua('''
            local p=player(); local shot=thing(9); roomEntities[#roomEntities+1]=p
            Scene.start(p); Scene.onPostUpdate()  -- the update it starts in ends
            local steps,ran,own,last={},{0,0},true,nil
            for i=1,Scene.data.slow do
                if i%2==1 and i>1 and Scene.onPreUpdate()~=true then
                    own=own and shot.Velocity.X==8
                    shot.Position=shot.Position+shot.Velocity; Scene.onPostUpdate()  -- one engine update
                    local half=i<=Scene.data.slow/2 and 1 or 2; ran[half]=ran[half]+1
                end
                Scene.onRender()
                if last then steps[#steps+1]=shot.Position.X-last end
                last=shot.Position.X
            end
            local back,longest=0,0
            for i=1,#steps do back=math.min(back,steps[i]); longest=math.max(longest,steps[i]) end
            local frozen,stood=0,shot.Position.X
            while Scene.phase()~="done" do
                if Scene.onPreUpdate()~=true then frozen=frozen+1 end
                Scene.onRender()
            end
            local still=shot.Position.X==stood
            Scene.onPreUpdate()
            return own, back, longest<4.1, steps[#steps]<0.1, ran[1]>2*ran[2], ran[1]+ran[2]>Scene.data.slow*0.19 and ran[1]+ran[2]<Scene.data.slow*0.31, frozen,
                still, shot.Velocity.X, (shot.Position.X-100)%8
        ''')
        self.assertEqual(result, (True, 0, True, True, True, True, 0, True, 8, 0))

    def test_an_update_left_out_shows_the_glide_again(self):
        # The engine puts back, before it offers an update, the place a frame
        # without one gave an entity; the scene shows its glide again.
        result = self.run_lua('''
            local p=player(); local shot=thing(9)
            Scene.start(p); Scene.onPostUpdate()
            local checked,kept=0,true
            for i=1,Scene.data.slow do
                if i%2==0 then
                    local shown=shot.Position
                    shot.Position=Vector(shown.X-50,shown.Y)          -- the engine's put-back
                    if Scene.onPreUpdate()==true then
                        checked=checked+1
                        kept=kept and shot.Position.X==shown.X
                    else
                        shot.Position=shot.Position+shot.Velocity; Scene.onPostUpdate()
                    end
                end
                Scene.onRender()
            end
            return checked>10, kept
        ''')
        self.assertEqual(result, (True, True))

    def test_a_falling_tears_height_glides_and_is_given_back_for_each_update(self):
        # The engine sets a tear's PositionOffset from its Height in updates
        # only; while time slows it glides between them like its place.
        result = self.run_lua('''
            local p=player(); local tear=thing(2); tear.PositionOffset=Vector(0,-20)
            Scene.start(p); Scene.onPostUpdate()
            local last,steps,given,falls=nil,{},true,0
            for i=1,Scene.data.slow do
                if i%2==1 and i>1 and Scene.onPreUpdate()~=true then
                    given=given and tear.PositionOffset.Y==-20+falls     -- its own height back for the update
                    falls=falls+1
                    tear.PositionOffset=Vector(0,tear.PositionOffset.Y+1)   -- one engine update: it falls
                    tear.Position=tear.Position+tear.Velocity; Scene.onPostUpdate()
                end
                Scene.onRender()
                local y=tear.PositionOffset.Y
                if last then steps[#steps+1]=y-last end
                last=y
            end
            local still,biggest=0,0
            for i=3,#steps-10 do -- from its first fall on, when its step is known
                if steps[i]==0 then still=still+1 end
                biggest=math.max(biggest,steps[i])
            end
            return still, biggest<=0.55, given
        ''')
        self.assertEqual(result, (0, True, True))

    def test_the_camera_follows_smoothly_whatever_the_engine_does(self):
        result = self.run_lua('''
            local p=player(); gamePlayers={p}; roomEntities[#roomEntities+1]=p
            Scene.start(p); Scene.onPostUpdate()
            local engine={}
            for i=1,Scene.data.slow do
                -- the engine's camera: ahead after an update, back after a frame without one
                camAt=Vector(camAt.X+(i%2==0 and 3 or -1), camAt.Y)
                engine[#engine+1]=camAt.X
                if i%2==0 and Scene.onPreUpdate()~=true then
                    p.Position=p.Position+Vector(4,0); Scene.onPostUpdate()
                end
                Scene.onPreRender(); Scene.onRender()
            end
            local first=snaps[1] and snaps[1][1]
            local worst=0
            for i=3,#snaps do
                worst=math.max(worst, math.abs((snaps[i][1]-snaps[i-1][1])-(snaps[i-1][1]-snaps[i-2][1])))
            end
            -- it starts where the engine had it on its third frame
            return #snaps==Scene.data.slow-2, first==engine[3], worst<0.5, snaps[#snaps][1]>first
        ''')
        self.assertEqual(result, (True, True, True, True))

    def test_the_camera_is_let_go_with_the_key_and_starts_over_in_a_new_room(self):
        result = self.run_lua('''
            local p=player(); gamePlayers={p}
            Scene.start(p); Scene.onPostUpdate()
            for _=1,5 do Scene.onPreRender(); Scene.onRender() end
            local held=#snaps
            Scene.onNewRoom()                                   -- walked out while it slows down
            Scene.onPreRender(); Scene.onPreRender()
            local watched=#snaps==held
            Scene.onPreRender()
            local again=#snaps==held+1
            Scene.close()                                       -- the key: the engine has it back
            Scene.onPreRender()
            return held, watched, again, #snaps==held+1
        ''')
        self.assertEqual(result, (3, True, True, True))

    def test_a_held_up_item_and_a_room_transition_are_waited_for_at_full_speed(self):
        result = self.run_lua('''
            local p=player(); Scene.start(p)
            local function run(n)
                local cancelled=0
                for i=1,n do
                    if i%2==0 and Scene.onPreUpdate()==true then cancelled=cancelled+1 end
                    Scene.onRender()
                end
                return cancelled
            end
            run(60); transition=true; run(20)
            local _,before=Scene.phase(); local moving=run(200); local _,after=Scene.phase(); transition=nil
            p.queueEmpty=false; run(600); local full=run(100)
            local holding=Scene.phase(); p.queueEmpty=true; run(4)
            return moving, before==after, full, holding, (Scene.phase())
        ''')
        self.assertEqual(result, (0, True, 0, 'slow', 'hush'))

    def test_the_pause_key_opens_the_menu_which_holds_the_scene(self):
        result = self.run_lua('''
            local p=player(); Scene.start(p); assert(toPhase(p,"dark"))
            local _,before=Scene.phase()
            local frozen=Scene.onPreUpdate()
            pauseKey=true; local key=Scene.onPreUpdate()==nil; pauseKey=false
            menu=true
            local cancelled=0
            for _=1,200 do if Scene.onPreUpdate()==true then cancelled=cancelled+1 end; Scene.onRender() end
            local name,after=Scene.phase()
            menu=false
            return frozen, key, cancelled, name, before==after, Scene.onPreUpdate()
        ''')
        self.assertEqual(result, (True, True, 0, 'dark', True, True))

    def test_a_render_clock_that_stops_never_leaves_the_game_frozen(self):
        result = self.run_lua('''
            local p=player(); Scene.start(p); assert(toPhase(p,"dark"))
            local n=0
            while Scene.onPreUpdate()==true do n=n+1; assert(n<5000,"frozen") end
            return Scene.stallLimit, n<=901 and n>=899, Scene.phase()=="done", Scene.done(p)
        ''')
        self.assertEqual(result, (900, True, True, True))

    def test_isaac_is_drawn_once_a_frame_and_rises_unmoved(self):
        result = self.run_lua('''
            local p=player(); Scene.start(p); assert(toPhase(p,"rise"))
            local once,falls,last=true,0,1
            while Scene.phase()=="rise" do
                local n=#p.drawn
                p:Render(Vector(0,0)); Scene.onDraw()  -- the engine's draw, then the scene's
                once=once and #p.drawn==n+1
                if p.drawn[#p.drawn]>last then falls=falls+1 end
                last=p.drawn[#p.drawn]; Scene.onRender()
            end
            local n=#p.drawn; p:Render(Vector(0,0)); Scene.onDraw()
            local gone=#p.drawn==n
            Scene.stop(); p:Render(Vector(0,0))
            return once, falls, last<-150, gone, #p.drawn==n+1, p.SpriteOffset.X, p.SpriteOffset.Y, p.Position.Y
        ''')
        self.assertEqual(result, (True, 0, True, True, True, 3, -5, 180))

    def test_what_is_fixed_to_the_holder_is_hidden_and_shown_again(self):
        result = self.run_lua('''
            local p=player(); local knife,other=thing(8,p),thing(8)
            Scene.start(p); assert(toPhase(p,"light"))
            local hidden,left=knife.Visible,other.Visible
            Scene.stop()
            return hidden, left, knife.Visible
        ''')
        self.assertEqual(result, (False, True, True))

    def test_every_way_out_stops_the_scene(self):
        for name in ('onNewRoom', 'onGameStarted', 'onGameExit', 'unload', 'stop'):
            with self.subTest(name):
                self.setUp()
                result = self.run_lua('''
                    local p=player(); Scene.start(p); assert(toPhase(p,"rise"))
                    for _=1,60 do Scene.onRender() end
                    Scene.%s(nil,ConchBlessing)
                    return Scene.running(), p.SpriteOffset.X, p.SpriteOffset.Y, Scene.onPreUpdate()==nil,
                        Scene.onDamage(nil,p)==nil, #messages
                ''' % name)
                self.assertEqual(result, (False, 3, -5, True, True, 0))

    def test_nobody_is_hurt_and_no_key_is_withheld(self):
        result = self.run_lua('''
            local p,q=player(),player()
            local enemy={Type=10,hash=99,ToPlayer=function() return nil end}
            local before=Scene.onDamage(nil,p)==nil
            Scene.start(p)
            local input=0
            for _,r in ipairs(registered) do if r.id==ModCallbacks.MC_INPUT_ACTION then input=input+1 end end
            return before, Scene.onDamage(nil,p), Scene.onDamage(nil,q), Scene.onDamage(nil,enemy)==nil, input
        ''')
        self.assertEqual(result, (True, False, False, True, 0))

    def test_the_forced_trigger_drops_the_sword_for_a_holder_only(self):
        result = self.run_lua('''
            local p,q=player(),player(); gamePlayers={q,p}; p.roll=0.9
            local nobody=M.trigger(); p.inv[JOB]=1
            local done=M.trigger(); tick(p,4)
            return nobody, done, Scene.running(p)
        ''')
        self.assertEqual(result, (False, True, True))

    def test_a_drawing_error_ends_the_scene_at_once_and_is_reported_once(self):
        result = self.run_lua('''
            local p=player(); Scene.start(p); assert(toPhase(p,"light")); drawFails=true
            for _=1,30 do Scene.onRender(); Scene.onDraw() end
            local name=Scene.phase()
            local free=Scene.onPreUpdate()==nil
            Scene.stop()
            return name, free, #messages, Scene.start(p), p.SpriteOffset.Y
        ''')
        self.assertEqual(result, ('done', True, 1, False, -5))

    def test_the_music_is_given_back(self):
        result = self.run_lua('''
            local p=player(); Scene.start(p); assert(toPhase(p,"done"))
            local silent=table.concat(music," ")
            Scene.stop()
            return silent, table.concat(music," ")
        ''')
        self.assertEqual(result, ('PitchSlide Pause', 'PitchSlide Pause Resume ResetPitch'))

    def test_losing_the_item_ends_the_scene(self):
        result = self.run_lua('''
            local p=player(); p.inv[JOB]=1; gamePlayers={p}
            M.onHit(nil,p,1,0); p.roll=0; tick(p,8); local playing=Scene.running(p)
            p.inv[JOB]=0; play(p,20)
            return playing, Scene.running(), #p.used, p.SpriteOffset.Y
        ''')
        self.assertEqual(result, (True, False, 0, -5))

    def test_another_mods_unload_leaves_it_running(self):
        result = self.run_lua('''
            local p=player(); Scene.start(p); Scene.unload(nil,{})
            return Scene.running()
        ''')
        self.assertTrue(result)

    def test_the_sword_plays_the_scene_and_then_uses_the_r_key_once(self):
        result = self.run_lua('''
            local p=player(); p.inv[JOB]=2; p.inv[1]=1; gamePlayers={p}
            M.onHit(nil,p,1,0); p.roll=0
            tick(p,8)
            local save=runSaves[p.hash].jobsBlessing
            local playing=Scene.running(p) and #p.used==0 and save.falling==true
            while assert(Scene.phase())~="done" do play(p,2); assert(#p.used==0,"too early") end
            p.queueEmpty=false; tick(p,12); local holding=#p.used
            p.queueEmpty=true; tick(p,12)
            local use=p.used[1]
            Scene.onNewRoom(); tick(p,80)
            return playing, holding, #p.used, use[1], use[2], use[3], use[4], p.inv[1], save.struck==nil, save.falling==nil,
                Scene.running(), p.SpriteOffset.Y, #messages
        ''')
        self.assertEqual(result, (True, 0, 1, 636, 1, -1, 0, 1, True, True, False, -5, 0))

    def test_leaving_the_room_while_it_slows_down_does_not_stop_it(self):
        result = self.run_lua('''
            local p=player(); p.inv[JOB]=1; gamePlayers={p}
            M.onHit(nil,p,1,0); p.roll=0; tick(p,8); p.roll=0.9
            play(p,20); local _,before=Scene.phase(); Scene.onNewRoom()
            local name,after=Scene.phase()
            assert(toPhase(p,"dark")); Scene.onNewRoom()
            return name, before==after, Scene.running(), runSaves[p.hash].jobsBlessing.falling
        ''')
        self.assertEqual(result, ('slow', True, False, True))


if __name__ == '__main__':
    unittest.main()
