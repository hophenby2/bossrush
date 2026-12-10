-- 固定上游bullet_contracts.cpp同一向量格式；整个440槽逐字节散列及事件顺序均参与比较。
local bit=require('bit')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local template_fields={'spawn_type','pattern','x','y','vx','vy','group','angle','speed','count','delta','unused_1','special_motion','unused_2'}
local entity_fields={'flag','age','x','y','px','py','vx','vy','group','unused','speed','angle','phase','movement','special','final_speed','timer_or_turns','delta_or_angle','pattern'}
local words={x=true,y=true,px=true,py=true,vx=true,vy=true,pattern=true}
local function print_template(out,t)for _,key in ipairs(template_fields)do out[#out+1]=t[key]end end
local function hash(m)
    local h=2166136261
    local function byte(n)local x=bit.bxor(h,n%256);h=(x*403+bit.lshift(x,24))%4294967296 end
    for index=0,439 do local e=m.entities[index]
        for _,key in ipairs(entity_fields)do local n=e[key];byte(n);if words[key]then byte(math.floor((n%65536)/256))end end
    end
    return h
end
local function copy(row)local out={};for k,v in pairs(row)do out[k]=v end;return out end
local input=assert(io.open(assert(arg[1]),'r'))
for line in input:lines()do
    local tokens={};for s in line:gmatch('%S+')do tokens[#tokens+1]=s end
    local operation=tokens[1];local at=2
    local function n()local v=assert(tonumber(tokens[at]));at=at+1;return v end
    local c={rank=n(),performance=n(),player_x=n(),player_y=n(),frame_mod2=n(),invincibility=n(),turbo=n()~=0,graze_score=n()}
    local t={};for _,key in ipairs(template_fields)do t[key]=n()end
    local out={}
    if operation=='T'then B.tune(t,c.rank,c.performance);print_template(out,t)
    else
        local m=B.new();m.clear_time,m.zap_frame,m.special_parameter,m.special_angle,m.graze,m.slowdown=n(),n(),n(),n(),n(),n()
        local density,slot=n(),n();local bytes={};for index=1,26 do bytes[index]=n()end
        local seed=B.entity();local cursor=1
        for _,key in ipairs(entity_fields)do
            local value=bytes[cursor];cursor=cursor+1
            if words[key]then value=value+bytes[cursor]*256;cursor=cursor+1;if key~='pattern'then value=V.wrap(value)end end
            seed[key]=value
        end
        for index=0,439 do if density~=0 and(density~=3 or index%2~=0)then m.entities[index]=copy(seed);m.entities[index].flag=1 end end
        m.entities[slot]=copy(seed)
        local ring={};for index=0,255 do ring[index+1]=((255-index)*73+19)%256 end
        local random=V.random(ring);local events={}
        local kind_ids={sparks=0,point_number=1,bonus_popup=2,gather=3}
        local function sink(kind,x,y,value,count,template)events[#events+1]={kind_ids[kind],x,y,value,count,template=template}end
        if operation=='A'then B.add(m,t,c,random,n()~=0,n()~=0,sink)
        elseif operation=='U'then B.update(m,c,sink)else error(operation)end
        print_template(out,t)
        for _,value in ipairs({hash(m),random.cursor,m.score_delta,m.graze,m.slowdown,m.clear_time,m.zap_frame,m.bonus,m.player_hit and 1 or 0,#events})do out[#out+1]=value end
        for _,event in ipairs(events)do for index=1,5 do out[#out+1]=event[index]end;if event.template then print_template(out,event.template)end end
    end
    for index,value in ipairs(out)do out[index]=string.format('%.0f',value)end
    print(table.concat(out,' '))
end
input:close()
