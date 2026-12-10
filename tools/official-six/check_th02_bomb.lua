local B=dofile('mod/GAME/original/pc98/th02_bomb.lua');local A=dofile('mod/GAME/original/pc98/assets.lua');local M=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit')
local assets=A.new(2);local bombs,bomb1=A.read(assets,'a1/BOMBS.BFT'),A.read(assets,'a1/BOMB1.BFT')
if arg[1]=='--export'then for name,raw in pairs({['bombs.bft']=bombs,['bomb1.bft']=bomb1})do local f=assert(io.open(arg[2]..'/'..name,'wb'));f:write(raw);f:close()end;return end
local m=B.new({repair_bombs_last_frame=true});B.load(m,bombs,bomb1);local p={};local bytes={};for i=0,255 do bytes[i+1]=(i*17+23)%256 end;local random=M.random(bytes)
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local cases=0;io.stdout:setvbuf('line')
for kind=0,2 do for effects=0,1 do for heap=0,1 do
    B.stage_reset(m);p.bombs,p.invincibility,p.bomb_invincible=5,0,false
    local c={reduce_effects=effects==1,tile_mode=1,palette_tone=100,slowdown=1,palette={}}
    for i=0,15 do c.palette[i]={r=i*7,g=i*11,b=i*13}end
    for frame=0,879 do
        c.page_back,c.scroll_line,c.tiles_all=frame%2,frame%400,false;local event_hash,count=2166136261,0;local bft_index=0
        local function event(...)local q={...};for i=1,6 do event_hash=word(event_hash,q[i]or 0)end;count=count+1 end
        local function sink(kind,q)
            if kind=='sound'then event(1,q)
            elseif kind=='palette'then event(2,q.tone);for i=0,15 do local color=q.colors[i];for _,n in ipairs({color.r,color.g,color.b})do event_hash=word(event_hash,n)end end
            elseif kind=='grcg'then event(3,q)elseif kind=='grcg_off'then event(4)
            elseif kind=='fill'then event(5,q.left,q.top,q.right,q.bottom)elseif kind=='pi'then event(6,q.x,q.y,q.slot)
            elseif kind=='invalidate'then event(7,q.x,q.y,q.width,q.height)elseif kind=='circle_point'then event(8,q.x,q.y)
            elseif kind=='particle'then event(9,q.x,q.y,q.cel)elseif kind=='smear'then event(10,q.x,q.y)
            elseif kind=='bft_tiles'then
                local dots=q.dots;if m.frame==31 and m.circle_done==1 then bft_index=bft_index+1;assert(dots==bombs:byte(32+14*72+bft_index));dots=0 end;event(11,q.x,q.y,dots)
            elseif kind=='text'then assert(q.text=='  ');event(12,q.x,q.y,q.attribute)elseif kind=='overlay_wipe'then event(13)
            elseif kind=='hud_bombs'then event(14,p.bombs)elseif kind=='sparks'then event(16,q.x,q.y,q.speed,q.count,q.unused and 1 or 0)
            elseif kind=='palette_100'then event(17)else error(kind)end
        end
        local host={clear_bullets=function()event(15)end};B.invalidate(m,kind,c,sink);if frame%220==0 then B.start(m,p,c,sink,host)end;B.update(m,p,kind,c,random,sink,host)
        local hash=2166136261;for i=0,49 do local q=m.columns[i];hash=word(word(hash,q.x),q.y)end;for i=0,49 do hash=update(hash,m.ages[i])end
        for i=0,31 do local q=m.particles[i];hash=word(word(hash,q.x),q.y)end;for i=0,15 do local q=c.palette[i];for _,n in ipairs({q.r,q.g,q.b})do hash=update(hash,n)end end
        for _,q in ipairs({m.old0,m.old3})do for _,n in ipairs({q.r,q.g,q.b})do hash=update(hash,n)end end
        print(cases,frame,hash,event_hash,count,random.cursor,random.samples,m.bombing and 1 or 0,m.frame,m.stage_used,m.total_used,m.cx,m.cy,m.circle_frame,m.circle_done,m.scroll[0],m.scroll[1],m.tile_a,m.tile_b,m.tile_c,m.row_b,p.bombs,p.bomb_invincible and 1 or 0,p.invincibility,c.tiles_all and 1 or 0,c.tile_mode,c.palette_tone,c.slowdown)
    end;cases=cases+1
end end end
assert(m.repairs==48,'TH02已知BFT边界修复次数不符')
local strict=B.new();B.load(strict,bombs,bomb1);strict.bombing,strict.frame,strict.circle_done=true,30,1
local ok,message=pcall(B.update,strict,{},0,{palette={[0]={r=0,g=0,b=0}}},random,function()end,{})
assert(not ok and message:find('第16帧越界',1,true),'TH02默认必须拒绝未拥有的BFT读取')
