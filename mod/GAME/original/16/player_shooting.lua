-- TH16 445470/4455D0：主机体/季节射击组与双射击时钟；子弹创建服务负责槽位和持续激光去重。
local bit=require('bit')
local T=dofile('mod/GAME/original/16/timer.lua')
local S={}
local function remainder(a,b)return a-(a/b<0 and math.ceil(a/b)or math.floor(a/b))*b end
function S.init(p,host)
    p.shot_host=assert(host);p.short_time,p.long_time=T.new(),T.new();T.set(p.short_time,-1);T.set(p.long_time,-1)
    p.shot_unknown_word,p.shot_unknown_byte=0,0
end
function S.schedule(p,short,long)
    local level=math.floor(p.power/p.power_unit)+(p.focused and p.data.power_levels+1 or 0)
    for _,source in ipairs({{p.data,level,0},{p.season_data,p.season_level,0x10000}})do
        local group=assert(source[1].groups[source[2]+1],'TH16射击组越界')
        for index,row in ipairs(group.shots)do
            local fire=row.long_period==0 and remainder(short,row.interval)==row.phase
              or row.long_period~=0 and remainder(long,row.long_period)==row.long_phase
            if fire then assert(p.shot_host.shoot,'TH16子弹创建服务未接入')(bit.bor(source[3],bit.lshift(source[2],8),index-1),short,row)end
        end
    end
    return 0
end
function S.tick(p,shot,scale)
    if p.state~=1 then p.shot_unknown_word,p.shot_unknown_byte=0,0;return 0 end
    local short,long=p.short_time,p.long_time
    if short.current<0 and shot then
        if long.current<0 then T.set(long,0)end;T.set(short,0)
    end
    if short.current>=0 then
        if short.current~=short.previous then
            if p.shot_host.fire then p.shot_host.fire(short.current,long.current)else S.schedule(p,short.current,long.current)end
        end
        if short.current>=14 then if shot then T.add(short,-14,scale)else T.set(short,-1)end
        else T.tick(short,scale)end
    end
    if long.current>=0 then
        if long.current>=119 then if shot then T.add(long,-119,scale)else T.set(long,-1)end
        else T.tick(long,scale)end
    end
    return 0
end
function S.disable(p)
    T.set(p.short_time,-1);T.set(p.long_time,-1);p.shot_unknown_word,p.shot_unknown_byte=0,0
    assert(p.shot_host.stop_sound)(30);p.shot_host.stop_sound(55)
end
return S
