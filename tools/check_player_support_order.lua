-- 真实默认事件与事件排序器：变换注册次序，核对子机跟随、射击之前的坐标顺序。
local root=arg[1] or '.'
plus={Class=function()
    local c={};c.__index=c
    return setmetatable(c,{__call=function(cls,...)
        local o=setmetatable({},cls);if o.init then o:init(...) end;return o
    end})
end}
cos=function(x)return math.cos(math.rad(x))end
sin=function(x)return math.sin(math.rad(x))end
task={SetMode={[3]=function(x)return x end}}
dofile(root..'/THlib/eventListener.lua')
local file=assert(io.open(root..'/THlib/player/player_system.lua','rb'));local source=file:read('*a');file:close()
local function callbacks(legacy)
    player_lib={}
    local text=source
    if legacy then
        local n;text,n=text:gsub('%["frame%.updateSupport"%] = { 93%.5,','["frame.updateSupport"] = { 94,')
        assert(n==1)
    end
    assert(loadstring(text,'@player_system.support-order'))()
    return player_lib.defaultFrameEvent
end
local function player()
    return {x=0,y=-176,supportx=0,supporty=-176,lh=1,slow=1,nextshoot=0,nextspell=0,nextsp=0,
        __shoot_count=0,protect=0,death=0,max_support_radius=45,min_support_radius=20,
        support_sign=1,sp={{},{},{},{}}}
end
local function run(legacy)
    local events=callbacks(legacy);local names={}
    for name in pairs(events)do names[#names+1]=name end;table.sort(names)
    local signatures={};local reference
    for direction=0,1 do for offset=0,#names-1 do
        local listener=eventListener()
        for i=1,#names do
            local pos=direction==0 and i-1 or #names-i
            local name=names[(pos+offset)%#names+1];local event=events[name]
            local fn=(name=='frame.updateVar' or name=='frame.updateSupport')and event[2]or function()end
            listener:addEvent('frame',name,event[1],fn)
        end
        local p=player();local expected=player();local values={}
        for frame=1,8 do
            -- 接强化时移动到奖励行，再回到正常射击位置。
            p.timer,expected.timer=frame,frame;p.y=frame<=2 and 282 or -176;expected.y=p.y
            listener:Do('frame',p)
            events['frame.updateVar'][2](expected);events['frame.updateSupport'][2](expected)
            for i=1,4 do
                values[#values+1]=('%.9g,%.9g'):format(p.sp[i][1],p.sp[i][2])
                if not legacy then
                    assert(p.sp[i][1]==expected.sp[i][1] and p.sp[i][2]==expected.sp[i][2],frame)
                end
            end
        end
        local signature=table.concat(values,';');signatures[signature]=true
        if not legacy then if reference then assert(reference==signature)else reference=signature end end
    end end
    local count=0;for _ in pairs(signatures)do count=count+1 end;return count
end
local old,new=run(true),run(false)
assert(old>1 and new==1,('旧=%d 新=%d'):format(old,new))
print(('真实事件排序/子机跟随：旧同优先级产生%d种轨迹；明确优先级后全部注册次序保持同一正确轨迹'):format(old))
