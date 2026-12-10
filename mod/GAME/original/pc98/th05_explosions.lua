-- TH05爆炸实体及每帧绘制副作用；保留大爆炸把48像素精灵按64像素定位的原偏差。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local X={}
local function entity()return{alive=0,age=0,x=0,y=0,rx=0,ry=0,dx=0,dy=0,unused=0,angle=0}end
function X.new()return{small={[0]=entity(),[1]=entity()},big=entity(),frame=0}end
function X.reset(m)m.small[0].alive,m.small[1].alive=0,0 end
function X.small(m,boss,kind,out)
    local e=m.small[m.small[0].alive~=0 and 1 or 0];e.alive,e.age,e.x,e.y,e.rx,e.ry,e.dx,e.dy,e.angle=1,0,boss.x,boss.y,8,8,176,176,0
    if kind==1 then e.angle=32 elseif kind==2 then e.angle=224 elseif kind==3 then e.dx,e.dy=208,112 elseif kind==4 then e.dx,e.dy=112,208 end;out('sound',15)
end
function X.big(m,boss,out)local e=m.big;e.alive,e.age,e.x,e.y,e.rx,e.ry,e.dx,e.dy,e.angle=1,0,boss.x,boss.y,8,8,192,192,0;out('sound',12)end
local function advance(e)e.rx,e.ry=M.word(e.rx+e.dx),M.word(e.ry+e.dy);e.age=(e.age+1)%256;if e.age>=32 then e.alive=0 end end
local function polar(e,angle)local x=M.polar(angle,e.rx);local _,y=M.polar((angle+e.angle)%256,e.ry);return M.word(e.x+x),M.word(e.y+y)end
function X.render_small(m,c,out)
    out('mode_rmw',0)
    for i=0,1 do local e=m.small[i];if e.alive~=0 then
        for angle=0,252,4 do local x,y=polar(e,angle);local left,top=(24+math.floor(x/16))%65536,(8+math.floor(y/16))%65536
            if left>16 and left<416 and top>0 and top<384 then out('tiny16',{left=left,top=top,pattern=164})end
        end;advance(e)
    end end;out('outport',{port=124,value=0})
end
function X.render_big(m,c,out)
    local e=m.big
    if e.alive==0 then m.frame=0;return end
    for angle=0,240,16 do local x,y=polar(e,angle);local left,top=math.floor(x/16),math.floor(y/16)-16
        if left>=0 and left<=384 and top>=0 and top<=336 then out('sprite',{left=left,top=top,pattern=3})end
    end;advance(e);m.frame=M.word(m.frame+1)
    if m.frame<8 and m.frame%2~=0 then c.palette_tone=150 elseif m.frame>=8 and m.frame<16 then c.palette_tone=196-m.frame*6 else c.palette_tone=100 end;c.palette_changed=1
end
return X
