local R=dofile('mod/GAME/original/pc98/th05_draw.lua');local B=dofile('mod/GAME/original/pc98/th05_bullets.lua');local P=dofile('mod/GAME/original/pc98/th05_player.lua');local Shots=dofile('mod/GAME/original/pc98/th05_shots.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
for series=0,7 do
    local bullets,shots,p=B.new(),Shots.new(),P.new()
    for i=0,399 do local e=bullets.entities[i];e.flag,e.age,e.x,e.y,e.phase,e.pattern=(i+series)%3,(i*7+series*13)%256,(i*37+series*131)%6400-128,(i*53+series*197)%6144-128,i<180 and 4+(i+series)%16 or (i+series)%24,({0,47,48,52,67,68,83,84,115,116,147,148,151,152})[(i+series)%14+1]end
    for i=0,67 do local e=shots.entities[i];e.flag,e.age,e.x,e.y,e.pattern=1,(i*7+series*17)%256,i*41,i*43,(i*43+series*29)%256 end
    for i=0,23 do local e=shots.hitshots[i];e.age,e.pattern,e.x,e.y=i,(i*19+series*23)%256,i*149%6144,i*173%5888 end
    for frame=0,511 do
        local events={};local function out(kind,v)
            if kind=='mode_rmw'then events[#events+1]='M'elseif kind=='grcg_color'then events[#events+1]='C'..string.char(v)elseif kind=='outport'then events[#events+1]='X'..w(v.port,v.value)elseif kind=='vram_mask'then events[#events+1]='v'..w(v.offset,v.size,v.value)else events[#events+1]=({tiny16='t',tiny32='T',roll_sprite='r',roll_white='w'})[kind]..w(v.left,v.top,v.pattern)end
        end
        local c={shot_level=frame%10,frame_mod4=frame%4,scroll_active=frame%2,scroll_line=frame*3%400,draw_x=700,draw_y=-900,pellet_bottom_color=frame%16}
        p.x,p.y,p.vx,p.option_x,p.option_y,p.invincibility,p.miss_time,p.explosion_angle,p.explosion_radius=(frame*37+series*179)%6144,(frame*53+series*241)%5888,frame%129-64,(frame*37+series*179)%6144-24,(frame*53+series*241)%5888-12,frame%67,frame%41,frame*11%256,(frame*131+series*997)%65536
        bullets.zap_frame,bullets.clear_time=frame%13==0 and 1 or 0,frame%17==0 and 1 or 0;bullets.pellet_clouds={};bullets.pellet_cloud_count=frame%181;for i=0,frame%181-1 do bullets.pellet_clouds[i+1]=i end
        bullets.pellets={};for i=0,frame%181-1 do bullets.pellets[i+1]={left=(i*43+frame*7)%392+16,top=(frame*71+i*17)%400}end
        shots.alive={};for i=0,frame%65-1 do shots.alive[i+1]={x=i%7==0 and -15984 or i*83%6144,y=i*107%5888,index=i}end
        R.shots(shots,c,out);R.player(p,c,out);R.bullets(bullets,c,out)
        local data=w(c.draw_x,c.draw_y,bullets.pellet_cloud_count);for _,e in ipairs(bullets.pellets)do data=data..w(e.left,e.top)end;data=data..table.concat(events);io.write(u32(#data),data)
    end
end
