-- TH12 固定点移动与八槽子机；4364F0、4385B0、SessionReferencesInitialization。
-- 动画资源通过事件绑定，移动规则独立于宿主和其他作品。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local tables=dofile('mod/GAME/original/12/players.lua').tables
local constants=dofile('mod/GAME/original/12/player_constants.lua')
local Touch=dofile('mod/GAME/original/native_touch.lua')
local f=V.f32
local M={}
local function trunc(v)return v<0 and math.ceil(v)or math.floor(v)end
local function event(p,name,...)return assert(p.host.event,'TH12 自机事件未接入')(name,p,...)end
local function offset(p,address,index)
    local q=assert(p.data.option_positions[(address-p.data.option_position_base)/8+index+1],'TH12 子机位置表越界')
    return{trunc(q[1]*128),trunc(q[2]*128)}
end
function M.new(selection,power,host,defer_refresh)
    assert(selection>=0 and selection<6 and selection==math.floor(selection),'TH12 机体编号越界')
    local character=math.floor(selection/2);local name=string.format('pl%02d%s',character,string.char(97+selection%2))
    local data=assert(tables[name]);local p={selection=selection,character=character,data=data,host=assert(host),
        archive=string.format('pl%02d',character),x=0,y=400,fixed_x=0,fixed_y=51200,
        previous_x=0,previous_y=0,direction=0,focused=false,movement={0,0},remembered={0,0},
        multiplier=1,blend=30,angle=0,options={},option_count=0,power=power,power_unit=100,
        maximum_power=data.power_levels*100,half_size=constants.hitbox[character+1]*.5,
        controls_enabled=true,secondary_time=0,retract=false,retract_time=0}
    assert(power>=0 and power<=p.maximum_power,'TH12 初始火力越界')
    p.speeds={};for i,n in ipairs(data.speed)do p.speeds[i]=trunc(n*128)end
    for i=1,8 do p.options[i]={index=i-1,active=0,x=0,y=0,position={0,0},offsets={},angle=0,refresh=false}end
    if not defer_refresh then M.refresh(p)end;return p
end
function M.refresh(p)
    local count=math.floor(p.power/100)
    if p.power>=p.maximum_power then
        for i=1,count do event(p,'option_glow',p.options[i],({21,22,13,14,17,18})[p.selection+1])end
    else for i=1,8 do event(p,'option_glow_signal',p.options[i],1)end end
    if p.option_count==0 then p.angle=V.normalize(0)end
    if count==p.option_count then return end
    local base=count>0 and assert(constants.layouts[p.selection][count])or 0
    for i=1,count do
        local o=p.options[i];o.offsets[0],o.offsets[1]=offset(p,0x28,base+i-1),offset(p,0x78,base+i-1)
        local q=o.offsets[p.focused and 1 or 0]
        o.position={bit.tobit(p.fixed_x+q[1]),bit.tobit(p.fixed_y+q[2])};o.x,o.y=o.position[1],o.position[2]
        o.active=2;event(p,'option_animation',o,({18,19,11,12,15,16})[p.selection+1])
    end
    for i=count+1,8 do local o=p.options[i];o.active=0;event(p,'option_signal',o,1)end
    p.option_count=count;for _,o in ipairs(p.options)do o.refresh=true end
end
function M.quantize(p,x,y)
    p.fixed_x,p.fixed_y=trunc(x*128),trunc(y*128);p.x,p.y=f(p.fixed_x/128),f(p.fixed_y/128)
    for _,o in ipairs(p.options)do o.refresh=true end
end
function M.move(p,input,scale)
    scale=f(scale or 1)
    local direction=input.up and input.left and 5 or input.down and input.left and 7 or input.up and input.right and 6
        or input.down and input.right and 8 or input.down and 2 or input.up and 1 or input.left and 3 or input.right and 4 or 0
    p.direction=direction
    local focused=p.controls_enabled and p.secondary_time>=4 and input.slow==true
    if not p.controls_enabled or p.secondary_time<4 then p.blend=30 end
    if focused~=p.focused then event(p,'focus',focused)end;p.focused=focused
    local speed=p.speeds[(direction>=5 and 3 or 1)+(focused and 1 or 0)]
    local q=constants.movement[direction];local multiplier=f(p.multiplier)
    local dx,dy=trunc(bit.tobit(speed*q[1])*multiplier),trunc(bit.tobit(speed*q[2])*multiplier)
    if p.touch_motion then
        local tx,ty=p.touch_motion(p.fixed_x,p.fixed_y,p.speeds[focused and 2 or 1]*multiplier,scale)
        if tx then dx,dy=trunc(tx),trunc(ty);direction=Touch.direction(dx,dy);p.direction=direction end
    end
    local script
    if dx<0 and p.previous_x>=0 then script=1 elseif dx>0 and p.previous_x<=0 then script=3
    elseif dx==0 and p.previous_x<0 then script=2 elseif dx==0 and p.previous_x>0 then script=4 end
    if script then event(p,'body_animation',script)end
    p.previous_x,p.previous_y=dx,dy;p.movement={f(dx*scale),f(dy*scale)}
    if direction~=0 then p.remembered={unpack(p.movement)}end
    p.fixed_x=math.max(-0x5c00,math.min(0x5c00,bit.tobit(p.fixed_x+trunc(p.movement[1]))))
    p.fixed_y=math.max(0x1000,math.min(0xd800,bit.tobit(p.fixed_y+trunc(p.movement[2]))))
    p.x,p.y=f(p.fixed_x/128),f(p.fixed_y/128)
    if p.retract then p.retract_time=p.retract_time+1 end
    for _,o in ipairs(p.options)do if o.active~=0 then
        if p.retract then
            o.position={p.fixed_x,p.fixed_y}
            if p.retract_time>=30 then o.active=0;event(p,'option_signal',o,1);event(p,'option_glow_signal',o,1);p.option_count=0 end
        else
            local offset=o.offsets[focused and 1 or 0];o.position={bit.tobit(p.fixed_x+offset[1]),bit.tobit(p.fixed_y+offset[2])}
        end
        if o.active~=0 then
            assert(not o.update,'TH12 非零子机回调尚未接入')
            if o.refresh then o.x,o.y,o.refresh=o.position[1],o.position[2],false
            elseif p.blend>=30 then
                local mx=trunc(bit.tobit(bit.tobit(o.position[1]-o.x)*p.blend)/100)
                local my=trunc(bit.tobit(bit.tobit(o.position[2]-o.y)*p.blend)/100)
                if mx~=0 or my~=0 then o.x,o.y=bit.tobit(o.x+mx),bit.tobit(o.y+my)else o.x,o.y=o.position[1],o.position[2]end
            end
        end
    end end
end
return M
