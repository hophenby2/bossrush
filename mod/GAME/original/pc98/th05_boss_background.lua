-- TH05 boss/background.cpp；原64粒子、4组线条和逐帧绘制副作用。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local bit=require('bit');local G={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function polar(x,y,r,a)local dx,dy=M.polar(a,r);return M.word(x+dx),M.word(y+dy)end
function G.new()
    local g={lines={},particles={},zoomed=0,alive=255,b_initialized=0,spin_frame=0,c_initialized=0,d_initialized=0,hexagrams=0}
    for s=0,3 do local l={vy=0,x={},y={},radius={},angle={}};for i=0,19 do l.x[i],l.y[i],l.radius[i],l.angle[i]=0,0,0,0 end;g.lines[s]=l end
    for i=0,63 do g.particles[i]={x=0,y=0,ox=0,oy=0,vx=0,vy=0,age=0,angle=0,pattern=0}end;return g
end
local function history(s)for i=18,1,-1 do s.x[i],s.y[i],s.radius[i],s.angle[i]=s.x[i-1],s.y[i-1],s.radius[i-1],s.angle[i-1]end end
local function particle_render(g,out)
    for i=0,63 do local p=g.particles[i]
        if p.x~=-15984 then
            p.x,p.y=M.word(p.x+p.vx),M.word(p.y+p.vy);local pattern=p.pattern==0 and math.min(trunc(p.age/8),3)+172 or p.pattern
            local left,top=32+math.floor(p.x/16)-8,16+math.floor(p.y/16)-8
            if left<=16 or left>=416 or top<=0 or top>=384 then p.x,p.y,p.age=p.ox,p.oy,0
            else out('mono16',{left=left,top=top,pattern=pattern});p.age=M.word(p.age+1)end
        end
    end
end
local function line(g,s,i,c,out)
    c.draw_x,c.draw_y=polar(s.x[i],s.y[i],s.radius[i],s.angle[i]);local x,y=32+math.floor(c.draw_x/16),16+math.floor(c.draw_y/16)
    c.draw_x,c.draw_y=polar(s.x[i],s.y[i],s.radius[i],s.angle[i]+128)
    out('line',{x1=x,y1=y,x2=32+math.floor(c.draw_x/16),y2=16+math.floor(c.draw_y/16)})
end
local function blue(g,c,out)
    out('grcg_mode',192);out('grcg_color',8);particle_render(g,out)
    for s=0,1 do line(g,g.lines[s],18,c,out);line(g,g.lines[s],12,c,out)end
    out('grcg_color',9);for s=0,1 do line(g,g.lines[s],6,c,out)end
    out('grcg_color',15);for s=0,1 do line(g,g.lines[s],0,c,out)end;out('grcg_off')
end
function G.shinki(g,b,c,random,out)
    if b.phase==0 then out('backdrop',{left=32,top=120,color=1})
    elseif b.phase==1 then
        local cel=trunc(b.phase_frame/4)%256;if cel<8 then out('backdrop',{left=32,top=120,color=1})else out('fill_zero')end
        c.tiles_bb_color,c.tiles_bb_seg=15,c.bb_boss_seg;out('bb_put',cel)
    elseif b.phase<4 then
        out('fill_zero')
        if g.alive==255 then
            for s=0,1 do local l=g.lines[s];for i=0,19 do l.x[i],l.y[i],l.radius[i],l.angle[i]=3072,2944,16,(64-s*128)%256 end end
            for i=0,63 do local p=g.particles[i];p.x,p.pattern=-15984,0 end;g.alive=0
        end
        if g.alive<64 and b.phase_frame%4==0 then
            local p=g.particles[g.alive];p.x,p.y,p.ox,p.oy,p.angle,p.age=3072,2944,3072,2944,random:next16()%256,0
            p.vx,p.vy=M.polar(p.angle,32+bit.band(random:next16(),63));g.alive=g.alive+1
        end
        if b.phase==3 then local delta=g.zoomed%4<2 and 2 or -2;for s=0,1 do local l=g.lines[s];l.angle[0]=(l.angle[0]+delta)%256 end end
        for s=0,1 do local l=g.lines[s];history(l);l.radius[0]=M.word(l.radius[0]+64);l.x[0],l.y[0]=polar(3072,2944,trunc(l.radius[0]*3/4),l.angle[0]-64)
            if l.radius[0]>=3584 then g.zoomed=(g.zoomed+1)%256;l.radius[0]=0 end
        end;blue(g,c,out)
    elseif b.phase<12 then
        out('fill_zero');local rising=b.phase>=8
        if not rising then
            if g.b_initialized==0 then
                for s=0,1 do local l=g.lines[s];for i=18,0,-1 do l.x[i],l.y[i],l.radius[i],l.angle[i]=1024+s*4096,3456,4096,64 end;l.vy=0 end
                for i=0,63 do local p=g.particles[i];p.x,p.y=random:next16()%6144,random:next16()%6144;p.ox,p.oy,p.vx,p.vy,p.pattern=p.x,-16,0,0,172+bit.band(random:next16(),3)end
                g.b_initialized=(g.b_initialized+1)%256
            else for i=0,63 do local p=g.particles[i];if p.vy<160 then p.vy=M.word(p.vy+c.frame_mod2)end end end
        else
            if g.c_initialized==0 and g.particles[0].vy<0 then for i=0,63 do g.particles[i].oy=5904 end;g.c_initialized=(g.c_initialized+1)%256 end
            for i=0,63 do local p=g.particles[i];if p.vy> -160 then p.vy=M.word(p.vy-c.frame_mod2)end end
        end
        for s=0,1 do
            local l=g.lines[s];history(l);l.y[0]=M.word(l.y[0]+l.vy)
            if rising then if l.vy<224 then l.vy=M.word(l.vy+c.frame_mod2)end
            elseif l.vy> -224 then l.vy=M.word(l.vy-(c.frame_mod4==0 and 1 or 0))end
            if l.radius[0]>1536 then l.radius[0]=M.word(l.radius[0]-2)end
            local delta=s==0 and 4 or -4;l.x[0]=M.word(l.x[0]+(g.spin_frame%512<256 and delta or -delta));l.angle[0]=(l.angle[0]+delta/2)%256
        end
        g.spin_frame=(g.spin_frame+1)%65536;local y=g.lines[0].y[0];local delta=y<1280 and 1280-y or rising and y>4864 and 4864-y or 0
        if delta~=0 then for s=0,1 do local l=g.lines[s];for i=18,0,-1 do l.y[i]=M.word(l.y[i]+delta)end end end;blue(g,c,out)
    else
        out('cdg',{left=32,top=256,slot=17});out('shinki_fill_d')
        if g.d_initialized==0 then for i=0,63 do local p=g.particles[i];p.oy,p.vy=3840,-16 end;g.d_initialized=(g.d_initialized+1)%256 end
        for i=0,63 do local p=g.particles[i];p.pattern=(172+math.max(0,3-trunc(p.y/1024)))%256 end
        out('grcg_setcolor',{mode=192,color=6});particle_render(g,out);out('grcg_off')
    end
end
local function hexagon(radius,angle,c,out)
    out('circle',{x=224,y=200,radius=math.floor(radius/16)%65536})
    for i=0,1 do
        local x0,y0=polar(3584,3200,radius,angle);local x1,y1=polar(3584,3200,radius,angle+85);local x2,y2=polar(3584,3200,radius,angle-85)
        c.draw_x,c.draw_y=math.floor(x0/16),math.floor(y0/16);c.tri_x1,c.tri_y1,c.tri_x2,c.tri_y2=math.floor(x1/16),math.floor(y1/16),math.floor(x2/16),math.floor(y2/16)
        out('line',{x1=c.draw_x,y1=c.draw_y,x2=c.tri_x1,y2=c.tri_y1});out('line',{x1=c.tri_x1,y1=c.tri_y1,x2=c.tri_x2,y2=c.tri_y2});out('line',{x1=c.draw_x,y1=c.draw_y,x2=c.tri_x2,y2=c.tri_y2});angle=angle+42
    end
end
function G.exalice(g,b,c,out)
    if b.phase==0 or b.phase>254 then out(b.phase_frame<=2 and'tiles_render_all'or'tiles_render')
    elseif b.phase==1 then out('fill_zero');c.tiles_bb_color,c.tiles_bb_seg=15,c.bb_boss_seg;out('bb_put',trunc(b.phase_frame/4)%256)
    elseif b.phase==254 then out('tiles_render_all')
    else
        out('fill_zero');local l=g.lines[0]
        if g.hexagrams==0 then for i=0,18 do l.radius[i],l.angle[i]=16,0 end;g.hexagrams=1 end
        for i=18,1,-1 do l.radius[i],l.angle[i]=l.radius[i-1],l.angle[i-1]end
        l.radius[0]=M.word(l.radius[0]+80);if l.radius[0]>=5120 then l.radius[0]=16;g.hexagrams=3-g.hexagrams end;l.angle[0]=(l.angle[0]+(g.hexagrams==1 and 1 or -1))%256
        out('grcg_setcolor',{mode=192,color=8});hexagon(l.radius[18],l.angle[18],c,out);out('grcg_setcolor',{mode=192,color=9});hexagon(l.radius[9],l.angle[9],c,out)
        if b.phase<9 or b.phase>12 then out('grcg_setcolor',{mode=192,color=15})end;hexagon(l.radius[0],l.angle[0],c,out);out('grcg_off')
    end
end
local early={sara={left=64,top=16,color=0},louise={left=32,top=16,color=1,bb=0},alice={left=32,top=221,color=1,bb=15},mai_yuki={left=96,top=72,color=1,bb=9,byte=true},yumeko={left=32,top=16,color=1,bb=15,byte=true}}
function G.render(g,name,b,c,random,out)
    if name=='shinki'then return G.shinki(g,b,c,random,out)elseif name=='exalice'then return G.exalice(g,b,c,out)end
    if name=='mai'or name=='yuki'then name='mai_yuki'end
    local p=assert(early[name],'TH05未知Boss背景')
    if b.phase==0 or b.phase>254 then out(name=='yumeko'and b.phase==0 and'tiles_render_all'or b.phase_frame<=2 and'tiles_render_all'or'tiles_render')
    elseif b.phase==254 then out('tiles_render_all')
    elseif b.phase==1 then
        if name=='sara'then
            out('backdrop',p);c.tiles_bb_seg=c.bb_boss_seg;out('bb_invalidate',trunc(b.phase_frame/2));out('tiles_redraw_invalidated')
        else
            local cel=trunc(b.phase_frame/4);if p.byte then cel=cel%256 end
            if cel<8 then out('tiles_render_all')else out('grcg_mode',128);out('grcg_color',p.color);out('backdrop_fill',name);out('grcg_off');out('cdg',{left=p.left,top=p.top,slot=16})end
            c.tiles_bb_color,c.tiles_bb_seg=p.bb,c.bb_boss_seg;out('bb_put',cel)
        end
    else out('backdrop',p)end
end
return G
