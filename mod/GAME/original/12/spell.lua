-- TH12 Start/EndSessionDistortion 与 40DB40 符卡状态；不与场景几何的扭曲网格混用。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local Shots=dofile('mod/GAME/original/12/player_shots.lua')
local f=V.f32
local D={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function event(d,name,...)return assert(d.host.event,'TH12 符卡事件未接入：'..name)(name,...)end
local function signal(vm,id)if vm and not vm.native_deleted then OriginalANM.signal(vm,id)end end
local function release(d,vm)if vm then assert(d.host.release_animation)(vm)end end
local function animation(d,archive,id)
    return OriginalANM.new(12,archive,id,nil,nil,assert(d.host.animation_random),nil,assert(d.host.animation_context)())
end
function D.new(host)
    local time={};Shots.reset_timer(time,0)
    return{host=assert(host),flags=0,time=time,frame=0,raw_score=0,limited_score=0,duration=0,total_ticks=0,origin={0,0,0},followers={}}
end
function D.start(d,a,id,duration,name,chapter,difficulty,stage_setting,archives)
    Shots.reset_timer(d.time,0);d.frame=id;d.name=name;d.flags=bit.bor(bit.band(d.flags,bit.bnot(0x18)),3)
    assert(d.host.record_attempt,'TH12 符卡尝试记录未接入')(id,name)
    event(d,'spell_attempt',id,name)
    d.flags=bit.band(d.flags,bit.bnot(0x60));if assert(d.host.special_active)()then d.flags=bit.bor(d.flags,0x20)end
    d.total_ticks=1;d.followers={animation(d,'ascii',1),animation(d,'text',74),animation(d,'ascii',2)}
    assert(d.host.format_name,'TH12 原作符卡名绘制未接入')(d.followers[2],name)
    event(d,'sound',34)
    d.ring=animation(d,'bullet',127);d.origin={unpack(a.world.position)};d.ring.native_origin={unpack(d.origin)}
    local seen=0
    local function duration_child(vm)
        if vm.id==125 or vm.id==126 then vm.vars[10002]=duration;seen=seen+1 end
        for _,child in ipairs(vm.children)do duration_child(child)end
    end
    duration_child(d.ring);assert(seen==2,'TH12 符卡时钟的125/126子动画缺失')
    d.duration=duration;d.raw_score=bit.tobit((difficulty+chapter)*2000000);d.limited_score=math.min(99999999,d.raw_score)
    animation(d,'bullet',137)
    local rows={{2,14,21},{2,17,25},{2,11,18},{2,20,27},
        stage_setting<24 and{3,11,14}or{2,11,18},{2,13,20},stage_setting<24 and{3,14,18}or{2,12,20}}
    local row=rows[chapter]
    if row then local archive=assert(archives[row[1]],'TH12 符卡背景档案槽缺失');d.background=animation(d,archive,row[2]);animation(d,archive,row[3])end
end
function D.step(d,scale,boss,player_y,special)
    if bit.band(d.flags,1)==0 then return end
    d.total_ticks=bit.tobit(d.total_ticks+1)
    if d.time.current>=60 then event(d,'stage_visible',false)end
    if d.time.current>=300 and bit.band(d.flags,8)==0 then
        local reduction=trunc(bit.tobit(d.limited_score-trunc(d.limited_score/4))/bit.tobit(d.duration-300))
        local score=bit.tobit(d.raw_score-reduction);d.raw_score=bit.tobit(score-score%10)
        -- x86 IDIV 的余数与被除数同号。
        if score<0 then d.raw_score=bit.tobit(trunc(score/10)*10)end
    end
    Shots.tick_timer(d.time,f(scale or 1),1)
    if d.time.current>=120 then
        local faded=bit.band(d.flags,4)~=0
        if not faded and player_y<96 then for _,vm in ipairs(d.followers)do signal(vm,3)end;d.flags=bit.bor(d.flags,4)
        elseif faded and player_y>128 then for _,vm in ipairs(d.followers)do signal(vm,2)end;d.flags=bit.band(d.flags,bit.bnot(4))end
    end
    assert(boss,'TH12 活跃符卡缺少原始选中Boss')
    for i=1,3 do d.origin[i]=f(d.origin[i]+f(f(boss.world.position[i]-d.origin[i])*.05000000074505806))end
    if d.ring and not d.ring.native_deleted then d.ring.native_origin={unpack(d.origin)}end
    if bit.band(d.flags,0x20)~=0 and not special then d.flags=bit.band(d.flags,bit.bnot(0x20))end
end
function D.update(d,scale)
    return D.step(d,scale,assert(d.host.boss)(),assert(d.host.player)()[2],assert(d.host.special_active)())
end
function D.finish(d)
    if bit.band(d.flags,1)==0 then return end
    event(d,'stage_visible',true);for _,vm in ipairs(d.followers)do signal(vm,1)end
    d.flags=bit.band(d.flags,bit.bnot(1));release(d,d.background);d.background=nil
    d.flags=bit.band(d.flags,bit.bnot(0x20));release(d,d.ring);d.ring=nil
    local captured=bit.band(d.flags,2)~=0
    d.result={id=d.frame,captured=captured,score=d.raw_score,frames=d.time.current,name=d.name}
    if captured then event(d,'score',d.raw_score);event(d,'spell_result',0,d.raw_score)
        assert(d.host.record_clear,'TH12 符卡取得记录未接入')(d.frame);event(d,'spell_clear',d.frame);event(d,'sound',48)
    else event(d,'spell_result',1,0)end
end
function D.invalidate(d,special)
    if bit.band(d.flags,1)==0 then return end
    if d.time.current>=60 then d.raw_score=0;d.flags=bit.band(d.flags,bit.bnot(0x22))
    elseif special then d.flags=bit.bor(d.flags,0x20)end
end
function D.survival(d)d.flags=bit.bor(d.flags,8)end
function D.release_ring(d)release(d,d.ring);d.ring=nil end
function D.stop(d)
    for _,vm in ipairs(d.followers)do release(d,vm)end
    release(d,d.background);release(d,d.ring);d.flags=0;d.followers={};d.background,d.ring=nil,nil
end
return D
