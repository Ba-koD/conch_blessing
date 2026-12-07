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
FRAMES = 90 + 20 + 60 + 60 + 90 + 36 + 120 + 30

# Engine doubles the scene draws and sounds with, on top of the item's own.
ENGINE = r'''
ModCallbacks.MC_PRE_UPDATE=1026
ModCallbacks.MC_POST_RENDER=2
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
Isaac.WorldToScreen=function(v) return Vector(v.X,v.Y) end
Isaac.WorldToRenderPosition=function(v) return Vector(v.X,v.Y) end
Isaac.GetFrameCount=function() return frame end
Isaac.GetTime=function() return frame*33 end
local base=Game
function Game()
    local g=base()
    g.IsPaused=function() return true end  -- as inside MC_PRE_UPDATE and after a cancelled update
    g.GetHUD=function() return {IsVisible=function() return true end} end
    g.GetRoom=function() return {GetType=function() return 1 end,
        GetRenderScrollOffset=function() return Vector(0,0) end, GetRenderMode=function() return 1 end,
        GetCenterPos=function() return Vector(240,135) end, GetBottomRightPos=function() return Vector(440,240) end} end
    return g
end
local oldPlayer=player
function player()
    local p=oldPlayer()
    p.Type=1; p.Visible=true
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
    local e={Type=kind,hash=500+#roomEntities,Visible=true,Parent=parent,Velocity=Vector(8,0),sprite={PlaybackSpeed=1}}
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

    def test_the_world_slows_down_while_the_players_go_on_then_all_stands_still(self):
        result = self.run_lua('''
            local p=player(); Scene.start(p)
            local shot,own=thing(9),thing(7,p)
            local moved,kept,cancelled={0,0},0,0
            for i=1,Scene.data.slow do
                if i%2==0 then
                    if Scene.onPreUpdate()==true then cancelled=cancelled+1 end
                    if Scene.onEntityUpdate(nil,shot)==nil then local n=i<=45 and 1 or 2; moved[n]=moved[n]+1
                    else assert(shot.Velocity.X==0 and shot.sprite.PlaybackSpeed==0,"held") end
                    if Scene.onEntityUpdate(nil,own)==nil and own.Velocity.X==8 then kept=kept+1 end
                end
                Scene.onRender()
            end
            local ran=0
            while Scene.phase()~="done" do
                if Scene.onPreUpdate()~=true then ran=ran+1 end
                Scene.onRender()
            end
            return moved[1]>moved[2], moved[1]+moved[2]<30, cancelled, kept, ran, Scene.onPreUpdate()==nil,
                shot.Velocity.X, shot.sprite.PlaybackSpeed
        ''')
        self.assertEqual(result, (True, True, 0, 45, 0, True, 8, 1))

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
                        Scene.onDamage(nil,p)==nil, Scene.onInput(nil,p,InputHook.IS_ACTION_PRESSED,0)==nil, #messages
                ''' % name)
                self.assertEqual(result, (False, 3, -5, True, True, True, 0))

    def test_nobody_is_hurt_and_the_keys_go_just_before_the_stop(self):
        result = self.run_lua('''
            local p,q=player(),player()
            local enemy={Type=10,hash=99,ToPlayer=function() return nil end}
            local before=Scene.onDamage(nil,p)==nil
            Scene.start(p)
            local free=Scene.onInput(nil,p,InputHook.IS_ACTION_PRESSED,0)==nil
            local hurt,hurt2,foe=Scene.onDamage(nil,p),Scene.onDamage(nil,q),Scene.onDamage(nil,enemy)==nil
            for _=1,Scene.data.slow*0.8 do Scene.onRender() end
            return before, free, hurt, hurt2, foe, (Scene.phase()),
                Scene.onInput(nil,p,InputHook.IS_ACTION_PRESSED,0), Scene.onInput(nil,q,InputHook.IS_ACTION_TRIGGERED,4),
                Scene.onInput(nil,p,InputHook.GET_ACTION_VALUE,1), Scene.onInput(nil,nil,InputHook.IS_ACTION_PRESSED,0)==nil
        ''')
        self.assertEqual(result, (True, True, False, False, True, 'slow', False, False, 0, True))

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

    def test_leaving_the_room_while_it_slows_down_plays_it_again(self):
        result = self.run_lua('''
            local p=player(); p.inv[JOB]=1; gamePlayers={p}
            M.onHit(nil,p,1,0); p.roll=0; tick(p,8); p.roll=0.9
            play(p,20); Scene.onNewRoom()
            local stopped=not Scene.running() and #p.used==0 and runSaves[p.hash].jobsBlessing.falling==true
            tick(p,8)
            return stopped, Scene.running(p), (Scene.phase())
        ''')
        self.assertEqual(result, (True, True, 'slow'))


if __name__ == '__main__':
    unittest.main()
