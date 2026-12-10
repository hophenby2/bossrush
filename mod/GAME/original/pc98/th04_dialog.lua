-- 来源：N0zoM1z0/th04 port64/dialog.cpp。保留跨战前/战后场景的脚本游标。
local D={}
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
function D.new(bytes)
    return{bytes=bytes,offset=0,x=0,y=0,side=0,number_default=0,status='idle',box=false,
        stop_after_wait=false,ticks=0,press_budget=0,press_elapsed=0,tone=100,
        fade_end=100,fade_step=0,fade_speed=0,after={},input_mode=0}
end
function D.stage_gate(speed,page)return speed==0 and page==1 end
function D.begin(s)
    assert(s.status=='idle'or s.status=='stopped','TH04对话已经开始')
    s.status,s.box,s.tone,s.input_mode='running',false,100,0
end
local function separator(c)return c<=32 or c==127 end
local function peek(s)return s.bytes:byte(s.offset+1)or 0 end
local function take(s)
    local c=assert(s.bytes:byte(s.offset+1),'TH04对话缺少外层终止指令');s.offset=s.offset+1;return c
end
local function number(s,fallback)
    if fallback~=nil then s.number_default=V.wrap(fallback)end
    local value,n=0,0
    while n<3 and peek(s)>=48 and peek(s)<=57 do value=value*10+take(s)-48;n=n+1 end
    return n>0 and value or s.number_default
end
local function second(s)if peek(s)==44 then take(s);return number(s)end;return s.number_default end
local function filename(s)
    local name='';while #name<12 do local c=take(s);if separator(c)then break end;name=name..string.char(c)end;return name
end
local function event(kind,a,b,c,d,name)return{kind=kind,a=a or 0,b=b or 0,c=c or 0,d=d or 0,name=name or ''}end
local function stop(s,sink)
    if s.box then s.box=false else s.status='stopped';sink(event(17))end
end
local function delay(s,sink,frames,after)
    sink(event(9,frames));s.ticks,s.after,s.fade_step,s.status=frames,after or {},0,'delay'
end
local function op(s,c,sink)
    if c>=65 and c<=90 then c=c+32 end
    if c==110 then s.y=V.wrap(s.y+16);s.x=s.side~=0 and 48 or 160
    elseif c==116 then local n=number(s,100);delay(s,sink,1,{event(11,n)})
    elseif c==102 or c==119 then
        local direction=peek(s);if direction~=105 and direction~=111 then return end
        take(s);local speed=number(s,1)
        local from=c==119 and(direction==105 and 200 or 100)or(direction==105 and 0 or 100)
        local to=direction==105 and 100 or(c==119 and 200 or 0)
        sink(event(12,c==119 and 1 or 0,direction==105 and 1 or 0,speed))
        s.tone,s.fade_end,s.fade_step,s.fade_speed=from,to,from<to and 6 or -6,speed
        s.ticks,s.status,s.after=1+speed,'delay',{}
    elseif c==103 then
        if peek(s)==97 then take(s);local n=number(s,0);sink(event(2,s.x,s.y,n,225));s.x=V.wrap(s.x+16)
        else
            local n=number(s,8)
            for i=0,n do s.after[#s.after+1]=event(16,i%2==1 and 4 or 396);s.after[#s.after+1]=event(9,1)end
            s.after[#s.after+1]=event(16)
        end
    elseif c==107 or c==36 then
        s.press_budget=c==36 and 0 or number(s,0);s.press_elapsed=0;s.stop_after_wait=c==36
        sink(event(10,s.press_budget));s.status='release'
    elseif c==61 then
        local n=number(s,1);local left,top=s.side~=0 and 288 or 32,s.side~=0 and 112 or 240
        local after={event(3,left,top)};if n~=255 then after[#after+1]=event(4,left,top,n+(s.side~=0 and 8 or 2))end
        delay(s,sink,1,after)
    elseif c==98 then local left=number(s,0);local top=second(s);local pattern=second(s);delay(s,sink,1,{event(5,left,top,pattern)})
    elseif c==109 then
        if peek(s)==36 or peek(s)==42 then sink(event(14,take(s)==36 and 256 or 0))
        elseif peek(s)==44 then take(s);sink(event(13,1536,0,0,0,filename(s)));sink(event(14))end
    elseif c==101 then sink(event(15,number(s)))
    elseif c==99 then sink(event(6,128,256))
    elseif c==108 then if peek(s)==44 then take(s);sink(event(7,0,0,0,0,filename(s)))end
    elseif c==100 then for i=1,31 do sink(event(8,i))end
    elseif c==35 then stop(s,sink)end
end
-- poll 接收 sense/reset，返回该次采样的原作输入位；与 advance 的单次输入所有权互斥。
function D.advance(s,held,sink,poll)
    if s.status=='idle'or s.status=='stopped'then return end
    local mode=poll and 2 or 1;assert(s.input_mode==0 or s.input_mode==mode,'TH04对话输入所有权发生变化');s.input_mode=mode
    if poll and(s.status=='release'or s.status=='press')then
        held=poll('sense')
        if s.status=='release'and held==0 then
            s.status='press';if s.press_budget<0 then s.status='running';if s.stop_after_wait then stop(s,sink)end end
        elseif s.status=='press'then
            local timeout=false
            if held==0 and s.press_budget~=0 and s.press_budget~=9999 then s.press_elapsed=s.press_elapsed+1;timeout=s.press_elapsed>=s.press_budget end
            if held~=0 or timeout then s.status='running';if s.stop_after_wait then stop(s,sink)end end
        end
        if s.status=='release'or s.status=='press'then poll('reset');return end
    end
    if not poll and s.status=='release'then
        if held==0 then s.status='press';if s.press_budget<0 then s.status='running';if s.stop_after_wait then stop(s,sink)end end end;return
    end
    if not poll and s.status=='press'then
        local timeout=false
        if held==0 and s.press_budget~=0 and s.press_budget~=9999 then s.press_elapsed=s.press_elapsed+1;timeout=s.press_elapsed>=s.press_budget end
        if held~=0 or timeout then s.status='running';if s.stop_after_wait then stop(s,sink)end end;return
    end
    if s.status=='delay'then
        if s.ticks>0 then s.ticks=s.ticks-1;if s.ticks>0 then return end end
        if s.fade_step~=0 then
            s.tone=s.fade_speed==0 and s.fade_end or s.tone+s.fade_step
            if(s.fade_step>0 and s.tone<s.fade_end)or(s.fade_step<0 and s.tone>s.fade_end)then s.ticks=s.fade_speed;return end
            s.tone,s.fade_step=s.fade_end,0
        end
        s.status='running'
    end
    while s.status=='running'do
        if #s.after>0 then
            local e=table.remove(s.after,1);sink(e)
            if e.kind==11 then s.tone=e.a elseif e.kind==9 then s.ticks,s.status=e.a,'delay';return end
        else
            if poll and s.box then held=poll('reset')end
            local c=take(s)
            if not separator(c)then
                if c==92 then op(s,take(s),sink);if poll and s.status=='release'then poll('reset')end
                elseif not s.box then
                    if c==48 or c==49 then
                        s.side=c-48;s.x,s.y=s.side~=0 and 48 or 160,s.side~=0 and 192 or 320;s.box=true;sink(event(0,s.x,s.y,s.side))
                    end
                else
                    local glyph=c*256+take(s);sink(event(1,s.x,s.y,glyph,225));s.x=V.wrap(s.x+16)
                    if held==0 then delay(s,sink,2)end
                end
            end
        end
    end
end
return D
