-- 执行出云剑舞实际花瓣协程与原作任务/渐变，严格禁止访问已被消弹的花心。
local function read(path)
    local f=assert(io.open(path,'rb'));local code=f:read('*a');f:close();return code:gsub('\r\n','\n')
end
local function section(code,first,last)
    local a=assert(code:find(first,1,true));local b=assert(code:find(last,a,true))
    return code:sub(a,b-1)
end
local stage=read('mod/GAME/ports/theis/EISlib/stage/stage5/s5_boss_lunatic.lua')
local cardStart=assert(stage:find('local function boss_sc3(self)',1,true))
stage=stage:sub(cardStart)
local flowers=section(stage,'        function f5(x, y, a, t)','\n    end\n\n    do\n        s5_boss.pic_show()')
local events=read('mod/GAME/ports/theis/EISlib/egg/obj_event.lua')
local helpers=section(events,'function SimAlpCh(','egg.SimAlpCh = SimAlpCh')
    ..'\negg.SimAlpCh=SimAlpCh\n'
    ..section(events,'function SimSizeCh(','egg.SimSizeCh = SimSizeCh')
    ..'\negg.SimSizeCh=SimSizeCh\n'
local function run(cancelCenter,delay)
    local objects,fields,accelerations={},{},{}
    local frame=0
    local sin=function(a)return math.sin(math.rad(a))end
    local cos=function(a)return math.cos(math.rad(a))end
    local env=setmetatable({egg={},stg={ball_light=1,ball_mid=2},sin=sin,cos=cos,abs=math.abs,
        ran={Float=function(_,a,b)return a+(b-a)*.25 end,Sign=function()return 1 end},
        PlaySound=function()end,_object={set_color=function(o,blend,alpha,r,g,b)
            o._blend,o._a,o._r,o._g,o._b=blend,alpha,r,g,b
        end}}, {__index=_G})
    local function execute(code)
        local chunk=assert(loadstring(code));setfenv(chunk,env);return chunk()
    end
    execute(read('mod/GAME/ports/theis/src/core/task.lua'))
    execute(read('mod/GAME/ports/theis/src/core/tasks.lua'))
    execute(helpers)
    function env.stg.newBulletStraight(style,_,_,x,y,v,a)
        local data={live=true,style=style,x=x,y=y,rot=a,vx=v*cos(a),vy=v*sin(a),hscale=1,vscale=1}
        local o=setmetatable({}, {
            __index=function(_,key)
                if not data.live and (key=='x' or key=='y') then error('invalid lstg object: '..key)end
                return data[key]
            end,
            __newindex=function(_,key,value)data[key]=value end,
        })
        fields[o]=data;objects[#objects+1]=o;return o
    end
    env.Del=function(o)fields[o].live=false end
    env.egg.AddSimStrChV=function(o,...)
        local calls=accelerations[o] or {};accelerations[o]=calls
        calls[#calls+1]={frame=frame,args={...}}
    end
    local f5=execute('local f5,f5_1\n'..flowers..'\nreturn f5')
    f5(40,80,18,delay)
    assert(#objects==16,'每朵花必须保留一颗花心与15片花瓣')
    if cancelCenter then fields[objects[1]].live=false end
    local function near(a,b,label)assert(math.abs(a-b)<1e-8,label..': '..a..' / '..b)end
    for t=1,delay+65 do
        frame=t
        for _,o in ipairs(objects)do if fields[o].live then env.task.Do(o)end end
        for i=2,#objects do
            local o=objects[i];local data=fields[o]
            local direction=18+72*math.floor((i-2)/3)
            local x,y=40+18*cos(direction),80+18*sin(direction)
            assert(data.live,'花心被消除不能另行删除仍存活的花瓣')
            if t<=30 then
                local u=t/30;local move=2*u-u*u
                near(o.x,x-15+15*move,'花瓣横向聚拢轨迹改变')
                near(o.y,y-15+15*move,'花瓣纵向聚拢轨迹改变')
                assert(not o.colli and not o.bound,'聚拢期间判定或出屏规则改变')
            end
            if t==30 then
                near(o._a,255,'淡入时长改变');near(o.hscale,.75,'缩放时长改变')
                near(o.rot,direction+360,'花瓣转向改变')
            elseif t==31 then assert(o.colli and o.a==2 and o.b==2,'花瓣受弹判定恢复时刻改变')end
            local calls=accelerations[o]
            if t<31+delay then assert(not calls,'花瓣提前发射')
            else
                assert(calls and #calls==2 and calls[1].frame==31+delay and calls[2].frame==31+delay,'花瓣发射时刻改变')
                local first,second=calls[1].args,calls[2].args
                assert(first[1]==0 and first[2]==1.5 and first[3]==direction+180 and first[4]==60,'花瓣主运动参数改变')
                local spread=(i-2)%3-1
                assert(second[1]==0 and second[2]==math.abs(spread) and second[3]==direction+180+45*spread
                    and second[4]==30 and second[5]==60,'花瓣叠加运动参数改变')
                assert(o.navi and o.bound,'花瓣发射后的朝向/出屏规则改变')
            end
        end
    end
end
for _,cancel in ipairs({false,true})do for _,delay in ipairs({0,30})do run(cancel,delay)end end
print('出云剑舞花瓣检查通过：正常/消除花心、两种延迟、15片花瓣轨迹/判定/发射时序。')
