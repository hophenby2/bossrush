local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local tf={'spawn_type','pattern','x','y','vx','vy','group','angle','speed','count','delta','unused_1','special_motion','unused_2'}
local function copy(row)local out={};for k,v in pairs(row)do out[k]=type(v)=='table'and copy(v)or v end;return out end
local function parse(bytes)
    local p={bytes=bytes,index=1}
    function p:byte()local v=assert(self.bytes[self.index]);self.index=self.index+1;return v end
    function p:word()return self:byte()+self:byte()*256 end
    function p:signed()return V.wrap(self:word())end
    function p:position(e)for _,name in ipairs({'x','y','px','py','vx','vy'})do e[name]=self:signed()end end
    function p:bullet()local t={};for _,name in ipairs(tf)do t[name]=(name=='x'or name=='y'or name=='vx'or name=='vy')and self:signed()or self:byte()end;return t end
    return p
end
local function output()
    local out={}
    function out:byte(n)self[#self+1]=n%256 end
    function out:word(n)self:byte(n);self:byte(math.floor((n%65536)/256))end
    function out:position(e)for _,name in ipairs({'x','y','px','py','vx','vy'})do self:word(e[name])end end
    function out:bullet(t)for _,name in ipairs(tf)do if name=='x'or name=='y'or name=='vx'or name=='vy'then self:word(t[name])else self:byte(t[name])end end end
    return out
end
local file=assert(io.open(assert(arg[1]),'r'))
for line in file:lines()do
    local tokens={};for s in line:gmatch('%S+')do tokens[#tokens+1]=s end;local op=tokens[1];local at=2
    local function n()local value=assert(tonumber(tokens[at]));at=at+1;return value end
    local function wire(count)local bytes={};for index=1,count do bytes[index]=n()end;return parse(bytes)end
    local out=output()
    if op=='I'or op=='R'or op=='C'or op=='S'or op=='D'then
        local generator=F.generator(n());local m=F.spark.new();m.ring_offset=n();local density,index=n(),n()
        local p=wire(16);local e={flag=p:byte(),age=p:byte()};p:position(e);e.angle=p:word()
        for slot=0,95 do m.entities[slot]=copy(e);m.entities[slot].angle=(e.angle+slot*19)%65536;m.entities[slot].flag=density~=0 and not(density==2 and slot%2==0)and 1 or 0 end
        m.entities[index]=e;local x,y,radius,count=n(),n(),n(),n()
        local bytes={};for slot=0,255 do bytes[slot+1]=((255-slot)*73+19)%256 end;local random=V.random(bytes)
        if op=='I'then F.spark.initialize(m,function()return generator:next_byte()end)
        elseif op=='R'then F.spark.add_random(m,x,y,radius,count,random)
        elseif op=='C'then F.spark.add_circle(m,x,y,radius,count)
        elseif op=='S'then F.spark.update(m)end
        for slot=0,95 do local a=m.entities[slot]
            if op=='D'then
                if a.flag==1 then local y=math.floor(V.wrap(a.y+192)/16);out[#out+1]=math.floor(a.x/16)+28;out[#out+1]=y<0 and y+400 or y;out[#out+1]=a.age%8 end
            else out:byte(a.flag);out:byte(a.age);out:position(a);out:word(a.angle)end
        end
        if op~='D'then for _,value in ipairs({m.ring_offset,generator.state,random.cursor})do out[#out+1]=value end end
    else
        local density,index=n(),n();local p=wire(42);local e={flag=p:byte(),color=p:byte()};p:position(e)
        e.radius,e.ring_points,e.angle,e.angle_delta=p:signed(),p:signed(),p:byte(),p:byte();e.bullet=p:bullet();e.previous_radius,e.radius_delta=p:signed(),p:signed()
        local shape={};p=wire(14);for _,key in ipairs({'x','y','vx','vy','radius','ring_points'})do shape[key]=p:signed()end;shape.color,shape.angle_delta=p:byte(),p:byte()
        local bullet=wire(18):bullet();local m=F.gather.new();m.scratch=copy(shape)
        for slot=0,15 do m.entities[slot]=copy(e);m.entities[slot].flag=density~=0 and not(density==2 and slot%2==0)and 1 or 0 end
        m.entities[index]=e;local releases={}
        if op=='G'or op=='O'then F.gather.add(m,shape,bullet,op=='O')
        elseif op=='U'then F.gather.update(m,function(t)releases[#releases+1]=t end)
        elseif op~='P'then error(op)end
        if op=='P'then
            for _,point in ipairs(F.gather.points(m))do local y=math.floor(V.wrap(point.y+192)/16)
                out[#out+1]=math.floor(point.x/16)+28;out[#out+1]=y<0 and y+400 or y;out[#out+1]=point.color
            end
        else
            for slot=0,15 do local a=m.entities[slot];out:byte(a.flag);out:byte(a.color);out:position(a)
                out:word(a.radius);out:word(a.ring_points);out:byte(a.angle);out:byte(a.angle_delta);out:bullet(a.bullet);out:word(a.previous_radius);out:word(a.radius_delta)
            end
            out[#out+1]=#releases;for _,t in ipairs(releases)do out:bullet(t)end
        end
    end
    for index,value in ipairs(out)do out[index]=string.format('%.0f',value)end;print(table.concat(out,' '))
end
file:close()
