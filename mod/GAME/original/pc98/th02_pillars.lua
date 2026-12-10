-- TH02 pillar.cpp：12槽能量柱、蓄力失效时钟、三段变化与原玩家碰撞。
local M=dofile('mod/GAME/original/pc98/th02_math.lua');local G={}
function G.new()
    local m={entities={},cur={x=0,y=0},enabled=false};for i=0,11 do m.entities[i]={flag=0,phase=0,x=0,y=0,frames=0,duration=0,cel=0,patnum=0}end;return m
end
function G.reset(m,s)for i=0,11 do m.entities[i].flag=0 end;s.pillar_frames_new=16 end
function G.enable(m)m.enabled=true end
function G.add(m,s,left,top,duration,patnum,sink)
    left,top=M.word(left),M.word(top);if left<32 or left>=416 then return end
    for i=0,11 do local e=m.entities[i]
        if e.flag==0 then e.flag,e.phase,e.x,e.y,e.frames,e.duration,e.cel,e.patnum=1,1,left,top,s.pillar_frames_new,M.word(duration),0,patnum%256;sink('sound',6);return end
    end
end
function G.invalidate(m,c,sink)
    for i=0,11 do local e=m.entities[i]
        if e.flag~=0 then
            if e.cel<=4 then sink('invalidate',{x=M.word(e.x-8),y=M.word(e.y-8),width=32,height=32});if c.stage_frame%4==0 then e.cel=(e.cel+1)%256 end
            else sink('invalidate',{x=e.x,y=e.y,width=16,height=M.word(400-e.y)})end
            if e.flag==2 then e.flag=0 end
        end
    end
end
local function rolled(y,c)y=M.word(y+c.scroll_line);return y>=400 and M.word(y-400)or y end
function G.put(m,e,p,c,sink)
    local top,y=m.cur.y,rolled(m.cur.y,c);local x=m.cur.x
    if e.phase<5 then sink('draw16',{x=x,y=y,patnum=e.phase+91})end
    y=M.word(y+8);if y>=400 then y=M.word(y-400)end;top=M.word(top+8);local pattern=e.patnum+e.phase
    local budget=0
    while top<384 do
        sink('draw16',{x=x,y=y,patnum=pattern});y=M.word(y+16);if y>=400 then y=M.word(y-400)end;top=M.word(top+16)
        budget=budget+1;assert(budget<=8192,'TH02能量柱原纵向循环未退出')
    end
    if e.phase==4 and M.word(x-24)<p.x and M.word(x+8)>p.x and p.y>=m.cur.y and p.hit==0 then p.hit=1 end
end
function G.update(m,p,c,sink)
    for i=0,11 do local e=m.entities[i]
        if e.flag==1 then
            m.cur.x,m.cur.y=e.x,e.y
            if e.cel<4 then sink('draw32',{x=M.word(e.x-8),y=rolled(M.word(e.y-8),c),patnum=e.cel+30});e.frames=M.word(e.frames-1)
            else
                local render=true
                if e.phase==1 then e.frames=M.word(e.frames-1);if e.frames<=0 then e.phase=(e.phase+1)%256 end
                elseif e.phase<4 then if c.stage_frame%8==0 then e.phase=(e.phase+1)%256 end;if e.phase==4 then sink('sound',7)end
                elseif e.phase==4 then e.duration=M.word(e.duration-1);if e.duration==0 then e.phase=(e.phase+1)%256 end
                else if c.stage_frame%4==0 then e.phase=(e.phase+1)%256 end;if e.phase==9 then e.flag=2;render=false end end
                if render then G.put(m,e,p,c,sink)end
            end
        end
    end
end
return G
