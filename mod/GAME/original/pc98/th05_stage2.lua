-- TH05 stage/particle_init.cpp、stage2_update.cpp；custom池与Boss特殊实体共用。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local D=dofile('mod/GAME/original/pc98/th05_draw.lua');local S={}
function S.initialize(p,frame,random,next_irand)
    local f=frame%4096;local base,offset
    if f<1000 then base,offset=48,1024
    elseif f<1128 then f=f-1000;base,offset=48+math.floor(f/8),1024+f*8
    elseif f<2000 then base,offset=64,2048
    elseif f<2128 then f=f-2000;base,offset=64-math.floor(f/8),2048-f*8
    elseif f<3000 then base,offset=48,1024
    elseif f<3128 then f=f-3000;base,offset=48-math.floor(f/8),1024-f*8
    elseif f<3968 then base,offset=32,0
    else f=f-3968;base,offset=32+math.floor(f/8),f*8 end
    p.angle=(random:next16()%32+base)%256;p.x=M.word((base+32-p.angle)*128+offset+(next_irand()%8)*16);p.val1,p.y=8,0;p.vx,p.vy=M.polar(p.angle,128)
end
function S.render(b,c,random,next_irand,out)
    if b.phase>1 and b.phase<254 or b.phase==1 and b.phase_frame>=32 then return end
    local frame=c.frame
    if frame<304 then
        c.scroll_active=0
        if frame>=256 then
            local i=303-frame;c.palette0.r,c.palette0.g,c.palette0.b=i,i,i*5%256;c.palette_tone,c.palette_changed=c.stage2_tone_offset+100,1;c.stage2_tone_offset=(c.stage2_tone_offset+2)%256
            if c.frame_mod4==0 then i=math.floor((frame-256)/4);for row=0,24 do c.tile_ring[row][11-i],c.tile_ring[row][i+12]=20552,20552 end end
        end;out('tiles_invalidate_all');return
    end
    if frame<306 then
        out('graph_scroll',c.scroll_line);for col=0,23 do for row=0,24 do c.tile_ring[row][col]=72 end end
        out('tiles_invalidate_all');c.scroll_active,c.stage2_particles_spawned,c.stage2_palette_level,c.stage2_palette_falling=1,0,0,0;return
    end
    if c.stage2_tone_offset~=0 then c.stage2_tone_offset=c.stage2_tone_offset>4 and c.stage2_tone_offset-4 or 0;c.palette_tone,c.palette_changed=c.stage2_tone_offset+100,1;return end
    if c.stage2_particles_spawned<64 and c.frame_mod2==0 then
        local p=assert(c.custom[c.stage2_particles_spawned]);p.flag,p.angle=1,random:next16()%32+48;p.x,p.y=(80-p.angle)*128+1024,0;p.vx,p.vy=M.polar(p.angle,128);c.stage2_particles_spawned=c.stage2_particles_spawned+1
    end
    out('grcg_setcolor',{mode=192,color=0})
    for i=0,63 do local p=c.custom[i]
        if p.flag~=0 then
            p.px,p.py=p.x,p.y;p.x,p.y=M.word(p.x+p.vx),M.word(p.y+p.vy)
            if p.x<= -128 or p.x>=6272 or p.y<= -128 or p.y>=6016 then S.initialize(p,frame,random,next_irand)
            else
                if i%4~=0 then p.val1=(p.val1+1)%65536 end
                out('mono16',{left=math.floor(p.x/16)+24,top=D.scroll(M.word(p.y+128),c),pattern=172+math.min(math.floor(p.val1/16),3)})
            end
        end
    end;out('grcg_off')
    if c.frame_mod4==0 then
        if c.stage2_palette_falling==0 then c.stage2_palette_level=(c.stage2_palette_level+1)%256;if c.stage2_palette_level>=63 then c.stage2_palette_falling=(c.stage2_palette_falling+1)%256 end
        else c.stage2_palette_level=(c.stage2_palette_level-1)%256;if c.stage2_palette_level<=32 then c.stage2_palette_falling=(c.stage2_palette_falling-1)%256 end end
        local level=c.stage2_palette_level;c.palette0.r,c.palette0.g,c.palette0.b=level*2%256,level*2%256,level*4%256;c.palette_changed=1
    end
end
return S
