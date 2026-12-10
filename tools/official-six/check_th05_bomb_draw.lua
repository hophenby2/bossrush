local B=dofile('mod/GAME/original/pc98/th05_bomb_draw.lua');local M=dofile('mod/GAME/original/pc98/th05_math.lua');local ffi=require('ffi')
local function w(...)local v={...};local a=ffi.new('uint16_t[?]',#v);for i,n in ipairs(v)do a[i-1]=n%65536 end;return ffi.string(a,#v*2)end
local function d(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
for series=0,31 do
    local b=B.new();for i=0,543 do b.bytes[i]=series<4 and 0 or(i*13+series*7)%256 end
    local bytes={};for i=0,255 do bytes[i+1]=(i*73+series*29+19)%256 end;local random=M.random(bytes,series*79%256)
    local c={character=series%4,palette_tone=100,circles_color=7}
    for frame=0,255 do
        c.bomb_frame,c.frame_mod4,c.frame_mod8,c.palette_changed,c.shot_time,c.player_x,c.player_y=frame,frame%4,frame%8,0,frame%24,frame*29%6144,frame*37%5888;local events={}
        B.render(b,c,random,function(kind,v)
            if kind=='cdg'then events[#events+1]='D'..w(v.left,v.top,v.slot)
            elseif kind=='bomb_backdrop'then events[#events+1]='b'..w(v)
            elseif kind=='plane_sprite'then events[#events+1]='P'..w(v.left,v.top,v.pattern,v.pattern_plane,v.put_plane)
            elseif kind=='sound'then events[#events+1]='e'..w(v)
            elseif kind=='palette_show'then events[#events+1]='p'..w(c.palette_tone)
            elseif kind=='grcg_mode'then events[#events+1]='M'..w(v)
            elseif kind=='grcg_color'then events[#events+1]='C'..w(v)
            elseif kind=='grcg_setcolor'then events[#events+1]='S'..w(v.mode,v.color)
            elseif kind=='circle_grow'then events[#events+1]='g'..w(v.x,v.y)
            elseif kind=='circle'or kind=='circlefill'then events[#events+1]=(kind=='circle'and'R'or'F')..w(v.x,v.y,v.radius)
            elseif kind=='boxfill'then events[#events+1]='B'..w(v.left,v.top,v.right,v.bottom)
            elseif kind=='vline'then events[#events+1]='V'..w(v.x,v.top,v.bottom)
            else events[#events+1]=assert(({grcg_off='O',player_sparks_circle='s'})[kind])end
        end)
        local body=ffi.string(b.bytes,544)..w(c.palette_tone)..string.char(c.palette_changed,c.circles_color,c.shot_time)..w(random.cursor)..table.concat(events);io.write(d(#body),body)
    end
end
