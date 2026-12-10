-- 固定日文MAIN敌机VM逐帧全64字节、共享模板与有序服务请求。
local V=dofile('mod/GAME/original/pc98/th05_vm.lua');local T=dofile('mod/GAME/original/pc98/th05_stage.lua')
local cases=dofile(arg[1]);local assets=T.new()
local function packed(e)
    local bytes={};local function b(n)bytes[#bytes+1]=string.char(n%256)end
    local function w(n)n=n%65536;b(n);b(math.floor(n/256))end
    b(e.flag);b(e.age);for _,k in ipairs({'x','y','px','py','vx','vy','hp','score','script','ip'})do w(e[k])end
    for _,k in ipairs({'speed','pattern','instruction_frame','loop','angle','angle_delta','animation_cels','frames_per_cel','animation_cel','clip','item','damaged','can_be_damaged','autofire','player_collision','left_half','autofire_frame','autofire_interval'})do b(e[k])end
    local function bullet(g)b(g.spawn_type);b(g.pattern);w(g.x);w(g.y);for _,k in ipairs({'group','special_motion','spread','spread_delta','stack','stack_delta','angle','speed'})do b(g[k])end end
    bullet(e.bullet);b(e.subtype);b(e.unused1);w(e.unused2);b(e.unused3);for _,n in ipairs(e.unused_tail)do b(n)end
    return table.concat(bytes),bullet,bytes,b,w
end
local function hex(s)return(s:gsub('.',function(c)return string.format('%02x',c:byte())end))end
for id,q in ipairs(cases)do
    local stage=q.stage and T.load(assets,q.stage-1)or{data=string.char(unpack(q.code))}
    local e=V.entity(q.x,q.y);for k,n in pairs(q.entity)do e[k]=n end
    for k,n in pairs(q.bullet)do e.bullet[k]=n end
    e.script=q.stage and stage.script_offsets[q.script]or 0
    local bytes={};for i=0,255 do bytes[i+1]=(i*73+19)%256 end;local random=V.math.random(bytes,q.cursor)
    local c={player_x=q.player_x,player_y=q.player_y,rank=q.rank,playperf=q.perf,scroll_delta=q.scroll,gone=q.gone,emitter_slot=0,bullet_template={}}
    for k,n in pairs(e.bullet)do c.bullet_template[k]=n end
    for frame=0,q.frames-1 do
        if e.flag==2 then break end
        local events={}
        local function sink(kind,value)
            if kind=='sound'then events[#events+1]='s'..string.format('%04x',value)
            else local dummy,pack,buf=packed(e);local start=#buf;pack(value.template);events[#events+1]='b'..value.slot..hex(table.concat(buf,'',start+1))end
        end
        local removed=V.run(e,stage,c,random,sink,function()end)
        local state,pack,buf,b,w=packed(e);w(c.gone);w(random.cursor);w(c.emitter_slot);pack(c.bullet_template);b(removed and 1 or 0)
        io.write(id,' ',frame,' ',hex(table.concat(buf)),' ',table.concat(events,','),'\n')
    end
end
