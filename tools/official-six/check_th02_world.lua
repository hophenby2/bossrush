-- 集成池功能检查：明确隔离显示、对话、结算；不作为原生或像素对照。
local W=dofile('mod/GAME/original/pc98/th02_world.lua');local requests=0;local frames=0;local waits=0;local road_only=arg[1]=='--road-no-damage';local continuous=arg[1]=='--continuous'
local services={request=function()requests=requests+1 end,stage_begin=function()end,stage_ready=function()end,overlay_update=function()end,tile_row=function()end,page_flip=function()end,
    dialog=function()end,fade=function()end,stage_bonus=function()end,draw_player=function()end,key_delay=function()end,overlay_leave=function()end,save_clear=function()end,game_clear=function()end}
if road_only then services.sample_damage=function()return 0 end end
io.stdout:setvbuf('line')
for kind=0,2 do local previous;for stage=0,5 do
    local w
    if continuous and stage>=1 and stage<=4 then w=previous;W.next_stage(w)else w=W.new({rank=stage==5 and 4 or 3,stage=stage,shot_type=kind,seed=12345,lives=2,bombs=3,start_bombs=3,power=80,repair_unowned_lines=true,repair_bombs_last_frame=true,reduce_effects=true},services)end
    previous=w;local frame_start=w.completed_frames;local steps=0
    while not(w.completed or w.game_over or w.next_stage_requested or road_only and w.boss_active)do
        -- 诊断自机保命，不改变敌机/弹池/命中或原攻击参数。无伤道中另直接关闭伤害服务。
        w.player.invincibility=200;W.step(w,road_only and 0 or 16);steps=steps+1
        if w.last_yield=='wait'then waits=waits+1 end;assert(steps<180000,'TH02原阶段未退出：'..stage)
    end
    assert(not w.game_over and w.player.total_misses==0,'诊断保命未生效')
    assert(w.boss_active,'原地图未进入Boss')
    if not road_only then assert(stage<4 and w.next_stage_requested and w.context.stage_id==stage+1 or stage>=4 and w.completed,'原Boss未结束')end
    frames=frames+w.completed_frames-frame_start
    print(kind,stage,steps,w.completed_frames-frame_start,w.score.score,w.common.sigma_frame,w.random.cursor,w.random.samples,w.clock.rows,w.clock.map_row,w.enemies.line_cursor,w.assets.cursor,w.player.hit,w.stage.data.unowned_lines)
end end
print('TOTAL',frames,waits,requests)
