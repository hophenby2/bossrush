local Q=dofile('mod/GAME/original/pc98/th05_b4balls.lua');local C=dofile('mod/GAME/original/pc98/th05_cheetos.lua');local M=dofile('mod/GAME/original/pc98/th05_math.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
local function template(t)return string.char(t.spawn_type,t.pattern)..w(t.x,t.y)..string.char(t.group,t.special_motion,t.spread,t.spread_delta,t.stack,t.stack_delta,t.angle,t.speed)end
for series=0,7 do
    local c={custom=C.new().entities,score_delta=4294901760,shot_box_x=0,shot_box_y=0,shot_box_rx=0,shot_box_ry=0,scroll_active=1,bullet_template={spawn_type=18,pattern=116,x=0,y=0,group=7,special_motion=2,spread=5,spread_delta=8,stack=3,stack_delta=6,angle=0,speed=38}}
    for i=0,63 do local e=c.custom[i];e.flag,e.angle,e.x,e.y,e.px,e.py,e.vx,e.vy,e.val1,e.val2,e.sprite,e.val3,e.damage,e.speed,e.padding=i%3,i*13%256,i*643%6400-128,i*427%6144-128,i*23,i*29,i-32,32-i,i*123,i*97,i*43,i*67,i*71,i*17%128,i*31%256 end
    for frame=0,1023 do
        local events={};local function out(kind,v)if kind=='sound'then events[#events+1]='e'..w(v)elseif kind=='bullet'then events[#events+1]='b'..template(v.template)else events[#events+1]='r'..w(v.left,v.top,v.pattern)end end
        c.player_x,c.player_y,c.player_hit,c.playperf,c.scroll_line=frame*29%6144,frame*37%5888,0,frame%256,frame*3%400
        local damage=({0,1,7,256,65535,32768,32767,512})[(math.floor(frame/23)+series)%8+1];local host={shots_hittest=function(ctx)events[#events+1]='q'..w(ctx.shot_box_x,ctx.shot_box_y,ctx.shot_box_rx,ctx.shot_box_ry,damage);return damage end}
        local t=c.custom[0];t.angle,t.x,t.y,t.sprite,t.val3,t.val2,t.speed=(frame*7+series*13)%256,frame*41%6144,frame*43%5888,({212,208,220,224})[math.floor(frame/17)%4+1],frame%100,frame%3,frame%256
        if frame%128==127 then Q.reset(c)end;if frame%3==0 then Q.add(c)end;Q.update(c,host,out);Q.render(c,out)
        local body={};for i=0,63 do local e=c.custom[i];body[#body+1]=string.char(e.flag,e.angle)..w(e.x,e.y,e.px,e.py,e.vx,e.vy,e.val1,e.val2,e.sprite,e.val3,e.damage)..string.char(e.speed,e.padding)end
        body[#body+1]=string.char(c.player_hit)..w(c.shot_box_x,c.shot_box_y,c.shot_box_rx,c.shot_box_ry)..u32(c.score_delta)..template(c.bullet_template)..table.concat(events);local data=table.concat(body);io.write(u32(#data),data)
    end
end
