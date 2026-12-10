-- 二至四面道中Boss固定上游向量的布局，不进入游戏入口。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local Q={}
local keys={'spawn_type','pattern','x','y','vx','vy','group','angle','speed','count','delta','unused_1','special_motion','unused_2'}
function Q.fixture(t,S,stage)
    local m=S.new();local a=m.actor;local at=20;local function byte()local n=t[at]%256;at=at+1;return n end;local function word()return V.wrap(byte()+byte()*256)end
    for _,k in ipairs({'x','y','px','py','vx','vy'})do a[k]=word()end;a.start_frame,a.hp,a.sprite,a.phase,a.phase_frame,a.damaged,a.unused_angle=word()%65536,word(),byte(),byte(),word(),byte(),byte()
    a.active,a.hp_bar=t[7]~=0,V.wrap(t[8]);m.pattern,m.patterns_done=t[9]%256,t[11]%256
    if stage==2 then m.direction=t[10]%256 elseif stage==3 then m.mirror,a.defeat_angle=t[10]%256,byte()elseif stage==4 then m.unused_state,a.defeat_angle,m.aim_toggle=t[10]%256,byte(),byte()else error('未实现的向量布局')end
    local b,g=B.new(),F.gather.new();local vals={1,52,2048,1024,17,-19,46,129,42,3,6,123,128,19};for i,k in ipairs(keys)do b.scratch[k]=vals[i]end
    b.zap_frame,b.clear_time=t[14]%256,t[15]%256;if t[12]~=0 then for i=0,439 do b.entities[i].flag=1 end end
    g.scratch={x=2048,y=1024,vx=17,vy=-19,radius=1024,ring_points=8,color=9,angle_delta=2};if t[19]~=0 then for i=0,15 do g.entities[i].flag=1 end end
    local bytes={};for i=0,255 do bytes[i+1]=((255-i)*73+19)%256 end;local random=V.random(bytes);for i=1,t[18]do random:next16()end
    local c={frame=t[4]%65536,scroll_line=V.wrap(t[5]),scroll_active=t[6]~=0,bullets={rank=t[2]%256,performance=t[3]%256,player_x=V.wrap(t[16]),player_y=V.wrap(t[17])},hit=function()return t[13]%65536 end}
    return m,b,g,random,c,at
end
function Q.output(m,b,g,random,events,stage)
    local a=m.actor;local w=W.writer();w:motion(a);w:word(a.start_frame);w:word(a.hp);w:byte(a.sprite);w:byte(a.phase);w:word(a.phase_frame);w:byte(a.damaged);w:byte(a.unused_angle)
    local out={W.hex(w),a.active and 1 or 0,a.hp_bar,m.pattern,stage==2 and m.direction or(stage==3 and m.mirror or m.unused_state),m.patterns_done};if stage==4 then out[#out+1]=m.aim_toggle end;if stage~=2 then out[#out+1]=a.defeat_angle end
    for _,n in ipairs({m.score_delta,random.cursor,b.zap_frame})do out[#out+1]=n end;for _,k in ipairs(keys)do out[#out+1]=b.scratch[k]end
    out[#out+1]=W.bullets(b);out[#out+1]=W.gathers(g);for _,k in ipairs({'x','y','vx','vy','radius','ring_points','color','angle_delta'})do out[#out+1]=g.scratch[k]end
    out[#out+1]=#events;for _,e in ipairs(events)do for _,n in ipairs(e)do out[#out+1]=n end end
    out[#out+1]=#m.draws;for _,d in ipairs(m.draws)do for _,n in ipairs({d.left,d.vram_top,d.pattern,d.white and 1 or 0})do out[#out+1]=n end end
    for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end;print(table.concat(out,' '))
end
function Q.run(S,stage)
    for line in io.lines(assert(arg[1]))do
        local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end;local m,b,g,random,c,at=Q.fixture(t,S,stage)
        local steps=t[1]=='S'and t[at]or 1
        for tick=1,steps do
            if t[1]=='S'and not m.actor.active then break end
            local events={};local function sink(...)events[#events+1]={...}end
            if t[1]=='U'or t[1]=='S'then S.update(m,c,b,g,random,sink)elseif t[1]=='A'then S.activate(m,c.frame)elseif t[1]=='R'then S.reset(m)elseif t[1]=='D'then S.prepare_render(m,c)else error(t[1])end
            if t[1]=='S'then S.prepare_render(m,c)end;Q.output(m,b,g,random,events,stage);c.frame=(c.frame+1)%65536
        end
    end
end
return Q
