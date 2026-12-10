local U=dofile('mod/GAME/original/pc98/th05_setup.lua');local B=dofile('mod/GAME/original/pc98/th05_boss.lua');local Mid=dofile('mod/GAME/original/pc98/th05_midboss.lua');local X=dofile('mod/GAME/original/pc98/th05_explosions.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
local function boss(n)local b=B.new();b.x,b.y,b.px,b.py,b.vx,b.vy,b.hp,b.sprite,b.phase,b.phase_frame,b.damage,b.mode,b.angle,b.phase_state,b.end_hp=100+n,200+n,300+n,400+n,500+n,600+n,-1000+n,101,102,1234,103,104,105,106,-2000+n;return b end
local function pack(b)return w(b.x,b.y,b.px,b.py,b.vx,b.vy,b.hp)..string.char(b.sprite,b.phase)..w(b.phase_frame)..string.char(b.damage,b.mode,b.angle,b.phase_state)..w(b.end_hp)end
local function exp(e)return string.char(e.alive,e.age)..w(e.x,e.y,e.rx,e.ry,e.dx,e.dy)..string.char(e.unused,e.angle)end
local case=0
for series=0,3 do for rank=0,3 do
    local mid=Mid.new();mid.x,mid.y,mid.px,mid.py,mid.vx,mid.vy,mid.frames_until,mid.hp,mid.sprite,mid.phase,mid.phase_frame,mid.damage,mid.angle=100+series,200+series,300+series,400+series,500+series,600+series,700,800,101,102,1234,103,104;mid.update_func,mid.render_func=0x56784567,0x6789
    local b,b2,x=boss(series),boss(series+1),X.new();for i=0,2 do local e=i<2 and x.small[i]or x.big;e.alive,e.age,e.x,e.y,e.rx,e.ry,e.dx,e.dy,e.unused,e.angle=1,i*13,i*601,i*811,i*1234,i*1529,i*71-100,i*83-90,i*31,i*47 end
    local c={rank=rank,boss_state={},boss_sprite_left=1,boss_sprite_right=2,boss_sprite_stay=3,boss_backdrop_colorfill=0x1234,stage_invalidate=0x2345,stage_render=0x3456,boss_update=0,boss_fg_render=0,boss_custombullets_render=0,boss_bg_render_func=0,boss_update_func=0,boss_fg_render_func=0,bb_boss_seg=0x4567,boss_hitbox_rx=400,boss_hitbox_ry=500,boss_phase_timed_out=0,std_update_done=0x8be5,overlay_boss_bgm_func=0x732a};for i=0,15 do c.boss_state[i]=(i*13+series*17)%256 end
    for stage=0,6 do
        case=case+1;local events={};local function out(kind,v)if kind=='dialog_animate'then events[#events+1]='D'else local tag=kind=='load_bfnt'and'f'or kind=='load_cdg'and'n'or'b';local name=type(v)=='table'and v.name or v;if kind=='load_cdg'then events[#events+1]='c'..w(v.slot)end;events[#events+1]=tag..string.char(#name)..name;if kind=='load_bb'then return 0x5000+case end end end
        U.stage(stage,mid,b,b2,c,x,out)
        local data=w(mid.x,mid.y,mid.px,mid.py,mid.vx,mid.vy,mid.frames_until,mid.hp)..string.char(mid.sprite,mid.phase)..w(mid.phase_frame)..string.char(mid.damage,mid.angle)..pack(b)..pack(b2)..exp(x.small[0])..exp(x.small[1])..exp(x.big)..w(c.boss_sprite_left,c.boss_sprite_right,c.boss_sprite_stay,c.boss_backdrop_colorfill,c.stage_invalidate,c.stage_render)..u32(mid.update_func)..w(mid.render_func)..u32(c.boss_update)..w(c.boss_fg_render,c.boss_custombullets_render,c.boss_bg_render_func)..u32(c.boss_update_func)..w(c.boss_fg_render_func);for i=0,15 do data=data..string.char(c.boss_state[i])end;data=data..w(c.bb_boss_seg,c.boss_hitbox_rx,c.boss_hitbox_ry)..string.char(c.boss_phase_timed_out)..table.concat(events);io.write(u32(#data),data)
        c.std_update,c.total_std_frames,c.bg_render_not_bombing,c.overlay1=0x8bec,65528,0x1111,0x2222
        for frame=0,31 do
            events={};c.scroll_speed,c.page_back=frame<10 and 3 or 0,frame%2;local done=U.std_update(c,out);data=w(c.std_update,c.total_std_frames,c.bg_render_not_bombing)..u32(c.boss_update)..w(c.boss_fg_render,c.overlay1)..string.char(done and 1 or 0)..table.concat(events);io.write(u32(#data),data)
        end
    end
end end
