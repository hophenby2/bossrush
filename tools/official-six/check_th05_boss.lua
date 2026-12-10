local B=dofile('mod/GAME/original/pc98/th05_boss.lua');local M=dofile('mod/GAME/original/pc98/th05_math.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
for stage=0,6 do for variant=0,1 do
    local m=B.new();m.x,m.y,m.px,m.py,m.vx,m.vy,m.hp,m.sprite,m.phase,m.phase_frame,m.damage,m.mode,m.angle,m.phase_state,m.end_hp=3072,1536,100,200,3,-7,1000,180,3,1234,255,1,64,99,700
    local p={power=127+variant,invincibility=64};local digits={};for i=0,7 do digits[i]=(i+stage)%10 end
    local c={player_hit=0,against_boss=0,shot_box_x=0,shot_box_y=0,shot_box_rx=0,shot_box_ry=0,boss_hitbox_rx=384,boss_hitbox_ry=256,boss_phase_timed_out=0,bullet_clear_time=0,score_delta=4294836224,pointnum_times_2=1,bullet_zap=0,homing_x=123,homing_y=456,shake_x=0,shake_y=0,bg_bombing_func=0x1234,tiles_render_all=0x0ddc,slowdown=1,bombing_disabled=0,boss_fg_render=0xabcd,null_near=0x192e,palette_tone=100,palette_changed=0,stage_id=stage,stage_graze=30000+stage*1000,resident={stage=254,graze=65530,stage_score={}},overlay1=0x1234,overlay_stage_leave_func=0x7020,quit=0}
    for j=0,5 do local row={};c.resident.stage_score[j]=row;for i=0,7 do row[i]=(j*17+i*3)%256 end end
    local bytes={};for i=0,255 do bytes[i+1]=(i*73+19)%256 end;local random=M.random(bytes,254)
    for frame=0,767 do
        local events={};local function out(kind,v)
            if kind=='sound'then events[#events+1]='e'..w(v)
            elseif kind=='pointnum'then events[#events+1]='n'..w(v.x,v.y,v.points)
            elseif kind=='item'then events[#events+1]='i'..w(v.x,v.y,v.type)
            else events[#events+1]=({explosion_small='s',explosion_big='b',dialog_animate='d',stage_clear_bonus='c',stage_allclear_bonus='a',end_game='g',end_extra='x',kaja_interrupt='k',frame_delay='f'})[kind]..w(v)end
        end
        c.frame_mod2,c.frame_mod4=frame%2,frame%4;c.player_x,c.player_y=M.word(m.x+({-257,-256,0,256,257})[frame%5+1]),M.word(m.y+({-257,-256,0,256,257})[math.floor(frame/5)%5+1]);c.player_hit=0
        local host={shots_hittest=function(ctx)local damage=({0,3,256,512+frame%37})[frame%4+1];events[#events+1]='q'..string.char(ctx.against_boss)..w(ctx.shot_box_x,ctx.shot_box_y,ctx.shot_box_rx,ctx.shot_box_ry,damage);return damage end};local hit=0
        if frame<64 then
            if frame%2==0 then hit=B.hittest(m,c,host,out)and 1 or 0 else B.hittest_invincible(m,c,host,out)end
            if frame%11==0 then c.boss_phase_timed_out=frame%2;B.phase_next(m,p,c,({-1,0,1,2,3,4})[math.floor(frame/11)%6+1],500-frame*3,random,out)end
            if frame==63 then m.phase,m.phase_frame,m.phase_state=253,0,variant end
        elseif c.quit==0 then m.phase_frame=M.word(m.phase_frame+1);B.defeat_update(m,p,c,35,digits,random,out)end
        local resident=ffi.new('uint8_t[128]');resident[19]=c.resident.stage;resident[58],resident[59]=c.resident.graze%256,math.floor(c.resident.graze/256)
        for j=0,5 do for i=0,7 do resident[76+j*8+i]=c.resident.stage_score[j][i]end end
        local data=w(m.x,m.y,m.px,m.py,m.vx,m.vy,m.hp)..string.char(m.sprite,m.phase)..w(m.phase_frame)..string.char(m.damage,m.mode,m.angle,m.phase_state)..w(m.end_hp)..string.char(c.player_hit,c.against_boss)..w(c.shot_box_x,c.shot_box_y,c.shot_box_rx,c.shot_box_ry)..string.char(c.boss_phase_timed_out,c.bullet_clear_time,c.pointnum_times_2,c.bullet_zap,p.invincibility,c.bombing_disabled,c.palette_changed,c.quit)..w(c.homing_x,c.homing_y,c.shake_x,c.shake_y,c.bg_bombing_func,c.slowdown,c.boss_fg_render,c.palette_tone,c.overlay1,random.cursor,hit)..u32(c.score_delta)..ffi.string(resident,128)..table.concat(events)
        io.write(u32(#data),data)
    end
end end
