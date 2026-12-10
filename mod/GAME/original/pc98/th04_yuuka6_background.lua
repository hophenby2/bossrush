-- TH04 port64/yuuka6_background.cpp，N0zoM1z0 MIT：分段棋盘、56粒子及原平面单色写入。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local bit=require('bit')
local B={}
local function trunc(n)local v=n<0 and math.ceil(n)or math.floor(n);return v==0 and 0 or v end
function B.checkerboard()return{segment=0xaf30,bottom=0x4b0,top=0x9b0,dark_x=4,passes=2,stores={}}end
function B.prepare_checkerboard(s)
    assert(s.segment>=0xa850 and s.segment<=0xaf6c,'幽香棋盘段地址超出可见布局');s.stores={}
    local remaining,color,x=s.passes,0,s.dark_x
    repeat
        local segment,offset=s.segment,(x+s.bottom)%65536
        while true do
            repeat
                for column=0,5 do s.stores[#s.stores+1]={offset=(segment-0xa800)*16+offset,color=color};offset=(offset+8)%65536 end
                offset=(offset-128)%65536
            until V.wrap(offset)<0
            x=bit.bxor(x,12);segment=(segment-160)%65536
            if V.wrap(segment)>V.wrap(0xa850)then offset=(x+2480)%65536
            elseif segment==0xa7b0 then break
            else segment,offset=0xa850,(x+s.top)%65536 end
        end
        remaining=(remaining-1)%256;color,x=1,bit.bxor(s.dark_x,12)
    until remaining==0
    s.segment,s.bottom=(s.segment-20)%65536,(s.bottom+320)%65536
    if V.wrap(s.segment)<V.wrap(0xaee0)then s.segment,s.bottom,s.dark_x=0xaf6c,320,bit.bxor(s.dark_x,12)end
    s.top=(s.top-320)%65536;if V.wrap(s.top)<0 then s.top=2480 end
end
function B.new()
    local s={shapes={},pattern=120,flyout_speed=16,state=0,fade=0,palette_latch=0,palette_changed=0,palette_zero={0,0,0},clip=0,boss_bb=0,current_bb=0,board=B.checkerboard(),draws={}}
    for i=0,56 do s.shapes[i]={x=0,y=0,angle=0,speed=0}end;return s
end
function B.clip_shape(q,clip,speed)
    if clip==1 then
        q.speed=(q.speed+1)%256;if q.x<=-128 or q.x>=6272 or q.y<=-128 or q.y>=6144 then q.x,q.y,q.speed=3072,2944,speed%256 end
    elseif clip==2 then
        if q.x<=-128 then q.x=V.wrap(q.x+6400)elseif q.x>=6272 then q.x=V.wrap(q.x-6400)end
        if q.y<=-128 then q.y=V.wrap(q.y+6272)elseif q.y>=6144 then q.y=V.wrap(q.y-6272)end
    else error('幽香背景裁剪回调未初始化')end
end
local function draw(s,kind,value,x,y)s.draws[#s.draws+1]={kind=kind,x=x or 0,y=y or 0,value=(value or 0)%65536}end
function B.particles(s,phase,random)
    if s.fade==0 then if s.state==0 or s.state==8 or s.state==12 then s.clip=2 elseif s.state==6 or s.state==10 then s.clip=1 end end
    draw(s,0,192);local fade=s.fade<128 and s.fade or 255-s.fade;draw(s,1,s.state<16 and 8 or 9)
    if s.state<16 then
        if s.state%2==1 then s.palette_zero[1],s.palette_zero[3]=fade,fade else s.palette_zero[3]=math.floor(fade*3/2)%256 end
    elseif s.palette_latch==0 then s.palette_zero={0,0,math.floor(fade*3/2)%256};if fade>=127 then s.palette_latch=1 end end;s.palette_changed=1
    local function set_motion(angle,speed)for i=0,55 do s.shapes[i].angle,s.shapes[i].speed=angle,speed end end
    local function outward(speed)for i=0,55 do local q=s.shapes[i];q.angle,q.speed=V.angle(3200,3072,q.x,q.y),speed end end
    local function scatter(diagonal,speed)for i=0,55 do local q=s.shapes[i];q.x,q.y=random:next16()%6144,random:next16()%5888;q.angle,q.speed=diagonal and(random:next16()%16-72)%256 or 64,speed end end
    local function toggle()s.state=(s.state+(s.state%2==1 and -1 or 1))%256 end
    local function inc()s.fade=(s.fade+1)%256 end
    if s.state<=3 then
        if phase>2 then inc();if s.fade>=254 then s.pattern,s.state=120,4;set_motion(64,64);s.fade,s.flyout_speed=255,64 end
        elseif s.fade==255 then s.pattern,s.state=(s.pattern+1)%65536,(s.state+1)%256;if s.state>=4 then s.state,s.pattern=0,120 end;for i=0,55 do s.shapes[i].angle=(128-s.shapes[i].angle)%256 end end
    elseif s.state<=5 then
        if phase>4 then inc();if s.fade>=254 then s.pattern,s.state=120,6;outward(16);s.flyout_speed,s.fade=16,255 end
        elseif s.fade==255 then toggle()end
    elseif s.state==6 or s.state==7 or s.state==10 or s.state==11 then
        if phase==7 or phase==8 or phase==11 or phase==12 then inc();if s.fade>=254 then s.pattern,s.state=120,s.state<10 and 8 or 12;scatter(true,72);s.flyout_speed,s.fade=64,255 end
        elseif s.fade==255 then toggle()end
    elseif s.state==8 or s.state==9 or s.state==12 or s.state==13 then
        if phase==9 or phase==10 or phase>=13 then inc();if s.fade>=254 then s.pattern,s.state=120,s.state<12 and 10 or 14;outward(s.state==14 and 64 or 16);s.flyout_speed,s.fade=64,255 end
        elseif s.fade==255 then toggle()end
    elseif s.state<=15 then
        for i=0,55 do s.shapes[i].angle=(s.shapes[i].angle+(s.state==14 and 2 or -2))%256 end
        if phase>=15 then inc();if s.fade>=254 then s.pattern,s.state,s.fade=124,16,255;scatter(false,192);s.flyout_speed=192 end
        elseif s.fade==255 then toggle()end
    elseif s.state==16 and phase>=254 then s.pattern,s.state,s.fade=125,17,255;set_motion(64,16);s.flyout_speed=16 end;inc()
    for i=0,55 do local q=s.shapes[i];local dx,dy=V.polar(q.angle,q.speed);q.x,q.y=V.wrap(q.x+dx),V.wrap(q.y+dy);B.clip_shape(q,s.clip,s.flyout_speed)end
    for i=0,55 do local q=s.shapes[i];draw(s,5,s.pattern+(s.state>=17 and i%3 or 0),V.wrap(math.floor(q.x/16)+24),V.wrap(math.floor(q.y/16)+8))end;draw(s,6)
end
function B.prepare_render(s,phase,clock,random)
    s.draws={};draw(s,0,128)
    local function fill()draw(s,1,1);draw(s,2)end
    local function checker()draw(s,3);B.prepare_checkerboard(s.board)end
    if phase==0 then
        fill();draw(s,6);if clock~=2 then return end
        for i=0,55 do local q=s.shapes[i];q.x,q.y,q.angle,q.speed=random:next16()%6144,random:next16()%5888,96,16 end;s.flyout_speed,s.pattern,s.state,s.fade=16,120,0,0;return
    end
    if phase==1 then
        local cel=trunc(clock/4)%256;draw(s,1,1);if cel<8 then draw(s,2)else checker()end;s.current_bb=s.boss_bb;draw(s,4,cel);return
    end
    if phase<254 then checker()else fill();draw(s,6)end;B.particles(s,phase,random)
end
function B.update_particles(s,phase,random)s.draws={};B.particles(s,phase,random)end
function B.raster_mono(mask,left,top,color,put)
    local x=left%65536;local start=(top*80+math.floor(x/8))%65536
    for y=0,15 do for pixel=0,15 do
        if bit.band(mask[y*2+math.floor(pixel/8)+1],bit.rshift(128,pixel%8))~=0 then
            local byte=(start+y*80+math.floor((x%8+pixel)/8))%65536
            if byte<32000 then local position=byte*8+(x%8+pixel)%8;put(position%640,math.floor(position/640),color%16)end
        end
    end end
end
return B
