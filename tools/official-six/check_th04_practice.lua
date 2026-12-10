-- 正式练习入口的原MAIN预推进及完整超时边界；实际Metal另由原生练习批次验证。
local F=dofile('mod/GAME/original/4/practice.lua')
local S=dofile('mod/GAME/original/pc98/th04_session.lua')
local W=dofile('mod/GAME/original/pc98/th04_world.lua')
local first,last=tonumber(arg[1])or 1,tonumber(arg[2])or #F.cases
local mode=arg[3]or'timeout';assert(mode=='timeout'or mode=='defeat')
io.stdout:setvbuf('line')
for index=first,last do
    local case=assert(F.cases[index]);local character=case.character or 0
    local s=S.new({character=character,shot_type=0,stage=case.rank==4 and 6 or 0,rank=case.rank,seed=17,consume_player_hits=false},{})
    F.prepare(s,case);assert(F.matches(s.world,case));local start=s.world.completed_frames;local ticks=0
    s.world.score.power=128
    while not F.finished(s)do
        local keys,slow=0,false
        if mode=='defeat'then
            local w=s.world;local b=case.role=='midboss'and w.midboss.actor or W.boss(w);local dx=b.x-w.movement.x
            local dy=math.min(5632,b.y+1536)-w.movement.y
            keys=32+(dx< -16 and 4 or dx>16 and 8 or 0)+(dy< -32 and 1 or dy>32 and 2 or 0);slow=math.abs(dx)<128
        end
        if s.dialog then keys=s.script.status=='release'and 0 or 32 end
        S.refresh(s,keys,slow);ticks=ticks+1
        assert(ticks<100000,'TH04选中练习未结束：'..case.id)
    end
    assert(s.world.completed_frames>start,'TH04练习没有实际推进');assert(not s.world.game_over)
    local _,reason=F.finished(s)
    if case.kind~='road'and not case.script_phase then assert(reason==mode,'TH04结束类型不符：'..case.id..'/'..mode..'/'..tostring(reason))end
    print('CASE',index,case.id,case.chapter,case.kind,case.boss or'-',case.phase or'-',case.group or'-',s.practice_preroll,s.world.completed_frames-start,ticks,mode,reason)
    S.stop(s);collectgarbage('collect')
end
print('PASS',first,last,#F.cases,mode)
