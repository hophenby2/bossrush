local AffixRaster=dofile('mod/GAME/original/pc98/rogue_raster.lua')
-- TH05普通弹/云、小玉内核、自机与射击绘制；逻辑帧执行一次并保留共享缓存副作用。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local Pellets=dofile('mod/GAME/original/pc98/th05_pellets.lua');local R={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function scroll(y,c)local top=M.word(math.floor(M.word(y)/16)+(c.scroll_active~=0 and c.scroll_line or 0));if top<0 then top=M.word(top+400)elseif top>=400 then top=M.word(top-400)end;return top end
R.scroll=scroll
local function tiny(out,x,y,pattern,wide)out(wide and'tiny32'or'tiny16',{left=x,top=y,pattern=pattern})end
function R.bullets(m,c,out)
    local native=out;local current,skip
    out=function(k,q)
        if type(q)=='table'then q.affix_bullet=true;q.affix_skip=skip end
        return native(k,q)
    end
    local function body(b)
        current=b;skip=RogueAffixes and RogueAffixes.enabled()and RogueAffixes.giant_bullets and b.movement<4
        if skip then native('affix_giant',{x=32+math.floor(b.x/16),y=scroll(b.y+256,c),cancel=false})end
    end
    for i=399,180,-1 do local b=m.entities[i];if b.flag==1 then body(b)
        if b.phase<=3 then tiny(out,math.floor(b.x/16)+24,scroll(M.word(b.y+128),c),b.pattern)
        elseif b.y>=0 and b.y<5888 and b.x>=0 and b.x<6400 then
            local blue=b.pattern<48 or b.pattern>=52 and b.pattern<68 or b.pattern>=116 and b.pattern<152;local pattern=(blue and 11 or 15)+trunc(b.phase/4)
            tiny(out,math.floor(b.x/16)+16,scroll(b.y,c),pattern,true)
        end
    end end
    if m.zap_frame==0 and m.clear_time==0 then
        local count=m.pellet_cloud_count;if count==nil then count=#m.pellet_clouds end
        assert(count>=0,'TH05同帧重复绘制小玉云的原后减计数已失效')
        for at=count,1,-1 do local b=m.entities[m.pellet_clouds[at]];body(b);tiny(out,math.floor(b.x/16)+24,scroll(M.word(b.y+128),c),147+trunc(b.phase/4))end;m.pellet_cloud_count=-1
        skip=RogueAffixes and RogueAffixes.enabled()and RogueAffixes.giant_bullets
        if skip then for _,e in ipairs(m.pellets)do local b=m.entities[e.index];native('affix_giant',{x=32+math.floor(b.x/16),y=scroll(b.y+256,c)})end end
        out('grcg_color',15);Pellets.top(m.pellets,out);out('grcg_color',c.pellet_bottom_color%256);Pellets.bottom(m.pellets,out)
    else for i=179,0,-1 do local b=m.entities[i];if b.flag==1 then body(b);tiny(out,math.floor(b.x/16)+24,scroll(M.word(b.y+128),c),b.pattern)end end end
end
function R.shots(m,c,out)
    out('mode_rmw',0)
    for _,a in ipairs(m.alive)do if a.x~=-15984 then local s=m.entities[a.index];tiny(out,math.floor(a.x/16)+24,scroll(M.word(a.y+128),c),(s.pattern+s.age%2)%256)end end
    for i=0,23 do local h=m.hitshots[i];if h.age>0 and h.age<=12 then tiny(out,math.floor(h.x/16)+24,scroll(M.word(h.y+128),c),h.pattern%256)end end
    out('outport',{port=124,value=0})
end
function R.player(p,c,out)
    if p.miss_time==0 or p.miss_time>32 then
        local pattern=p.vx<0 and 1 or p.vx~=0 and 2 or 0
        out(p.invincibility~=0 and c.frame_mod4==0 and'roll_white'or'roll_sprite',{left=math.floor(p.x/16)+16,top=scroll(M.word(p.y-128),c),pattern=pattern})
        if c.shot_level<2 then return end
        out('mode_rmw',0);local left,top=math.floor(p.option_x/16),scroll(M.word(p.option_y+128),c);tiny(out,left,top,26);tiny(out,left+48,top,26);out('outport',{port=124,value=0});return
    end
    if p.miss_time<=1 then return end
    local radius,angle=M.word(p.explosion_radius),p.explosion_angle
    for i=0,7 do
        if i==4 then radius=trunc(radius/2);angle=(-angle)%256 end
        local dx,dy=M.polar(angle,radius);c.draw_x,c.draw_y=M.word(p.x+dx),M.word(p.y+dy)
        if c.draw_y>=-128 and c.draw_y<6016 and c.draw_x>=-128 and c.draw_x<6272 then out('roll_sprite',{left=math.floor(c.draw_x/16)+8,top=scroll(M.word(c.draw_y-128),c),pattern=3})end
        angle=(angle+64)%256
    end
end
return R
