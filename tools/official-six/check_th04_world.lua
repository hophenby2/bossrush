local World=dofile('mod/GAME/original/pc98/th04_world.lua')
local Assets=dofile('mod/GAME/original/pc98/assets.lua')
local Q=dofile('tools/official-six/check_th04_world_wire.lua')
local bit=require('bit')
local ffi=require('ffi')
local assets=Assets.new(4)
if arg[1]=='--export'then
    for k in pairs(assets.source)do if k:match('^a1/')then local f=assert(io.open(arg[2]..'/'..k:sub(4),'wb'));f:write(Assets.read(assets,k));f:close()end end;return
end
local character,shot,rank,steps,seed=tonumber(arg[1]),tonumber(arg[2]),tonumber(arg[3]),tonumber(arg[4]),tonumber(arg[5])
local stage=rank==4 and 6 or 0
local function data(id)
    local name=string.format('ST%02d',id)
    return dofile('mod/GAME/original/4/a1/'..name:lower()..'_std.lua'),World.modules.background.new(Assets.read(assets,'a1/'..name..'.MAP'),Assets.read(assets,'a1/'..name..'.STD'))
end
local d,bg=data(stage);local w=World.new({character=character,shot_type=shot,rank=rank,stage=stage,turbo=true,seed=seed,consume_player_hits=false},d,bg)
local function hash(bytes)
    local h=2166136261;for i=1,#bytes do local x=bit.bxor(h,bytes:byte(i));h=(x*403+bit.lshift(x,24))%4294967296 end;return h
end
local function row(step)
    local b=World.boss(w);local a=w.midboss.actor
    local out={step,w.stage_id,w.frame,w.generator.state,w.generator.draws,w.random.cursor,w.random.samples,w.performance,w.movement.x,w.movement.y,w.life.invincibility,w.life.miss_time,w.life.respawn_time,w.life.hit,w.life.bombing,w.life.bomb_frame,w.score.power,w.score.remaining_lives,w.score.remaining_bombs,w.score.score_delta,w.scoreboard.frame_delta}
    for i=0,7 do out[#out+1]=w.scoreboard.digits[i]end
    for _,n in ipairs({w.background.scroll_line,w.background.display_line,w.background.fraction,w.background.speed,w.background.last_delta,w.bullets.graze,w.bullets.clear_time,w.bullets.zap_frame,w.shots.time,w.shots.reimu_cycle,w.shots.spark_cycle,w.sparks.ring_offset,w.drops.cycle,w.enemies.gone,w.enemies.killed_count,w.items.spawned})do out[#out+1]=n end
    for _,n in ipairs({w.boss_active and 1 or 0,b.x,b.y,b.vx,b.vy,b.hp,b.sprite,b.phase,b.phase_frame,b.end_hp,b.damage,b.mode,b.patterns_or_bonus,b.invincibility,b.palette_tone,a.active and 1 or 0,a.x,a.y,a.hp,a.phase,a.phase_frame,w.hp_previous.value})do out[#out+1]=n end
    out[#out+1]=step%16==0 and hash(Q.bytes(w))or 0
    out[#out+1]=step%16==0 and hash(ffi.string(w.text.codes,4000)..ffi.string(w.text.attributes,4000))or 0
    for i,n in ipairs(out)do out[i]=string.format('%.0f',n)end;print(table.concat(out,' '))
end
for step=0,steps do
    row(step);if step==steps or w.ending then break end
    if w.next_stage_requested then local nd,nb=data(w.stage_id+1);World.next_stage(w,nd,nb)end
    if w.dialog_pending then World.finish_dialog(w,{0,0,0})end
    if World.dialog_ready(w)then World.begin_boss_dialog(w);World.finish_dialog(w,{0,0,0})end
    local keys=32+(math.floor(step/240)%2==0 and 4 or 8)+((step==1024 or step==2048)and 16 or 0)
    local before=w.frame;local completed=World.update(w,keys,step%600>=300,false)
    if completed and not w.next_stage_requested and not w.background.streams_released then World.modules.background.update(w.background,w.life.scroll_active~=0)end
    assert(not w.game_over,'TH04探针跨过Game Over窗口')
end
