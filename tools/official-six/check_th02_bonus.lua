local B=dofile('mod/GAME/original/pc98/th02_bonus.lua');local bit=require('bit')
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
io.stdout:setvbuf('line')
for extra=0,1 do for f=0,4095 do
    local w={player={playperf=f%23-6,stage_misses=f*3%256},context={rank=f%5,palette={},keys=0},score={delta=f*9171},bomb={stage_used=f*7%256},options={start_bombs=f%5,start_lives=math.floor(f/5)%5},items={point_collected=f*113%32768},common={sigma_frame=f*65537}}
    local hash,count=2166136261,0
    local function event(...)local q={...};for i=1,5 do local n=(q[i]or 0)%4294967296;hash=word(word(hash,n),math.floor(n/65536))end;count=count+1 end
    local function str(kind,q)event(kind,q.x,q.y,q.attribute);hash=word(hash,#q.text);for i=1,#q.text do hash=update(hash,q.text:byte(i))end end
    local function sink(k,q)
        if k=='overlay_wipe'then event(1)elseif k=='palette'then event(2,q.tone)elseif k=='gaiji_text'then str(3,q)elseif k=='text'then str(4,q)
        elseif k=='overlay_uint'then event(5,q.x,q.y,q.digits,q.value)elseif k=='sound_reset'then event(6)elseif k=='sound_update'then event(8)else error(k)end
    end
    B.run(w,extra==1,sink,{score_bonus=function()event(7)end,key_delay=function()event(9)end});print(extra,f,w.score.delta,hash,count,w.context.keys)
end end
