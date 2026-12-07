-- luajit tools/stagetest-tests/patterns.lua；核对发射节拍、几何关系与长期叠波/回收。
local M=dofile('mod/GAME/stagetest_patterns.lua')
local pi=math.pi
local function near(a,b,msg) assert(math.abs(a-b)<1e-7,(msg or '')..': '..a..' / '..b) end
local function batch(id,frames,px,py)
    local s=M.new(id);local shots={}
    for _=1,frames or M.catalog[id].cycle do
        M.step(s,px or -48,py or -176,function(b) shots[#shots+1]=b end)
    end
    return shots,s
end
local counts={972,1024,1620,648,720,768,1440,192,864,1296,1296,1008,684,378,756,501,384,390,370,217,102,208}
for id=1,#M.catalog do
    local shots,state=batch(id)
    assert(#shots==counts[id],'一轮发数不符：'..id..' / '..#shots)
    for _,b in ipairs(shots) do
        assert(b.kind~='formation' and b.kind~='jelly','残留预描轮廓')
        local x,y=M.sample(b,b.born)
        assert(x>=-192 and x<=192 and y>=-224 and y<=224,'出生点越界：'..id)
        for t=b.born,b.born+700,7 do
            local a,c=M.sample(b,t)
            assert(a==a and c==c and math.abs(a)<1e6 and math.abs(c)<1e6,'非有限轨迹')
        end
    end
    assert(state.spawned==#shots)
end
-- 新批次弹型、尺寸与判定同步变化；每卡至少三种原贴图，并确实具有大小层次。
for id=19,22 do
    local shots=batch(id);local styles={};local n,minD,maxD=0,math.huge,0
    for _,b in ipairs(shots) do
        assert(b.sized)
        if not styles[b.style] then styles[b.style]=true;n=n+1 end
        local p=M.appearance(b)
        assert(p.a>0 and p.b>0 and p.a<=p.diameter/2 and p.margin>=p.diameter/2)
        minD=math.min(minD,p.diameter);maxD=math.max(maxD,p.diameter)
    end
    assert(n>=3 and maxD/minD>2,'缺少实际弹型/尺度层次：'..id)
end
-- 熔核分解的子块以母弹瞬时位置为起点；速度均值与名义贴图总面积保留。
do
    local shots=batch(19);local root=shots[1];local children={}
    for _,b in ipairs(shots) do
        if b.family==root.family and b.generation==1 then children[#children+1]=b end
    end
    assert(#children==3)
    local x,y=M.sample(root,72);local vx,vy,area=0,0,0
    for _,b in ipairs(children) do
        near(b.x,x);near(b.y,y);near(b.born,72)
        vx=vx+b.vx/3;vy=vy+b.vy/3;area=area+M.appearance(b).diameter^2
    end
    near(vx,root.vx);near(vy,root.vy+root.gravity*72)
    near(area,M.appearance(root).diameter^2)
    for _,id in ipairs({19,20}) do
        local state=M.new(id);local parents=0
        for _=1,M.catalog[id].cycle do
            M.step(state,0,-176,function(b) b.dead=true;parents=parents+1 end)
        end
        near(state.spawned,id==19 and 178 or 7,'消弹后生成延迟子弹')
        assert(#state.pending==0)
    end
end
-- 焰火大星、小星和米弹共享重力，每条细尾相对移动中心共线。
do
    local shots=batch(20);local group={}
    for _,b in ipairs(shots) do if b.kind=='spark' and b.family==0 and b.ray==0 then group[#group+1]=b end end
    assert(#group==3)
    local t=160;local a=t-group[1].born
    local cx=group[1].x+.12*math.sin(0)*a
    local cy=group[1].y-.7*a-.00375*a*a
    local x,y=M.sample(group[1],t)
    for _,b in ipairs(group) do
        local nx,ny=M.sample(b,t)
        near((nx-cx)*(y-cy)-(ny-cy)*(x-cx),0)
    end
end
-- 鱼首与各段细尾沿同一路径依次通过；逐段缩小，而非同时画一条鱼形。
do
    local shots=batch(22);local group={}
    for _,b in ipairs(shots) do if b.family==-1 then group[#group+1]=b end end
    assert(#group==6)
    table.sort(group,function(a,b) return a.born<b.born end)
    local x,y=M.sample(group[1],120)
    local diameter=math.huge
    for _,b in ipairs(group) do
        local xx,yy=M.sample(b,120+b.born)
        near(x,xx);near(y,yy)
        local nextD=M.appearance(b).diameter
        assert(nextD<diameter);diameter=nextD
    end
end
-- 归燕从同一点飞出，两翼分别保持等间距直线；不同速度层不靠预描轮廓定位。
do
    local shots=batch(14)
    for _,side in ipairs({-1,1}) do for layer=0,1 do
        local wing={}
        for _,b in ipairs(shots) do
            if not b.rain and b.born==0 and b.family==side and b.layer==layer and b.ray>=0 then
                wing[#wing+1]=b
            end
        end
        assert(#wing==4)
        for i=2,3 do
            local x0,y0=M.sample(wing[i-1],100)
            local x1,y1=M.sample(wing[i],100)
            local x2,y2=M.sample(wing[i+1],100)
            near(x2-x1,x1-x0);near(y2-y1,y1-y0)
        end
        near(wing[1].x,wing[4].x);near(wing[1].y,wing[4].y)
    end end
end
-- 同拍阵风的两档速度只有竖向差；共同风场不撕裂横向三列。
do
    local shots=batch(15)
    local a,b=shots[1],shots[2]
    local ax,ay=M.sample(a,150);local bx,by=M.sample(b,150)
    near(ax,bx);near(by-ay,(b.vy-a.vy)*150)
end
-- 回流在84弹龄横向转折而位置连续；鲸歌同拍同源的32点仍是平移扩张圆。
do
    local b=batch(16)[1]
    local l,y=M.sample(b,83);local x,cy=M.sample(b,84);local r,ry=M.sample(b,85)
    near(l,r);assert((x-l)*b.vx>0)
    local echoes=batch(17)
    for _,age in ipairs({0,100,220}) do
        local cx,cy=0,0
        for i=1,32 do local x,y=M.sample(echoes[i],age);cx=cx+x/32;cy=cy+y/32 end
        for i=1,32 do
            local x,y=M.sample(echoes[i],age)
            near(math.sqrt((x-cx)^2+(y-cy)^2),24+.36*age)
        end
    end
end
-- 海雪在120弹龄切换末速，位置和连续时间速度均连续，出生处没有跳变。
do
    local b=batch(18)[1]
    local x,y=M.sample(b,120)
    local xx,yy=M.sample(b,121)
    near(yy-y,-1.9)
    local eps=1e-5
    local _,yl=M.sample(b,120-eps)
    near((y-yl)/eps,-1.9,'海雪末速连续')
end
-- 三臂枪：同一细流的三档速度比；6帧、6°步进；末拍到下一轮首拍间隔90帧。
do
    local shots=batch(1,301)
    near(shots[1].born,0);near(shots[28].born,6)
    near(shots[973].born,300);near(shots[972].born,210)
    local b,c=shots[1],shots[28]
    near(math.atan2(c.vy,c.vx)-math.atan2(b.vy,b.vx),6*pi/180)
end
-- 双焦散：不同拍、不同出膛点在共同的T192到达已锁定焦点。
do
    local shots=batch(2)
    for _,b in ipairs(shots) do
        local x,y=M.sample(b,192);near(x,b.focus_x);near(y,-16);near(b.arrival,192)
    end
    near(shots[#shots].born,120)
end
-- 开普勒等面积；每六颗彗星的速度与加速度成比例，飞行中始终共线。
for t=0,359 do
    local x,y,e,dx,dy=M.kepler(t)
    near(e-.5*math.sin(e),-pi/2+2*pi*t/360)
    near((x*dy-(y-112)*dx)/2,96*96*math.sqrt(.75)*pi/360)
end
do
    local shots=batch(3)
    for j=2,6 do
        local x,y=M.sample(shots[j],180);local a,b=M.sample(shots[1],180)
        near((x-shots[j].x)*(b-shots[1].y)-(y-shots[j].y)*(a-shots[1].x),0)
    end
end
-- 等角涡在释放帧保持位置和离散速度连续；下一波反向但旧波不改参数。
do
    local shots=batch(5,301)
    assert(shots[1].hand==1 and shots[721].hand==-1)
    for i=1,720 do
        local b=shots[i];local x,y=M.sample(b,b.born+179)
        local nx,ny=M.sample(b,b.born+180);local xx,yy=M.sample(b,b.born+181)
        near(nx-x,xx-nx);near(ny-y,yy-ny)
    end
end
-- 同拍同分支的16颗水母弹是真正的平移圆；后拍速度更大，制造追叠。
do
    local shots=batch(6)
    for i=1,16 do
        local x,y=M.sample(shots[i],160)
        near(x-shots[i].x,shots[1].vx*160);near(y-shots[i].y,shots[1].vy*160)
    end
    assert(math.abs(shots[33].vy)>math.abs(shots[1].vy))
end
-- 反射在真实版边发生，保留越界余量，y位移连续。
do
    local b=batch(9)[1]
    local hit=(-184-b.x)/b.vx
    local x,y=M.sample(b,hit);near(x,-184)
    local xl,yl=M.sample(b,hit-.25);local xr,yr=M.sample(b,hit+.25)
    near(xl,xr);near(yr-yl,b.vy*.5)
end
-- 六重花序：同拍轮廓转60°后回到同一集合，单弹始终匀速直线。
do
    local shots=batch(10);local a=pi/3
    for i=1,60 do
        local b,c=shots[i],shots[i+12]
        local x,y=M.sample(b,80);local nx,ny=M.sample(c,80)
        local cy=112-1.35*80
        near(nx,x*math.cos(a)-(y-cy)*math.sin(a))
        near(ny-cy,x*math.sin(a)+(y-cy)*math.cos(a))
        local ax,ay=M.sample(b,79);local xx,yy=M.sample(b,81)
        near(xx-x,x-ax);near(yy-y,y-ay)
    end
end
-- 分叉不瞬移；被Bomb清掉的母弹不在60帧后复活成子弹。
do
    local shots=batch(12)
    for _,child in ipairs(shots) do
        if child.generation and child.generation>0 then
            local found=false
            for _,parent in ipairs(shots) do
                if parent.family==child.family and parent.generation==child.generation-1
                    and child.born==parent.born+60 then
                    local x,y=M.sample(parent,child.born)
                    if math.abs(x-child.x)<1e-7 and math.abs(y-child.y)<1e-7 then found=true end
                end
            end
            assert(found,'分叉位置不连续')
        end
    end
    local state=M.new(12)
    for t=0,299 do M.step(state,0,-176,function(b) if b.generation==0 then b.dead=true end end) end
    near(state.spawned,144,'已消母弹复活')
end
-- 持续45秒，按运行时边界回收；核查叠波确实发生且对象数不持续累积。
for id=1,#M.catalog do
    local s=M.new(id);local live={};local peak,lower,total,samples,overlap=0,0,0,0,false
    for t=0,2699 do
        M.step(s,0,-176,function(b) live[#live+1]=b end)
        local visible,low,old,new=0,0,false,false
        local start=t-t%M.catalog[id].cycle
        for i=#live,1,-1 do
            local b=live[i];local x,y,_,done=M.sample(b,t)
            local margin=M.appearance(b).margin
            if done or x< -192-margin or x>192+margin or y< -224-margin or y>224+margin then
                b.dead=true;table.remove(live,i)
            elseif t-b.born>=12 and x>=-192 and x<=192 and y>=-224 and y<=224 then
                visible=visible+1
                if y< -96 then low=low+1 end
                if b.born<start then old=true else new=true end
            end
        end
        peak=math.max(peak,#live)
        if t>=720 then
            total=total+visible;lower=lower+low;samples=samples+1
            overlap=overlap or old and new
        end
    end
    assert(peak<2500,'对象数量超出构图预算：'..id)
    if id>=13 then assert(peak<900,'新批次对象规模过大：'..id) end
    assert(lower/samples>(id>=19 and 8 or 25),'下半场长期缺少弹幕：'..id)
    assert(overlap,'新旧波没有实际交叠：'..id)
    print(('卡%02d 屏内均值%.0f 下半场均值%.0f 对象峰值%d'):format(id,total/samples,lower/samples,peak))
end
local P=dofile('mod/original_practice.lua');local C=dofile('mod/content.lua')
assert(P.canStart('stagetest@MathTest',false) and P.allowed(100))
local chapters=P.chapters(100)
assert(#chapters==11 and #chapters[1].math_cards==22 and #chapters[2].math_cards==4 and #chapters[3].math_cards==6)
for i=4,11 do
    assert(#chapters[i].math_cards==(i>=10 and 2 or 3))
    for _,id in ipairs(chapters[i].math_cards) do assert(M.catalog[id].theme==i-3) end
end
assert(not C.levels[100] and #C.stages==12)
DeSerialize=function(v)return v end
local record={stageName='stagetest@MathTest',stageExtendInfo={__math_stage_version=4,math_stage_cards={1,12}}}
assert(C.supportsRecord(record))
_sc_pr_table={[100]={}}
for i=1,#M.catalog do _sc_pr_table[100][i]={sc_group={{card={math_index=i}}}} end
record.stageName='Spell Practice@Spell Practice'
record.stageExtendInfo.sc_group={100,12};record.stageExtendInfo.math_stage_cards={12}
assert(C.supportsRecord(record))
record.stageExtendInfo.math_stage_cards={1};assert(not C.supportsRecord(record))
record.stageExtendInfo.math_stage_cards={12}
record.stageExtendInfo.__math_stage_version=3;assert(not C.supportsRecord(record))
record.stageExtendInfo.__math_stage_version=4;record.stageExtendInfo.math_stage_cards={18}
record.stageExtendInfo.sc_group={100,18};assert(not C.supportsRecord(record))
record.stageExtendInfo.__math_stage_version=M.VERSION;assert(C.supportsRecord(record))
record.stageExtendInfo.__math_stage_version=5;assert(C.supportsRecord(record))
record.stageExtendInfo.sc_group={100,22};record.stageExtendInfo.math_stage_cards={22}
assert(not C.supportsRecord(record));record.stageExtendInfo.__math_stage_version=M.VERSION
assert(C.supportsRecord(record))
print('stagetest：节拍、会聚、等面积、共线、平移圆、六重对称、释放/分叉连续性、消弹与长期叠波通过')
