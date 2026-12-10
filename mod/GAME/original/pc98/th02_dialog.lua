-- TH02 dialog/dialog.cpp：双页滑入/滑出、原面部序列、逐字节文本及续关分支。
local V=dofile('mod/GAME/original/pc98/th02_math.lua');local sequences=dofile('mod/GAME/original/2/dialog_sequences.lua');local D={}
local function rolled(y,c)y=V.word(y+c.scroll_line);if y>=400 then y=V.word(y-400)end;return y end
local function draw(o,k,x,y,p)o(k,{x=V.word(x),y=V.word(y),patnum=p})end
function D.new()local m={text={},cur=0,restore_none=false};for i=0,5119 do m.text[i]=0 end;return m end
function D.load(m,raw)
    assert(#raw<=5120 and #raw%80==0,'TH02对话文件越过原64×80字节');for i=1,#raw do m.text[i-1]=raw:byte(i)end;m.cur,m.loaded=0,#raw
end
function D.put_player(m,p,c,o)
    draw(o,'draw32',p.x,rolled(p.y,c),0);local q=p.option[c.page_back];local top=rolled(q.y,c);draw(o,'draw16',q.x,top,72);draw(o,'draw16',q.x+48,top,72)
end
function D.box_put(m,left,top,bottom,o)
    local function pair(pattern)
        if left>=16 and left<=400 then draw(o,'draw32',left,top,pattern);draw(o,'draw32',left,bottom,pattern+8)end;left=V.word(left+32)
    end
    for i=34,36 do pair(i)end;for i=0,7 do pair(37)end;pair(38);return left
end
local function slide(m,p,c,o,h,left,top,bottom)
    left=V.word(left-16);h.wait(1);o('egc_start_copy');o('invalidate',{x=32,y=320,width=384,height=80});o('tiles_render');o('egc_off');D.put_player(m,p,c,o);return left,D.box_put(m,left,top,bottom,o)
end
function D.pre(m,p,c,o,h)
    o('overlay_wipe');assert(h.score_bonus)();o('graph_scroll',c.scroll_line);c.palette_tone=100;o('palette_100');o('access_page',c.page_front);o('overlay_wipe')
    local top=rolled(320,c);local bottom=V.word(top+32);if bottom>=400 then bottom=V.word(bottom-400)end;local left=400
    if c.tile_mode==2 then m.restore_none,c.tile_mode=true,0 else m.restore_none=false end
    while left>32 do left=slide(m,p,c,o,h,left,top,bottom)end
end
function D.post(m,p,c,o,h)
    o('overlay_wipe');local top=rolled(320,c);local bottom=V.word(top+32);if bottom>=400 then bottom=V.word(bottom-400)end;local left,mut=32,0
    repeat left,mut=slide(m,p,c,o,h,left,top,bottom)until mut<48
    if m.restore_none then m.restore_none,c.tile_mode=false,2 end;o('access_page',c.page_back)
end
function D.face(m,id,c,o)
    local top=rolled(328,c)
    if id==255 then o('grcg',0);o('box',{left=40,top=top,right=87,bottom=V.word(top+47)});o('grcg_off');return end
    local tops={[0]=top};for i=1,2 do local y=V.word(tops[i-1]+16);tops[i]=y>=400 and V.word(y-400)or y end
    for row=0,2 do for col=0,2 do o('face_tile',{x=40+col*16,y=tops[row],image=id+row*16+col})end end
end
local function text(o,line,bytes)o('text',{x=14,y=21+line,text=bytes,attribute=0xe1})end
function D.wipe(o)text(o,0,string.rep(string.char(0x81,0x40),18));text(o,1,string.rep(string.char(0x81,0x40),18))end
function D.text_put(m,box,line,n,o)
    assert(box>=0 and box<64 and n>=0 and n<=40,'TH02对话缓冲越界');local q={};for i=0,n-1 do local b=m.text[box*80+line*40+i];if b==0 then break end;q[#q+1]=string.char(b)end;text(o,line,table.concat(q))
end
function D.advance(m,id,c,o,h)
    D.wipe(o);local cursor,loops,box=6,0,m.cur
    while cursor<=80 do
        local keys=assert(h.keys)();D.face(m,id,c,o)
        if cursor<=36 then D.text_put(m,box,0,cursor,o)elseif cursor<=72 then D.text_put(m,box,1,cursor-36,o)end
        loops=loops+1;local delay=1;if keys==0 then delay=3;h.wait(1)end;if loops%delay==0 then cursor=cursor+2 end
    end
    assert(h.key_delay)();m.cur=(m.cur+1)%256
end
local function boxes(m,list,c,o,h)for _,id in ipairs(list)do D.advance(m,id,c,o,h)end end
function D.generic(m,sequence,c,o,h)boxes(m,assert(sequences.generic[c.stage_id*2+sequence+1]),c,o,h)end
function D.script(m,name,p,c,o,h)
    local scripts=sequences.scripts
    if name=='pre'then D.pre(m,p,c,o,h)elseif name=='post'then D.post(m,p,c,o,h)
    elseif name=='preboss'then D.generic(m,0,c,o,h)elseif name=='postboss'then D.generic(m,1,c,o,h)
    elseif name=='stage2_pre_intro'then boxes(m,{0,96},c,o,h)
    elseif name=='stage4_pre_intro'then boxes(m,scripts.stage4_pre_intro_faces,c,o,h)
    elseif name=='stage4_pre_marisa'then boxes(m,scripts.stage4_pre_marisa_faces,c,o,h);D.wipe(o)
    elseif name=='stage4_post'then
        D.generic(m,1,c,o,h)
        if h.continues~=0 then
            boxes(m,scripts.stage4_post_continued_before_box_face,c,o,h);local digit=math.floor(h.continues/10);assert(digit<10,'TH02原两位续关数字表越界')
            if digit~=0 then m.text[m.cur*80+8],m.text[m.cur*80+9]=0x82,0x4f+digit end
            digit=h.continues%10;m.text[m.cur*80+10],m.text[m.cur*80+11]=0x82,0x4f+digit;boxes(m,scripts.stage4_post_continued_after_box_face,c,o,h)
        else m.cur=(m.cur+#scripts.stage4_post_continued_before_box_face+#scripts.stage4_post_continued_after_box_face)%256;boxes(m,scripts.stage4_post_notcontinued_box_face,c,o,h)end
    elseif name=='stage5_pre_intro'then boxes(m,{6,105},c,o,h)
    elseif name=='stage5_pre_unsealed'then
        boxes(m,{6,105},c,o,h)
        if h.continues~=0 then boxes(m,scripts.stage5_pre_unsealed_continued_faces,c,o,h);m.cur=(m.cur+#scripts.stage5_pre_unsealed_notcontinued_faces)%256
        else m.cur=(m.cur+#scripts.stage5_pre_unsealed_continued_faces)%256;boxes(m,scripts.stage5_pre_unsealed_notcontinued_faces,c,o,h)end
    elseif name=='stage5_pre_winged'then boxes(m,{105},c,o,h)
    elseif name=='stage5_form1defeat'then
        if h.continues~=0 then boxes(m,scripts.stage5_form1defeat_continued_faces,c,o,h)
        else m.cur=(m.cur+#scripts.stage5_form1defeat_continued_faces)%256;boxes(m,scripts.stage5_form1defeat_notcontinued_faces,c,o,h)end
    elseif name=='stage5_post'then
        o('overlay_wipe');o('music_command',{command=1,argument=0})
        local function face()D.advance(m,105,c,o,h)end
        local function flash()assert(h.fade)('white_out',0);o('sound_force',5);h.fade('white_in',0)end
        face();flash();h.wait(10);face();h.wait(30);flash();h.wait(20);face();h.wait(20);face();flash();h.wait(20);flash();h.wait(20);flash();h.fade('white_out',3)
    elseif name=='extra_pre_intro'then boxes(m,{255,0,255},c,o,h)else error('TH02未知原对话入口：'..tostring(name))end
end
function D.key_delay(h)
    local function sense()local keys=h.keys();h.wait(2);local after=h.keys();return keys~=0 or after~=0 end
    while sense()do end;while not sense()do end
end
function D.fade(c,o,h,kind,speed)
    assert(kind=='white_out'or kind=='white_in','TH02未知原白色渐变');local first,last,step=kind=='white_out'and 100 or 200,kind=='white_out'and 200 or 100,kind=='white_out'and 6 or -6
    c.palette_tone=first;h.wait(1)
    for i=0,16 do c.palette_tone=first+i*step;o('palette',{tone=c.palette_tone,colors=c.palette});if speed>0 then h.wait(speed)end end
    c.palette_tone=last;o('palette',{tone=last,colors=c.palette})
end
return D
