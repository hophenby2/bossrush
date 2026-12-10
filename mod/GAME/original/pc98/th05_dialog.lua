-- TH05 dialog/*.cpp、run.inl和opcode.inl；保留TX2机体区段及跨战前/战后游标。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local O=dofile('mod/GAME/original/pc98/th05_overlay.lua');local D={}
local function word(s,at)local a,b=s:byte(at+1,at+2);assert(b,'TH05 TX2头被截断');return a+b*256 end
function D.new()return{bytes='',offset=0,x=0,y=0,side=0,kanji='  ',status='idle',calls=0}end
function D.load(d,raw,character)
    assert(character>=0 and character<4 and #raw>=10,'TH05 TX2机体区段无效');local first,last=word(raw,character*2),word(raw,character*2+2)
    assert(first>=10 and last>=first and last<=#raw,'TH05 TX2区段越过文件拥有范围');d.bytes,d.offset=raw:sub(first+1,last),0
end
local function take(d)local n=assert(d.bytes:byte(d.offset+1),'TH05 TX2缺少终止指令');d.offset=d.offset+1;return n end
local function filename(d)local zero=assert(d.bytes:find('\0',d.offset+1,true),'TH05 TX2文件名未终止');local s=d.bytes:sub(d.offset+1,zero-1);d.offset=zero;return s end
local function delay(n)coroutine.yield({kind='delay',frames=n})end
local function wipe(d,x,y,out)for row=y,y+2 do for col=x,x+29 do out('sjis_char',{x=col,y=row,character=32,attribute=225})end end end
local function clean(c,out)
    if c.stage_id~=6 then out('clean_sprites',{first=180,last=320})
    else
        out('clean_sprites',{first=36,last=320});out('load_bfnt','st06_16.bft');for i=36,171 do out('convert_tiny',i)end;out('load_bfnt',c.character==3 and'bomb3.bft'or'bomb0.bft')
    end
end
function D.op(d,command,c,out)
    if command==0 or command==1 then d.x,d.y,d.side=command==0 and 20 or 6,command==0 and 20 or 12,command
    elseif command==2 then
        local face=take(d);delay(1);if face~=255 then out('dialog_face_load',{side=d.side,face=face})end;delay(1);local left,top=d.side==0 and 32 or 288,d.side==0 and 240 or 112
        out('dialog_face_unput',{left=left,top=top});if face~=255 then out('dialog_face_put',{left=left,top=top,side=d.side,face=face});out('dialog_face_free')end
    elseif command==3 then out('load_bfnt',filename(d))
    elseif command==4 then clean(c,out)
    elseif command==5 then local name=filename(d);if name:sub(1,1)=='$'then out('kaja_interrupt',256)else out('sound_load',{name=name,operation=1536});out('kaja_interrupt',0)end
    elseif command==6 then local left=take(d)+take(d)*256;local top=take(d)+take(d)*256;local pattern=take(d);out('dialog_sprite',{left=M.word(left),top=M.word(top),pattern=pattern})
    elseif command==9 then wipe(d,6,12,out);wipe(d,20,20,out);local speed=take(d);out('palette_white_out',speed)
    elseif command==10 then out('palette_white_in',take(d))
    elseif command==11 then d.y=M.word(d.y+1);d.x=d.side==0 and 20 or 6;return true
    elseif command==12 then local glyph=take(d);out('gaiji_char',{x=d.x,y=d.y,glyph=glyph,attribute=225});d.x=M.word(d.x+2);return true
    elseif command==13 then return true
    elseif command==14 then wipe(d,d.x,d.y,out)end
    return false
end
local function run(d,c,out)
    while true do
        local command=take(d);if command==255 then break
        elseif command==13 then
            d.x,d.y=d.side==0 and 20 or 6,d.side==0 and 20 or 12
            out('text_boxfill',{left=20,top=20,right=50,bottom=23,attribute=33});out('text_boxfill',{left=6,top=12,right=36,bottom=15,attribute=33});wipe(d,d.x,d.y,out)
            while true do
                local ch=take(d);if ch==255 then coroutine.yield({kind='release'});coroutine.yield({kind='press'});break
                elseif not D.op(d,ch,c,out)then
                    d.kanji=string.char(ch,take(d));out('sjis_string',{x=d.x,y=d.y,bytes=d.kanji,attribute=225});d.x=M.word(d.x+2)
                    -- input_sense按位OR入key_det；按住键时两次采样均非零，原循环不等待。
                    if(d.keys or 0)==0 then delay(2)end
                end
            end
        else D.op(d,command,c,out)end
    end;O.wipe(out)
end
function D.begin(d,c,out)
    assert(not d.thread and c.resident.demo_num==0,'TH05普通对话调用状态无效');d.status,d.calls='running',d.calls+1
    d.thread=coroutine.create(function()
        out('cdg_free',0);O.wipe(out);c.palette_tone=100;out('palette_show');out('access_page',c.page_front)
        for i=0,2 do out('dialog_box',{left=48,top=192,tile=i});out('dialog_box',{left=80,top=320,tile=i});delay(12)end
        out('playfield_copy_front_to_back');run(d,c,out);out('load_cdg',{slot=0,name='bb'..c.character..'.cdg'});out('access_page',c.page_back);delay(1)
    end)
end
function D.advance(d,keys,out)
    if not d.thread then return false end
    d.keys=keys
    if d.wait then
        if d.wait.kind=='delay'then d.wait.frames=d.wait.frames-1;if d.wait.frames>0 then return false end
        elseif d.wait.kind=='release'then if keys~=0 then return false end
        elseif d.wait.kind=='press'then if keys==0 then return false end end;d.wait=nil
    end
    local ok,value=coroutine.resume(d.thread);if not ok then error(debug.traceback(d.thread,tostring(value)))end
    if coroutine.status(d.thread)=='dead'then d.thread=nil;d.status='stopped';return true end
    d.wait=value;return false
end
D.clean=clean
D.run=run
return D
