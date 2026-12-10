-- TH02 item/item.cpp：20槽、原半随机/死亡掉落、拾取资源及倍率计分。
local M=dofile('mod/GAME/original/pc98/th02_math.lua');local Q=dofile('mod/GAME/original/pc98/th02_score.lua');local N=dofile('mod/GAME/original/pc98/th02_pointnums.lua')
local I={};local ring={0,1,0,1,1,0,0,1,1,0};local patterns={68,69,70,71,87}
local overflow={1,1,2,3,4,5,6,7,8,9,10,20,30,40,50,60,70,80,90,100,150,200,250,300,350,400,450,500,550,600,650,700,750,800,850,900,950,1000,1050,1100,1200,1250,1280}
local levels={0,1,2,2,3,3,4,4,5,5,6,6,6,7,7,7,8,8,8,8,9}
function I.new()
    local m={entities={},pointnums=N.new(),big_override=0,skill=0,point_collected=0,ring_p=0,miss_gameover=false,semi_cycle=0,score_this_frame=0,collect_skill=0,frame=0,drop_cycle=0,left=0,top=0}
    for i=0,19 do m.entities[i]={flag=0,type=0,pos={[0]={x=0,y=0},[1]={x=0,y=0}},vy=0,vx=0,age=0}end;return m
end
function I.reset(m,c,random)
    m.ring_p=random:next8()%8;for i=0,19 do m.entities[i].flag=0 end;m.point_collected=0;N.reset(m.pointnums,c.rank);m.miss_gameover=false
end
function I.add(m,p,left,top,kind)
    if m.big_override~=0 and kind<2 then m.big_override=(m.big_override-1)%65536;kind=3 end
    if p.lives==5 and kind==4 then kind=2 end
    assert(kind>=0 and kind<5,'TH02道具类型越界');left,top=M.word(left),M.word(top*16)
    for i=0,19 do local e=m.entities[i]
        if e.flag==0 then e.flag,e.type,e.vy,e.vx,e.age=1,kind,-48,0,0;for page=0,1 do e.pos[page].x,e.pos[page].y=left,top end;return end
    end
end
function I.semirandom(m,p,left,top,random)
    if m.big_override~=0 then m.big_override=(m.big_override-1)%65536;I.add(m,p,left,top,3);return end
    local old=m.semi_cycle;m.semi_cycle=(old+1)%256;if old%3~=0 then return end
    local kind=random:next16()%512==18 and 2 or assert(ring[m.ring_p+1]);I.add(m,p,left,top,kind);m.ring_p=m.ring_p+1;if m.ring_p>=10 then m.ring_p=0 end
end
function I.miss(m,p,left,top,random)
    local added,need_big=0,true;local field=p.x<=128 and-1 or p.x<=256 and 0 or 1;left,top=M.word(left),M.word(top*16)
    for i=0,19 do local e=m.entities[i]
        if e.flag==0 then
            e.flag,e.age=1,0;for page=0,1 do e.pos[page].x,e.pos[page].y=left,top end
            if m.miss_gameover then e.type=3
            elseif need_big then e.type=random:next8()%(5-added)==0 and 3 or random:next8()%2;if e.type==3 then need_big=false end
            else e.type=random:next8()%2 end
            if field~=0 then e.vy,e.vx=({-80,-68,-56,-44,-32})[added+1],field*-2
            else e.vy,e.vx=({-56,-68,-80,-68,-56})[added+1],({-2,-1,0,1,2})[added+1]end
            added=added+1;if added>=5 then break end
        end
    end
end
function I.invalidate(m,c,sink)
    for i=0,19 do local e=m.entities[i]
        if e.flag~=0 then local p=e.pos[c.page_back];sink('invalidate',{x=p.x,y=math.floor(p.y/16),width=16,height=16})
            local front=e.pos[1-c.page_back];p.x,p.y=front.x,front.y;if e.flag==2 then e.flag=0 end
        end
    end;N.invalidate(m.pointnums,c,sink)
end
function I.power_update(p,sink)
    p.shot_level=assert(levels[math.floor(p.power/4)+1],'TH02原火力等级表越界');sink('hud_power')
end
function I.hittest(m,e,p,sink)
    local y=m.top;if y<p.y or y>M.word(p.y+24)then return false end
    local x=M.word(m.left-12);local function number(value)N.add(m.pointnums,x,y,value)end
    local function points(n)m.score_this_frame=Q.long(m.score_this_frame+n)end
    local function skill(n)m.collect_skill=(m.collect_skill+n)%256 end
    if e.type==0 then
        if p.power<80 then p.power=(p.power+1)%256;I.power_update(p,sink);p.power_overflow=0;points(1)
        else if p.power_overflow<42 then p.power_overflow=M.word(p.power_overflow+1)end;points(assert(overflow[p.power_overflow+1]));skill(1)end
        skill(1);number(assert(overflow[p.power_overflow+1]))
    elseif e.type==1 then
        m.point_collected=M.word(m.point_collected+1);local value
        if y<=64 then value=5120;skill(8)else value=M.word(2800-M.word(y*7))%65536;skill(value>=2000 and 4 or value>=1000 and 2 or 1)end;number(value);points(value)
    elseif e.type==2 then
        if p.bombs<5 then p.bombs=M.byte(p.bombs+1);points(1000);number(1000);sink('hud_bombs')else points(6553);number(6553);skill(16)end
    elseif e.type==3 then
        if p.power<70 then p.power=(p.power+10)%256;points(1);p.power_overflow=0
        else p.power_overflow=p.power_overflow<38 and M.word(p.power_overflow+5)or 42;p.power=80;points(assert(overflow[p.power_overflow+1]))end
        number(assert(overflow[p.power_overflow+1]));I.power_update(p,sink)
    elseif e.type==4 then if p.lives<5 then p.lives=M.byte(p.lives+1);sink('hud_lives');sink('sound',8)end
    else error('TH02拾取道具类型越界')end
    e.flag=2;sink('sound',13);if m.collect_skill>=32 then m.skill=M.word(m.skill+1);m.collect_skill=(m.collect_skill-32)%256 end;return true
end
function I.update(m,p,score,c,sink)
    m.frame=M.word(m.frame+1);m.score_this_frame=0
    for i=0,19 do local e=m.entities[i]
        if e.flag==1 then
            local pos=e.pos[c.page_back];if e.vy<=0 then pos.x=M.word(pos.x+e.vx)end;pos.y=M.word(pos.y+e.vy)
            m.left,m.top=pos.x,math.floor(pos.y/16);local skip=false
            if m.top<0 then m.top,pos.y=0,0
            elseif m.top>=384 then e.flag=2;m.drop_cycle=(m.drop_cycle+1)%256;if m.drop_cycle%16==0 then m.skill=M.word(m.skill-1)end;skip=true end
            if not skip and(m.left<=16 or m.left>=416)then e.flag=2;skip=true end
            if not skip then
                e.age,e.vy=M.word(e.age+1),M.word(e.vy+1)
                if p.hit==0 and m.left>=M.word(p.x-8)and m.left<=M.word(p.x+24)then skip=I.hittest(m,e,p,sink)end
                if not skip then m.top=M.word(m.top+c.scroll_line);if m.top>=400 then m.top=M.word(m.top-400)end;sink('draw16',{x=m.left,y=m.top,patnum=assert(patterns[e.type+1])})end
            end
        end
    end
    if m.score_this_frame~=0 then if c.rank>=2 then m.score_this_frame=Q.long(m.score_this_frame*2^(c.rank-1))end;score.delta=Q.long(score.delta+m.score_this_frame)end
    N.update(m.pointnums,c,sink)
end
return I
