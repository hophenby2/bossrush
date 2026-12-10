-- TH02 player/shot.cpp和main/hittest.asm：38槽、自机三型、两页坐标及原命中副作用。
local M=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit')
local S={};local big_hit={39,39,39,40,41,47}
local main_damage={5,5,4,4,3,3,3,2,2,1};local option_damage={2,2,2,2,2,1,1,1,1,1};local big_damage={0,0,8,8,7,7,6,5,4,3}
function S.new()
    local m={entities={},frames={},param1=64,param2=76,max_param1=0,max_param2=0,option_frames_per_age=4,option_active=false,cycle_c=0,
        target_left=0,target_top=0,target_left_unused=0,spread=0,shot_slot=0,shot_top_new=0,score_delta=0,bomb_mask=1,draws={}}
    for i=0,37 do m.entities[i]={flag=0,age=0,pos={[0]={x=0,y=0},[1]={x=0,y=0}},vx=0,vy=0,patnum=0,from_option=false};m.frames[i]=0 end
    return m
end
function S.clear(m)for i=0,37 do m.entities[i].flag=0 end end
function S.setup(m,kind)
    assert(kind==0 or kind==1 or kind==2,'TH02未知武器');S.clear(m);m.option_active=false;m.target_left,m.target_top,m.target_left_unused,m.spread=-1,-1,-1,0
    m.kind,m.max_param1=kind,kind==0 and 48 or kind==1 and 52 or 125
    -- A型没有写max_param2；C型之后切换A/B也没有将原间隔恢复为4。
    if kind==1 then m.max_param2=55 elseif kind==2 then m.max_param2,m.option_frames_per_age=59,3 end
end
local function add(m,b,offset,angle,c)
    b.flag,b.age=1,0;local p=b.pos[c.page_back];p.x,p.y=M.word((c.player_x+offset)*16),m.shot_top_new
    b.vx,b.vy=M.polar(angle,192);b.patnum,b.from_option=m.param1,false
end
local function option(m,b,offset,vx,vy,c)
    b.flag,b.age=1,1;local p=b.pos[c.page_back];p.x,p.y=M.word((c.option_x+offset)*16),M.word(c.option_y*16)
    b.vx,b.vy,b.patnum,b.from_option=vx,vy,m.param2,true
end
local function main_a(m,b,i,level,c,r)
    local x,a,last=8,192,0
    if level==1 then a=r:next8()%4+190
    elseif level==2 then x,a,last=i==1 and 16 or 0,r:next8()%8+188,1
    elseif level==3 then x,last=i==1 and 16 or 0,1
    elseif level==4 or level==5 then local d=level==5 and 2 or 0;a=i==0 and 192 or i==1 and 187-d or 197+d;last=2
    elseif level==6 then x=i<2 and i*16 or 8;a=i<2 and 192 or r:next8()%32+177;last=3
    elseif level==7 then x=i<2 and i*16 or 8;a=i<2 and 192 or i==2 and 184 or 200;last=3
    elseif level==8 then a=({192,184,200,176,208})[i+1];last=4
    elseif level==9 then
        if i<2 then x=i*16
        elseif i<4 then m.param1=52;a=i==2 and 179 or 205
        elseif i==4 then m.param1=54;x,a=-24,192-m.spread
        else x,a=40,192+m.spread end;last=5
    end
    add(m,b,x,a,c);return last
end
local function main_b(m,b,i,level,c,r)
    local x,a,last=8,192,0
    if level==1 then a=r:next8()%4+190
    elseif level==2 then a=r:next8()%8+188
    elseif level==3 then x,a,last=i==0 and 0 or 16,r:next8()%8+188,1
    elseif level==4 then x,last=i==1 and 16 or 0,1
    elseif level==5 then x,a,last=i==0 and 0 or 16,i==0 and 190 or 194,1
    elseif level==6 or level==7 then local d=level==7 and 2 or 0;a=i==0 and 192 or i==1 and 187-d or 197+d;last=2
    elseif level==8 then x=i<2 and i*16 or 8;a=i<2 and 192 or r:next8()%32+177;last=3
    elseif level==9 then
        x=i%2*16;last=3
        if i>=2 then
            if i==2 then m.param1=50 end
            a=m.target_top>0 and M.angle(0,0,M.word(m.target_left-c.player_x-x),M.word(m.target_top-c.player_y-32))+r:next8()%8-3 or i==2 and 183 or 201
        end
    end
    add(m,b,x,a,c);return last
end
local function main_c(m,b,i,level,c,r)
    local x,a,last=8,192,0
    if level>=3 and level<=5 then a=r:next8()%4+190
    elseif level>=6 and level<=8 then a=r:next8()%8+188
    elseif level==9 then
        if i>0 then x=i%2==1 and -16 or 32;if i==1 then m.param1=49 end end
        last=m.cycle_c%3==0 and 4 or 0
    end
    add(m,b,x,a,c)
    if level==9 and i>=3 then local p=b.pos[c.page_back];p.y=M.word(p.y-256)end
    return last
end
function S.fire(m,kind,level,c,r)
    assert(kind>=0 and kind<=2 and level>=0 and level<=9,'TH02自机武器等级越界')
    local i,main_done,last=0,false,0;m.shot_top_new=M.word((c.player_y+32)*16)
    if kind==2 then m.cycle_c=(m.cycle_c+1)%256;if level>=2 then m.param1=124 end end
    for slot=0,37 do
        m.shot_slot=slot;local b=m.entities[slot]
        if b.flag==0 then
            if not main_done then
                if kind==0 then last=main_a(m,b,i,level,c,r)
                elseif kind==1 then last=main_b(m,b,i,level,c,r)else last=main_c(m,b,i,level,c,r)end
                if i==last then
                    if kind==0 then m.option_active=false;return end
                    main_done=true;i=0
                else i=i+1 end
            else
                if level<2 then return end
                if kind==1 then
                    m.target_left_unused=level==9 and m.target_left or -1
                    if m.option_active then return end
                    local q
                    if level<=4 then q={i*48,0,-4};last=1
                    elseif level<=7 then q=({{0,0,-16},{48,0,-16},{-8,-3,-6},{56,3,-6}})[i+1];last=3
                    else q=({{0,0,-54},{48,0,-54},{-8,-16,-50},{56,16,-50},{-16,-32,-40},{64,32,-40}})[i+1];last=5 end
                    option(m,b,q[1],q[2],q[3],c)
                else
                    if level==2 and m.option_active or level==3 and m.cycle_c%5~=0 or level>=4 and level<6 and m.cycle_c%4~=0
                        or level>=6 and level<9 and m.cycle_c%3~=0 or level==9 and m.cycle_c%2~=0 then return end
                    local q
                    if level<=3 then q={i*48,0,-4};last=1
                    elseif level==4 then q={i*48,0,-16};last=1
                    elseif level<=7 then local vx=level==5 and 4 or 6;local vy=level==5 and-16 or level==6 and-24 or-26
                        q=({{0,vx,vy},{48,-vx,vy},{-8,0,vy},{56,0,vy}})[i+1];last=3
                    elseif level==8 then q=({{0,10,-48},{48,-10,-48},{-8,-4,-48},{56,4,-48}})[i+1];last=3
                    else q=({{0,-10,-160},{48,10,-160},{-8,20,-140},{56,-20,-140},{-16,-7,-120},{64,7,-120}})[i+1];last=m.cycle_c%4==0 and 5 or 3 end
                    option(m,b,q[1],q[2],q[3],c)
                end
                if i==last then m.option_active=true;return end;i=i+1
            end
        end
    end
    m.shot_slot=38;if kind==0 then m.option_active=false end
end
function S.invalidate(m,c,sink)
    local alive=0
    for i=0,37 do local b=m.entities[i]
        if b.flag~=0 then
            local p=b.pos[c.page_back]
            if not c.reduce_effects or c.page_back==i%2 then local size=(b.patnum<124 or b.age==0)and 16 or 32
                sink('invalidate',{x=math.floor(p.x/16),y=math.floor(p.y/16),width=size,height=size})end
            if b.flag==2 then b.flag=0 else local front=b.pos[1-c.page_back];p.x,p.y=front.x,front.y;if b.from_option then alive=(alive+1)%256 end end
        end
    end
    if alive==0 then m.option_active=false end
end
function S.update(m,c,sink)
    m.draws={};local skip=c.reduce_effects and 2^c.page_back or 0
    for i=0,37 do local b=m.entities[i]
        if b.flag==1 then
            local p=b.pos[c.page_back];p.x,p.y=M.word(p.x+b.vx),M.word(p.y+b.vy)
            local x,y=math.floor(p.x/16),math.floor(p.y/16);local draw,patnum=false,nil
            if p.x<=256 or p.x>=6688 or y>384 or y<8 then b.flag=2
            else
                y=M.word(y+c.scroll_line);if y>=400 then y=M.word(y-400)end
                if not b.from_option then
                    m.frames[i]=(m.frames[i]+1)%256
                    if b.age==0 then patnum=b.patnum+(b.patnum>=50 and m.frames[i]%2 or 0);draw=skip~=2
                    elseif b.age>5 then b.flag=2
                    else
                        if skip~=2 then patnum=b.patnum<124 and b.age+74 or assert(big_hit[b.age+1]);draw=true end
                        if c.stage_frame%4==0 then b.age=(b.age+1)%256 end
                    end
                else
                    local removed=false
                    if b.age>1 then
                        assert(m.option_frames_per_age~=0,'TH02自机弹年龄周期为零')
                        if c.stage_frame%m.option_frames_per_age==0 then b.age=(b.age+1)%256;if b.age>4 then b.flag=2;removed=true end end
                        if not removed and c.stage_frame%2==1 then b.vy=math.floor(b.vy/2)end
                    elseif b.patnum~=59 then b.vy=M.word(b.vy-4)end
                    if not removed and skip~=2 then patnum=b.patnum+b.age;draw=true end
                end
                if draw then local q={x=x,y=y,patnum=patnum,wide=not b.from_option and b.age>0 and b.patnum>=124};m.draws[#m.draws+1]=q;sink(q.wide and'draw32'or'draw16',q)end
            end
        end
        skip=bit.bxor(skip,3)
    end
end
function S.hittest(m,left,top,width,height,level,c,sink)
    local damage=0;local original_right=M.word(left+width);left,top=M.word(left-8),M.word(top-8);local bottom=M.word(top+height)
    -- 原ASM只扫描35槽，最后三槽不参与命中；score_delta只有低WORD相加，不向高WORD进位。
    for i=0,34 do local b=m.entities[i]
        if b.flag==1 and(b.from_option or b.age==0)then
            local p=b.pos[c.page_back];local x,y=math.floor(p.x/16),math.floor(p.y/16)
            local right=b.from_option and M.word(left+width)or original_right
            if x>left and x<right and y>top and y<bottom then
                if b.from_option then
                    if b.age==1 then sink('sparks',{x=x,y=y,speed=40,count=1,unused=false});b.age=2 end
                    damage=M.word(damage+assert(option_damage[level+1]))
                else
                    damage=M.word(damage+1)
                    if b.patnum>=50 then
                        b.vx,b.vy=math.floor(b.vx/8),math.floor(b.vy/8)
                        if b.patnum>=120 then b.age=1;p.x,p.y=M.word(p.x-128),M.word(p.y-128);damage=M.word(damage+assert(big_damage[level+1]))
                        else b.age=2;damage=M.word(damage+assert(main_damage[level+1]))end
                    end
                    sink('sparks',{x=x,y=math.floor(p.y/16),speed=30,count=1,unused=false})
                end
            end
        end
    end
    if c.bombing and bit.band(c.stage_frame%256,m.bomb_mask)==0 then damage=M.word(damage+1)end
    m.score_delta=math.floor(m.score_delta/65536)*65536+(m.score_delta%65536+damage)%65536;return damage
end
return S
