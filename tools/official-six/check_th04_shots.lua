local S=dofile('mod/GAME/original/pc98/th04_shots.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local fields={'flag','age','x','y','px','py','vx','vy','pattern','damage','unused_angle'}
local file=assert(io.open(assert(arg[1]),'r'))
for line in file:lines()do
    local tokens={};for v in line:gmatch('%S+')do tokens[#tokens+1]=v end;local op=tokens[1];local at=2
    local function n()local v=assert(tonumber(tokens[at]));at=at+1;return v end
    local function point()return{x=n(),y=n()}end
    local character,shot_type,level,present=n(),n(),n(),n()~=0
    local target,player,options,center,radius=point(),point(),point(),point(),point()
    local bombing,against_boss,mod2,mod4=n()~=0,n()~=0,n(),n()
    local m=S.new();m.time,m.reimu_cycle,m.spark_cycle=n(),n(),n()
    local laser=m.laser;laser.time,laser.style,laser.ring_cycle=n(),n(),n()
    local a,b,c=point(),point(),point();laser.bottom={x=a.x,y=a.y,px=b.x,py=b.y,vx=c.x,vy=c.y};m.options=point();m.score_delta=n()
    for index=0,67 do for _,name in ipairs(fields)do m.entities[index][name]=n()end end
    m.alive_count=n();for index=0,m.alive_count-1 do m.collision_cache[index]={x=n(),y=n(),index=n()}end
    local bytes={};for index=0,255 do bytes[index+1]=((255-index)*73+19)%256 end;local random=V.random(bytes)
    local result={damage=0,sparks={}}
    local function hit()return S.hittest(m,center.x,center.y,radius.x,radius.y,bombing,against_boss,mod2,mod4)end
    if op=='F'then S.fire(m,character,shot_type,level,player,random,present and target or nil)
    elseif op=='U'then S.update_entities(m,options)
    elseif op=='H'then result=hit()
    elseif op=='D'then hit();result=hit()
    elseif op=='T'then result.damage=S.advance_trigger(m,present)and 1 or 0
    else error(op)end
    local out={}
    for index=0,67 do for _,name in ipairs(fields)do out[#out+1]=m.entities[index][name]end end
    out[#out+1]=m.alive_count
    for index=0,m.alive_count-1 do local p=m.collision_cache[index];out[#out+1]=p.x;out[#out+1]=p.y;out[#out+1]=p.index end
    for _,value in ipairs({m.time,m.reimu_cycle,m.spark_cycle,laser.time,laser.style,laser.ring_cycle,laser.bottom.x,laser.bottom.y,laser.bottom.px,laser.bottom.py,laser.bottom.vx,laser.bottom.vy,
        m.options.x,m.options.y,m.score_delta,random.cursor,result.damage,#result.sparks})do out[#out+1]=value end
    for _,p in ipairs(result.sparks)do out[#out+1]=p.x;out[#out+1]=p.y end
    for index,value in ipairs(out)do out[index]=string.format('%.0f',value)end;print(table.concat(out,' '))
end
file:close()
