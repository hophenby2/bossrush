-- TH02 spark.cpp与固定依赖spark_i.asm：64槽、覆盖环、双页与原图元请求。
local M=dofile('mod/GAME/original/pc98/th02_math.lua');local F={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function F.new()
    local m={entities={},ring=0,accel_x=0,age_max=0,draws={}}
    for i=0,63 do m.entities[i]={flag=0,age=0,pos={[0]={x=0,y=0},[1]={x=0,y=0}},vx=0,vy=0,render_as=0,unused1=0,angle=0,speed_base=0,unused2=0,default_render_as=0}end
    return m
end
function F.init(m,bullets)
    m.age_max=assert(bullets.spark_age_max)
    for i=0,63 do local e,s=m.entities[i],assert(bullets.spark_defaults[i]);e.flag,e.angle,e.speed_base,e.default_render_as=0,s.angle,s.speed,s.render_as end
end
function F.add(m,left,top,speed,count,as_sprite,c)
    top=top%65536;if top>=400 then top=top-400 end;left,top=M.word(left*16),M.word(top*16);speed,count=M.word(speed),M.word(count)
    local slot=m.ring;assert(slot>=0 and slot<64,'TH02原火花环高字节使指针越界')
    for i=0,count-1 do
        local e=m.entities[slot];e.flag,e.age=1,0;local p=e.pos[c.page_back];p.x,p.y=left,top
        local angle,radius
        if not as_sprite then e.render_as=e.default_render_as;angle,radius=e.angle,M.word(e.speed_base+speed)
        else e.render_as=14;angle,radius=trunc(M.word(i*256)/count),speed end
        e.vx,e.vy=M.polar(angle,radius);slot=(slot+1)%64
    end
    m.ring=math.floor(m.ring/256)*256+((m.ring%256+count%256)%256)%64
end
function F.invalidate(m,c,sink)
    for i=0,63 do local e=m.entities[i]
        if e.flag~=0 then local p=e.pos[c.page_back];local size=e.render_as==0 and 1 or 8;sink('invalidate',{x=math.floor(p.x/16),y=math.floor(p.y/16),width=size,height=size})
            if e.flag==2 then e.flag=0 else local front=e.pos[1-c.page_back];p.x,p.y=front.x,front.y end
        end
    end
end
function F.update(m,c,sink)
    sink('grcg',14);m.draws={}
    for i=0,63 do local e=m.entities[i]
        if e.flag==1 then
            local p=e.pos[c.page_back];p.x=M.word(p.x+e.vx);e.vx=M.word(e.vx+m.accel_x);p.y=M.word(p.y+e.vy)
            local x,y=math.floor(p.x/16),math.floor(p.y/16);e.vy=M.word(e.vy+1);e.age=(e.age+1)%256
            if x<32 or x>=408 or e.age>m.age_max or y>=384 or y<=8 then e.flag=2
            else y=M.word(y+c.scroll_line);if y>=400 then y=M.word(y-400)end
                local q={x=x,y=y,cel=e.age%8,render_as=e.render_as};m.draws[#m.draws+1]=q;sink(e.render_as==0 and'spark_dot'or'spark_sprite',q)
            end
        end
    end;sink('grcg_off')
end
return F
