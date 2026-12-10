-- 原作 ANM 播放器：保留源精灵矩形和时间轴，坐标到绘制时才从向下的 Y 轴转换。
-- 指令编号来自各作 AnmManager；不能把永夜抄的旧编号当作文花帖的新编号。
OriginalANM = {}
local A = OriginalANM
local rad, floor, min, max = math.pi/180, math.floor, math.min, math.max
local cache = {}
local resource_scope,resource_epoch=nil,0
local resource_timer=-1
local resource_generation
local draw_sequence=0
local op6 = { [0]='delete','sprite','scale','alpha','packed_color','jump','nop','flipx','flipy',
    'rotation','omega','growth','fade','additive','normal','static','sprite_random','position',
    'position_linear','position_decel','position_decel4','stop','interrupt','anchor','stop_hide',
    'position_mode','follow','add_u','add_v','visible','scale_linear','zwrite' }
local op8 = { [0]='nop','delete','static','sprite','jump','jump_dec','position','scale','alpha','color',
    'flipx','flipy','rotation','omega','growth','fade','additive_value','position_linear','position_decel',
    'position_decel4','stop','interrupt','anchor','stop_hide','position_mode','follow','add_u','add_v',
    'visible','scale_linear','zwrite','camera','position_time','color_time','alpha_time','rotation_time',
    'scale_time','iset','fset','iadd','fadd','isub','fsub','imul','fmul','idiv','fdiv','imod','fmod',
    'iset_add','fset_add','iset_sub','fset_sub','iset_mul','fset_mul','iset_div','fset_div','iset_mod',
    'fset_mod','irandom','frandom','sin','cos','tan','acos','atan','normalize','ijeq','fjeq','ijne','fjne',
    'ijlt','fjlt','ijle','fjle','ijgt','fjgt','ijge','fjge','wait','u_speed','v_speed','blend',
    'drawmode','color2','alpha2','color2_time','alpha2_time','secondary','return' }
local op95 = { [0]='nop','delete','static','sprite','jump','jump_dec','iset','fset','iadd','fadd',
    'isub','fsub','imul','fmul','idiv','fdiv','imod','fmod','iset_add','fset_add','iset_sub','fset_sub',
    'iset_mul','fset_mul','iset_div','fset_div','iset_mod','fset_mod','ijeq','fjeq','ijne','fjne','ijlt',
    'fjlt','ijle','fjle','ijgt','fjgt','ijge','fjge','irandom','frandom','sin','cos','tan','acos','atan',
    'normalize','position','rotation','scale','alpha','color','omega','growth','fade','position_time',
    'color_time','alpha_time','rotation_time','scale_time','flipx','flipy','stop','interrupt','anchor_state',
    'blend','drawmode','render_byte','stop_hide','u_speed','v_speed','visible','zwrite','flag13','wait',
    'color2','alpha2','color2_time','alpha2_time','secondary','return','flag27','commit_position',
    'vertices','flag28','unit_speed','alternate_rng' }
op95[88],op95[89],op95[90],op95[91],op95[92]='child','point_filter','child','child','child'
local op11={}
for id,name in pairs(op95) do op11[id]=name end
op11[95],op11[100],op11[101],op11[102]='child','position_bezier','ring_vertices','sprite_random'
op11[96],op11[97]='child_position','child_position'
op11[93],op11[94]='u_speed_time','v_speed_time'
local op12={};for id,name in pairs(op11)do op12[id]=name end
op12[98],op12[99]='frame_uv','frame_uv_auto'
op12[103],op12[104],op12[105]='primitive14','primitive15','primitive16'
op12[106],op12[107]='secondary_scale','secondary_scale_time'
op12[108],op12[109],op12[110]='primitive18','primitive19','primitive20'
local geometry12,generated12,tween12,sprite12
local f12,bit12
local function is11or12(v)return v.data.game==11 or v.data.game==12 end
function A.load(game, archive)
    local key=game..'/'..archive
    if cache[key] then return cache[key] end
    local data=assert(dofile('mod/GAME/original/'..key..'.lua'))
    data.key=key
    for id,s in pairs(data.sprites) do
        local tex='original/'..key..'/'..s[1]
        s.img='original/'..key..'/sprite'..id
        s.tex=tex
        s.path='Resources/Original/'..game..'/'..archive..'_'..s[1]..'.png'
        s.texture_size=data.texture_sizes and data.texture_sizes[s[1]]
        -- 妖妖梦大玉下方紧贴图标，采样限制到边缘像素中心，几何尺寸仍取原64×64。
        if game==7 and archive=='etama' and id>=168 and id<=171 then s.uv_inset=.5 end
    end
    local ops=game==6 and op6 or ((game==7 or game==8) and op8 or game==11 and op11 or game==12 and op12 or op95)
    for _,script in pairs(data.scripts) do
        script.interrupts={}
        for i,c in ipairs(script) do
            c.op=c[2]==-1 and 'delete' or assert(ops[c[2]],'未支持的原作ANM指令 '..key..':'..c[2])
            if game==7 and c[2]==9 then c.op='packed_color' end
            if game==7 and c[2]==33 then c.op='packed_color_time' end
            if c.op=='interrupt' then script.interrupts[c[3]]=i+1 end
        end
    end
    cache[key]=data
    return data
end
local function vector(...) return {...} end
local function set_vector(v,key,a,b,c)
    local t=v[key]
    if v.data and v.data.game==12 then
        if type(a)=='number'then a=f12(a)end;if type(b)=='number'then b=f12(b)end;if type(c)=='number'then c=f12(c)end
    end
    t[1],t[2],t[3]=a,b,c
end
local function interp(v,key,duration,mode,...)
    if duration<=0 then v.interps[key]=nil;return end
    local source=v[key]
    -- 同属性的新指令接管旧插值；复用已被接管的记录，仍从当前值开始，不延续旧控制点。
    local p=v.interps[key] or {from={},target={}}
    local from,target=p.from,p.target
    local count=0
    for i,n in ipairs(source) do from[i]=n;count=i end
    for i=count+1,#from do from[i]=nil end
    for k in pairs(target) do target[k]=nil end
    for i=1,select('#',...) do target[i]=select(i,...) end
    p.time,p.duration,p.mode,p.controls,p.native=0,duration,mode,nil,nil
    v.interps[key]=p
end
local function value(v,a)
    if type(a)~='table' then return a end
    local id=a.var
    local ran=v.random or ran
    if is11or12(v) or v.original_spirit then
        if id==10010 then return ran:Float(-math.pi,math.pi) end
        if id==10011 then return ran:Float(0,1) end
        if id==10012 then return ran:Float(-1,1) end
        if id==10022 then return v.data.game==12 and ran:U32()or ran:Int(0,2147483647) end
        if v.data.game==12 then
            if id>=10023 and id<=10025 then return v.rotation[id-10022]end
            if id>=10016 and id<=10021 then return assert(v.global_read,'TH12动画场景全局未接入')(id)end
        end
    end
    if id==10010 then return ran:Float(0,1) end
    if id==10011 then return ran:Float(-1,1) end
    if id==10012 then return ran:Float(-math.pi,math.pi) end
    if id>=10013 and id<=10015 then return v.position[id-10012] end
    if v.data.game==12 and(id<10000 or id>10009)then return v.vars[id]or id end
    return v.vars[id] or 0
end
local function put(v,a,n)
    assert(type(a)=='table' and a.var,'ANM变量目标缺失')
    if v.data.game==12 and a.var>=10013 and a.var<=10015 then v.position[a.var-10012]=n
    elseif v.data.game==12 and a.var>=10023 and a.var<=10025 then v.rotation[a.var-10022]=n
    else v.vars[a.var]=n end
end
local function jump(v,pc,time)
    v.pc=pc;v.time=time or v.script[pc][1]
end
function A.interrupt(v,id)
    local pc=v.script.interrupts[id] or v.script.interrupts[-1]
    if not pc then return false end
    v.return_pc,v.return_time=v.pc,v.time
    jump(v,pc,v.data.game==12 and v.script[pc-1][1]or nil)
    v.stopped=false;v.visible=true;v.finished=false
    return true
end
-- TH11的SignalSecondaryAnimationEvent同时向原生related表发布事件；无关子节点独立存活。
function A.signal(v,id)
    local result
    if v.data.game==12 then
        -- SignalSecondaryAnimationEvent只覆写short事件字；ExecuteAnimationVm下一次更新才保存返回点。
        -- 同帧收到3、2时只处理最后的2，不能把两个立即中断相互嵌套。
        v.pending_event=bit12.arshift(bit12.lshift(id,16),16);result=true
    else result=A.interrupt(v,id)end
    for _,child in ipairs(v.children)do if child.related then A.signal(child,id)end end
    return result
end
local function execute(v)
    local script=v.script
    local ran=v.random or ran
    for budget=1,8192 do
        local c=script[v.pc]
        if not c or c[1]>floor(v.time) then return end
        local op=c.op
        local a,b,d,e,f=value(v,c[3]),value(v,c[4]),value(v,c[5]),value(v,c[6]),value(v,c[7])
        v.pc=v.pc+1
        if op=='delete' then v.visible=false;v.finished=true;return
        elseif op=='static' then v.finished=true;return
        elseif op=='sprite' then
            v.sprite=v.sprite_resolver and v.sprite_resolver(a)or a+v.sprite_base;v.sprite_data=nil
            -- TH12 BindSprite的负索引绑定ascii.anm/264；VM仍保留原脚本档案。
            if v.data.game==12 and v.sprite<0 then v.sprite,v.sprite_data=264,A.load(12,'ascii')end
            v.visible=true
        elseif op=='sprite_random' then
            local id=a+(v.data.game==12 and v.text_random or ran):Int(0,b-1);v.sprite=v.sprite_resolver and v.sprite_resolver(id)or id;v.sprite_data=nil
            if v.data.game==12 and v.sprite<0 then v.sprite,v.sprite_data=264,A.load(12,'ascii')end
            v.visible=true
        elseif op=='jump' then jump(v,a,b)
        elseif op=='jump_dec' then
            put(v,c[3],a-1);if a>1 then jump(v,b,d) end
        elseif op=='stop' or op=='stop_hide' then
            v.pc=v.pc-1;v.stopped=true
            if op=='stop_hide' then v.visible=false end
            return
        elseif op=='return' then jump(v,v.return_pc,v.return_time)
        elseif op=='visible' then v.visible=a~=0
        elseif op=='position' then set_vector(v,'position',a,b,d)
        elseif op=='rotation' then set_vector(v,'rotation',a,b,d)
        elseif op=='omega' then set_vector(v,'omega',a,b,d)
        elseif op=='growth' then set_vector(v,'growth',a,b)
        elseif op=='scale' then set_vector(v,'scale',a,b)
        elseif op=='alpha' then set_vector(v,'alpha',a%256)
        elseif op=='color' then set_vector(v,'color',a%256,b%256,d%256)
        elseif op=='packed_color' then set_vector(v,'color',floor(a/65536)%256,floor(a/256)%256,a%256)
        elseif op=='alpha2' then set_vector(v,'alpha2',a%256)
        elseif op=='color2' then set_vector(v,'color2',a%256,b%256,d%256)
        elseif op=='flipx' then v.scale[1]=-v.scale[1]
        elseif op=='flipy' then v.scale[2]=-v.scale[2]
        elseif op=='blend' or op=='additive_value' then v.blend=a~=0 and 'mul+add' or ''
        elseif op=='additive' then v.blend='mul+add'
        elseif op=='normal' then v.blend=''
        elseif op=='follow' then v.follow=a~=0
        elseif op=='position_mode' then v.position_mode=a
        elseif op=='zwrite' then v.zwrite_disabled=a~=0
        elseif op=='flag27' then v.follow=a~=0
        elseif op=='anchor' then v.anchor=1
        elseif op=='anchor_state' then v.anchor_x=a;v.anchor_y=b
        elseif op=='drawmode' then
            v.drawmode=a
            if v.data.game==12 and a==10 then generated12=generated12 or dofile('mod/GAME/original/12/anm_generated.lua');v.generated_blob=generated12.new(v)end
        elseif op=='render_byte' and (is11or12(v) or v.original_spirit) then
            -- TH11的68写VM.persistent020，是原作全局绘制层号，不是可忽略的装饰字节。
            v.render_layer=a
        elseif op=='secondary' then v.secondary=a~=0
        elseif op=='alternate_rng' and v.data.game==12 then v.random=a~=0 and v.primary_random or v.text_random;ran=v.random
        elseif op=='child' or op=='child_position' then
            local context=v.native_context
            if v.data.game==12 and context then
                local childContext={};for key,n in pairs(context)do childContext[key]=n end
                childContext.dynamic,childContext.default_layer=true,v.render_layer
                childContext.register=context.register_children or context.register
                if v.native_origin then childContext.origin={unpack(v.native_origin)}end
                context=childContext
            end
            local child=A.new(v.data.game,v.data.archive,a,nil,nil,v.random,v.original_spirit,context)
            if is11or12(v) and child.render_layer==nil then child.render_layer=v.render_layer end
            if is11or12(v) then
                child.related=c[2]~=95 and c[2]~=97
                child.other_position=op=='child_position' and vector(b,d,0)or vector(unpack(v.position))
                if v.data.game==12 then
                    if child.related then child.parent=v;child.other_position=op=='child_position'and vector(b,d,0)or nil
                    else child.rotation={unpack(v.rotation)}end
                end
            end
            v.children[#v.children+1]=child
        elseif op=='add_u' then v.u=(v.u+a)%1
        elseif op=='add_v' then v.v=(v.v+a)%1
        elseif op=='u_speed' then v.us=v.data.game==12 and f12(a)or a
        elseif op=='v_speed' then v.vs=v.data.game==12 and f12(a)or a
        elseif op=='u_speed_time' or op=='v_speed_time' then
            local key=op=='u_speed_time'and 'u_velocity'or 'v_velocity'
            if a==0 then v.interps[key]=nil
            else
                v[key]={op=='u_speed_time'and v.us or v.vs}
                interp(v,key,a,b,d)
            end
        elseif op=='unit_speed' then v.unit_speed=a~=0
        elseif op=='position_time' then interp(v,'position',a,b,d,e,f)
        elseif op=='position_bezier' then
            interp(v,'position',a,8,value(v,c[7]),value(v,c[8]),value(v,c[9]))
            v.interps.position.controls={vector(b,d,e),vector(value(v,c[10]),value(v,c[11]),value(v,c[12]))}
        elseif op=='vertices' and (v.data.game==10 or is11or12(v)) then v.generated_ring=a;v.drawmode=9
        elseif op=='ring_vertices' then v.ring_vertices=a;if v.data.game==12 then v.drawmode=13 end
        elseif op=='secondary_scale' then v.scale2=vector(a,b)
        elseif op=='secondary_scale_time' then interp(v,'scale2',a,b,d,e)
        elseif op:sub(1,9)=='primitive' then
            v.drawmode=assert(tonumber(op:sub(10)));v.primitive_width=a
            if v.drawmode==15 or v.drawmode==16 then v.vars[10000]=b else v.primitive_height=b end
            v.visible=true
        elseif op=='frame_uv' or op=='frame_uv_auto' then
            -- 98/99用于从实际屏幕四角取得UV，由本作场景绑定相机后计算。
            assert(v.frame_uv,'TH12动画屏幕UV计算未接入')(v,op=='frame_uv_auto'and a~=0 or nil)
        elseif op=='rotation_time' then interp(v,'rotation',a,b,d,e,f)
        elseif op=='scale_time' then interp(v,'scale',a,b,d,e)
        elseif op=='color_time' then interp(v,'color',a,b,d,e,f)
        elseif op=='packed_color_time' then interp(v,'color',a,b,d%256,floor(d/256)%256,floor(d/65536)%256)
        elseif op=='alpha_time' then interp(v,'alpha',a,b,d)
        elseif op=='color2_time' then interp(v,'color2',a,b,d,e,f)
        elseif op=='alpha2_time' then interp(v,'alpha2',a,b,d)
        elseif op=='position_linear' or op=='position_decel' or op=='position_decel4' then
            interp(v,'position',e,op=='position_linear' and 0 or op=='position_decel' and 4 or 6,a,b,d)
        elseif op=='fade' then interp(v,'alpha',b,0,a)
        elseif op=='scale_linear' then interp(v,'scale',d,0,a,b)
        elseif op=='wait' then
            v.wait=v.wait or a
            if v.wait>0 then v.wait=v.wait-1;v.pc=v.pc-1;return else v.wait=nil end
        elseif op=='iset' or op=='fset' then put(v,c[3],b)
        elseif op=='irandom' or op=='frandom' then
            local source=v.data.game==12 and v.text_random or ran
            put(v,c[3],op=='irandom' and source:Int(0,b-1)or source:Float(0,b))
        elseif op=='sin' or op=='cos' or op=='tan' or op=='acos' or op=='atan' then put(v,c[3],math[op](b))
        elseif op=='normalize' then put(v,c[3],(a+math.pi)%(2*math.pi)-math.pi)
        elseif op:sub(2,2)=='j' then
            local cmp=op:sub(3)
            if (cmp=='eq' and a==b) or (cmp=='ne' and a~=b) or (cmp=='lt' and a<b)
                or (cmp=='le' and a<=b) or (cmp=='gt' and a>b) or (cmp=='ge' and a>=b) then jump(v,d,e) end
        elseif op:sub(1,1)=='i' or op:sub(1,1)=='f' then
            local arithmetic=op:sub(2);local x,y=a,b
            if arithmetic:sub(1,4)=='set_' then arithmetic=arithmetic:sub(5);x,y=b,d end
            local n
            if arithmetic=='add' then n=x+y elseif arithmetic=='sub' then n=x-y
            elseif arithmetic=='mul' then n=x*y elseif arithmetic=='div' then n=x/y
            elseif arithmetic=='mod' then n=v.data.game==12 and math.fmod(x,y)or x%y end
            if n then
                if op:sub(1,1)=='i' then n=n<0 and math.ceil(n) or floor(n) end
                if v.data.game==12 then
                    if op:sub(1,1)=='i'then n=bit12.tobit(n)else n=f12(n)end
                end
                put(v,c[3],n)
            end
        end
    end
    error('原作ANM同帧指令未收敛：'..v.data.key..'/'..v.id)
end
function A.step(v,dt)
    -- 455630在执行指令前保存倍率；86切换单位速度要到下次更新才改变本VM的步长。
    if v.data.game==12 then
        local context=v.native_context
        dt=v.unit_speed and 1 or(dt or(context and context.scale and context.scale())or 1)
        dt=f12(dt)
    end
    if v.generated_blob and not(v.native_context and v.native_context.register)then generated12.update(v)end
    if v.children[1] and not(v.data.game==12 and v.native_context and(v.native_context.register or v.native_context.register_children))then
        for _,child in ipairs(v.children) do A.step(child,dt) end
        if is11or12(v) then
            for i=#v.children,1,-1 do
                local child=v.children[i]
                if child.finished and not child.visible then table.remove(v.children,i) end
            end
        end
    end
    if v.finished then return end
    local event_without_handler=false
    if v.data.game==12 and v.pending_event and v.pending_event~=0 then
        local id=v.pending_event;v.pending_event=nil
        event_without_handler=not A.interrupt(v,id)
        if event_without_handler then v.stopped=false end
    end
    if not v.stopped and not event_without_handler then execute(v) end
    if v.finished then return end
    if v.data.game~=12 then dt=v.unit_speed and 1 or(dt or 1)end
    -- 绝大多数弹雾没有三轴自转/UV流动；不逐粒执行恒为零的积分，保留原指令顺序。
    local omega,growth=v.omega,v.growth
    if omega[1]~=0 or omega[2]~=0 or omega[3]~=0 then
        for i=1,3 do v.rotation[i]=v.rotation[i]+omega[i]*dt end
    end
    if growth[1]~=0 or growth[2]~=0 then
        for i=1,2 do v.scale[i]=v.scale[i]+growth[i]*dt end
    end
    -- TH11先用旧UV速度积分，再推进速度插值；每次只校正一圈。
    local tween_u,tween_v
    if is11or12(v) then
        if v.data.game==12 then v.u,v.v=f12(v.u+v.us*dt),f12(v.v+v.vs*dt)
        else v.u,v.v=v.u+v.us*dt,v.v+v.vs*dt end
        if v.u>=1 then v.u=v.u-1 elseif v.u<0 then v.u=v.u+1 end
        if v.v>=1 then v.v=v.v-1 elseif v.v<0 then v.v=v.v+1 end
        if v.data.game==12 then v.u,v.v=f12(v.u),f12(v.v)end
        tween_u,tween_v=v.interps.u_velocity~=nil,v.interps.v_velocity~=nil
    end
    for key,p in pairs(v.interps) do
        if v.data.game==12 then
            tween12=tween12 or dofile('mod/GAME/original/12/anm_tween.lua')
            if not p.native then p.native=tween12.new(p.from,p.target,p.duration,p.mode,p.controls and p.controls[1],p.controls and p.controls[2])end
            local values=tween12.step(p.native,dt,key=='color'or key=='color2',key=='alpha'or key=='alpha2')
            for i,n in ipairs(values)do
                if key=='alpha'or key=='alpha2'or key=='color'or key=='color2'then n=(n<0 and math.ceil(n)or floor(n))%256 end
                v[key][i]=n
            end
            if p.native.duration==0 then v.interps[key]=nil end
        else
        p.time=min(p.duration,p.time+dt)
        local t=p.time/p.duration
        if p.mode>=1 and p.mode<=3 then t=t^(p.mode+1)
        elseif p.mode>=4 and p.mode<=6 then t=1-(1-t)^(p.mode-2)
        elseif p.mode>=9 and p.mode<=11 then
            local power=p.mode-7;local u=t*2
            t=u<1 and u^power/2 or 1-(2-u)^power/2
        elseif p.mode>=12 and p.mode<=14 then
            local power=p.mode-10;local u=t*2
            t=u<1 and (1-(1-u)^power)/2 or ((u-1)^power+1)/2
        elseif p.mode==15 then t=0 elseif p.mode==16 then t=1 end
        for i,n in ipairs(p.target) do
            if p.controls then
                local t2,t3=t*t,t*t*t
                v[key][i]=(2*t3-3*t2+1)*p.from[i]+(t3-2*t2+t)*p.controls[1][i]+(-2*t3+3*t2)*n+(t3-t2)*p.controls[2][i]
            else v[key][i]=p.from[i]+(n-p.from[i])*t end
        end
        if p.time>=p.duration then v.interps[key]=nil end
        end
    end
    if is11or12(v) then
        if tween_u then v.us=v.u_velocity[1]end
        if tween_v then v.vs=v.v_velocity[1]end
    else
        if v.us~=0 or v.u<0 or v.u>=1 then v.u=(v.u+v.us*dt)%1 end
        if v.vs~=0 or v.v<0 or v.v>=1 then v.v=(v.v+v.vs*dt)%1 end
    end
    if not v.stopped and not v.wait and not event_without_handler then
        local tick=v.data.game==12 and dt>f12(.99)and dt<f12(1.01)and 1 or dt
        v.time=v.data.game==12 and f12(v.time+tick)or v.time+tick
    end
end
local vmPool
local function vm_scratch()
    return {vars={},interps={},children={},position=vector(0,0,0),rotation=vector(0,0,0),omega=vector(0,0,0),
        scale=vector(1,1),growth=vector(0,0),color=vector(255,255,255),alpha=vector(255),
        color2=vector(255,255,255),alpha2=vector(255)}
end
local function init_vm(v,scratch,game,archive,id,dt,sprite_resolver,random,original_spirit,native_context)
    local data=A.load(game,archive)
    local script=data.scripts[id]
    if not script then error('原作ANM脚本缺失：'..data.key..'/'..id) end
    v.data,v.id,v.script,v.original_spirit,v.pc,v.time=data,id,script,original_spirit,1,0
    v.sprite_base=data.sprite_bases and data.sprite_bases[id] or 0
    v.sprite_resolver,v.random,v.visible=sprite_resolver,random,false
    v.sprite_data=nil
    v.pending_event=nil
    v.native_context=native_context
    if game==12 then
        f12=f12 or dofile('mod/GAME/original/modern_vm.lua').f32;bit12=bit12 or require('bit')
        v.primary_random=native_context and native_context.primary_random or random
        v.text_random=native_context and native_context.text_random or random
        v.random=native_context and native_context.dynamic and v.primary_random or v.text_random
    end
    v.global_read=native_context and native_context.global_read
    v.frame_uv=native_context and native_context.frame_uv
    v.render_layer=native_context and native_context.default_layer
    v.native_origin=native_context and native_context.origin and {unpack(native_context.origin)}
    v.parent,v.generated_blob,v.primitive_width,v.primitive_height=nil,nil,nil,nil
    local storage=scratch or vm_scratch()
    v.vars,v.interps,v.children=storage.vars,storage.interps,storage.children
    v.position,v.rotation,v.omega=storage.position,storage.rotation,storage.omega
    v.scale,v.growth,v.color,v.alpha=storage.scale,storage.growth,storage.color,storage.alpha
    v.color2,v.alpha2=storage.color2,storage.alpha2
    if scratch then
        set_vector(v,'position',0,0,0);set_vector(v,'rotation',0,0,0);set_vector(v,'omega',0,0,0)
        set_vector(v,'scale',1,1);set_vector(v,'growth',0,0)
        set_vector(v,'color',255,255,255);set_vector(v,'alpha',255)
        set_vector(v,'color2',255,255,255);set_vector(v,'alpha2',255)
    end
    v.blend,v.u,v.v,v.us,v.vs='',0,0,0,0
    v.other_position,v.related,v.vertex_jitter=nil,nil,nil
    v.scale2={1,1}
    if game==11 or game==12 or original_spirit then draw_sequence=draw_sequence+1;v.draw_sequence=draw_sequence end
    A.step(v,dt)
    if native_context and native_context.register then native_context.register(v)end
    return v
end
function A.new(game,archive,id,dt,sprite_resolver,random,original_spirit,native_context)
    return init_vm({},nil,game,archive,id,dt,sprite_resolver,random,original_spirit,native_context)
end
-- 五作共用动画状态缓存，不复用外部仍可能持有的引擎实例，也不改变各作弹数上限。
-- 退役状态到 AfterFrame 后才清空，防止同帧换图和消弹读到下一颗弹的动画。
function A.new_pooled(game,archive,id,dt,sprite_resolver,random,original_spirit,native_context)
    if A.use_pool==false then return A.new(game,archive,id,dt,sprite_resolver,random,original_spirit,native_context) end
    if not vmPool then
        vmPool=dofile('mod/GAME/ports/object_pool.lua').new(8192,0,{hashSize=64,scratch=vm_scratch,
            clearScratch={'vars','interps','children'}})
        local afterFrame=AfterFrame
        AfterFrame=function(...) afterFrame(...);vmPool.advance() end
    end
    local v,scratch=vmPool.take()
    return init_vm(v,scratch,game,archive,id,dt,sprite_resolver,random,original_spirit,native_context)
end
function A.release(v)
    if vmPool and vmPool.owns(v) then vmPool.retire(v) end
end
function A.pool_stats() return vmPool and vmPool.stats() end
function A.sprite_info(v)return(v.sprite_data or v.data).sprites[v.sprite]end
function A.sprite_resource(v)
    local s=v.native_text_sprite or A.sprite_info(v)
    if not s then error('原作ANM精灵缺失：'..v.data.key..'/'..v.sprite) end
    local scope=stage and stage.current_stage
    local timer=scope and scope.timer or 0
    -- 同关切卡也会卸载图像；必须同时跟踪显式卸载，不能只看stage表及timer。
    local generation=lstg.ResourceGeneration or 0
    if scope~=resource_scope or timer<resource_timer or generation~=resource_generation then
        resource_generation=generation
        resource_scope=scope;resource_epoch=resource_epoch+1
        -- 图像句柄随stage资源池释放，避免ANM元数据缓存把上一关纹理永久留在内存中。
        for _,data in pairs(cache) do
            for _,sprite in pairs(data.sprites) do sprite.native_draw_resource=nil end
        end
    end
    resource_timer=timer
    if not s.loaded or s.epoch~=resource_epoch then
        s.native_draw_resource=nil
        if not CheckRes('tex',s.tex) then LoadTexture(s.tex,s.path) end
        s.uvx,s.uvy=1,1
        if s.texture_size then
            local tw,th=GetTextureSize(s.tex)
            s.uvx,s.uvy=tw/s.texture_size[1],th/s.texture_size[2]
        end
        if not CheckRes('img',s.img) then
            LoadImage(s.img,s.tex,s[2]*s.uvx,s[3]*s.uvy,s[4]*s.uvx,s[5]*s.uvy)
        end
        s.loaded,s.epoch=true,resource_epoch
    end
    if lstg.AndroidRenderSprite and not s.native_draw_resource then
        s.native_draw_resource=assert(FindResSprite(s.img))
    end
    return s
end
-- 方形结界的背景只在方环内反转；裁剪时连同UV插值，不能截断后重新铺满纹理。
local function clipped_quad(tex,blend,clip,points)
    for _,edge in ipairs({{1,clip[1],1},{1,clip[2],-1},{2,clip[3],1},{2,clip[4],-1}}) do
        local axis,bound,sign=edge[1],edge[2],edge[3]
        local next_points={}
        local previous=points[#points]
        if not previous then return end
        for _,p in ipairs(points) do
            local inside=(p[axis]-bound)*sign>=0
            if inside~=((previous[axis]-bound)*sign>=0) then
                local t=(bound-previous[axis])/(p[axis]-previous[axis])
                local q={};for i=1,5 do q[i]=previous[i]+(p[i]-previous[i])*t end;q[6]=p[6]
                next_points[#next_points+1]=q
            end
            if inside then next_points[#next_points+1]=p end
            previous=p
        end
        points=next_points
    end
    for i=2,#points-1 do RenderTexture(tex,blend,points[1],points[i],points[i+1],points[i+1]) end
end
-- 单个VM和树的绘制分开，TH36的跨敌机效果层不能被每个敌机的render顺序截断。
function A.draw_vm(v,x,y,angle,sx,sy,alpha,tint,override,rotation)
    if not v.visible then return end
    if v.data.game==12 then
        local origin=v.parent and v.parent.native_origin or v.native_origin
        if origin then x,y=origin[1],224-origin[2]end
        if v.native_render_offset then x,y=x+v.native_render_offset[1],y+v.native_render_offset[2]end
        sprite12=sprite12 or dofile('mod/GAME/original/12/anm_sprite.lua')
        if sprite12.draw(v,x,y,angle,sx,sy,alpha,tint,override,rotation)then return end
    end
    if v.other_position then x,y=x+v.other_position[1],y-v.other_position[2]end
    if v.data.game==12 then
        geometry12=geometry12 or dofile('mod/GAME/original/12/anm_geometry.lua')
        if geometry12.draw(v,x,y,alpha)then return end
        if v.parent then x,y=x+v.parent.position[1],y-v.parent.position[2]end
    end
    if not v.sprite then return end
    local s=A.sprite_resource(v)
    if v.generated_blob then generated12.draw(v,x,y,s,alpha);return end
    local color=override and override.color or (v.secondary and v.color2 or v.color)
    local blend=override and override.blend or v.blend
    local cr,cg,cb=color[1],color[2],color[3]
    if override and override.mix then
        -- TH08 MixColors：先对VM顶点色乘/128并截断饱和，再与纹理相乘。
        local m=override.mix
        cr,cg,cb=min(255,floor(cr*m[1]/128)),min(255,floor(cg*m[2]/128)),min(255,floor(cb*m[3]/128))
    end
    if tint then cr,cg,cb=cr*tint[1]/255,cg*tint[2]/255,cb*tint[3]/255 end
    local a=(override and override.alpha or (v.secondary and v.alpha2[1] or v.alpha[1]))*(alpha or 1)
    local image=s.img
    local ca=max(0,min(255,floor(a)));cr,cg,cb=floor(cr),floor(cg),floor(cb)
    if v.generated_ring and v.drawmode==9 and RenderTexture then
        -- TH10 AnmManager::UpdateVm的mode9：完整圆环，U横跨带宽，V按intVar1绕圆重复。
        -- 与TH11的有弧长mode13不同；末对顶点复制首对坐标，只推进V，封口不留缝。
        local count=v.vars[10000] or v.generated_ring
        if count<2 then return end
        local tw,th=GetTextureSize(s.tex)
        if lstg.SetTextureSamplerState then lstg.SetTextureSamplerState(s.tex,'linear+wrap') end
        local co=Color(ca,cr,cg,cb)
        local outer,inner=v.scale[2]+v.scale[1]/2,v.scale[2]-v.scale[1]/2
        local cx,cy=x+v.position[1],y-v.position[2]
        local repeats=v.vars[10001] or 0
        local function point(i,r,u,side)
            local theta=v.rotation[3]+(i==count-1 and 0 or i*2*math.pi/(count-1))
            local jitter=v.vertex_jitter and v.vertex_jitter[i*2+side]
            return {cx+math.cos(theta)*r+(jitter and jitter[1]or 0),cy-math.sin(theta)*r-(jitter and jitter[2]or 0),.5,u,(v.v+i*repeats/(count-1))*th,co}
        end
        local u0,u1=s[2]*s.uvx+v.u*tw,(s[2]+s[4])*s.uvx+v.u*tw
        for i=0,count-2 do
            -- 原triangle strip的对角线连接inner[i]与outer[i+1]。
            local outerA,innerA=point(i,outer,u0,1),point(i,inner,u1,2)
            local outerB,innerB=point(i+1,outer,u0,1),point(i+1,inner,u1,2)
            -- Sub与Android的四边形三角化对角线不同，退化第四点固定原strip的两块三角形。
            RenderTexture(s.tex,blend,outerA,innerA,outerB,outerB)
            RenderTexture(s.tex,blend,innerA,outerB,innerB,innerB)
        end
        return
    end
    if v.ring_vertices and RenderTexture then
        -- TH11 mode13：scale.x是带宽、scale.y是半径，rotation.x是弧长；
        -- 不能把这三项当作平面精灵的缩放/俯仰角。原码见AnimationExecutionUpdate.inc。
        local count=v.vars[10000] or v.ring_vertices
        if count<2 then return end
        local tw,th=GetTextureSize(s.tex)
        if lstg.SetTextureSamplerState then lstg.SetTextureSamplerState(s.tex,'linear+wrap') end
        local co=Color(ca,cr,cg,cb)
        local first=v.rotation[3]-v.rotation[1]/2
        local step=v.rotation[1]/(count-1)
        local outer,inner=v.scale[2]+v.scale[1]/2,v.scale[2]-v.scale[1]/2
        local cx,cy=x+v.position[1],y-v.position[2]
        local repeats=v.vars[10001] or 1
        local function point(theta,r,u,w) return {cx+math.cos(theta)*r,cy-math.sin(theta)*r,.5,u,w,co} end
        for i=0,count-2 do
            local aa,bb=first+i*step,first+(i+1)*step
            local vv,ww=(v.v+i*repeats/(count-1))*th,(v.v+(i+1)*repeats/(count-1))*th
            local u0,u1=s[2]*s.uvx+v.u*tw,(s[2]+s[4])*s.uvx+v.u*tw
            RenderTexture(s.tex,blend,point(aa,outer,u0,vv),point(bb,outer,u0,ww),point(bb,inner,u1,ww),point(aa,inner,u1,vv))
        end
        return
    end
    sx,sy=(sx or 1)*v.scale[1],(sy or sx or 1)*v.scale[2]
    -- TH06 TranslateRotation为(x*c+y*s,-x*s+y*c)，后续作品则为(x*c-y*s,x*s+y*c)。
    -- 翻转屏幕Y轴后，TH06的VM角保持正号，其余作品取负号。
    -- rotation只覆盖当前VM，表示BulletManager最终赋值的世界角，不改变其他调用方的附加旋转。
    local rot=(v.data.game==6 and 1 or -1)*v.rotation[3]/rad+(v.follow and (angle or 0) or 0)
    if rotation~=nil then rot=rotation end
    -- X/Y 旋转在原作相机正交的二维精灵上体现为投影宽高。
    if v.rotation[2]~=0 then sx=sx*math.cos(v.rotation[2]) end
    if v.rotation[1]~=0 then sy=sy*math.cos(v.rotation[1]) end
    local px,py=x+v.position[1],y-v.position[2]
    if v.anchor==1 then px=px+s[4]*sx/2;py=py-s[5]*sy/2 end
    if v.anchor_x==1 then px=px+s[4]*sx/2 elseif v.anchor_x==2 then px=px-s[4]*sx/2 end
    if v.anchor_y==1 then py=py-s[5]*sy/2 elseif v.anchor_y==2 then py=py+s[5]*sy/2 end
    if (s.uv_inset or v.u~=0 or v.v~=0 or override and override.clip) and RenderTexture then
        local tw,th=GetTextureSize(s.tex)
        if lstg.SetTextureSamplerState then lstg.SetTextureSamplerState(s.tex,'linear+wrap') end
        local co=Color(ca,cr,cg,cb)
        SetImageState(image,blend,co)
        local cr,sr=math.cos(rot*rad),math.sin(rot*rad)
        local function corner(dx,dy,u,w)
            return {px+dx*cr-dy*sr,py+dx*sr+dy*cr,.5,u,w,co}
        end
        local u,w=s[2]*s.uvx+v.u*tw,s[3]*s.uvy+v.v*th
        local uw,vh=s[4]*s.uvx,s[5]*s.uvy
        if s.uv_inset then
            local inset=s.uv_inset
            u,w=u+inset,w+inset;uw,vh=uw-2*inset,vh-2*inset
        end
        local points={corner(-s[4]*sx/2,s[5]*sy/2,u,w),
            corner(s[4]*sx/2,s[5]*sy/2,u+uw,w),corner(s[4]*sx/2,-s[5]*sy/2,u+uw,w+vh),
            corner(-s[4]*sx/2,-s[5]*sy/2,u,w+vh)}
        if override and override.clip then clipped_quad(s.tex,blend,override.clip,points)
        else RenderTexture(s.tex,blend,unpack(points)) end
    elseif lstg.AndroidRenderSprite then
        lstg.AndroidRenderSprite(s.native_draw_resource,blend,px,py,rot,sx/s.uvx,sy/s.uvy,ca,cr,cg,cb)
    else
        SetImageState(image,blend,Color(ca,cr,cg,cb))
        Render(image,px,py,rot,sx/s.uvx,sy/s.uvy)
    end
end
function A.collect_draw_vms(v,rows)
    rows[#rows+1]=v
    for _,child in ipairs(v.children) do A.collect_draw_vms(child,rows) end
    return rows
end
function A.draw(v,x,y,angle,sx,sy,alpha,tint,override,rotation)
    if v.data.game==12 and v.native_context and v.native_context.register_children then
        A.draw_vm(v,x,y,angle,sx,sy,alpha,tint,override,rotation);return
    end
    if (is11or12(v) or v.original_spirit) and v.children[1] then
        local rows=A.collect_draw_vms(v,{})
        table.sort(rows,function(a,b)
            local la,lb=a.render_layer or 0,b.render_layer or 0
            return la<lb or la==lb and a.draw_sequence<b.draw_sequence
        end)
        for _,vm in ipairs(rows) do A.draw_vm(vm,x,y,angle,sx,sy,alpha,tint,override,vm==v and rotation or nil) end
    else
        -- 旧作品保留原有调用顺序与参数，不因TH11的层号契约改变。
        for _,child in ipairs(v.children) do A.draw(child,x,y,angle,sx,sy,alpha,tint,override) end
        A.draw_vm(v,x,y,angle,sx,sy,alpha,tint,override,rotation)
    end
end
function A.sprite(v,id)
    v.sprite_data=nil
    if v.data.game==12 and id<0 then id,v.sprite_data=264,A.load(12,'ascii')end
    assert((v.sprite_data or v.data).sprites[id],v.data.key..'/sprite'..id);v.sprite=id
end
function A.cache() return cache end
