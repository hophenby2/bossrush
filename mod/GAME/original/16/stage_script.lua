-- TH16 StageInner::run_std(40B3B0)与jump_to_label(40C040)。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local I=dofile('mod/GAME/original/16/interpolation.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local f=V.f32
local B={}
local function copy(a)local out={};for i,x in ipairs(a)do out[i]=x end;return out end
local function sky(color,begin,finish)
    return{begin,finish,bit.band(color,255),bit.band(bit.rshift(color,8),255),bit.band(bit.rshift(color,16),255),bit.band(bit.rshift(color,24),255)}
end
local function sky_interpolator()
    -- CameraSky有六个独立float分量，使用与InterpFloat3相同的逐分量运算。
    local i={dimension=6,time=T.new(),duration=0,mode=0}
    for _,name in ipairs({'initial','goal','bezier_1','bezier_2','current'})do i[name]={0,0,0,0,0,0}end
    return i
end
local function start(i,time,mode,initial,goal)
    local b1,b2=copy(i.bezier_1),copy(i.bezier_2);I.start(i,time,mode,initial,goal);i.bezier_1,i.bezier_2=b1,b2
end
function B.state(data,host)
    local s={data=data,host=assert(host),pc=1,time=T.new(),rocking_mode=0,rocking_time=T.new(),position={0,0,-600},direction={0,300,600},up={0,1,0},
        position_delta={0,0,0},rocking_1={0,0,0},rocking_2={0,0,0},fov=f(.5235987901687622),sky={0,0,0,0,0,0},overlays={},overlay_layers={},
        position_i=I.new(3),direction_i=I.new(3),up_i=I.new(3),sky_i=sky_interpolator(),draw_distance_sq=9610000,clear_word=0,
        fog_timer=T.new(),fog_kind=0,distortion_min_radius=0,distortion_radius=0,wave_angle_a=0,wave_angle_b=0}
    T.set(s.time,0);for i=1,8 do s.overlays[i]={flags_lo=0,pc=0,id=-1};s.overlay_layers[i]=0 end
    return s
end
function B.signal(s,label)
    for n,c in ipairs(s.data.commands)do
        if c[1]<0 then break end
        if c[2]==16 and c[3]==label then s.pc=n;T.set(s.time,c[1]);return true end
    end
    return false
end
function B.set_sky(s,time,mode,color,begin,finish)
    start(s.sky_i,time,mode,s.sky,sky(color,begin,finish))
end
local function command(s,c)
    local op,a,b,d,e,g=c[2],c[3],c[4],c[5],c[6],c[7]
    if op==0 then return'stop'
    elseif op==1 then s.pc=a;T.set(s.time,b);return'jump'
    elseif op==2 then
        for n,value in ipairs({a,b,d})do s.position_delta[n]=f(value-s.position[n]);s.position[n]=value end
    elseif op==4 then s.direction={a,b,d}
    elseif op==6 then s.up={a,b,d}
    elseif op==3 or op==5 or op==18 then
        local name=op==3 and'position'or op==5 and'direction'or'up';start(s[name..'_i'],a,b,s[name],{d,e,g})
    elseif op==7 then s.fov=a
    elseif op==8 then s.sky=sky(a,b,d)
    elseif op==9 then start(s.sky_i,a,b,s.sky,sky(d,e,g))
    elseif op==10 or op==11 then
        local name=op==10 and'position'or'direction';local i=s[name..'_i'];start(i,a,8,s[name],{c[8],c[9],c[10]})
        i.bezier_1,i.bezier_2={d,e,g},{c[11],c[12],c[13]}
    elseif op==12 then
        s.rocking_mode=a%256;T.reset(s.rocking_time)
        if s.rocking_mode==0 then s.rocking_1={0,0,0}elseif s.rocking_mode==2 then T.set(s.rocking_time,512)end
    elseif op==13 then s.clear_word=a
    elseif op==14 then
        assert(a>=0 and a<8,'TH16 STD叠层槽越界');local old=s.overlays[a+1]
        if b>=0 then s.overlays[a+1]=assert(s.host.new_vm,'TH16 STD叠层动画未接入')(a,b,old)
        elseif b==-2 or b==-1 then old.flags_lo=bit.band(old.flags_lo,bit.bnot(1));if b==-1 then old.pc=-1 end end
        s.overlay_layers[a+1]=d
    elseif op==16 then
    elseif op==17 then
        s.distortion_min_radius,s.distortion_radius,s.wave_angle_a,s.wave_angle_b,s.fog_kind=112,192,0,0,a;T.reset(s.fog_timer)
        s.mesh={mode=a,rows=17,columns=a==1 and 7 or 17};assert(s.host.mesh_create,'TH16 STD扭曲网格未接入')(s.mesh)
    elseif op==19 then assert(s.host.interrupt_all,'TH16 STD全体动画中断未接入')(bit.tobit(a+7))
    elseif op==20 then s.draw_distance_sq=f(a*a)
    else error('TH16 STD未知指令：'..op)end
end
function B.script(s,scale)
    scale=f(scale);local stopped=false
    for n=1,65536 do
        local c=assert(s.data.commands[s.pc],'TH16 STD离开指令边界')
        if c[1]>s.time.current then break end
        local result=command(s,c)
        if result=='stop'then stopped=true;break elseif result~='jump'then s.pc=s.pc+1 end
        assert(n<65536,'TH16 STD同帧跳转未收敛')
    end
    if not stopped then T.tick(s.time,scale)end
    for _,name in ipairs({'direction','position','sky','up'})do local i=s[name..'_i'];if i.duration~=0 then s[name]=I.step(i,scale)end end
    local mode,t=s.rocking_mode,s.rocking_time
    local period=mode==1 and 512 or(mode==2 or mode==4)and 3072 or(mode==3 or mode==7)and 2048 or mode==8 and 1024 or mode==9 and 512
    if period then
        local phase=f(f(f(t.fraction*f(math.pi))*2)/period)
        if mode==7 or mode==8 or mode==9 then phase=f(phase-f(math.pi))else phase=V.normalize(phase)end
        local sine=f(math.sin(phase))
        if mode==1 then
            local x,z=f(sine*-20),f(f(math.sin(V.normalize(f(phase*2))))*-10)
            s.rocking_1[1],s.rocking_1[3],s.up[1],s.rocking_2[1],s.rocking_2[3]=x,z,f(sine*f(-.01)),f(x*-.5),f(z*-.5)
        elseif mode==2 or mode==4 then s.up[1],s.up[3]=f(-sine),f(f(math.cos(phase))*(mode==2 and 1 or -1))
        elseif mode==3 then
            local x=f(sine*50);s.rocking_1[1],s.rocking_1[2],s.rocking_1[3]=x,x,f(f(math.sin(V.normalize(f(phase*2))))*-100)
            s.rocking_2[1],s.rocking_2[2],s.up[1]=f(-x),f(-x),f(sine*f(-.05))
        elseif mode==7 then s.rocking_1[1],s.rocking_1[3],s.up[1]=f(sine*70),f(f(math.sin(V.normalize(f(phase+phase))))*200),f(sine*f(-.1))
        else s.rocking_1[1],s.up[1]=f(sine*(mode==9 and -15 or -50)),f(sine*f(mode==9 and -.01 or -.1))end
        T.tick(t,scale);if t.current>=period then T.set(t,0)end
    end
end
return B
