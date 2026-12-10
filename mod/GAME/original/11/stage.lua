-- TH11 StageScript.cpp/StageScriptSeek.cpp/StageUpdate.cpp；原作STD时钟与三维舞台。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local T=dofile('mod/GAME/original/11/tween.lua')
local M=dofile('mod/GAME/original/11/mesh.lua')
local f=V.f32
local B={}
local function copy(v)local r={};for i,n in ipairs(v)do r[i]=n end;return r end
local function fog(color,start,finish)
    return {bit.band(color,255),bit.band(bit.rshift(color,8),255),bit.band(bit.rshift(color,16),255),bit.band(bit.rshift(color,24),255),start,finish}
end
local function advance(t,scale)
    if scale>f(.99)and scale<f(1.01)then t.current=t.current+1;t.fraction=f(t.fraction+1)
    else t.fraction=f(t.fraction+scale);t.current=t.fraction<0 and math.ceil(t.fraction)or math.floor(t.fraction)end
end
local function command(s,c)
    local op,a,b,d,e,g=c[2],c[3],c[4],c[5],c[6],c[7]
    if op==0 then return 'halt'
    elseif op==1 then s.pc=c[3];s.time.current,s.time.fraction=c[4],f(c[4]);return 'jump'
    elseif op==2 then s.position={a,b,d}
    elseif op==4 then s.direction={a,b,d}
    elseif op==3 or op==5 then
        local key=op==3 and 'position'or 'direction'
        s.tweens[key]=T.new(s[key],{d,e,g},a,b)
    elseif op==6 then s.up={a,b,d}
    elseif op==7 then s.fov={a}
    elseif op==8 then s.raw_fog=fog(a,b,d)
    elseif op==9 then s.tweens.raw_fog=T.new(s.raw_fog,fog(d,e,g),a,b)
    elseif op==10 or op==11 then
        local key=op==10 and 'position'or 'direction'
        s.tweens[key]=T.new(s[key],{c[8],c[9],c[10]},a,8,{d,e,g},{c[11],c[12],c[13]})
    elseif op==12 then
        s.oscillator=a;s.oscillator_time={current=0,fraction=0}
        if a==0 then s.eyeOffset={0,0,0};s.up={0,1,0}end
    elseif op==13 then s.clear_word=a
    elseif op==14 then
        assert(a>=0 and a<8,'TH11 STD叠层槽越界')
        if b>=0 then s.overlays[a+1]=s.new_vm(b)
        elseif s.overlays[a+1]then s.overlays[a+1].visible=false end
    elseif op==16 then -- Seek标签在普通执行中不改变状态。
    elseif op==17 then
        s.mesh={mode=a,minimum=112,radius=192,phase_x=0,phase_y=0,rows=17,columns=a==1 and 25 or 17}
        if s.host.mesh_create then s.host.mesh_create(s.mesh)end
    else error('TH11 STD缺少原作指令：'..op)end
end
function B.signal(s,marker)
    for i,c in ipairs(s.data.commands)do
        if c[1]<0 then break end
        if c[2]==16 and c[3]==marker then
            local next=assert(s.data.commands[i+1],'TH11 STD标记后没有指令')
            s.pc=i+1;s.time={current=next[1],fraction=f(next[1])};return true
        end
    end
    return false
end
function B.script(s,scale)
    scale=f(scale or 1);local halted=false
    for budget=1,8192 do
        local c=s.data.commands[s.pc]
        if not c or c[1]>s.time.current then break end
        local result=command(s,c)
        if result=='halt'then halted=true;break end
        if result~='jump'then s.pc=s.pc+1 end
        assert(budget<8192,'TH11 STD同帧跳转没有收敛')
    end
    if not halted then advance(s.time,scale)end
    for key,t in pairs(s.tweens)do if t.duration~=0 then s[key]=T.step(t,scale)end end
    local mode=s.oscillator
    if mode==1 or mode==5 or mode==6 or mode==7 then
        local period=mode==5 and 2048 or mode==6 and 1024 or 512
        local angle=f(s.oscillator_time.fraction*f(math.pi)*2/period-f(math.pi));local value=f(math.sin(angle))
        s.eyeOffset[1]=f(value*(mode==5 and 70 or mode==7 and -15 or -50))
        s.up[1]=f(-value*f(mode==7 and .01 or .1))
        if mode==5 then s.eyeOffset[3]=f(f(math.sin(V.normalize(f(angle+angle))))*200)end
        advance(s.oscillator_time,scale)
        if s.oscillator_time.current>=period then s.oscillator_time={current=0,fraction=0}end
    end
    -- D3DCOLOR强制转byte只影响打包值，雾插值仍使用未量化的channel浮点。
    local q=s.raw_fog;s.fog={math.floor(q[3])%256,math.floor(q[2])%256,math.floor(q[1])%256,math.floor(q[4])%256,q[5],q[6]}
end
function B.state(data,host)
    return {data=data,host=assert(host),pc=1,time={current=0,fraction=0},tweens={},overlays={},
        position={0,0,-600},direction={0,300,600},up={0,1,0},eyeOffset={0,0,0},offset={0,0,0},
        fov={f(.5235987901687622)},raw_fog={0,0,0,0,0,0},fog={0,0,0,0,0,0},oscillator=0,
        oscillator_time={current=0,fraction=0},modern=true}
end
function B.new(file,host)
    local data=dofile('mod/GAME/original/11/std/'..file..'.lua');local s=B.state(data,host)
    s.models,s.instances={},{}
    s.new_vm=function(id)return OriginalANM.new(11,data.archive,id,nil,nil,assert(host.random))end
    s.host.mesh_create=function(mesh)
        local created=M.new(mesh.rows,mesh.columns,false,host.random);mesh.vms=created.vms
    end
    for _,model in ipairs(data.objects)do
        local row={source=model,vms={},radius=math.sqrt(model.bounds[4]^2+model.bounds[5]^2+model.bounds[6]^2)/2}
        for _,q in ipairs(model.quads)do row.vms[#row.vms+1]=s.new_vm(q.script or q[1])end
        s.models[#s.models+1]=row
    end
    for i,row in ipairs(data.instances)do local entry=copy(row);entry.source_order=i;s.instances[i]=entry end
    table.sort(s.instances,function(a,b)local x,y=s.models[a[1]].source.layer,s.models[b[1]].source.layer;return x==y and a.source_order<b.source_order or x<y end)
    return s
end
function B.update(s,scale)
    scale=scale or 1
    for _,row in ipairs(s.models)do for _,vm in ipairs(row.vms)do OriginalANM.step(vm,scale)end end
    B.script(s,scale)
    for _,vm in pairs(s.overlays)do OriginalANM.step(vm,scale)end
    if s.mesh then M.stage(s.mesh,assert(s.host.random32));M.step_vms(s.mesh,scale)end
end
function B.render(s)
    if not B.geometry then B.geometry=dofile('mod/sequence_background.lua')end
    if not s.mesh or not s.mesh.vertices then B.geometry.render(s);return end
    local target='original11_stage_capture'
    if not CheckRes('tex',target)then CreateRenderTarget(target)end
    PushRenderTarget(target);RenderClear(Color(0));B.geometry.render(s);PopRenderTarget()
    SetViewMode('world')
    local function vertex(x,y)local u,v=WorldToScreen(x,y);return{x,y,0,u,v,Color(0xffffffff)}end
    RenderTexture(target,'',vertex(-192,224),vertex(192,224),vertex(192,-224),vertex(-192,-224))
    M.draw(s.mesh,target)
end
return B
