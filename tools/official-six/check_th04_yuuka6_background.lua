local B=dofile('mod/GAME/original/pc98/th04_yuuka6_background.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local Q=dofile('tools/official-six/check_th04_yuuka6_wire.lua')
local function board(hex)
    local p=Q.reader(hex);local s=B.checkerboard();s.segment,s.bottom,s.top,s.dark_x,s.passes=p:word(),p:word(),p:word(),p:byte(),p:byte();return s
end
local function board_bytes(s)
    local w=W.writer();w:word(s.segment);w:word(s.bottom);w:word(s.top);w:byte(s.dark_x);w:byte(s.passes);return W.hex(w)
end
if arg[2]=='pixels'then
    local ffi=require('ffi')
    for line in io.lines(assert(arg[1]))do
        local t={};for n in line:gmatch('%S+')do t[#t+1]=n end;local op=t[1];local seed=tonumber(t[op=='K'and 3 or 5]);local pixels=ffi.new('uint8_t[256000]')
        for i=0,255999 do pixels[i]=(i*73+seed)%16 end
        if op=='K'then
            local s=board(t[4]);for frame=1,tonumber(t[2])do
                B.prepare_checkerboard(s)
                for _,store in ipairs(s.stores)do for byte=0,3 do local at=store.offset+byte;if at>=0 and at<32000 then for bit=0,7 do pixels[at*8+bit]=store.color end end end end
                local p=Q.reader(board_bytes(s));local bytes={};for i=1,8 do bytes[i]=string.char(p:byte())end;io.write(table.concat(bytes),ffi.string(pixels,256000))
            end
        elseif op=='M'then
            local mask,p={},Q.reader(t[6]);for i=1,32 do mask[i]=p:byte()end
            B.raster_mono(mask,V.wrap(tonumber(t[2])),V.wrap(tonumber(t[3])),tonumber(t[4])%256,function(x,y,color)pixels[y*640+x]=color end);io.write(ffi.string(pixels,256000))
        else error(op)end
    end
    return
end
local function sequence(step)
    if step<3 then return 0,step elseif step<35 then return 1,step-3 elseif step<291 then return 2,step-35 end
    return({3,5,7,9,11,13,15,254})[math.min(7,math.floor((step-291)/160))+1],(step-291)%160
end
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=n end;for i=2,17 do t[i]=assert(tonumber(t[i]))end
    local s=B.new();s.state,s.fade,s.palette_latch,s.pattern,s.flyout_speed,s.clip=t[5]%256,t[6]%256,t[7]%256,t[8]%65536,t[9]%65536,t[10]
    s.palette_zero,s.palette_changed,s.boss_bb,s.current_bb={t[12]%256,t[13]%256,t[14]%256},t[15]%256,t[16]%65536,t[17]%65536
    local p=Q.reader(t[18]);for i=0,56 do local q=s.shapes[i];q.x,q.y,q.angle,q.speed=p:signed(),p:signed(),p:byte(),p:byte()end;s.board=board(t[19])
    local bytes={};for i=0,255 do bytes[i+1]=((255-i)*73+19)%256 end;local random=V.random(bytes);for i=1,t[11]do random:next16()end
    for step=0,t[2]-1 do
        if t[1]=='C'then B.clip_shape(s.shapes[0],s.clip,s.flyout_speed)
        elseif t[1]=='U'then B.update_particles(s,t[3],random)
        else local phase,clock=t[3],V.wrap(t[4]+step);if t[1]=='S'then phase,clock=sequence(step)end;B.prepare_render(s,phase,clock,random)end
        local raw=W.writer();for i=0,56 do local q=s.shapes[i];raw:point(q);raw:byte(q.angle);raw:byte(q.speed)end
        local out={W.hex(raw),board_bytes(s.board),s.state,s.fade,s.palette_latch,s.pattern,s.flyout_speed,s.clip,random.cursor,s.palette_zero[1],s.palette_zero[2],s.palette_zero[3],s.palette_changed,s.current_bb,s.boss_bb,#s.draws}
        for _,d in ipairs(s.draws)do for _,n in ipairs({d.kind,d.x,d.y,d.value})do out[#out+1]=n end end
        for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end;print(table.concat(out,' '));if t[1]=='C'then break end
    end
end
