-- TH05 tile/*；50×32半图块脏标记、原前24列、逐WORD显存复制请求。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local bit=require('bit');local T={}
local function load(n)return dofile('mod/GAME/original/pc98/th05_'..n..'.lua')end
local Overlay,Bullets,Enemies,Items,Sparks,Points,Mid=load('overlay'),load('bullets'),load('enemies'),load('items'),load('sparks'),load('pointnums'),load('midboss')
function T.new()local t={dirty={},width=0,height=0,left=0};for i=0,1599 do t.dirty[i]=0 end;return t end
function T.all(t,value)for i=0,1599 do t.dirty[i]=value end end
function T.invalidate(t,w,x,y,width,height)
    t.width,t.height=width%65536,height%65536;local left=M.word(math.floor(M.word(x)/16)-math.floor(t.width/2));if left>=384 then return end
    local cell=math.max(0,math.floor(left/16));local span=M.word((left<0 and left or left%16)+t.width-1);if span<0 then return end
    t.left=cell;local cols=math.floor(span/16)+1
    local top=M.word(math.floor(M.word(y)/16)+16-math.floor(M.word(t.height)/2))
    if top<0 and M.word(t.height+top)<=0 or top>=384 then return end
    top=M.word(top+w.background.line_on_page[w.c.page_back]);if top<0 then top=M.word(top+400)elseif top>=400 then top=M.word(top-400)end
    local remaining=M.word(top%8+t.height);local bottom=M.word(remaining+top);local at=math.floor((top%65536)/8)*32+t.left;local rows=0
    local function mark()
        for i=0,cols%256-1 do assert(at+i>=0 and at+i<1600,'TH05脏标记写入越过已拥有区域');t.dirty[at+i]=1 end
        remaining=M.word(remaining-8);at=at+32;rows=rows+1;assert(rows<=8192,'TH05脏标记循环未返回')
    end
    -- 原wrap循环只检查显存末行，回到顶部后仍必写一次；恰好到400行时也保留该额外行。
    if bottom>=400 then repeat mark()until at>=1600;at=at-1600 end
    repeat mark()until remaining<=0
end
function T.collect(t,w)
    local c,p=w.c,w.player
    local function emit(v)T.invalidate(t,w,v.x,v.y,v.width,v.height)end
    local function center(x,y,width,height)emit({x=x,y=y,width=width,height=height})end
    Overlay.invalidate(w.overlay,c,emit);t.height=48
    if p.miss_time~=0 then
        t.width=48;local radius=(p.explosion_radius-112)%65536;local angle=(p.explosion_angle-8)%256
        for i=0,7 do
            if i==4 then radius=math.floor(radius/2);angle=(-angle)%256 end
            local dx,dy=M.polar(angle,M.word(radius));c.draw_x,c.draw_y=M.word(p.x+dx),M.word(p.y+dy)
            if c.draw_y>=-128 and c.draw_y<6016 and c.draw_x>=-128 and c.draw_x<6272 then center(c.draw_x,c.draw_y,48,48)end;angle=(angle+64)%256
        end
    else center(p.px,p.py,32,48);center(p.option_px,p.option_py,64,16)end
    t.width,t.height=16,16
    for i=0,63 do local s=w.shots.entities[i];if s.flag~=0 then center(s.px,s.py,16,16)end end
    for i=0,23 do local s=w.shots.hitshots[i];if s.age~=0 then center(s.px,s.py,16,16)end end
    t.width,t.height=32,32;Enemies.invalidate(w.enemies,center)
    t.width,t.height=Bullets.invalidate(w.bullets,w.gathers,center)
    t.width,t.height=Items.invalidate(w.items,emit)
    t.width,t.height=8,8;Sparks.invalidate(w.sparks,w.bullets,center)
    t.width,t.height=Points.invalidate(w.points,t.width,emit)
    if w.midboss.invalidate~=c.null_near then assert(w.midboss.invalidate==c.midboss_invalidate_func);t.width,t.height=Mid.invalidate(w.midboss,emit)end
    if c.stage_invalidate~=c.null_near then
        assert(c.stage_invalidate==0x68bd,'TH05未接入关卡失效回调');t.width,t.height=8,8
        for i=0,63 do local s=c.custom[i];if s.flag~=0 then center(s.px,s.py,8,8)end end
    end
end
local function transfer(out,source,left,top,height)out('tile_copy',{source=source%65536,left=left,top=top,height=height})end
function T.render_all(t,w,out)for row=24,0,-1 do for col=0,23 do transfer(out,w.background.ring[row][col],32+col*16,row*16,16)end end end
function T.redraw(t,w,out)
    for row=49,0,-1 do for col=0,23 do local at=row*32+col;if t.dirty[at]~=0 then t.dirty[at]=0;transfer(out,w.background.ring[math.floor(row/2)][col]+row%2*640,32+col*16,row*8,8)end end end
end
function T.render(t,w,out)T.collect(t,w);T.redraw(t,w,out)end
function T.strip(t,w,line,height,out)
    local first=math.min(height,16-line%16);local second=height-first;local row=math.floor(line/16)
    for col=0,23 do
        transfer(out,w.background.ring[row][col]+line%16*80,32+col*16,line,first)
        if second>0 then transfer(out,w.background.ring[(row+1)%25][col],32+col*16,(line+first)%400,second)end
    end
end
function T.bb(t,w,raw,cel,invalidate,out)
    local base=cel*128%65536;assert(base+92<=#raw,'TH05 BB读取越过原拥有范围')
    if invalidate then t.width,t.height=2,2 end
    for row=0,22 do for col=0,23 do
        local value=assert(raw:byte(base+row*4+math.floor(col/8)+1));local set=bit.band(value,bit.rshift(128,col%8))~=0
        if invalidate then if not set then T.invalidate(t,w,col*256+128,row*256+128,2,2)end
        elseif set then local top=row*16+16;if w.c.scroll_active~=0 then top=M.word(top+w.c.scroll_line)end;if top>=400 then top=top-400 end;out('bb_tile',{left=32+col*16,top=top,color=w.c.tiles_bb_color})end
    end end
end
return T
