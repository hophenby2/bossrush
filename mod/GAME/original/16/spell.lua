-- TH16 Spellcard：开始/结束、奖励递减、标题避让、Boss标记及早Bomb状态。
local bit=require('bit')
local T=dofile('mod/GAME/original/16/timer.lua')
local A=dofile('mod/GAME/original/16/anm_manager.lua')
local Tables=dofile('mod/GAME/original/16/system_tables.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local S={}
local function trunc(x)return x<0 and math.ceil(x)or math.floor(x)end
local function call(s,name,...)return assert(s.host[name],'TH16符卡宿主未接入：'..name)(...)end
local function animation(s,file,id)return A.create(s.animations,file,id,nil,0,-1,false)end
function S.new(animations,host)
    local s={animations=assert(animations),host=assert(host),flags=0,time=T.new(),bonus=0,bonus_max=0,timeout=0,ticks=0,cards_in_stage=0,boss_pos={0,0,0},text_vms={}}
    T.reset(s.time);return s
end
function S.start(s,world,id,name,time,boss_index)
    T.set(s.time,0);s.spell_id,s.name=id,name;s.result=nil
    s.flags=bit.band(bit.bor(s.flags,3),bit.bnot(0x98));call(s,'record_attempt',id,name)
    call(s,'timer_signal',2);s.flags=bit.band(s.flags,bit.bnot(0x60));s.ticks=1
    s.text_vms={animation(s,'ascii',0),animation(s,'text',2),animation(s,'ascii',1)}
    call(s,'format_name',s.text_vms[2],name);call(s,'sound',33)
    s.boss_vm=animation(s,'effect',13);local boss=assert(call(s,'boss',0),'TH16符卡没有主Boss')
    local p=boss.final_pos.pos;s.boss_pos={tonumber(p.x),tonumber(p.y),tonumber(p.z)};s.boss_vm.entity_pos={unpack(s.boss_pos)}
    local found=0
    local function visit(v)
        if v.id==11 or v.id==12 then v.vars[10002]=time;found=found+1 end
        for _,child in ipairs(v.children)do visit(child)end
    end
    visit(s.boss_vm);assert(found==2,'TH16符卡时钟缺少11/12子动画')
    s.timeout=time;s.bonus=bit.tobit(assert(({500000,1000000,1500000,2000000,1000000})[world.difficulty+1])*world.stage_num)
    s.bonus_max=math.min(999999999,s.bonus);animation(s,'effect',20)
    local stage=assert(Tables.stages[world.stage_num]);local index=world.chapter<43 and stage.bosses[1].background_slot~=-1 and 1 or 0
    local bg=stage.bosses[index];s.background_vm=animation(s,call(s,'archive',bg.background_slot),bg.background_script)
    s.flags=bit.bor(bit.band(s.flags,bit.bnot(512)),bit.band(bit.lshift(bg.flag_200,9),512))
    local row=assert(stage.bosses[boss_index]);if row.effect_slot~=-1 then animation(s,call(s,'archive',row.effect_slot),row.effect_script)end
end
function S.tick(s,world,scale)
    if bit.band(s.flags,1)==0 then return 1 end;s.ticks=bit.tobit(s.ticks+1)
    if s.time.current>=60 and bit.band(s.flags,512)==0 then call(s,'stage_visible',false)end
    if s.time.current>=300 and bit.band(s.flags,8)==0 then
        assert(s.timeout~=300,'TH16非耐久符卡奖励除数为零')
        local delta=trunc((s.bonus_max-trunc(s.bonus_max/3))/(s.timeout-300));s.bonus=bit.tobit(trunc(bit.tobit(s.bonus-delta)/10)*10)
    end
    T.tick(s.time,scale)
    if s.time.current>=120 then
        local y=world.player.pos.y;local bottom=bit.band(s.flags,256)~=0;local moved=bit.band(s.flags,4)~=0
        if not moved and(not bottom and y<96 or bottom and y>352)then
            for _,v in ipairs(s.text_vms)do A.interrupt_tree(v,3)end;s.flags=bit.bor(s.flags,4)
        elseif moved and(not bottom and y>128 or bottom and y<320)then
            for _,v in ipairs(s.text_vms)do A.interrupt_tree(v,2)end;s.flags=bit.band(s.flags,bit.bnot(4))
        end
    end
    local boss=assert(call(s,'boss',0),'TH16符卡运行时主Boss丢失');local p=boss.final_pos.pos
    for i,name in ipairs({'x','y','z'})do s.boss_pos[i]=f(f(f(p[name]-s.boss_pos[i])*f(.05))+s.boss_pos[i])end
    if s.boss_vm and not s.boss_vm.dead then s.boss_vm.entity_pos={unpack(s.boss_pos)}end
    if bit.band(s.flags,32)~=0 and world.main_bomb.in_use~=1 then s.flags=bit.band(s.flags,bit.bnot(32))end
    return 1
end
function S.finish(s,world)
    if bit.band(s.flags,1)==0 then return end
    s.result={id=s.spell_id,captured=bit.band(s.flags,2)~=0,score=bit.band(s.flags,2)~=0 and s.bonus or 0,frames=s.time.current,timed_out=bit.band(s.flags,128)~=0}
    call(s,'stage_visible',true);for _,v in ipairs(s.text_vms)do A.interrupt_tree(v,1)end;s.flags=bit.band(s.flags,bit.bnot(1))
    A.delete_tree(s.background_vm);s.background_vm=nil;s.flags=bit.band(s.flags,bit.bnot(32));call(s,'timer_signal',3);A.delete_tree(s.boss_vm);s.boss_vm=nil
    if bit.band(s.flags,2)~=0 then call(s,'add_score',s.bonus);call(s,'notice',s.bonus,0);call(s,'record_capture',s.spell_id);call(s,'sound',46)
    else call(s,'notice',0,1)end
    if bit.band(s.flags,128)~=0 then call(s,'sound',69)end
end
function S.hide_boss_effect(s)
    A.delete_tree(s.boss_vm);s.boss_vm=nil
end
return S
