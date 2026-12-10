-- TH16 300..340/800..802：敌机创建、附属ANM与对象间调用。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local VM=dofile('mod/GAME/original/16/anm_vm.lua')
local Manager=dofile('mod/GAME/original/16/anm_manager.lua')
local f=V.f32
local C={}
local modified={[319]=true,[325]=true,[326]=true,[327]=true,[328]=true,[329]=true,[330]=true,[331]=true,[332]=true,[333]=true,[335]=true,[336]=true,[337]=true}
local created={[300]=true,[301]=true,[304]=true,[305]=true,[309]=true,[310]=true,[311]=true,[312]=true,[321]=true}
local function call(h,name,...)return assert(h[name],'TH16对象/动画宿主未接入：'..name)(...)end
local function position(a)return{tonumber(a.final_pos.pos.x),tonumber(a.final_pos.pos.y),tonumber(a.final_pos.pos.z)}end
function C.vm(a,slot,m)
    local v=Manager.get(m,a.anm_ids[slot]);if not v then a.anm_ids[slot]=0 end;return v
end
local function assign(a,slot,script,m,h)
    assert(slot>=0 and slot<16);Manager.delete_tree(C.vm(a,slot,m));a.anm_ids[slot]=0
    if script<0 then return end
    local archive=call(h,'archive',a.selected_anm_index)
    local v=Manager.create(m,archive,script,nil,0,a.anm_layers+7,true);a.anm_ids[slot]=v.manager_id
    return v
end
local function bounds(a,v)
    a.final_sprite_size[1],a.final_sprite_size[2]=f(v.sprite_size[2]*v.scale[2]),f(v.sprite_size[1]*v.scale[1])
end
function C.direction(a,dir,offset,m,h)
    local v=C.vm(a,0,m);local pos=v and{v.pos[1],v.pos[2],v.pos[3]}or{0,0,0};Manager.delete_tree(v)
    local archive=call(h,'archive',a.anm_slot_0_anm_index)
    v=Manager.create(m,archive,a.anm_set_main+offset,pos,0,a.anm_layers+7,false,8);a.anm_ids[0]=v.manager_id
end
function C.command(a,v,row,world,h)
    local op,args=row.op,row.args
    if not(op>=300 and op<=340 or op>=800 and op<=802)then return false end
    local function N(n)return V.argument(v,args[n],'i',n)end
    local function F(n)return V.argument(v,args[n],'f',n)end
    if created[op]then
        if op>=309 and op<=312 and call(h,'boss',0)then return true end
        if world.manager.enemy_count_real<world.manager.enemy_limit then
            local x,y=F(2),F(3)
            if op==300 or op==304 or op==309 or op==311 or op==321 then x,y=f(x+a.final_pos.pos.x),f(y+a.final_pos.pos.y)end
            local mirrored=op==304 or op==305 or op==311 or op==312
            if bit.band(a.flags_low,0x80000)~=0 then x=f(-x);mirrored=not mirrored end
            local spawn={pos={x=x,y=y,z=0},mirrored=mirrored,life=N(4),score_reward=N(5),item_drop=N(6),parent_enemy_id=a.id,ecl_int_vars={},ecl_float_vars={}}
            for i=0,3 do spawn.ecl_int_vars[i]=tonumber(a.ecl_int_vars[i])end;for i=0,7 do spawn.ecl_float_vars[i]=tonumber(a.ecl_float_vars[i])end
            call(h,'spawn',assert(args[1].value),spawn)
        end
        return true
    end
    if op==324 or op==801 then
        local target=call(h,'enemy',N(3));target=op==324 and(target or a)or assert(target,'TH16 enmPos目标不存在')
        V.write(v,args[1],target.final_pos.pos.x,'f');V.write(v,args[2],target.final_pos.pos.y,'f');return true
    elseif op==340 then local target=call(h,'enemy',N(1));if target then target.flags_low=bit.bor(target.flags_low,0x2000000)end;return true
    elseif op==800 then local target=call(h,'enemy',N(1));if target then call(h,'restart',target,assert(args[2].value))end;return true
    elseif op==802 then
        local index=N(1);assert(index>=0 and index<8)
        for i=0,3 do local boss=call(h,'boss',i)
            if i~=a.own_boss_id and boss and boss.interrupts[index].life>=0 then call(h,'restart',boss,boss.interrupts[index].sub_for_set_next)end
        end
        return true
    end
    local m=assert(world.animations,'TH16托管ANM未接入')
    if modified[op]then
        local slot=N(1);if slot<0 or slot>15 then return true end
        local visual=C.vm(a,slot,m);if not visual then return true end
        if op==319 then visual.rotation[3]=F(2);visual.flags_lo=bit.bor(visual.flags_lo,4)
        elseif op==329 or op==335 then local y,x=F(3),F(2);visual[op==329 and'scale'or'scale_2']={x,y};visual.flags_lo=bit.bor(visual.flags_lo,8)
        elseif op==325 then local blue,green,red=N(4)%256,N(3)%256,N(2)%256;visual.color_1[1],visual.color_1[2],visual.color_1[3]=red,green,blue
        elseif op==327 or op==331 then visual[op==327 and'color_1'or'color_2'][4]=N(2)%256
        elseif op==330 then
            local y,x=F(5),F(4);local mode,time=N(3),N(2);VM.interpolate(visual,'scale_i',time,mode,{visual.scale[1],visual.scale[2]},{x,y},false)
        elseif op==326 then
            local red,green,blue=N(4)%256,N(5)%256,N(6)%256;local mode,time=N(3),N(2);local color=visual.color_1
            VM.interpolate(visual,'rgb1_i',time,mode,{color[3],color[2],color[1]},{blue,green,red},true)
        elseif op==328 or op==332 then
            local alpha=N(4)%256;local mode,time=N(3),N(2);local secondary=op==332
            VM.interpolate(visual,secondary and'alpha2_i'or'alpha1_i',time,mode,{visual[secondary and'color_2'or'color_1'][4]},{alpha},not secondary)
            if secondary then visual.flags_lo=bit.bor(bit.band(visual.flags_lo,bit.bnot(0x40000)),0x20000)end
        elseif op==333 then
            local y,x=F(5),F(4);local origin=C.vm(a,N(1),m);local mode,time=N(3),N(2)
            VM.interpolate(visual,'pos_i',time,mode,{origin.entity_pos[1],origin.entity_pos[2],origin.entity_pos[3]},{x,y,0},true)
        elseif op==336 then VM.layer(visual,N(2))
        elseif op==337 then visual.flags_lo=bit.bor(bit.band(visual.flags_lo,bit.bnot(0x1e0)),bit.lshift(bit.band(N(2),15),5))end
        return true
    end
    if op==302 then a.selected_anm_index=N(1)
    elseif op==303 or op==306 or op==313 or op==316 then
        local slot=N(1);local script
        if op==313 then script=bit.tobit(a.anm_set_main+5)
        elseif op==316 then local n=N(2);script=n<0 and a.anm_set_main or bit.tobit(a.anm_set_main+5+n)
        else script=N(2)end
        local visual=assign(a,slot,script,m,h)
        if visual then
            if slot==0 then
                if op~=303 then bounds(a,visual)end
                if op==303 or op==306 then a.anm_slot_0_script,a.anm_slot_0_anm_index=script,a.selected_anm_index end
                if op==303 then bounds(a,visual)end
                if op==306 then a.flags_low=bit.bor(a.flags_low,0x100000);a.anm_set_main=script;a.anm_direction=0 end
            end
            if bit.band(a.flags_low,0x20)~=0 then Manager.show_tree(visual,false)end
        end
    elseif op==318 then
        assign(a,0,a.anm_set_main,m,h);a.flags_low=bit.band(a.flags_low,bit.bnot(0x100000));a.anm_slot_0_script,a.anm_slot_0_anm_index,a.anm_direction=a.anm_set_main,a.selected_anm_index,0
    elseif op==317 then local slot,event=N(1),N(2);event=bit.arshift(bit.lshift(event,16),16);Manager.interrupt_tree(C.vm(a,slot,m),event)
    elseif op==320 then local slot=N(1);a.anm_pos_array[slot]={F(2),F(3),0}
    elseif op==322 then local slot=N(1);a.anm_parent_slot[slot]=N(2)
    elseif op==323 then a.death_anm_index,a.death_anm_script=N(1),N(2)
    elseif op==334 then call(h,'tracked_effect',N(1),position(a))
    elseif op==307 or op==308 or op==314 or op==315 or op==338 or op==339 then
        local file,script=N(1),N(2);local pos=position(a);local layer,front=-1,true
        if op==308 or op==339 then pos=nil end
        if op==314 then front=false end
        local rotation=0
        if op==338 then local y,x=F(4),F(3);pos[1],pos[2],pos[3]=f(pos[1]+x),f(pos[2]+y),f(pos[3]);rotation=F(5)end
        local visual=Manager.create(m,call(h,'archive',file),script,pos,rotation,layer,front)
        if op==315 then visual.entity_pos=position(a);visual.rotation[3]=F(3);visual.flags_lo=bit.bor(visual.flags_lo,4)end
        call(h,'track_animation',visual)
        if op==339 then local i=0;while i<N(3)do VM.run(visual,call(h,'scale'),false);i=i+1 end end
    else error('TH16对象指令遗漏：'..op)end
    return true
end
return C
