-- TH04 port64/orange.hpp、orange_render.cpp及共享boss_defeat_update；N0zoM1z0 MIT。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local T=dofile('mod/GAME/original/pc98/th04_transition.lua')
local C={}
function C.copy(value)
    if type(value)~='table'then return value end
    local out={};for k,v in pairs(value)do out[k]=C.copy(v)end;return out
end
function C.explosion()return{alive=0,age=0,x=0,y=0,rx=0,ry=0,dx=0,dy=0,unused=0,angle_offset=0}end
function C.snapshot(x,y)
    local s={x=x or 0,y=y or 0,px=x or 0,py=y or 0,vx=0,vy=0,hp=0,sprite=128,phase=0,phase_frame=0,damage=0,mode=0,angle=0,patterns_or_bonus=0,end_hp=0,
        additional={},hitbox_x=384,hitbox_y=256,homing_x=0,homing_y=0,timed_out=1,palette_zero={0,0,0},palette_changed=0,circle_color=0,tile_column=0,invincibility=0,
        small={[0]=C.explosion(),[1]=C.explosion()},big=C.explosion(),background=0,shake_x=0,shake_y=0,slowdown=1,bombing_disabled=0,point_times_two=0,score_delta=0,big_frame=0,palette_tone=100,draws={}}
    for i=0,15 do s.additional[i]=0 end;return s
end
function C.move(s)s.px,s.py=s.x,s.y;s.x,s.y=V.wrap(s.x+s.vx),V.wrap(s.y+s.vy)end
function C.start_explosion(e,x,y,kind)
    e.alive,e.age,e.x,e.y,e.rx,e.ry,e.dx,e.dy,e.angle_offset=1,0,x,y,8,8,176,176,0
    if kind==1 then e.angle_offset=32 elseif kind==2 then e.angle_offset=224 elseif kind==3 then e.dx,e.dy=208,112 elseif kind==4 then e.dx,e.dy=112,208 end
end
function C.emit(sink,kind,x,y,value,count)if sink then sink(kind,x or 0,y or 0,(value or 0)%65536,(count or 0)%65536)end end
function C.draw(s,kind,x,y,pattern,color,end_left,end_top)
    s.draws[#s.draws+1]={kind=kind,left=V.wrap(x),top=V.wrap(y),pattern_or_radius=pattern%65536,color=(color or 0)%256,end_left=end_left or 0,end_top=end_top or 0}
end
function C.prepare_explosions(s)
    local function advance(e)e.rx,e.ry=V.wrap(e.rx+e.dx),V.wrap(e.ry+e.dy);e.age=(e.age+1)%256;if e.age>=32 then e.alive=0 end end
    for i=0,1 do local e=s.small[i]
        if e.alive~=0 then
            for angle=0,252,4 do local dx=V.polar(angle,e.rx);local _,dy=V.polar((angle+e.angle_offset)%256,e.ry)
                local left,top=math.floor(V.wrap(e.x+dx)/16)+24,math.floor(V.wrap(e.y+dy)/16)+8
                if left>16 and left<416 and top>0 and top<384 then C.draw(s,3,left,top,68)end
            end;advance(e)
        end
    end
    local e=s.big
    if e.alive~=0 then
        for angle=0,240,16 do local dx=V.polar(angle,e.rx);local _,dy=V.polar((angle+e.angle_offset)%256,e.ry)
            local left,top=math.floor(V.wrap(e.x+dx)/16),math.floor(V.wrap(e.y+dy)/16)-16
            if left>=0 and left<=384 and top>=0 and top<=336 then C.draw(s,0,left,top,3)end
        end
        advance(e);s.big_frame=V.wrap(s.big_frame+1)
        if s.big_frame<8 and s.big_frame%2==1 then s.palette_tone=150
        elseif s.big_frame>=8 and s.big_frame<16 then s.palette_tone=V.wrap(196-s.big_frame*6)else s.palette_tone=100 end;s.palette_changed=1
    else s.big_frame=0 end
end
function C.update_defeat(s,c,sink)
    if s.phase==254 then
        if s.phase_frame<12 then s.shake_x=c.frame%2==1 and 4 or -4;s.shake_y=c.frame%4<=1 and -4 or 4 end
        s.background,s.slowdown,s.phase_frame=2,2,V.wrap(s.phase_frame+1)
        if s.phase_frame%8==0 then s.sprite=(s.sprite+1)%256;if s.sprite>=12 then s.phase=(s.phase+1)%256;s.phase_frame,s.bombing_disabled=0,1 end end
    else
        local d=T.departure();d.frame,d.homing_x,d.homing_y=s.phase_frame,s.homing_x,s.homing_y
        local kinds={11,6,7,8,9,10};T.update(d,{},false,function(kind,value)C.emit(sink,kinds[kind+1],0,0,value)end)
        s.phase_frame,s.homing_x,s.homing_y=d.frame,d.homing_x,d.homing_y;s.palette_tone,s.palette_changed=d.palette_tone,d.palette_changed
    end
end
return C
