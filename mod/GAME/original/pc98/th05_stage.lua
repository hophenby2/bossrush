-- TH05 formats/std_load.cpp与enemy/lifecycle.cpp的原STD布局；完整保留CP932标题和文件内偏移。
local Raw=dofile('mod/GAME/original/pc98/assets.lua');local T={}
local function byte(raw,at)return assert(raw:byte(at+1),'TH05 STD读取越过文件拥有范围：'..at)end
local function word(raw,at)return byte(raw,at)+byte(raw,at+1)*256 end
local function signed(n)return(n+32768)%65536-32768 end
function T.parse(raw)
    local size=word(raw,0);assert(size>0 and size+2<=#raw,'TH05 STD长度被截断');local data=raw:sub(3,size+2);local at=0
    local function title()local zero=assert(data:find('\0',at+1,true),'TH05 STD标题缺少终止');local s=data:sub(at+1,zero-1);local offset=at;at=zero;return s,offset end
    local stage,stage_at=title();local bgm,bgm_at=title();local boss,boss_at=title()
    local function counted()
        local start=at;local n=byte(data,at);at=at+1;assert(at+n<=size,'TH05 STD计数表被截断');local out={}
        for i=0,n-1 do out[i]=byte(data,at+i)end;at=at+n;return out,n,start
    end
    local order,map_count,map_at=counted();local speeds,speed_count,speed_at=counted()
    local n=byte(data,at);at=at+1;assert(n>=1 and n<=32,'TH05原32槽敌机脚本表越界');local scripts={};local pointers={}
    for i=0,n-1 do local length=byte(data,at);at=at+1;assert(at+length<=size,'TH05敌机脚本被截断');local bytes={}
        for j=0,length-1 do bytes[j]=byte(data,at+j)end
        pointers[i]=at;scripts[i]={offset=at,size=length,bytes=bytes};at=at+length
    end
    local padding=byte(data,at);at=at+1;local timeline=at;local waves={}
    while true do
        local offset=at;local frame=word(data,at);at=at+2;if frame==0 then break end
        local count=byte(data,at);at=at+1;assert(count~=0,'TH05原零生成数会消费256条；该输入没有明确拥有的记录')
        local spawns={};for i=1,count do
            assert(at+8<=size,'TH05时间表生成记录被截断');local script=byte(data,at);assert(scripts[script],'TH05时间表引用未装载的脚本')
            spawns[i]={offset=at,script=script,x=signed(word(data,at+1)),y=signed(word(data,at+3)),item=byte(data,at+5),subtype=byte(data,at+6),unused=byte(data,at+7)};at=at+8
        end;waves[#waves+1]={offset=offset,frame=frame,spawns=spawns}
    end
    for i=0,map_count-1 do assert(order[i]%2==0,'TH05地图段不是原预乘的WORD下标')end
    return{data=data,size=size,stage_title=stage,stage_bgm=bgm,boss_bgm=boss,title_offsets={stage_at,bgm_at,boss_at},map_order=order,map_count=map_count,
        map_offset=map_at,map_cursor=map_at+5,scroll_speeds=speeds,speed_count=speed_count,speed_offset=speed_at,speed_cursor=speed_at+5,initial_speed=speed_count,
        script_count=n,scripts=scripts,script_offsets=pointers,padding=padding,timeline=timeline,waves=waves,terminator=at-2,consumed=at}
end
function T.new()local t={assets=Raw.new(5),script_offsets={}};for i=0,31 do t.script_offsets[i]=0 end;return t end
function T.load(t,id)
    assert(id>=0 and id<=6,'TH05关卡号无效');local raw=Raw.read(t.assets,string.format('a2/ST%02d.STD',id));local stage=T.parse(raw)
    -- 原装载器只覆写本关脚本指针前缀，未使用的原BSS尾部不会被整表清空。
    for i=0,stage.script_count-1 do t.script_offsets[i]=stage.script_offsets[i]end
    t.stage,t.timeline_cursor,t.vm_done=stage,stage.timeline,false;return stage
end
function T.run(t,c,spawn,activate)
    if t.vm_done then return end
    assert(type(spawn)=='function'and type(activate)=='function','TH05时间表缺少原生成/道中头目服务')
    activate();local data=t.stage.data;local at=t.timeline_cursor
    if word(data,at)~=c.frame then return end
    local count=byte(data,at+2);at=at+3;local remaining=count==0 and 256 or count
    for i=1,remaining do
        if not c.midboss_active then spawn({script=byte(data,at),x=signed(word(data,at+1)),y=signed(word(data,at+3)),item=byte(data,at+5),subtype=byte(data,at+6),unused=byte(data,at+7)})end
        at=(at+8)%65536
    end
    t.timeline_cursor=at;if word(data,at)==0 then t.vm_done=true end
end
return T
