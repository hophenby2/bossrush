-- TH04 port64/enemy_system.cpp：32槽敌机、同帧脚本/受弹/自动射击及一次性绘制准备。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local Bullets=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local M={pool_size=32}
local function copy(row)local out={};for k,v in pairs(row)do out[k]=v end;return out end
local function move(e)e.px,e.py=e.x,e.y;e.x,e.y=V.wrap(e.x+e.vx),V.wrap(e.y+e.vy)end
local function difference(a,b,bias)return(a-b+(bias or 0))%65536 end
local function emit(sink,kind,x,y,value,count,template)
    if sink then sink(kind,x or 0,y or 0,(value or 0)%65536,(count or 0)%65536,template)end
end
local function empty()
    local e={}
    for _,key in ipairs({'flag','age','x','y','px','py','vx','vy','pattern','unused_1','hp','unused_2','score','ip','instruction_frame','loop','speed','angle','angle_delta',
        'unused_3','item','damaged','animation_cels','frames_per_cel','cel','autofire_frame','autofire_interval'})do e[key]=0 end
    e.script=65535
    for _,key in ipairs({'clip_x','clip_y','can_be_damaged','autofire','player_collision','left_half'})do e[key]=false end
    e.bullet=Bullets.template();return e
end
function M.new()
    local m={entities={},render={},gone=0,killed_count=0,score_delta=0,player_hit=false}
    for index=0,31 do m.entities[index]=empty();m.render[index]={visible=false}end
    return m
end
function M.add(m,spawn,c,random)
    for index=0,31 do local e=m.entities[index]
        if e.flag==0 then
            e.flag,e.instruction_frame,e.loop,e.age,e.ip,e.script=3,0,0,0,0,spawn.script
            local x,y=spawn.x,spawn.y
            if x==15984 then x=random:next16()%6144 end;if y==15984 then y=random:next16()%5888 end
            e.x,e.y,e.item,e.damaged,e.autofire=x,y,spawn.item,0,c.rank==3
            e.clip_x,e.clip_y,e.animation_cels,e.frames_per_cel,e.cel=false,false,1,4,0
            e.can_be_damaged,e.player_collision,e.left_half=false,false,x<3072
            e.autofire_frame,e.autofire_interval=random:next16()%256,128
            local b=e.bullet;b.group,b.spawn_type,b.speed,b.x,b.y=65,1,42,0,0
            return true
        end
    end
    return false
end
function M.update(m,data,c,random,host,sink)
    m.homing_target=nil
    for index=0,31 do local e=m.entities[index]
        if e.flag==2 then e.flag=0
        elseif e.flag>=128 then
            move(e);e.flag=(e.flag+1)%256;e.pattern=(math.floor((e.flag-128)/4)+4)%256
            if e.pattern>=12 then e.flag=2 end
        elseif e.flag~=0 then
            c.gone=m.gone
            V.run(e,assert(data.scripts[e.script+1]).code,c,random,function(...)return emit(sink,...)end)
            m.gone=c.gone
            local kill=e.player_collision and difference(e.x,c.player_x,192)<384 and difference(e.y,c.player_y,192)<384
            if kill then m.player_hit=true end
            if not kill and e.can_be_damaged and e.hp~=-1 and difference(e.x,0,256)<6656 and difference(e.y,0,256)<6144 then
                if e.y<=c.player_y and(not m.homing_target or e.y>m.homing_target.y)then m.homing_target={x=e.x,y=e.y}end
                local hit=assert(host.hittest,'TH04敌机自机弹命中服务未接入')(e.x,e.y,256,192,c.bombing,false,c.frame_mod2,c.frame_mod4,e)
                m.score_delta=(m.score_delta+hit.damage)%4294967296
                for _,p in ipairs(hit.sparks)do emit(sink,'sparks',p.x,p.y,128,1)end
                local damage=hit.damage%256
                if damage~=0 then
                    if e.hp==-2 then emit(sink,'sound',0,0,10)
                    elseif damage<e.hp then e.hp=V.wrap(e.hp-damage);e.damaged=1
                    else kill=true end
                end
            end
            if kill then
                e.flag,e.animation_cels,e.can_be_damaged,e.player_collision=128,1,false,false;e.vx,e.vy=0,0
                emit(sink,'drop',e.x,e.y,e.item);emit(sink,'sound',0,0,3)
                m.score_delta=(m.score_delta+e.score%65536)%4294967296;emit(sink,'sparks',e.x,e.y,64,8)
                m.gone,m.killed_count=(m.gone+1)%65536,(m.killed_count+1)%65536
            else
                if e.autofire then
                    e.autofire_frame=(e.autofire_frame+1)%256
                    if e.autofire_frame>=e.autofire_interval and e.y<4864 and(difference(e.x,c.player_x,768)>=1536 or difference(e.y,c.player_y,768)>=1536)then
                        e.autofire_frame=0;local b=copy(e.bullet);b.x,b.y=V.wrap(b.x+e.x),V.wrap(b.y+e.y);emit(sink,'fire',b.x,b.y,1,0,b)
                    end
                end
                e.age=(e.age+1)%256
            end
        end
    end
end
function M.prepare_render(m)
    for index=0,31 do local e=m.entities[index];local draw=m.render[index];draw.visible=false
        if(e.flag==1 or e.flag>=128)and e.py> -256 and e.py<6144 then
            local pattern=e.pattern
            if e.animation_cels>1 then
                assert(e.frames_per_cel~=0,'TH04敌机动画除数为零')
                if e.age%e.frames_per_cel==0 then e.cel=(e.cel+1)%256;if e.cel>=e.animation_cels then e.cel=0 end end
                pattern=(pattern+e.cel)%256
            end
            local left=16+math.floor(e.x/16)
            if left>0 and left<416 and e.y> -256 and e.y<6144 then
                draw.visible,draw.white,draw.pattern,draw.x,draw.y=true,e.damaged~=0,pattern,e.x,e.y;e.damaged=0
            end
        end
    end
end
return M
