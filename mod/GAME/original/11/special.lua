-- TH11六种灵击。原始StageAuxiliary/SecondarySpecial/MeshEffects实现，不共用近似炸弹。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local P=dofile('mod/GAME/original/11/player.lua')
local Q=dofile('mod/GAME/original/11/clearing.lua')
local L=dofile('mod/GAME/original/11/lasers.lua')
local M=dofile('mod/GAME/original/11/mesh.lua')
local constants=dofile('mod/GAME/original/11/player_constants.lua')
local f=V.f32
local X={}
local function event(c,name,...)return assert(c.host.event)(name,c,...)end
local function position(c)return {c.player.x,c.player.y,0}end
local function scene(c)return c.scene or assert(c.host.scene)()end
local function status(c,n)c.status={current=n,previous=n-1,fraction=f(n)}end
local function clock(t,scale)
    t.previous=t.current;t.fraction=f(t.fraction+(scale>f(.99)and scale<f(1.01)and 1 or scale))
    t.current=t.fraction<0 and math.ceil(t.fraction)or math.floor(t.fraction)
end
local function vm(c,script,origin)
    return {vm=OriginalANM.new(11,c.player.archive,script,nil,nil,c.host.animation_random),origin=origin and {unpack(origin)}or nil}
end
local function spell_state(c)
    local s=scene(c)
    if s.spell_active then
        if (s.spell_age or 0)>=60 then s.spell_bonus=0;s.spell_flags=bit.band(s.spell_flags or 1,bit.bnot(0x22))
        elseif c.special_active and c.player.selection~=5 then s.spell_flags=bit.bor(s.spell_flags or 1,0x20)end
    end
    event(c,'spell_bonus_changed')
end
local function children(root,out)
    out=out or {};out[#out+1]=root
    for _,child in ipairs(root.children)do if child.related then children(child,out)end end
    return out
end
local function child_centers(c,s)
    local result={};local rows=children(s.primary.vm)
    for _,id in ipairs(constants.special_damage_scripts)do
        for _,v in ipairs(rows)do if v.id==id then
            local p=v.position;local other=v.other_position or {0,0,0}
            result[#result+1]={f(s.origin[1]+f(p[1]+other[1])),f(s.origin[2]+f(p[2]+other[2])),radius=v.scale[2]};break
        end end
    end
    return result
end
local function clear(c,s,radius,retaliation)
    local world=scene(c)
    Q.radius(world,s.origin,radius,not world.spell_active,true,true,retaliation and function(p,angle)X.retaliate(c,p,angle)end or nil)
end
function X.retaliate(c,point,angle)
    local row=constants.retaliation;row.angle=angle;return P.spawn(c.player,row,point)
end
function X.activate(c)
    assert(not c.special_active,'TH11不能重叠启动灵击')
    local p=c.player;local s={mode=p.selection,time={current=0,previous=-1,fraction=0},secondary_time={current=0,previous=-1,fraction=0},
        origin=position(c),radius=32,growth=10,vms={}}
    c.special,c.special_active=s,true;event(c,'sound',38,p.x)
    if s.mode==0 then
        s.origin={0,224,0};event(c,'sound',49,p.x)
        s.primary=vm(c,35);s.vms={s.primary,vm(c,36)}
        p.vm=OriginalANM.new(11,p.archive,26,nil,nil,c.host.random)
        c.flags=bit.bor(c.flags,2);p.special_animation=true;p.previous_x,p.previous_y=0,0
    elseif s.mode==1 then event(c,'sound',49,p.x);s.primary=vm(c,33,s.origin);s.vms={s.primary}
    elseif s.mode==2 then
        event(c,'sound',49,p.x);s.primary=vm(c,37,s.origin);s.vms={s.primary}
        s.mesh=M.new(13,13,false,c.host.animation_random);M.reset(s.mesh,f(s.origin[1]-17),f(s.origin[2]-17),34,34)
    elseif s.mode==3 then
        s.origin[2]=f(s.origin[2]-32);s.primary=vm(c,43,s.origin);s.vms={s.primary}
        local y=f(s.origin[2]+64);s.mesh=M.new(4,math.floor((math.floor(y)+32)/32)+2,true,c.host.animation_random)
        M.reset(s.mesh,f(s.origin[1]-60),0,120,f(y+32))
        local count=s.mesh.columns
        for column=1,count do
            for row=0,3 do
                local q=s.mesh.positions[row*count+column]
                local value=f(f(assert(c.host.random):U32())/2147483648-1)
                q[1]=f(q[1]+f(value*4))
            end
            s.mesh.vertices[count+column][6]=column<count and 0xffff8080 or 0xffffffff
            s.mesh.vertices[2*count+column][6]=column<count and 0xffff8080 or 0xffffffff
        end
        status(c,120)
    elseif s.mode==4 then s.primary=vm(c,47,s.origin);s.vms={s.primary}
    elseif s.mode==5 then
        s.primary=vm(c,58,s.origin);s.vms={s.primary};c.flags=bit.bor(c.flags,4)
    end
    if s.mode~=5 then spell_state(c);event(c,'master_counter')end
end
function X.step_animations(c,scale)
    local s=c.special
    if s then
        for _,record in ipairs(s.vms)do OriginalANM.step(record.vm,scale)end
        if s.mode==2 and not s.primary.vm.finished then
            local v=s.primary.vm;v.vertex_jitter={}
            for i=1,((v.vars[10000]or 0)-1)*2 do
                v.vertex_jitter[i]={f(f(f(c.host.random:U32())/2147483648-1)*8),f(f(f(c.host.random:U32())/2147483648-1)*8)}
            end
        end
        if s.mesh then M.step_vms(s.mesh,scale)end
    end
    for i=#(c.special_effects or {}),1,-1 do
        local record=c.special_effects[i];OriginalANM.step(record.vm,scale)
        local alive=false;local function any(v)if not v.finished then alive=true end;for _,child in ipairs(v.children)do any(child)end end;any(record.vm)
        if not alive then table.remove(c.special_effects,i)end
    end
end
local function finish(c,s)
    c.special_active=false;c.special=nil;c.special_effects=c.special_effects or {}
    for _,record in ipairs(s.vms)do c.special_effects[#c.special_effects+1]=record end
    event(c,'special_end',s.mode)
end
local function square(c,s)
    s.origin=position(c);s.primary.origin=position(c)
    clear(c,s,s.radius)
    s.radius=s.primary.vm.scale[2]
    local radius=f(s.radius*1.5);local diameter=f(radius+radius+40)
    M.reset(s.mesh,f(s.origin[1]-radius-20),f(s.origin[2]-radius-20),diameter,diameter)
    for _,v in ipairs(s.mesh.vertices)do
        local dx,dy=f(v[1]-f(s.origin[1]+224)),f(v[2]-f(s.origin[2]+16));local squared=f(dx*dx+dy*dy)
        local remaining=f(radius*radius-squared)
        if remaining>=0 then
            local weight=f(remaining/(radius*radius));local magnitude=f(weight*64);local length=f(math.sqrt(squared))
            if length~=0 then dx,dy=f(dx/length),f(dy/length)else dx,dy=0,0 end
            v[1],v[2],v[6]=f(v[1]+f(dx*magnitude)),f(v[2]+f(dy*magnitude)),0xffff4040
        else v[6]=0x00ffffff end
    end
end
function X.update(c,scale)
    local s=c.special;if not s then return end;scale=f(scale or 1)
    local ended=s.primary.vm.finished;local mode=s.mode
    if mode==0 then
        if ended then
            c.player.vm=OriginalANM.new(11,c.player.archive,0,nil,nil,c.host.random)
            c.flags=bit.band(c.flags,bit.bnot(2));c.player.special_animation=false;c.player.previous_x,c.player.previous_y=0,0;status(c,40)
        elseif s.time.current>=180 then
            if s.time.current==180 then event(c,'sound',38,c.player.x);event(c,'special_pulse');c.special_region(c,s.origin[1],s.origin[2],32,10,30,50)end
            clear(c,s,s.radius);s.radius=f(s.radius+s.growth)
        end
    elseif mode==1 then
        status(c,40)
        if not ended then
            clear(c,s,96,true)
            if s.time.current>=200 then
                if s.time.current==200 then event(c,'sound',38,c.player.x);event(c,'special_pulse');OriginalANM.signal(s.primary.vm,1)end
                s.radius=f(s.radius+s.growth)
            end
        end
    elseif mode==2 then status(c,40);if not ended then square(c,s)end
    elseif mode==3 and not ended then
        if s.time.current>90 then OriginalANM.signal(s.primary.vm,1);s.mesh=nil;ended=true
        else
            local count=s.mesh.columns
            for column=1,count-1 do for row=1,2 do
                local i=row*count+column;local offset=f((c.host.random:U32()/2147483648-1)*8)
                s.mesh.vertices[i][1]=f(s.mesh.positions[i][1]+offset)
            end end
            clear(c,s,48);Q.band(scene(c),s.origin,32,not scene(c).spell_active)
            L.clear_rectangle(scene(c).lasers,{s.origin[1],f(s.origin[2]-224),0},32,448,scene(c).spell_active and 0 or 1,true)
        end
    elseif mode==4 then
        status(c,40)
        if not ended then
            if s.time.current%10==0 and s.time.current<50 and s.time.current>1 then event(c,'sound',38,s.origin[1])end
            for _,point in ipairs(child_centers(c,s))do
                Q.radius(scene(c),point,point.radius,not scene(c).spell_active,true,true)
            end
            s.radius=s.primary.vm.scale[2]
        end
    elseif mode==5 then
        local fade=s.secondary_time.current;local age=s.time.current;local shade
        if fade>1 then shade=math.floor(fade*96/30)+32
        elseif age>=890 then shade=math.floor((age*3-2670)*32/30)+32
        elseif age<30 then shade=128-math.floor(age*96/30)else shade=32 end
        scene(c).stage_tint=0xff000000+shade*0x10101
        if ended then
            c.flags=bit.band(c.flags,bit.bnot(4));event(c,'sound',51,c.player.x);event(c,'stage_effect_reset',10);c.player.option_count=-1;P.reset_options(c.player)
        else
            s.origin=position(c);s.primary.origin=position(c)
            if bit.band(c.flags,4)==0 or c.mode==4 or c.mode==2 then
                spell_state(c);event(c,'master_counter');c.mode=1
                if s.secondary_time.current==0 then
                    s.secondary_time={current=1,previous=0,fraction=1};event(c,'sound',38,c.player.x)
                    c.special_region(c,s.origin[1],s.origin[2],32,20,30,75)
                end
            end
            if s.secondary_time.current>0 then
                c.flags=bit.band(c.flags,bit.bnot(4));OriginalANM.signal(s.primary.vm,1);clear(c,s,s.radius);s.radius=f(s.radius+s.growth)
                clock(s.secondary_time,scale);status(c,40)
                if s.secondary_time.current>30 then s.primary.vm.visible=false;s.primary.vm.finished=true;ended=true end
            end
        end
    end
    if ended then finish(c,s)else clock(s.time,scale)end
end
function X.damage(c,x,y,width,height)
    local s=c.special;if not s then return 0 end
    local dx,dy=f(x-s.origin[1]),f(y-s.origin[2]);local squared=f(dx*dx+dy*dy)
    if s.mode==2 then return squared<f(s.radius*s.radius)and 17 or 0
    elseif s.mode==3 then
        if squared<2304 then return 50 end
        if x+width*.5<s.origin[1]-16 or y+height*.5<s.origin[2]-448 or x-width*.5>s.origin[1]+16 or y-height*.5>s.origin[2]then return 0 end
        return 8
    elseif s.mode==4 then
        local damage=0
        for _,point in ipairs(child_centers(c,s))do local xx,yy=f(x-point[1]),f(y-point[2]);if f(xx*xx+yy*yy)<f(point.radius*point.radius)then damage=damage+20 end end
        return damage
    end
    return 0
end
function X.draw(c)
    if c.special_capture then
        PopRenderTarget();SetViewMode('world')
        local texture=c.special_capture;c.special_capture=nil
        local function vertex(x,y)local u,v=WorldToScreen(x,y);return{x,y,0,u,v,Color(0xffffffff)}end
        RenderTexture(texture,'',vertex(-192,224),vertex(192,224),vertex(192,-224),vertex(-192,-224))
        if c.special and c.special.mesh and c.special.mesh.vertices then M.draw(c.special.mesh,texture)end
    end
    local function draw(record)local p=record.origin;OriginalANM.draw(record.vm,p and p[1]or -224,p and 224-p[2]or 240)end
    for _,record in ipairs(c.special and c.special.vms or {})do draw(record)end
    for _,record in ipairs(c.special_effects or {})do draw(record)end
end
function X.capture(c)
    if not c.special or not c.special.mesh or not c.special.mesh.vertices then return end
    local target='original11_special_capture'
    if not CheckRes('tex',target)then CreateRenderTarget(target)end
    PushRenderTarget(target);RenderClear(Color(0));c.special_capture=target
end
function X.bind(c,region)
    c.special_region=region;c.host.special_apply=X.activate;c.host.special_damage=X.damage
end
return X
