-- TH05 bomb_body/runtime.inl、long_bomb_control.inl及四机体控制；各特效绘制由原绘制服务接入。
local Perf=dofile('mod/GAME/original/pc98/th05_playperf.lua');local B={}
function B.new()return{active=0,frame=0,disabled=0}end
function B.reset(b,c)b.active=0;c.bg_bombing=c.null_near end
function B.start(b,p,c,out)
    if b.active~=0 or p.bombs==0 or b.disabled~=0 then return false end
    if p.miss_time~=0 then
        if p.miss_time<=32 then return false end
        p.miss_time,p.hit,p.respawn_time=0,0,0
    end
    p.bombs=p.bombs-1;out('hud_bombs',p.bombs);b.active,b.frame=1,0
    p.invincibility=assert(({192,160,144,224})[c.character+1],'TH05 Bomb机体无效')
    c.bullet_clear_time=({192,128,96,192})[c.character+1];c.bg_bombing=c.bg_bombing_func;out('sound',13)
    c.items_pull_to_player=1;c.resident.bombs_used=(c.resident.bombs_used+1)%256;c.playperf=Perf.lower(c.playperf,1,c.playperf_min)
    return true
end
function B.bb_put(c,cel,out)c.tiles_bb_seg=c.bb_playchar_seg;out('bb_put',cel)end
function B.dream_decay(b,c,out)
    if b.frame%2~=0 or c.boss_phase~=0 and b.frame%4==0 then return end
    if c.dream>1 then c.dream=c.dream-1 end;out('hud_dream',c.dream)
end
function B.update(b,c,out)
    assert(type(out)=='function','TH05 Bomb控制请求服务缺失')
    local frame=b.frame;local character=c.character;assert(character>=0 and character<=3,'TH05 Bomb机体无效')
    local long=character==0 or character==3
    local fade=character==0 and 128 or character==3 and 160 or character==1 and 80 or 64
    local finish=long and fade+32 or fade+16;local scroll=character==3 and 161 or fade+2
    if long and frame<32 then c.tiles_bb_color=15;B.bb_put(c,math.floor(frame/2),out)
    elseif frame<fade then
        if frame==(long and 32 or 2)then c.scroll_active=0;out('graph_scroll',0);c.bg_bombing=c.null_near end
        out('bomb_draw',{character=character,frame=frame});B.dream_decay(b,c,out)
    else
        if frame==fade then
            out('sound',15);if c.stage_id~=5 then c.scroll_active=1 end;c.items_pull_to_player=0
        end
        if frame<finish then
            c.bg_bombing=c.bg_bombing_func;c.palette_tone=(192-(frame-fade)*(long and 3 or 6))%65536;c.palette_changed=1
            if frame==scroll and c.stage_id~=5 then out('graph_scroll',c.scroll_line)end
        else b.active=0;c.palette_tone,c.palette_changed=100,1 end
    end
    b.frame=(b.frame+1)%256
end
return B
