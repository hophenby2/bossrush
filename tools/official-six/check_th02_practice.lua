-- 正式练习模块的自然前置流程与选中攻击边界；实际原生入口另验。
local S=dofile('mod/GAME/original/pc98/th02_session.lua');local F=dofile('mod/GAME/original/2/practice.lua')
io.stdout:setvbuf('line');local total=0
for _,row in ipairs(F.cases)do if not arg[1]or row.id==tonumber(arg[1])or arg[1]=='--marisa'and row.stage==3 and row.phase==2 then
    local s=S.new({rank=row.rank,stage=row.rank==4 and 5 or 0,shot_type=tonumber(arg[2])or 0,seed=row.entry_seed or 12345,lives=3,bombs=3,start_lives=3,start_bombs=3,power=80,repair_unowned_lines=true,repair_bombs_last_frame=true},{hold_next_stage=true})
    local ticks=F.prepare(s,row);assert(F.matches(s,row));local start=s.world.completed_frames;local n=0
    while not F.finished(s)do
        s.world.player.invincibility=203;S.refresh(s,s.refreshes%16>=8 and 16 or 0);n=n+1
        assert(n<40000,'TH02选中阶段未退出：'..row.id)
    end
    local _,reason=F.finished(s);assert(n>0);if row.mid_row==0x660 then assert(n>48,'误把第一次道中头目退场当成第二次遭遇')end;total=total+s.world.completed_frames-start;S.rgba(s)
    print(row.id,row.stage,row.phase or'-',row.pattern or'-',ticks,n,s.world.completed_frames-start,reason)
    S.stop(s)
end end
print('TOTAL',total)
