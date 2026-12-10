local S=dofile('mod/GAME/original/pc98/th05_stage2.lua');local C=dofile('mod/GAME/original/pc98/th05_cheetos.lua');local M=dofile('mod/GAME/original/pc98/th05_math.lua');local ffi=require('ffi')
local function w(...)local v={...};local a=ffi.new('uint16_t[?]',#v);for i,n in ipairs(v)do a[i-1]=n%65536 end;return ffi.string(a,#v*2)end
local function d(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
for series=0,7 do
    local bytes={};for i=0,255 do bytes[i+1]=(i*73+series*29+19)%256 end;local random=M.random(bytes,series*79%256);local state={seed=0x12345678+series*907}
    local c={custom=C.new().entities,tile_ring={},palette0={r=47,g=47,b=235},stage2_particles_spawned=0,stage2_palette_level=0,stage2_tone_offset=0,stage2_palette_falling=0,scroll_active=1,palette_tone=100}
    for i=0,63 do c.custom[i].val1=i*43%65536 end
    for row=0,24 do c.tile_ring[row]={};for col=0,31 do c.tile_ring[row][col]=(row*32+col)*17%65536 end end
    for frame=0,8191 do
        c.frame,c.frame_mod2,c.frame_mod4,c.scroll_line,c.palette_changed=frame,frame%2,frame%4,frame*7%400,0
        local phase=(series%2==1 and frame%2048>=1024 and frame%2048<1152)and(2+math.floor(frame/2048))or(series>=4 and frame%1024>=900 and frame%1024<964)and 1 or 0
        local events={};S.render({phase=phase,phase_frame=frame%64},c,random,function()return M.irand(state)end,function(kind,v)
            if kind=='grcg_setcolor'then events[#events+1]='S'..w(v.mode,v.color)
            elseif kind=='graph_scroll'then events[#events+1]='g'..w(v)
            elseif kind=='mono16'then events[#events+1]='P'..w(v.left,v.top,v.pattern)
            else events[#events+1]=assert(({grcg_off='O',tiles_invalidate_all='i'})[kind])end
        end)
        local body={w(c.stage2_particles_spawned)..string.char(c.stage2_palette_level,c.stage2_tone_offset,c.stage2_palette_falling,c.scroll_active,c.palette_changed)..w(c.palette_tone)..string.char(c.palette0.r,c.palette0.g,c.palette0.b)..d(state.seed)..w(random.cursor)}
        for row=0,24 do for col=0,31 do body[#body+1]=w(c.tile_ring[row][col])end end
        for i=0,63 do local p=c.custom[i];body[#body+1]=string.char(p.flag,p.angle)..w(p.x,p.y,p.px,p.py,p.vx,p.vy,p.val1,p.val2,p.sprite,p.val3,p.damage)..string.char(p.speed,p.padding)end
        body[#body+1]=table.concat(events);local data=table.concat(body);io.write(d(#data),data)
    end
end
