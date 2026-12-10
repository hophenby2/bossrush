local AffixRaster=dofile('mod/GAME/original/pc98/rogue_raster.lua')
-- port64/view.cpp/render_main的索引画面。每次显示只消费MAIN已经缓存的绘制请求。
local ffi,bit=require('ffi'),require('bit')
local function load(name)return dofile('mod/GAME/original/pc98/th04_'..name..'.lua')end
local World,Sprite,Cdg,BG=load('world'),load('sprites'),load('cdg'),load('background')
local Circle,G,Effects,Items,Shots=load('circles'),load('grcg'),load('effects'),load('items'),load('shots')
local Bullets=load('bullets')
local Point,Shake,Palette,Wave=load('point_numbers'),load('shake'),load('palette'),load('wave')
local Y6BG,Stars=load('yuuka6_background'),load('stage5_stars')
local Text,Titles=load('text'),load('titles')
local Font=load('font')
local font=dofile('mod/GAME/original/4/point_font.lua')
local R={}
local function page()return ffi.new('uint8_t[?]',640*400)end
local function pixel(p,x,y,color)if x>=0 and x<640 and y>=0 and y<400 then if not AffixRaster.write(p,y*640+x,color)then p[y*640+x]=color%16 end end end
local function rect(p,left,top,width,height,color)
    local x0,x1=math.max(0,left),math.min(640,left+width)
    if x0>=x1 then return end;for y=math.max(0,top),math.min(400,top+height)-1 do AffixRaster.clear(p,y*640+x0,x1-x0);ffi.fill(p+y*640+x0,x1-x0,color%16)end
end
local function sprite(p,s,image,left,top,white,scale)
    assert(image>=0 and image<s.count,'TH04绘制图像编号越界');scale=scale or 1
    for y=0,s.height-1 do for x=0,s.width-1 do local color=tonumber(s.pixels[(image*s.height+y)*s.width+x])
        if color~=0 then for dy=0,scale-1 do for dx=0,scale-1 do pixel(p,left+x*scale+dx,top+y*scale+dy,white and 15 or color)end end end
    end end
end
local function picture(p,c,image,left,top)
    local decoded=Cdg.decoded(c,image)
    for y=0,c.height-1 do for x=0,c.width-1 do local color=tonumber(decoded[y*c.width+x]);if color~=255 then pixel(p,left+x,top+y,color)end end end
end
local function physical(p,line)
    local out=page();for y=0,399 do ffi.copy(out+((y+line)%400)*640,p+y*640,640)end;return out
end
local function visible(p,line)
    local out=page();for y=0,399 do ffi.copy(out+y*640,p+((y+line)%400)*640,640)end;return out
end
function R.new(session)return{session=session,bomb_pages={[0]=page(),[1]=page()},bomb_valid={},masks={}}end
local function resolve(s,pattern)
    if pattern>=128 and pattern<256 then local slot=assert(s.slots[pattern],'TH04动态精灵槽为空：'..pattern);return slot.sheet,slot.image end
    if pattern==3 then return s.explosion,0 elseif pattern>=4 and pattern<28 then return s.enemies,pattern-4
    elseif pattern>=28 and pattern<128 then return s.items,pattern-28 end
    error('TH04全局精灵编号无对应素材：'..pattern)
end
local function mask(r,pattern)
    if r.masks[pattern]then return r.masks[pattern]end
    local s=r.session.items;assert(pattern>=28 and pattern<128,'单色掩码图案无效');local bytes={}
    for y=0,15 do for half=0,1 do local n=0;for x=0,7 do if Sprite.pixel(s,pattern-28,half*8+x,y)~=0 then n=n+bit.rshift(128,x)end end;bytes[#bytes+1]=n end end
    r.masks[pattern]=bytes;return bytes
end
local function tile_mask(p,bytes,cel,color)
    assert(cel>=0 and cel<16 and #bytes==2048,'背景BB帧号或范围无效')
    for row=0,22 do for column=0,23 do if bit.band(bytes:byte(cel*128+row*4+math.floor(column/8)+1),bit.rshift(128,column%8))~=0 then rect(p,32+column*16,16+row*16,16,16,color)end end end
end
local function background(r,p)
    local s=r.session;local w,stage=s.world,s.stage;local b=World.boss(w)
    local phase,clock=w.background_phase or b.phase,w.background_clock or b.phase_frame
    local npc=w.boss_active and(w.boss_name=='reimu'or w.boss_name=='marisa')
    local y5=w.boss_active and w.boss_name=='yuuka5';local y6=w.boss_active and w.boss_name=='yuuka6'
    local extra=w.boss_active and(w.boss_name=='mugetsu'or w.boss_name=='gengetsu')
    local nk,ncel=World.modules.boss.reimu.backdrop(phase,clock);local yk,ycel=World.modules.boss.yuuka5.backdrop(phase,clock)
    local eb=extra and World.modules.boss.mugetsu.background(phase,clock)or{};local extra_tiles=false
    for _,d in ipairs(eb)do if d.kind==0 or d.kind==1 then extra_tiles=true end end
    local backdrop=y5 and(yk==2 or yk==4)or npc and(nk==4 or nk==3)or not(extra or y6 or y5 or npc)and w.boss_active and phase>=(w.boss_name=='elly'and 2 or 1)and phase<254
    if backdrop then
        assert(not s.cdg_released[16],'已释放的Boss背景仍被绘制')
        if y5 then
            local function filler()rect(p,32,128,96,256,0);rect(p,32,16,384,112,0)end
            if yk==4 then filler()end;picture(p,stage.backdrop,0,128,128);if yk==2 then filler()end
        elseif npc then
            rect(p,32,16,384,56,1);rect(p,32,328,384,56,1);rect(p,32,72,64,256,1);rect(p,352,72,64,256,1);picture(p,stage.backdrop,0,96,72)
        elseif w.boss_name=='elly'then rect(p,32,128,384,256,0);picture(p,stage.backdrop,0,32,16)
        elseif w.boss_name=='kurumi'then rect(p,32,16,384,80,0);rect(p,32,208,384,192,0);picture(p,stage.backdrop,0,32,96)
        else rect(p,32,16,384,120,1);rect(p,32,264,384,120,0);picture(p,stage.backdrop,0,32,136)end
    end
    local draw_tiles=not y6 and(not extra or extra_tiles)and(not backdrop or not(npc or y5)and phase==(w.boss_name=='elly'and 2 or 1))
    if draw_tiles then
        local cel=math.floor(clock/2);if backdrop then assert(cel>=0 and cel<16,'背景转场BB帧越界')end
        local line=w.background.display_line
        for y=backdrop and 16 or 0,(backdrop and 384 or 400)-1 do
            local py=(y+line)%400;local carpet_copy=(py+400-(stage.carpet_copy_top or 0))%400<(stage.carpet_copy_height or 0)
            for col=0,23 do
                local skip=backdrop and bit.band(stage.transition:byte(cel*128+math.floor((y-16)/16)*4+math.floor(col/8)+1),bit.rshift(128,col%8))~=0
                if not skip then
                    local image=stage.carpet_draw_ring and not carpet_copy and stage.carpet_draw_ring[math.floor(py/16)][col]or BG.draw_image_at(w.background,col*16,y)
                    assert(image<stage.tiles.count,'背景图块越界');ffi.copy(p+y*640+32+col*16,stage.tiles.pixels+image*256+py%16*16,16)
                end
            end
        end
    end
    if npc and(nk==2 or nk==3)then tile_mask(p,stage.transition,ncel,15)end
    if y5 and(yk==3 or yk==4)then tile_mask(p,stage.transition,ycel,15)end
    if extra then for _,d in ipairs(eb)do
        if d.kind==2 then picture(p,stage.backdrop,0,d.x,d.y)
        elseif d.kind==4 then rect(p,32,208,384,176,1)
        elseif d.kind==3 then tile_mask(p,stage.transition,d.x,15)end
    end end
    if y6 then
        local color=0;local put=function(x,y,n)pixel(p,x,y,n)end
        for _,d in ipairs(w.y6bg.draws)do
            if d.kind==1 then color=d.value elseif d.kind==2 then rect(p,32,16,384,368,color)
            elseif d.kind==3 then for _,store in ipairs(w.y6bg.board.stores)do for byte=0,3 do local at=store.offset+byte;if at>=0 and at<32000 then for n=0,7 do put((at*8+n)%640,math.floor((at*8+n)/640),store.color)end end end end
            elseif d.kind==4 then tile_mask(p,stage.transition,d.value,b.tile_column%16)
            elseif d.kind==5 then Y6BG.raster_mono(mask(r,d.value),d.x,d.y,color,put)end
        end
    end
    if stage.stars then for _,d in ipairs(stage.stars.draws)do Stars.raster(stage.star_plane,d.left,d.physical_top,w.background.display_line,function(x,y)return tonumber(p[y*640+x])end,function(x,y,n)pixel(p,x,y,n)end)end end
end
local function draw_boss(r,p)
    local s=r.session;local w=s.world;if not w.boss_active then return end
    local extended=w.boss_name=='yuuka5'or w.boss_name=='yuuka6'or w.boss_name=='gengetsu'
    local draws=w.boss_name=='yuuka6'and w.y6fg.draws or(w.boss_name=='gengetsu'and w.actor.draws or World.boss(w).draws)
    local put=function(x,y,color)pixel(p,x,y,color)end;local read=function(x,y)return tonumber(p[y*640+x])end
    for _,d in ipairs(draws)do
        local kind,x,y,value=d.kind,d.left or d.x,d.top or d.y,d.pattern_or_radius or d.value
        local ex,ey=d.end_left or d.end_x,d.end_top or d.end_y;local color=d.color
        if extended and(kind==5 or kind==9 or kind==12)then
        elseif kind==4 then Circle.raster(x,y,value,extended and nil or{left=32,top=16,right=415,bottom=383},function(a,b)put(a,b,color)end)
        elseif extended and kind==6 then G.disc(x,y,value,function(a,b)put(a,b,color)end)
        elseif extended and kind==7 then G.rectangle(x,y,ex,ey,function(a,b)put(a,b,color)end)
        elseif extended and kind==8 then G.vertical(x,y,ey,function(a,b)put(a,b,color)end)
        elseif not extended and kind==5 then
            local api=World.modules.boss[w.boss_name=='marisa'and'marisa'or'kurumi'];local f=api.line_pixels or api.ray_pixels
            f(x,y,ex,ey,function(a,b)put(a,b,color)end)
        else
            local sheet,image=resolve(s,value)
            if extended then
                if w.boss_name=='gengetsu'and kind==11 then Wave.raster(sheet,image,x,y,d.wavelength,d.amplitude,d.phase,put)
                elseif kind==2 or kind==3 then sprite(p,sheet,image,x,y,false,kind==2 and 2 or 1)
                else Sprite.yuuka(sheet,image,x,y,kind==11 and 1 or kind,read,put)end
            elseif value>=128 then
                if w.boss_name=='marisa'and(kind==7 or kind==8)then Sprite.marisa(sheet,image,x,y,kind,read,put)
                elseif w.boss_name=='mugetsu'then Sprite.yuuka(sheet,image,x,y,kind==1 and 1 or 0,read,put)
                elseif kind==6 or kind==7 then Sprite.reimu(sheet,image,x,y,kind,read,put)
                else sprite(p,sheet,image,x,y,kind==1)end
            else sprite(p,sheet,image,x,y,kind==8,kind==2 and 2 or 1)end
        end
    end
end
local function bomb(r,p)
    local s=r.session;local w=s.world;local bf=w.bomb_frame;local line=w.background.display_line
    local raw=physical(p,line)
    if bf.frame<48 then
        local cel=bf.frame<32 and math.floor(bf.frame/4)or math.floor(bf.frame/2)-8
        for row=0,22 do for col=0,23 do if bit.band(s.bomb_tiles:byte(cel*128+row*4+math.floor(col/8)+1),bit.rshift(128,col%8))~=0 then
            for y=0,15 do ffi.fill(raw+((16+row*16+bf.scroll_line+y)%400)*640+32+col*16,16,s.character==0 and 15 or 2)end
        end end end
    elseif bf.frame<176 then
        local put=function(x,y,color)pixel(raw,x,y,color)end
        for _,d in ipairs(w.bomb.draws)do
            if d.kind==0 then rect(raw,32,16,384,40,d.value);rect(raw,32,330,384,54,d.value)
            elseif d.kind==1 then picture(raw,s.bomb_picture,0,32,56)
            elseif d.kind==4 then Y6BG.raster_mono(mask(r,120),d.x,d.y,d.value,put)end
        end
    end
    return visible(raw,line)
end
function R.main(r,slice)
    local s=r.session;local w=s.world;local p=page();AffixRaster.begin(p,4,0);local black
    for i=0,15 do if math.floor(s.palette[i*3]/16)==0 and math.floor(s.palette[i*3+1]/16)==0 and math.floor(s.palette[i*3+2]/16)==0 then black=i;break end end
    assert(black,'原作调色板没有黑色项');if slice=='foreground'then ffi.fill(p,640*400,255)elseif black~=0 then ffi.fill(p,640*400,black)end
    local bf=w.bomb_frame or{active=false};local bp=w.frame%2;local line=w.background.display_line
    if slice~='foreground'then
    if bf.active and r.bomb_cache_frame~=w.completed_frames then r.bomb_cache_frame=w.completed_frames;r.bomb_base=r.bomb_pages[bp];r.bomb_base_valid=r.bomb_valid[bp]end
    if bf.active and bf.retain_background then assert(r.bomb_base_valid,'Bomb保留页尚未绘制');p=visible(r.bomb_base,line)
    else background(r,p)end
    if r.resume_page and r.resume_frame==w.completed_frames then for i=0,640*400-1 do if r.resume_page[i]~=255 then p[i]=r.resume_page[i]end end end
    if bf.active then p=bomb(r,p)end
    draw_boss(r,p)
    if w.midboss.actor.active then for _,d in ipairs(w.midboss.draws)do local sheet,image=resolve(s,d.pattern);sprite(p,sheet,image,d.left,d.top,d.white)end end
    for i=0,31 do local d=w.enemies.render[i];if d.visible then local sheet,image=resolve(s,d.pattern);sprite(p,sheet,image,16+math.floor(d.x/16),math.floor(d.y/16),d.white)end end
    end
    if slice=='background'then if w.shift then Shake.move(p,line,w.shift)end;return p end
    if slice~='foreground'then
    local shots=w.shots
    if shots.laser.time>32 then
        local dots,bottom=Shots.laser_dots(shots.laser),shots.laser.bottom
        for _,side in ipairs({-24,24})do local left=32+math.floor(bottom.x/16)+side-4;for y=0,math.floor(bottom.y/16)-1 do for x=0,7 do if bit.band(dots,bit.rshift(128,x))~=0 then pixel(p,left+x,16+y,8+(w.frame-1)%2)end end end end
    end
    for i=67,0,-1 do local e=shots.entities[i];if e.flag~=0 and e.flag<18 then local pattern=(e.pattern+(e.flag==1 and e.age%2 or 0))%256;sprite(p,s.items,pattern-28,24+math.floor(e.x/16),8+math.floor(e.y/16))end end
    for _,d in ipairs(w.player_draws)do
        local sheet,image=s.player,d.pattern;if d.kind==2 then sheet,image=s.items,d.pattern-28 elseif d.pattern==3 then sheet,image=s.explosion,0 end
        for y=0,sheet.height-1 do for x=0,sheet.width-1 do local color=Sprite.pixel(sheet,image,x,y);if color~=0 then pixel(p,d.left+x,(d.top+y+400-line)%400,d.kind==1 and 15 or color)end end end
    end
    end
    for _,q in ipairs(Effects.gather.points(w.gathers))do for y=0,7 do for x=0,7 do if Effects.gather.pixel(x,y)then pixel(p,28+math.floor(q.x/16)+x,12+math.floor(q.y/16)+y,q.color)end end end end
    for i=0,95 do local e=w.sparks.entities[i];if e.flag==1 then for y=0,7 do for x=0,7 do if Effects.spark.pixel(e.age%8,x,y)then pixel(p,28+math.floor(e.x/16)+x,12+math.floor(e.y/16)+y,12)end end end end end
    for _,d in ipairs(Items.splash_dots(w.items.splashes))do pixel(p,d.x,d.y,15)end
    for i=0,31 do local e=w.items.entities[i];if e.flag==1 then sprite(p,s.items,16+e.type,24+math.floor(e.x/16),8+math.floor(e.y/16))end end
    for _,d in ipairs(w.points.draws)do Point.raster(font,d,function(x,y,color)pixel(p,x,(y+400-line)%400,color)end)end
    local normal=w.bullet_render_clear==0 and w.bullet_render_zap==0
    for i=439,0,-1 do local e=w.bullets.entities[i]
        if e.flag==1 and not(i<240 and normal)then
            local giant=AffixRaster.giant(p,32+math.floor(e.x/16),16+math.floor(e.y/16),e.movement>=4)
            AffixRaster.select(p,true,giant)
            if i<240 or e.phase<=3 then
                if e.pattern<20 then
                    local sheet,image;if e.pattern<3 then sheet,image=s.player,e.pattern else sheet,image=resolve(s,e.pattern)end
                    Sprite.raw_tiny16(sheet,image,function(x,y,color)pixel(p,24+math.floor(e.x/16)+x,8+math.floor(e.y/16)+y,color)end)
                else sprite(p,s.items,e.pattern-28,24+math.floor(e.x/16),8+math.floor(e.y/16))end
            elseif e.x>=0 and e.x<6144 and e.y>=0 and e.y<5888 then
                local blue=e.pattern==54 or e.pattern==55 or e.pattern==57 or(e.pattern>=76 and e.pattern<92)
                sprite(p,s.enemies,(blue and 19 or 23)+math.floor(e.phase/4)-4,16+math.floor(e.x/16),math.floor(e.y/16))
            end
        end
    end
    AffixRaster.select(p,false,false)
    if normal then for _,color in ipairs({15,9})do for i=239,0,-1 do local e=w.bullets.entities[i];if e.flag==1 and w.bullets.pellet_visible[i]then
        local giant=RogueAffixes and RogueAffixes.enabled()and RogueAffixes.giant_bullets
        if color==15 and giant then AffixRaster.giant(p,32+math.floor(e.x/16),16+math.floor(e.y/16),false)end
        AffixRaster.select(p,true,giant)
        for y=0,7 do for x=0,7 do
        if Bullets.pellet_pixel(x,y)==color then pixel(p,28+math.floor(e.x/16)+x,12+math.floor(e.y/16)+y,color)end
    end end end end end end
    AffixRaster.select(p,false,false)
    for i=0,15 do local e=w.circles.entities[i];if e.flag==1 then Circle.raster(e.x,e.y,e.radius,nil,function(x,y)pixel(p,x,y,w.circles.color)end)end end
    Titles.raster(s.title_masks,w.title_draws,line,function(x,y,color)pixel(p,x,y,color)end)
    if w.shift then Shake.move(p,line,w.shift);AffixRaster.shift(p,line,w.shift)end
    if bf.active then r.bomb_pages[bp]=physical(p,line);r.bomb_valid[bp]=true end
    return p
end
function R.colors(r,tone)
    local s=r.session;local w=s.world;local raw={};for i=0,47 do raw[i]=s.palette[i]end
    if w.boss_active then local b=World.boss(w);for i=0,2 do raw[i]=b.palette_zero[i+1]end end
    for i=0,2 do raw[42+i]=w.life.palette14[i+1]end
    return Palette.rgba(raw,tone or w.life.palette_tone)
end
local function colored(p,colors,transparent)
    local table32=ffi.new('uint32_t[16]')
    for i=0,15 do local c=colors[i];table32[i]=c[1]+c[2]*256+c[3]*65536+4278190080 end
    local result=ffi.new('uint32_t[?]',640*400);for i=0,640*400-1 do result[i]=AffixRaster.resolve(p,i,colors,transparent and 'foreground'or nil,i%640,math.floor(i/640))or(p[i]==255 and(transparent and 0 or 4278190080)or table32[p[i]])end
    return result
end
function R.rgba(r,p,tone)
    local result=colored(p,R.colors(r,tone));local s=r.session
    Text.overlay(s.world.text,result,s.gaiji,s.font,math.floor(s.refreshes/32)%4~=0);return result
end
local function copy_page(p)local out=page();ffi.copy(out,p,640*400);return out end
local function dialog_pixel(r,x,y,color)
    if x>=0 and x<640 and y>=0 and y<400 then r.dialog.indices[y*640+x]=color end
end
local function begin_dialog(r)
    local s=r.session;local front=r.dialog_front or{indices=R.main(r),colors=R.colors(r)};r.dialog_front=nil
    local indices=copy_page(front.indices)
    for y=0,399 do for x=0,639 do if x<32 or x>=416 or y<16 or y>=384 then
        local n=tonumber(indices[y*640+x]);local color=front.colors[n]
        if color and color[1]==0 and color[2]==0 and color[3]==0 then indices[y*640+x]=255 end
    end end end
    r.dialog={indices=indices,glyphs={}}
end
local function dialog_event(r,e)
    local s,d=r.session,assert(r.dialog)
    if e.kind==0 then
        local kept={};for _,g in ipairs(d.glyphs)do if not(g.a>=e.a and g.a<e.a+240 and g.b>=e.b and g.b<e.b+48)then kept[#kept+1]=g end end;d.glyphs=kept
    elseif e.kind==1 or e.kind==2 then d.glyphs[#d.glyphs+1]=e
    elseif e.kind==3 then
        assert(d.back,'TH04对话的复制背景尚未准备')
        for y=0,127 do for x=0,127 do dialog_pixel(r,e.a+x,e.b+y,tonumber(d.back[(e.b+y)*640+e.a+x]))end end
    elseif e.kind==4 then
        local player=e.a==32;local image=e.c-(player and 2 or 8);local sheet=player and s.player_faces or s.stage.faces
        assert(not s.cdg_released[(player and 2 or 8)+image],'已释放的对话肖像仍被读取');picture(d.indices,sheet,image,e.a,e.b)
    elseif e.kind==5 then
        assert(e.c>=128 and e.c<256,'对话精灵超出动态图像槽');local sheet,image=resolve(s,e.c)
        for y=0,sheet.height-1 do for x=0,sheet.width-1 do local color=Sprite.pixel(sheet,image,x,y);if color~=0 then dialog_pixel(r,e.a+x,(e.b+y)%400,color)end end end
    end
end
function R.attach(r)
    local s=r.session
    local function chain(name,fn)
        local previous=s.services[name];s.services[name]=function(...)
            fn(...);if previous then return previous(...)end
        end
    end
    chain('completed_frame',function()if s.world.bomb_frame.active then R.main(r)end end)
    chain('capture_dialog_before_prefix',function()r.dialog_front={indices=R.main(r),colors=R.colors(r)}end)
    chain('begin_dialog',function()begin_dialog(r)end)
    chain('dialog_box',function(_,density)
        for _,origin in ipairs({{48,192},{80,320}})do for y=0,47 do for x=0,319 do if(x-y)%4<=density then dialog_pixel(r,origin[1]+x,origin[2]+y,1)end end end end
    end)
    chain('copy_dialog_background',function()r.dialog.back=copy_page(r.dialog.indices)end)
    chain('dialog_event',function(_,e)dialog_event(r,e)end)
    chain('finish_dialog',function()
        if s.dialog.kind=='after'then r.resume_page=r.dialog.back;r.resume_frame=s.world.completed_frames+1 end
        r.dialog=nil
    end)
end
function R.display(r)
    local s=r.session
    if not s.dialog then local indices=R.main(r);return indices,R.rgba(r,indices)end
    local d=assert(r.dialog,'TH04对话显示层未连接');local result=colored(d.indices,Palette.rgba(s.palette,s.script.tone))
    for _,glyph in ipairs(d.glyphs)do for y=0,15 do for x=0,15 do
        local set
        if glyph.kind==1 then set=Font.pixel(s.font,glyph.c,x,y)
        else
            local base=32+s.gaiji:byte(29)+s.gaiji:byte(30)*256;assert(glyph.c>=0 and glyph.c<256,'对话外字编号越界')
            set=bit.band(s.gaiji:byte(base+glyph.c*32+y*2+math.floor(x/8)+1),bit.rshift(128,x%8))~=0
        end
        local sx,sy=glyph.a+x,glyph.b+y
        if set and sx>=0 and sx<640 and sy>=0 and sy<400 then result[sy*640+sx]=4294967295 end
    end end end
    Text.overlay(s.world.text,result,s.gaiji,s.font,math.floor(s.refreshes/32)%4~=0);return d.indices,result
end
function R.layer(r,slice)
    assert(slice=='background'or slice=='foreground','TH04项目绘制层无效')
    if r.session.dialog then
        if slice=='background'then return R.display(r)end
        local p=page();ffi.fill(p,640*400,255);return p,colored(p,R.colors(r),true)
    end
    local p=R.main(r,slice);local result=colored(p,R.colors(r),slice=='foreground');local s=r.session
    if slice=='foreground'then Text.overlay(s.world.text,result,s.gaiji,s.font,math.floor(s.refreshes/32)%4~=0)end
    return p,result
end
R.sprite,R.picture,R.pixel,R.rect,R.physical,R.visible=sprite,picture,pixel,rect,physical,visible
return R
