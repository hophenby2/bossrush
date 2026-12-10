local B=dofile('mod/GAME/original/pc98/th05_boss.lua');local M=dofile('mod/GAME/original/pc98/th05_math.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
for _,x in ipairs({1000,2304,3840,5000})do for direction=0,2 do
    local m=B.new();m.x,m.y,m.angle=x,direction*1300,173
    local c={boss_sprite_left=186,boss_sprite_right=184,boss_sprite_stay=180,boss_clamp={left=512,right=5632,top=384,bottom=2048},next_y_direction=direction}
    local bytes={};for i=0,255 do bytes[i+1]=(i*73+19)%256 end;local random=M.random(bytes,254)
    for frame=0,1023 do
        local result
        if frame%128<64 then result=B.fly_random(m,c,frame%32-3,random)else result=B.fly_towards(m,c,frame*71%6400-128,frame*89%6144-128)end
        io.write(w(m.x,m.y,m.px,m.py,m.vx,m.vy,m.hp)..string.char(m.sprite,m.phase)..w(m.phase_frame)..string.char(m.damage,m.mode,m.angle,m.phase_state)..w(m.end_hp,random.cursor)..string.char(c.next_y_direction,result and 1 or 0))
    end
end end
