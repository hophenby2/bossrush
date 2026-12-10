-- TH02 src/main/enemy/enemy.cpp::enemy_script_run；像素WORD坐标、两页位置和BYTE速度。
local M=dofile('mod/GAME/original/pc98/th02_math.lua')
local Stage=dofile('mod/GAME/original/pc98/th02_stage.lua')
local V={}
function V.entity()
    return{pos={[0]={x=0,y=0},[1]={x=0,y=0}},script_ip=0,kill_frame=0,formation=0,flag=0,age=0,dying=false,unknown_11=0,
        cel=0,anim_mode=0,loop_i=0,spawned_left=0,loop_j=0,velocity_x=0,velocity_y=0,clip_y=false,unknown_1f=0,damage=0,
        hittest_disabled=false,player_collision_disabled=false,bullet_group=0,bullet_speed=0}
end
function V.step(e,data,c,random,sink)
    assert(c.page_back==0 or c.page_back==1,'TH02敌机缺少明确的后页')
    local f=assert(data.formations[e.formation],'TH02敌机编队不存在');local p=e.pos[c.page_back];local ip=e.script_ip%256
    local function byte(offset)return Stage.script_byte(data,f.script_index,ip+offset)end
    local function wide(offset)return Stage.script_byte(data,f.script_index,e.script_ip+offset)end
    local function emit(kind,value)sink(kind,value)end
    local function move(dx,dy)
        dx,dy=dx or e.velocity_x,dy or e.velocity_y;p.x,p.y=M.word(p.x+dx),M.word(p.y+dy)
    end
    local function vector(angle,length)
        local x,y=M.polar(angle,length);e.velocity_x,e.velocity_y=M.byte(x),M.byte(y);move(x,y)
    end
    local function fire(kind,angle,group,speed,pattern,y)
        emit(kind,{x=M.word(f.bullet_x+p.x),y=y or M.word(f.bullet_y+p.y),angle=angle%256,group=group%256,speed=speed,patnum=pattern})
    end
    local function pellet(angle)fire('pellet',angle,e.bullet_group,e.bullet_speed)end
    local function polar(offset,delta)
        local period=wide(offset+1);assert(period~=0,'TH02敌机极坐标指令周期为零')
        if math.fmod(e.kill_frame,period)==0 then e.loop_i=M.word(e.loop_i+delta)end
        vector((wide(offset)+e.loop_i)%256,wide(offset+2))
    end
    local op=byte(0);local length,waiting
    if op==0 then length,waiting=2,true
    elseif op==1 then e.velocity_x,e.velocity_y=M.byte(byte(2)),M.byte(byte(3));move();length,waiting=4,true
    elseif op==10 then move();length,waiting=2,true
    elseif op==170 then
        local x,y=M.polar(random:next8(),byte(1));e.velocity_x,e.velocity_y=M.byte(x),M.byte(y);length=2
    elseif op==8 then e.velocity_x,e.velocity_y=M.byte(byte(2)*(e.spawned_left==0 and-1 or 1)),M.byte(byte(3));move();length,waiting=4,true
    elseif op==9 then vector(M.angle(p.x,p.y,c.player_x+24,c.player_y+16),wide(2));length,waiting=3,true
    elseif op==2 then p.y=M.word(p.y+c.scroll_speed_this_frame);length,waiting=2,true
    elseif op==3 then polar(3,wide(2)==0 and-1 or 1);length,waiting=6,true
    elseif op==7 then polar(2,e.spawned_left==1 and-1 or 1);length,waiting=5,true
    elseif op==11 then
        local sign=wide(2)==0 and-1 or 1;local angle=(wide(3)+e.loop_i)%256
        e.loop_i=M.word(e.loop_i+wide(4)*sign);vector(angle,wide(5));length,waiting=6,true
    elseif op==4 then p.x,p.y=byte(1)*8,byte(2)*8;length=3
    elseif op==5 then
        local extent=byte(2)*8;assert(extent~=0,'TH02敌机随机横坐标范围为零')
        p.x,p.y=M.word(random:next16()%extent+byte(1)*8),byte(3)*8;e.spawned_left=p.x<208 and 1 or 0;length=4
    elseif op==6 then
        local extent=byte(2)*8;assert(extent~=0,'TH02敌机随机纵坐标范围为零')
        p.y,p.x=M.word(random:next16()%extent+byte(1)*8),byte(3)*8;length=4
    elseif op==16 then e.flag=2;return 2
    elseif op==17 then e.kill_frame=0;emit('sound',3);e.dying=true;return 2
    elseif op==32 then pellet(0);length=1
    elseif op==33 then pellet(byte(1));length=2
    elseif op==34 then pellet(e.loop_i);e.loop_i=M.word(e.loop_i+byte(1));length=2
    elseif op==37 then e.bullet_group,e.bullet_speed=byte(1),byte(2);length=3
    elseif op==36 then fire('bullet16',byte(1),e.bullet_group,e.bullet_speed,byte(2));length=3
    elseif op==38 or op==39 then
        local y=M.word(byte(1)-c.scroll_line);if y<0 then y=M.word(y+400)end
        if op==38 then fire('pellet',byte(2),byte(3),byte(4),nil,y);length=5
        else fire('bullet16',byte(2),byte(3),byte(5),byte(4),y);length=6 end
    elseif op==160 then e.script_ip=byte(1);return 1
    elseif op==161 or op==167 then
        local key=op==161 and'loop_i'or'loop_j';local previous=e[key];e[key]=M.word(previous+1)
        if previous<byte(2)then e.script_ip=byte(1)else if op==167 then e.loop_j=0 end;e.script_ip=M.word(e.script_ip+3)end;return 1
    elseif op==162 then e.loop_i=byte(1);length=2
    elseif op==163 then e.anim_mode=0;length=1
    elseif op==164 then e.anim_mode=1;length=1
    elseif op==165 or op==166 then e.cel,e.anim_mode=byte(1),op==165 and 0 or 2;length=2
    elseif op==169 then e.clip_y=true;length=1
    elseif op==168 then emit('sound',byte(1));length=2
    elseif op==171 then e.hittest_disabled=true;length=1
    elseif op==172 then e.hittest_disabled=false;length=1
    elseif op==173 then e.player_collision_disabled=true;length=1
    elseif op==174 then e.player_collision_disabled=false;length=1
    elseif op==175 then emit('tile',{x=p.x,y=byte(1),patnum=byte(2)});length=3
    else error(string.format('TH02敌机原指令没有已定义长度：%02X，编队%d IP%d',op,e.formation,e.script_ip))end
    if waiting then
        e.kill_frame=M.word(e.kill_frame+1)
        if byte(1)<=e.kill_frame then e.script_ip,e.kill_frame=M.word(e.script_ip+length),0 end
        return 0
    end
    e.script_ip=M.word(e.script_ip+length);return 1
end
function V.run(e,data,c,random,sink)
    for _=1,4096 do local status=V.step(e,data,c,random,sink);if status~=1 then return status end end
    error('TH02敌机脚本即时跳转未退出')
end
return V
