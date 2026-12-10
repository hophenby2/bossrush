-- TH05 shot_helpers.asm、common.cpp、shot_update.cpp、shot_collision.cpp及hitshot_from.cpp。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local bit=require('bit');local S={pool_size=64,storage_size=68,hitshot_count=24}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function move(s)s.px,s.py=s.x,s.y;s.x,s.y=M.word(s.x+s.vx),M.word(s.y+s.vy)end
local function inside(x,y)return x> -128 and x<6272 and y> -128 and y<6016 end
function S.entity()return{flag=0,age=0,x=0,y=0,px=0,py=0,vx=0,vy=0,pattern=0,type=0,damage=0,angle=0}end
function S.new()
    local m={entities={},hitshots={},alive={},alive_count=0,shot_ptr=0,last_id=0,hitshot_next=0,hit_spark_cycle=0,score_delta=0}
    for i=0,67 do m.entities[i]=S.entity()end
    for i=0,23 do m.hitshots[i]={age=0,pattern=0,x=0,y=0,px=0,py=0,vx=0,vy=0}end
    return m
end
function S.velocity(s,angle)s.angle=angle%256;s.vx,s.vy=M.polar(s.angle,192)end
function S.add(m,p)
    local at=m.shot_ptr
    while at<64*18 do
        at=at+18;local index=at/18;local s=assert(m.entities[index],'TH05原射击分配越过4个未用槽')
        if s.flag==0 then
            s.flag,s.age,s.x,s.y,s.vx,s.vy,s.pattern,s.type=1,0,p.x,p.y,0,-192,20,0
            m.shot_ptr=at+18;return s,index
        end
    end
end
function S.level(power)
    for i,n in ipairs({6,12,16,24,32,48,72,96,128})do if power%256<n then return i-1 end end;return 9
end
function S.cycle(m,time,out)
    local cycles={[18]=15,[15]=4,[12]=5,[9]=6,[6]=5,[3]=4};local cycle=cycles[time]
    if not cycle then return 0 end
    if time==18 or time==12 or time==6 then out('sound',1)end
    m.shot_ptr,m.last_id=0,0;return cycle
end
function S.basic(m,p,level,random,out)
    assert(level==0 or level==1,'TH05基础武器只拥有0/1级')
    if bit.band(S.cycle(m,p.shot_time,out),1)==0 then return end
    local s=S.add(m,p);if not s then return end
    if level==1 then S.velocity(s,(188+bit.band(random:next16(),7))%256)end;s.damage=10
end
function S.hitshot_from(m,index)
    local s=assert(m.entities[index]);local h=m.hitshots[m.hitshot_next];m.hitshot_next=m.hitshot_next<23 and m.hitshot_next+1 or 0;s.flag=2
    if h.age~=0 then return end
    h.age,h.pattern=1,s.pattern%256==20 and 28 or 32;h.x,h.y,h.px,h.py=s.x,s.y,s.px,s.py;h.vx,h.vy=trunc(s.vx/6),trunc(s.vy/6)
end
function S.update(m,c)
    m.alive_count,m.alive=0,{}
    for i=0,63 do local s=m.entities[i]
        if s.flag==2 then s.flag=0
        elseif s.flag~=0 then
            if s.flag==1 then
                if s.type==1 then
                    if s.age>=16 then s.type=0 end
                    if c.homing_x~=-15984 then
                        local target=M.angle(s.x,s.y,c.homing_x,c.homing_y);local delta=(s.angle-target)%256
                        if delta>=128 then delta=math.floor((256-delta)/4);s.angle=delta<3 and target or(s.angle+delta)%256
                        else delta=math.floor(delta/4);s.angle=delta<3 and target or(s.angle-delta)%256 end
                        S.velocity(s,s.angle)
                    end
                elseif s.type>=2 and s.type<=4 then
                    if s.type==2 then s.vx=M.word(s.vx+1)elseif s.type==3 then s.vx=M.word(s.vx-1)end;s.vy=M.word(s.vy-4)
                end
            end
            move(s)
            if not inside(s.x,s.y)then s.flag=2
            else m.alive[#m.alive+1]={x=s.x,y=s.y,index=i};m.alive_count=m.alive_count+1;s.age=(s.age+1)%256 end
        end
    end
    for i=0,23 do local h=m.hitshots[i]
        if h.age>=13 then h.age=0 end
        if h.age~=0 then
            move(h);if not inside(h.x,h.y)then h.age=18 else h.age=(h.age+1)%256;if h.age%3==1 then h.pattern=(h.pattern+1)%256 end end
        end
    end
end
function S.hittest(m,c,x,y,rx,ry,laser,random,out)
    assert(type(out)=='function','TH05自机弹命中缺少原请求服务')
    local left,top=M.word(x-rx),M.word(y-ry);local width,height=rx*2%65536,ry*2%65536;local hits,damage=0,0
    for _,a in ipairs(m.alive)do
        if(a.x-left)%65536<=width and(a.y-top)%65536<=height then
            hits=(hits+1)%256;assert(hits~=0,'TH05原同次命中数除法溢出');local s=m.entities[a.index]
            damage=(damage+math.max(1,math.floor((s.damage%256)/hits)))%65536;m.hit_spark_cycle=(m.hit_spark_cycle+1)%256
            if m.hit_spark_cycle%2~=0 then out('sparks',{x=a.x,y=a.y,radius=128,count=1})end
            if laser and(c.rank~=0 or c.frame_mod4==0)then
                local b=assert(c.bullet_template,'TH05反射弹缺少原共享模板');b.x,b.y,b.angle=a.x,a.y,random:next16()%256;out('bullet',{slot=0,template=b})
            end
            S.hitshot_from(m,a.index);a.x=-15984
        end
    end
    if not laser then
        if c.bombing~=0 then
            if c.against_boss~=0 then damage=math.floor(damage/4)end
            if c.frame_mod4==0 then damage=(damage+({3,4,15,3})[c.character+1])%65536 end
            if c.character==1 and c.bomb_frame>=16 and c.bomb_frame<80 and c.bomb_frame%4==0 and(c.player_x-left)%65536<=width and c.player_y%65536>=top%65536 then damage=(damage+22)%65536 end
        end
        if c.against_boss~=0 then
            if c.character<=0 or c.character>=3 then
                if c.stage_id==6 then damage=math.floor((damage*5%65536)/4)elseif c.character==0 then damage=math.floor((damage*8%65536)/7)end
            else damage=math.floor((damage*4%65536)/5)end
        else
            if c.stage_id==6 and c.character==0 then damage=math.floor((damage*4%65536)/5)end
            if c.character==3 then damage=math.floor((damage*4%65536)/5)end
        end
    end
    m.score_delta=(m.score_delta+damage)%4294967296;return damage
end
S.math=M
return S
