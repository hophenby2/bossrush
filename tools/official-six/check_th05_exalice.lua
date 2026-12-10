local name='exalice';local S=dofile('mod/GAME/original/pc98/th05_'..name..'.lua');local B=dofile('mod/GAME/original/pc98/th05_boss.lua');local L=dofile('mod/GAME/original/pc98/th05_lasers.lua');local M=dofile('mod/GAME/original/pc98/th05_math.lua');local T=dofile('mod/GAME/original/pc98/th05_tune.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
local function laser(l)return string.char(l.flag,l.color)..w(l.x,l.y,l.start,l.finish)..string.char(l.angle,l.width)..w(l.speed,l.age,l.active_age,l.shrink_age)..string.char(l.target_width,unpack(l.padding))end
local function template(t)return string.char(t.spawn_type,t.pattern)..w(t.x,t.y)..string.char(t.group,t.special_motion,t.spread,t.spread_delta,t.stack,t.stack_delta,t.angle,t.speed)end
local pattern_addresses={0,18035,18121,18277,18595,18770,18877,18981,19218,19328,19522,19665,19774};local C=dofile('mod/GAME/original/pc98/th05_cheetos.lua')
for rank=4,4 do for mode=0,5 do
    local m=B.new();m.x,m.y,m.px,m.py,m.sprite=1536,1024,100,200,180;local p={power=128,invincibility=64};local digits={};for i=0,7 do digits[i]=i end
    local c={rank=rank,playperf=38,boss_state={},sara_pattern=0,sara_bg_func=0x5c07,lasers=L.new(),boss_sprite_left=186,boss_sprite_right=184,boss_sprite_stay=180,boss_clamp={left=512,right=5632,top=384,bottom=2048},next_y_direction=0,player_hit=0,against_boss=0,shot_box_x=0,shot_box_y=0,shot_box_rx=0,shot_box_ry=0,boss_hitbox_rx=384,boss_hitbox_ry=384,boss_phase_timed_out=1,bullet_clear_time=0,score_delta=4294836224,pointnum_times_2=1,bullet_zap=0,homing_x=123,homing_y=456,shake_x=0,shake_y=0,bg_bombing_func=0x1234,tiles_render_all=0x0ddc,slowdown=1,bombing_disabled=0,boss_fg_render=0xabcd,null_near=0x192e,palette_tone=100,palette_changed=0,stage_id=0,stage_graze=30000,resident={stage=0,graze=65530,stage_score={}},overlay1=0x1234,overlay_stage_leave_func=0x7020,quit=0,special_parameter=7,special_angle=13,bullet_template={spawn_type=17,pattern=48,x=100,y=-100,group=7,special_motion=255,spread=7,spread_delta=3,stack=4,stack_delta=2,angle=253,speed=42},gather_template={x=100,y=-100,vx=-1,vy=2,radius=1024,ring_points=16,color=7,angle_delta=2}}
    for i=0,15 do c.boss_state[i]=i*13%256 end;for j=0,5 do local row={};c.resident.stage_score[j]=row;for i=0,7 do row[i]=(j*17+i*3)%256 end end
    c.exalice_bg_func=0x6856;c.stage_id=6;c.cheetos=C.new();c.custom=c.cheetos.entities;c.firewaves={[0]={alive=0,right=0,bottom=0,amp=0},[1]={alive=0,right=0,bottom=0,amp=0}};c.exalice_aim_x,c.exalice_aim_y,c.exalice_bomb_invincibility,c.exalice_backdrop,c.exalice_pattern=0,0,0,0,0;c.palette0={r=3,g=10,b=17};c.exalice_laser_slot,c.exalice_sweep_x,c.pellet_bottom_color,c.bullet_zap_drop_point_items=0,3072,9,0;c.boss_custombullets_render=0xabcd;c.exalice_custom_render_func=0x6d69;for i=0,15 do c.boss_state[i]=0 end
    local bytes={};for i=1,256 do bytes[i]=0 end;local random=M.random(bytes);local state={seed=0x12345678+rank*41+mode*907};M.refill(random,state)
    for frame=0,65000-1 do
        local events={};local function gather(g)return w(g.x,g.y,g.vx,g.vy,g.radius,g.ring_points)..string.char(g.color,g.angle_delta)end
        local function out(kind,v)
            if kind=='sound'then events[#events+1]='e'..w(v)
            elseif kind=='bullet'then events[#events+1]='b'..string.char(v.slot)..template(v.template)..string.char(c.special_parameter,c.special_angle)
            elseif kind=='pointnum'then events[#events+1]='n'..w(v.x,v.y,v.points)
            elseif kind=='item'then events[#events+1]='i'..w(v.x,v.y,v.type)
            elseif kind=='gather_only'then events[#events+1]='o'..gather(c.gather_template)
            elseif kind=='gather_3stack'then events[#events+1]='g'..w(v.frame,v.first,v.other)..gather(c.gather_template)
            elseif kind=='hud_hp'then events[#events+1]='h'..w(v.current,v.maximum)
            elseif kind=='boss_sprite'then events[#events+1]=(v.large and'l'or v.white and'w'or'r')..w(v.left,v.top,v.pattern)
            elseif kind=='convert_tiny'then events[#events+1]='t'..w(v)
            elseif kind=='dialog_load'then events[#events+1]='D'..v..'\0'
            elseif kind=='explosion2_small'then events[#events+1]='S'..w(v)
            elseif kind=='explosion2_big'then events[#events+1]='Z'..w(v)
            elseif kind=='cheeto_sprite'then events[#events+1]='c'..w(v.left,v.top,v.sprite)
            elseif kind=='firewave_box'then events[#events+1]='B'..w(v.left_byte,v.top,v.right_byte,v.bottom)
            elseif kind=='firewave_sprite'then events[#events+1]='W'..w(v.left,v.top,v.pattern)
            elseif kind=='grcg_color'then events[#events+1]='C'..string.char(v)
            elseif kind=='laser_circle'then events[#events+1]='F'..w(v.x,v.y,v.radius)
            elseif kind=='laser_line'then events[#events+1]='L'..w(v.x1,v.y1,v.x2,v.y2)
            elseif kind=='laser_polygon'then local data='P'..w(#v);for _,p in ipairs(v)do data=data..w(p.x,p.y)end;events[#events+1]=data
            else events[#events+1]=({explosion_small='s',explosion_big='z',dialog_animate='d',stage_clear_bonus='c',stage_allclear_bonus='a',end_game='G',end_extra='x',kaja_interrupt='k',frame_delay='f',explosions_small_update='u',explosions_big_update='v'})[kind]..w(v)end
        end
        c.frame=frame;c.bombing=(mode==4 and frame%512<64 or mode==5 and frame%1024<256)and 1 or 0;c.bullet_clear_time=math.max(0,c.bullet_clear_time-1);c.frame_mod2,c.frame_mod4,c.frame_mod8,c.frame_mod16=frame%2,frame%4,frame%8,frame%16;c.player_x,c.player_y=frame*29%6144,frame*37%5888;c.player_hit=0;c.lasers.player_hit=0
        local host={tune=function(t)T.apply(t,rank,c.playperf)end,shots_hittest=function(ctx)local damage=({0,7,256,512+frame%37,7,7})[mode+1];events[#events+1]='q'..string.char(ctx.against_boss)..w(ctx.shot_box_x,ctx.shot_box_y,ctx.shot_box_rx,ctx.shot_box_ry,damage);return damage end}
        if c.quit==0 then L.update(c.lasers,{clear_time=c.bullet_clear_time,zap_frame=c.bullet_zap,player_x=c.player_x,player_y=c.player_y},out);c.player_hit=c.lasers.player_hit;S.update(m,p,c,digits,random,host,out);if frame%4==0 then S.render(m,c,out)end;L.render(c.lasers,c,out);if c.boss_custombullets_render==c.exalice_custom_render_func then S.custom_render(c,out)end end
        local resident=ffi.new('uint8_t[128]');resident[19]=c.resident.stage;resident[58],resident[59]=c.resident.graze%256,math.floor(c.resident.graze/256);for j=0,5 do for i=0,7 do resident[76+j*8+i]=c.resident.stage_score[j][i]end end
        local data=w(m.x,m.y,m.px,m.py,m.vx,m.vy,m.hp)..string.char(m.sprite,m.phase)..w(m.phase_frame)..string.char(m.damage,m.mode,m.angle,m.phase_state)..w(m.end_hp)..string.char(c.player_hit,c.against_boss)..w(c.shot_box_x,c.shot_box_y,c.shot_box_rx,c.shot_box_ry)..string.char(c.boss_phase_timed_out,c.bullet_clear_time,c.pointnum_times_2,c.bullet_zap,p.invincibility,c.bombing_disabled,c.palette_changed,c.quit)..w(c.homing_x,c.homing_y,c.shake_x,c.shake_y,c.bg_bombing_func,c.slowdown,c.boss_fg_render,c.palette_tone,c.overlay1,random.cursor,0)..u32(c.score_delta)..ffi.string(resident,128)..string.char(c.next_y_direction)..gather(c.gather_template)..template(c.bullet_template)
        for i=0,15 do data=data..string.char(c.boss_state[i])end;for i=0,31 do data=data..laser(c.lasers.entities[i])end;data=data..laser(c.lasers.template)..w(c.lasers.draw_x,c.lasers.draw_y,c.lasers.endpoint_x,c.lasers.endpoint_y)..string.char(c.special_parameter,c.special_angle)
        for i=0,63 do local e=c.custom[i];data=data..string.char(e.flag,e.angle)..w(e.x,e.y,e.px,e.py,e.vx,e.vy,e.val1,e.val2,e.sprite,e.val3,e.damage)..string.char(e.speed,e.padding)end
        for i=0,7 do local t=c.cheetos.trails[i];data=data..string.char(t.flag,t.color);for j=0,15 do local n=t.nodes[j];data=data..w(n.x,n.y)end;for j=0,15 do data=data..string.char(t.nodes[j].sprite)end end
        data=data..w(c.exalice_aim_x,c.exalice_aim_y)..string.char(c.exalice_bomb_invincibility,0);for i=0,1 do local f=c.firewaves[i];data=data..string.char(f.alive,f.right)..w(f.bottom,f.amp)end;data=data..w(c.exalice_backdrop,pattern_addresses[c.exalice_pattern+1]);for i=0,47 do data=data..string.char(i==0 and c.palette0.r or i==1 and c.palette0.g or i==2 and c.palette0.b or(i*7+3)%256)end;data=data..w(c.exalice_laser_slot,c.exalice_sweep_x,c.pellet_bottom_color)..string.char(c.bullet_zap_drop_point_items)..w(c.boss_custombullets_render,c.boss_clamp.left,c.boss_clamp.right,c.boss_clamp.top,c.boss_clamp.bottom,c.boss_sprite_left,c.boss_sprite_right,c.boss_sprite_stay)..table.concat(events)
        io.write(u32(#data),data)
    end
end end
