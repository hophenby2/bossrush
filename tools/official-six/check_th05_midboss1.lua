local F=dofile('mod/GAME/original/pc98/th05_midboss.lua');local T=dofile('mod/GAME/original/pc98/th05_tune.lua');local M=dofile('mod/GAME/original/pc98/th05_math.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
local function template(t)return string.char(t.spawn_type,t.pattern)..w(t.x,t.y)..string.char(t.group,t.special_motion,t.spread,t.spread_delta,t.stack,t.stack_delta,t.angle,t.speed)end
local stage=tonumber(arg[1])or 1;local duration=({2048,2560,3072,4096,3072,[7]=4096})[stage]
for rank=(stage==7 and 4 or 0),(stage==7 and 4 or stage>=3 and 3 or 4)do for mode=0,3 do
    local m=F.new();m.x,m.y,m.px,m.py,m.vx,m.vy,m.frames_until,m.hp,m.sprite,m.phase,m.phase_frame,m.damage,m.angle=3072,1536,100,200,300,-7,2500,1000,204,77,1234,255,64;m.render_func,m.update_func=0x2cd1,0x2527092b
    local c={null_near=0x192e,null_far=0x1ae11930,midboss_invalidate_func=0x5bad,midboss_active=0,score_delta=4294901760,pointnum_times_2=1,boss_phase_timed_out=1,shake_time=0,homing_x=-15984,homing_y=-15984,boss_angle=81,bullet_zap=0,against_boss=0,shot_box_x=0,shot_box_y=0,shot_box_rx=0,shot_box_ry=0,rank=rank,playperf=38,bullet_template={spawn_type=17,pattern=48,x=100,y=-100,group=7,special_motion=255,spread=7,spread_delta=3,stack=4,stack_delta=2,angle=253,speed=42}}
    c.boss_state={};for i=0,15 do c.boss_state[i]=(i*13+mode)%256 end;c.orbit_center_x,c.orbit_center_y,c.transition_center_x,c.bullet_clear_time=0,0,0,0
    c.gather_template={x=100,y=-100,vx=-1,vy=2,radius=1024,ring_points=16,color=7,angle_delta=2}
    c.pattern5,c.patternx,c.special_parameter,c.special_angle=0,0x1234,7,13
    if stage==2 then m.y,m.vx,m.vy,m.sprite,m.render_func,m.update_func=-1024,0,8,202,0x2d91,0x25270b7b end
    if stage==3 then m.y,m.vx,m.vy,m.sprite,m.render_func,m.update_func=-1024,0,8,208,0x82f6,0x25276a92 end
    if stage==4 then m.y,m.vx,m.vy,m.sprite,m.render_func,m.update_func=-1024,0,8,208,0x2e18,0x25270f9f end
    if stage==5 then m.y,m.vx,m.vy,m.sprite,m.render_func,m.update_func=-1024,0,8,212,0x2f7f,0x25271682 end
    if stage==7 then m.y,m.vx,m.vy,m.sprite,m.render_func,m.update_func=-1024,0,0,221,0x2f1a,0x25271346 end
    F.reset(m,c);m.hp=({1000,1400,1400,1100,1550,[7]=3000})[stage];F.activate(m,2499,c);F.activate(m,2500,c)
    local bytes={};for i=0,255 do bytes[i+1]=(i*73+19)%256 end;local random=M.random(bytes,254)
    for frame=0,duration-1 do
        local events={};local function out(kind,v)
            if kind=='sound'then events[#events+1]='e'..w(v)
            elseif kind=='bullet'then events[#events+1]='b'..string.char(v.slot)..template(v.template)..string.char(c.special_parameter,c.special_angle)
            elseif kind=='pointnum'then events[#events+1]='n'..w(v.x,v.y,v.points)
            elseif kind=='item'then events[#events+1]='i'..w(v.x,v.y,v.type)
            elseif kind=='sparks_circle'then events[#events+1]='s'..w(v.x,v.y,v.radius,v.count)
            elseif kind=='hud_hp'then events[#events+1]='h'..w(v.current,v.maximum)
            elseif kind=='gather_3stack'then events[#events+1]='g'..w(v.frame,v.first,v.other)
            elseif kind=='midboss_sprite'then events[#events+1]=(v.white and'w'or'r')..w(v.left,v.top,v.pattern)end
        end
        local host={tune=function(t)T.apply(t,rank,c.playperf)end,shots_hittest=function(ctx)
            local damage=({0,3,256,512+frame%37})[mode+1]
            events[#events+1]='q'..string.char(ctx.against_boss)..w(ctx.shot_box_x,ctx.shot_box_y,ctx.shot_box_rx,ctx.shot_box_ry,damage);return damage
        end}
        c.scroll_active,c.scroll_line,c.frame_mod16,c.frame_mod8,c.frame_mod4=math.floor(frame/71)%2,frame%400,frame%16,frame%8,frame%4
        c.player_x,c.player_y=frame*29%6144,frame*37%5888
        c.frame_mod2=frame%2
        c.page_back=frame%2
        if m.update~=c.null_far then F['update'..stage](m,c,random,host,out)end
        if frame%4==0 and m.render~=c.null_near then F['render'..stage](m,c,out)end
        local width,height=91,73;if m.invalidate~=c.null_near then width,height=F.invalidate(m,function(v)events[#events+1]='t'..w(v.x,v.y,v.width,v.height)end)end
        local data=w(m.x,m.y,m.px,m.py,m.vx,m.vy,m.frames_until,m.hp)..string.char(m.sprite,m.phase)..w(m.phase_frame)..string.char(m.damage,m.angle)..w(m.invalidate)..u32(m.update)..w(m.render,m.render_func)..u32(m.update_func)..string.char(m.defeat_angle,c.midboss_active,c.pointnum_times_2,c.boss_phase_timed_out,c.boss_angle,c.bullet_zap,c.against_boss)..w(c.shake_time,c.homing_x,c.homing_y,c.shot_box_x,c.shot_box_y,c.shot_box_rx,c.shot_box_ry,random.cursor,width,height)..u32(c.score_delta)..template(c.bullet_template)..table.concat(events)
        data=data..w(c.orbit_center_x,c.orbit_center_y,c.transition_center_x)..string.char(c.bullet_clear_time);for i=0,15 do data=data..string.char(c.boss_state[i])end
        local g=c.gather_template;data=data..w(g.x,g.y,g.vx,g.vy,g.radius,g.ring_points)..string.char(g.color,g.angle_delta)
        data=data..w(c.pattern5,c.patternx)..string.char(c.special_parameter,c.special_angle)
        io.write(u32(#data),data)
    end
end end
