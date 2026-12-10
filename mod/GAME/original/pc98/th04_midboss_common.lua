-- TH04 port64/midboss.hpp及各道中Boss共享布局，N0zoM1z0 MIT。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local C=dofile('mod/GAME/original/pc98/th04_boss_common.lua')
local M={emit=C.emit,move=C.move}
function M.trunc(n)local q=n<0 and math.ceil(n)or math.floor(n);return q==0 and 0 or q end
function M.actor()
    return{x=0,y=0,px=0,py=0,vx=0,vy=0,start_frame=3100,hp=800,sprite=0,phase=0,phase_frame=0,damaged=0,unused_angle=0,active=false,hp_bar=0,vram_y=0,pattern_angle=0,defeat_angle=0}
end
function M.new(previous)return{actor=previous and C.copy(previous)or M.actor(),score_delta=0,draws={}}end
function M.activate(m,frame)local a=m.actor;if frame==a.start_frame then a.active,a.phase,a.phase_frame=true,0,0 end end
function M.reset(m)m.actor.active,m.actor.hp=false,0 end
function M.tick(a)a.phase_frame=V.wrap(a.phase_frame+1)end
function M.hit(a,c,sink,rx,ry,sound)
    M.emit(sink,4,a.x,a.y,rx,ry);local d=c.hit and c.hit(a.x,a.y,rx,ry)%65536 or 0
    if d~=0 and sound then M.emit(sink,1,0,0,sound)end;return V.wrap(d)
end
function M.hp(a,c,sink,maximum)
    local target=a.hp<=0 and 0 or(a.hp>=maximum and 128 or M.trunc(a.hp*128/maximum)+1)
    if c.hp_previous then a.hp_bar=c.hp_previous.value end
    if a.hp_bar<target then a.hp_bar=V.wrap(a.hp_bar+1)end;if a.hp_bar>target then a.hp_bar=target end
    if c.hp_previous then c.hp_previous.value=a.hp_bar end;M.emit(sink,5,0,0,a.hp_bar)
end
function M.reward(m,count,random,sink)
    count=count%65536;m.score_delta=(m.score_delta+(count*1280)%65536)%4294967296
    local a=m.actor;local x,y=V.wrap(a.x-1024),V.wrap(a.y-1024)
    for i=1,count do local px,py=V.wrap(x+random:next16()%2048),V.wrap(y+random:next16()%2048);M.emit(sink,6,math.max(0,math.min(px,6144)),py,1280)end
end
function M.vram(y,c)
    local top=math.floor(y/16)+(c.scroll_active and c.scroll_line or 0)
    if top<0 then top=top+400 elseif top>=400 then top=top-400 end;return top
end
function M.draw(m,c,x,y,offset,pattern,white)
    m.draws[#m.draws+1]={left=math.floor(x/16)+offset,top=math.floor(y/16),vram_top=M.vram(y,c),pattern=pattern,white=white or false}
end
function M.defeat_render(m,c)
    local a=m.actor;local radius=V.wrap(a.phase_frame*16);if radius>=768 then radius=768;a.defeat_angle=(a.defeat_angle+1)%256 end
    for i=1,16 do local dx,dy=V.polar(a.defeat_angle,radius);local x,y=V.wrap(a.x+dx),V.wrap(a.y+dy)
        if y>-256 and y<6144 and x>-256 and x<6400 then M.draw(m,c,x,y,16,a.sprite)end;a.defeat_angle=(a.defeat_angle+16)%256
    end
end
return M
