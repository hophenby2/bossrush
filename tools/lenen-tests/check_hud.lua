-- Exercise the real layout and input mapping without a window or a game package.
AffixStatus={}
Color=function(...) return {...} end
screen={width=540,height=960}
setting={resx=720,resy=1280,androidPortrait=true}
local w={}
lstg={world=w,var={sequence_key='le01_0_1'}}
stage={current_stage={group={sequence_native='lenen'},level=54}}
local port={lenen=true,hudInstalled=true}
GameContent={ports={[54]=port}}
local p=dofile('THlib/UI/portrait.lua')
AndroidPortrait=p
local h=dofile('mod/GAME/ports/lenen/hud.lua')
ui={OriginalHUD={lenen=h}}

p.layoutWorld()
local _,pause=p.pauseButton()
local sx,slow=p.slowButton()
local bx,bomb=p.bombButton()
local half=480/2*540/640
assert(slow+30<480-half and bomb+30<480-half and pause-30>480+half)
assert(bx-sx>60)
assert(w.scrl==27 and w.scrr==351 and w.scrb==291 and w.scrt==669)
setting.androidPortraitLayout={slow={x=.4,y=.5}}
local x,y=p.slowButton()
assert(x==w.scrl+(w.scrr-w.scrl)*.4 and y==480)
assert(select(2,p.bombButton())==bomb)
setting.androidPortraitLayout=nil
lstg.var.sequence_practice_chapter='1'
assert(not p.originalCanvas())
assert(select(2,p.bombButton())>w.scrb and select(2,p.pauseButton())<w.scrt)
lstg.var.sequence_practice_chapter=nil
for game=1,3 do
    local level=51+game
    GameContent.ports[level]=port
    stage.current_stage.level=level
    lstg.var.sequence_key=('le%02d_0_1'):format(game)
    assert(h.active()==port)
    lstg.var.sequence_practice_chapter=game==3 and 'EX+α' or 'EX'
    assert(not h.active())
    lstg.var.sequence_practice_chapter=nil
end
port.hudInstalled=false
assert(not h.active())
port.hudInstalled=true
setting.androidPortrait=false
screen.width,screen.height=960,540
h.layout()
assert(w.scrl==156 and w.scrr==588 and w.scrb==18 and w.scrt==522)
print('Le01/02/03 HUD layout and touch controls verified')
