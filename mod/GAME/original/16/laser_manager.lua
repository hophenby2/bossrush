-- TH16 LaserManager：512上限、创建ID、插入顺序、冻结与延迟删除。
local bit=require('bit')
local T=dofile('mod/GAME/original/16/timer.lua')
local M={}
function M.new(host)return{host=assert(host),types=assert(host.types),count=0,last_id=0x10000}end
function M.find(m,id)
    if id==0 then return end
    id=bit.tobit(id);local l=m.first
    while l do if bit.tobit(l.id)==id then return l end;l=l.next end
end
function M.spawn(m,kind,packet,strings)
    if m.count>=512 then return 0 end
    m.last_id=bit.tobit(m.last_id+1);if m.last_id<0x10000 then m.last_id=0x10000 end
    local methods=assert(m.types[kind],'TH16激光类型未移植：'..kind);local l=assert(methods.new)(m.host)
    l.kind,l.methods,l.id,l.previous,l.next=kind,methods,m.last_id,m.last,nil
    if m.last then m.last.next=l else m.first=l end;m.last=l;m.count=m.count+1
    assert(methods.initialize)(l,packet,strings)
    return m.last_id
end
function M.remove(m,l)
    assert(l.methods.destroy)(l);m.count=m.count-1
    if l.previous then l.previous.next=l.next else m.first=l.next end
    if l.next then l.next.previous=l.previous else m.last=l.previous end
    l.next,l.previous,l.deleted=nil,nil,true
end
function M.update(m,scale)
    local l=m.first
    while l do
        local next=l.next;local remove=false
        if l.pending_delete~=0 then l.pending_delete=(l.pending_delete+1)%4;if l.pending_delete>=2 then remove=true end end
        if not remove then
            if l.state==1 then remove=true
            elseif l.frozen==true or l.frozen==1 then assert(l.methods.contact)(l,1)
            elseif assert(l.methods.tick)(l,scale)~=0 then remove=true
            else T.tick(l.timer,scale);l.ticked=true end
        end
        if remove then M.remove(m,l)end;l=next
    end
end
function M.draw(m)
    local l=m.first
    while l do local next=l.next;if l.state~=1 then assert(l.methods.draw)(l)end;l=next end
end
function M.stop(m)
    local l=m.first;while l do local next=l.next;M.remove(m,l);l=next end
end
function M.clear_all(m,mode,skip)
    local l=m.first;while l do local next=l.next;if l.state~=1 then assert(l.methods.cancel)(l,mode,skip)end;l=next end;return 1
end
function M.cancel_all(m)
    local l=m.first;while l do local next=l.next;T.reset(l.offscreen_grace);l.invuln=0;assert(l.methods.cancel)(l,1,0);l=next end;return 0
end
function M.cancel_radius(m,pos,radius,mode,skip)
    m.cancel_pos={x=pos.x,y=pos.y,z=pos.z};local l,count=m.first,0
    while l do local next=l.next;if l.state~=1 then count=count+assert(l.methods.cancel_circle)(l,pos,radius,mode,skip)end;l=next end;return count
end
function M.cancel_rectangle(m,pos,size,angle)
    m.cancel_pos={x=pos.x,y=pos.y,z=pos.z};m.cancel_pos_2={x=size.x,y=size.y,z=size.z};local l,count=m.first,0
    while l do local next=l.next;if l.state~=1 and l.ticked then count=count+assert(l.methods.cancel_rectangle)(l,pos,size,angle,1,1)end;l=next end;return count
end
return M
