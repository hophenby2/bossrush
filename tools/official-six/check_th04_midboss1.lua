local extra=arg[2]=='x'
local S=dofile('mod/GAME/original/pc98/th04_midboss'..(extra and'x'or'1')..'.lua')
local M=dofile('mod/GAME/original/pc98/th04_midboss_common.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local m=S.new();local a=m.actor;local at=16;local function byte()local n=t[at]%256;at=at+1;return n end;local function word()return V.wrap(byte()+byte()*256)end
    for _,k in ipairs({'x','y','px','py','vx','vy'})do a[k]=word()end;a.start_frame,a.hp,a.sprite,a.phase,a.phase_frame,a.damaged,a.unused_angle=word()%65536,word(),byte(),byte(),word(),byte(),byte()
    a.active,a.hp_bar,a.vram_y,a.pattern_angle,a.defeat_angle=t[8]~=0,V.wrap(t[10]),V.wrap(t[11]),t[12]%256,t[13]%256
    local b=B.new();local vals={1,52,2048,1024,17,-19,46,129,42,3,6,123,128,19};local keys={'spawn_type','pattern','x','y','vx','vy','group','angle','speed','count','delta','unused_1','special_motion','unused_2'}
    for i,k in ipairs(keys)do b.scratch[k]=vals[i]end;if t[14]~=0 then for i=0,439 do b.entities[i].flag=1 end end
    local bytes={};for i=0,255 do bytes[i+1]=((255-i)*73+19)%256 end;local random=V.random(bytes)
    local c={frame=t[4]%65536,scroll_fraction=t[5]%256,scroll_line=V.wrap(t[6]),scroll_speed=t[7]%256,scroll_active=t[9]~=0,bullets={rank=t[2]%256,performance=t[3]%256,player_x=3072,player_y=5120,turbo=extra and t[2]%256==4},hit=function()return t[15]%65536 end}
    if extra then for i=1,t[13]do random:next16()end end
    for tick=1,(t[1]=='S'and t[at]or 1)do
    if t[1]=='S'and not a.active then break end
    if t[1]=='S'then c.frame=(5400+tick-1)%65536 end
    local events={};local function sink(...)events[#events+1]={...}end
    if t[1]=='U'or t[1]=='S'then S.update(m,c,b,random,sink)elseif t[1]=='A'then S.activate(m,c.frame)elseif t[1]=='R'then S.reset(m)elseif t[1]=='D'then S.prepare_render(m,c)else error(t[1])end
    if t[1]=='S'then S.prepare_render(m,c)end
    local w=W.writer();w:motion(a);w:word(a.start_frame);w:word(a.hp);w:byte(a.sprite);w:byte(a.phase);w:word(a.phase_frame);w:byte(a.damaged);w:byte(a.unused_angle)
    local out={W.hex(w),a.active and 1 or 0,a.hp_bar,a.vram_y,a.pattern_angle,a.defeat_angle,m.score_delta,random.cursor,b.zap_frame}
    for _,k in ipairs(keys)do out[#out+1]=b.scratch[k]end;if extra then out[#out+1]=b.special_parameter end;out[#out+1]=W.bullets(b);out[#out+1]=#events;for _,e in ipairs(events)do for _,n in ipairs(e)do out[#out+1]=n end end
    out[#out+1]=#m.draws;for _,d in ipairs(m.draws)do for _,n in ipairs({d.left,d.vram_top,d.pattern,d.white and 1 or 0})do out[#out+1]=n end end
    for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end;print(table.concat(out,' '))
    end
end
