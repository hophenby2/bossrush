-- TH16 EnemyInf的423810/424110读取与423F80/424C10写指针。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local f=V.f32
local X={}
local function integer(x)
    if x~=x or x>=2147483648 or x< -2147483648 then return -2147483648 end
    return bit.tobit(x<0 and math.ceil(x)or math.floor(x))
end
local manager_names={[-9949]='miss_count',[-9948]='bomb_count',[-9947]='can_still_capture_spell'}
local function pointer(a,id,kind,w,h)
    if kind=='i'then
        if id>=-9985 and id<=-9982 then return a.ecl_int_vars,id+9985 end
        if manager_names[id]then return w.manager,manager_names[id]end
        if id>=-9943 and id<=-9940 then return(h.boss(0)or a).ecl_int_vars,id+9943 end
        if id>=-9926 and id<=-9923 then return w.manager.ecl_int_vars,id+9926 end
    else
        if id>=-9981 and id<=-9978 then return a.ecl_float_vars,id+9981 end
        if id>=-9935 and id<=-9932 then return a.ecl_float_vars,id+9939 end
        if id>=-9939 and id<=-9936 then return(h.boss(0)or a).ecl_float_vars,id+9939 end
        if id>=-9922 and id<=-9915 then return w.manager.ecl_float_vars,id+9922 end
        if id==-9995 or id==-9994 then return a.abs_pos.pos,id==-9995 and'x'or'y'end
        if id==-9993 or id==-9992 then return a.rel_pos.pos,id==-9993 and'x'or'y'end
    end
end
function X.write(a,id,value,kind,w,h)
    local owner,key=pointer(a,id,kind,w,h)
    if not owner then return false end
    owner[key]=kind=='i'and bit.tobit(value)or f(value);return true
end
function X.read(a,id,kind,w,h)
    local n
    if id==-10000 then n=bit.band(R.next32(assert(h.safe_random)),0x7fffffff)
    elseif id==-9999 then n=R.float01(assert(h.safe_random))
    elseif id==-9987 then n=R.signed(assert(h.safe_random))
    elseif id==-9998 and kind=='f'then n=R.signed_angle(assert(h.safe_random))
    elseif id>=-9997 and id<=-9992 or id>=-9977 and id<=-9972 then
        local index=id>=-9977 and id-20 or id;local p=index<=-9996 and a.final_pos or index<=-9994 and a.abs_pos or a.rel_pos
        n=p.pos[index%2==1 and'x'or'y']
    elseif id==-9991 or id==-9965 then n=w.player.pos.x
    elseif id==-9990 or id==-9964 then n=w.player.pos.y
    elseif(id==-9989 or id==-9956 or id==-9955)and kind=='f'then
        local p=(id==-9989 and a.final_pos or id==-9956 and a.abs_pos or a.rel_pos).pos
        local dx,dy=f(w.player.pos.x-p.x),f(w.player.pos.y-p.y)
        n=dx==0 and dy==0 and f(math.pi/2)or f(math.atan2(dy,dx))
    elseif id==-9988 then n=kind=='f'and a.time_in_ecl.fraction or a.time_in_ecl.current
    elseif id==-9986 then n=bit.band(a.flags_low,0x1000000)~=0 and 1 or 0
    elseif id>=-9985 and id<=-9982 then n=a.ecl_int_vars[id+9985]
    elseif id>=-9981 and id<=-9978 then n=a.ecl_float_vars[id+9981]
    elseif id>=-9935 and id<=-9932 then n=a.ecl_float_vars[id+9939]
    elseif id==-9971 then n=a.abs_pos.angle
    elseif id==-9970 then n=a.rel_pos.angle
    elseif id==-9969 then n=a.abs_pos.speed
    elseif id==-9968 then n=a.rel_pos.speed
    elseif id==-9967 then n=a.abs_pos.radial.distance
    elseif id==-9966 then n=a.rel_pos.radial.distance
    elseif id==-9963 or id==-9962 then
        local boss=h.boss(0)
        if kind=='i'then assert(boss,'TH16整数Boss坐标读取没有目标')end
        n=boss and boss.final_pos.pos[id==-9963 and'x'or'y']or(id==-9963 and 0 or 128)
    elseif id==-9961 then n=assert(h.main_vm(a),'TH16主动画变量读取没有目标').id
    elseif id==-9960 then n=w.rank
    elseif id==-9959 then n=w.difficulty
    elseif id==-9958 then n=f(math.atan2(a.final_pos.velocity.y,a.final_pos.velocity.x))
    elseif id==-9957 then n=1
    elseif id==-9954 then n=a.life.current
    elseif id>=-9953 and id<=-9950 then n=w.difficulty==id+9953 and 1 or 0
    elseif manager_names[id]then n=w.manager[manager_names[id]]
    elseif id==-9946 then n=w.manager.enemy_count_real
    elseif id==-9945 then n=bit.tobit(w.character+w.subshot)
    elseif id==-9944 then
        local dx,dy=f(a.final_pos.pos.x-w.player.pos.x),f(a.final_pos.pos.y-w.player.pos.y)
        n=f(math.sqrt(f(f(dx*dx)+f(dy*dy))))
    elseif id>=-9943 and id<=-9936 then
        local boss=h.boss(0)
        n=boss and(id<=-9940 and boss.ecl_int_vars[id+9943]or boss.ecl_float_vars[id+9939])or 0
    elseif id==-9931 then n=kind=='f'and w.manager.last_enemy_id%4294967296 or bit.tobit(w.manager.last_enemy_id)
    elseif id==-9930 then n=w.power
    elseif id==-9927 then n=w.replay_mode==0 and w.new_game_started~=0 and 1 or 0
    elseif id>=-9926 and id<=-9923 then n=w.manager.ecl_int_vars[id+9926]
    elseif id>=-9922 and id<=-9915 then n=w.manager.ecl_float_vars[id+9922]
    elseif id==-9914 then n=kind=='f'and a.id%4294967296 or bit.tobit(a.id)
    elseif id==-9911 or id==-9910 then
        local boss=h.boss(0)
        n=boss and(id==-9910 and boss.abs_pos.speed or f(math.atan2(boss.final_pos.velocity.y,boss.final_pos.velocity.x)))or 0
    elseif id==-9909 then n=kind=='f'and a.parent_enemy_id%4294967296 or bit.tobit(a.parent_enemy_id)
    elseif id==-9908 then n=assert(h.enemy_count)()
    elseif id==-9907 then n=w.spell_id
    elseif id==-9906 then n=bit.band(a.flags_low,0x80000)~=0 and 1 or 0
    elseif id==-9905 then n=w.chapter
    elseif id==-9904 and kind=='i'then n=w.miss_count
    elseif id==-9903 then n=w.subseason
    else n=0 end
    n=tonumber(n);return kind=='i'and integer(n)or f(n)
end
return X
