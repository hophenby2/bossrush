local G=dofile('mod/GAME/original/pc98/th05_boss_background.lua');local M=dofile('mod/GAME/original/pc98/th05_math.lua');local ffi=require('ffi')
local function w(...)local v={...};local a=ffi.new('uint16_t[?]',#v);for i,n in ipairs(v)do a[i-1]=n%65536 end;return ffi.string(a,#v*2)end
local function d(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
local names={'sara','louise','alice','mai_yuki','yumeko','shinki','exalice'}
for series=0,13 do
    local name=names[series%7+1];local g=G.new();local c={draw_x=0,draw_y=0,tri_x1=0,tri_y1=0,tri_x2=0,tri_y2=0,tiles_bb_seg=0x4321,tiles_bb_color=7,bb_boss_seg=0x1234}
    local bytes={};for i=0,255 do bytes[i+1]=(i*73+series*29+19)%256 end;local random=M.random(bytes,series*79%256)
    for frame=0,4095 do
        local phase,pf
        if name=='shinki'then
            if frame<64 then phase,pf=0,frame elseif frame<128 then phase,pf=1,frame-64 elseif frame<640 then phase,pf=2,frame-128 elseif frame<1152 then phase,pf=3,frame-640 elseif frame<2432 then phase,pf=4+math.floor((frame-1152)/320),frame-1152 elseif frame<3712 then phase,pf=8+math.floor((frame-2432)/320),frame-2432 else phase,pf=12,frame-3712 end
        elseif name=='exalice'then phase,pf=frame<64 and 0 or frame<128 and 1 or 2+math.floor((frame-128)/256),frame<64 and frame or frame<128 and frame-64 or frame-128
        else phase=({0,1,2,253,254,255})[math.floor(frame/128)%6+1];pf=frame%128;if series>=7 then pf=({-32768,-4,-1,0,1,2,3,31,32,63,64,1023,32767})[frame%13+1]end end
        c.frame_mod2,c.frame_mod4=frame%2,frame%4;local events={}
        G.render(g,name,{phase=phase,phase_frame=pf},c,random,function(kind,v)
            if kind=='grcg_mode'then events[#events+1]='M'..w(v)
            elseif kind=='grcg_color'then events[#events+1]='C'..w(v)
            elseif kind=='grcg_off'then events[#events+1]='O'
            elseif kind=='grcg_setcolor'then events[#events+1]='S'..w(v.mode,v.color)
            elseif kind=='line'then events[#events+1]='L'..w(v.x1,v.y1,v.x2,v.y2)
            elseif kind=='circle'then events[#events+1]='R'..w(v.x,v.y,v.radius)
            elseif kind=='mono16'then events[#events+1]='P'..w(v.left,v.top,v.pattern)
            elseif kind=='cdg'then events[#events+1]='D'..w(v.left,v.top,v.slot)
            elseif kind=='backdrop'then events[#events+1]='B'..w(v.left,v.top,v.color)
            elseif kind=='backdrop_fill'then events[#events+1]='F'..w(({louise=0,alice=1,mai_yuki=2,yumeko=3})[v])
            elseif kind=='bb_put'or kind=='bb_invalidate'then events[#events+1]=(kind=='bb_put'and'b'or'i')..w(v)
            else events[#events+1]=assert(({tiles_render_all='a',tiles_render='t',tiles_redraw_invalidated='r',fill_zero='z',shinki_fill_d='f'})[kind])end
        end)
        local body={string.char(g.zoomed)..w(g.alive)..string.char(g.b_initialized)..w(g.spin_frame)..string.char(g.c_initialized,g.d_initialized,g.hexagrams)}
        for s=0,3 do local l=g.lines[s];for i=0,19 do body[#body+1]=w(l.x[i],l.y[i])end;body[#body+1]=w(l.vy);for i=0,19 do body[#body+1]=w(l.radius[i])end;for i=0,19 do body[#body+1]=string.char(l.angle[i])end end
        for i=0,63 do local p=g.particles[i];body[#body+1]=w(p.x,p.y,p.ox,p.oy,p.vx,p.vy,p.age)..string.char(p.angle,p.pattern)end
        body[#body+1]=w(c.draw_x,c.draw_y,c.tri_x1,c.tri_y1,c.tri_x2,c.tri_y2)..string.char(c.tiles_bb_color)..w(c.tiles_bb_seg,random.cursor)..table.concat(events);local data=table.concat(body);io.write(d(#data),data)
    end
end
