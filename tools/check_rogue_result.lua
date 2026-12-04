-- 使用正式结算场景和横竖屏按钮，复现同一stage表第二次进入时状态残留。
local function read(path)local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local setup=read('tools/check_roguelike.lua')
setup=setup:sub(1,assert(setup:find('local bossFilters=R.defaultFilters',1,true))-1)
local checks=[=[
local key,down,button,labels,returned=nil,false,nil,0,0
KEY={X=88,Z=90,ENTER=13,ESCAPE=27}
GetLastKey=function()return key end
ext.mouse={x=480,y=105,frame=function()end,isDown=function()return down end}
local menuSource=read('THlib/UI/menu.lua')
assert(loadstring(menuSource:sub(1,assert(menuSource:find('function menu:keyLeft()',1,true))-1)))()
stage.group.ReturnToTitle=function()returned=returned+1 end
ui={RunHUD={stage=function()end,techEarnings=function()end}}
function ui:RenderText(_,text)if text=='确定'then labels=labels+1 end end
SetViewMode=function()end;RenderClear=function()end;SetImageState=function()end;RenderRect=function()end
local P={background=function()end}
local portrait=read('THlib/UI/portrait.lua')
local begin=assert(portrait:find('function P.result(o)',1,true))
local finish=assert(portrait:find('\nreturn P',begin,true))
assert(loadstring('return function(P,WIDTH,label,rect,control,pulse) '..portrait:sub(begin,finish-1)..' end'))()(
    P,540,function(text)if text=='确定'then labels=labels+1 end end,function()end,
    function(_,_,_,_,_,callback)button=callback end,function(value)key=value end)
screen.height=1120
for variant,config in pairs(R.modes)do
    local result=assert(stage.stages[config.result])
    -- 两次进入都沿用同一个场景表，第一次鼠标/触摸确认，第二次使用手机返回键。
    for _,vertical in ipairs({false,true})do
        AndroidPortrait={enabled=function()return vertical end,result=P.result}
        for visit=1,2 do
            lstg.var.rogue_run={mode=variant,won=false,completed=3,current=4,score=100,no_replay=true}
            result.confirmed=true;result.replay_saver={stale=true};result.timer=0
            stage.current_stage=result;result:init()
            check(not result.confirmed and not result.replay_saver,'重新结算必须清除上局确认及录像窗口引用')
            key,down,button,labels=nil,false,nil,0
            result:render()
            check(labels==1,'重新进入横竖屏结算必须显示确定按钮')
            local count=returned
            result.timer=44;key=27;result:frame()
            check(returned==count and not result.confirmed,'入场锁定期不提前确认')
            result.timer=46;key=nil
            if visit==2 then key=27
            elseif vertical then assert(button)()
            else down=true end
            result:frame()
            check(result.confirmed and returned==count+1,'按钮或手机返回键应确认结算并返回标题')
            result:frame()
            check(returned==count+1,'同一次结算不能重复确认')
            labels=0;result:render();check(labels==0,'确认后原结算按钮应隐藏')
        end
    end
end
print('随机模式连续结算：横竖屏按钮、触摸、手机返回键、入场锁定与确认去重通过：'..total..'项')
]=]
assert(loadstring('local read=...\n'..setup..'\n'..checks))(read)
