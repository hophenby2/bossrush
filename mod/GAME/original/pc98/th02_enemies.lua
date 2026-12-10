-- TH02 src/main/enemy/enemy.cpp：25槽、49列时间表、两页失效和原更新/绘制请求顺序。
local V=dofile('mod/GAME/original/pc98/th02_vm.lua')
local M=dofile('mod/GAME/original/pc98/th02_math.lua')
local E={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function E.new()
    local m={entities={},enemy_count=0,line_cursor=0,score_delta=0,player_is_hit=false,draws={}}
    for i=0,24 do m.entities[i]=V.entity()end;return m
end
function E.reset(m)for i=0,24 do m.entities[i].flag=0 end;m.line_cursor=0 end
function E.clear(m)for i=0,24 do if m.entities[i].flag~=0 then m.entities[i].flag=2 end end;m.enemy_count=0 end
function E.add(m,left,top,slot,formation,c,random)
    assert(slot>=0 and slot<25,'TH02敌机槽越界');local e=m.entities[slot];local p=e.pos[c.page_back]
    e.flag,p.x,p.y,e.cel,e.script_ip,e.formation,e.kill_frame=1,left,top,0,0,formation,0
    e.age,e.loop_i,e.hittest_disabled,e.player_collision_disabled=random:next8(),0,false,false
    e.spawned_left,e.loop_j,e.clip_y,e.anim_mode,e.dying,e.damage=left<208 and 1 or 0,0,false,1,false,0
    -- 原作确实使用<而非<=，首个空槽可能暂时位于扫描上界外。
    if m.enemy_count<slot then m.enemy_count=slot+1 end
end
function E.spawn(m,data,c,random)
    local row=m.line_cursor
    if row<data.line_count and data.lines[0][row]==c.tile_rows_scrolled then
        for col=1,48 do local formation=data.lines[col][row]
            if formation~=-1 then
                local f=assert(data.formations[formation],'TH02时间表引用了未拥有的编队')
                if not c.midboss_active then for slot=0,24 do if m.entities[slot].flag==0 then
                    E.add(m,col*8+16,f.unknown_00[2],slot,formation,c,random);break
                end end end
            end
        end
        m.line_cursor=M.word(row+1)
    end
end
function E.invalidate(m,c,sink)
    m.enemy_count=0
    for i=0,24 do local e=m.entities[i]
        if e.flag~=0 then
            local p=e.pos[c.page_back];sink('invalidate',{x=p.x,y=p.y,width=32,height=32})
            if e.flag==2 then e.flag=0 else
                m.enemy_count=i+1;local front=e.pos[1-c.page_back];p.x,p.y=front.x,front.y
            end
        end
    end
end
local function vram_top(y,line,negative)
    y=M.word(y+line);if y>=400 then y=M.word(y-400)end;if negative and y<0 then y=M.word(y+400)end;return y
end
function E.update(m,data,c,random,host,sink)
    assert(host and type(host.hittest)=='function','TH02敌机缺少原作自机弹命中服务')
    m.shot_target_left,m.shot_target_top=-1,-1;m.draws={};local target_max,script_ret=0,0
    local function emit(kind,value)sink(kind,value)end
    local function draw(x,y,pattern,white)
        local request={x=x,y=y,patnum=pattern,white=white or false};m.draws[#m.draws+1]=request;emit('draw',request)
    end
    for i=0,m.enemy_count-1 do local e=m.entities[i]
        if e.flag==1 then
            local f=assert(data.formations[e.formation]);local p=e.pos[c.page_back];local skip=false;local budget=0
            repeat
                if not e.dying then script_ret=V.step(e,data,c,random,sink)end
                if script_ret==2 then skip=true;break end
                budget=budget+1;assert(budget<=4096,'TH02敌机即时指令未退出')
            until script_ret~=1
            if not skip then
                local left,top=p.x,p.y
                if left<0 or left>418 or e.clip_y and(top>=384 or top<=-16)then e.flag=2;skip=true end
                if not skip then
                    e.age=(e.age+1)%256
                    if f.cels~=0 and e.anim_mode==1 then
                        assert(f.frames_per_cel~=0,'TH02敌机动画周期为零')
                        if e.age%f.frames_per_cel==0 then e.cel=M.word(e.cel+1);if e.cel>=f.cels then e.cel=0 end end
                    end
                    local render=true
                    if f.hp~=-1 and not e.hittest_disabled then
                        if e.dying then
                            local pattern=(f.kill_patnum_offset_unused==0 and 10 or 0)+trunc(e.kill_frame/3)
                            if e.kill_frame==0 then emit('sparks',{x=M.word(left+16),y=M.word(top+16),speed=20,count=8,unused=false})end
                            e.kill_frame=M.word(e.kill_frame+1)
                            if e.kill_frame>=24 then e.flag=2 else draw(left,vram_top(top,c.scroll_line,false),pattern)end
                            render=false
                        else
                            if top<360 and top>target_max then m.shot_target_left,m.shot_target_top,target_max=M.word(left+8),M.word(top+8),top end
                            if not f.player_collision_disabled and not e.player_collision_disabled then
                                if c.player_left_front>M.word(left-16)and c.player_left_front<M.word(left+16)and M.word(top-16)<c.player_y and M.word(top+16)>c.player_y then
                                    e.kill_frame,m.player_is_hit,e.dying=0,true,true
                                end
                            end
                            local damage=host.hittest(left,top,32,32,e)
                            if damage~=0 then
                                if f.hp==-2 then emit('sound',4)
                                else
                                    e.damage=M.word(e.damage+damage)
                                    if e.damage>=f.hp then
                                        e.kill_frame=0
                                        emit('item',{x=M.word(left+12),y=top,type=f.item>1 and f.item-2 or nil,semirandom=f.item<=1})
                                        emit('sound',3);m.score_delta=(m.score_delta+f.score)%4294967296
                                        if c.rank==3 then emit('pellet',{x=M.word(f.bullet_x+left),y=M.word(f.bullet_y+top),angle=0,group=25,speed=60})end
                                        e.dying=true
                                    else emit('sound',4);draw(left,vram_top(top,c.scroll_line,true),M.word(f.patnum+e.cel),true)end
                                    render=false
                                end
                            end
                        end
                    end
                    if render then
                        if f.speed>1 and e.age%f.speed==0 then emit('pellet',{x=M.word(f.bullet_x+left),y=M.word(f.bullet_y+top),angle=0,group=e.bullet_group,speed=e.bullet_speed})end
                        if f.patnum~=0 then draw(left,vram_top(top,c.scroll_line,true),e.anim_mode~=2 and M.word(f.patnum+e.cel)or e.cel)end
                    end
                end
            end
        end
    end
end
return E
