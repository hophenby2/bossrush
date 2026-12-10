-- TH16 4449B0/444B20/445A30：256槽持续伤害源、原始查找回卷及逐敌机伤害。
local ffi=require('ffi')
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local P=dofile('mod/GAME/original/16/position.lua')
local G=dofile('mod/GAME/original/16/collision_geometry.lua')
local f=V.f32
local Type=ffi.typeof([[struct {
 uint32_t flags;float radius,growth,angle,angular_speed,width,height;
 $ motion;
 struct {int32_t previous,current;float fraction;uint32_t speed_index,control;} time;
 int32_t damage,total,limit,period,last_enemy,bullet_index,hit_enemy,callback;
}]],P.Type)
assert(ffi.sizeof(Type)==0x94 and ffi.offsetof(Type,'time')==0x60)
local D={Type=Type};local Records=ffi.typeof('$[256]',Type)
function D.new(host)return{records=ffi.new(Records),last=0,host=assert(host)}end
local function allocate(pool)
    local index=pool.last
    for _=1,256 do index=index+1;if index>=256 then index=0 end
        if bit.band(pool.records[index].flags,1)==0 then pool.last=index;return pool.records[index],index,true end
    end
    pool.last=index;return pool.records[index],index,false
end
local function setup(a,pos,frames,damage)
    ffi.fill(a.motion,ffi.sizeof(P.Type),0);a.motion.pos.x,a.motion.pos.y,a.motion.pos.z=pos.x,pos.y,pos.z
    T.set(a.time,frames);a.damage,a.total,a.limit,a.period,a.callback,a.last_enemy=damage,0,9999999,1,0,0
end
function D.circle(pool,pos,radius,growth,frames,damage)
    local a,index,free=allocate(pool)
    if free then
        a.flags=bit.bor(bit.band(a.flags,bit.bnot(4)),3);setup(a,pos,frames,damage);a.radius,a.growth=radius,growth
    end
    return index+1
end
function D.rectangle(pool,pos,width,height,angle,frames,damage)
    local a,index,free=allocate(pool)
    if free then
        a.flags=bit.bor(bit.band(a.flags,bit.bnot(6)),1);setup(a,pos,frames,damage)
        a.width,a.height,a.angle,a.angular_speed=width,height,V.normalize(f(angle)),0
    end
    return index+1
end
function D.get(pool,id)assert(id>=1 and id<=256,'TH16伤害源编号越界');return pool.records[id-1]end
function D.update(pool,scale)
    for i=0,255 do local a=pool.records[i]
        if bit.band(a.flags,1)~=0 then
            P.secondary(a.motion,scale);P.step(a.motion,scale);a.radius=f(a.radius+a.growth);a.angle=V.normalize(f(a.angle+a.angular_speed));a.last_enemy=0
            T.decrement(a.time,scale);if a.time.current<=0 then a.flags=bit.band(a.flags,bit.bnot(1))end
        end
    end
end
local function touches(a,pos,size,rotation,radius)
    local p=a.motion.pos
    if bit.band(a.flags,2)==0 then
        if size then return G.rect_rect(p.x,p.y,a.width,a.height,a.angle,pos.x,pos.y,size.x,size.y,rotation)==1 end
        return G.circle_rect(p.x,p.y,a.width,a.height,a.angle,pos.x,pos.y,radius)==1
    end
    if size then return G.circle_rect(pos.x,pos.y,size.x,size.y,rotation,p.x,p.y,a.radius)==1 end
    local dx,dy,r=f(p.x-pos.x),f(p.y-pos.y),f(a.radius+radius)
    return f(f(dx*dx)+f(dy*dy))<=f(r*r)
end
function D.sample(pool,player,pos,size,rotation,radius,no_score,enemy_id)
    if player.state_time.current==player.state_time.previous then return 0 end
    local total=assert(pool.host.bomb_damage,'TH16主Bomb伤害入口未接入')(pos,size)
    local bomb,impact=total>0,nil
    for i=0,255 do local a=pool.records[i]
        if bit.band(a.flags,1)~=0 and a.time.current~=a.time.previous and a.time.current%a.period==0
            and touches(a,pos,size,rotation,radius)and(enemy_id==0 or a.last_enemy~=enemy_id)then
            if enemy_id~=0 then a.last_enemy=enemy_id end
            if bit.band(a.flags,4)~=0 then bomb=true end
            local damage=tonumber(a.damage)
            if not no_score then
                if a.callback~=0 then a.hit_enemy=enemy_id;damage=assert(pool.host.hit,'TH16伤害源命中回调未接入')(a,pos,size,rotation,radius)end
                a.total=bit.tobit(a.total+a.damage)
            end
            total=bit.tobit(total+damage);impact={x=tonumber(a.motion.pos.x),y=tonumber(a.motion.pos.y),z=tonumber(a.motion.pos.z)}
            if a.limit<9999999 and a.limit<=a.total then a.flags=bit.band(a.flags,bit.bnot(1));a.damage=0 end
        end
    end
    total=math.min(total,player.data.max_damage)
    if not no_score and total~=0 then assert(pool.host.score,'TH16伤害记分未接入')((total<0 and math.ceil(total/10)or math.floor(total/10))+10)end
    return total,bomb,impact
end
function D.stop(pool)ffi.fill(pool.records,ffi.sizeof(Records),0);pool.last=0 end
return D
