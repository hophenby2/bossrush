-- TH05 hud/overlay.cpp；原TRAM淡入/标题溶解/事件弹窗，所有时钟跨回调保留。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local D=dofile('mod/GAME/original/pc98/th05_draw.lua');local O={enter=0x6f83,leave=0x7020,titles=0x711d,bgm=0x732a,popup=0x7459}
local function char(out,x,y,g,a)out('gaiji_char',{x=x,y=y,glyph=g,attribute=a})end
local function string_put(out,x,y,s,a)out('gaiji_string',{x=x,y=y,bytes=s,attribute=a})end
local function text(out,x,y,s,a)out('sjis_string',{x=x,y=y,bytes=s,attribute=a})end
local function line_wipe(out,y,attr)text(out,4,y,string.rep(' ',48),attr or 225)end
function O.wipe(out,attr)for y=1,23 do line_wipe(out,y,attr)end end
function O.new()local g={fade=0,boss_frame=0,popup_frame=0,dissolve=0,titles_frame=0,stage_length=0,stage_bgm_length=0,boss_length=0,popup_length=0,popup_id=0,reached=0,left=0,dest=0,shift={}};for i=0,13 do g.shift[i]=0 end;return g end
local function glyphs(first,count)local s={};for i=0,count-1 do s[#s+1]=string.char(first+i)end;return table.concat(s)end
local popups={[0]=glyphs(64,8),glyphs(72,5),glyphs(88,4),glyphs(80,8),glyphs(101,10)}
local function bold(s)local t={};for i=1,#s do t[#t+1]=string.char(s:byte(i)==32 and 2 or s:byte(i)+105)end;return table.concat(t)end
local function fade(frame,out)
    if frame%8==0 then local cel=math.floor(frame/8);if cel~=0 then for y=1,23 do for x=4,51,2 do char(out,x,y,64-cel,1)end end end end
end
local function dissolve(g,c,left,top,len,out)
    local x,right=(left-1)*8,(len+left-1)*8;local y=D.scroll(top,c)
    while x<right do out('bb_text',{left=x,top=y,sprite=g.dissolve});x=x+16 end
end
local function bgm_put(out,s,len)char(out,48-len,23,3,193);text(out,51-len,23,s,225)end
local function bgm_dissolve(g,c,len,out)
    out('grcg_mode',192);out('grcg_color',11);dissolve(g,c,48-len,5760,2,out);out('grcg_color',15);dissolve(g,c,51-len,5760,len,out);out('grcg_off')
end
local function titles_dissolve(g,c,len,out)
    out('grcg_mode',192);out('grcg_color',11);dissolve(g,c,c.stage_id<5 and 21 or 17,2688,c.stage_id<5 and 14 or 22,out);dissolve(g,c,48-len,5760,2,out)
    out('grcg_color',15);dissolve(g,c,51-len,5760,len,out);dissolve(g,c,28-math.floor(g.stage_length/2),3200,g.stage_length,out);out('grcg_off')
end
local function dissolve_out(g,frame,out)if frame==192 then O.wipe(out);g.dissolve=0 elseif frame%2==0 then g.dissolve=(g.dissolve+1)%256 end end
local function dissolve_in(g,frame)if frame%4==0 and frame~=0 then g.dissolve=(g.dissolve+1)%256;if g.dissolve>=24 then g.dissolve=0 end end end
function O.titles_render(g,c,out)
    local frame=g.titles_frame
    if frame>=192 then
        dissolve_out(g,frame,out)
        if g.dissolve>=16 then if frame%2~=0 then c.overlay1=c.null_near;g.titles_frame,g.dissolve=0,0;return end
        else titles_dissolve(g,c,g.stage_bgm_length,out)end
    else
        if frame==0 then g.dissolve,g.stage_length,g.stage_bgm_length=16,#c.stage_title,#c.stage_bgm_title end
        if g.dissolve>=16 then
            if g.dissolve==22 then
                local title=c.stage_id==5 and bold('FINAL STAGE')or c.stage_id==6 and bold('EXTRA STAGE')or bold('STAGE ')..string.char(161+c.stage_id)
                string_put(out,c.stage_id<5 and 21 or 17,11,title,193);text(out,28-math.floor(g.stage_length/2),13,c.stage_title,225);bgm_put(out,c.stage_bgm_title,g.stage_bgm_length)
            end;titles_dissolve(g,c,g.stage_bgm_length,out);dissolve_in(g,frame)
        end
    end;g.titles_frame=(frame+1)%256
end
function O.bgm_render(g,c,out)
    local frame=g.boss_frame
    if frame>=192 then
        dissolve_out(g,frame,out)
        if g.dissolve>=16 then if frame%2~=0 then c.overlay1=c.null_near;g.boss_frame=0;return end else bgm_dissolve(g,c,g.boss_length,out)end
    else
        if frame==0 then g.dissolve,g.boss_length=16,#c.boss_bgm_title end
        if g.dissolve>=16 then if g.dissolve==22 then bgm_put(out,c.boss_bgm_title,g.boss_length)end;bgm_dissolve(g,c,g.boss_length,out);dissolve_in(g,frame)end
    end;g.boss_frame=(frame+1)%256
end
function O.popup_render(g,c,out)
    local frame=g.popup_frame
    if c.overlay_popup_id_new~=g.popup_id and frame>=64 then line_wipe(out,2);line_wipe(out,23);frame=0 end
    if frame==0 then
        g.popup_id=c.overlay_popup_id_new;for i=0,7 do g.shift[i]=2 end;g.popup_length=#assert(popups[g.popup_id],'TH05弹窗编号越界');g.shift[g.popup_length]=0
        g.left=52-g.popup_length*2;g.dest=g.popup_id==2 and 16 or 28-g.popup_length;g.reached=0
    end
    if frame>=128 then line_wipe(out,2);g.popup_frame=0;c.overlay2=c.null_near;return end
    local function put(x,s)string_put(out,x,2,s,225)end
    if frame<g.popup_length-1 then
        for i=0,g.popup_length-2 do g.shift[i]=g.shift[i+1]end;g.shift[g.popup_length-1]=popups[g.popup_id]:byte(frame+1)
        local s={};for i=0,13 do if g.shift[i]==0 then break end;s[#s+1]=string.char(g.shift[i])end;put(g.left,table.concat(s))
    elseif g.left>g.dest then
        put(g.left,popups[g.popup_id]);if g.left+g.popup_length*2<=50 then out('sjis_char',{x=g.left+g.popup_length*2,y=2,character=8224,attribute=225})end;g.left=M.word(g.left-2)
    else
        if g.reached==0 then g.reached=1;line_wipe(out,2)end;put(g.dest,popups[g.popup_id]);if g.popup_id==2 then out('hud_points',{x=28,y=2,points=c.overlay_popup_bonus})end
    end;g.popup_frame=(frame+1)%256
end
function O.render(g,c,out)
    local cb=c.overlay1
    if cb==O.enter then
        if g.fade>=72 then O.wipe(out);if c.resident.demo_num==0 or c.resident.demo_num==5 then c.overlay1=O.titles else c.overlay1=c.null_near;string_put(out,18,12,bold('DEMO PLAY'),195)end;g.titles_frame=0
        else fade(g.fade,out);g.fade=(g.fade+1)%256 end
    elseif cb==O.leave then if g.fade==0 then O.wipe(out,5);c.overlay1=c.null_near else g.fade=(g.fade-1)%256;fade(g.fade,out)end
    elseif cb==O.titles then O.titles_render(g,c,out)
    elseif cb==O.bgm then O.bgm_render(g,c,out)
    else assert(cb==c.null_near,'TH05未知overlay1回调')end
    if c.overlay2==O.popup then O.popup_render(g,c,out)else assert(c.overlay2==c.null_near,'TH05未知overlay2回调')end
end
function O.invalidate(g,c,out)
    local frame=(g.titles_frame+g.boss_frame)%256;if frame==0 then return end
    if frame>=192 or frame<=34 then for _,y in ipairs({2688,3200,5760})do out({x=3072,y=y,width=384,height=32})end end
end
return O
