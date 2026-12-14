-- TH16 440E40/441CF0/442380/4440E0：固定点移动、四主子机与八季节子机。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local C=dofile('mod/GAME/original/16/player_tables.lua')
local Touch=dofile('mod/GAME/original/native_touch.lua')
local tables=dofile('mod/GAME/original/16/players.lua').tables
local f=V.f32;local M={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function event(p,name,...)return assert(p.host.event,'TH16自机动画服务未接入')(name,p,...)end
local function options(count,season)
    local out={};for i=1,count do out[i]={index=i-1,season=season,active=0,preferred={x=0,y=0},current={x=0,y=-51200},offsets={[0]={x=0,y=0},[1]={x=0,y=0}},jump=false,angle=0}end;return out
end
function M.new(character,subseason,power,season_level,host,defer)
    assert(character>=0 and character<4 and character==math.floor(character),'TH16机体编号越界')
    assert(subseason>=0 and subseason<5 and subseason==math.floor(subseason),'TH16季节编号越界')
    local name=C.main_files[character+1];local season=C.season_files[subseason+1];local data=assert(tables[name])
    local p={character=character,subseason=subseason,host=assert(host),archive=name,season_archive=season,data=data,season_data=assert(tables[season]),
      pos={x=0,y=400,z=0},fixed={x=0,y=51200},attempted_velocity={x=0,y=0},movement={x=0,y=0,z=0},remembered={x=0,y=0,z=0},
      direction=0,focused=false,blend=30,flags=0,stage_end_time=0,multiplier=1,push_velocity={x=0,y=0,z=0},player_scale=1,
      power=power,power_unit=100,maximum_power=data.power_levels*100,season_level=season_level,
      main_options=options(4,false),season_options=options(8,true),num_main_options=0,num_season_options=0,
      stage_time=T.new(),effect_time=T.new(),hitbox_radius=C.hitbox_radii[character+1],hurtbox_halfsize={x=C.hitbox_radii[character+1]*.5,y=C.hitbox_radii[character+1]*.5,z=5}}
    assert(power>=0 and power<=p.maximum_power,'TH16火力越界');assert(season_level>=0 and season_level<=6,'TH16季节火力越界')
    p.speeds={};for i,n in ipairs(data.speed)do p.speeds[i]=trunc(f(n*128))end
    if not defer then M.refresh(p)end;return p
end
local function offsets(data,base,index)
    local q=assert(data.option_positions[base+index+1],'TH16子机位置表越界')
    return{x=trunc(f(q[1]*128)),y=trunc(f(q[2]*128))}
end
local function populate(p,list,count,layout,data,script)
    local base=count>0 and assert(layout[count])or 0
    for i=1,count do
        local o=list[i];o.offsets[0],o.offsets[1]=offsets(data,base,i-1),offsets(data,base+21,i-1)
        -- 原EXE季节分支保留了主子机相对指针：写主数组的preferred，再复制到季节current。
        -- 下一次update_options重新计算季节preferred；不能按上游C++的理想化写法改掉这次写入。
        local target=o.season and(p.main_options[i]or p.season_options[i-4])or o
        local rel=target.offsets[p.focused and 1 or 0];target.preferred={x=bit.tobit(p.fixed.x+rel.x),y=bit.tobit(p.fixed.y+rel.y)}
        o.current={x=target.preferred.x,y=target.preferred.y};event(p,'option_animation',o,script);o.active=2
    end
    for i=count+1,#list do list[i].active=0;event(p,'option_signal',list[i],1)end
    for _,o in ipairs(list)do o.jump=true end
end
function M.refresh(p)
    local count=trunc(p.power/p.power_unit);p.options_power_level=count
    if p.power>=p.maximum_power then for i=1,count do event(p,'option_glow',p.main_options[i],C.main_glow_scripts[p.character+1])end
    else for _,o in ipairs(p.main_options)do event(p,'option_glow_signal',o,1)end end
    if p.num_main_options~=count then
        populate(p,p.main_options,count,C.main_layouts[p.character+1],p.data,C.main_scripts[p.character+1]);p.num_main_options=count
    end
    if p.num_season_options~=p.season_level then
        populate(p,p.season_options,p.season_level,C.season_layouts[p.subseason+1],p.season_data,C.season_scripts[p.subseason+1]);p.num_season_options=p.season_level
    end
end
function M.quantize(p,x,y)
    p.fixed.x,p.fixed.y=trunc(f(x*128)),trunc(f(y*128));p.pos.x,p.pos.y=f(p.fixed.x/128),f(p.fixed.y/128)
    for _,o in ipairs(p.main_options)do o.jump=true end
end
function M.update_options(p,list)
    for i,o in ipairs(list)do if o.active~=0 then
        if bit.band(p.flags,2)==0 then
            local q=o.offsets[p.focused and 1 or 0];o.preferred={x=bit.tobit(q.x+p.fixed.x),y=bit.tobit(q.y+p.fixed.y)}
            if o.on_update then o.on_update(p.main_options[i])end
        else
            o.preferred={x=p.fixed.x,y=p.fixed.y}
            if p.stage_end_time>=30 then o.active=0;event(p,'option_signal',o,1);event(p,'option_glow_signal',o,1)end
        end
        if o.active~=0 then
            if o.jump then o.jump=false;o.current={x=o.preferred.x,y=o.preferred.y}
            elseif p.blend>=30 then
                local dx=trunc(bit.tobit(bit.tobit(o.preferred.x-o.current.x)*p.blend)/100)
                local dy=trunc(bit.tobit(bit.tobit(o.preferred.y-o.current.y)*p.blend)/100)
                if dx~=0 or dy~=0 then o.current={x=bit.tobit(o.current.x+dx),y=bit.tobit(o.current.y+dy)}else o.current={x=o.preferred.x,y=o.preferred.y}end
            end
            event(p,'option_place',o,{x=f(o.current.x/128),y=f(o.current.y/128),z=0})
        end
    end end
end
function M.move(p,input,scale)
    scale=f(scale);local direction=input.up and input.left and 5 or input.down and input.left and 7 or input.up and input.right and 6
      or input.down and input.right and 8 or input.down and 2 or input.up and 1 or input.left and 3 or input.right and 4 or 0
    p.direction=direction
    p.focused=assert(p.host.enemy_count)()~=0 and p.stage_time.current>=4 and input.slow==true
    if assert(p.host.enemy_count)()==0 or p.stage_time.current<4 then p.blend=30 end
    event(p,'focus',p.focused,bit.band(p.flags,16)~=0 and f(f(f(p.player_scale-1)*2)+1)or 1)
    local speed=p.speeds[(direction>=5 and 3 or 1)+(p.focused and 1 or 0)];local q=C.directions[direction+1]
    local vx=trunc(f(f(bit.tobit(bit.tobit(speed*q[1])-trunc(f(p.push_velocity.x*-128))))*p.multiplier))
    local vy=trunc(f(f(bit.tobit(bit.tobit(speed*q[2])-trunc(f(p.push_velocity.y*-128))))*p.multiplier))
    if p.touch_motion then
        local tx,ty=p.touch_motion(p.fixed.x,p.fixed.y,p.speeds[p.focused and 2 or 1]*p.multiplier,scale)
        if tx then
            vx,vy=trunc(tx+p.push_velocity.x*128*p.multiplier),trunc(ty+p.push_velocity.y*128*p.multiplier)
            direction=Touch.direction(tx,ty);p.direction=direction
        end
    end
    if vx<0 and p.attempted_velocity.x>=0 then event(p,'body_animation',1)end
    if vx>0 and p.attempted_velocity.x<=0 then event(p,'body_animation',3)
    elseif vx==0 and p.attempted_velocity.x<0 then event(p,'body_animation',2)end
    if vx==0 and p.attempted_velocity.x>0 then event(p,'body_animation',4)end
    p.attempted_velocity={x=vx,y=vy};p.movement.x,p.movement.y=f(vx*scale),f(vy*scale)
    if direction~=0 then p.remembered={x=p.movement.x,y=p.movement.y,z=p.movement.z}end
    p.fixed.x=math.max(-23552,math.min(23552,bit.tobit(p.fixed.x+trunc(p.movement.x))))
    p.fixed.y=math.max(4096,math.min(55296,bit.tobit(p.fixed.y+trunc(p.movement.y)))) -- 原EXE钳位为16；上游注释写32。
    p.pos.x,p.pos.y=f(p.fixed.x/128),f(p.fixed.y/128);event(p,'focus_place',p.pos)
    if bit.band(p.flags,2)~=0 then p.stage_end_time=bit.tobit(p.stage_end_time+1)end
    M.update_options(p,p.main_options);M.update_options(p,p.season_options)
    if p.stage_end_time>=30 then p.num_main_options,p.num_season_options=0,0 end
    if p.effect_time.current>0 then
        event(p,'timed_effect',p.pos);T.add(p.effect_time,-1,scale)
        if p.effect_time.current<=0 then event(p,'timed_effect_signal',1);T.reset(p.effect_time)end
    end
    return 0
end
return M
