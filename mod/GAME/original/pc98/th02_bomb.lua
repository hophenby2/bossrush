-- TH02 player/bombanim.cpp与bomb.cpp的状态、原三型动画和有序绘制请求。
local M=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit')
local B={};local column_speeds={4,3,3,2,2,1,1,0,0,2,3,2,1,0,1,2,1,0,0,0,2,3,3,2,3,1,2,0,0,1,1,2,2,3,1,2,3,2,1,0,1,1,2,2,3,3,4,4}
function B.new(options)
    local m={bombing=false,frame=0,stage_used=0,total_used=0,cx=0,cy=0,circle_frame=0,circle_done=0,scroll={[0]=0,[1]=0},
        columns={},ages={},particles={},old0={r=0,g=0,b=0},old3={r=0,g=0,b=0},tile_a=0,tile_b=0,tile_c=0,row_b=0,repairs=0,options=options or{}}
    for i=0,49 do m.columns[i]={x=0,y=0};m.ages[i]=0 end;for i=0,31 do m.particles[i]={x=0,y=0}end;return m
end
function B.load(m,bombs,bomb1)
    assert(#bombs==1112 and bombs:sub(1,5)=='BFNT'..string.char(26),'TH02 BOMBS.BFT身份/长度不符')
    m.bombs=bombs:sub(33);if bomb1 then assert(#bomb1==5264,'TH02 BOMB1.BFT长度不符');m.bomb1=bomb1:sub(81)end
end
function B.stage_reset(m)m.stage_used,m.bombing=0,false end
local function copy(to,from)to.r,to.g,to.b=from.r,from.g,from.b end
local function palette(c,sink)
    local colors={};for i=0,15 do local q=assert(c.palette[i]);colors[i]={r=q.r,g=q.g,b=q.b}end;sink('palette',{tone=c.palette_tone,colors=colors})
end
local function rgb(c,index,r,g,b)local q=assert(c.palette[index]);q.r,q.g,q.b=r%256,g%256,b%256 end
local function clear(host)assert(host and host.clear_bullets,'TH02 Bomb缺少原子弹清除服务');host.clear_bullets()end
function B.start(m,p,c,sink,host)
    if not m.bombing and p.bombs~=0 then
        m.bombing,p.bomb_invincible,p.bombs=true,true,M.byte(p.bombs-1);sink('hud_bombs');m.frame=0;m.stage_used,m.total_used=(m.stage_used+1)%256,(m.total_used+1)%256
        sink('sound',9);m.cx,m.cy,m.circle_frame,m.circle_done=220,196,0,0;clear(host)
    end
end
local function circle(m,frame,radius,sink)
    for i=0,63 do local x,y=M.polar(frame+i*4,radius);sink('circle_point',{x=M.word(x+m.cx),y=M.word(y+m.cy)})end
end
function B.invalidate(m,kind,c,sink)
    if not m.bombing then return end
    if m.circle_frame>1 then
        m.frame=M.word(m.frame-1);local radius=M.word(256-m.frame*8)
        for i=0,63 do local x,y=M.polar(m.frame+i*4,radius);x,y=M.word(x+m.cx),M.word(y+m.cy)
            if y>8 and y<384 then sink('invalidate',{x=x,y=y,width=8,height=8})end
        end
        if m.frame>=32 then m.circle_frame=0 end;m.frame=M.word(m.frame+1)
    end
    if m.circle_done==1 and m.frame<=32 or kind==0 and(m.frame==136 or m.frame==137)or kind==1 and(m.frame==164 or m.frame==165)or kind==2 and(m.frame==112 or m.frame==113)then c.tiles_all=true end
end
local function particles(m,c,random,sink)
    local first=m.frame%16*2
    for i=first,first+1 do local q=m.particles[i];q.x,q.y=random:next16()%384+32,random:next16()%368+16;m.ages[i]=1 end
    for i=0,31 do
        if m.ages[i]~=0 then
            if m.frame%4==i%4 then m.ages[i]=(m.ages[i]+1)%256;if m.ages[i]>=5 then m.ages[i]=0 end end
            if m.ages[i]~=0 then local q=m.particles[i];sink('particle',{x=q.x,y=q.y,cel=m.ages[i]-1})end
        end
    end
end
local function bft(m,sink)
    local cel=math.floor((m.frame-1)/2);local bytes=assert(m.bombs,'TH02 Bomb图块尚未装载')
    if cel==15 then
        -- 原分配只有15帧，frame31却读取第16帧的72个DOS堆字节。
        -- 只对这个已核实的资源/帧边界显式修复，保持最后一帧；其他越界仍报错。
        assert(m.options.repair_bombs_last_frame,'TH02原BOMBS.BFT第16帧越界，需要明确启用已知边界修复');cel=14;m.repairs=m.repairs+1
    end
    assert(cel>=0 and cel<15,'TH02 Bomb图块帧越界')
    local at=cel*72+1
    for y=16,399,16 do for part=0,2 do sink('bft_tiles',{x=32+part*128,y=y,dots=assert(bytes:byte(at))});at=at+1 end end
end
local function fill(sink)sink('fill',{left=32,top=0,right=415,bottom=399})end
local function rolled(y,c)y=M.word(y+c.scroll_line);return y>=400 and M.word(y-400)or y end
local function a(m,c,random,sink,host)
    local f=m.frame;sink('grcg',0)
    if f==1 then copy(m.old0,c.palette[0]);copy(m.old3,c.palette[3]);rgb(c,3,64,16,64);palette(c,sink)end
    if f<32 then sink('grcg',3);bft(m,sink)
    elseif f==32 then copy(c.palette[3],m.old3);rgb(c,0,128,0,128);palette(c,sink);m.tile_a,c.tile_mode=c.tile_mode,2;fill(sink)
    elseif f<136 then
        if f>64 then sink('grcg',11)end;fill(sink);sink('grcg_off')
        if f<=64 then
            local n=256-f*4;rgb(c,0,n,0,n)
            if f==64 then c.palette_tone=200;palette(c,sink);rgb(c,0,255,255,255)end;palette(c,sink)
        else
            sink('sparks',{x=212,y=190,speed=50,count=1,unused=false})
            if f==70 then c.palette_tone=100;palette(c,sink)
            elseif not c.reduce_effects or f%2==1 then sink('pi',{x=112,y=rolled(90,c),slot=1})end
            if f>=86 then local n=f%3~=0 and 255 or 160;rgb(c,0,n,n,n);c.palette_tone=M.word(f*2-72);palette(c,sink);if f>111 then c.slowdown=2 end end
        end
        if f<86 then sink('grcg',15);if f%4==0 then sink('sound',15)end;particles(m,c,random,sink)end
        if f==86 then sink('sound',17)end
    elseif f==136 then copy(c.palette[0],m.old0);palette(c,sink);sink('sound',16);c.tile_mode,c.slowdown,c.palette_tone=m.tile_a,1,200;palette(c,sink);clear(host)
    elseif f<156 then c.palette_tone=M.word(880-f*5);palette(c,sink)
    else sink('grcg_off');return true end
    sink('grcg_off');return false
end
local function row(m,sink)
    local bytes=assert(m.bomb1,'TH02 B型Bomb图块尚未装载');local at=m.row_b*288+1
    for y=1,23 do for x=4,51,4 do local n=assert(bytes:byte(at),'TH02 B型Bomb行越界');at=at+1
        sink('text',{x=x,y=y,text='  ',attribute=n>=16 and 0x45 or 0xe1});sink('text',{x=x+2,y=y,text='  ',attribute=n%16~=0 and 0x45 or 0xe1})
    end end
end
local function b(m,c,random,sink,host)
    local f=m.frame;sink('grcg',15)
    if f<32 then bft(m,sink)
    elseif f==32 then m.row_b=0;m.tile_b,c.tile_mode=c.tile_mode,2;fill(sink)
    elseif f<132 then
        if f>32 and f%4==0 then
            if f%8==4 then sink('sound',16)end;row(m,sink);m.row_b=(m.row_b+1)%256
            if m.row_b>=18 then sink('overlay_wipe');m.frame=132 end
        end
        fill(sink);sink('grcg',4);particles(m,c,random,sink)
    elseif f<164 then
        fill(sink);c.slowdown=2;if not c.reduce_effects or f%2==1 then sink('grcg_off');sink('pi',{x=32,y=rolled(84,c),slot=1})end
        if f%4==0 then sink('sound',15)end
        local frame=f<=140 and f-132 or f<=148 and f-140 or f<=156 and f-148 or f-156
        sink('grcg',14);circle(m,frame,frame*32,sink);sink('grcg_off');c.palette_tone=M.word(596-f*3);palette(c,sink)
    elseif f==164 then sink('sound',16);c.tile_mode,c.slowdown,c.palette_tone=m.tile_b,1,200;palette(c,sink);clear(host)
    elseif f<184 then c.palette_tone=M.word(1020-f*5);palette(c,sink)
    else sink('grcg_off');return true end
    sink('grcg_off');return false
end
local function cc(m,c,random,sink,host)
    local f=m.frame;sink('grcg',2)
    if f<32 then bft(m,sink)
    elseif f==32 then m.tile_c,c.tile_mode=c.tile_mode,2;fill(sink);for i=0,47 do m.columns[i].y=20 end;sink('sound',17)
    elseif f<100 then
        fill(sink);if f>=80 then c.palette_tone=M.word(f*5-300);palette(c,sink);c.slowdown=2 end
        sink('grcg',14);particles(m,c,random,sink);sink('grcg',1)
        for i=0,47 do local q=m.columns[i];q.y=M.word(q.y+column_speeds[i+1]);sink('smear',{x=i*8+32,y=q.y})end
    elseif f<112 then
        c.palette_tone=100;palette(c,sink)
        if f%2==1 then sink('grcg_off');sink('pi',{x=32,y=rolled(16,c),slot=1});sink('sound',16)else sink('grcg',15);fill(sink)end
    elseif f==112 then c.tile_mode,c.slowdown,c.palette_tone=m.tile_c,1,200;palette(c,sink);clear(host)
    elseif f<128 then c.palette_tone=M.word(740-f*5);palette(c,sink)
    else sink('grcg_off');return true end
    sink('grcg_off');return false
end
function B.update(m,p,kind,c,random,sink,host)
    if not m.bombing then return end;m.frame=M.word(m.frame+1);local done=false
    if m.circle_done==0 then
        if m.frame<=32 then
            m.circle_frame=M.word(m.circle_frame+1);m.scroll[c.page_back]=c.scroll_line;sink('grcg',15);circle(m,m.frame,M.word(256-m.frame*8),sink);sink('grcg_off')
        elseif m.circle_frame==0 then m.frame=0;m.circle_done=M.word(m.circle_done+1)end
    elseif m.circle_done==1 then
        assert(kind==0 or kind==1 or kind==2,'TH02未知Bomb');done=(kind==0 and a or kind==1 and b or cc)(m,c,random,sink,host)
    end
    if done then m.bombing,p.bomb_invincible,p.invincibility=false,false,70;c.palette_tone=100;sink('palette_100')end
end
return B
