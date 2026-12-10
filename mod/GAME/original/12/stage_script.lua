-- TH12 StageSceneScript.cpp：保留第三条up插值、独立振荡器和原始STD时钟。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local T=dofile('mod/GAME/original/11/tween.lua')
local f=V.f32
local B={}
local function fog(color,start,finish)return{bit.band(color,255),bit.band(bit.rshift(color,8),255),bit.band(bit.rshift(color,16),255),bit.band(bit.rshift(color,24),255),start,finish}end
local function tick(t,scale)
    t.previous=t.current
    if scale>f(.99)and scale<f(1.01)then t.current=t.current+1;t.fraction=f(t.fraction+1)
    else t.fraction=f(t.fraction+scale);t.current=t.fraction<0 and math.ceil(t.fraction)or math.floor(t.fraction)end
end
local function command(s,c)
    local op,a,b,d,e,g=c[2],c[3],c[4],c[5],c[6],c[7]
    if op==0 then return 'halt'
    elseif op==1 then s.pc=a;s.time={previous=b-1,current=b,fraction=f(b)};return 'jump'
    elseif op==2 then
        local old=s.position;s.position={a,b,d};s.update_offset={f(a-old[1]),f(b-old[2]),f(d-old[3])}
    elseif op==4 then s.direction={a,b,d}
    elseif op==3 or op==5 or op==18 then
        local key=op==3 and'position'or op==5 and'direction'or'up';s.tweens[key]=T.new(s[key],{d,e,g},a,b)
    elseif op==6 then s.up={a,b,d}
    elseif op==7 then s.fov={a}
    elseif op==8 then s.raw_fog=fog(a,b,d)
    elseif op==9 then s.tweens.raw_fog=T.new(s.raw_fog,fog(d,e,g),a,b)
    elseif op==10 or op==11 then
        local key=op==10 and'position'or'direction'
        s.tweens[key]=T.new(s[key],{c[8],c[9],c[10]},a,8,{d,e,g},{c[11],c[12],c[13]})
    elseif op==12 then s.oscillator=a;s.oscillator_time={previous=-1,current=0,fraction=0};if a==0 then s.eyeOffset={0,0,0}end
    elseif op==13 then s.clear_word=a
    elseif op==14 then
        assert(a>=0 and a<8,'TH12 STD叠层槽越界')
        if b>=0 then s.overlays[a+1]=assert(s.host.new_vm,'TH12 STD动画未接入')(b)
        elseif s.overlays[a+1]then s.overlays[a+1].visible=false end
    elseif op==16 then -- Seek标签在普通执行时是原始default分支。
    elseif op==17 then
        s.mesh={mode=a,minimum=112,radius=192,phase_x=0,phase_y=0,rows=17,columns=a==1 and 7 or 17}
        assert(s.host.mesh_create,'TH12 STD扭曲网格未接入')(s.mesh)
    else error('TH12 STD未实现指令：'..op)end
end
function B.state(data,host)
    return{data=data,host=assert(host),pc=1,time={previous=-1,current=0,fraction=0},tweens={},overlays={},modern=true,
        position={0,0,-600},direction={0,300,600},up={0,1,0},eyeOffset={0,0,0},offset={0,0,0},update_offset={0,0,0},
        fov={f(.5235987901687622)},raw_fog={0,0,0,0,0,0},fog={0,0,0,0,0,0},oscillator=0,oscillator_time={previous=-1,current=0,fraction=0}}
end
function B.signal(s,marker)
    for i,c in ipairs(s.data.commands)do
        if c[1]<0 then break end
        if c[2]==16 and c[3]==marker then
            local next=assert(s.data.commands[i+1]);s.pc=i+1;s.time={previous=next[1]-1,current=next[1],fraction=f(next[1])};return true
        end
    end
    return false
end
function B.script(s,scale)
    scale=f(scale or 1);local halted=false
    for n=1,8192 do
        local c=s.data.commands[s.pc];if not c or c[1]>s.time.current then break end
        local result=command(s,c);if result=='halt'then halted=true;break end
        if result~='jump'then s.pc=s.pc+1 end;assert(n<8192,'TH12 STD同帧跳转未收敛')
    end
    if not halted then tick(s.time,scale)end
    for _,key in ipairs({'direction','position','raw_fog','up'})do local t=s.tweens[key];if t and t.duration~=0 then s[key]=T.step(t,scale)end end
    local mode,t=s.oscillator,s.oscillator_time
    if mode==1 or mode==2 or mode==5 or mode==6 or mode==7 then
        local period=(mode==2 or mode==5)and 2048 or mode==6 and 1024 or 512
        local phase=f(t.fraction*f(math.pi)*2/period-((mode==1 or mode==2)and 0 or f(math.pi)))
        if mode==1 or mode==2 then phase=V.normalize(phase)end
        local value=f((mode==1 and math.cos or math.sin)(phase))
        if mode==1 then s.eyeOffset[1],s.up[1]=f(-50*(value-1)),f((value-1)*-f(.1))
        elseif mode==2 or mode==5 then
            s.eyeOffset[1]=f(value*(mode==2 and 50 or 70));s.eyeOffset[3]=f(f(math.sin(V.normalize(f(phase+phase))))*(mode==2 and 50 or 200))
            s.up[1]=f(-value*f(mode==2 and .05 or .1))
        else s.eyeOffset[1]=f(value*(mode==7 and -15 or -50));s.up[1]=f(-value*f(mode==7 and .01 or .1))end
        tick(t,scale);if t.current>=period then t.previous,t.current,t.fraction=-1,0,0 end
    end
    local q=s.raw_fog;s.fog={math.floor(q[3])%256,math.floor(q[2])%256,math.floor(q[1])%256,math.floor(q[4])%256,q[5],q[6]}
end
return B
