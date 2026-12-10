local P=dofile('mod/GAME/original/pc98/th04_player.lua')
local Shots=dofile('mod/GAME/original/pc98/th04_shots.lua')
local lf={'invincibility','hit','miss_time','respawn_time','explosion_radius','explosion_angle','misses','bombs_used','quit','bombing','bomb_frame','bombing_disabled','clear_time','pull_items','scroll_active','background','circle_color','palette_tone','palette_changed'}
local sf={'power','power_overflow','dream_items_collected','dream_score','remaining_lives','remaining_bombs'}
local mf={'x','y','px','py','vx','vy'}
local ids={fire=0,miss_items=1,hud_dream=2,shot_level=3,sound=4,performance_lower=5,hud_lives=6,hud_bombs=7,game_over=8,bomb_tiles=9,character_bomb=10,scroll=11}
local f;local file=assert(io.open(assert(arg[1]),'r'))
for line in file:lines()do
    local tokens={};for v in line:gmatch('%S+')do tokens[#tokens+1]=v end;local op=tokens[1];local at=2
    local function n()local v=assert(tonumber(tokens[at]));at=at+1;return v end
    if op=='N'then f.keys,f.shift=n(),n()~=0;op='U'
    elseif op=='T'then op='R'
    else
        f={life=P.life(),score={},movement=P.movement()}
        for _,key in ipairs(lf)do f.life[key]=n()end
        for _,key in ipairs({'palette14','palette_backup'})do f.life[key]={n(),n(),n()}end
        f.life.options={x=n(),y=n()};f.life.previous_options={x=n(),y=n()}
        for _,key in ipairs(sf)do f.score[key]=n()end
        f.performance,f.minimum,f.credit,f.scroll_line=n(),n(),n(),n()
        for _,key in ipairs(mf)do f.movement[key]=n()end
        f.movement.previous_input,f.shot_time,f.laser_time,f.keys,f.shift,f.game_over=n(),n(),n(),n(),n()~=0,n()
    end
    local shots=Shots.new();shots.time,shots.laser.time=f.shot_time,f.laser_time;shots.options={x=f.life.options.x,y=f.life.options.y}
    local events={}
    local c={score=f.score,movement=f.movement,shots=shots,performance=f.performance,minimum=f.minimum,credit_bombs=f.credit,scroll_line=f.scroll_line,
        event=function(kind,value)events[#events+1]=ids[kind]..' '..value end,game_over=function()return f.game_over end}
    if op=='U'then P.update(f.life,f.keys,f.shift,c)
    elseif op=='M'then P.miss_update(f.life,c)
    elseif op=='B'then P.bomb(f.life,c)
    elseif op=='R'then P.render_bomb(f.life,c)else error(op)end
    f.performance,f.shot_time,f.laser_time=c.performance,shots.time,shots.laser.time
    local out={'S'};local function value(n)out[#out+1]=string.format('%.0f',n)end
    for _,key in ipairs(lf)do value(f.life[key])end
    for _,key in ipairs({'palette14','palette_backup'})do for _,n in ipairs(f.life[key])do value(n)end end
    value(f.life.options.x);value(f.life.options.y);value(f.life.previous_options.x);value(f.life.previous_options.y)
    for _,key in ipairs(sf)do value(f.score[key])end
    for _,n in ipairs({f.performance,f.minimum,f.credit,f.scroll_line})do value(n)end
    for _,key in ipairs(mf)do value(f.movement[key])end
    value(f.movement.previous_input);value(f.shot_time);value(f.laser_time)
    local text=table.concat(out,' ');if #events>0 then text=text..'|'..table.concat(events,'|')end;print(text)
end
file:close()
