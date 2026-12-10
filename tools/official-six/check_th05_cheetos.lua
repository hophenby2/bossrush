local C=dofile('mod/GAME/original/pc98/th05_cheetos.lua');local M=dofile('mod/GAME/original/pc98/th05_math.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
if arg[1]=='--random'then
    for _,seed in ipairs({0,1,4294967295,2147483647,2147483648,0x12345678,0x4e35015a,0xdeadbeef})do
        local state={seed=seed};local bytes={};for i=1,256 do bytes[i]=0 end;local r=M.random(bytes)
        for i=0,4095 do io.write(w(M.irand(state)),u32(state.seed))end
        for i=0,15 do M.refill(r,state);io.write(u32(state.seed),string.char(unpack(r.bytes)),w(r.cursor));for j=0,257 do io.write(w(r:next16(),r.cursor))end end
    end;return
end
for series=0,7 do
    local m=C.new()
    for i=0,63 do local e=m.entities[i];e.flag,e.angle,e.x,e.y,e.px,e.py,e.vx,e.vy,e.val1,e.val2,e.sprite,e.val3,e.damage,e.speed,e.padding=i%3,i*13%256,i*643%6400-128,i*427%6144-128,i*23,i*29,i-32,32-i,i*123,i*97,i*43,i*67,i*71,i*17%128,i*31%256 end
    for i=0,7 do local t=m.trails[i];t.flag,t.color=i%3,i*3%16;for j=0,15 do local n=t.nodes[j];n.x,n.y,n.sprite=(i*733+j*31)%6400-128,(i*503+j*37)%6144-128,j%16 end end
    for frame=0,511 do
        local events={};local function out(kind,v)if kind=='grcg_color'then events[#events+1]='c'..string.char(v)else events[#events+1]='r'..w(v.left,v.top,v.sprite)end end
        local c={player_x=frame*29%6144,player_y=frame*37%5888,frame_mod2=frame%2};m.player_hit=0
        local template=m.entities[0];template.angle,template.x,template.y,template.sprite,template.speed=(frame*7+series*13)%256,frame*41%6144,frame*43%5888,frame*31%65536,frame%123+5
        if frame%3==0 then C.add(m)end;C.update(m,c);C.render(m,out)
        local body={}
        for i=0,63 do local e=m.entities[i];body[#body+1]=string.char(e.flag,e.angle)..w(e.x,e.y,e.px,e.py,e.vx,e.vy,e.val1,e.val2,e.sprite,e.val3,e.damage)..string.char(e.speed,e.padding)end
        for i=0,7 do local t=m.trails[i];body[#body+1]=string.char(t.flag,t.color);for j=0,15 do local n=t.nodes[j];body[#body+1]=w(n.x,n.y)end;for j=0,15 do body[#body+1]=string.char(t.nodes[j].sprite)end end
        body[#body+1]=string.char(m.player_hit)..table.concat(events);local data=table.concat(body);io.write(u32(#data),data)
    end
end
