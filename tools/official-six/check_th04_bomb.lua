local B=dofile('mod/GAME/original/pc98/th04_bomb.lua')
local C=dofile('mod/GAME/original/pc98/th04_circles.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local function decode(s)
    local at=1;local p={}
    function p:byte()local n=assert(tonumber(s:sub(at,at+1),16));at=at+2;return n end
    function p:word()return V.wrap(self:byte()+self:byte()*256)end
    return p
end
local function encode(entities,count,fields)
    local out={}
    local function byte(n)out[#out+1]=string.format('%02x',n%256)end
    for i=0,count-1 do local e=entities[i]
        for _,field in ipairs(fields)do byte(e[field[1]]);if field[2]then byte(math.floor(e[field[1]]/256))end end
    end
    return table.concat(out)
end
for line in io.lines(assert(arg[1]))do
    local t={};for s in line:gmatch('%S+')do t[#t+1]=s end
    local op,character,steps=t[1],tonumber(t[2]),tonumber(t[3]);local s,circles=B.new(),C.new()
    local c={life={bomb_frame=tonumber(t[4]),palette_tone=tonumber(t[8]),palette_changed=tonumber(t[9]),circle_color=tonumber(t[10])},
        stage_frame=tonumber(t[5]),stage_mod4=tonumber(t[6]),circles=circles}
    circles.color=c.life.circle_color
    local p=decode(t[11]);for i=0,47 do local e=s.stars[i];e.x,e.y,e.angle,e.speed=p:word(),p:word(),p:byte(),p:byte()end
    p=decode(t[12]);for i=0,15 do local e=circles.entities[i];e.flag,e.age,e.x,e.y,e.radius,e.delta=p:byte(),p:byte(),p:word(),p:word(),p:word(),p:word()end
    local bytes={};for i=0,255 do bytes[i+1]=((255-i)*73+19)%256 end;c.random=V.random(bytes)
    for i=1,tonumber(t[7])do c.random:next16()end
    for i=1,steps do
        B.render(s,character,c,op=='S')
        local out={'STATE',c.life.palette_tone,c.life.palette_changed,c.life.circle_color,c.random.cursor,
            encode(s.stars,48,{{'x',true},{'y',true},{'angle'},{'speed'}}),
            encode(circles.entities,16,{{'flag'},{'age'},{'x',true},{'y',true},{'radius',true},{'delta',true}}),#s.draws}
        for _,d in ipairs(s.draws)do for _,n in ipairs({d.kind,d.x,d.y,d.value})do out[#out+1]=n end end
        for j,n in ipairs(out)do if type(n)=='number'then out[j]=string.format('%.0f',n)end end
        print(table.concat(out,' '))
        if op=='L'then c.life.bomb_frame=(c.life.bomb_frame+1)%256;c.stage_frame=(c.stage_frame+1)%65536;c.stage_mod4=c.stage_frame%4 end
    end
end
