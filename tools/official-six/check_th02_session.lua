-- 包内原素材、全部绘制/对话/奖金的连续会话。该脚本仍是CPU检查，原生检查另行运行。
local S=dofile('mod/GAME/original/pc98/th02_session.lua');local ffi=require('ffi')
io.stdout:setvbuf('line');local total,refreshes,images=0,0,0
local only_kind=arg[1]and tonumber(arg[1]);local only_stage=arg[2]and tonumber(arg[2]);local started=os.clock()
for kind=only_kind or 0,only_kind or 2 do local previous
    for stage=only_stage or 0,only_stage or 5 do
        local s
        if previous and stage>=1 and stage<=4 then s=previous;S.next_stage(s)
        else s=S.new({rank=stage==5 and 4 or 3,stage=stage,shot_type=kind,seed=12345,lives=3,bombs=3,start_lives=3,start_bombs=3,power=80,repair_unowned_lines=true,repair_bombs_last_frame=true},{hold_next_stage=true})end
        previous=s;local w=s.world;local begin=w.completed_frames;local begin_refresh=s.refreshes;local loops=0
        while not(s.complete or w.next_stage_requested)do
            w.player.invincibility=200;S.refresh(s,s.refreshes%16>=8 and 16 or 0);loops=loops+1
            if loops%600==0 then local pixels=S.rgba(s);assert(ffi.sizeof(pixels)==640*400*4);images=images+1 end
            assert(loops<300000,'TH02会话未退出：'..kind..'/'..stage)
        end
        assert(not w.game_over and w.player.total_misses==0,'TH02诊断保命失败')
        assert(stage<4 and w.next_stage_requested or stage>=4 and w.completed,'TH02关卡未正确结束')
        S.rgba(s);images=images+1;total=total+w.completed_frames-begin;refreshes=refreshes+s.refreshes-begin_refresh
        print('STAGE',kind,stage,w.completed_frames-begin,s.refreshes-begin_refresh,w.score.score,s.audio_count,w.random.cursor,s.result or'next')
    end
end
print('TOTAL',total,refreshes,images,os.clock()-started)
