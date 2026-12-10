local D=dofile('mod/GAME/original/pc98/th02_dialog.lua');local A=dofile('mod/GAME/original/pc98/assets.lua');local a=A.new(2);local bit=require('bit')
if arg[1]=='--export'then for stage=0,5 do local f=assert(io.open(arg[2]..'/stage'..stage..'.txt','wb'));f:write(A.read(a,'a1/STAGE'..stage..'.TXT'));f:close()end;return end
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local cases=0;io.stdout:setvbuf('line')
for stage=0,5 do for _,continues in ipairs({0,1,12,99})do for mode=0,2 do
    local m=D.new();D.load(m,A.read(a,'a1/STAGE'..stage..'.TXT'));local c={stage_id=stage,scroll_line=cases*37%400,page_back=cases%2,page_front=1-cases%2,tile_mode=cases%3}
    local p={x=208,y=320,option={[0]={x=177,y=337},[1]={x=193,y=353}}};local hash,count,polls=2166136261,0,0
    local function event(...)local q={...};for i=1,5 do hash=word(hash,q[i]or 0)end;count=count+1 end
    local function sink(k,q)
        if k=='overlay_wipe'then event(1)elseif k=='graph_scroll'then event(3,q)elseif k=='palette_100'then event(4)elseif k=='access_page'then event(5,q)
        elseif k=='egc_start_copy'then event(7)elseif k=='invalidate'then event(8,q.x,q.y,q.width,q.height)elseif k=='tiles_render'then event(9)elseif k=='egc_off'then event(10)
        elseif k=='draw32'then event(11,q.x,q.y,q.patnum)elseif k=='draw16'then event(12,q.x,q.y,q.patnum)elseif k=='grcg'then event(13,q)elseif k=='box'then event(14,q.left,q.top,q.right,q.bottom)
        elseif k=='grcg_off'then event(15)elseif k=='face_tile'then event(16,q.x,q.y,q.image)
        elseif k=='text'then event(17,q.x,q.y,q.attribute);hash=word(hash,#q.text);for i=1,#q.text do hash=update(hash,q.text:byte(i))end
        elseif k=='music_command'then event(19,q.command,q.argument)elseif k=='sound_force'then event(22,q)else error(k)end
    end
    local h={continues=continues,wait=function(n)event(6,n)end,score_bonus=function()event(2)end,key_delay=function()event(18)end,fade=function(k,n)event(k=='white_out'and 20 or 21,n)end,
        keys=function()local key=mode==0 and 0 or mode==1 and 16 or polls%5==0 and 16 or 0;polls=polls+1;return key end}
    local function report(part)local data=2166136261;for i=0,5119 do data=update(data,m.text[i])end;print(cases,part,data,hash,count,polls,m.cur,m.restore_none and 1 or 0,c.tile_mode);hash,count=2166136261,0 end
    local function script(name)D.script(m,name,p,c,sink,h)end
    script('pre');report(0)
    if stage==0 or stage==2 then script('preboss');script('post');script('pre');script('postboss')
    elseif stage==1 then script('stage2_pre_intro');script('preboss');script('post');script('pre');script('postboss')
    elseif stage==3 then script('stage4_pre_intro');script('preboss');script('stage4_pre_marisa');script('post');script('pre');script('stage4_post')
    elseif stage==4 then script('stage5_pre_intro');script('stage5_pre_unsealed');script('stage5_pre_winged');script('post');script('pre');script('stage5_form1defeat');if continues==0 then script('stage5_post')end
    else script('extra_pre_intro');script('preboss');script('post');script('pre');script('postboss')end
    report(1);script('post');report(2);cases=cases+1
end end end
