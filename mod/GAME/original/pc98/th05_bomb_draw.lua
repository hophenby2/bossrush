-- TH05四机体Bomb原动画；共享480字节union，保留灵梦尾节点错位和越界只读别名。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local ffi=require('ffi');local bit=require('bit');local B={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function B.new()return{bytes=ffi.new('uint8_t[544]')}end
local function get(m,at)if at>=480 and m.tail_word then return m.tail_word(at)end;return M.word(m.bytes[at]+m.bytes[at+1]*256)end
local function put(m,at,n)n=n%65536;m.bytes[at],m.bytes[at+1]=n%256,math.floor(n/256)end
local function copy(m,to,from)put(m,to,get(m,from));put(m,to+2,get(m,from+2))end
local function plane(m,node,color,out)local a=node*10;out('plane_sprite',{left=trunc(get(m,a)/16),top=trunc(get(m,a+2)/16),pattern=179,pattern_plane=0,put_plane=192+15-color})end
function B.reimu(m,c,random,out)
    if c.bomb_frame==32 then
        for i=0,5 do
            local head,trail=i*80,(7+i*4)*10;put(m,head,512+random:next16()%5120);put(m,head+2,random:next16()%5888)
            for j=0,6 do copy(m,trail-j*10,head)end
            local speed=160+bit.band(random:next16(),127);local angle=(64+random:next16()%48-24)%256;local vx,vy=M.polar(angle,speed);put(m,head+4,vx);put(m,head+6,vy)
        end
    end
    for i=0,5 do
        local head=i*80;for j=7,1,-1 do copy(m,head+j*10,head+(j-1)*10)end
        put(m,head,get(m,head)+get(m,head+4));put(m,head+2,get(m,head+2)+get(m,head+6))
        if get(m,head)<=512 or get(m,head)>=5632 then put(m,head+4,-get(m,head+4))end
        if get(m,head+2)>=6400 then put(m,head+2,get(m,head+2)-6400)end
        plane(m,i*8+6,6,out);plane(m,i*8+4,6,out);plane(m,i*8+2,6,out);plane(m,i*8,7,out)
        if c.bomb_frame<=112 and c.frame_mod8==i then local next_head=head+140;out('circle_grow',{x=get(m,next_head),y=M.word(get(m,next_head+2)+256)})end
    end
end
function B.marisa(m,c,out)
    if c.bomb_frame==16 then c.palette_tone,c.palette_changed=100,1;for i=0,7 do put(m,i*10,-999)end end
    if c.bomb_frame%4==0 then
        local at=bit.band(trunc((c.bomb_frame-16)/4),7)*10;put(m,at,c.player_x);put(m,at+2,c.player_y);out('player_sparks_circle');put(m,at,c.player_x);put(m,at+2,c.player_y);put(m,at+6,24);out('sound',15);c.palette_tone=170
    else c.palette_tone=100 end
    out('palette_show');out('grcg_mode',192)
    for i=0,7 do local at=i*10;if get(m,at)~=-999 then
        local x,y,r=trunc(get(m,at)/16)+32,trunc(get(m,at+2)/16)+16,get(m,at+6);local half=trunc(r/2)
        for j,color in ipairs({8,9,15})do out('grcg_color',color);out('boxfill',{left=x-half,top=16,right=x+half,bottom=y});half=half-1 end
        out('circlefill',{x=x,y=y,radius=r%65536});r=M.word(r-1);put(m,at+6,r);if r<4 then put(m,at,-999)end
    end end;out('grcg_off')
end
function B.mima(m,c,random,out)
    if c.bomb_frame==1 then c.palette_tone,c.palette_changed=100,1;for i=0,7 do put(m,i*10,-999)end end
    if c.bomb_frame%4==0 then local at=bit.band(trunc((c.bomb_frame-16)/4),7)*10;put(m,at,c.player_x);put(m,at+2,c.player_y);put(m,at+6,256);m.bytes[at+8]=random:next16()%256 end
    for i=0,7 do local at=i*10;if get(m,at)~=-999 then
        local x,y=M.polar(m.bytes[at+8],get(m,at+6));put(m,at,224+x);put(m,at+2,117+y);out('circlefill',{x=get(m,at),y=get(m,at+2),radius=trunc(get(m,at+6)/2)%65536})
        put(m,at+6,get(m,at+6)-16);if get(m,at+6)<4 then put(m,at,-999)end
    end end
end
function B.yuuka(m,c,out)
    if c.bomb_frame==32 then put(m,6,16)end
    for i=0,15 do
        local x,y=M.polar(m.bytes[8],get(m,6));put(m,0,192+x);put(m,2,160+y)
        if get(m,0)>=0 and get(m,0)<=384 and get(m,2)>=0 and get(m,2)<=336 then out('plane_sprite',{left=get(m,0),top=get(m,2),pattern=179,pattern_plane=0,put_plane=65472})end
        m.bytes[8]=(m.bytes[8]+16)%256
    end;m.bytes[8]=(m.bytes[8]+2)%256;put(m,6,get(m,6)+2)
end
function B.render(m,c,random,out)
    local char,frame=c.character,c.bomb_frame
    out('cdg',{left=({80,112,64,96})[char+1],top=char==2 and 64 or 16,slot=0});out('bomb_backdrop',char)
    if char==0 then
        B.reimu(m,c,random,out);c.circles_color=9
        if frame<=64 then c.palette_tone,c.palette_changed=(196-(frame-32)*3)%65536,1;return end
        if frame<=112 and c.frame_mod4==0 then out('sound',9)end
    elseif char==1 then
        if frame<16 then c.palette_tone,c.palette_changed=(196-frame*6)%65536,1 else B.marisa(m,c,out);c.shot_time=255 end
    elseif char==2 then
        out('grcg_setcolor',{mode=192,color=7});for _,x in ipairs({209,238})do out('vline',{x=x,top=16,bottom=63});out('vline',{x=x,top=336,bottom=383})end
        out('grcg_color',6);for _,x in ipairs({208,239})do out('vline',{x=x,top=16,bottom=63});out('vline',{x=x,top=336,bottom=383})end
        out('grcg_color',15);B.mima(m,c,random,out);local radius=224-frame;if radius>0 then out('circle',{x=224,y=117,radius=radius})end
        out('grcg_off');c.palette_tone,c.palette_changed=(100+frame)%65536,1
    else
        B.yuuka(m,c,out);c.circles_color=9
        if frame<=64 then c.palette_tone,c.palette_changed=(196-(frame-32)*3)%65536,1;return end
        if frame%4==0 then out('sound',9);c.palette_tone=150 elseif frame%4==2 then c.palette_tone=100 else return end;out('palette_show')
    end
end
B.get,B.put=get,put
return B
