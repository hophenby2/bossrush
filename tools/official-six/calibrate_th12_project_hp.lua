-- 与项目既有115.5 DPS血量口径一致；本作六种SHT运行时的低速满火力全命中模型。
-- 这是伤害单位标定，不是移动Boss的实际TTK；音频及显示是明确的模型边界。
dofile('THlib/anm/original.lua')
local Runtime=dofile('mod/GAME/original/12/runtime.lua')
local Controller=dofile('mod/GAME/original/12/controller.lua')
local Scene=dofile('mod/GAME/original/12/scene.lua')
local rows={}
local warmup,sample=1200,1200
for selection=0,5 do
    local m=Runtime.new(1,selection,{difficulty=3,power=400,lives=8,bombs=8,seed=12345},{
        audio={play=function()end,stop=function()end,is_playing=function()return false end,pan=function()end},
        format_name=function()error('伤害单位模型不应创建符卡名')end,event=function()return true end})
    local total,trace=0,{}
    for frame=1,warmup+sample do
        Controller.update(m.controller,{slow=true,shoot=true},1)
        -- 巨大伤害框接收每次发射，不计脱靶；仍执行80点封顶和真实命中/爆裂生命周期。
        local damage=Controller.sample_damage(m.controller,0,224,1000000,1000000)
        Scene.update_animations(m.scene)
        if frame>warmup then total=total+damage;trace[#trace+1]=damage end
    end
    rows[#rows+1]={selection=selection,damage=total,normal=total*60/sample,spell=total*60/sample/7,trace=trace}
    Runtime.stop(m);collectgarbage('collect')
end
local values={};for _,row in ipairs(rows)do assert(row.normal>0);values[#values+1]=1/row.normal end
table.sort(values);local scale=115.5*(values[3]+values[4])/2
local function literal(v)
    if type(v)=='table'then local r={};for k,n in pairs(v)do r[#r+1]='['..literal(k)..']='..literal(n)end;return'{'..table.concat(r,',')..'}'
    elseif type(v)=='string'then return string.format('%q',v)
    elseif type(v)=='number'then return string.format('%.17g',v)else error(type(v))end
end
local result={target_dps=115.5,warmup_frames=warmup,sample_frames=sample,samples=rows,scale={normal=scale,spell=scale*7},
    model='六机体低速满火力、持续全命中；调用实际Controller/SHT/ANM，保留80点封顶与爆裂生命周期；不是移动Boss实测'}
local out=arg[1]and assert(io.open(arg[1],'wb'))or io.stdout;out:write('return '..literal(result)..'\n');if arg[1]then out:close()end
