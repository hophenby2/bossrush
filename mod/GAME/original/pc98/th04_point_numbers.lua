-- TH04 port64/point_numbers.cpp：白/黄各200槽、延后存活链及原始八点阵数字，N0zoM1z0 MIT。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local bit=require('bit')
local P={}
function P.new()
    local s={entities={},white_cursor=0,yellow_cursor=0,alive={},first_yellow=0,draws={}}
    for i=0,399 do s.entities[i]={flag=0,age=0,x=0,y=0,previous_y=0,decimal={[0]=0,0,0,0},width=0,times_two=0,padding=0}end
    for i=0,400 do s.alive[i]=0 end;return s
end
function P.initialize(s)s.white_cursor,s.yellow_cursor=0,0 end
function P.add(s,x,y,points,yellow,times_two)
    local key=yellow and'yellow_cursor'or'white_cursor';local cursor=s[key];assert(cursor<200,'分数数字环游标越界')
    local e=s.entities[(yellow and 200 or 0)+cursor];s[key]=cursor==199 and 0 or cursor+1
    e.flag,e.age,e.x,e.y,e.width,e.times_two=1,0,x,y,0,times_two and 1 or 0
    local power=1000;for i=3,0,-1 do e.decimal[i]=math.floor(points/power)%256;points=points%power;power=power/10 end
end
function P.update(s)
    s.first_yellow=0;local next=0
    for index=0,399 do local e=s.entities[index]
        if e.flag==2 then e.flag=0
        elseif e.flag~=0 then
            e.previous_y=e.y;if e.age>=24 then e.y=V.wrap(e.y-8)end
            if e.y<=-64 then e.flag=2
            else e.age=(e.age+1)%256;if e.age>36 then e.flag=2
                else s.alive[next]=index+1;next=next+1;if index>=200 and s.first_yellow==0 then s.first_yellow=index+1 end end
            end
        end
    end;s.alive[next]=0
end
function P.prepare_render(s,scrolling,line)
    s.draws={};local color=15
    local function draw(left,top,glyph)s.draws[#s.draws+1]={left=left,top=top,glyph=glyph,color=color}end
    for i=0,400 do local pointer=s.alive[i];if pointer==0 then break end;assert(pointer<=400,'分数数字存活链越界')
        local e=s.entities[pointer-1];if pointer==s.first_yellow then color=11 end
        local left=math.floor(e.x/16)+12;local top=V.wrap(math.floor(V.wrap(e.y+192)/16)+(scrolling and line or 0))
        if top<0 then top=V.wrap(top+400)elseif top>=400 then top=V.wrap(top-400)end
        local length=4;while length>0 and e.decimal[length-1]==0 do left=left+4;length=length-1 end
        assert(length>0,'原作零分数字路径没有有效字形范围')
        for digit=length-1,0,-1 do assert(e.decimal[digit]<12,'分数数字越过原作字形表');draw(left,top,e.decimal[digit]);left=left+8 end
        draw(left,top,0);left=left+8;e.width=(length+1)*8
        if e.times_two~=0 then e.width=e.width+16;draw(left,top,10);draw(left+8,top,11)end
    end;return s.draws
end
function P.font(main)
    local function word(at)local lo,hi=main:byte(at+1,at+2);assert(hi,'分数数字MAIN被截断');return lo+hi*256 end
    assert(#main==156258 and word(0)==23117 and word(8)==384 and word(6)==1136 and word(6145)==8500,'不支持的分数数字MAIN结构')
    local start=6144+8500*16+2442;assert(start+12*128<=#main,'分数数字字库被截断');local rows={}
    for glyph=0,11 do rows[glyph]={};for y=0,7 do
        local row=main:byte(start+glyph*128+y*2+1);rows[glyph][y]=row
        for shift=0,7 do local expected=bit.rshift(row,shift)+bit.band(bit.lshift(row,8-shift),255)*256;assert(word(start+glyph*128+shift*16+y*2)==expected,'分数数字预移位字形不一致')end
    end end;return rows
end
function P.raster(font,draw,put)
    assert(draw.top>=0 and draw.top<400,'分数数字绘制行越界');assert(draw.glyph>=0 and draw.glyph<12,'分数数字字形越界')
    for y=0,7 do for x=0,7 do if bit.band(font[draw.glyph][y],bit.rshift(128,x))~=0 then
        local linear=(draw.top+y)%400*640+draw.left+x;if linear>=0 and linear<640*400 then put(linear%640,math.floor(linear/640),draw.color)end
    end end end
end
return P
