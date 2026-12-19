-- 仅核查绘制指令的参数和共享图片状态，不建窗口、加载纹理或读写用户数据。
local C=dofile('mod/GAME/solo/catalog.lua')
function sin(a) return math.sin(math.rad(a)) end
function cos(a) return math.cos(math.rad(a)) end
local state,count={},0
function SetImageState(image,blend,a,r,g,b)
    for _,v in ipairs({a,r,g,b}) do assert(v>=0 and v<=255,image..' 颜色越界') end
    state[image]=blend=='' and a==255 and r==255 and g==255 and b==255
end
local function draw(image,...)
    assert(state[image]~=nil,image)
    for i=1,select('#',...) do assert(math.abs(select(i,...))<math.huge,image..' 坐标错误') end
    count=count+1
end
Render4V,RenderRect,Render=draw,draw,draw
local A=dofile('mod/GAME/solo/art.lua')
local function check(fn,...)
    state,count={},0
    fn(...)
    assert(count>0)
    for _,image in ipairs({'white','parimg1','parimg6'}) do assert(state[image],image..' 状态未重置') end
end
for _,t in ipairs({0,17,93,178,239,240,310,479,480,537,719,720,785,959,960,1043,1199,1200,1280,1439,1440,1504,1679,1680,1729}) do
    check(A.preview,0,0,t,.6,105,146)
    for _,fight in ipairs(C.fights) do
        check(A.background,fight.key,t,t>=480)
        check(A.boss,fight.key,0,116,t,t%2==1)
    end
end
local M=dofile('mod/GAME/solo/patterns.lua')
local s=M.new(C.byKey.egypt.phases[4])
for i=0,45 do M.step(s,0,-176) end
check(A.background,'egypt',105,false,s)
local both=count
s.pans[1].dead=true
check(A.background,'egypt',105,false,s)
local single=count
s.pans[-1].dead=true
check(A.background,'egypt',105,false,s)
assert(both>single and single>count,'秤盘消除后悬链未消失')
-- 取真实攻击帧检查提示消失与图块着色，含末符组合层。
for _,key in ipairs({'aerie','volcano','retro','steam','voyage','park'}) do
    for i,p in ipairs(C.byKey[key].phases) do
        local battle=M.new(p)
        for t=0,(p.survival and 1800 or 240) do
            M.step(battle,0,-176)
            if t%20==0 then
                check(A.background,key,t,p.survival,battle)
                for _,b in ipairs(battle.live) do
                    if b.tile then
                        assert(b.style=='ball_mid_c')
                        A.tile(b.x,b.y,b.color,math.min(255,80+b.age*15))
                        assert(state.white,'像素块未恢复白图状态')
                    end
                end
            end
        end
    end
end
for _,p in ipairs({C.byKey.aerie.phases[2],C.byKey.aerie.phases[8],C.byKey.volcano.phases[2],
    C.byKey.volcano.phases[4],C.byKey.retro.phases[2],
    C.byKey.steam.phases[2],C.byKey.steam.phases[4],C.byKey.steam.phases[6],C.byKey.steam.phases[9],
    C.byKey.voyage.phases[4],C.byKey.voyage.phases[6],C.byKey.voyage.phases[8],
    C.byKey.park.phases[2],C.byKey.park.phases[3],C.byKey.park.phases[4],C.byKey.park.phases[6],
    C.byKey.park.phases[8]}) do
    local battle=M.new(p)
    M.step(battle,0,-176)
    check(A.background,p.key,0,false,battle)
    local before=count
    for _,b in ipairs(battle.live) do b.dead=true end
    M.step(battle,0,-176)
    check(A.background,p.key,0,false,battle)
    assert(count<before,p.name..' 消除母弹后提示未移除')
end
-- 题诗从右到左逐字出现。每一联成形后核对十四个字的绘制顺序。
local score=dofile('mod/GAME/solo/river/score.lua')
local river=M.new(C.byKey.river.phases[1])
local letters={}
function Color(a,r,g,b) assert(a>=0 and a<=255);return r end
function RenderTTF2(font,ch,x,y,size,c,align)
    assert(font=='sc_menu' and #ch==3 and math.abs(x)<186 and y<200 and size>0 and align=='centerpoint')
    if c==254 then letters[#letters+1]=ch end
end
for t=0,score.duration-1 do
    M.step(river,0,-176)
    local k,p=score.clock(t)
    if p%30==0 or p==419 then
        letters={}
        check(A.background,'river',t+60,true,river)
        if p==120 then assert(table.concat(letters)==table.concat(score.lines[k])) end
    end
end
print('十九战及长符的背景、主体、题诗、提示和选关预览绘制参数及状态恢复检查通过')
