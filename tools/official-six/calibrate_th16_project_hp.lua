-- 四角色×五季节低速满火力全命中模型；实际射击/命中/ANM，不计Boss移动和脱靶。
local Runtime=dofile('mod/GAME/original/16/runtime.lua')
local Player=Runtime.player
local Damage=dofile('mod/GAME/original/16/player_damage.lua')
local Core=dofile('mod/GAME/original/16/bomb.lua')
local Effects=dofile('mod/GAME/original/16/effects.lua')
local rows={};local warmup,sample=1200,1200
io.stdout:setvbuf('line')
for character=0,3 do for season=0,4 do
    local host={context={screen_scale=1,game_origin={320,16},hud_origin={320,16},camera_offset={0,0}},
        mesh_context={origin={320,16},width=640,height=480,arcade_x=128},
        draw=function()error('伤害单位模型不绘制')end,draw_strip=function()error('伤害单位模型不绘制')end,draw_mesh=function()error('伤害单位模型不绘制')end,
        audio={play=function()end,stop=function()end,is_playing=function()return false end,pan=function()end,play_music=function()end,stop_music=function()end},
        format_name=function()error('伤害单位模型不创建符卡')end,event=function()end}
    local m=Runtime.new(1,{difficulty=3,character=character,season=season,power=400,seed=12345},host)
    local w,p=m.world,m.player;w.season_power=w.max_season_power;p.season_level=Core.season_level(w);Player.motion.refresh(p)
    -- 仅提供发射许可，不执行关卡/敌机脚本；巨大伤害框使每个真实伤害源全命中。
    m.manager.enemy_count_real=1
    local total,trace=0,{}
    for frame=1,warmup+sample do
        Runtime.animations.update(m.animations,true,false);Player.update(p,{slow=true,shot=true},1)
        local damage=Damage.sample(p.areas,p,{x=0,y=224,z=0},{x=1000000,y=1000000},0,0,false,0)
        Effects.update(m.effects);Runtime.animations.update(m.animations,false,false)
        Runtime.audio.flush(m.audio,true,100)
        if frame>warmup then total=total+damage;trace[#trace+1]=damage end
    end
    rows[#rows+1]={character=character,season=season,damage=total,dps=total*60/sample,trace=trace}
    io.stderr:write(string.format('TH16标定 %d/%d %d\n',character,season,total));Runtime.stop(m);collectgarbage('collect')
end end
local function literal(v)
    if type(v)=='table'then local rows={};for k,n in pairs(v)do rows[#rows+1]='['..literal(k)..']='..literal(n)end;return'{'..table.concat(rows,',')..'}'
    elseif type(v)=='string'then return string.format('%q',v)
    elseif type(v)=='number'then return string.format('%.17g',v)else error(type(v))end
end
local file=assert(io.open(assert(arg[1]),'wb'));file:write('return '..literal({samples=rows,warmup_frames=warmup,sample_frames=sample})..'\n');file:close()
