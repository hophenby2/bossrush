local AffixRaster=dofile('mod/GAME/original/pc98/rogue_raster.lua')
-- TH05双页PC-98 VRAM、GRCG掩码、CDG/BFNT、原图块源区和TRAM合成。
local ffi,bit=require('ffi'),require('bit');local A=dofile('mod/GAME/original/pc98/th05_assets.lua');local M=dofile('mod/GAME/original/pc98/th05_math.lua');local G=dofile('mod/GAME/original/pc98/th05_graphics.lua')
local Text=dofile('mod/GAME/original/pc98/th04_text.lua');local Font=dofile('mod/GAME/original/pc98/th04_font.lua');local Palette=dofile('mod/GAME/original/pc98/th04_palette.lua');local R={};local SIZE=32768*8;local pellet_masks=dofile('mod/GAME/original/pc98/th05_pellet_masks.lua')
local masks=dofile('mod/GAME/original/pc98/th05_graphics_masks.lua');for k,s in pairs(masks)do masks[k]=s:gsub('..',function(n)return string.char(tonumber(n,16))end)end
local function put(r,x,y,color)
    local at=(y*640+x)%SIZE;if AffixRaster.write(r.pages[r.access],at,color)then return end;r.pages[r.access][at]=color%16;r.masks[r.access][at]=r.foreground and 1 or 0
end
local function color(r,n)r.color=n%16;for i=0,3 do r.tiles[i]=bit.band(r.color,2^i)~=0 and 255 or 0 end end
local function apply(r,offset,size,value,mode,tiles)
    mode,tiles=mode or r.mode,tiles or r.tiles;local selected=bit.band(bit.bnot(mode),15)
    for byte=0,size-1 do local v=math.floor(value/256^byte)%256;local start=((offset+byte)%32768)*8
        for b=0,7 do local mask=bit.rshift(128,b);local set=bit.band(v,mask)~=0
            if mode==0 or bit.band(mode,64)==0 or set then
                local at=start+b;local old=tonumber(r.pages[r.access][at]);local n=old
                if mode==0 then n=bit.bor(bit.band(old,14),set and 1 or 0)
                else for p=0,3 do if bit.band(selected,2^p)~=0 then n=bit.band(n,15-2^p);if bit.band(tiles[p],mask)~=0 then n=bit.bor(n,2^p)end end end end
                if not AffixRaster.write(r.pages[r.access],at,n)then r.pages[r.access][at]=n;r.masks[r.access][at]=r.foreground and 1 or 0 end
            end
        end
    end
end
local function plot(r,x,y)
    if bit.band(r.mode,64)==0 then return apply(r,y*80+math.floor(x/8),1,bit.rshift(128,x%8))end
    local at=(y*640+x)%SIZE;local n=tonumber(r.pages[r.access][at]);local mask=bit.rshift(128,x%8);local selected=bit.band(bit.bnot(r.mode),15)
    for p=0,3 do if bit.band(selected,2^p)~=0 then n=bit.band(n,15-2^p);if bit.band(r.tiles[p],mask)~=0 then n=bit.bor(n,2^p)end end end
    put(r,x,y,n)
end
local function rect(r,left,top,right,bottom,n,clip)
    if left>right then left,right=right,left end;if top>bottom then top,bottom=bottom,top end
    clip=clip or r.clip;left,right,top,bottom=math.max(left,clip.left),math.min(right,clip.right),math.max(top,clip.top),math.min(bottom,clip.bottom)
    for y=top,bottom do if right>=left then AffixRaster.clear(r.pages[r.access],y*640+left,right-left+1);ffi.fill(r.pages[r.access]+y*640+left,right-left+1,n);ffi.fill(r.masks[r.access]+y*640+left,right-left+1,r.foreground and 1 or 0)end end
end
local screen={left=0,right=639,top=0,bottom=399}
local function grcg_rect(r,left,top,right,bottom,clip)
    if left>right then left,right=right,left end;if top>bottom then top,bottom=bottom,top end;clip=clip or r.clip
    left,right,top,bottom=math.max(left,clip.left),math.min(right,clip.right),math.max(top,clip.top),math.min(bottom,clip.bottom)
    for y=top,bottom do for bx=math.floor(left/8),math.floor(right/8)do local mask=0;for x=math.max(left,bx*8),math.min(right,bx*8+7)do mask=bit.bor(mask,bit.rshift(128,x%8))end;apply(r,y*80+bx,1,mask)end end
end
local function sprite(r,s,q,roll,white,mono,plane,align,clip)
    local slot=assert(s.assets.slots[q.pattern],'TH05精灵槽未装载：'..tostring(q.pattern));local sheet,image=slot.sheet,slot.image;local left=q.left;if align then left=math.floor(left/8)*8 end
    local scale=q.large and 2 or 1
    local tiles;if plane then tiles={};for i=0,3 do tiles[i]=math.floor(plane/256)%256 end end
    for y=0,sheet.height-1 do for dy=0,scale-1 do local top=q.top+y*scale+dy;if roll and top>=400 then top=top-400 end
        for x=0,sheet.width-1 do for dx=0,scale-1 do local n=tonumber(sheet.pixels[(image*sheet.height+y)*sheet.width+x]);if n~=0 then local px=left+x*scale+dx
            if not clip or px>=clip.left and px<=clip.right and top>=clip.top and top<=clip.bottom then
            if plane then local old=tonumber(r.pages[r.access][(top*640+px)%SIZE]);local selected=bit.band(bit.bnot(plane),15);n=bit.band(old,15-selected);if math.floor(plane/256)%256~=0 then n=bit.bor(n,selected)end
            else n=white and 15 or n end;if mono then plot(r,px,top)else put(r,px,top,n)end
            end
        end end end
    end end
    if plane then r.mode=0;for i=0,3 do r.tiles[i]=math.floor(plane/256)%256 end;r.color=math.floor(plane/256)%256==0 and 0 or 15 end
end
local function picture(r,s,slot,left,top)
    local cdg=assert(s.assets.cdg[slot],'TH05 CDG槽未装载：'..slot);local data=cdg.data;local pixels=A.cdg.decoded(data,cdg.image);left=math.floor(left/8)*8
    if data.layout==0 and left>=0 and top>=0 and left+data.width<=640 and top+data.height<=400 then
        for y=0,data.height-1 do local at=(top+y)*640+left;AffixRaster.clear(r.pages[r.access],at,data.width);ffi.copy(r.pages[r.access]+at,pixels+y*data.width,data.width);ffi.fill(r.masks[r.access]+at,data.width,r.foreground and 1 or 0)end
        return
    end
    for y=0,data.height-1 do for x=0,data.width-1 do local n=tonumber(pixels[y*data.width+x]);if n~=255 then put(r,left+x,top+y,n)end end end
end
local function fill_rows(r,base,last,n)
    local at=last;while at>=0 do local start=((base+at)%32768)*8;local size=math.min(384,SIZE-start)
        AffixRaster.clear(r.pages[r.access],start,size);ffi.fill(r.pages[r.access]+start,size,n%16);ffi.fill(r.masks[r.access]+start,size,r.foreground and 1 or 0)
        if size<384 then AffixRaster.clear(r.pages[r.access],0,384-size);ffi.fill(r.pages[r.access],384-size,n%16);ffi.fill(r.masks[r.access],384-size,r.foreground and 1 or 0)end
        at=at-80
    end
end
local function backdrop_fill(r,name)
    if name=='mai'or name=='yuki'then name='mai_yuki'end
    if name=='sara'then fill_rows(r,16640,0x36b4,0);rect(r,32,16,63,207,0,screen);rect(r,384,16,415,207,0,screen)
    elseif name=='louise'or name=='yumeko'then fill_rows(r,16640,0x36b4,r.color)
    elseif name=='alice'then fill_rows(r,1280,0x3fc4,r.color)
    elseif name=='mai_yuki'then rect(r,32,16,415,71,r.color,screen);rect(r,32,328,415,383,r.color,screen);rect(r,32,72,95,327,r.color,screen);rect(r,352,72,415,327,r.color,screen)
    elseif name=='shinki'or name=='exalice'then fill_rows(r,1280,0x2034,r.color);fill_rows(r,24960,0x1634,r.color)
    else error('TH05未知背景填充：'..name)end
end
local function bomb_backdrop(r,char)
    if char==0 then rect(r,32,16,79,383,15,screen);rect(r,368,16,415,383,15,screen);color(r,15)
    elseif char==1 then rect(r,32,16,111,383,1,screen);rect(r,336,16,415,383,1,screen);color(r,1)
    elseif char==3 then rect(r,32,16,95,383,14,screen);rect(r,352,16,415,383,14,screen);color(r,14)
    else
        for _,top in ipairs({16,336})do rect(r,32,top,207,top+47,1,screen);rect(r,240,top,415,top+47,1,screen)end
        rect(r,32,64,63,335,1,screen);rect(r,384,64,415,335,1,screen);rect(r,208,16,239,63,15,screen);rect(r,208,336,239,383,15,screen);color(r,15)
    end;r.mode=0
end
local function bank_mask(r,bank,left,top,at,rows)
    local offset=(top*80+math.floor(M.word(left)/8))%65536
    for y=0,rows-1 do local a,b=bank:byte(at+y*2+1,at+y*2+2);assert(b,'TH05编译掩码读取越界');apply(r,offset,2,a+b*256);offset=offset+80;if offset>=32000 then offset=offset-32000 end end
end
function R.new(s)
    local r={session=s,pages={},masks={},access=1,show=0,line=0,mode=0,color=0,tiles={},clip={left=32,right=415,top=16,bottom=383},text=Text.new(),font=Font.new(),gaiji=A.gaiji(),palette={}}
    for page=0,1 do r.pages[page]=ffi.new('uint8_t[?]',SIZE);r.masks[page]=ffi.new('uint8_t[?]',SIZE)end;for y=0,24 do for x=0,79 do Text.character(r.text,x,y,32,5)end end;color(r,0);return r
end
function R.palette(r,w)
    local raw={};for i=0,47 do raw[i]=assert(r.session.assets.palette[i],'TH05调色板尚未装载')end;local p=w.c.palette0;raw[0],raw[1],raw[2]=p.r,p.g,p.b;r.palette=Palette.rgba(raw,w.c.palette_tone)
end
function R.install_tiles(r,tiles)
    for page=0,1 do local old=r.access;r.access=page
        for image=0,tiles.count-1 do local left,top=576+math.floor(image/25)*16,image%25*16;for y=0,15 do ffi.copy(r.pages[page]+(top+y)*640+left,tiles.pixels+image*256+y*16,16)end end;r.access=old
    end
end
function R.request(r,w,k,q)
    local s=r.session;r.foreground=w.draw_foreground==true
    local page=r.pages[r.access];AffixRaster.begin(page,5,w.completed_frames,r.masks[r.access])
    if k=='affix_giant'then AffixRaster.giant(page,q.x,q.y,q.cancel);return end
    local skip=type(q)=='table'and q.affix_skip
    if type(q)=='table'and q.affix_x then skip=AffixRaster.giant(page,q.affix_x,q.affix_y,q.affix_cancel)end
    AffixRaster.select(page,type(q)=='table'and q.affix_bullet,skip)
    if s.options.project and(w.rendering_player or w.rendering_shots)then return end
    if k=='tile_copy'then
        local page=r.pages[r.access];local labels=r.masks[r.access]
        for y=0,q.height-1 do local source=((q.source+y*80)%32768)*8;local destination=((q.top+y)*640+q.left)%SIZE;local row=ffi.new('uint8_t[16]');ffi.copy(row,page+source,16);AffixRaster.clear(page,destination,16);ffi.copy(page+destination,row,16);ffi.fill(labels+destination,16,0)end
    elseif k=='grcg_mode'then r.mode=q
    elseif k=='mode_rmw'then r.mode=192
    elseif k=='grcg_color'then color(r,q)
    elseif k=='grcg_setcolor'then r.mode=q.mode;color(r,q.color)
    elseif k=='grcg_tiles'then for i=0,3 do r.tiles[i]=q[i+1]end
    elseif k=='grcg_off'then r.mode=0
    elseif k=='outport'then assert(q.port==124);r.mode=q.value
    elseif k=='vram_mask'then apply(r,q.offset,q.size,q.value)
    elseif k=='cdg'then picture(r,s,q.slot,q.left,q.top)
    elseif k=='backdrop'then picture(r,s,16,q.left,q.top);r.mode=128;color(r,q.color);backdrop_fill(r,w.boss_name);r.mode=0
    elseif k=='backdrop_fill'then backdrop_fill(r,q)
    elseif k=='fill_zero'then rect(r,32,16,415,383,0,screen);color(r,0);r.mode=0
    elseif k=='shinki_fill_d'then rect(r,32,16,415,255,0,screen);color(r,0);r.mode=0
    elseif k=='bomb_backdrop'then bomb_backdrop(r,q)
    elseif k=='tiny16'or k=='tiny32'or k=='item_sprite'or k=='sword_sprite'or k=='b4ball_sprite'or k=='snowball_sprite'or k=='b6ball_sprite'then
        if s.assets.tiny[q.pattern]then sprite(r,s,q,true,false);local last=s.assets.tiny_last_color[q.pattern];if last then color(r,last)end
        else local slot=assert(s.assets.slots[q.pattern]);A.sprite.raw_tiny16(slot.sheet,slot.image,function(x,y,n)put(r,q.left+x,(q.top+y)%400,n)end)end
    elseif k=='roll_sprite'or k=='roll_white'or k=='puppet_sprite'or k=='dialog_sprite'then sprite(r,s,q,true,k=='roll_white'or q.white);color(r,15);r.mode=0
    elseif k=='sprite'or k=='boss_sprite'or k=='midboss_sprite'or k=='beam_sprite'then sprite(r,s,q,false,q.white);color(r,15);r.mode=0
    elseif k=='wing_sprite'then sprite(r,s,q,false,false,false,nil,true);color(r,15);r.mode=0
    elseif k=='enemy_sprite'then local top=math.floor(q.y/16);if w.c.scroll_active~=0 then top=M.word(top+w.c.scroll_line)end;if top<0 then top=top+400 elseif top>=400 then top=top-400 end;sprite(r,s,{left=q.left,top=top,pattern=q.pattern},true,q.white);color(r,15);r.mode=0
    elseif k=='gate_sprite'then sprite(r,s,q,false,false,false,nil,false,r.clip);color(r,15);r.mode=0
    elseif k=='firewave_sprite'then sprite(r,s,q,true,false);color(r,15);r.mode=0
    elseif k=='mono16'then sprite(r,s,q,true,false,true)
    elseif k=='plane_sprite'then sprite(r,s,q,true,false,false,q.put_plane)
    elseif k=='circle'or k=='grcg_circle'or k=='laser_circle'then G.circle(q,r.clip,function(x,y)plot(r,x,y)end)
    elseif k=='circlefill'or k=='grcg_circlefill'then G.circlefill(q,r.clip,function(x,y)plot(r,x,y)end)
    elseif k=='line'or k=='laser_line'then G.line(q,r.clip,function(x,y)plot(r,x,y)end)
    elseif k=='laser_polygon'then G.polygon(q,r.clip,function(x,y)plot(r,x,y)end)
    elseif k=='boxfill'then grcg_rect(r,q.left,q.top,q.right,q.bottom)
    elseif k=='vline'then grcg_rect(r,q.x,q.top,q.x,q.bottom)
    elseif k=='grcg_hline'then grcg_rect(r,q.left,q.top,q.right,q.top)
    elseif k=='firewave_box'then grcg_rect(r,q.left_byte*8,q.top,q.right_byte*8+7,q.bottom,screen)
    elseif k=='bb_tile'then for y=0,15 do rect(r,q.left,(q.top+y)%400,q.left+15,(q.top+y)%400,q.color,screen)end
    elseif k=='spark'then bank_mask(r,masks.sparks,q.left,q.top,q.left%8*128+q.age%8*16,8)
    elseif k=='pointnum_digit'then bank_mask(r,masks.pointnum,q.left,q.top,q.digit*128+q.left%8*16,8)
    elseif k=='splash_dot'then plot(r,q.left,q.top)
    elseif k=='gather_point'then
        local bank=pellet_masks.top;local offset=(q.top*80+math.floor(q.left/8))%65536;local at=q.left%8*16
        for y=0,7 do local a,b=bank[at+y*2+1],bank[at+y*2+2];apply(r,offset,q.left%8==0 and 1 or 2,a+b*256);offset=offset+80;if offset>=32000 then offset=offset-32000 end end
    elseif k=='cheeto_sprite'then
        local raw=s.cheeto_mask;local base=q.sprite*128
        for y=0,31 do for x=0,31 do local byte=assert(raw:byte(base+y*4+math.floor(x/8)+1),'TH05蛇弹掩码越界');if bit.band(byte,bit.rshift(128,x%8))~=0 then plot(r,q.left+x,(q.top+y)%400)end end end
    elseif k=='bb_text'then
        local at=q.sprite*128;local offset=(q.top*80+math.floor(q.left/8))%65536
        for y=0,31 do local a,b,c,d=s.title_masks:byte(at+y*4+1,at+y*4+4);assert(d,'TH05文字BB掩码越界');apply(r,offset,4,a+b*256+c*65536+d*16777216);offset=offset+80;if offset>=32000 then offset=offset-32000 end end
    elseif k=='gaiji_char'then Text.gaiji(r.text,q.x,q.y,q.glyph,q.attribute)
    elseif k=='gaiji_string'then Text.string(r.text,q.x,q.y,q.bytes,q.attribute)
    elseif k=='sjis_char'then Text.character(r.text,q.x,q.y,q.character,q.attribute)
    elseif k=='sjis_string'then Text.sjis(r.text,q.x,q.y,q.bytes,q.attribute)
    elseif k=='text_boxfill'then for y=q.top,q.bottom do for x=q.left,q.right do Text.character(r.text,x,y,32,q.attribute)end end
    elseif k=='graph_scroll'then r.line=q
    elseif k=='swap_pages'then r.access,r.show=q.access,q.show
    elseif k=='access_page'then r.access=q
    elseif k=='palette_show'then R.palette(r,w)
    elseif k=='egc_shift'then
        AffixRaster.egc(r.pages[r.access],q)
        local p=r.pages[r.access];local copy=ffi.new('uint8_t[?]',SIZE);ffi.copy(copy,p,SIZE);local mask=ffi.new('uint8_t[?]',SIZE);ffi.copy(mask,r.masks[r.access],SIZE)
        local dx=q.direction=='left'and-q.dots or q.direction=='right'and q.dots or 0;local dy=q.direction=='up'and-q.dots or q.direction=='down'and q.dots or 0
        for y=q.top,q.bottom do for x=q.left,q.right do local sx,sy=x-dx,y-dy;if sx>=q.left and sx<=q.right and sy>=q.top and sy<=q.bottom then p[y*640+x]=copy[sy*640+sx];r.masks[r.access][y*640+x]=mask[sy*640+sx]end end end
    elseif k=='dialog_box'then
        local base=bit.lshift(2^(q.tile+1)-1,3-q.tile)
        for y=0,47 do local phase=y%4;local nibble=bit.band(bit.bor(bit.rshift(base,phase),bit.lshift(base,4-phase)),15)
            for x=0,319 do if bit.band(nibble,bit.rshift(8,x%4))~=0 then put(r,q.left+x,q.top+y,1)end end
        end;r.mode=0;color(r,1)
    elseif k=='playfield_copy_front_to_back'then local front=w.c.page_front;for y=16,383 do AffixRaster.copy(r.pages[1-front],r.pages[front],y*640+32,y*640+32,384);ffi.copy(r.pages[1-front]+y*640+32,r.pages[front]+y*640+32,384);ffi.copy(r.masks[1-front]+y*640+32,r.masks[front]+y*640+32,384)end
    elseif k=='dialog_face_unput'then local source=w.c.page_back;for y=0,127 do local at=(q.top+y)*640+math.floor(q.left/8)*8;AffixRaster.copy(r.pages[r.access],r.pages[source],at,at,128);ffi.copy(r.pages[r.access]+at,r.pages[source]+at,128);ffi.copy(r.masks[r.access]+at,r.masks[source]+at,128)end
    elseif k=='dialog_face_put'then picture(r,s,1,q.left,q.top)
    elseif k=='egc_start'or k=='egc_off'then
    else error('TH05尚未接入图形请求：'..k)end
end
function R.rgba(r,blink,slice)
    assert(r.palette[0],'TH05原生调色板尚未显示');local out=ffi.new('uint32_t[?]',640*400);local colors={}
    for i=0,15 do local c=r.palette[i];colors[i]=4278190080+c[1]+c[2]*256+c[3]*65536 end
    for y=0,399 do local sy=(y+r.line)%400;for x=0,639 do local at=sy*640+x;out[y*640+x]=AffixRaster.resolve(r.pages[r.show],at,r.palette,slice,x,y)or(slice=='foreground'and r.masks[r.show][at]==0 and 0 or colors[tonumber(r.pages[r.show][at])])end end
    Text.overlay(r.text,out,r.gaiji,r.font,blink,slice=='background');return out
end
R.mask_write=apply
return R
