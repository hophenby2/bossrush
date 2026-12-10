local C=dofile('mod/GAME/original/pc98/th02_clock.lua');local bit=require('bit');local frames=tonumber(arg[1])or 20000
local m=C.new(0,20);local p={playperf=-6};local lengths={20,21,21,143,14,46};local active=false
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
io.stdout:setvbuf('line')
for profile=0,1 do for stage=0,5 do
    C.load(m,stage,lengths[stage+1]);p.playperf=-6;active=false
    for frame=0,frames-1 do
        local hash,count=2166136261,0
        local function event(id)for _,n in ipairs({id,m.line,m.rows,m.speed_this_frame,m.stage_frame})do hash=word(hash,n)end;count=count+1 end
        event(1);event(2);if profile==1 and frame%97==0 then m.speed,m.interval=2^(math.floor(frame/97)%4),2^(math.floor(frame/97)%3)end
        event(3);C.begin(m);event(4);if active then event(5);active=frame%31~=0 end
        for id=6,12 do event(id)end;if C.take_spawn(m)then event(13)end;event(14);event(15)
        if m.rows==m.midboss_row then active=true end;C.scroll(m)
        for id=16,20 do event(id)end;if active then event(21)end;for id=22,26 do event(id)end
        C.finish(m,nil,nil,nil,function()event(27)end);event(28);C.raise_performance(m,p,profile==1 and 8 or 3);event(29)
        print(profile,stage,m.stage_frame,hash,count,m.page_back,m.page_front,m.line,m.speed,m.interval,m.cycle,m.speed_this_frame,m.done and 1 or 0,m.rows,m.row_pending,m.map_row,m.tile_line,m.line_vo,m.resident_frame,p.playperf,active and 1 or 0)
    end
end end
