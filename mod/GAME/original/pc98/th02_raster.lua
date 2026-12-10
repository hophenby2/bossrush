local AffixRaster=dofile('mod/GAME/original/pc98/rogue_raster.lua')
-- TH02原双页VRAM、master.lib绘制请求及GDC两段显示。图块从原VRAM保留区读取。
local ffi,bit=require('ffi'),require('bit')
local function load(n)return dofile('mod/GAME/original/pc98/'..n..'.lua')end
local A,Tiles,H,Text=load('th02_assets'),load('th02_tiles'),load('th02_hud'),load('th04_text')
local Pi,Palette,Circle,G,V=load('pi'),load('th04_palette'),load('th04_circles'),load('th04_grcg'),load('th02_math')
local Font=load('th04_font');local bitmap=dofile('mod/GAME/original/2/bitmaps.lua');local R={}
local SIZE=32768*8
local page_context=setmetatable({},{__mode='k'})
local function pixel(p,x,y,color)
    local at=(y*640+x)%SIZE;if AffixRaster.write(p,at,color)then return end;p[at]=color%16;local c=page_context[p];if c then c.mask[at]=c.foreground and 1 or 0 end
end
local function range(a,b,first,last)
    if a>b then a,b=b,a end;a,b=math.max(first,a),math.min(last,b);if a<=b then return a,b end
end
local function rectangle(r,p,l,t,x,y,color,clip)
    local c=clip or r.clip;local left,right=range(l,x,c.left,c.right);if not left then return end
    local top,bottom=range(t,y,c.top,c.bottom);if not top then return end
    local context=page_context[p]
    for row=top,bottom do AffixRaster.clear(p,row*640+left,right-left+1);ffi.fill(p+row*640+left,right-left+1,color);if context then ffi.fill(context.mask+row*640+left,right-left+1,context.foreground and 1 or 0)end end
end
local screen={left=0,top=0,right=639,bottom=399}
local function mono(p,rows,left,top,color,roll)
    for y,mask in ipairs(rows)do local row=top+y-1;if roll and row>=400 then row=row-400 end
        for x=0,7 do if bit.band(mask,bit.rshift(128,x))~=0 then pixel(p,left+x,row,color)end end
    end
end
local function mask_slot(w,pattern)
    local slot=assert(w.assets.slots[pattern],'TH02绘制缺少原精灵：'..pattern);return slot.sheet,slot.image
end
local function sprite(r,w,q,kind)
    local s,image=mask_slot(w,q.patnum);local p=r.pages[r.access]
    local scale=kind=='zoom'and assert(q.zoom)or 1;assert(scale==1 or scale==2 or scale==3,'TH02原整数放大无效')
    local clipped=kind=='draw_rect'or kind=='zoom';local rolled=not clipped and kind~='draw_unrolled'
    local x0=q.x;if not clipped then x0=math.floor(q.x%65536/8)*8+q.x%8 end
    local color=q.color or(q.white or kind=='draw_white')and 15
    for y=0,s.height-1 do local py=q.y+y*scale
        if rolled and py>=400 then py=py-400 end
        for x=0,s.width-1 do local n=tonumber(s.pixels[(image*s.height+y)*s.width+x]);if n~=0 then
            for dy=0,scale-1 do for dx=0,scale-1 do local px,yy=x0+x*scale+dx,py+dy
                if not clipped or px>=r.clip.left and px<=r.clip.right and yy>=r.clip.top and yy<=r.clip.bottom then pixel(p,px,yy,color or n)end
            end end
        end end
    end
end
local function flash(r,w,q,parts,height)
    local p=r.pages[r.access];local shift=q.x%8;local start=math.floor(q.x/8)*8
    for part=0,parts-1 do local s,image=mask_slot(w,q.patnum+part)
        for row=0,height-1 do local y=q.y+row;if y>=384 then break end
            for col=0,5 do local x=q.x+part*48+col*8
                if x>0 and x<416 and y>=16 then
                    for b=0,7 do if s.pixels[(image*s.height+row)*s.width+col*8+b]~=0 then pixel(p,start+part*48+col*8+b+shift,y,r.color)end end
                end
            end
        end
    end
end
local function tile_put(r,w,q,source,roll)
    local p=r.pages[q.page or r.access];local left=math.floor(q.x/8)*8;local sy=q.source_y or 0;local height=q.height or 16
    assert(q.image>=0 and q.image<source.count,'TH02直接MPN图案越界：'..q.image)
    for y=0,height-1 do local top=q.y+y;if roll and top>=400 then top=top-400 end
        for x=0,15 do pixel(p,left+x,top,tonumber(source.pixels[(q.image*16+sy+y)*16+x]))end
    end
end
local function tile_copy(r,w,q,roll)
    local p=r.pages[q.page or r.access];local image=assert(q.image);assert(image>=0 and image<100,'TH02原图块源地址越界')
    local sx,sy=576+math.floor(image/25)*16,image%25*16+(q.source_y or 0);local left=math.floor(q.x/8)*8
    assert(r.tile_owned[image],'TH02读取了原MPN文件之外的图块：'..image)
    local planes=bit.band(bit.bnot(r.egc_planes),15)
    for y=0,(q.height or 16)-1 do local top=q.y+y;if roll and top>400 then top=top-400 end
        -- 一个WORD先读取再写入，保留原图块区与目标发生别名时的行为。
        local row={};for x=0,15 do row[x]=tonumber(p[((sy+y)*640+sx+x)%SIZE])end
        for x=0,15 do local at=(top*640+left+x)%SIZE;local old=tonumber(p[at]);local value=row[x]
            if r.egc_mode==0x08fc then value=bit.bor(value,old)else assert(r.egc_mode==0x3100 or r.egc_mode==0x1100,'TH02未知原EGC操作')end
            AffixRaster.clear(p,at,1);p[at]=bit.bor(bit.band(old,bit.bxor(planes,15)),bit.band(value,planes));page_context[p].mask[at]=0
        end
    end
end
local function line(r,q)
    -- master.lib grcg_line：先按当前矩形裁剪，再使用16位定点误差累加。
    local c=r.clip;local ax,ay,bx,by=q.x1,q.y1,q.x2,q.y2
    local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
    local function code(x,y)return(x<c.left and 1 or(x>c.right and 2 or 0))+(y<c.top and 8 or(y>c.bottom and 4 or 0))end
    local first,last=code(ax,ay),code(bx,by);if bit.band(first,last)~=0 then return end
    local function cut(x,y,ex,ey,cc)
        if cc==0 then return x,y,cc end;local border
        if bit.band(cc,3)~=0 then border=bit.band(cc,1)~=0 and c.left or c.right;if x==ex then return x,y,cc end
            y,x=V.word(trunc((border-ex)*(y-ey)/(x-ex))+ey),border;if y>=c.top and y<=c.bottom then return x,y,0 end;border=y<c.top and c.top or c.bottom
        else border=bit.band(cc,4)~=0 and c.bottom or c.top end
        if y==ey then return x,y,cc end;x,y=V.word(trunc((border-ey)*(x-ex)/(y-ey))+ex),border;return x,y,x<c.left and 1 or(x>c.right and 2 or 0)
    end
    if bit.bor(first,last)~=0 then ax,ay,first=cut(ax,ay,bx,by,first);if bit.bor(first,last)~=0 then bx,by,last=cut(bx,by,ax,ay,last)end;if bit.bor(first,last)~=0 then return end end
    if ax>bx then ax,bx,ay,by=bx,ax,by,ay end
    local dx,dy,step=bx-ax,math.abs(by-ay),by>=ay and 1 or -1;local steep=dy>dx;local major,minor=steep and dy or dx,steep and dx or dy
    local delta=major~=0 and math.floor(minor*65536/major)or 0;local err=32768;local p=r.pages[r.access]
    for i=0,major do pixel(p,ax,ay,r.color);err=err+delta;local carry=err>=65536;err=err%65536
        if steep then ay=ay+step;if carry then ax=ax+1 end else ax=ax+1;if carry then ay=ay+step end end
    end
end
function R.new()
    local r={pages={[0]=ffi.new('uint8_t[?]',SIZE),[1]=ffi.new('uint8_t[?]',SIZE)},access=0,show=0,clip={left=0,top=0,right=639,bottom=399},color=0,
        text=Text.new(),font=Font.new(),tiles=Tiles.new(),tile_owned={},pictures={},egc_planes=0xfff0,egc_mode=0x3100,display={lines=400,address1=0,address2=0},palette={}}
    r.masks={};for page=0,1 do local mask=ffi.new('uint8_t[?]',SIZE);r.masks[page]=mask;page_context[r.pages[page]]={mask=mask,foreground=false}end;return r
end
function R.palette(r,colors,tone)
    local raw={};for i=0,15 do local p=assert(colors[i]);raw[i*3],raw[i*3+1],raw[i*3+2]=p.r,p.g,p.b end
    r.palette=Palette.rgba(raw,tone);return r.palette
end
function R.picture(r,w,slot)
    if not r.pictures[slot]then r.pictures[slot]=Pi.decode(A.read(w.assets,slot==0 and'eye.pi'or('bomb'..(w.player.kind+1)..'.pi')))end;return r.pictures[slot]
end
function R.pi_put(r,w,q)
    local image=R.picture(r,w,q.slot);local left=math.floor(q.x/8)*8;local p=r.pages[r.access]
    for y=0,image.height-1 do for x=0,image.width-1 do local b=tonumber(image.pixels[math.floor((y*image.width+x)/2)]);pixel(p,left+x,(q.y+y)%400,x%2==0 and math.floor(b/16)or b%16)end end
end
function R.stage_begin(r,w)
    r.gaiji=r.gaiji or A.read(w.assets,'mikoft.bft')
    for i=0,1999 do r.text.codes[i],r.text.attributes[i]=32,5 end
    r.display={lines=400,address1=0,address2=0};r.access,r.show=0,0
    ffi.fill(r.pages[0],SIZE);ffi.fill(r.pages[1],SIZE);H.put(r.text,w);H.wipe(r.text)
    ffi.fill(r.masks[0],SIZE);ffi.fill(r.masks[1],SIZE)
    local eye=R.picture(r,w,0);local colors={};for i=0,15 do colors[i]={r=eye.palette[i*3],g=eye.palette[i*3+1],b=eye.palette[i*3+2]}end;R.palette(r,colors,100);R.pi_put(r,w,{x=96,y=144,slot=0})
end
function R.stage_ready(r,w)
    r.tile_owned={};local tiles=w.stage.tiles
    -- 原程序还会读MPN文件末尾之外的槽；这里只登记实际拥有的图块，消费时明确拒绝未知数据。
    for image=0,math.min(99,tiles.count-1)do r.tile_owned[image]=true;for page=0,1 do tile_put(r,w,{page=page,x=576+math.floor(image/25)*16,y=image%25*16,image=image},tiles,false)end end
    R.palette(r,w.context.palette,100);r.access=0;r.egc_planes,r.egc_mode=0xfff0,0x3100
    Tiles.initialize(r.tiles,w.stage,w.context,function(k,q)R.request(r,w,k,q)end)
    r.faces=load('th04_background').tiles(A.read(w.assets,'miko_k.mpn'));r.gaiji=A.read(w.assets,'mikoft.bft');r.clip={left=0,top=0,right=639,bottom=399}
    for page=0,1 do rectangle(r,r.pages[page],416,0,575,399,11)end;r.access,r.show=0,1
end
function R.page_flip(r,w)
    Tiles.scroll(r.tiles,w.stage,w.clock,w.context,function(k,q)R.request(r,w,k,q)end)
    if w.clock.speed_this_frame~=0 and not w.clock.done then R.request(r,w,'graph_scroll',w.clock.line)end
    r.access,r.show=w.context.page_back,w.context.page_front
end
function R.request(r,w,k,q)
    local p,c=r.pages[r.access],w.context
    AffixRaster.begin(p,2,w.completed_frames,r.masks[r.access])
    local bullet=k=='bullet_draw'or k=='pellet_draw'
    AffixRaster.select(p,bullet,false)
    if bullet and AffixRaster.giant(p,q.x+(k=='pellet_draw'and 4 or 8),q.y+(k=='pellet_draw'and 4 or 8),false)then return true end
    for page=0,1 do page_context[r.pages[page]].foreground=w.draw_foreground==true end
    if k=='draw32'or k=='draw16'or k=='draw'or k=='draw_unrolled'or k=='draw_rect'or k=='draw_white'or k=='draw_plane'or k=='zoom'or k=='bullet_draw'then sprite(r,w,q,k)
    elseif k=='marisa_flash'then flash(r,w,q,2,96)
    elseif k=='mima_flash'then flash(r,w,q,3,128)
    elseif k=='invalidate'then Tiles.invalidate(r.tiles,c,q.x,q.y,q.width,q.height)
    elseif k=='tiles_render'then Tiles.render(r.tiles,c,function(a,b)R.request(r,w,a,b)end)
    elseif k=='tile_copy'or k=='tile_lines'then tile_copy(r,w,q,false)
    elseif k=='tile_initial'then tile_put(r,w,q,w.stage.tiles,false)
    elseif k=='face_tile'then tile_put(r,w,q,r.faces,false)
    elseif k=='tile'then tile_copy(r,w,{x=q.x,y=q.y,image=q.patnum},true)
    elseif k=='tile_both'then Tiles.set_both(r.tiles,c,q.x,q.y,q.patnum,function(a,b)R.request(r,w,a,b)end)
    elseif k=='tile_clear'then rectangle(r,p,q.x,q.y,q.x+15,q.y+15,0,screen)
    elseif k=='grcg'then r.color=q
    elseif k=='clip'then r.clip=q
    elseif k=='graph_clear'then AffixRaster.clear(p,0,SIZE);ffi.fill(p,SIZE);ffi.fill(r.masks[r.access],SIZE)
    elseif k=='grcg_fill'then rectangle(r,p,0,0,639,399,r.color)
    elseif k=='fill'or k=='box'then rectangle(r,p,q.left,q.top,q.right,q.bottom,r.color)
    elseif k=='box8'then rectangle(r,r.pages[q.page or r.access],math.floor(q.left/8)*8,q.top,math.floor(q.right/8)*8+7,q.bottom,r.color)
    elseif k=='byte_box'or k=='bytebox'then rectangle(r,p,q.left*8,q.top,q.right*8+7,q.bottom,r.color,screen)
    elseif k=='pset'then if q.x>=r.clip.left and q.x<=r.clip.right and q.y>=r.clip.top and q.y<=r.clip.bottom then pixel(p,q.x,q.y,r.color)end
    elseif k=='vline'then rectangle(r,p,q.x,q.top,q.x,q.bottom,r.color)
    elseif k=='line'then line(r,q)
    elseif k=='circle'then Circle.raster(q.x,q.y,q.radius,r.clip,function(x,y)pixel(p,x,y,r.color)end)
    elseif k=='circle_fill'then G.circlefill(q.x,q.y,q.radius,function(kind,l,x,y)rectangle(r,p,l,y,x,y,r.color)end)
    elseif k=='circle_dot'then local size=assert(q.size or q.radius);assert(size>=1 and size<=5,'TH02点图元大小越界');for y=0,size-1 do for x=0,size-1 do pixel(p,q.x+x,q.y+y,r.color)end end
    elseif k=='dot_unput'then for y=0,q.height-1 do for x=0,15 do pixel(p,math.floor(q.x/8)*8+x,q.y+y,r.color)end end
    elseif k=='circle_dots'or k=='circle_tiles'then
        local size=math.floor(q.radius/64)+1;local step=assert(q.step or q.width)
        for angle=0,255,step do local dx,dy=V.polar(angle,q.radius);local x,y=V.word(q.x+dx),V.word(q.y+dy)
            if x>24 and x<416 and y>8 and y<384 then if k=='circle_tiles'then Tiles.invalidate(r.tiles,c,x,y,size,size)else R.request(r,w,'circle_dot',{x=x,y=(y+c.scroll_line)%400,size=size})end end
        end
    elseif k=='pellet_draw'then mono(p,bitmap.pellet[1],q.x,q.y,r.color,true)
    elseif k=='spark_sprite'then mono(p,assert(bitmap.sparks[q.cel+1]),q.x,q.y,r.color,true)
    elseif k=='spark_dot'then pixel(p,q.x,q.y,r.color)
    elseif k=='pointnum'then mono(p,assert(bitmap.pointnum[q.numeral+1],'TH02点数引用原字模范围之外'),q.x,q.y,r.color,true)
    elseif k=='circle_point'then if q.x>24 and q.x<416 and q.y>8 and q.y<384 then mono(p,bitmap.bombpart[5],q.x,(q.y+c.scroll_line)%400,r.color,true)end
    elseif k=='particle'then mono(p,assert(bitmap.bombpart[q.cel+1]),math.floor(q.x/8)*8,(q.y+c.scroll_line)%400,r.color,true)
    elseif k=='smear'then
        local row,mask,remaining,index=16,255,4,5;local left=math.floor(q.x/8)*8
        repeat mono(p,{mask},left,(row+c.scroll_line)%400,r.color,false);row=row+1;if row>=q.y then mask=bitmap.bombpart[5][index];index=index+1;remaining=remaining-1 end until remaining==0
    elseif k=='bft_tiles'then for b=0,7 do if bit.band(q.dots,bit.rshift(128,b))~=0 then for y=0,15 do for x=0,15 do pixel(p,math.floor(q.x/8)*8+b*16+x,(q.y+c.scroll_line+y)%400,r.color)end end end end
    elseif k=='pi'then R.pi_put(r,w,q)
    elseif k=='graph_scroll'then if type(q)=='number'then r.display={lines=400-q,address1=q*40,address2=0}else r.display={lines=q.lines or q.line1,address1=q.address1 or q.adr1,address2=q.address2 or q.adr2}end
    elseif k=='access_page'then assert(q==0 or q==1);r.access=q
    elseif k=='show_page'then assert(q==0 or q==1);r.show=q
    elseif k=='copy_page'then assert(q==0 or q==1);AffixRaster.copy(r.pages[1-q],r.pages[q],0,0,SIZE);ffi.copy(r.pages[1-q],r.pages[q],SIZE);ffi.copy(r.masks[1-q],r.masks[q],SIZE)
    elseif k=='palette'then R.palette(r,q.colors,q.tone)
    elseif k=='palette_100'then R.palette(r,c.palette,100)
    elseif k=='overlay_wipe'then H.wipe(r.text)
    elseif k=='overlay_uint'then H.uint(r.text,q.x,q.y,q.digits,q.value)
    elseif k=='gaiji_text'then Text.string(r.text,q.x,q.y,q.text,q.attribute)
    elseif k=='text'then Text.sjis(r.text,q.x,q.y,q.text,q.attribute)
    elseif k=='hud_power'then H.power(r.text,w.player.power)
    elseif k=='hud_lives'then H.lives(r.text,w.player.lives)
    elseif k=='hud_bombs'then H.bombs(r.text,w.player.bombs)
    elseif k=='hud_score'then H.score(r.text,q.y,q.value)
    elseif k=='egc_start_copy'or k=='egc_start_noframe'then r.egc_planes,r.egc_mode=0xfff0,0x3100
    elseif k=='egc_register'then if q.port==0x4a0 then r.egc_planes=q.value elseif q.port==0x4a4 then r.egc_mode=q.value end
    elseif k=='grcg_off'or k=='egc_off'or k=='egc_off_after_copy'or k=='egc_on'or k=='vsync_reset'then
    else return false end;return true
end
function R.rgba(r,blink,slice)
    assert(r.gaiji and r.palette[0],'TH02画面尚未初始化');local out=ffi.new('uint32_t[?]',640*400);local colors={}
    for i=0,15 do local c=r.palette[i];colors[i]=4278190080+c[1]+c[2]*256+c[3]*65536 end
    local p=r.pages[r.show];local display=r.display;local count=math.min(display.lines,400)
    for y=0,399 do local at=(y<count and display.address1*16+y*640 or display.address2*16+(y-count)*640)%SIZE
        for x=0,639 do local offset=(at+x)%SIZE;out[y*640+x]=AffixRaster.resolve(p,offset,r.palette,slice,x,y)or(slice=='foreground'and r.masks[r.show][offset]==0 and 0 or colors[tonumber(p[offset])])end
    end
    -- TRAM在硬件上盖住所有图形：背景先挖空，前景完整合成，连项目自机也受原遮罩约束。
    Text.overlay(r.text,out,r.gaiji,r.font,blink,slice=='background');return out
end
R.tiles=Tiles;R.hud=H
return R
