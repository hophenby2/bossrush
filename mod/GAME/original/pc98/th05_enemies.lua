-- TH05 enemy/lifecycle.cpp与enemies_render.cpp；32×64字节持久槽、原生成和受弹顺序。
local V=dofile('mod/GAME/original/pc98/th05_vm.lua');local W=V.math.word;local E={pool_size=32}
local function copy(b)local r={};for k,n in pairs(b)do r[k]=n end;return r end
local function difference(a,b,bias)return(a-b+bias)%65536 end
local function moved(e)e.px,e.py=e.x,e.y;e.x,e.y=W(e.x+e.vx),W(e.y+e.vy)end
function E.new()
    local m={entities={},gone=0,killed_count=0,score_delta=0,player_hit=0,homing_x=-15984,homing_y=-15984,shot_x=0,shot_y=0,render={}}
    for i=0,31 do
        local e=V.entity(0,0);for k,n in pairs(e)do if type(n)=='number'then e[k]=0 end end
        for k in pairs(e.bullet)do e.bullet[k]=0 end;m.entities[i]=e;m.render[i]={visible=false}
    end;return m
end
function E.add(m,spawn,t,c,random)
    for i=0,31 do local e=m.entities[i]
        if e.flag==0 then
            e.flag,e.age,e.instruction_frame,e.loop,e.ip=3,0,0,0,0
            e.script=assert(t.script_offsets[spawn.script],'TH05生成记录引用脚本槽之外')
            local x,y=spawn.x,spawn.y;if x==15984 then x=random:next16()%6144 end;if y==15984 then y=random:next16()%5888 end
            e.x,e.y,e.left_half,e.item,e.subtype=x,y,x<3072 and 1 or 0,spawn.item,spawn.subtype
            e.damaged,e.autofire,e.clip=0,c.rank==3 and 1 or 0,0
            e.animation_cels,e.frames_per_cel,e.animation_cel,e.can_be_damaged,e.player_collision=1,4,0,0,0
            e.autofire_frame,e.autofire_interval=random:next16()%256,128
            local b=e.bullet;b.group,b.spawn_type,b.speed,b.x,b.y,b.pattern=15,0,42,0,0,0
            return true
        end
    end;return false
end
function E.update(m,stage,c,random,host,out,tune)
    assert(type(host.hittest)=='function'and type(out)=='function'and type(tune)=='function','TH05敌机池缺少原命中/发射/难度服务')
    m.homing_x,m.homing_y=-15984,-15984;local dream_recharge=0
    for i=0,31 do local e=m.entities[i]
        if e.flag==2 then e.flag=0
        elseif e.flag>=128 then
            m.current_index=i
            moved(e);e.flag=(e.flag+1)%256;e.pattern=(math.floor((e.flag-128)/4)+4)%256;if e.pattern>=12 then e.flag=2 end
        elseif e.flag~=0 then
            m.current_index=i
            c.gone=m.gone;V.run(e,stage,c,random,out,tune);m.gone=c.gone
            local kill=e.player_collision~=0 and difference(e.x,c.player_x,192)<384 and difference(e.y,c.player_y,192)<384
            if kill then m.player_hit=1 end
            if not kill and e.can_be_damaged~=0 and e.hp~=-1 and(e.x+256)%65536<6656 and(e.y+256)%65536<6144 then
                dream_recharge=dream_recharge+1;if e.y>m.homing_y then m.homing_x,m.homing_y=e.x,e.y end
                m.shot_x,m.shot_y=e.x,e.y
                local damage=assert(host.hittest(e.x,e.y,256,192,e),'TH05原命中服务没有返回伤害')%256
                if damage~=0 then
                    if e.hp==-2 then out('sound',10)
                    elseif damage<e.hp then e.hp=W(e.hp-damage);e.damaged=1
                    else kill=true end
                end
            end
            if kill then
                e.flag,e.animation_cels,e.can_be_damaged,e.player_collision,e.vx,e.vy=128,1,0,0,0,0
                if e.item~=254 then out('drop',{x=e.x,y=e.y,item=e.item})end
                out('sound',3);m.score_delta=(m.score_delta+e.score%65536)%4294967296;out('sparks',{x=e.x,y=e.y,radius=64,count=7})
                m.gone,m.killed_count=(m.gone+1)%65536,(m.killed_count+1)%65536
            else
                if e.autofire~=0 then
                    e.autofire_frame=(e.autofire_frame+1)%256
                    if e.autofire_frame>=e.autofire_interval and e.y<4864 and(difference(e.x,c.player_x,768)>=1536 or difference(e.y,c.player_y,768)>=1536)then
                        e.autofire_frame=0;local b=copy(e.bullet);b.x,b.y=W(b.x+e.x),W(b.y+e.y);c.bullet_template=b;tune(b);out('bullet',{slot=0,template=b})
                    end
                end
                e.age=(e.age+1)%256
            end
        end
    end
    if m.homing_x~=-15984 then
        dream_recharge=dream_recharge>=8 and 80 or(144-dream_recharge*8);dream_recharge=(dream_recharge-c.stage_id*16)%256
        if dream_recharge>144 or dream_recharge<4 then dream_recharge=4 end
        if c.frame%dream_recharge==0 and c.dream<128 then c.dream=c.dream+1;out('hud_dream',c.dream)end
    end
end
function E.prepare_render(m,out)
    for i=0,31 do local e=m.entities[i];local r=m.render[i];r.visible=false
        if(e.flag==1 or e.flag>=128)and e.py> -256 and e.py<6144 then
            local pattern=e.pattern
            if e.animation_cels>1 then
                assert(e.frames_per_cel~=0,'TH05原敌机动画除数为零')
                if e.age%e.frames_per_cel==0 then e.animation_cel=(e.animation_cel+1)%256;if e.animation_cel>=e.animation_cels then e.animation_cel=0 end end
                pattern=(pattern+e.animation_cel)%256
            end
            local left=16+math.floor(e.x/16)
            if left>0 and left<416 and e.y> -256 and e.y<6144 then
                r.visible,r.pattern,r.white,r.x,r.y=true,pattern,e.damaged~=0,e.x,e.y
                if out then out('enemy_sprite',{x=e.x,y=e.y,left=left,pattern=pattern,white=e.damaged~=0})end
                if e.damaged~=0 then e.damaged=0 end
            end
        end
    end
end
function E.invalidate(m,out)
    for i=0,31 do local e=m.entities[i];if e.flag~=0 and e.flag~=3 then out(e.px,e.py,32,32)end end
end
E.vm=V
return E
