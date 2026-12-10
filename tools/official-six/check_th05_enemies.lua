-- 运行正式TH05 32槽敌机池，对照原MAIN的完整记录和所有服务请求。
local E=dofile('mod/GAME/original/pc98/th05_enemies.lua');local T=dofile('mod/GAME/original/pc98/th05_stage.lua');local ffi=require('ffi')
local requests=dofile(arg[1]);local function hex(s)return(s:gsub('.',function(c)return string.format('%02x',c:byte())end))end
local function words(...)
    local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return hex(ffi.string(p,#a*2))
end
local function bullet(g)return string.char(g.spawn_type,g.pattern)..ffi.string(ffi.new('int16_t[2]',{g.x,g.y}),4)..string.char(g.group,g.special_motion,g.spread,g.spread_delta,g.stack,g.stack_delta,g.angle,g.speed)end
local function record(e)
    local bytes={};local function b(n)bytes[#bytes+1]=string.char(n%256)end;local function w(n)n=n%65536;b(n);b(math.floor(n/256))end
    b(e.flag);b(e.age);for _,k in ipairs({'x','y','px','py','vx','vy','hp','score','script','ip'})do w(e[k])end
    for _,k in ipairs({'speed','pattern','instruction_frame','loop','angle','angle_delta','animation_cels','frames_per_cel','animation_cel','clip','item','damaged','can_be_damaged','autofire','player_collision','left_half','autofire_frame','autofire_interval'})do b(e[k])end
    bytes[#bytes+1]=bullet(e.bullet);b(e.subtype);b(e.unused1);w(e.unused2);b(e.unused3);for _,n in ipairs(e.unused_tail)do b(n)end;return table.concat(bytes)
end
for id,q in ipairs(requests)do
    local t=T.new();local m=E.new();local initial_bullet={};for k in pairs(m.entities[0].bullet)do initial_bullet[k]=0 end
    local c={player_x=3072,player_y=5120,rank=q.rank,playperf=16,scroll_delta=16,gone=65534,stage_id=q.stage,frame=0,dream=q.dream,emitter_slot=0,bullet_template=initial_bullet}
    m.gone,m.killed_count,m.score_delta=q.gone,q.killed,q.score
    if q.synthetic then t.stage={data=string.char(9,255,0)};t.script_offsets[0]=0
        for i=0,31 do
            local e=m.entities[i];local v=q.initial[i+1];for k,n in pairs(v.entity)do e[k]=n end;for k,n in pairs(v.bullet)do e.bullet[k]=n end
        end
    else T.load(t,q.stage)end
    for frame=0,q.frames-1 do
        local events={};c.frame=frame;c.scroll_delta=frame%3==0 and 16 or 0;c.player_x=(frame*29)%6144;c.player_y=(frame*37)%5888;m.player_hit=0
        local function sink(kind,p)
            if kind=='sound'then events[#events+1]='s'..words(p)
            elseif kind=='bullet'then events[#events+1]='b'..p.slot..hex(bullet(p.template))
            elseif kind=='drop'then events[#events+1]='i'..words(p.x,p.y,p.item)
            elseif kind=='sparks'then events[#events+1]='p'..words(p.x,p.y,p.radius,p.count)
            elseif kind=='hud_dream'then events[#events+1]='g'..words(p)
            elseif kind=='enemy_sprite'then local top=math.floor(p.y/16);if top<0 then top=top+400 elseif top>=400 then top=top-400 end;events[#events+1]='r'..words(p.left,top,p.pattern,p.white and 1 or 0)
            else error(kind)end
        end
        local random=q.random
        if not random then local bytes={};for i=0,255 do bytes[i+1]=(i*73+19)%256 end;random=E.vm.math.random(bytes,q.cursor);q.random=random end
        if not q.synthetic then
            T.run(t,c,function(spawn)E.add(m,spawn,t,c,random)end,function()c.midboss_active=frame%251>=221 end)
        elseif frame%11==0 then E.add(m,{script=0,x=15984,y=15984,item=frame%256,subtype=frame%2},t,c,random)end
        local hits=0
        E.update(m,t.stage,c,random,{hittest=function(x,y,rx,ry,e)
            hits=hits+1;local slot=assert(m.current_index);return(frame+slot)%7==0 and(0x100+frame%13)or 0
        end},sink,function()end)
        E.prepare_render(m,sink);E.invalidate(m,function(x,y,w,h)events[#events+1]='v'..words(x,y,w,h)end)
        local pool={};for i=0,31 do pool[#pool+1]=record(m.entities[i])end
        local tail=words(m.gone,m.killed_count,m.homing_x,m.homing_y,m.current_index and(0x93fa+m.current_index*64)or 0,m.shot_x,m.shot_y,256,192,random.cursor,c.emitter_slot,t.timeline_cursor or 0,t.vm_done and 1 or 0,hits,m.player_hit,c.dream)
        local score=ffi.new('uint32_t[1]',m.score_delta)
        io.write(id,' ',frame,' ',hex(table.concat(pool))..tail..hex(ffi.string(score,4))..hex(bullet(c.bullet_template)),' ',table.concat(events,','),'\n')
    end
end
